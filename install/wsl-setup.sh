#!/usr/bin/env bash
# Configure a WSL2 distro to host the squad: enable systemd and, unless you refuse, cut the
# distro off from Windows so the bots cannot read your files or run your programs.
# Idempotent. Existing settings in /etc/wsl.conf (default user, hostname...) are kept.
#
# Usage (as root, inside the WSL2 distro, before bootstrap.sh):
#   bash wsl-setup.sh               # systemd + isolation from Windows (a distro dedicated to the squad)
#   bash wsl-setup.sh --no-harden   # systemd only (a distro you also use for other things)
#
# What isolation changes (for the whole distro):
#   [automount] enabled=false             C:\ is no longer mounted under /mnt/c
#   [interop] enabled=false               no running Windows programs from Linux
#   [interop] appendWindowsPath=false     Windows folders are not added to PATH
#
# Then restart the distro from Windows:  wsl --terminate <distro>
#
# WSL_CONF=<file> edits that file instead of /etc/wsl.conf (used by the kit's tests).
set -euo pipefail

CONF="${WSL_CONF:-/etc/wsl.conf}"
harden=1
for arg in "$@"; do
  case "$arg" in
    --no-harden) harden=0 ;;
    *) echo "usage: wsl-setup.sh [--no-harden]" >&2; exit 1 ;;
  esac
done

# Root is only needed to write the real /etc/wsl.conf (WSL_CONF points the script at another file, for tests).
[ -n "${WSL_CONF:-}" ] || [ "$(id -u)" -eq 0 ] || { echo "Run me as root." >&2; exit 1; }

# set_conf <section> <key> <value>: set key = value in [section], creating either if missing.
set_conf() {
  local section="$1" key="$2" value="$3" tmp
  [ -f "$CONF" ] || : > "$CONF"
  tmp="$(mktemp)"
  awk -v sec="[$section]" -v key="$key" -v val="$value" '
    function trim(s) { gsub(/^[ \t\r]+|[ \t\r]+$/, "", s); return s }
    function flush() { for (; blanks > 0; blanks--) print "" }
    {
      t = trim($0)
      if (t == "") { blanks++; next }           # blank lines wait, so a new key lands before them
      any = 1
      if (t ~ /^\[/) {                          # a section header
        if (insec && !done) { print key "=" val; done = 1 }
        flush()
        insec = (t == sec); if (insec) seen = 1
      } else {
        flush()
        if (insec && !done) {
          split(t, kv, "=")
          if (trim(kv[1]) == key) { print key "=" val; done = 1; next }
        }
      }
      print
    }
    END {
      if (seen && !done) print key "=" val
      flush()
      if (!seen) { if (any) print ""; print sec; print key "=" val }
    }' "$CONF" > "$tmp"
  cat "$tmp" > "$CONF"; rm -f "$tmp"
}

set_conf boot systemd true
echo "✅ systemd enabled"
if [ "$harden" -eq 1 ]; then
  set_conf automount enabled false
  set_conf interop enabled false
  set_conf interop appendWindowsPath false
  echo "✅ isolated from Windows (no /mnt/c, no interop)"
else
  echo "⚠️  Not isolated from Windows: the bots run as the 'orca' user but can read /mnt/c with your Windows rights."
fi

echo
echo "Now restart the distro from Windows so this takes effect:  wsl --terminate <distro>"
