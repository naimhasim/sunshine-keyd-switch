# sunshine-keyd-switch

You stream from a Linux PC running [Sunshine](https://github.com/LizardByte/Sunshine) to several Moonlight clients, and some of them are Macs. This repo switches the active [keyd](https://github.com/rvaiya/keyd) keyboard profile to match the client that connects. Nothing to remember at stream time — Sunshine runs the hook when an app launches and when the stream ends.

```
                   connecting client
              ┌─────────────┴─────────────┐
              │                           │
           MacBook                     Windows
              │                           │
        Option → ALT                 Win → META
        Cmd    → META                Alt → ALT
              │                           │
              ↓                           ↓
        needs swapping             already correct
```

## How it works

```
Moonlight client cert
  -> SUNSHINE_CLIENT_NAME        (set by Sunshine)
  -> global_prep_cmd             (sunshine.conf, at app launch)
  -> sunshine-keyd-switch        (writes no files, matches clients.conf)
  -> sunshine-keyd-apply         (root, via sudoers NOPASSWD)
  -> /etc/keyd/moonlight.conf -> keyd reload
```

1. Sunshine names the connecting client from its certificate and exports it as `SUNSHINE_CLIENT_NAME`.
2. At app launch, Sunshine runs the `global_prep_cmd` `do` hook: `/usr/local/bin/sunshine-keyd-switch`.
3. The hook matches `SUNSHINE_CLIENT_NAME` against `/usr/local/share/sunshine-keyd/clients.conf`; first matching glob line wins. On no match, an unreadable `clients.conf`, or an invalid name it falls back to `windows`. An argument on the command line is used directly as the profile with no lookup (the `undo` hook passes `windows`).
4. It calls `/usr/local/bin/sunshine-keyd-apply <profile>` via `sudo -n` (NOPASSWD rule in `/etc/sudoers.d/sunshine-keyd`).
5. The helper validates the profile name against `[A-Za-z0-9_-]+`, requires `/usr/local/share/sunshine-keyd/<profile>.conf` to exist, copies it to `/etc/keyd/moonlight.conf` as root 0644 via temp file + rename, and runs `keyd reload`.
6. When the stream ends, Sunshine runs the `undo` hook: `sunshine-keyd-switch windows`, restoring the baseline `windows` profile.

The hook always exits 0, logging failures to syslog with tag `sunshine-keyd`, so a keyd problem never blocks a stream.

## Requirements

- Linux with systemd
- `keyd` installed at `/usr/bin/keyd`
- Sunshine with `global_prep_cmd` support and paired Moonlight clients
- Tested on Omarchy (Arch) with keyd 2.6.0 and Sunshine 2026.914

Not Omarchy-only. Any systemd distro with keyd and Sunshine works; adjust paths only if your `/usr/bin` differs.

## Let an AI agent do it

Paste this into your AI agent and let it drive:

```text
Install and set up sunshine-keyd-switch on this machine.

1. Clone the repo if you're not already inside it: git clone https://github.com/naimhasim/sunshine-keyd-switch.git && cd sunshine-keyd-switch
2. Read SKILL.md in the repo and follow its runbook exactly.
3. Run the read-only preflight first and report the findings to me before changing anything.
4. Hand the sudo steps (sudo sh install.sh, sudo sh uninstall.sh) to me to run myself — never run them yourself.
5. Only call the setup verified after a real Moonlight client has been stream-tested, per SKILL.md.
```

## Install

```sh
git clone https://github.com/naimhasim/sunshine-keyd-switch.git sunshine-keyd-switch
cd sunshine-keyd-switch
sudo sh install.sh
```

Run it with `sudo` as a normal user (not a root login shell): `install.sh` takes the user from `$SUDO_USER` and rejects empty/`root`. The installer writes the two scripts and the sudoers rule (validated with `visudo -cf`, installed mode 0440) every time; profiles and `clients.conf` are written only if absent, so local edits survive reinstall. It backs up a pre-existing `/etc/keyd/moonlight.conf` to `/etc/keyd/moonlight.conf.bak` only if no backup exists yet, installs `windows.conf` as the baseline, and starts keyd if it is not active (clearing a stale `/run/keyd.socket` first).

Then add the hook to `~/.config/sunshine/sunshine.conf`:

```
global_prep_cmd = [{"do":"/usr/local/bin/sunshine-keyd-switch","undo":"/usr/local/bin/sunshine-keyd-switch windows"}]
```

If a `global_prep_cmd` line already exists, merge the entry into the existing JSON array instead of adding a second line — keep your other entries.

Restart the Sunshine user service:

```sh
systemctl --user restart app-dev.lizardbyte.app.Sunshine.service
```

If that unit name is not found, list yours with `systemctl --user list-units '*unshine*'` (package and Flatpak builds use different unit names).

## Configure

### Find your client names

`clients.conf` matches on the client names Sunshine knows, so look yours up first:

```sh
jq -r '.root.named_devices[].name' ~/.config/sunshine/sunshine_state.json
```

or check the Sunshine web UI under Pin/Paired Clients.

### `clients.conf`

`/usr/local/share/sunshine-keyd/clients.conf` maps client names to profiles. Shell globs on the left, profile name on the right; the first matching line wins; `#` starts a comment; blank lines are skipped. Names are matched against the whole `SUNSHINE_CLIENT_NAME`, so globs do their own prefix/suffix work.

Default contents:

```
macbook    macbook
*          windows
```

Add your own names using the values from the lookup above:

```
pixel         android     # literal name
macbook*      macbook     # prefix glob
steamdeck     windows     # explicit
*             windows     # default, keep this line
```

### Profiles

Profiles live at `/usr/local/share/sunshine-keyd/<profile>.conf` and are plain keyd config files copied verbatim to `/etc/keyd/moonlight.conf`. Add a profile by dropping a new file there (root-owned, mode 0644) and pointing a `clients.conf` line at it; no reinstall needed.

- `macbook.conf` swaps `leftalt` and `leftmeta` (Mac layout on a PC keyboard).
- `windows.conf` is the baseline: `[ids]` plus an empty `[main]`.

The `undo` command in `sunshine.conf` is hardcoded to `windows`. If your baseline is a different profile, change that argument to match — renaming `windows` means editing that hook line.

### Device ID `1209:0002`

Both profiles use `[ids]` `1209:0002` — the vendor/product ID of Sunshine's virtual HID keyboard.

keyd treats a shorter ID as a prefix match against the full `vendor:product:uniq` device ID, so `1209:0002` matches whichever device UID that build assigns. That is why no machine- or version-specific UID is committed here.

If a different Sunshine or keyd build does not match, find the logged ID during an active stream:

```sh
journalctl -u keyd | grep 'match.*libvirtualhid'
```

Put the `vendor:product` shown there into `[ids]` in both profiles (`macbook.conf` and `windows.conf`).

Do not write `1209:0002:*`: `*` is not a keyd wildcard there and it will not match.

## Verify

Check active config and service state:

```sh
cat /etc/keyd/moonlight.conf
systemctl status keyd
```

Watch Sunshine's hooks during a connect/disconnect:

```sh
journalctl --user -u app-dev.lizardbyte.app.Sunshine.service -f | grep -E 'CLIENT CONNECTED|DISCONNECTED|Executing Do Cmd|Executing Undo Cmd'
```

Switch failures are logged by the hook (it always exits 0):

```sh
journalctl -t sunshine-keyd
```

Quick manual test of the switch path without a real client, then reset:

```sh
SUNSHINE_CLIENT_NAME=macbook /usr/local/bin/sunshine-keyd-switch
cat /etc/keyd/moonlight.conf
/usr/local/bin/sunshine-keyd-switch windows
```

A real client test is the only full end-to-end check — it exercises `SUNSHINE_CLIENT_NAME` and `global_prep_cmd` end to end.

## Security and permissions

- `/etc/sudoers.d/sunshine-keyd` grants NOPASSWD only for `/usr/local/bin/sunshine-keyd-apply`, nothing else.
- `sunshine-keyd-apply` accepts only profiles matching `[A-Za-z0-9_-]+` that already exist as root-owned files in `/usr/local/share/sunshine-keyd`.
- Profile files, the share directory, and the active `/etc/keyd/moonlight.conf` are root-owned and not writable by the user.
- The helper writes via a new file plus rename, so `/etc/keyd/moonlight.conf` is never half-written.
- The hook exits 0 on failure (logging to syslog), so a keyd problem never blocks or aborts a stream.
- Never make `/etc/keyd` or `/usr/local/share/sunshine-keyd` group- or user-writable: a writable keyd dir means arbitrary keyboard remapping as root on reload.

## Limitations

- The hook fires at app launch, not when browsing Sunshine's app list: the profile changes once a stream starts.
- A quick reconnect inside Sunshine's session grace period may skip the `undo` step, leaving the previous profile until the next switch.
- Clients that match no `clients.conf` line (or an unknown client name) get the default `windows` profile.

## Uninstall

Run the script from the repo clone (or copy it anywhere; it needs no sibling files):

```sh
sudo sh uninstall.sh
```

It removes `/usr/local/bin/sunshine-keyd-switch`, `/usr/local/bin/sunshine-keyd-apply`, `/usr/local/share/sunshine-keyd/` (including any custom profiles and `clients.conf`), and `/etc/sudoers.d/sunshine-keyd`.

For keyd it restores `/etc/keyd/moonlight.conf` from `/etc/keyd/moonlight.conf.bak` if that backup exists, otherwise removes `/etc/keyd/moonlight.conf` (and any stale `/etc/keyd/moonlight.conf.new`). If keyd is active it runs `keyd reload`. The `.bak` file is only created when an `/etc/keyd/moonlight.conf` already existed at install time; without one there is nothing to restore and the generated file is removed.

Manual steps the script cannot do:

1. Remove the `global_prep_cmd` entry from `~/.config/sunshine/sunshine.conf` (remove the whole line if ours was the only entry).
2. Restart the Sunshine user service, e.g. `systemctl --user restart app-dev.lizardbyte.app.Sunshine.service`.
3. Optional, only if keyd is no longer used elsewhere: `sudo systemctl disable --now keyd`, and on Arch/Omarchy `sudo pacman -Rns keyd`.

Sunshine and keyd packages themselves are otherwise untouched.

## License

MIT — see [LICENSE](LICENSE).
