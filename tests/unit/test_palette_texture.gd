extends GdUnitTestSuite


func test_image_is_256_by_1_rgba8() -> void:
	var picture: Image = PaletteTexture.build_image(Palette.grayscale(4))
	assert_that(picture.get_size()).is_equal(Vector2i(256, 1))
	assert_int(picture.get_format()).is_equal(Image.FORMAT_RGBA8)


func test_entries_hold_the_palette_then_black() -> void:
	var palette: Palette = Palette.new(PackedColorArray([Color8(10, 20, 30), Color8(200, 150, 100), Color.WHITE]))
	var picture: Image = PaletteTexture.build_image(palette)
	assert_that(picture.get_pixel(0, 0)).is_equal(Color8(10, 20, 30))
	assert_that(picture.get_pixel(1, 0)).is_equal(Color8(200, 150, 100))
	assert_that(picture.get_pixel(2, 0)).is_equal(Color.WHITE)
	for index: int in range(3, 256):
		assert_that(picture.get_pixel(index, 0)).is_equal(Color.BLACK)


func test_all_256_entries_are_exact() -> void:
	var colors: PackedColorArray = PackedColorArray()
	for index: int in 256:
		colors.append(Color8(index, 255 - index, (index * 7) & 255))
	var picture: Image = PaletteTexture.build_image(Palette.new(colors))
	for index: int in 256:
		assert_int(picture.get_pixel(index, 0).to_rgba32()).is_equal(colors[index].to_rgba32())


func test_texture_is_256_wide() -> void:
	var palette_texture: PaletteTexture = PaletteTexture.new(Palette.grayscale(16))
	assert_that(palette_texture.texture.get_size()).is_equal(Vector2(256, 1))
	palette_texture.update(Palette.grayscale(2))
	assert_that(palette_texture.texture.get_size()).is_equal(Vector2(256, 1))
