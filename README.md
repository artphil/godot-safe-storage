# SafeStorage

Crash-safe JSON and text files for Godot 4. One static class, no dependencies, no
editor plugin. Copy this folder into `addons/` of any project.

## Why

Writing a save file in place (`FileAccess.open(path, WRITE)`) empties it first. If the
game is killed mid-write (common on mobile when the app is paused), the save is
truncated, the next load fails to parse, and the player starts over.

## Guarantees

- **A save is never written in place.** `save_data` writes `<path>.tmp`, copies the
  current `<path>` to `<path>.bak`, removes `<path>` and renames the temp to `<path>`.
  If the backup copy fails, the save is aborted and `<path>` is left untouched.
- **A missing or unreadable save falls back to the backup.** If the game dies between
  removing `<path>` and renaming the temp, `load_data` finds no `<path>` and loads
  `<path>.bak`. An unreadable `<path>` is moved to `<path>.corrupted` first. Either way
  the player loses at most the last save.
- **Nothing crashes on I/O errors.** Failures return `false`, `{}` or `""` and are reported
  with `push_error`, including the file path. A missing file on read is not an error
  (first run).

## API

```gdscript
SafeStorage.save_data(path, data: Dictionary, debug_path := '') -> bool
SafeStorage.load_data(path) -> Dictionary      # {} = no usable save (new player)
SafeStorage.load_with_status(path) -> Dictionary  # {"data": Dictionary, "from_backup": bool}

SafeStorage.read_json(path) -> Variant         # {} on missing/invalid
SafeStorage.write_json(path, data, pretty := false) -> bool
SafeStorage.read_text(path) -> String          # "" on failure
SafeStorage.write_text(path, text) -> bool
```

`debug_path`, when not empty, gets a pretty-printed copy of the save. It is never read
back. Pass it only in debug builds:

```gdscript
var debug_path = 'user://debug.save' if OS.is_debug_build() else ''
SafeStorage.save_data('user://game.save', data, debug_path)
```

Use `save_data`/`load_data` for data the game writes. `read_json`/`write_json` have no
temp file or backup: use them for data shipped with the game (`res://`) or files where
losing the content is acceptable.

## Limits

- JSON has one number type: integers come back as `float`, and dictionary keys come
  back as `String`. Convert on load (`int(value)`).
- The final step is remove + rename, not an atomic replace. That is the same on every
  platform, and safe only because the backup is written first: never call
  `replace_file` on a save without keeping a copy.
- Only one `.corrupted` file is kept: a new corrupted save replaces the older one.

## Tests

`tests/test_safe_storage.gd` uses [GUT](https://github.com/bitwes/Gut). Add
`res://addons/safe_storage/tests/` to the GUT directories. The tests write only under
`user://safe_storage_test/` and remove it afterwards.

`tests/test_is_generic.gd` checks that the addon stays reusable: its scripts name no class,
no autoload and no `res://` path of the game they are in. It asks the project which classes
and autoloads are not the addon's, so it needs no change in another game.

Exclude `addons/safe_storage/tests/*` from export presets.
