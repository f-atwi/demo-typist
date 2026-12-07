# demo-typist (CLI: `democtl`)

## What it is

A hotkey-driven tool that types a prepared list of shell commands into the focused window with human-like timing, for recording demos. Press one key per command; the audience sees natural typing and you never mistype.

## Requirements

- Ubuntu 24.04 or 26.04, GNOME on Wayland
- US keyboard layout
- ydotool 1.0.4
- your user in the `input` group (install does not do this; `democtl doctor` prints the command)

## Install

```bash
git clone <this repo> demo-typist
cd demo-typist
./democtl install        # add --yes to skip the prompt, --force to override conflicting shortcuts, --remove-legacy to drop old demo-* shortcuts
./democtl doctor
./democtl doctor --typing-test
```

`install --yes` skips the confirmation prompt only: it still runs `sudo` (needs a terminal or cached credentials). Old `demo-*` GNOME shortcuts are never removed silently: with `--yes` they are skipped (and a note is printed); `--remove-legacy` removes them without asking; plain `install` lists each one (name, command, binding) and asks. If a leftover one uses the same key as a new hotkey, install reports the conflict and stops.

Optionally put it on your PATH: `ln -s "$PWD/democtl" ~/.local/bin/democtl`.

## Make your own pack

```bash
democtl new-pack ~/packs/mine
democtl use ~/packs/mine
```

`cmds.txt` has one command per line:

- `#` comment lines and blank lines are skipped
- `{tab}` and `{tab2}` press Tab once or twice (completion)
- `{{text}}` is inserted instantly (pasted) instead of typed
- a `@skip ` prefix types the command but comments it out, so it is not executed

`pack.conf` (optional, `name=value` lines): `name=` display name, `stop-command=` shell command run by the stop hotkey.

## Hotkeys

| Key | Action |
|---|---|
| F5 | pick a command |
| F6 | reset to the first command |
| F7 | back (mid-typing: wipe the line with Ctrl+U and retype) |
| F8 | play / pause |
| F9 | next command |
| F10 | repeat the last command |
| `<Super>F4` | run the pack's `stop-command` (bound only if the pack defines it) |

Change one with `democtl config KEY_NEXT <accelerator>`, e.g. `democtl config KEY_NEXT '<Super>n'`. Hotkeys are re-registered automatically; if the new key conflicts with another shortcut, the conflict is reported and the old key is kept.

## Configuration

File: `~/.config/demo-typist/config`. Use `democtl config` to list, `democtl config NAME` to read, `democtl config NAME value` to set.

| Name | Default | Meaning |
|---|---|---|
| MODE | type | `type` types keys, `clip` pastes via clipboard, `print` just prints the command |
| TYPIST_MS | 85 | average delay between keystrokes in ms |
| NOTIFY | 1 | desktop notifications on/off |
| KEY_PICK | F5 | pick hotkey |
| KEY_RESET | F6 | reset hotkey |
| KEY_BACK | F7 | back hotkey |
| KEY_PAUSE | F8 | play/pause hotkey |
| KEY_NEXT | F9 | next hotkey |
| KEY_AGAIN | F10 | repeat hotkey |
| KEY_STOP | `<Super>F4` | stop-command hotkey |

The `DEMO_MODE` environment variable overrides MODE for one run.

## Modify

- code: the cloned repo
- config: `~/.config/demo-typist/config`; the active pack path is in `~/.config/demo-typist/pack`
- state (position, manifest): `~/.local/state/demo-typist/`

Editing a pack's `cmds.txt` takes effect immediately. A change to `stop-command` in `pack.conf` only applies after `democtl use <dir>`.

## Revert

`democtl uninstall` removes what install added. `--purge` also deletes config and state; `--apt` also removes the apt packages (kept by default). A pre-existing udev rule, systemd unit or profile line is left alone. Old `demo-*` shortcuts that were replaced are not restored.

## Troubleshooting

- Run `democtl doctor`; it reports problems and the fix command.
- Not in the `input` group: run the command doctor prints, then log out and in.
- A key sometimes never types: run `democtl doctor --typing-test`.
- Shortcut conflicts at install: review them, then `democtl install --force` (or `--remove-legacy` for old `demo-*` shortcuts).
- If you move the repo, re-run `democtl install` (doctor flags stale paths). Avoid `%` in the repo path.

## Security note

`stop-command` in a pack's `pack.conf` runs arbitrary shell through a hotkey. Read a colleague's pack before using it.

The udev rule gives every member of the `input` group access to `/dev/uinput`, which means the ability to inject keystrokes into the session.

## License

democtl is free software, licensed under the GNU General Public License, version 3 or (at your option) any later version. See [LICENSE](LICENSE).

Copyright (C) 2026 Fouad Atwi
