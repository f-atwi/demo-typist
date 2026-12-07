# demo-typist: shareable packaging design

Status: draft for approval. Chosen approach: A (git repo + `democtl` script).

## Intent and why
Fouad's demo-recording toolkit (hotkey-driven, human-looking typing of a prepared command list) works on his machine only. Team members should be able to install it, point it at their own command list, tweak it, and fully revert it, without reading the source.

Assumption (not yet confirmed): teammates record their own demos with their own commands, so the engine and the content must be separate.

## Goals
- One command installs everything; one command removes everything it added.
- Content (a "pack": any folder with a `cmds.txt`, plus optional outline and helper scripts) is separate from the engine. The tool ships no demo content of its own, only a tiny generic example.
- Settings are changed in one config file or via `democtl config`, not by editing scripts.
- `democtl doctor` tells a user why it isn't working (including per-key typing check).
- Safe to re-run install (idempotent) and to adopt Fouad's existing install.

## Non-goals
- X11, KDE, macOS or Windows support; a GUI; auto-update (`git pull` is the update path).
- `.deb`/snap/pip packaging (can come later).
- Fixing the "1 key dropped by ydotool" issue; `doctor` only detects and reports it.
- A hosted pack registry.

## Anti-goals
- After `uninstall`, anything still changed on the machine (except apt packages, unless asked).
- Needing sudo for anything beyond the udev rule and apt installs (group changes are left to the user).
- Silently overwriting a user's own GNOME custom shortcuts.

## Constraints
- Ubuntu 24.04/26.04, GNOME on Wayland, US keyboard layout, ydotool 1.0.4 (apt).
- Bash + Python 3 stdlib only; no new dependencies.
- Typing hotkeys: F5 pick from list, F6 reset, F7 back/restart statement, F8 play/pause, F9 next, F10 repeat (defaults, configurable).

## Approaches considered
- **A. Git repo + `democtl` (chosen by Fouad).** Transparent, easy to modify, manifest-based revert. No auto-update.
- B. `.deb`: clean system-level removal but per-user parts (hotkeys, service) still need a user step; needs a package repo.
- C. pipx/uv Python package: easy updates but still needs sudo for udev and gives little over A.
- D. Snap: key injection and dconf writes don't fit the sandbox.

## Design

### Layout
```
demo-typist/
  democtl                  # CLI entry point (bash)
  lib/demo.sh              # engine: next/prev/back/again/reset/pick/toggle/show
  lib/typist.py            # human-like typing
  config.example           # documented defaults
  example-pack/            # tiny generic pack for first run and as a starter
  README.md
  tests/
```
Per-user files (outside the repo):
- `~/.config/demo-typist/config`: key=value settings (typing speed, mode type|clip|print, notifications on/off, key bindings).
- `~/.config/demo-typist/pack`: the path of the active pack (a folder anywhere on disk).
- `~/.local/state/demo-typist/`: position index, pause flag, notification id, and `manifest` (everything install changed).

### Pack format
A pack is any directory containing `cmds.txt`. It can live anywhere (its own repo, a team repo, `~/demo`); the tool never copies or moves it and has no special packs directory.
- `cmds.txt` (required): same syntax as today (`{tab}`, `{tab2}`, `{{paste}}`, `@skip`).
- `outline.md`, `vm-scripts/` (optional, not interpreted).
- `pack.conf` (optional): `name=`, and `stop-command=` (e.g. the hook-VM stop). A hotkey for stop-command is bound only if the pack defines it (default key Super+F4).

### democtl commands
- `install`: installs apt deps (ydotool, wl-clipboard, libnotify-bin, zenity), writes the udev rule (sudo, only step needing it), writes the ydotoold user service, adds the YDOTOOL_SOCKET line to `~/.profile`, registers hotkeys in gsettings, creates default config and points the active pack at `example-pack`. Records each change in the manifest. Prints what it will do and asks first; `--yes` skips.
- `uninstall`: reads the manifest and reverses each recorded change (udev rule with sudo, service, profile line, only the hotkey entries it created). `--purge` also removes config and state. Does not remove apt packages unless `--apt`.
- `doctor`: checks session type, GNOME, `us` layout, ydotoold active, /dev/uinput access, hotkeys present and matching config, and an optional `--typing-test` that types 0-9 and the letters into a throwaway window and reports any dropped key.
- `use <dir>`: make that folder the active pack and reset position.
- `new-pack <dir>`: create a starter pack (copy of `example-pack`) at the given path.
- `config [key [value]]`: show or set a setting; changing a key binding re-registers hotkeys.
- `status`: active pack, position, mode, whether paused.
- `show`, `reset`, `jump N`: pass-throughs to the engine for terminal use.

### Behaviours kept from today
F7 mid-typing wipes the line (Ctrl+U) and retypes the statement; F5 opens a zenity list marking the next statement; jump numbers match `show`; notifications on by default.

### Existing install
`install` detects existing `demo-*` custom keybindings and the ydotoold service and replaces the keybindings with its own. The `~/demo` directory is left untouched; after install, `democtl use ~/demo` makes it the active pack (it already has a `cmds.txt`).

### Hotkey ownership
Installer only edits the `custom-keybindings` list entries whose path starts with `demo-typist-`; it never rewrites other entries. If a chosen key is already bound in GNOME, `install` and `config` warn and list the conflict.

## Testing
Tests run with a temp `$HOME` and a stub `gsettings`/`sudo`/`apt-get` on PATH: install then uninstall leaves the temp tree unchanged; install twice is a no-op; `config` rewrites bindings; engine commands run in `print` mode against a sample pack; `typist.py` with `TYPIST_DRY=1`.

## Left to the builder
Argument parsing details, config key names, manifest file format, README wording, and the exact checks in `doctor`.

## Decided with Fouad
- Group membership: install does NOT change the `input` group. `doctor` detects a user outside it and prints the exact `sudo usermod -aG input $USER` command plus a re-login reminder. Sudo is then needed only for the udev rule and apt.

## Calls made by the designer (not yet confirmed by Fouad)
- Name `demo-typist` and the repo layout are my proposal.
- Config is a sourced shell file; `democtl config` quotes values when writing. `DEMO_MODE` env still overrides the mode setting.
- Hotkey commands point at the cloned repo path. If the repo moves, `doctor` flags stale paths and re-running `install` repairs them. The hotkey command keeps the `YDOTOOL_SOCKET` env wrapper and passes the state/config/pack paths to the engine (no hardcoded `~/demo`; `typist.py` reads the pause flag path from an env var; stopping a running typist uses a pid file, not a global `pgrep -f`).
- Ownership: the manifest records only items install created. A pre-existing udev rule, service unit or `~/.profile` line is left alone and not removed by `uninstall`. Re-running install is a no-op.
- Existing `demo-*` hotkeys (old setup) are removed by install (they use the same keys) after a prompt. `uninstall` does not restore them.
- No demo content is bundled with the tool. Packs live wherever their owners keep them and are used via `democtl use <dir>`.
- `stop-command` runs through a shell with the pack directory as working directory. README notes that a pack can run arbitrary commands: read a colleague's pack before using it.
- `doctor --typing-test` opens a `zenity --entry` dialog, types into it, reads the result back and reports missing characters.
- Hotkeys accept any GNOME accelerator string. A key already bound in GNOME is refused with a list of the conflict unless `--force` is passed.
