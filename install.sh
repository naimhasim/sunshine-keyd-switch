#!/bin/sh
set -eu

[ "$(id -u)" -eq 0 ] || { echo "run: sudo sh install.sh" >&2; exit 1; }

user="${SUDO_USER:-}"
case "$user" in
  ''|root) echo "run: sudo sh install.sh" >&2; exit 1 ;;
esac

[ -x /usr/bin/keyd ] || { echo "keyd not found: /usr/bin/keyd" >&2; exit 1; }
[ -x /usr/bin/mktemp ] || { echo "missing: /usr/bin/mktemp" >&2; exit 1; }
[ -x /usr/bin/cp ] || { echo "missing: /usr/bin/cp" >&2; exit 1; }

stage="$(cd "$(dirname "$0")" && pwd)"
share=/usr/local/share/sunshine-keyd

/usr/bin/install -d -m 0755 -o root -g root "$share"

# Profiles and client map: install once, keep local edits on reinstall.
[ -e "$share/macbook.conf" ] || /usr/bin/install -m 0644 -o root -g root "$stage/macbook.conf" "$share/macbook.conf"
[ -e "$share/windows.conf" ] || /usr/bin/install -m 0644 -o root -g root "$stage/windows.conf" "$share/windows.conf"
[ -e "$share/clients.conf" ] || /usr/bin/install -m 0644 -o root -g root "$stage/clients.conf" "$share/clients.conf"

# Binaries: always refreshed.
/usr/bin/install -m 0755 -o root -g root "$stage/sunshine-keyd-apply" /usr/local/bin/sunshine-keyd-apply
/usr/bin/install -m 0755 -o root -g root "$stage/sunshine-keyd-switch" /usr/local/bin/sunshine-keyd-switch

sudoers="$(/usr/bin/mktemp)"
trap '/usr/bin/rm -f "$sudoers"' EXIT
printf '%s ALL=(root) NOPASSWD: /usr/local/bin/sunshine-keyd-apply\n' "$user" > "$sudoers"
/usr/bin/visudo -cf "$sudoers"
/usr/bin/install -m 0440 -o root -g root "$sudoers" /etc/sudoers.d/sunshine-keyd

# Baseline: default/Windows profile until a client connects.
if [ -f /etc/keyd/moonlight.conf ] && [ ! -e /etc/keyd/moonlight.conf.bak ]; then
  /usr/bin/cp -p /etc/keyd/moonlight.conf /etc/keyd/moonlight.conf.bak
fi
/usr/bin/install -m 0644 -o root -g root "$share/windows.conf" /etc/keyd/moonlight.conf

if ! /usr/bin/systemctl is-active --quiet keyd; then
  /usr/bin/rm -f /run/keyd.socket /run/keyd.socket.lock
  /usr/bin/systemctl reset-failed keyd || true
  /usr/bin/systemctl start keyd
fi

/usr/bin/systemctl is-active keyd
