class_name Actions
extends RefCounted
## Every command the user can give from a menu or the keyboard, in one place
## (M6-05): each has an id, a name, the group it is listed under (its menu), the
## keys it comes with and the keys it has now. Any action can be given other keys
## in Edit > Preferences > Shortcuts (M6-06); a key belongs to one action at most.
## The keys that differ from the defaults are kept in "shortcuts.json" in the user
## folder.
##
## A key is a keycode with its modifier masks (key_of()). Defaults are written with
## KEY_MASK_CMD_OR_CTRL, which becomes Cmd on macOS and Ctrl elsewhere.
## (Ported from TweenVision's Actions.)

## Keys or names changed.
signal changed

const FILE_NAME: String = "shortcuts.json"
const FORMAT_VERSION: int = 1
## Keys no action can have, and why.
const RESERVED: Dictionary[int, String] = {
	KEY_SPACE: "Space pans the canvas while it is held.",
}
## The most keys one action can have.
const MAX_KEYS: int = 4
## Pressed alone, these are not keys an action can have.
const MODIFIERS: Array[Key] = [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK, KEY_NONE, KEY_UNKNOWN]


class Action:
	extends RefCounted
	var id: StringName
	var label: String
	## Where the action is listed: its menu, or Tools, or Canvas.
	var group: String
	## The keys it comes with, for this platform.
	var defaults: Array[int] = []
	## The keys it has now. The first one is shown in menus and tooltips.
	var keys: Array[int] = []
	var run: Callable
	## Optional: whether it can run now (a greyed-out menu item cannot). A key for an
	## action that cannot run is not used, so it can do its usual job.
	var condition: Callable
	## Whether holding the key down runs it again and again (Undo, Redo).
	var repeats: bool = false

	func is_enabled() -> bool:
		return run.is_valid() and (not condition.is_valid() or condition.call() == true)

	## "File > Save": the name with its group, as the shortcut list shows it.
	func full_name() -> String:
		return "%s > %s" % [group, label.trim_suffix("…")]

	## The keys as shown, "Cmd+Z, Cmd+Shift+Z"; empty for none.
	func keys_text() -> String:
		var texts: PackedStringArray = []
		for key: int in keys:
			texts.append(Actions.key_text(key))
		return ", ".join(texts)

	func is_default() -> bool:
		return keys == defaults


## In the order added.
var _actions: Dictionary[StringName, Action] = {}


## `keys` are written with KEY_MASK_CMD_OR_CTRL for Cmd/Ctrl.
func add(id: StringName, label: String, group: String, keys: Array[int], run: Callable,
		condition: Callable = Callable(), repeats: bool = false) -> Action:
	assert(not _actions.has(id), "Action %s added twice" % id)
	var action: Action = Action.new()
	action.id = id
	action.label = label
	action.group = group
	for key: int in keys:
		action.defaults.append(for_platform(key))
	action.keys = action.defaults.duplicate()
	action.run = run
	action.condition = condition
	action.repeats = repeats
	_actions[id] = action
	return action


func has_action(id: StringName) -> bool:
	return _actions.has(id)


func get_action(id: StringName) -> Action:
	return _actions.get(id, null)


## In the order added.
func ids() -> Array[StringName]:
	return _actions.keys()


## The groups, in the order their first action was added.
func groups() -> Array[String]:
	var found: Array[String] = []
	for action: Action in _actions.values():
		if not found.has(action.group):
			found.append(action.group)
	return found


func in_group(group: String) -> Array[Action]:
	var found: Array[Action] = []
	for action: Action in _actions.values():
		if action.group == group:
			found.append(action)
	return found


## The action a key press asks for, or null. Key releases and held-down repeats
## (except for actions that repeat) ask for none.
func for_key(event: InputEventKey) -> Action:
	if not event.pressed:
		return null
	var action: Action = owner_of(key_of(event))
	if action == null or (event.echo and not action.repeats):
		return null
	return action


## The key pressed, with the modifiers held: Cmd as META on macOS, Ctrl as CTRL.
static func key_of(event: InputEventKey) -> int:
	var key: int = event.keycode
	if event.shift_pressed:
		key |= KEY_MASK_SHIFT
	if event.alt_pressed:
		key |= KEY_MASK_ALT
	if event.ctrl_pressed:
		key |= KEY_MASK_CTRL
	if event.meta_pressed:
		key |= KEY_MASK_META
	return key


## The action that has this key, or null.
func owner_of(key: int) -> Action:
	for action: Action in _actions.values():
		if action.keys.has(key):
			return action
	return null


## The first key of an action as shown ("Cmd+S"), or an empty string.
func first_key_text(id: StringName) -> String:
	var action: Action = get_action(id)
	return key_text(action.keys[0]) if action != null and not action.keys.is_empty() else ""


## Why a key cannot be given to any action, or an empty string.
static func refusal(key: int) -> String:
	if MODIFIERS.has((key & KEY_CODE_MASK) as Key):
		return "Shift, Ctrl, Alt and Cmd go with another key."
	return RESERVED.get(key, "")


## Gives the action this key, taking it from any other action that has it. With
## `replace`, the key becomes the action's only one.
func assign(id: StringName, key: int, replace: bool) -> void:
	var action: Action = get_action(id)
	if action == null or not refusal(key).is_empty():
		return
	var holder: Action = owner_of(key)
	if holder != null and holder != action:
		holder.keys.erase(key)
	if replace:
		action.keys.clear()
	if not action.keys.has(key):
		action.keys.append(key)
		if action.keys.size() > MAX_KEYS:
			action.keys.pop_front()
	changed.emit()


func clear_keys(id: StringName) -> void:
	var action: Action = get_action(id)
	if action != null and not action.keys.is_empty():
		action.keys.clear()
		changed.emit()


## Puts back an action's default keys, taking them from any other action.
func reset(id: StringName) -> void:
	var action: Action = get_action(id)
	if action == null:
		return
	for key: int in action.defaults:
		var holder: Action = owner_of(key)
		if holder != null and holder != action:
			holder.keys.erase(key)
	action.keys = action.defaults.duplicate()
	changed.emit()


func reset_all() -> void:
	for action: Action in _actions.values():
		action.keys = action.defaults.duplicate()
	changed.emit()


## The keys of every action, to go back to with restore().
func bindings() -> Dictionary[StringName, Array]:
	var now: Dictionary[StringName, Array] = {}
	for action: Action in _actions.values():
		now[action.id] = action.keys.duplicate()
	return now


func restore(earlier: Dictionary[StringName, Array]) -> void:
	for id: StringName in earlier:
		if _actions.has(id):
			_actions[id].keys.assign(earlier[id])
	changed.emit()


# The file --------------------------------------------------------------------------

## Reads the user's keys from `folder`. A missing or unreadable file gives the
## defaults; unknown actions and keys that cannot be read are left out. A key the
## file gives one action is taken from the action that has it by default.
func load_file(folder: String) -> void:
	for action: Action in _actions.values():
		action.keys = action.defaults.duplicate()
	var path: String = folder.path_join(FILE_NAME)
	if FileAccess.file_exists(path):
		var reader: JsonReader = JsonReader.parse(FileAccess.get_file_as_string(path))
		if not reader.has_errors() and reader.has("keys"):
			var keys: JsonReader = reader.child("keys")
			if not keys.has_errors():
				_read_keys(keys)
	changed.emit()


func _read_keys(reader: JsonReader) -> void:
	var given: Dictionary[int, bool] = {}
	for id_text: String in reader.keys():
		var action: Action = get_action(StringName(id_text))
		if action == null:
			continue
		var one: JsonReader = JsonReader.of({id_text: reader.raw()[id_text]})
		var texts: PackedStringArray = one.get_strings(id_text, MAX_KEYS)
		if one.has_errors():
			continue
		var keys: Array[int] = []
		for text: String in texts:
			var key: int = parse_key(text)
			# Each key once, to the first action the file gives it to.
			if key != KEY_NONE and refusal(key).is_empty() and not given.has(key) and not keys.has(key):
				keys.append(key)
		for key: int in keys:
			given[key] = true
		action.keys = keys
	# Defaults that the file gave to another action.
	for action: Action in _actions.values():
		if not reader.has(String(action.id)):
			action.keys = action.keys.filter(func(key: int) -> bool: return not given.has(key))


## Writes the keys that differ from the defaults to `folder`. Returns what went
## wrong, or an empty string.
func save_file(folder: String) -> String:
	var changed_keys: Dictionary = {}
	for action: Action in _actions.values():
		if not action.is_default():
			var texts: Array[String] = []
			for key: int in action.keys:
				texts.append(portable_text(key))
			changed_keys[String(action.id)] = texts
	var file: FileAccess = FileAccess.open(folder.path_join(FILE_NAME), FileAccess.WRITE)
	if file == null:
		return "The shortcuts could not be saved."
	file.store_string(JsonWriter.write({"format_version": FORMAT_VERSION, "keys": changed_keys}))
	file.close()
	return ""


# Key text ----------------------------------------------------------------------------

## Cmd on macOS, Ctrl elsewhere.
static func for_platform(key: int) -> int:
	if key & KEY_MASK_CMD_OR_CTRL == 0:
		return key
	return (key & ~KEY_MASK_CMD_OR_CTRL) | _command_mask()


## How a key is shown: "⌘⇧S" on macOS, "Ctrl+Shift+S" elsewhere.
static func key_text(key: int) -> String:
	var text: String = OS.get_keycode_string((key & KEY_CODE_MASK) as Key)
	var mac: bool = OS.has_feature("macos")
	if key & KEY_MASK_SHIFT:
		text = ("⇧" if mac else "Shift+") + text
	if key & KEY_MASK_ALT:
		text = ("⌥" if mac else "Alt+") + text
	if key & KEY_MASK_CTRL:
		text = ("⌃" if mac else "Ctrl+") + text
	if key & KEY_MASK_META:
		text = ("⌘" if mac else "Meta+") + text
	return text


## How a key is kept in the file: "Cmd+Shift+S", where Cmd means Cmd on macOS and
## Ctrl elsewhere, so the file works on every platform.
static func portable_text(key: int) -> String:
	var parts: PackedStringArray = []
	var command: int = _command_mask()
	if key & command:
		parts.append("Cmd")
	if key & (KEY_MASK_CTRL | KEY_MASK_META) & ~command:
		parts.append("Ctrl" if OS.has_feature("macos") else "Meta")
	if key & KEY_MASK_SHIFT:
		parts.append("Shift")
	if key & KEY_MASK_ALT:
		parts.append("Alt")
	parts.append(OS.get_keycode_string((key & KEY_CODE_MASK) as Key))
	return "+".join(parts)


## A key from portable_text(), or KEY_NONE.
static func parse_key(text: String) -> int:
	var parts: PackedStringArray = text.split("+")
	if parts.is_empty():
		return KEY_NONE
	var code: Key = OS.find_keycode_from_string(parts[parts.size() - 1])
	if code == KEY_NONE or parts[parts.size() - 1].is_empty():
		return KEY_NONE
	var key: int = code
	for at: int in parts.size() - 1:
		match parts[at]:
			"Cmd":
				key |= _command_mask()
			"Ctrl":
				key |= KEY_MASK_CTRL
			"Meta":
				key |= KEY_MASK_META
			"Shift":
				key |= KEY_MASK_SHIFT
			"Alt":
				key |= KEY_MASK_ALT
			_:
				return KEY_NONE
	return key


static func _command_mask() -> int:
	return KEY_MASK_META if OS.has_feature("macos") else KEY_MASK_CTRL
