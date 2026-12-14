# Troubleshooting

Problems met while building and running the kit, and their fix.

## The bots fail with "Claude isn't signed in"
The Claude account was added but not **selected**: Orca stays on its `system` account.
`sudo -iu orca orca-ide account select --agent claude --account <id>`.

## `apply.sh` fails with a 403 when it creates the labels
The token reads the repo but cannot write. If the repo belongs to a GitHub organization, the token
is probably still *Pending*: an owner must approve it (the token's page says so). Then run
`apply.sh` again; there is no need to create a new token.

## An automation never runs, and nothing says why
Its precheck exits non-zero, so the run is skipped silently. Run the precheck by hand as the
`orca` user (`orca-ide automations show <id>` prints it). Common causes: `gh` is not signed in for
the `orca` user, or the label in the precheck does not exist on the repo.

## The release is tagged but GitHub Pages refuses to deploy
The `github-pages` environment only accepts the default branch. Allow tags:
`gh api -X POST repos/<repo>/environments/github-pages/deployment-branch-policies -f name='v*' -f type=tag`.

## `render.sh` says `.factory/project.yaml` is missing
The squad reads the profile from the **default branch**. Merge the profile PR, then run it again.

## `orca-ide status` reports "Browser automation has no backend"
Expected: the headless Orca package has no built-in browser. The squad does not need it.

## On Linux the CLI is `orca-ide`, not `orca`
GNOME's screen reader already owns `/usr/bin/orca`.

## The squad stops answering, and Orca cannot reach it
WSL stopped the distro because no session was open. Start the keep-alive again (see
[Local install on WSL2](wsl2.md#keep-the-distro-awake)): the Orca service comes back by itself.
An install made with the old port 6768 reports "unexpected E2EE handshake frame" instead: the
connection reached your Windows Orca app, which listens on that port.

## `bootstrap.sh` says "systemd is not running"
Add `[boot]` and `systemd=true` to `/etc/wsl.conf` in the distro (`install/wsl-setup.sh` does it),
then run `wsl --terminate <distro>` from Windows and start it again.

## A script fails with `\r: command not found`
It was checked out with Windows line endings. The kit's `.gitattributes` forces LF for `*.sh`:
pull the latest kit, or run `git add --renormalize .` in your clone.

## A `wsl.exe` command uses the wrong value, or a Linux path turns into `C:/Program Files/Git/...`
`wsl.exe` expands `$` and `~` before your command runs, and Git Bash rewrites Linux paths. Send a
script on stdin and start with `export MSYS_NO_PATHCONV=1`: see
[Running commands in the distro](wsl2.md#running-commands-in-the-distro).

## `/mnt/c` is empty
Expected on a distro set up with `install/wsl-setup.sh`: the Windows drive is not mounted, so the
bots cannot read your files. Send files with `git archive ... | wsl.exe ...`.

## Agents are slow, or the distro runs out of memory
WSL gives the distro a share of your RAM. Set `memory=8GB` (or more) under `[wsl2]` in
`%UserProfile%\.wslconfig`, then run `wsl --shutdown`. It applies to all your distros.

## Nested quotes break with `sudo -iu`
`sudo -i` runs a login shell that re-parses the command. For commands with nested quotes, use
`sudo -u orca -H bash -c '...'`.
