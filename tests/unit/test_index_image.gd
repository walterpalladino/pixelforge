extends GdUnitTestSuite


func test_new_pictures_are_rg8_and_transparent() -> void:
	var picture: Image = IndexImage.create(Vector2i(4, 3))
	assert_int(picture.get_format()).is_equal(Image.FORMAT_RG8)
	assert_that(picture.get_size()).is_equal(Vector2i(4, 3))
	for value: int in picture.get_data():
		assert_int(value).is_equal(0)


func test_every_index_round_trips_through_rg8() -> void:
	var picture: Image = IndexImage.create(Vector2i(16, 16))
	for index: int in 256:
		IndexImage.put(picture, index & 15, index >> 4, index, IndexImage.OPAQUE)
	for index: int in 256:
		assert_int(IndexImage.get_index(picture, index & 15, index >> 4)).is_equal(index)
		assert_int(IndexImage.get_coverage(picture, index & 15, index >> 4)).is_equal(255)


func test_bytes_are_index_then_coverage() -> void:
	var picture: Image = IndexImage.create(Vector2i(2, 1))
	IndexImage.put(picture, 1, 0, 200, IndexImage.OPAQUE)
	assert_array(Array(picture.get_data())).is_equal([0, 0, 200, 255])


func test_transparent_pixels_are_stored_as_zero() -> void:
	var picture: Image = IndexImage.create(Vector2i(1, 1))
	IndexImage.put(picture, 0, 0, 77, IndexImage.TRANSPARENT)
	assert_array(Array(picture.get_data())).is_equal([0, 0])


func test_any_coverage_above_zero_is_opaque() -> void:
	var picture: Image = IndexImage.create(Vector2i(1, 1))
	IndexImage.put(picture, 0, 0, 9, 1)
	assert_int(IndexImage.get_coverage(picture, 0, 0)).is_equal(255)


func test_indices_round_trip() -> void:
	var indices: PackedInt32Array = PackedInt32Array([0, 255, IndexImage.EMPTY, 17, 3, IndexImage.EMPTY])
	var picture: Image = IndexImage.from_indices(indices, Vector2i(3, 2))
	assert_array(Array(IndexImage.to_indices(picture))).is_equal(Array(indices))


func test_rects_read_and_write_back() -> void:
	var picture: Image = IndexImage.from_indices(PackedInt32Array([1, 2, 3, 4, 5, 6, 7, 8, 9]), Vector2i(3, 3))
	var saved: Image = IndexImage.read_rect(picture, Rect2i(1, 1, 2, 2))
	var before: Image = picture.duplicate() as Image
	IndexImage.put(picture, 2, 2, 0, IndexImage.TRANSPARENT)
	IndexImage.put(picture, 1, 1, 100, IndexImage.OPAQUE)
	IndexImage.write_rect(picture, saved, Vector2i(1, 1))
	assert_bool(IndexImage.same(picture, before)).is_true()


func test_fingerprint_tells_pictures_apart() -> void:
	var a: Image = IndexImage.from_indices(PackedInt32Array([1, 2]), Vector2i(2, 1))
	var b: Image = IndexImage.from_indices(PackedInt32Array([2, 1]), Vector2i(2, 1))
	assert_str(IndexImage.fingerprint(a)).is_not_equal(IndexImage.fingerprint(b))
	assert_str(IndexImage.fingerprint(a)).is_equal(IndexImage.fingerprint(a.duplicate() as Image))
