---
name: sunshine-keyd-switch
description: Install, configure, verify, or uninstall a Sunshine-driven per-client keyd keyboard profile switcher on a Linux host — maps the connecting Moonlight client (via SUNSHINE_CLIENT_NAME from Sunshine global_prep_cmd) to a keyd profile so e.g. a MacBook client gets Mac alt/meta while other clients get a Windows layout. Use when the user asks for client-specific remapping during Moonlight/Sunshine streaming, keyd profile switching per client, Mac modifiers on a PC keyboard while streaming, or mentions sunshine-keyd-switch.
compatibility: Linux with systemd, keyd at /usr/bin/keyd, Sunshine with global_prep_cmd and paired Moonlight clients; tested with keyd 2.6.0 and Sunshine 2026.914.
---

# sunshine-keyd-switch

Switch the active keyd profile to match the Moonlight client that connects to Sunshine.

## Hard rules

1. Read-only recon first; show the plan and wait for approval before writing anything.
2. Root steps are run by the human: hand over exact `sudo` commands (`sudo sh install.sh`, `sudo sh uninstall.sh`) and stop — never run them yourself unless explicitly told to.
3. Never make `/etc/keyd` or `/usr/local/share/sunshine-keyd` user/group-writable; keyd reloads run as root, a writable keyd dir is root-equivalent.
4. Client routing belongs in `clients.conf` data (glob -> profile, first match wins, keep `* windows` fallback); never hardcode client names in scripts.
5. Profile `[ids]` use vendor:product prefix `1209:0002`; keyd prefix-matches full vendor:product:uniq. Never write `1209:0002:*` — not a keyd wildcard.
6. The hook must always exit 0 so keyd failures never block a stream; do not change that.
7. If `global_prep_cmd` already exists in `sunshine.conf`, merge the entry into the existing JSON array; never add a second line.
8. Do not use log tailing, `ss` polling, or Sunshine API polling to detect clients; `global_prep_cmd` + `SUNSHINE_CLIENT_NAME` is the supported hook.

## Procedure

### 1. Preflight (read-only)
- Confirm `/usr/bin/keyd` exists and `systemctl is-active keyd` says `active`. Stop and report if missing.
- List `/etc/keyd/` and any existing `/etc/keyd/moonlight.conf`.
- Find the Sunshine user unit: `systemctl --user list-units '*unshine*'`.
- Read `~/.config/sunshine/sunshine.conf` for an existing `global_prep_cmd` line.
- List paired client names: `jq -r '.root.named_devices[].name' ~/.config/sunshine/sunshine_state.json`.
- Report findings to the human, then stop for approval.

### 2. Install
- Clone the repo, then hand over `sudo sh install.sh` for the human to run (as a normal user via `sudo`; the installer rejects root shells).
- Set or merge this entry in `~/.config/sunshine/sunshine.conf`:

```
global_prep_cmd = [{"do":"/usr/local/bin/sunshine-keyd-switch","undo":"/usr/local/bin/sunshine-keyd-switch windows"}]
```

- Restart the Sunshine user service with the unit name discovered in preflight.
- Note: the installer installs profiles only if absent and backs up an existing `/etc/keyd/moonlight.conf` once (`.bak`).

### 3. Configure mappings
- Root-owned `/usr/local/share/sunshine-keyd/clients.conf`: shell globs, first matching line wins, `#` comments, keep the `* windows` fallback line.
- Add a profile by dropping a root-owned `<profile>.conf` (mode 0644) in the share dir and adding a mapping line; no reinstall needed.
- Baseline/undo profile is `windows`; `macbook.conf` swaps `leftalt`/`leftmeta`.

### 4. Verify (must run both)
- Manual path:
  ```sh
  SUNSHINE_CLIENT_NAME=<client> /usr/local/bin/sunshine-keyd-switch
  cat /etc/keyd/moonlight.conf
  journalctl -u keyd -n 20
  ```
  Expect the mapped profile in `/etc/keyd/moonlight.conf` and `CONFIG: parsing` plus `DEVICE: match ... libvirtualhid Keyboard` in the keyd log. Then reset with `/usr/local/bin/sunshine-keyd-switch windows`.
- Real client test: connect and disconnect a paired Moonlight client while watching the Sunshine log for `CLIENT CONNECTED`, `Executing Do Cmd`, `CLIENT DISCONNECTED`, `Executing Undo Cmd`.
- Check `journalctl -t sunshine-keyd` is empty; the hook logs failures there.
- Only claim verified after the real client test.

### 5. Uninstall
- Human runs `sudo sh uninstall.sh`; it removes both binaries, the share dir, the sudoers rule, and restores or removes `/etc/keyd/moonlight.conf`.
- Then remind the human to: remove the `global_prep_cmd` entry from `sunshine.conf`, restart Sunshine, and optionally disable/remove keyd if unused.

## Failure notes

- A quick reconnect inside Sunshine's session grace period may skip the `undo` step.
- Unknown or unmatched clients fall through to `* windows`.
- The hook fires at app launch, not when browsing the app list.
- Concurrent clients share one keyboard, so the last app launch wins.
