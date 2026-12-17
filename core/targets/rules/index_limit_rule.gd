class_name IndexLimitRule
extends TargetRule
## Only the first `count` palette entries: what the mode's bitplanes can hold (32
## for Amiga LowRes, 16 for HiRes). Each run of pixels in a row that uses a
## higher entry is one place that breaks it.

var count: int


func _init(entries: int, rule_name: String = "Palette entries") -> void:
	count = clampi(entries, 1, 256)
	name = rule_name


func refusal(shown: Callable, _picture_size: Vector2i, _background: int, pixel: Vector2i, index: int) -> String:
	var old: int = shown.call(pixel.x, pixel.y)
	return "Uses entries past the first %d." % count if index >= count and old < count else ""


func check(picture: Image, background: int, area: Rect2i) -> Array[TargetClash]:
	var clashes: Array[TargetClash] = []
	var whole: Rect2i = places(area, picture.get_size())
	var data: PackedByteArray = picture.get_data()
	var width: int = picture.get_width()
	var message: String = "Uses entries past the first %d." % count
	for y: int in range(whole.position.y, whole.end.y):
		var first: int = -1
		for x: int in range(whole.position.x, whole.end.x):
			var outside: bool = TargetRule.index_at(data, width, x, y, background) >= count
			if outside and first < 0:
				first = x
			elif not outside and first >= 0:
				clashes.append(TargetClash.new(Rect2i(first, y, x - first, 1), message))
				first = -1
		if first >= 0:
			clashes.append(TargetClash.new(Rect2i(first, y, whole.end.x - first, 1), message))
	return clashes
