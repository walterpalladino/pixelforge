extends GdUnitTestSuite
## Slow jobs on a worker thread (WorkDialog): the app keeps drawing and says what
## it is doing, the rest of the app waits, and the result lands as one undo step.
## Headless runs normally do jobs at once; these tests turn the thread on.


func before_test() -> void:
	AppSettings.folder = create_temp_dir("work_dialog")
	WorkDialog.threaded = true


func after_test() -> void:
	WorkDialog.threaded = DisplayServer.get_name() != "headless"
	AppSettings.folder = "user://"


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


func test_a_job_runs_on_a_thread_while_the_dialog_shows() -> void:
	var dialog: WorkDialog = auto_free(WorkDialog.new())
	add_child(dialog)
	var main: int = OS.get_thread_caller_id()
	var record: Dictionary[String, int] = {}
	var job: Callable = func() -> void:
		record["job"] = OS.get_thread_caller_id()
		OS.delay_msec(300)
	var done: Callable = func() -> void:
		record["done"] = OS.get_thread_caller_id()
	assert_bool(dialog.run("Doing something slow...", job, done)).is_true()
	await get_tree().process_frame
	assert_bool(dialog.visible).is_true()
	assert_bool(dialog.is_working()).is_true()
	assert_str(dialog.message()).is_equal("Doing something slow...")
	# One job at a time.
	assert_bool(dialog.run("Another", job, done)).is_false()
	# It cannot be closed while the job runs.
	dialog.hide()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(dialog.visible).is_true()
	await await_signal_on(dialog, "finished", [], 10000)
	assert_bool(dialog.visible).is_false()
	assert_bool(dialog.is_working()).is_false()
	assert_int(record["job"]).is_not_equal(main)
	assert_int(record["done"]).is_equal(main)


func test_converting_to_a_target_runs_on_a_thread() -> void:
	var screen: MainScreen = _screen()
	var session: EditorSession = screen.session
	session.document.get_layer(0).get_image().fill(IndexImage.encode(3, IndexImage.OPAQUE))
	var dialog: ConvertTargetDialog = screen.find_child("ConvertTarget", true, false) as ConvertTargetDialog
	screen.choose_target(ZxSpectrumProfile.ID, &"screen", &"screen")
	dialog.set_dithering(ColorMapper.Dithering.ORDERED)
	var steps: int = session.undo_stack.undo_count()
	dialog.confirmed.emit()
	dialog.hide()
	var work: WorkDialog = screen.work_dialog()
	assert_bool(work.is_working()).is_true()
	assert_str(work.message()).is_equal("Converting the picture to ZX Spectrum, Screen...")
	# Nothing changes the document meanwhile.
	assert_bool(session.is_converting()).is_true()
	assert_str(session.resize_palette(8)).is_equal(EditorSession.PROBLEM_BUSY)
	await await_signal_on(work, "finished", [], 30000)
	assert_bool(session.is_converting()).is_false()
	assert_that(session.document.size).is_equal(Vector2i(256, 192))
	assert_str(TargetCheck.target_text(session.document)).is_equal("zx_spectrum / screen / screen")
	assert_int(session.undo_stack.undo_count()).is_equal(steps + 1)
	session.undo()
	assert_str(String(session.document.target_profile)).is_empty()
	assert_that(session.document.size).is_equal(Document.DEFAULT_SIZE)


func test_a_conversion_for_another_document_changes_nothing() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(64, 48)))
	var conversion: TargetConversion = session.begin_target_conversion(ZxSpectrumProfile.ID, &"screen", &"screen",
		TargetConvert.Fit.STRETCH, true)
	assert_str(conversion.problem).is_empty()
	conversion.compute()
	session.set_document(Document.create(Vector2i(64, 48)))
	assert_str(session.finish_target_conversion(conversion)).contains("left as it was")
	assert_that(session.document.size).is_equal(Vector2i(64, 48))
	assert_bool(session.is_converting()).is_false()
