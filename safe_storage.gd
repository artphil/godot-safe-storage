# SafeStorage: JSON and text files on disk that survive crashes and bad writes.
# No dependencies on any game code. See README.md in this folder.
#
# Save files are never written in place:
#   1. the new content goes to <path>.tmp
#   2. the current <path> is copied to <path>.bak (the save aborts if this fails)
#   3. <path> is removed and <path>.tmp is renamed to <path>
# A missing or unreadable save falls back to <path>.bak; an unreadable one is first moved
# to <path>.corrupted (replacing an older one) instead of being saved over. A player
# loses at most the last save.
#
# Failures never crash: they return false / {} / "" and are reported with push_error.
class_name SafeStorage


const TEMP_SUFFIX = '.tmp'
const BACKUP_SUFFIX = '.bak'
const CORRUPTED_SUFFIX = '.corrupted'


# Saves data to path using the steps above. If debug_path is not empty, also writes a
# pretty-printed copy there (meant for debug builds, it is never read back).
static func save_data(path: String, data: Dictionary, debug_path := '') -> bool:
	var temp_path = path + TEMP_SUFFIX
	if not write_json(temp_path, data):
		return false
	# replace_file removes <path> before renaming, so the backup must exist first:
	# it is what load_data falls back to if the app dies in between.
	if FileAccess.file_exists(path) and DirAccess.copy_absolute(path, path + BACKUP_SUFFIX) != OK:
		push_error('Cannot back up %s, save aborted' % [path])
		DirAccess.remove_absolute(temp_path)
		return false
	if not replace_file(temp_path, path):
		push_error('Cannot replace %s with %s' % [path, temp_path])
		return false
	if debug_path:
		write_json(debug_path, data, true)
	return true

# Returns the save at path, falling back to <path>.bak when it is unreadable.
# Returns {} only when there is no usable save at all (a first run).
static func load_data(path: String) -> Dictionary:
	return load_with_status(path).data

# Same as load_data, but also says whether the data came from <path>.bak, so a game can
# tell the player. Returns {"data": Dictionary, "from_backup": bool}.
static func load_with_status(path: String) -> Dictionary:
	if FileAccess.file_exists(path):
		var data = parse_json_file(path)
		if data is Dictionary:
			return {"data": data, "from_backup": false}
		replace_file(path, path + CORRUPTED_SUFFIX)
		push_warning('Unreadable save moved to %s' % [path + CORRUPTED_SUFFIX])

	var backup = parse_json_file(path + BACKUP_SUFFIX)
	if backup is Dictionary:
		push_warning('Save restored from %s' % [path + BACKUP_SUFFIX])
		return {"data": backup, "from_backup": true}
	return {"data": {}, "from_backup": false}

# Returns the parsed JSON, or {} when the file is missing or invalid.
# A missing file is not reported: it is the normal first-run case.
static func read_json(path: String) -> Variant:
	var data = parse_json_file(path)
	return data if data != null else {}

static func write_json(path: String, data: Variant, pretty := false) -> bool:
	return write_text(path, JSON.stringify(data, "\t" if pretty else ""))

# Returns the file content, or "" when it cannot be read.
static func read_text(path: String) -> String:
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error('Cannot read %s: %s' % [path, error_string(FileAccess.get_open_error())])
		return ""
	var text = file.get_as_text()
	file.close()
	return text

static func write_text(path: String, text: String) -> bool:
	var file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error('Cannot write %s: %s' % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(text)
	file.close()
	return true

# Returns null when the file is missing, cannot be opened or is not valid JSON.
static func parse_json_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text = read_text(path)
	var json = JSON.new()
	if json.parse(text) != OK:
		push_error('Invalid JSON in %s: %s' % [path, json.get_error_message()])
		return null
	return json.data

# Removes <to> first and then renames, the same on every platform. Not atomic: callers
# that replace a save must keep a backup of <to> before calling this.
static func replace_file(from: String, to: String) -> bool:
	if FileAccess.file_exists(to) and DirAccess.remove_absolute(to) != OK:
		return false
	return DirAccess.rename_absolute(from, to) == OK
