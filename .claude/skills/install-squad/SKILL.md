---
name: install-squad
description: Set up an agentic squad end to end from this kit - a WSL2 Ubuntu distro running Orca headless on the user's Windows computer, a team of Orca bots working on one GitHub repo, and the repo's .factory/ profile. Use when the user asks to install, set up, deploy or resume their squad, or to add the squad to a repo.
---

# Install a squad

You are running inside Orca, on the user's Windows computer, in a clone of the agentic-squad kit.
The squad itself lives in a **WSL2 distro** on the same computer: Orca runs there headless,
listening on `127.0.0.1` only, and the user's Orca is paired with it.
You set the squad up **with** the user: you run every scripted step, and you stop for the
steps only they can do (a login in a browser, a token, a click in Orca). Follow the steps in
order. Every step is idempotent: when resuming, check what is already done and skip it.

Keep a checklist (a todo list) of the 8 steps below and update it as you go.

## Ground rules

- **Never print, log or paste a secret**: GitHub tokens, Claude logins, Orca pairing links
  (`orca://pair?...`). Secrets are typed by the user in a terminal you open for them, or passed
  from one command to the next inside a single shell pipeline.
- **Ask before any write outside this computer**: commits or PRs on the user's repo, issues,
  repository settings. Show what you will do, then wait for a yes.
- Interactive steps run in a terminal you open with
  `orca terminal create --title "<what>" --command "<cmd>" --focus`: the user types there,
  you watch with `orca terminal read` / `orca terminal wait`.
- Write to the user in their language. The kit, the commits and the files stay in English.
- If a step fails, read the error, fix the cause, and re-run only that step. Never work around
  a check (checksum, guard, permission).

## Running commands in the distro

`<distro>` is the WSL distro's name (step 1). Run these from **Git Bash** (or any bash on
Windows): the commands below are bash, and a PowerShell pipe corrupts binary data such as a tar.

Put this at the top of **every** Git Bash call (shell state does not carry over from one call to
the next), and run everything you write yourself in the distro through it, diagnostics and
one-liners included:

```sh
export MSYS_NO_PATHCONV=1
inwsl() { wsl.exe -d <distro> -u root -- bash -s; }    # the script comes on stdin, and runs as root

inwsl <<'EOF'
echo "$HOME"                    # /root: expanded in the distro, not on Windows
sudo -iu orca orca-ide status   # as the bots' user
EOF
```

Why: `wsl.exe` hands a command line to a shell in the distro, so `$`, `~` and quotes in a one-liner are
expanded **before** your command runs. A probe such as `wsl.exe ... -- ls ~/x` then looks at the
wrong path and **answers wrongly without failing**: do not draw conclusions from one. A quoted
heredoc (`<<'EOF'`) reaches the distro untouched. Write absolute paths (`/home/orca/...`), never
`~`: in the root shell it means `/root`. The commands below are written out in full; use the helper
for your own. The one exception is a command whose stdin carries data, such as the
`git archive | wsl.exe ...` pipes: give it only literal arguments (no `$`, no `~`).

- `export MSYS_NO_PATHCONV=1` is there because, without it, Git Bash rewrites a Linux path such as
  `/root/x` into `C:/Program Files/Git/root/x`, and the command fails.
- `wsl -l -v` prints UTF-16: read it with `wsl -l -q | tr -d '\0\r'` or strip the NUL bytes.

## 1. Gather the inputs

Ask in one message, with defaults:
- the GitHub repo the squad will work on (`owner/name`);
- the WSL distro: **create a dedicated one** (default, named `agentic-squad`) or **use an existing
  one**. List them with `wsl -l -q`. A dedicated distro is the safe choice: the bots live apart
  from the user's other Linux work, and step 3 can cut it off from Windows. If a distro with the
  chosen name already exists, reuse it instead of creating it;
- whether this squad shares the distro with others later. If so, set `bot_prefix` in the profile
  (step 2): the bots become `<prefix>-foreman`, `<prefix>-po`... and never clash between projects.

If they pick an existing distro, check it first (it must be **Ubuntu 24.04, WSL 2, x86_64 or arm64**)
and report the result:

```sh
wsl.exe -d <distro> -u root -- bash -s <<'EOF'
. /etc/os-release; echo "os=$VERSION_ID arch=$(uname -m)"
[ -d /run/systemd/system ] && echo systemd=yes || echo systemd=no
[ -n "$(ls -A /mnt/c 2>/dev/null)" ] && echo windows-mounted=yes || echo windows-mounted=no
EOF
```

Stop if it is not Ubuntu 24.04. For an existing distro, tell the user what step 3 will do to it
(installs `orca`, `gh`, Claude Code, RTK and the Orca service, creates the `orca` user) and ask whether
to isolate it from Windows (step 3): that changes the whole distro, so default to **no** here.

Then check the client side yourself and report:
- `wsl --version`: WSL must be installed and up to date. If not, stop and point the user to
  `wsl --install` (it needs an administrator and may need a reboot).
- `orca --version`: the Orca app should be the version pinned in `install/bootstrap.sh`
  (`ORCA_VERSION`) or close to it. Older clients usually pair, but recommend the same version.
- `gh auth status`: only needed on this computer for step 2 (reading the repo).

## 2. The repo's profile (`.factory/`)

Check whether the repo already has `.factory/project.yaml` (`gh api repos/<repo>/contents/.factory/project.yaml`).

If not, draft it:
1. Clone the repo into a temporary folder and read it. Make the folder with
   `dir=$(cygpath -m "$(mktemp -d)")`: with `MSYS_NO_PATHCONV=1`, a plain `mktemp -d` path (`/tmp/...`)
   means nothing to `git` and `gh`, and the clone lands elsewhere. Read: README, package manager and lockfile,
   scripts (test, lint, typecheck, build), test framework and test folder, CI workflows,
   deploy workflow, default branch, the language of its issues.
2. Fill `templates/.factory/project.yaml` from what you found. Ask the user only what the code
   cannot tell: `owner` (how the bots address them), `language` (the language the bots write
   in), `timezone`, `bot_prefix` (see step 1), and a short `context` paragraph if the README is thin.
   Ask in the same message, with its default, for `large_diff_lines`: the PR size (in lines,
   generated files and lockfiles aside) above which the squad waits for them before release.
   1000 by default; leave the field out if they keep the default.
3. Copy `templates/.factory/policy.yaml` as is: tell the user it is theirs to edit.
4. Add `templates/.github/workflows/factory-guard.yml` and the two issue templates
   (`templates/.github/ISSUE_TEMPLATE/`). If `support_label` is not `support`, update the
   feedback template's label.
5. Show the files, then **ask** whether to open a PR on their repo with them
   (`chore: add agentic-squad profile`). The squad reads `.factory/` from the default branch,
   so the PR must be merged before step 6. The user merges it.

The profile is checked for real in step 6, when `render.sh` renders it inside the distro. To check it
earlier from Windows, use `uv run --no-project --with pyyaml python squad/render.py --project <clone> --out <tmp>`
(a bare `python3` is often the Microsoft Store shortcut, which fails). Without `uv`, skip this.

## 3. The distro

**Create it** (skip if it exists). `--no-launch` skips the interactive first-run user prompt: every
command here runs as root anyway.

```sh
wsl.exe --install -d Ubuntu-24.04 --name <distro> --no-launch
```

**Ship the install scripts** (committed files only, no local junk):

```sh
git archive --format=tar HEAD install | wsl.exe -d <distro> -u root -- \
  bash -c 'rm -rf /root/squad-install && mkdir -p /root/squad-install && tar -x -C /root/squad-install'
```

**Prepare it** with `install/wsl-setup.sh`: it enables systemd (the Orca service is a systemd
service) and, unless told otherwise, cuts the distro off from Windows (no `/mnt/c`, no Windows
programs), so the bots cannot read the user's files. Use `--no-harden` when the user refused
isolation in step 1. Then restart the distro, which applies `/etc/wsl.conf`:

```sh
wsl.exe -d <distro> -u root -- bash /root/squad-install/install/wsl-setup.sh          # or: ... wsl-setup.sh --no-harden
wsl.exe --terminate <distro>
wsl.exe -d <distro> -u root -- systemctl is-system-running                            # "running" (or "degraded") is fine
```

**Bootstrap it** (installs the packages, the `orca` user, Orca, Claude Code, RTK and the Orca service on
`127.0.0.1:6770`; takes a few minutes):

```sh
wsl.exe -d <distro> -u root -- bash -s <<'EOF'
cd /root/squad-install/install && NODE_MAJOR=<toolchain.node or empty> SQUAD_MODEL=<model> bash bootstrap.sh
EOF
```

It ends with "Orca is ready on 127.0.0.1:6770". Check `wsl.exe -d <distro> -u root -- sudo -iu orca orca-ide status`.
"Browser automation has no backend" is expected here.

**Keep the distro awake.** WSL stops a distro that has no open session after a minute or so, which
cuts the bots off. Ask the user (it changes their Windows session) to register a scheduled task that
opens a session at each logon, and starts it now. It runs for their user, with no administrator rights:

```sh
powershell.exe -NoProfile -ExecutionPolicy Bypass -File install/wsl-keepalive.ps1 -Distro <distro>
```

The same command with `-Remove` undoes it. If they refuse, fall back to a session that ends at the next
reboot or `wsl --shutdown` and must then be started again:

```sh
powershell.exe -NoProfile -Command "Start-Process wsl.exe -ArgumentList '-d','<distro>','-u','root','--','sleep','infinity' -WindowStyle Hidden"
```

Tell the user which one is running. If Orca can no longer reach the squad, the distro is stopped: start
the task again (`Start-ScheduledTask -TaskName 'agentic-squad keep-alive (<distro>)'`) or the fallback.

## 4. Pair this Orca with the distro

The pairing link is a secret: keep it inside one pipeline. `<name>` is the environment's name in
Orca (default: the distro's name).

```sh
link=$(wsl.exe -d <distro> -u root -- sudo -iu orca orca-ide pair --address 127.0.0.1 --json | grep -o 'orca://pair[^"]*' | head -n1) \
  && orca environment add --name <name> --pairing-code "$link"; unset link
orca status --environment <name>
```

`runtimeReachable: true` means it works.

## 5. The accounts (the user types, you watch)

**Claude.** Open a terminal:
`wsl.exe -d <distro> -u root -- sudo -iu orca orca-ide account add --agent claude`.
The user signs in in their browser (if none opens, the command prints a link for them to open on
Windows). Then select that account yourself, or the bots will fail with "Claude isn't signed in":
`... sudo -iu orca orca-ide account list --agent claude` to find it, then
`... sudo -iu orca orca-ide account select --agent claude --account <id>`.

**GitHub.** The bots act with a **fine-grained token limited to the one repo**. Ask the user to
create it at https://github.com/settings/personal-access-tokens/new with:
- Repository access: *Only select repositories* → the repo;
- Permissions: Contents, Issues, Pull requests: *Read and write*; Actions: *Read*;
- an expiry date that suits them.

Then open a terminal: `wsl.exe -d <distro> -u root -- sudo -iu orca bash /home/orca/gh-login.sh <repo>`.
The token is typed there, never shown. Check with `... sudo -iu orca gh auth status`.

If the repo belongs to a GitHub **organization**, the token may stay *Pending* until an owner approves
it: until then it reads the repo but cannot write, and `apply.sh` fails with a 403 when it creates the
labels (step 7). Ask the user to look at the token's status right after creating it, and to have an
owner approve it before going on.

## 6. The kit and the repo in the distro

Ship the kit as committed (no local junk), clone the repo, register it in Orca and render:

```sh
git archive --format=tar HEAD | wsl.exe -d <distro> -u root -- \
  bash -c 'rm -rf /home/orca/agentic-squad && mkdir -p /home/orca/agentic-squad && tar -x -C /home/orca/agentic-squad && chown -R orca:orca /home/orca/agentic-squad'
wsl.exe -d <distro> -u root -- bash -s <<'EOF'
sudo -iu orca bash -lc 'mkdir -p /home/orca/projects && { [ -d /home/orca/projects/<repo-name> ] || git clone https://github.com/<repo>.git /home/orca/projects/<repo-name>; } && orca-ide repo add --path /home/orca/projects/<repo-name>'
sudo -iu orca /home/orca/agentic-squad/squad/render.sh /home/orca/projects/<repo-name>
EOF
```

The clone lives in the distro's own filesystem, never under `/mnt/c`. The last command must print
"Rendered 10 bots…" and the foreman's name: `foreman`, or `<prefix>-foreman` with a `bot_prefix`.
Use that name below. It fails if `.factory/project.yaml` is not on the default branch yet: go back
to step 2.

## 7. The foreman, then the squad

1. Ask the user to create the first bot in Orca: **Bots → + → New bot**, named exactly as the foreman's name from step 6,
   computer **`<name>`** (the distro's environment, not this computer), agent Claude → Create.
2. Install its instructions: `wsl.exe -d <distro> -u root -- sudo -iu orca /home/orca/agentic-squad/squad/apply.sh`.
   It installs the foreman's SOUL and creates the labels. It ends with "bots to create first:"
   and exit code 2: that is expected, the foreman creates them next.
3. Hand over:
   ```sh
   orca orchestration send --on <name> --to bot:<foreman-name> --type handoff \
     --subject "Build the squad" --body "Build the squad, as your SOUL.md says."
   ```
4. The foreman offers 9 "Create bot" cards in Orca: the user accepts each one. The foreman then
   installs every SOUL and creates the 10 automations, and reports a table. Wait for it
   (`orca orchestration check`) and relay the table.

## 8. First run

Check the automations exist: `wsl.exe -d <distro> -u root -- sudo -iu orca orca-ide automations list`.

Then **offer** (ask first) to open a first issue with the "New topic" template, about a small
real problem in their repo. Within 3 minutes the PO bot picks it up and asks the user for a
Go / No-go in Orca. That is the squad working.

End with a short summary: the distro, the bots, where the human decides (Orca, "Needs you"),
that the squad only works while the computer is on and the distro awake, how to change the rules
(`.factory/policy.yaml`, then ask the foreman to "sync"), and the docs in `docs/`.
