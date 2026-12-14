class_name JsonWriter
extends RefCounted
## Writes JSON for people: key order is kept, and any object or list holding only
## simple values goes on one line, so a shape is one line in a diff.


static func write(data: Dictionary) -> String:
	return _repair(_object(data, "")) + "\n"


## Godot writes a vertical tab as "\v", which JSON does not allow and Godot itself
## cannot read. Splitting at escaped backslashes leaves text like "C:\\v" alone.
static func _repair(json: String) -> String:
	var parts: PackedStringArray = json.split("\\\\")
	for index: int in parts.size():
		parts[index] = parts[index].replace("\\v", "\\u000b")
	return "\\\\".join(parts)


static func _object(data: Dictionary, indent: String) -> String:
	if not _has_nested_objects(data.values()):
		return JSON.stringify(data, "", false)
	var inner: String = indent + "\t"
	var lines: PackedStringArray = PackedStringArray()
	for key: String in data:
		var text: String = ""
		if data[key] is Dictionary:
			var object: Dictionary = data[key]
			text = _object(object, inner)
		elif data[key] is Array:
			var list: Array = data[key]
			text = _list(list, inner)
		else:
			text = JSON.stringify(data[key], "", false)
		lines.append("%s%s: %s" % [inner, JSON.stringify(key), text])
	return "{\n%s\n%s}" % [",\n".join(lines), indent]


static func _list(items: Array, indent: String) -> String:
	var inner: String = indent + "\t"
	var lines: PackedStringArray = PackedStringArray()
	for index: int in items.size():
		if not items[index] is Dictionary:
			return JSON.stringify(items, "", false)
		var object: Dictionary = items[index]
		lines.append(inner + _object(object, inner))
	if lines.is_empty():
		return "[]"
	return "[\n%s\n%s]" % [",\n".join(lines), indent]


static func _has_nested_objects(values: Array) -> bool:
	for index: int in values.size():
		if values[index] is Dictionary:
			return true
		if values[index] is Array:
			var list: Array = values[index]
			if not list.is_empty() and list[0] is Dictionary:
				return true
	return false
