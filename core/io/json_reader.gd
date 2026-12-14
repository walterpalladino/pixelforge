class_name JsonReader
extends RefCounted
## Reads one JSON object with type and range checks. This is the only place that
## handles untyped JSON values.
##
## A failed read records an error naming the path and returns a harmless value, so
## callers read everything and then check `has_errors()`. Readers from `child()`
## and `children()` share the same errors.

var _data: Dictionary = {}
var _path: String = ""
var _errors: Array[String] = []


## The text must hold a JSON object; otherwise the reader starts with an error.
static func parse(text: String) -> JsonReader:
	var reader: JsonReader = JsonReader.new()
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		reader._errors.append("Not valid JSON, line %d: %s" % [
			json.get_error_line() + 1, json.get_error_message()])
	elif json.data is Dictionary:
		reader._data = json.data
	else:
		reader._errors.append("Not a JSON object")
	return reader


## For values that have been read already.
static func of(data: Dictionary) -> JsonReader:
	var reader: JsonReader = JsonReader.new()
	reader._data = data
	return reader


func has_errors() -> bool:
	return not _errors.is_empty()


func first_error() -> String:
	return _errors[0] if has_errors() else ""


## Records a problem found by the caller.
func fail(key: String, problem: String) -> void:
	_errors.append("%s: %s" % [_path + key, problem])


## The object itself, for changing it before it is read.
func raw() -> Dictionary:
	return _data


func has(key: String) -> bool:
	return _data.has(key)


func keys() -> Array[String]:
	var names: Array[String] = []
	for key: String in _data:
		names.append(key)
	return names


func get_bool(key: String) -> bool:
	if _expect(key, TYPE_BOOL, "true or false"):
		return _data[key]
	return false


func get_string(key: String) -> String:
	if _expect(key, TYPE_STRING, "text"):
		return _data[key]
	return ""


func get_float(key: String, low: float, high: float) -> float:
	if not _expect(key, TYPE_FLOAT, "a number"):
		return low
	var number: float = _data[key]
	if not (number >= low and number <= high):
		fail(key, "must be from %s to %s" % [low, high])
		return low
	return number


func get_int(key: String, low: int, high: int) -> int:
	if not _expect(key, TYPE_FLOAT, "a whole number"):
		return low
	var number: float = _data[key]
	if number != floorf(number) or number < low or number > high:
		fail(key, "must be a whole number from %d to %d" % [low, high])
		return low
	return int(number)


## `names` is the enum itself, such as `Layer.Kind`.
func get_enum(key: String, names: Dictionary) -> int:
	var name: String = get_string(key)
	if names.has(name):
		return names[name]
	if _data.get(key) is String:
		fail(key, "unknown value \"%s\"" % name)
	return 0


func get_floats(key: String, max_count: int, limit: float) -> PackedFloat64Array:
	var numbers: PackedFloat64Array = PackedFloat64Array()
	for item: Variant in _array(key, max_count):
		if not item is float:
			fail(key, "must hold only numbers")
			return PackedFloat64Array()
		var number: float = item
		if not absf(number) <= limit:
			fail(key, "number out of range")
			return PackedFloat64Array()
		numbers.append(number)
	return numbers


func get_strings(key: String, max_count: int) -> PackedStringArray:
	var strings: PackedStringArray = PackedStringArray()
	for item: Variant in _array(key, max_count):
		if not item is String:
			fail(key, "must hold only text")
			return PackedStringArray()
		var string: String = item
		strings.append(string)
	return strings


func child(key: String) -> JsonReader:
	if _expect(key, TYPE_DICTIONARY, "an object"):
		var value: Dictionary = _data[key]
		return _reader_for(value, _path + key + ".")
	return _reader_for({}, _path + key + ".")


func children(key: String, max_count: int) -> Array[JsonReader]:
	var readers: Array[JsonReader] = []
	var items: Array = _array(key, max_count)
	for index: int in items.size():
		if not items[index] is Dictionary:
			fail("%s[%d]" % [key, index], "must be an object")
			return []
		var value: Dictionary = items[index]
		readers.append(_reader_for(value, "%s%s[%d]." % [_path, key, index]))
	return readers


func _array(key: String, max_count: int) -> Array:
	if not _expect(key, TYPE_ARRAY, "a list"):
		return []
	var items: Array = _data[key]
	if items.size() > max_count:
		fail(key, "has %d entries, the limit is %d" % [items.size(), max_count])
		return []
	return items


func _expect(key: String, type: int, description: String) -> bool:
	if not _data.has(key):
		fail(key, "missing")
		return false
	# Accept whole numbers whether the parser produced an int or a float.
	if type == TYPE_FLOAT and typeof(_data[key]) == TYPE_INT:
		var whole: int = _data[key]
		_data[key] = float(whole)
	if typeof(_data[key]) != type:
		fail(key, "must be %s" % description)
		return false
	return true


func _reader_for(data: Dictionary, path: String) -> JsonReader:
	var reader: JsonReader = JsonReader.new()
	reader._data = data
	reader._path = path
	reader._errors = _errors
	return reader
