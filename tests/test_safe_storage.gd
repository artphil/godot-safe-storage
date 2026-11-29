# SafeStorage writes real files, so these tests do too. Everything goes under DIR and
# is removed afterwards. Never point a test at a game's real save path.
extends GutTest

const DIR = "user://safe_storage_test/"
const SAVE = DIR + "game.save"


func before_each() -> void:
	_remove_test_dir()
	DirAccess.make_dir_recursive_absolute(DIR)

func after_all() -> void:
	_remove_test_dir()


func _remove_test_dir() -> void:
	if not DirAccess.dir_exists_absolute(DIR):
		return
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)
	for dir in DirAccess.get_directories_at(DIR):
		DirAccess.remove_absolute(DIR + dir)
	DirAccess.remove_absolute(DIR)

func _write_raw(path: String, text: String) -> void:
	var file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

# Failure paths may also raise engine errors from FileAccess itself. Call after the
# asserts, so only errors we expect are silenced.
func _handle_remaining_errors() -> void:
	for error in get_errors():
		error.handled = true


# Save and load

func test_save_then_load_returns_the_same_data() -> void:
	var data = {"name": "sword", "open": true, "time": 4.5}
	assert_true(SafeStorage.save_data(SAVE, data))
	assert_eq_deep(SafeStorage.load_data(SAVE), data)

func test_second_save_replaces_the_first() -> void:
	SafeStorage.save_data(SAVE, {"level": "old"})
	SafeStorage.save_data(SAVE, {"level": "new"})
	assert_eq_deep(SafeStorage.load_data(SAVE), {"level": "new"})

func test_save_leaves_no_temp_file() -> void:
	SafeStorage.save_data(SAVE, {"level": "old"})
	assert_false(FileAccess.file_exists(SAVE + SafeStorage.TEMP_SUFFIX))

func test_missing_save_loads_as_empty_without_errors() -> void:
	assert_eq_deep(SafeStorage.load_data(DIR + "none.save"), {})

func test_debug_copy_is_written_only_when_asked() -> void:
	SafeStorage.save_data(SAVE, {"level": "old"})
	assert_false(FileAccess.file_exists(DIR + "debug.save"))
	SafeStorage.save_data(SAVE, {"level": "old"}, DIR + "debug.save")
	assert_eq_deep(SafeStorage.read_json(DIR + "debug.save"), {"level": "old"})


# A save is never lost to an interrupted or failed write

# The temp file is blocked by a directory with its name, so the write fails the way
# it would if the app died mid-write. The previous save must survive.
func test_failed_write_keeps_the_previous_save() -> void:
	SafeStorage.save_data(SAVE, {"level": "old"})
	DirAccess.make_dir_absolute(SAVE + SafeStorage.TEMP_SUFFIX)
	assert_false(SafeStorage.save_data(SAVE, {"level": "new"}))
	assert_eq_deep(SafeStorage.load_data(SAVE), {"level": "old"})
	_handle_remaining_errors()

# The save removes <path> before renaming the temp file. If the app dies right there,
# only the backup is left and it must be loaded.
func test_missing_save_with_backup_loads_the_backup() -> void:
	SafeStorage.save_data(SAVE, {"level": "old"})
	SafeStorage.save_data(SAVE, {"level": "new"})
	DirAccess.remove_absolute(SAVE)
	assert_eq_deep(SafeStorage.load_data(SAVE), {"level": "old"})
	_handle_remaining_errors()

# Without a backup, removing <path> could leave nothing. The save must not go ahead.
func test_failed_backup_aborts_the_save() -> void:
	SafeStorage.save_data(SAVE, {"level": "old"})
	DirAccess.make_dir_absolute(SAVE + SafeStorage.BACKUP_SUFFIX)
	assert_false(SafeStorage.save_data(SAVE, {"level": "new"}))
	assert_push_error("save aborted")
	assert_eq_deep(SafeStorage.load_data(SAVE), {"level": "old"})
	assert_false(FileAccess.file_exists(SAVE + SafeStorage.TEMP_SUFFIX))
	_handle_remaining_errors()

func test_save_keeps_the_previous_one_as_backup() -> void:
	SafeStorage.save_data(SAVE, {"level": "old"})
	SafeStorage.save_data(SAVE, {"level": "new"})
	assert_eq_deep(SafeStorage.read_json(SAVE + SafeStorage.BACKUP_SUFFIX), {"level": "old"})

func test_corrupted_save_is_kept_aside_instead_of_lost() -> void:
	var truncated = '{"level": "old", "open": tr'
	_write_raw(SAVE, truncated)
	assert_eq_deep(SafeStorage.load_data(SAVE), {})
	assert_eq(FileAccess.get_file_as_string(SAVE + SafeStorage.CORRUPTED_SUFFIX), truncated)
	_handle_remaining_errors()

# Loses at most the last save, instead of the whole progress.
func test_corrupted_save_falls_back_to_the_backup() -> void:
	SafeStorage.save_data(SAVE, {"level": "old"})
	SafeStorage.save_data(SAVE, {"level": "new"})
	_write_raw(SAVE, '{"level": "ne')
	assert_eq_deep(SafeStorage.load_data(SAVE), {"level": "old"})
	_handle_remaining_errors()

func test_save_that_is_not_an_object_counts_as_corrupted() -> void:
	_write_raw(SAVE, '[1, 2, 3]')
	assert_eq_deep(SafeStorage.load_data(SAVE), {})
	assert_true(FileAccess.file_exists(SAVE + SafeStorage.CORRUPTED_SUFFIX))
	_handle_remaining_errors()


# load_with_status tells the caller where the data came from, so a game can warn the player

func test_load_with_status_of_a_good_save_is_not_from_backup() -> void:
	SafeStorage.save_data(SAVE, {"level": "new"})
	var result = SafeStorage.load_with_status(SAVE)
	assert_eq_deep(result.data, {"level": "new"})
	assert_false(result.from_backup)

func test_load_with_status_of_a_missing_save_is_empty_and_not_from_backup() -> void:
	var result = SafeStorage.load_with_status(DIR + "none.save")
	assert_eq_deep(result.data, {})
	assert_false(result.from_backup)

func test_load_with_status_flags_the_backup_when_the_save_is_missing() -> void:
	SafeStorage.save_data(SAVE, {"level": "old"})
	SafeStorage.save_data(SAVE, {"level": "new"})
	DirAccess.remove_absolute(SAVE)
	var result = SafeStorage.load_with_status(SAVE)
	assert_eq_deep(result.data, {"level": "old"})
	assert_true(result.from_backup)
	_handle_remaining_errors()

func test_load_with_status_flags_the_backup_when_the_save_is_corrupted() -> void:
	SafeStorage.save_data(SAVE, {"level": "old"})
	SafeStorage.save_data(SAVE, {"level": "new"})
	_write_raw(SAVE, '{"level": "ne')
	var result = SafeStorage.load_with_status(SAVE)
	assert_eq_deep(result.data, {"level": "old"})
	assert_true(result.from_backup)
	_handle_remaining_errors()

func test_load_with_status_without_usable_files_is_empty_and_not_from_backup() -> void:
	_write_raw(SAVE, '[1, 2, 3]')
	var result = SafeStorage.load_with_status(SAVE)
	assert_eq_deep(result.data, {})
	assert_false(result.from_backup)
	_handle_remaining_errors()


# Files that cannot be opened are reported, never a crash

func test_reading_missing_text_file_returns_empty_and_reports() -> void:
	assert_eq(SafeStorage.read_text(DIR + "none.txt"), "")
	assert_push_error("none.txt")
	_handle_remaining_errors()

func test_writing_to_missing_dir_returns_false_and_reports() -> void:
	assert_false(SafeStorage.write_json(DIR + "missing/x.json", {}))
	assert_push_error("missing/x.json")
	_handle_remaining_errors()

func test_invalid_json_file_reads_as_empty_and_reports() -> void:
	_write_raw(DIR + "bad.json", '{"a": ')
	assert_eq_deep(SafeStorage.read_json(DIR + "bad.json"), {})
	assert_push_error("bad.json")
	_handle_remaining_errors()
