class_name PictureFile
extends RefCounted
## Picture files in and out: picks the codec by the file's first bytes (then by
## extension), and by extension when saving. Indexed formats keep their palette
## order through the custom codecs; JPG, WebP, TGA and truecolour PNG or BMP come
## back as an Image for the editor to quantize.

enum Format { PNG, GIF, ILBM, BMP, PCX }

const EXTENSIONS: Dictionary[String, Format] = {
	"png": Format.PNG, "gif": Format.GIF, "iff": Format.ILBM, "ilbm": Format.ILBM, "lbm": Format.ILBM,
	"bmp": Format.BMP, "pcx": Format.PCX,
}
const TRUECOLOR_EXTENSIONS: PackedStringArray = ["jpg", "jpeg", "webp", "tga"]
const IMPORT_FILTERS: PackedStringArray = [
	"*.png, *.gif, *.iff, *.ilbm, *.lbm, *.bmp, *.pcx, *.jpg, *.jpeg, *.webp, *.tga ; Pictures",
]
const EXPORT_FILTERS: PackedStringArray = [
	"*.png ; PNG (indexed)", "*.gif ; GIF", "*.iff, *.ilbm, *.lbm ; IFF ILBM (Deluxe Paint)",
	"*.bmp ; BMP (8-bit)", "*.pcx ; PCX (8-bit)",
]
const NAMES: Dictionary[Format, String] = {
	Format.PNG: "PNG", Format.GIF: "GIF", Format.ILBM: "ILBM", Format.BMP: "BMP", Format.PCX: "PCX",
}


static func read(path: String, all_frames: bool = false) -> PictureContents:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return PictureContents.failure("\"%s\" could not be read." % path.get_file())
	return read_bytes(bytes, path.get_extension().to_lower(), all_frames)


static func read_bytes(bytes: PackedByteArray, extension: String, all_frames: bool = false) -> PictureContents:
	if PngCodec.is_png(bytes):
		return PngCodec.read(bytes)
	if GifCodec.is_gif(bytes):
		return GifCodec.read(bytes, all_frames)
	if IlbmCodec.is_iff(bytes):
		return IlbmCodec.read(bytes)
	if BmpCodec.is_bmp(bytes):
		return BmpCodec.read(bytes)
	if extension == "pcx" or (PcxCodec.is_pcx(bytes) and not TRUECOLOR_EXTENSIONS.has(extension)):
		return PcxCodec.read(bytes)
	var image: Image = Image.new()
	var loaded: Error = FAILED
	match extension:
		"jpg", "jpeg":
			loaded = image.load_jpg_from_buffer(bytes)
		"webp":
			loaded = image.load_webp_from_buffer(bytes)
		"tga":
			loaded = image.load_tga_from_buffer(bytes)
	if loaded != OK or image.is_empty():
		return PictureContents.failure("\"%s\" is not a picture PixelForge can read." % extension.to_upper())
	return PictureContents.of_truecolor(image)


## How many frames a file holds (a GIF may hold several); 1 for other pictures,
## 0 when it cannot be read.
static func frame_count(path: String) -> int:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return 0
	return GifCodec.frame_count(bytes) if GifCodec.is_gif(bytes) else 1


## The format for a file name's extension; -1 when it is none of them.
static func format_for(path: String) -> int:
	var extension: String = path.get_extension().to_lower()
	return EXTENSIONS[extension] if EXTENSIONS.has(extension) else -1


## Whether a format can keep transparent pixels.
static func keeps_transparency(format: Format) -> bool:
	return format == Format.PNG or format == Format.GIF or format == Format.ILBM


## Whether transparency needs a palette entry of its own (ILBM uses a mask plane).
static func needs_transparent_entry(format: Format) -> bool:
	return format == Format.PNG or format == Format.GIF


static func encode(picture: IndexedPicture, format: Format) -> PackedByteArray:
	match format:
		Format.PNG:
			return PngCodec.write(picture)
		Format.GIF:
			var frames: Array[IndexedPicture] = [picture]
			return GifCodec.write(frames)
		Format.ILBM:
			return IlbmCodec.write(picture)
		Format.BMP:
			return BmpCodec.write(picture)
		_:
			return PcxCodec.write(picture)


## Writes bytes to a file; returns what went wrong, or "". Writes beside the file
## first, so a failed save leaves the old file whole.
static func save_bytes(bytes: PackedByteArray, path: String) -> String:
	var unfinished: String = path + ".saving"
	var file: FileAccess = FileAccess.open(unfinished, FileAccess.WRITE)
	if file == null:
		return "\"%s\" could not be saved." % path.get_file()
	file.store_buffer(bytes)
	var error: Error = file.get_error()
	file.close()
	if error != OK:
		DirAccess.remove_absolute(unfinished)
		return "\"%s\" could not be saved." % path.get_file()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if DirAccess.rename_absolute(unfinished, path) != OK:
		return "\"%s\" could not be saved." % path.get_file()
	return ""
