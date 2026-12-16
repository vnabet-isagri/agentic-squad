# Changelog

Notable changes to agentic-squad. The kit follows [semantic versioning](https://semver.org/)
from its first release.

## Unreleased

### Added
- The kit: ten bots (foreman, discovery, po, spec, spec-review, gatekeeper, tests, dev, review,
  release), their scheduled automations and labels, rendered for any repo from a
  `.factory/project.yaml` profile and a `.factory/policy.yaml` policy.
- The `install-squad` skill: the whole install from Orca, with the user only signing in. It creates a
  dedicated WSL2 distro or reuses an existing one.
- `squad/update.sh` reads its updates from this fork (`vnabet-isagri/agentic-squad`).
- `install/bootstrap.sh`: an Ubuntu 24.04 WSL2 distro running Orca headless on 127.0.0.1:6770 (not Orca's default 6768, which the Windows Orca app uses).
- `install/wsl-setup.sh`: turns on systemd in a WSL2 distro and, unless told otherwise, cuts it off from
  Windows (no `/mnt/c`, no Windows programs).
- `install/wsl-keepalive.ps1`: a per-user scheduled task that keeps the distro awake, so the squad
  keeps running when no terminal is open.
- A model and a reasoning effort per bot and per worker, in `.factory/project.yaml`: `models:` and
  `efforts:` for a bot's scheduled runs, `workers:` (and `worker_model:` as their default) for the
  workers the spec, tests, dev and release bots start. All are optional and default to `model` and
  the agent's default effort. The template runs everything on Sonnet: the bots that hand work to a
  worker (spec, tests, dev) and release at medium effort, the bots that do the work themselves at
  high, and the workers at high (release's, which only tags, at low).
- A docs page, "Local install on WSL2".
- `.gitattributes`: shell scripts are always checked out with LF line endings.
- The `factory-guard` CI check: each bot stays in its lane. On a squad branch, a commit without
  a `Factory-Role` trailer is held to the dev's lane.
- Updates: ask the foreman to "update". `squad/update.sh` compares the installed kit with the
  latest version, and installs it after your Go, keeping the old one as a backup.
- Very experimental: `orca-board/`, an Orca panel that shows the squad's topics station by
  station, the bot on each one, and the topics waiting for you. Not part of the install.
- Bot name prefixes, for several squads in one distro (`bot_prefix`).
- A configurable size above which a PR waits for a human (`large_diff_lines`, 1000 by default).
- The website and docs, at https://agentic-squad.yoandev.co.
- An avatar for each bot (`squad/bots/<bot>/avatar.png`), to use as its picture in Orca.
- A docs page for each bot: what wakes it up, what it may change, who it hands over to and
  when it asks for you.
