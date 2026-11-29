# SafeStorage is meant to be copied into other games (see its README), so it must not know
# this one: no class of the game, no autoload, no path of the game. Game paths and names come
# from the caller. The test asks the project which classes and autoloads are not the addon's,
# so it checks the same thing in any game the addon is copied to.
extends GutTest

const ADDON_DIR = "res://addons/safe_storage/"


# The addon's scripts, not its tests.
func _scripts() -> Array:
	return Array(DirAccess.get_files_at(ADDON_DIR)).filter(func(file): return file.get_extension() == "gd") \
		.map(func(file): return ADDON_DIR + file)

# The code without the comments, so a name in a comment is not a use.
func _without_comments(text: String) -> String:
	return "\n".join(Array(text.split("\n")).map(func(line): return line.split("#")[0]))

func _code(path: String) -> String:
	return _without_comments(FileAccess.get_file_as_string(path))

func _mentions(code: String, name: String) -> bool:
	return RegEx.create_from_string("\\b%s\\b" % name).search(code) != null

# The classes the project declares outside the addons folder.
func _game_classes() -> Array:
	return ProjectSettings.get_global_class_list() \
		.filter(func(entry): return not String(entry["path"]).begins_with("res://addons/")) \
		.map(func(entry): return String(entry["class"]))

func _autoloads() -> Array:
	var names = []
	for property in ProjectSettings.get_property_list():
		if String(property["name"]).begins_with("autoload/"):
			names.push_back(String(property["name"]).trim_prefix("autoload/"))
	return names


func test_the_addon_has_scripts_to_check() -> void:
	assert_gt(_scripts().size(), 0)

func test_the_addon_uses_no_class_of_the_game() -> void:
	var found = []
	for path in _scripts():
		var code = _code(path)
		for game_class in _game_classes():
			if _mentions(code, game_class):
				found.push_back("%s usa %s" % [path, game_class])
	assert_eq_deep(found, [])

func test_the_addon_uses_no_autoload() -> void:
	var found = []
	for path in _scripts():
		var code = _code(path)
		for autoload_name in _autoloads():
			if _mentions(code, autoload_name):
				found.push_back("%s usa %s" % [path, autoload_name])
	assert_eq_deep(found, [])

# A path of the game (res://data/..., res://src/...) would only work in this project. The
# addon's own folder is the one res:// path it may name.
func test_the_addon_names_no_path_of_the_game() -> void:
	var game_path = RegEx.create_from_string("res://(?!addons/safe_storage)")
	var found = []
	for path in _scripts():
		if game_path.search(_code(path)) != null:
			found.push_back(path)
	assert_eq_deep(found, [])

# The checks above are only worth something if they can see a use: the helpers must find a name
# in code and ignore it in a comment. Nothing is written to disk.
func test_the_check_sees_a_name_in_code_but_not_in_a_comment() -> void:
	assert_true(_mentions("var a = Data.get_user_data()", "Data"))
	assert_false(_mentions("var a = Database.x", "Data"))
	var code = _without_comments("var a = 1 # Data lives elsewhere\nvar b = Util.x\n")
	assert_false(_mentions(code, "Data"))
	assert_true(_mentions(code, "Util"))
