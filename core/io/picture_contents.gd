class_name PictureContents
extends RefCounted
## What an image codec read from a file: indexed frames, or a truecolour picture
## for the editor to quantize, or what went wrong.

## Empty when all is well.
var error: String = ""
## Things the user should know: colours changed, parts left out.
var warnings: Array[String] = []
## Indexed pictures; several for an animated GIF read with all its frames.
var frames: Array[IndexedPicture] = []
## Set instead of `frames` for a file that holds no palette (RGBA PNG, JPG, …).
var truecolor: Image = null
## How many frames the file holds (it may hold more than `frames` when only the
## first was read).
var frame_count: int = 0


static func failure(reason: String) -> PictureContents:
	var contents: PictureContents = PictureContents.new()
	contents.error = reason
	return contents


static func of_picture(picture: IndexedPicture) -> PictureContents:
	var contents: PictureContents = PictureContents.new()
	contents.frames.append(picture)
	contents.frame_count = 1
	return contents


static func of_truecolor(picture: Image) -> PictureContents:
	var contents: PictureContents = PictureContents.new()
	contents.truecolor = picture
	contents.frame_count = 1
	return contents


func is_ok() -> bool:
	return error.is_empty()


func warn(message: String) -> void:
	if not warnings.has(message):
		warnings.append(message)
