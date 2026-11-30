extends RefCounted
## Brass + pixel UI skin, generated in code (9-patch panels, buttons, tabs).

const INK := Color("#2a1a10")
const TEXT := Color("#fbf2dc")
const TEXT_DIM := Color("#9fd8cf")
const GOLD := Color("#ffd86b")
const TEAL_D := Color("#123a44")
const TEAL_M := Color("#1d5d68")

static var font_regular: Font
static var font_bold: Font


static func load_fonts() -> void:
	for path in ["res://assets/fonts/PixelifySans-Regular.woff2", "res://assets/fonts/PixelifySans-SemiBold.woff2"]:
		var f = load(path)
		if f is FontFile:
			f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
			f.hinting = TextServer.HINTING_NONE
			f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
			f.generate_mipmaps = false
		if path.ends_with("Regular.woff2"):
			font_regular = f
		else:
			font_bold = f


## Brass frame with rivets around a teal glass interior.
static func panel_image(fill: Color = Color(TEAL_D, 0.94), rivets: bool = true) -> Image:
	var s := 16
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var brass_l := Color("#ffe08a")
	var brass_m := Color("#d9a441")
	var brass_d := Color("#8a5a24")
	for y in range(s):
		for x in range(s):
			var edge := mini(mini(x, y), mini(s - 1 - x, s - 1 - y))
			var c := Color(0, 0, 0, 0)
			if edge == 0:
				# rounded corners
				if (x == 0 or x == s - 1) and (y == 0 or y == s - 1):
					continue
				c = INK
			elif edge == 1:
				c = brass_l if (x < s / 2 and y < s / 2) or y == 1 else brass_m
				if y == s - 2 or x == s - 2:
					c = brass_d
			elif edge == 2:
				c = brass_m if y < s - 3 else brass_d
				if y == 2:
					c = brass_l
			elif edge == 3:
				c = Color("#081c22")
			else:
				c = fill
				if y == 4:
					c = fill.lightened(0.08)
			img.set_pixel(x, y, c)
	if rivets:
		for p in [Vector2i(2, 2), Vector2i(s - 3, 2), Vector2i(2, s - 3), Vector2i(s - 3, s - 3)]:
			img.set_pixel(p.x, p.y, Color("#fff4c8"))
	return img


static func button_image(face: Color, light: Color, dark: Color) -> Image:
	var s := 12
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(s):
		for x in range(s):
			var edge := mini(mini(x, y), mini(s - 1 - x, s - 1 - y))
			if edge == 0:
				if (x == 0 or x == s - 1) and (y == 0 or y == s - 1):
					continue
				img.set_pixel(x, y, INK)
			elif y == 1 or (x == 1 and y < s - 2):
				img.set_pixel(x, y, light)
			elif y >= s - 3 or x == s - 2:
				img.set_pixel(x, y, dark)
			else:
				img.set_pixel(x, y, face)
	return img


static func _tex_box(img: Image, margin: int, pad: Vector4) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = ImageTexture.create_from_image(img)
	sb.set_texture_margin_all(margin)
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	return sb


static func panel_box() -> StyleBoxTexture:
	return _tex_box(panel_image(), 6, Vector4(7, 6, 7, 6))


static func theme() -> Theme:
	load_fonts()
	var t := Theme.new()
	if font_regular:
		t.default_font = font_regular
	t.default_font_size = 10
	t.set_stylebox("panel", "PanelContainer", panel_box())
	var pad := Vector4(5, 3, 5, 4)
	t.set_stylebox("normal", "Button", _tex_box(button_image(Color("#e7b24c"), Color("#fff0a6"), Color("#a8702a")), 4, pad))
	t.set_stylebox("hover", "Button", _tex_box(button_image(Color("#efc35e"), Color("#fff6c0"), Color("#b07a30")), 4, pad))
	t.set_stylebox("pressed", "Button", _tex_box(button_image(Color("#58cbc0"), Color("#b4fff0"), Color("#1b5f6a")), 4, Vector4(5, 4, 5, 3)))
	t.set_stylebox("hover_pressed", "Button", t.get_stylebox("pressed", "Button"))
	t.set_stylebox("disabled", "Button", _tex_box(button_image(Color("#5a5a6a"), Color("#7a7a8a"), Color("#3a3a4a")), 4, pad))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(k, "Button", INK)
	t.set_color("font_disabled_color", "Button", Color("#2a2a3a"))
	t.set_color("font_color", "Label", TEXT)
	t.set_constant("separation", "HBoxContainer", 4)
	t.set_constant("separation", "VBoxContainer", 3)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#081c22")
	bg.set_border_width_all(1)
	bg.border_color = Color("#8a5a24")
	t.set_stylebox("background", "ProgressBar", bg)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#58cbc0")
	t.set_stylebox("fill", "ProgressBar", fill)
	return t
