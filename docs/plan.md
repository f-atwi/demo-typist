# demo-typist Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Package the hotkey-driven demo typist as a shareable git repo (`~/demo-typist`) with a `democtl` CLI that installs, configures, diagnoses and fully reverts it, independent of any demo content.

**Architecture:** A bash engine (`lib/demo.sh`) plus a Python typist (`lib/typist.py`) read settings from `~/.config/demo-typist/config` and runtime state from `~/.local/state/demo-typist/`. `democtl` is a thin dispatcher over small bash libraries (`config`, `manifest`, `system`, `hotkeys`, `doctor`). Every system change is recorded in a manifest so `uninstall` reverses exactly what `install` did. All system-touching commands are reached through PATH and overridable paths so tests run in a temp `$HOME` with stubs.

**Tech Stack:** Bash, Python 3 stdlib (`unittest`), gsettings/dconf, ydotool 1.0.4, wl-clipboard, zenity, systemd user units, udev.

**Spec:** `/home/fouad.atwi@canonical.com/demo/design-demo-typist.md` (move into the repo as `docs/design.md` in Task 1). Existing implementation to port: `/home/fouad.atwi@canonical.com/demo/demo.sh`, `typist.py`, `setup-sudo.sh`, `setup-user.sh`.

## Global Constraints

- Ubuntu 24.04/26.04, GNOME on Wayland, US keyboard layout, ydotool 1.0.4 (apt).
- Bash + Python 3 stdlib only; no new dependencies beyond apt: `ydotool wl-clipboard libnotify-bin zenity`.
- No demo content is bundled; only a tiny generic `example-pack/`. No mention of any specific demo in code, docs or tests.
- Sudo only for the udev rule and apt. `install` never changes the `input` group; `doctor` prints `sudo usermod -aG input $USER` and a re-login reminder.
- Hotkey defaults: F5 pick, F6 reset, F7 back (mid-typing: Ctrl+U wipe and retype), F8 play/pause, F9 next, F10 repeat, `<Super>F4` pack `stop-command` (bound only if the pack defines it).
- Installer only edits custom-keybinding entries whose path contains `demo-typist-`; it never rewrites others. Legacy `demo-*` entries (old setup) are removed after a prompt and not restored.
- Manifest owns only items install created; a pre-existing udev rule, service unit or `~/.profile` line is left alone and not removed on uninstall.
- Config is a sourced `NAME=value` shell file; writes are shell-quoted (`printf %q`). `DEMO_MODE` env overrides `MODE`.
- A pack is any directory containing `cmds.txt`; `cmds.txt` syntax unchanged (`{tab}`, `{tab2}`, `{{paste}}`, `@skip`).
- Every `democtl` command exits non-zero with a one-line message on user error.

## Review Focus

- A pack or repo path containing spaces or `$` (hotkey commands, `use`, `cmds.txt` lookup must not word-split or expand).
- `cmds.txt` missing, empty, or only comments: engine prints a clear message and does not crash or loop.
- `uninstall` on a machine where `install` never ran (no manifest): exit 0 with "nothing to uninstall".
- User's own non-demo GNOME custom shortcuts present before install: unchanged and still in the list after install and after uninstall.
- `config set` with a value containing spaces, quotes, `$(...)` or `;`: round-trips literally and is never executed on read.

## File Structure

```
demo-typist/
  democtl                  # CLI dispatcher (bash)
  lib/common.sh            # path vars, die(), log helpers
  lib/config.sh            # defaults, config_get/config_set
  lib/manifest.sh          # manifest_add/has/list/remove
  lib/system.sh            # apt, udev rule, ydotoold unit, profile line (install/uninstall)
  lib/hotkeys.sh           # gsettings registration, conflicts, legacy cleanup
  lib/doctor.sh            # checks and typing test
  lib/demo.sh              # engine (ported)
  lib/typist.py            # typing (ported)
  example-pack/cmds.txt, pack.conf
  config.example
  README.md
  docs/design.md, docs/plan.md
  tests/run.sh, tests/lib.sh, tests/test_*.sh, tests/test_typist.py, tests/stubs/
```

---

### Task 1: Repo scaffold and test harness

**Files:**
- Create: `~/demo-typist/` (git init), `tests/run.sh`, `tests/lib.sh`, `tests/test_harness.sh`, `lib/common.sh`, `docs/design.md`, `docs/plan.md`
- Copy: design doc and this plan from `~/demo/` into `docs/`

**Interfaces:**
- Produces `tests/lib.sh`: `setup_env` (creates temp dir, exports `HOME`, `DEMO_TYPIST_CONFIG`, `DEMO_TYPIST_STATE`, `DEMO_TYPIST_UDEV_RULE`, `DEMO_TYPIST_ROOT`, prepends `tests/stubs` to `PATH`), `teardown_env`, `assert_eq <expected> <actual> <label>`, `assert_file <path>`, `assert_no_file <path>`, `assert_contains <file> <text>`, `assert_not_contains <file> <text>`.
- Produces `tests/run.sh [name]`: runs every `tests/test_*.sh` (or the one matching `name`), each test is a function named `t_*`; prints PASS/FAIL per test, exits non-zero if any fail.
- Produces `lib/common.sh`: sets `CONF=${DEMO_TYPIST_CONFIG:-$HOME/.config/demo-typist}`, `STATE=${DEMO_TYPIST_STATE:-$HOME/.local/state/demo-typist}`, `ROOT` (repo root, from `DEMO_TYPIST_ROOT` or script location); `die <msg>` prints to stderr and exits 1; `say <msg>`.
- Produces `tests/stubs/`: executable stubs `sudo` (runs its args directly), `apt-get`, `systemctl`, `udevadm`, `modprobe`, `notify-send`, `ydotool`, each appending its argv to `$STUB_LOG`; a stateful `gsettings` stub backed by a file `$STUB_GSETTINGS` supporting `get`, `set`, `reset`, `list-recursively` for the schemas the installer uses.

- [ ] **Step 1: Write failing test `t_harness_isolates_home` in `tests/test_harness.sh`** asserting `setup_env` makes `$HOME` a temp dir distinct from the real one and that `gsettings set` then `gsettings get` round-trips through the stub.
- [ ] **Step 2: Run `bash tests/run.sh harness`**, expect FAIL (missing files).
- [ ] **Step 3: Create the files above** (`git init`, `.gitignore`, copy docs).
- [ ] **Step 4: Run `bash tests/run.sh`**, expect all PASS.
- [ ] **Step 5: Commit** `chore: scaffold repo and test harness`.

---

### Task 2: Config library

**Files:**
- Create: `lib/config.sh`, `config.example`, `tests/test_config.sh`

**Interfaces:**
- Consumes: `lib/common.sh` (`CONF`, `die`).
- Produces: `config_defaults` (prints default `NAME=value` lines), `config_init` (creates `$CONF/config` from defaults if absent), `config_get <NAME>` (prints effective value; `DEMO_MODE` env overrides `MODE`), `config_set <NAME> <value>` (rewrites/appends the line, shell-quoted; `die` on unknown name), `config_names` (valid names).
- Config names and defaults: `MODE=type` (`type|clip|print`), `TYPIST_MS=85`, `NOTIFY=1`, `KEY_PICK=F5`, `KEY_RESET=F6`, `KEY_BACK=F7`, `KEY_PAUSE=F8`, `KEY_NEXT=F9`, `KEY_AGAIN=F10`, `KEY_STOP=<Super>F4`.

- [ ] **Step 1: Write failing tests** `t_defaults_on_init`, `t_set_then_get`, `t_demo_mode_env_overrides`, `t_unknown_name_rejected`, and `t_value_roundtrips_literally` (value `a b "c" $(touch pwned); x` is returned exactly and no `pwned` file is created when the config is read).
- [ ] **Step 2: Run `bash tests/run.sh config`**, expect FAIL.
- [ ] **Step 3: Implement `lib/config.sh`.** Read by parsing `NAME=value` lines with `printf %q`-decoded values via `eval` of the quoted word only (never source the whole file); validate names against `config_names`.
- [ ] **Step 4: Run tests**, expect PASS.
- [ ] **Step 5: Commit** `feat: config library`.

---

### Task 3: typist.py port (state paths, pid file, speed)

**Files:**
- Create: `lib/typist.py` (ported from `~/demo/typist.py`), `tests/test_typist.py`

**Interfaces:**
- Consumes env: `DEMO_TYPIST_STATE` (dir for `paused` flag and `typist.pid`), `TYPIST_MS` (mean ms per key, default 85), `TYPIST_DRY`.
- Produces: `python3 lib/typist.py "<text with {tab} {tab2} {{paste}} {comment}>"` types via ydotool as before. While running it writes its pid to `$DEMO_TYPIST_STATE/typist.pid` and removes it on exit (including on SIGTERM). Pause flag path is `$DEMO_TYPIST_STATE/paused`. Function `parse(text) -> list[tuple[str,str]]` (kinds `text|tab|tab2|paste|comment`) factored out for testing.
- Behaviour otherwise identical to the current script (timing model, paste with Shift+Insert, comment_out).

- [ ] **Step 1: Write failing tests** (`unittest`): `test_parse_segments` (`"git clo{tab}--bra{{url}}"` yields text, tab, text, paste), `test_dry_run_prints_timing` (`TYPIST_DRY=1` prints `"<n>s for <m> chars"`), `test_pid_file_removed_after_run`, `test_pause_flag_path_uses_state_env`.
- [ ] **Step 2: Run `python3 -m unittest tests/test_typist.py`**, expect FAIL.
- [ ] **Step 3: Port the script**, replacing hardcoded `~/demo/.paused` with the state path, adding pid file handling and `parse`.
- [ ] **Step 4: Run tests**, expect PASS.
- [ ] **Step 5: Commit** `feat: port typist with state-dir paths and pid file`.

---

### Task 4: Engine port

**Files:**
- Create: `lib/demo.sh` (ported from `~/demo/demo.sh`), `tests/test_engine.sh`, `example-pack/cmds.txt`, `example-pack/pack.conf`

**Interfaces:**
- Consumes: `lib/common.sh`, `lib/config.sh` (`config_get`), `lib/typist.py`.
- Produces: `lib/demo.sh <next|prev|back|again|reset|pick|toggle|show|jump N>` (default `next`). Pack directory read from `$CONF/pack` (a file holding the path); commands from `<pack>/cmds.txt` (comment and blank lines skipped). State files `idx`, `paused`, `.nid` live in `$STATE`. Notifications honor `NOTIFY`. `emit` honors `MODE` (`type` uses typist.py, `clip` uses `wl-copy`, `print` echoes). Mid-typing detection in `back` uses `$STATE/typist.pid` (process alive), not `pgrep`. `jump N` and `pick` use 1-based numbering matching `show`.
- Errors: no `$CONF/pack` or missing `cmds.txt` → `die "no active pack: run democtl use <dir>"` / `"cmds.txt not found in <dir>"`; empty command list → prints `no commands in <file>` and exits 1.
- `example-pack/cmds.txt`: three harmless commands (`echo hello`, `ls`, `date`); `pack.conf` documents `name=` and `stop-command=` (commented out).

- [ ] **Step 1: Write failing tests** in print mode: `t_next_advances_and_prints`, `t_prev_goes_back`, `t_reset_returns_to_first`, `t_jump_is_one_based_and_matches_show`, `t_show_marks_next_with_arrow`, `t_pack_path_with_spaces`, `t_missing_cmds_txt_is_clear_error`, `t_empty_cmds_txt_is_clear_error`, `t_next_past_end_prints_done`, `t_toggle_creates_and_removes_paused_flag`, `t_back_uses_pid_file_when_typing` (fake live pid file → state shows statement restarted; stubs log shows Ctrl+U key sequence `29:1 22:1 22:0 29:0`).
- [ ] **Step 2: Run `bash tests/run.sh engine`**, expect FAIL.
- [ ] **Step 3: Port the engine**, replacing `$D`-relative paths with `$CONF`/`$STATE`/pack path and quoting all expansions.
- [ ] **Step 4: Run tests**, expect PASS.
- [ ] **Step 5: Commit** `feat: engine reads pack and config from XDG dirs`.

---

### Task 5: Manifest and system install/uninstall

**Files:**
- Create: `lib/manifest.sh`, `lib/system.sh`, `tests/test_system.sh`

**Interfaces:**
- Consumes: `lib/common.sh`; env `DEMO_TYPIST_UDEV_RULE` (default `/etc/udev/rules.d/60-uinput.rules`), `$HOME/.config/systemd/user/ydotoold.service`, `$HOME/.profile`; stubs for `sudo apt-get systemctl udevadm modprobe`.
- Produces `lib/manifest.sh`: `manifest_add <kind> <value>` (idempotent), `manifest_has <kind> <value>`, `manifest_list <kind>`, `manifest_remove <kind> <value>`, `manifest_exists`. File is `$STATE/manifest`, one `kind<TAB>value` per line; kinds `file`, `profile-line`, `service`, `keybinding`.
- Produces `lib/system.sh`: `system_install` (apt install `ydotool wl-clipboard libnotify-bin zenity`; write udev rule via sudo; modprobe uinput + udevadm reload/trigger; write ydotoold unit; append `export YDOTOOL_SOCKET=$XDG_RUNTIME_DIR/.ydotool_socket` to `~/.profile`; `systemctl --user daemon-reload`, `enable --now ydotoold`). Each item is added to the manifest only if it did not already exist. `system_uninstall [--apt]` removes only manifest-owned items (rule via sudo + udev reload, service disable/remove, profile line), then clears them from the manifest; `--apt` also removes the apt packages. `system_uninstall` with no manifest prints `nothing to uninstall` and returns 0.

- [ ] **Step 1: Write failing tests** `t_install_records_manifest`, `t_install_twice_is_noop` (manifest and files identical after second run), `t_uninstall_reverses_install` (temp tree identical to snapshot taken before install), `t_preexisting_rule_not_owned` (rule file created beforehand survives uninstall), `t_preexisting_profile_line_not_owned`, `t_uninstall_without_manifest_exits_zero`, `t_apt_removed_only_with_flag`.
- [ ] **Step 2: Run `bash tests/run.sh system`**, expect FAIL.
- [ ] **Step 3: Implement both libraries.**
- [ ] **Step 4: Run tests**, expect PASS.
- [ ] **Step 5: Commit** `feat: manifest-based system install and uninstall`.

---

### Task 6: Hotkeys

**Files:**
- Create: `lib/hotkeys.sh`, `tests/test_hotkeys.sh`

**Interfaces:**
- Consumes: `config_get`, `manifest_*`, `gsettings` (stub in tests), `ROOT`, the active pack's `pack.conf`.
- Produces: `hotkeys_register [--force]`, `hotkeys_unregister`, `hotkeys_conflicts <accel>` (prints conflicting schema/key lines, empty if none), `hotkeys_legacy_cleanup` (removes `custom-keybindings/demo-*` entries that are not `demo-typist-*`, after a prompt unless `--yes`).
- Entry ids: `demo-typist-{pick,reset,back,pause,next,again,stop}`; path `/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/<id>/`. Command: `env YDOTOOL_SOCKET=/run/user/<uid>/.ydotool_socket DEMO_TYPIST_ROOT=<ROOT> <ROOT>/lib/demo.sh <cmd>` with `<ROOT>` single-quoted so spaces survive. The `stop` entry is registered only if the active pack's `pack.conf` defines `stop-command`, and runs it through `sh -c` with the pack directory as working directory.
- Conflicts: a key already bound in `org.gnome.desktop.wm.keybindings`, `org.gnome.shell.keybindings`, `org.gnome.settings-daemon.plugins.media-keys` or a non-`demo-typist-` custom entry is refused (non-zero, lists the conflict) unless `--force`. Bindings registered are recorded in the manifest as `keybinding`; `hotkeys_unregister` removes only manifest-owned ids and leaves the rest of the `custom-keybindings` list untouched.

- [ ] **Step 1: Write failing tests** `t_register_adds_six_entries_without_stop`, `t_stop_entry_only_when_pack_defines_it`, `t_users_own_shortcuts_preserved` (pre-seed one custom entry; present and unchanged after register and after unregister), `t_conflict_refused_without_force`, `t_force_registers_conflicting_key`, `t_legacy_demo_entries_removed`, `t_repo_path_with_spaces_in_command`, `t_config_key_change_reregisters`.
- [ ] **Step 2: Run `bash tests/run.sh hotkeys`**, expect FAIL.
- [ ] **Step 3: Implement `lib/hotkeys.sh`** following the logic in `~/demo/setup-user.sh` (python snippet or pure bash for the list edit).
- [ ] **Step 4: Run tests**, expect PASS.
- [ ] **Step 5: Commit** `feat: hotkey registration with conflict detection`.

---

### Task 7: democtl CLI

**Files:**
- Create: `democtl`, `tests/test_democtl.sh`

**Interfaces:**
- Consumes: all libraries above.
- Produces commands: `install [--yes]`, `uninstall [--yes] [--purge] [--apt]`, `doctor [--typing-test]` (Task 8), `use <dir>`, `new-pack <dir>`, `config [NAME [value]]`, `status`, `show`, `reset`, `jump N`, `help`.
- `install`: prints the plan (what it will change), asks for confirmation unless `--yes`, runs `system_install`, `config_init`, `hotkeys_legacy_cleanup`, sets the active pack to `$ROOT/example-pack` if none is set, `hotkeys_register`. Re-running repairs stale hotkey paths.
- `uninstall`: `hotkeys_unregister`, `system_uninstall [--apt]`; `--purge` also removes `$CONF` and `$STATE`.
- `use <dir>`: errors if `<dir>/cmds.txt` is missing; stores the absolute path in `$CONF/pack`; resets position; re-registers hotkeys (stop entry may change).
- `new-pack <dir>`: copies `example-pack` to `<dir>`; errors if `<dir>` exists and is non-empty.
- `config NAME value` sets; if a `KEY_*` name changed, re-registers hotkeys. `config` alone lists effective values; `config NAME` prints one.
- `status`: active pack path, position `i/total`, mode, paused or not.
- `show|reset|jump` delegate to `lib/demo.sh`.

- [ ] **Step 1: Write failing tests** `t_install_then_uninstall_leaves_tree_unchanged` (full snapshot compare including gsettings stub file), `t_use_missing_cmds_errors`, `t_use_sets_active_pack_with_spaces`, `t_new_pack_creates_starter`, `t_new_pack_refuses_nonempty`, `t_config_set_key_reregisters`, `t_status_output`, `t_unknown_command_exits_nonzero`, `t_purge_removes_config_and_state`.
- [ ] **Step 2: Run `bash tests/run.sh democtl`**, expect FAIL.
- [ ] **Step 3: Implement `democtl`** as a dispatcher with a `usage()` listing every command.
- [ ] **Step 4: Run tests**, expect PASS.
- [ ] **Step 5: Commit** `feat: democtl CLI`.

---

### Task 8: Doctor

**Files:**
- Create: `lib/doctor.sh`, `tests/test_doctor.sh`

**Interfaces:**
- Consumes: `config_get`, `manifest_*`, `hotkeys_*`, stubs.
- Produces `doctor_run [--typing-test]`: prints one line per check as `ok|WARN|FAIL <name>: <detail>` and exits 1 if any FAIL. Checks: session is Wayland and desktop is GNOME; input source is `us`; `ydotoold` service active and socket exists; `/dev/uinput` writable; current user in `input` group (on failure print `sudo usermod -aG input $USER` and a re-login reminder); each hotkey entry present, matching config, and its command path exists (stale path → FAIL with "re-run democtl install"); active pack set and `cmds.txt` present; dependencies on PATH (`ydotool wl-copy zenity`).
- `--typing-test`: opens `zenity --entry`, types `0123456789abcdefghijklmnopqrstuvwxyz` with `ydotool`, reads the dialog result and reports each missing character as `FAIL typing: missing "1"`.
- Environment inputs are read through overridable commands/vars (`DEMO_TYPIST_SESSION`, `DEMO_TYPIST_DESKTOP`, `id`) so tests can fake them.

- [ ] **Step 1: Write failing tests** `t_all_ok_in_healthy_fake_env`, `t_not_in_input_group_prints_usermod_command`, `t_stale_hotkey_path_flagged`, `t_non_us_layout_warns`, `t_x11_session_fails`, `t_typing_test_reports_missing_char` (fake `zenity` returning a string without `1`).
- [ ] **Step 2: Run `bash tests/run.sh doctor`**, expect FAIL.
- [ ] **Step 3: Implement `lib/doctor.sh`**, wire `democtl doctor`.
- [ ] **Step 4: Run tests**, expect PASS.
- [ ] **Step 5: Commit** `feat: doctor checks and typing test`.

---

### Task 9: README and end-to-end check

**Files:**
- Create: `README.md`, `tests/test_e2e.sh`

**Interfaces:**
- README sections: what it is, requirements, install, make your own pack (`new-pack`, `cmds.txt` syntax, `pack.conf`), hotkeys table, configuration (every config name), modify (where files live), revert (`uninstall`, `--purge`, `--apt`), troubleshooting (`doctor`, input group, dropped keys), security note that `stop-command` runs arbitrary shell so read a colleague's pack first.

- [ ] **Step 1: Write failing test `t_e2e_install_use_run_uninstall`**: temp env, `democtl install --yes`, `democtl new-pack <dir with spaces>`, edit its `cmds.txt`, `democtl use`, run `demo.sh next` in print mode twice, `democtl uninstall --yes --purge`; assert the tree equals the pre-install snapshot.
- [ ] **Step 2: Run `bash tests/run.sh e2e`**, expect FAIL until README and any missing glue exist (README presence asserted by the test).
- [ ] **Step 3: Write the README** and fix any glue gaps found.
- [ ] **Step 4: Run `bash tests/run.sh` and `python3 -m unittest tests/test_typist.py`**, expect all PASS.
- [ ] **Step 5: Manual check on a real machine** (not part of automated tests): `democtl doctor`, `democtl install`, press F9 in a terminal with the example pack, `democtl uninstall`, confirm hotkeys gone with `gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings`.
- [ ] **Step 6: Commit** `docs: README and end-to-end test`.
