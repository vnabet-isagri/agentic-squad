# Manual setup

Every step the `install-squad` skill runs, in order, for those who prefer to do it by hand.

In the tables, 🤖 is a command to run and ✋ is you, in a browser or in Orca.

Run the commands from **Git Bash**, after `export MSYS_NO_PATHCONV=1` (otherwise Git Bash rewrites
Linux paths such as `/root/x` into Windows paths). More on `wsl.exe` quirks in
[Local install on WSL2](wsl2.md).

Placeholders: `<distro>` the WSL distro (`agentic-squad`), `<name>` its name in Orca (the same by
default), `<repo>` your repo (`owner/name`), `<repo-name>` its name.

## 1. Your computer

| # | | Step |
|---|---|---|
| 1.1 | ✋ | Install WSL 2 if `wsl --version` does not work: `wsl --install` in an administrator terminal, then reboot. |
| 1.2 | ✋ | Install [Orca](https://github.com/stablyai/orca), ideally the version pinned in `install/bootstrap.sh`. |
| 1.3 | ✋ | Install [Git for Windows](https://gitforwindows.org/), which brings Git Bash. |

## 2. Your repo's profile

| # | | Step |
|---|---|---|
| 2.1 | 🤖 | Copy `templates/.factory/` to the root of your repo and fill in `project.yaml`. Edit `policy.yaml` if you like. |
| 2.2 | 🤖 | Copy `templates/.github/workflows/factory-guard.yml` and `templates/.github/ISSUE_TEMPLATE/` into your repo's `.github/`. |
| 2.3 | 🤖 | Check the profile renders (needs Python and PyYAML): `uv run --no-project --with pyyaml python squad/render.py --project <your-clone> --out <a-temp-folder>`. |
| 2.4 | ✋ | Commit and merge to the default branch. The squad reads `.factory/` from there. |

## 3. The distro

| # | | Step |
|---|---|---|
| 3.1 | 🤖 | Create a dedicated distro: `wsl.exe --install -d Ubuntu-24.04 --name <distro> --no-launch`. To reuse one instead, it must be Ubuntu 24.04 on WSL 2. |
| 3.2 | 🤖 | Send the install scripts: `git archive --format=tar HEAD install \| wsl.exe -d <distro> -u root -- bash -c 'rm -rf /root/squad-install && mkdir -p /root/squad-install && tar -x -C /root/squad-install'` |
| 3.3 | 🤖 | `wsl.exe -d <distro> -u root -- bash /root/squad-install/install/wsl-setup.sh` turns on systemd and cuts the distro off from Windows. Add `--no-harden` to keep Windows reachable. Then `wsl.exe --terminate <distro>`. |
| 3.4 | 🤖 | `wsl.exe -d <distro> -u root -- bash -c 'cd /root/squad-install/install && NODE_MAJOR=24 bash bootstrap.sh'` (drop `NODE_MAJOR` if your project doesn't use Node; add `EXTRA_APT="..."` for other tools). It installs the Orca service on `127.0.0.1:6770` and prints "Orca is ready". |
| 3.5 | 🤖 | Keep the distro awake, or WSL stops it after a minute without a session: `powershell.exe -NoProfile -ExecutionPolicy Bypass -File install/wsl-keepalive.ps1 -Distro <distro>` registers a scheduled task that does it at each logon and again every minute if it stopped, e.g. after a sleep (undo it with `-Remove`). |

## 4. Pair your Orca with the distro

| # | | Step |
|---|---|---|
| 4.1 | 🤖 | `wsl.exe -d <distro> -u root -- sudo -iu orca orca-ide pair --address 127.0.0.1 --json` prints an `orca://pair?...` link. **Keep it secret.** |
| 4.2 | 🤖 | `orca environment add --name <name> --pairing-code '<link>'`, then `orca status --environment <name>`. The link can also be pasted in Orca: Settings → Remote Orca Servers → Add server. |

## 5. Accounts

| # | | Step |
|---|---|---|
| 5.1 | ✋ | Claude: `wsl.exe -d <distro> -u root -- sudo -iu orca orca-ide account add --agent claude`, then sign in in your browser. |
| 5.2 | 🤖 | **Select** that account: `... sudo -iu orca orca-ide account list --agent claude`, then `... sudo -iu orca orca-ide account select --agent claude --account <id>`. Without it, bots fail with "Claude isn't signed in". |
| 5.3 | ✋ | GitHub: create a [fine-grained token](https://github.com/settings/personal-access-tokens/new) with access to **your repo only**, and permissions Contents, Issues, Pull requests: *Read and write*, Actions: *Read*. On an organization's repo, an owner may have to approve the token before it can write. |
| 5.4 | ✋ | `wsl.exe -d <distro> -u root -- sudo -iu orca bash /home/orca/gh-login.sh <repo>` and paste the token. It is never displayed and never leaves the distro. |

## 6. The kit and the repo in the distro

| # | | Step |
|---|---|---|
| 6.1 | 🤖 | From the kit: `git archive --format=tar HEAD \| wsl.exe -d <distro> -u root -- bash -c 'rm -rf /home/orca/agentic-squad && mkdir -p /home/orca/agentic-squad && tar -x -C /home/orca/agentic-squad && chown -R orca:orca /home/orca/agentic-squad'` |
| 6.2 | 🤖 | `wsl.exe -d <distro> -u root -- sudo -iu orca bash -lc 'mkdir -p /home/orca/projects && git clone https://github.com/<repo>.git /home/orca/projects/<repo-name> && orca-ide repo add --path /home/orca/projects/<repo-name>'` |
| 6.3 | 🤖 | `wsl.exe -d <distro> -u root -- sudo -iu orca /home/orca/agentic-squad/squad/render.sh /home/orca/projects/<repo-name>`: renders the squad into `/home/orca/.squad/` and prints the foreman's name (`foreman`, or `<bot_prefix>-foreman`). |

## 7. The squad

| # | | Step |
|---|---|---|
| 7.1 | ✋ | In Orca: Bots → + → New bot, named as the foreman's name from 6.3, computer **`<name>`**, agent Claude → Create. |
| 7.2 | 🤖 | `wsl.exe -d <distro> -u root -- sudo -iu orca /home/orca/agentic-squad/squad/apply.sh`: installs the foreman's instructions and the labels. Exit code 2 and "bots to create first" are expected here. |
| 7.3 | ✋ | Tell the foreman "build the squad", in its chat or with `orca orchestration send --on <name> --to bot:<foreman-name> --type handoff --subject "Build the squad" --body "Build the squad, as your SOUL.md says."` |
| 7.4 | ✋ | Accept the 9 "Create bot" cards. The foreman then installs every bot's instructions and creates the automations, and reports. |

## 8. First run

Open an issue with the **New topic** template. Within a few minutes the PO bot picks it up and
asks you for a Go / No-go in Orca.
