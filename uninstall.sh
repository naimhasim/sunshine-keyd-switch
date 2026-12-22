#!/bin/sh
set -eu

[ "$(id -u)" -eq 0 ] || { echo "run: sudo sh uninstall.sh" >&2; exit 1; }

/usr/bin/rm -f /usr/local/bin/sunshine-keyd-switch \
            /usr/local/bin/sunshine-keyd-apply
/usr/bin/rm -rf /usr/local/share/sunshine-keyd
/usr/bin/rm -f /etc/sudoers.d/sunshine-keyd

if [ -f /etc/keyd/moonlight.conf.bak ]; then
  /usr/bin/mv -f /etc/keyd/moonlight.conf.bak /etc/keyd/moonlight.conf
  echo "Restored previous /etc/keyd/moonlight.conf from backup."
else
  /usr/bin/rm -f /etc/keyd/moonlight.conf /etc/keyd/moonlight.conf.new
  echo "Removed /etc/keyd/moonlight.conf (no install-time backup existed)."
fi

if /usr/bin/systemctl is-active --quiet keyd; then
  /usr/bin/keyd reload || echo "warning: keyd reload failed; check keyd status" >&2
fi

printf '%s\n' \
  'Removed sunshine-keyd-switch.' \
  'Manual steps left:' \
  '  1. Remove the global_prep_cmd entry from ~/.config/sunshine/sunshine.conf' \
  '  2. Restart your Sunshine user service' \
  '  3. Only if keyd is no longer used: sudo systemctl disable --now keyd'
