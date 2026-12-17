extends GdUnitTestSuite
## M6 safety: autosave (M6-09), recovery after a crash (M6-10), recent files
## (M6-11) and the question before unsaved changes are lost (M6-12).

var _folder: String = ""


func before_test() -> void:
	_folder = create_temp_dir("safety")
	AppSettings.folder = _folder
	for name_of_file: String in DirAccess.get_files_at(Autosave.folder()):
		DirAccess.remove_absolute(Autosave.folder().path_join(name_of_file))
	DirAccess.remove_absolute(RecentFiles.file_path())
	RecentFiles.clear()


func after_test() -> void:
	RecentFiles.keep = false
	RecentFiles.clear()
	AppSettings.folder = "user://"


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


## Paints with the pencil, one undo step: the document is then unsaved.
func _paint(screen: MainScreen, pixel: Vector2i) -> void:
	screen.session.tools.select(&"pencil")
	screen.session.press(pixel, Tool.Ink.PRIMARY)
	screen.session.release(pixel, Tool.Ink.PRIMARY)


func _index_at(document: Document, pixel: Vector2i) -> int:
	return document.get_layer(0).get_index(pixel.x, pixel.y)


func _unsaved_dialog(screen: MainScreen) -> ConfirmationDialog:
	return screen.find_child("UnsavedChanges", true, false) as ConfirmationDialog


# Unsaved changes (M6-12) ---------------------------------------------------------------

func test_closing_a_saved_document_quits_at_once() -> void:
	var screen: MainScreen = _screen()
	var quit: Array[bool] = [false]
	screen.quit_approved.connect(func() -> void: quit[0] = true)
	screen.request_quit()
	assert_bool(quit[0]).is_true()
	assert_bool(_unsaved_dialog(screen).visible).is_false()


func test_closing_with_unsaved_changes_asks_first() -> void:
	var screen: MainScreen = _screen()
	var quit: Array[bool] = [false]
	screen.quit_approved.connect(func() -> void: quit[0] = true)
	_paint(screen, Vector2i(1, 1))
	screen.request_quit()
	var dialog: ConfirmationDialog = _unsaved_dialog(screen)
	assert_bool(dialog.visible).is_true()
	assert_str(dialog.dialog_text).is_equal("Untitled has unsaved changes. Save them first?")
	assert_str(dialog.ok_button_text).is_equal("Save")
	dialog.get_cancel_button().pressed.emit()
	assert_bool(quit[0]).is_false()
	screen.request_quit()
	dialog.custom_action.emit(&"discard")
	assert_bool(quit[0]).is_true()
	assert_bool(dialog.visible).is_false()


func test_save_then_close() -> void:
	var screen: MainScreen = _screen()
	var quit: Array[bool] = [false]
	screen.quit_approved.connect(func() -> void: quit[0] = true)
	var path: String = _folder.path_join("kept.pforge")
	assert_str(screen.save_to(path)).is_empty()
	_paint(screen, Vector2i(2, 2))
	screen.request_quit()
	_unsaved_dialog(screen).get_ok_button().pressed.emit()
	assert_bool(quit[0]).is_true()
	assert_bool(screen.session.document.dirty).is_false()
	var other: MainScreen = _screen()
	other.open_path(path)
	assert_int(_index_at(other.session.document, Vector2i(2, 2))).is_equal(screen.session.document.primary_index)


func test_save_asks_for_a_name_first_when_untitled() -> void:
	var screen: MainScreen = _screen()
	var quit: Array[bool] = [false]
	screen.quit_approved.connect(func() -> void: quit[0] = true)
	_paint(screen, Vector2i(2, 2))
	screen.request_quit()
	_unsaved_dialog(screen).get_ok_button().pressed.emit()
	# Waiting for Save As.
	assert_bool(quit[0]).is_false()
	assert_str(screen.save_to(_folder.path_join("named"))).is_empty()
	assert_bool(quit[0]).is_true()


func test_new_and_open_ask_too() -> void:
	var screen: MainScreen = _screen()
	_paint(screen, Vector2i(1, 1))
	for item: MainScreen.FileItem in [MainScreen.FileItem.NEW, MainScreen.FileItem.OPEN, MainScreen.FileItem.IMPORT]:
		screen.run_file_item(item)
		assert_bool(_unsaved_dialog(screen).visible).is_true()
		_unsaved_dialog(screen).get_cancel_button().pressed.emit()
	assert_bool(screen.session.document.dirty).is_true()


# Autosave (M6-09) ----------------------------------------------------------------------

func test_autosave_writes_only_unsaved_changes() -> void:
	var screen: MainScreen = _screen()
	var autosave: Autosave = screen.autosave
	assert_str(autosave.document_path()).starts_with(_folder.path_join("autosave"))
	# Nothing to keep yet.
	assert_str(screen.autosave_now()).is_empty()
	assert_bool(autosave.exists()).is_false()
	_paint(screen, Vector2i(3, 4))
	assert_str(screen.autosave_now()).is_empty()
	assert_bool(autosave.exists()).is_true()
	var kept: LoadResult = DocumentFile.read(autosave.document_path())
	assert_int(_index_at(kept.document, Vector2i(3, 4))).is_equal(screen.session.document.primary_index)
	# No change since: not written again.
	DirAccess.remove_absolute(autosave.document_path())
	screen.autosave_now()
	assert_bool(autosave.exists()).is_false()
	_paint(screen, Vector2i(5, 5))
	screen.autosave_now()
	assert_bool(autosave.exists()).is_true()


func test_saving_or_leaving_the_document_removes_its_autosave() -> void:
	var screen: MainScreen = _screen()
	_paint(screen, Vector2i(1, 1))
	screen.autosave_now()
	assert_bool(screen.autosave.exists()).is_true()
	screen.save_to(_folder.path_join("saved"))
	assert_bool(screen.autosave.exists()).is_false()
	# Undo past the save: unsaved again.
	screen.session.undo()
	screen.autosave_now()
	assert_bool(screen.autosave.exists()).is_true()
	# Back to the saved state: nothing to keep.
	screen.session.redo()
	assert_bool(screen.autosave.exists()).is_false()
	_paint(screen, Vector2i(2, 2))
	screen.autosave_now()
	screen.session.new_document(Vector2i(16, 16))
	assert_bool(screen.autosave.exists()).is_false()
	_paint(screen, Vector2i(2, 2))
	screen.autosave_now()
	screen.request_quit()
	_unsaved_dialog(screen).custom_action.emit(&"discard")
	assert_bool(screen.autosave.exists()).is_false()


func test_autosave_waits_for_the_stroke_to_end() -> void:
	var screen: MainScreen = _screen()
	_paint(screen, Vector2i(1, 1))
	screen.session.press(Vector2i(2, 2), Tool.Ink.PRIMARY)
	screen.autosave_now()
	assert_bool(screen.autosave.exists()).is_false()
	screen.session.release(Vector2i(2, 2), Tool.Ink.PRIMARY)
	screen.autosave_now()
	assert_bool(screen.autosave.exists()).is_true()


func test_the_timer_runs_only_in_the_app() -> void:
	var screen: MainScreen = _screen()
	var timer: Timer = screen.find_child("AutosaveTimer", true, false) as Timer
	assert_object(timer).is_not_null()
	assert_bool(timer.is_stopped()).is_true()


# Recovery (M6-10) ----------------------------------------------------------------------

## A run that autosaved and then ended without quitting.
func _crashed_run(file_path: String = "") -> MainScreen:
	var crashed: MainScreen = _screen()
	if not file_path.is_empty():
		crashed.save_to(file_path)
	_paint(crashed, Vector2i(6, 7))
	assert_str(crashed.autosave_now()).is_empty()
	return crashed


func test_a_crash_leaves_autosaves_that_are_offered_on_start() -> void:
	var crashed: MainScreen = _crashed_run()
	var screen: MainScreen = _screen()
	var entries: Array[Autosave.Entry] = Autosave.leftovers(screen.autosave.id)
	assert_int(entries.size()).is_equal(1)
	assert_str(entries[0].id).is_equal(crashed.autosave.id)
	assert_str(entries[0].title).is_equal("Untitled")
	assert_str(entries[0].describe()).starts_with("Untitled, autosaved ")
	# A run's own autosave is not a leftover.
	assert_array(Autosave.leftovers(crashed.autosave.id)).is_empty()
	screen.offer_recovery()
	var dialog: RecoveryDialog = screen.find_child("Recovery", true, false) as RecoveryDialog
	assert_bool(dialog.visible).is_true()
	assert_int(dialog.get_entries().size()).is_equal(1)


func test_restore_opens_the_work_as_unsaved() -> void:
	var original: String = _folder.path_join("work.pforge")
	var crashed: MainScreen = _crashed_run(original)
	var color: int = crashed.session.document.primary_index
	var screen: MainScreen = _screen()
	screen.offer_recovery()
	var dialog: RecoveryDialog = screen.find_child("Recovery", true, false) as RecoveryDialog
	dialog.get_ok_button().pressed.emit()
	var document: Document = screen.session.document
	assert_int(_index_at(document, Vector2i(6, 7))).is_equal(color)
	assert_str(document.file_path).is_equal(original)
	assert_bool(document.dirty).is_true()
	assert_str(screen.window_title()).is_equal("work.pforge* — PixelForge")
	# Undo cannot reach a "saved" state: the file on disk is older.
	_paint(screen, Vector2i(1, 1))
	screen.session.undo()
	assert_bool(document.dirty).is_true()
	# The old autosave became this run's.
	assert_bool(FileAccess.file_exists(crashed.autosave.document_path())).is_false()
	assert_bool(screen.autosave.exists()).is_true()
	assert_array(Autosave.leftovers(screen.autosave.id)).is_empty()


func test_delete_and_later() -> void:
	var first: MainScreen = _crashed_run()
	var second: MainScreen = _crashed_run()
	var screen: MainScreen = _screen()
	screen.offer_recovery()
	var dialog: RecoveryDialog = screen.find_child("Recovery", true, false) as RecoveryDialog
	assert_int(dialog.get_entries().size()).is_equal(2)
	# Newest first.
	assert_str(dialog.get_entries()[0].id).is_equal(second.autosave.id)
	dialog.select(0)
	dialog.custom_action.emit(&"delete")
	assert_bool(FileAccess.file_exists(second.autosave.document_path())).is_false()
	assert_int(dialog.get_entries().size()).is_equal(1)
	assert_bool(dialog.visible).is_true()
	dialog.get_cancel_button().pressed.emit()
	# Later keeps it for the next start.
	assert_bool(FileAccess.file_exists(first.autosave.document_path())).is_true()
	assert_int(Autosave.leftovers(screen.autosave.id).size()).is_equal(1)


func test_another_running_app_and_broken_notes_are_left_out() -> void:
	var crashed: MainScreen = _crashed_run()
	var info: String = crashed.autosave.info_path()
	var text: String = FileAccess.get_file_as_string(info)
	# Another PixelForge, still open: a running process of the same user that Godot
	# did not start, which OS.is_process_running() cannot see. Godot's parent is one.
	var output: Array = []
	OS.execute("ps", ["-o", "ppid=", "-p", str(OS.get_process_id())], output)
	var other: int = int(str(output[0]).strip_edges()) if not output.is_empty() else 0
	assert_int(other).is_greater(1)
	assert_bool(Autosave.is_running(other)).is_true()
	assert_bool(Autosave.is_running(OS.get_process_id())).is_true()
	var file: FileAccess = FileAccess.open(info, FileAccess.WRITE)
	assert_str(text).contains("\"pid\":%d" % OS.get_process_id())
	file.store_string(text.replace("\"pid\":%d" % OS.get_process_id(), "\"pid\":%d" % other))
	file.close()
	assert_array(Autosave.leftovers("")).is_empty()
	assert_bool(FileAccess.file_exists(info)).is_true()
	# A process that has ended: its autosave is a leftover.
	var ended: int = OS.create_process("/bin/sleep", ["30"])
	assert_int(ended).is_greater(1)
	if ended > 1:
		OS.kill(ended)
	while OS.is_process_running(ended):
		await get_tree().process_frame
	assert_bool(Autosave.is_running(ended)).is_false()
	file = FileAccess.open(info, FileAccess.WRITE)
	file.store_string(text.replace("\"pid\":%d" % OS.get_process_id(), "\"pid\":%d" % ended))
	file.close()
	assert_int(Autosave.leftovers("").size()).is_equal(1)
	# Notes that cannot be read, or without their document, are removed.
	file = FileAccess.open(info, FileAccess.WRITE)
	file.store_string("not json")
	file.close()
	assert_array(Autosave.leftovers("")).is_empty()
	assert_bool(FileAccess.file_exists(info)).is_false()
	var lone: String = Autosave.folder().path_join("lone.json")
	file = FileAccess.open(lone, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	assert_array(Autosave.leftovers("")).is_empty()
	assert_bool(FileAccess.file_exists(lone)).is_false()


# Recent files (M6-11) ------------------------------------------------------------------

func test_opened_saved_and_imported_files_are_listed_newest_first() -> void:
	RecentFiles.keep = true
	var screen: MainScreen = _screen()
	var first: String = _folder.path_join("first.pforge")
	var second: String = _folder.path_join("second.pforge")
	screen.save_to(first)
	screen.save_to(second)
	var picture: String = _folder.path_join("picture.png")
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.save_png(picture)
	# A truecolour picture: listed once its import dialog is done.
	screen.import_from(picture)
	assert_array(Array(RecentFiles.paths())).is_equal([second, first])
	assert_str(screen.finish_truecolor_import()).is_empty()
	screen.open_path(first)
	assert_array(Array(RecentFiles.paths())).is_equal([first, picture, second])
	for at: int in 12:
		RecentFiles.add(_folder.path_join("%d.pforge" % at))
	assert_int(RecentFiles.paths().size()).is_equal(RecentFiles.MAX_COUNT)
	# Kept between sessions.
	var kept: PackedStringArray = RecentFiles.paths()
	RecentFiles.load_file()
	assert_array(Array(RecentFiles.paths())).is_equal(Array(kept))


func test_the_open_recent_menu() -> void:
	var screen: MainScreen = _screen()
	var menu: PopupMenu = screen.find_child("Recent", true, false) as PopupMenu
	menu.about_to_popup.emit()
	assert_str(menu.get_item_text(0)).is_equal("No Recent Files")
	assert_bool(menu.is_item_disabled(0)).is_true()
	var path: String = _folder.path_join("shown.pforge")
	screen.save_to(path)
	_paint(screen, Vector2i(1, 1))
	menu.about_to_popup.emit()
	assert_str(menu.get_item_text(0)).is_equal("shown.pforge — " + _folder.get_file())
	assert_str(menu.get_item_tooltip(0)).is_equal(path)
	# Unsaved changes: asks first.
	menu.id_pressed.emit(0)
	assert_bool(_unsaved_dialog(screen).visible).is_true()
	_unsaved_dialog(screen).custom_action.emit(&"discard")
	assert_bool(screen.session.document.dirty).is_false()
	assert_int(_index_at(screen.session.document, Vector2i(1, 1))).is_equal(0)
	menu.id_pressed.emit(MainScreen.CLEAR_RECENT_ITEM)
	assert_array(Array(RecentFiles.paths())).is_empty()


func test_a_missing_recent_file_leaves_the_list() -> void:
	var screen: MainScreen = _screen()
	var gone: String = _folder.path_join("gone.pforge")
	RecentFiles.add(gone)
	assert_str(screen.open_recent(gone)).is_equal("gone.pforge is no longer there.")
	assert_array(Array(RecentFiles.paths())).is_empty()


func test_tests_never_write_the_users_recent_list() -> void:
	RecentFiles.add(_folder.path_join("a.pforge"))
	assert_bool(FileAccess.file_exists(RecentFiles.file_path())).is_false()
