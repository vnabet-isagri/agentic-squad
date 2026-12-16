#!/usr/bin/env bash
# Prepare an Ubuntu 24.04 system (a WSL2 distro) to run Orca headless for an agentic squad.
# The Orca service listens on 127.0.0.1 only: nothing is exposed on the network.
# Idempotent: run it as many times as you like.
#
# Usage (as root, inside the WSL2 distro):
#   bash bootstrap.sh
#
# Options (environment variables):
#   SQUAD_MODEL   default model for every agent        (default: claude-opus-5-5)
#   NODE_MAJOR    install this Node.js major version   (default: none)
#   EXTRA_APT     extra apt packages for your stack    (default: none)
set -euo pipefail

ORCA_VERSION="1.4.308"
ORCA_SHA256_X64="c26a4e9a168b1d57b18cf6de91e39fe30b6225bca68c266c59e4e8e6e48e55ad"
ORCA_SHA256_ARM64="81a13ab80d1de43b91ccc1bb713c7da0c431f8d058603a1eb78ebb6e870a23b2"
# RTK shortens command output before it reaches the agent (fewer tokens). The Apache-2.0 edition
# (rtk-oss) has all the filters and the hook; the proxy daemon and the pipeline engine are not needed.
RTK_VERSION="1.4.0"
RTK_SHA256_X64="73a40ba6c7a1c4d2dc92f59976dfb043203e52d714d20efc906297a254a7a838"
RTK_SHA256_ARM64="0e36be83aaffe3e7d035547b5c7bd496c27c9b1d0956353ed47fcae39f9f3f08"
ORCA_USER="orca"
# Not Orca's default (6768): the Windows Orca app listens there itself, and a client would mix the two up.
ORCA_PORT="6770"
ORCA_BIND="127.0.0.1"
SQUAD_MODEL="${SQUAD_MODEL:-claude-opus-5-5}"
NODE_MAJOR="${NODE_MAJOR:-}"
EXTRA_APT="${EXTRA_APT:-}"

log() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }

[ "$(id -u)" -eq 0 ] || { echo "Run me as root." >&2; exit 1; }
# The Orca service is a systemd user service: without systemd, nothing below would work.
[ -d /run/systemd/system ] || {
  echo "systemd is not running. In WSL2, add this to /etc/wsl.conf, then run 'wsl --terminate <distro>':" >&2
  printf '  [boot]\n  systemd=true\n' >&2
  exit 1
}
export DEBIAN_FRONTEND=noninteractive

# --- 1. System packages ------------------------------------------------------
log "System packages"
apt-get update -qq
# shellcheck disable=SC2086 # EXTRA_APT is a list of package names
apt-get install -y -qq ca-certificates curl git jq unzip gnupg build-essential python3 python3-yaml $EXTRA_APT >/dev/null

# --- 2. Node.js (only if the project needs it) -------------------------------
if [ -n "$NODE_MAJOR" ]; then
  if ! command -v node >/dev/null || [ "$(node -p 'process.versions.node.split(".")[0]')" != "$NODE_MAJOR" ]; then
    log "Node.js $NODE_MAJOR"
    curl -fsSL "https://deb.nodesource.com/setup_${NODE_MAJOR}.x" | bash - >/dev/null
    apt-get install -y -qq nodejs >/dev/null
  fi
  corepack enable >/dev/null 2>&1 || npm install -g corepack >/dev/null
fi

# --- 3. GitHub CLI -----------------------------------------------------------
if ! command -v gh >/dev/null; then
  log "GitHub CLI"
  install -d -m 0755 /etc/apt/keyrings
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg -o /etc/apt/keyrings/githubcli-archive-keyring.gpg
  chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
    > /etc/apt/sources.list.d/github-cli.list
  apt-get update -qq && apt-get install -y -qq gh >/dev/null
fi

# --- 4. A dedicated user (Orca never runs as root) ---------------------------
if ! id "$ORCA_USER" >/dev/null 2>&1; then
  log "User $ORCA_USER"
  useradd --create-home --shell /bin/bash "$ORCA_USER"
fi
loginctl enable-linger "$ORCA_USER"   # the user service survives logouts
ORCA_UID="$(id -u "$ORCA_USER")"
as_orca() {
  sudo -iu "$ORCA_USER" env XDG_RUNTIME_DIR="/run/user/$ORCA_UID" \
    DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$ORCA_UID/bus" \
    PATH="/home/$ORCA_USER/.local/bin:/opt/orca-server/bin:/usr/local/bin:/usr/bin:/bin" bash -lc "$1"
}
for _ in $(seq 1 20); do [ -S "/run/user/$ORCA_UID/bus" ] && break; sleep 0.5; done

# --- 5. Orca server (pinned version, checked checksum) -----------------------
installed="$(cat /opt/orca-server/.version 2>/dev/null || true)"
if [ "$installed" != "$ORCA_VERSION" ]; then
  log "Orca server v$ORCA_VERSION"
  case "$(uname -m)" in
    x86_64)  arch=x64;   sha="$ORCA_SHA256_X64" ;;
    aarch64) arch=arm64; sha="$ORCA_SHA256_ARM64" ;;
    *) echo "Unsupported architecture: $(uname -m)" >&2; exit 1 ;;
  esac
  tmp="$(mktemp -d)"
  curl -fsSL -o "$tmp/orca.tar.gz" \
    "https://github.com/stablyai/orca/releases/download/v$ORCA_VERSION/orca-server-linux-$arch.tar.gz"
  echo "$sha  $tmp/orca.tar.gz" | sha256sum --check --quiet
  rm -rf /opt/orca-server && mkdir -p /opt/orca-server
  tar -xzf "$tmp/orca.tar.gz" -C /opt/orca-server --strip-components=1
  echo "$ORCA_VERSION" > /opt/orca-server/.version
  rm -rf "$tmp"
fi
ln -sf /opt/orca-server/bin/orca-ide /usr/local/bin/orca-ide   # on Linux the CLI is orca-ide

# gh-login.sh, copied next to this script, goes to the orca user's home (run there as that user).
here="$(cd "$(dirname "$0")" && pwd)"
if [ -f "$here/gh-login.sh" ]; then
  install -o "$ORCA_USER" -g "$ORCA_USER" -m 0755 "$here/gh-login.sh" "/home/$ORCA_USER/gh-login.sh"
fi

# --- 6. Claude Code, for the orca user ---------------------------------------
if ! as_orca 'command -v claude' >/dev/null 2>&1; then
  log "Claude Code"
  as_orca 'curl -fsSL https://claude.ai/install.sh | bash' >/dev/null
fi
# Default model for every bot and worker, merged into settings.json (Orca writes its hooks there too).
# Plain `sudo -u ... bash -c` keeps the nested quotes intact.
sudo -u "$ORCA_USER" -H env SQUAD_MODEL="$SQUAD_MODEL" bash -c \
  'mkdir -p "$HOME/.claude"; f="$HOME/.claude/settings.json"; [ -f "$f" ] || echo "{}" > "$f"; tmp=$(mktemp) && jq --arg m "$SQUAD_MODEL" ".model = \$m" "$f" > "$tmp" && mv "$tmp" "$f"'

# --- 7. RTK: shorter command output for Claude Code (pinned version, checked checksum) ---
if [ "$(rtk --version 2>/dev/null || true)" != "rtk $RTK_VERSION" ]; then
  log "RTK v$RTK_VERSION"
  case "$(uname -m)" in   # the architecture was already checked with Orca's
    x86_64)  target=x86_64-unknown-linux-musl;  sha="$RTK_SHA256_X64" ;;
    aarch64) target=aarch64-unknown-linux-musl; sha="$RTK_SHA256_ARM64" ;;
  esac
  tmp="$(mktemp -d)"
  curl -fsSL -o "$tmp/rtk.tar.gz" \
    "https://github.com/rtk-ai/rtk/releases/download/v$RTK_VERSION/rtk-oss-$target.tar.gz"
  echo "$sha  $tmp/rtk.tar.gz" | sha256sum --check --quiet
  tar -xzf "$tmp/rtk.tar.gz" -C "$tmp" rtk
  install -m 0755 "$tmp/rtk" /usr/local/bin/rtk   # on every user's PATH: the hook calls it by name
  rm -rf "$tmp"
fi
# Register RTK's hook in Claude Code's settings.json. It adds to the hooks Orca wrote and changes
# nothing when it is already there. Telemetry stays off (it is opt-in).
sudo -u "$ORCA_USER" -H bash -c 'rtk init -g --agent claude --auto-patch </dev/null' >/dev/null

# --- 8. Orca service (listens on 127.0.0.1 only) -----------------------------
log "Orca service on $ORCA_BIND:$ORCA_PORT"
as_orca "orca-ide serve service install --port $ORCA_PORT --bind $ORCA_BIND --pairing-address $ORCA_BIND --command /opt/orca-server/bin/orca-ide"
for _ in $(seq 1 30); do as_orca 'orca-ide status' >/dev/null 2>&1 && break; sleep 2; done
as_orca 'orca-ide serve service status; orca-ide status' || true

log "Done"
cat <<MSG
Orca is ready on $ORCA_BIND:$ORCA_PORT. Still to do, as the $ORCA_USER user (the install-squad skill walks you through it):
  - Claude account:  sudo -iu $ORCA_USER orca-ide account add --agent claude, then account select
  - GitHub token:    sudo -iu $ORCA_USER bash ~/gh-login.sh <owner/repo>
  - Pair your Orca:  sudo -iu $ORCA_USER orca-ide pair --address $ORCA_BIND
MSG
