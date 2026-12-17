class_name Autosave
extends RefCounted
## Autosaves (M6-09) and what is left of them after a crash (M6-10).
##
## Each run of the app keeps its working document in the "autosave" folder of
## the user folder, as "<run id>.pforge" (a normal document file) beside
## "<run id>.json": the document's own file (empty while untitled), its title, when
## it was saved and the process that saved it. Saving the document, or leaving it,
## removes them; quitting normally too. Files whose process has ended are what a
## crash left behind: leftovers().

const FOLDER_NAME: String = "autosave"
const INFO_EXTENSION: String = "json"
const FORMAT_VERSION: int = 1

## This run's id: the name of its files.
var id: String


## What one autosave holds.
class Entry:
	extends RefCounted
	var id: String = ""
	## The document file in the autosave folder.
	var autosave_path: String = ""
	## The document's own file, or "" for an untitled one.
	var file_path: String = ""
	var title: String = ""
	## Seconds since 1970 (UTC).
	var saved_at: float = 0.0
	var pid: int = 0

	## "Picture.pforge, autosaved 2026-12-17 14:03"
	func describe() -> String:
		return "%s, autosaved %s" % [title, Autosave.local_time_text(saved_at)]


func _init(run_id: String = "") -> void:
	id = run_id if not run_id.is_empty() else "%d-%d-%d" % [int(Time.get_unix_time_from_system()), OS.get_process_id(),
		Time.get_ticks_usec()]


static func folder() -> String:
	return AppSettings.folder.path_join(FOLDER_NAME)


func document_path() -> String:
	return folder().path_join("%s.%s" % [id, DocumentFile.EXTENSION])


func info_path() -> String:
	return folder().path_join("%s.%s" % [id, INFO_EXTENSION])


func exists() -> bool:
	return FileAccess.file_exists(document_path())


## Writes the document as it is now. Returns what went wrong, or "".
func write(document: Document, title: String) -> String:
	var made: Error = DirAccess.make_dir_recursive_absolute(folder())
	if made != OK:
		return "Could not make the autosave folder: %s." % error_string(made)
	var problem: String = DocumentFile.write(document, document_path())
	if not problem.is_empty():
		return problem
	var file: FileAccess = FileAccess.open(info_path(), FileAccess.WRITE)
	if file == null:
		return "Could not write the autosave notes."
	file.store_string(JsonWriter.write({
		"format_version": FORMAT_VERSION,
		"file_path": document.file_path,
		"title": title,
		"saved_at": Time.get_unix_time_from_system(),
		"pid": OS.get_process_id(),
	}))
	file.close()
	return ""


## Removes this run's autosave, if any.
func remove() -> void:
	discard_files(id)


## The autosaves of runs that ended without removing theirs, newest first. Those
## of another PixelForge still running are left alone; notes without a document
## are removed.
static func leftovers(own_id: String) -> Array[Entry]:
	var found: Array[Entry] = []
	var names: PackedStringArray = DirAccess.get_files_at(folder())
	for file_name: String in names:
		if file_name.get_extension() != INFO_EXTENSION:
			continue
		var entry_id: String = file_name.get_basename()
		if entry_id == own_id:
			continue
		var entry: Entry = _read_entry(entry_id)
		if entry == null:
			discard_files(entry_id)
			continue
		if entry.pid != OS.get_process_id() and is_running(entry.pid):
			continue
		found.append(entry)
	found.sort_custom(func(a: Entry, b: Entry) -> bool: return a.saved_at > b.saved_at)
	return found


## Whether a process is running. OS.is_process_running() cannot tell for a
## process Godot did not start (on macOS and Linux it always says no), so this asks
## the system: `kill -0` (works for the user's own processes, as another
## PixelForge is), or `tasklist` on Windows.
static func is_running(pid: int) -> bool:
	if pid <= 0:
		return false
	if OS.has_feature("windows"):
		var output: Array = []
		OS.execute("tasklist", ["/FI", "PID eq %d" % pid, "/NH", "/FO", "CSV"], output)
		return not output.is_empty() and str(output[0]).contains("\"%d\"" % pid)
	return OS.execute("kill", ["-0", str(pid)]) == 0


## The document of an autosave, with its own file name back, not yet saved.
static func restore(entry: Entry) -> LoadResult:
	var result: LoadResult = DocumentFile.read(entry.autosave_path)
	if result.is_ok():
		result.document.mark_saved(entry.file_path)
		result.document.mark_dirty()
	return result


static func discard_files(entry_id: String) -> void:
	for extension: String in [DocumentFile.EXTENSION, INFO_EXTENSION]:
		var path: String = folder().path_join("%s.%s" % [entry_id, extension])
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


## "2026-12-17 14:03" in the computer's time zone.
static func local_time_text(unix: float) -> String:
	var zone: Dictionary = Time.get_time_zone_from_system()
	var bias: int = zone["bias"] if zone.has("bias") else 0
	return Time.get_datetime_string_from_unix_time(int(unix) + bias * 60, true).left(16)


static func _read_entry(entry_id: String) -> Entry:
	var entry: Entry = Entry.new()
	entry.id = entry_id
	entry.autosave_path = folder().path_join("%s.%s" % [entry_id, DocumentFile.EXTENSION])
	if not FileAccess.file_exists(entry.autosave_path):
		return null
	var reader: JsonReader = JsonReader.parse(FileAccess.get_file_as_string(
		folder().path_join("%s.%s" % [entry_id, INFO_EXTENSION])))
	if reader.has_errors():
		return null
	entry.file_path = reader.get_string("file_path")
	entry.title = reader.get_string("title")
	entry.saved_at = reader.get_float("saved_at", 0.0, 1.0e12)
	entry.pid = reader.get_int("pid", 0, 1 << 31)
	return entry if not reader.has_errors() else null
