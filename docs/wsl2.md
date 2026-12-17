# Local install on WSL2

The squad runs on your own Windows computer, in a WSL2 Ubuntu distro, instead of on a remote
server. Orca runs there headless and listens on `127.0.0.1` only; your Orca on Windows is paired
with it. Nothing is exposed on a network, and there is no VPN to set up.

## What you need

- **Windows with WSL 2**: `wsl --version` must work. If not, run `wsl --install` in an
  administrator terminal, then reboot.
- **Orca** on Windows, ideally the version pinned in `install/bootstrap.sh`.
- **Git for Windows**, which brings **Git Bash**: the install skill runs its commands there.
- 8 GB of RAM for the distro are comfortable; agents running in parallel need the memory.

## The distro

The install asks which distro the squad lives in:

- **A dedicated one** (the default, named `agentic-squad`). The skill creates it with
  `wsl --install -d Ubuntu-24.04 --name agentic-squad --no-launch`. The bots live apart from your
  other Linux work. This is the safe choice.
- **An existing one.** It must be **Ubuntu 24.04 on WSL 2**. The install adds the `orca` user,
  `/opt/orca-server`, `gh`, Claude Code, RTK (it shortens command output, so the agents use fewer
  tokens) and an Orca service. Your own files and users
  stay where they are.

If a distro with the chosen name already exists, it is reused, not recreated. Every install step
can be run again.

## Cut the distro off from Windows

By default WSL mounts your `C:\` drive in the distro (`/mnt/c`) and lets Linux run Windows
programs. The bots run as their own Linux user, but they could still read your Windows files with
your rights. `install/wsl-setup.sh` closes that door, for the whole distro:

| Setting in `/etc/wsl.conf` | Effect |
|---|---|
| `[automount] enabled=false` | `C:\` is no longer mounted under `/mnt/c` |
| `[interop] enabled=false` | Linux cannot run Windows programs |
| `[interop] appendWindowsPath=false` | Windows folders are not added to `PATH` |

It also turns on systemd, which the Orca service needs. Run it with `--no-harden` to turn on
systemd only. Do that, or answer "no" to the install's question, if you also use the distro for
other work: with `--no-harden`, the bots can read `/mnt/c`.

With the distro isolated, you send it files with `git archive ... | wsl.exe ...` (as the install
does), not through `/mnt/c`. Keep the squad's clones in the distro's own folders, never under
`/mnt/c`: git is far slower there.

## Keep the distro awake

WSL stops a distro that has no open session, after about a minute. The Orca service stops with
it and the squad no longer answers. `install/wsl-keepalive.ps1` registers a Windows scheduled task,
for your user and without administrator rights, that opens a session at each logon and starts it now.
The session dies when the PC sleeps and wakes, so the task also tries again every minute (nothing
happens while it runs):

```sh
powershell -NoProfile -ExecutionPolicy Bypass -File install\wsl-keepalive.ps1 -Distro agentic-squad
```

Undo it with the same command and `-Remove`. After `wsl --shutdown` or a crash, start the task again
with `Start-ScheduledTask -TaskName 'agentic-squad keep-alive (agentic-squad)'`. While the distro is
stopped, Orca cannot reach the squad; when it starts again, the Orca service comes back by itself.

## The port

The Orca service listens on `127.0.0.1:6770`, not on Orca's default port 6768: your Windows Orca app
uses 6768 for its own server. On a shared port, a stopped distro would be answered by the Windows
app, and Orca would report "unexpected E2EE handshake frame" instead of "cannot reach it".

## Running commands in the distro

`wsl.exe -d <distro> -u root -- <command>` runs a command as root, and
`... -- sudo -iu orca <command>` as the bots' user. Three things to know:

- `wsl.exe` hands the command line to a shell in the distro, so `$` and `~` are expanded
  **before** your command runs (and `~` means `/root`). For anything with a variable or a quote,
  send a script on stdin: `wsl.exe -d <distro> -u root -- bash -s <<'EOF' ... EOF`. Write
  absolute paths such as `/home/orca/...`.
- Git Bash rewrites Linux paths (`/root/x` becomes `C:/Program Files/Git/root/x`): start with
  `export MSYS_NO_PATHCONV=1`.
- `wsl -l -v` prints UTF-16: strip the NUL bytes (`wsl -l -q | tr -d '\0\r'`).

## What to expect

- **The squad works while your computer is on.** There is no night shift on a PC that is
  switched off or asleep.
- **The bots can reach the internet from your network**, like any program on your computer. Check
  that your organisation's rules allow it.
- **The GitHub token** is limited to one repo and stays in the distro, as before.
- **Resources.** WSL takes a share of your RAM by default. To cap or raise it for all your
  distros, set `memory=8GB` under `[wsl2]` in `%UserProfile%\.wslconfig`, then run `wsl --shutdown`.

## Updating the kit

`squad/update.sh` reads the kit from this fork (`vnabet-isagri/agentic-squad`: its latest
release, or its `main` branch). Set `KIT_SOURCE` to read from another repo. Merge your changes into
that branch first: the update installs what is there.

**New tool in the install (RTK, for example).** The update tells you that `install/` changed:
run `bootstrap.sh` again, from the updated kit, as root. It only does what is missing, so a distro
that is already installed gets the new tool without being rebuilt. Pass your `model` from
`.factory/project.yaml` as `SQUAD_MODEL`, or the script resets Claude Code's default model:

```sh
wsl.exe -d <distro> -u root -- env SQUAD_MODEL=<your model> bash /home/orca/agentic-squad/install/bootstrap.sh
```
