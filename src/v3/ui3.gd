extends RefCounted
## Steampunk UI bits: round brass dock buttons, hand-drawn pixel category
## icons, a brass slider knob/groove, and a decorative spinning gear control.

const INK := Color("#2a1a10")

const ICONS := {
	# 12x12 glyphs. k = ink, a = light, b = mid, c = dark, g = glow
	"extract": [
		"....kkkk....",
		"...kaaabk...",
		"..kab..cbk..",
		"..kb....ck..",
		"...k...kk...",
		"......kak...",
		".....kabk...",
		"....kabk....",
		"...kabk.....",
		"..kabk......",
		".kabk.......",
		".kkk........",
	],
	"process": [
		".....k......",
		"....kgk.....",
		"...kgggk..k.",
		"..kggaggk.k.",
		"..kgaaagkkk.",
		".kggaaaggk..",
		".kgaaaaagk..",
		"kkkkkkkkkkkk",
		"kbbbbbbbbbbk",
		"kbckbckbckbk",
		"kbbbbbbbbbbk",
		"kkkkkkkkkkkk",
	],
	"logistics": [
		"............",
		"......k.....",
		"......kk....",
		"kkkkkkkak...",
		"kaaaaaaaak..",
		"kaaaaaaaaak.",
		"kaaaaaaaak..",
		"kkkkkkkak...",
		"......kk....",
		"kkkkkkkkkkkk",
		"kbckbckbckbk",
		"kkkkkkkkkkkk",
	],
	"power": [
		"....k..k....",
		"..k.kaak.k..",
		".kakabbakak.",
		"..kbbccbbk..",
		"kkbcckkccbkk",
		"kabck..kcbak",
		"kabck..kcbak",
		"kkbcckkccbkk",
		"..kbbccbbk..",
		".kakabbakak.",
		"..k.kaak.k..",
		"....k..k....",
	],
	"decor": [
		"...kk..kk...",
		"..kaak.kak..",
		".kaabkkabk..",
		"..kkbbbkk...",
		".kabkbkbak..",
		"kabk.kk.kak.",
		"kk...kc..kk.",
		".....kc.....",
		".....kc.....",
		"....kcc.....",
		"...kbbbk....",
		"..kkkkkkk...",
	],
}
const ICON_COLS := {
	"extract": ["#f3e8cf", "#c8a070", "#7a5a40", "#ffd27a"],
	"process": ["#ffe08a", "#9aa2be", "#4a4e62", "#ff8a3a"],
	"logistics": ["#58cbc0", "#d39a3e", "#6a4024", "#ffffff"],
	"power": ["#ffe08a", "#d39a3e", "#8a5a24", "#ffffff"],
	"decor": ["#82d85c", "#43a84a", "#8a5a30", "#ffffff"],
}


static func icon(name: String) -> ImageTexture:
	var rows: Array = ICONS[name]
	var cols: Array = ICON_COLS[name]
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(12):
		var row: String = rows[y]
		for x in range(mini(12, row.length())):
			var ch := row[x]
			var c := Color(0, 0, 0, 0)
			match ch:
				"k": c = INK
				"a": c = Color(cols[0])
				"b": c = Color(cols[1])
				"c": c = Color(cols[2])
				"g": c = Color(cols[3])
			if c.a > 0.0:
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


## Round brass "valve" button face.
static func round_image(face: Color, light: Color, dark: Color) -> Image:
	var s := 24
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(s / 2.0, s / 2.0)
	for y in range(s):
		for x in range(s):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if d > 11.5:
				continue
			var col := face
			if d > 10.5:
				col = INK
			elif d > 9.0:
				col = light if (x + y) < s else dark
				# rivets around the rim
				var a := atan2(y + 0.5 - c.y, x + 0.5 - c.x)
				if fmod(a + TAU, TAU / 8.0) < 0.14:
					col = Color("#fff4c8")
			elif d > 8.0:
				col = INK.lerp(face, 0.4)
			elif y < 9 and d < 7.0:
				col = face.lightened(0.08)
			img.set_pixel(x, y, col)
	return img


static func round_box(face: Color, light: Color, dark: Color) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = ImageTexture.create_from_image(round_image(face, light, dark))
	sb.set_texture_margin_all(11)
	sb.set_content_margin_all(4)
	return sb


static func knob() -> ImageTexture:
	var img := Image.create(16, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(12):
		for x in range(16):
			var edge := mini(mini(x, y), mini(15 - x, 11 - y))
			var col := Color("#d39a3e")
			if edge == 0:
				if (x == 0 or x == 15) and (y == 0 or y == 11):
					continue
				col = INK
			elif y == 1:
				col = Color("#fff0a6")
			elif y >= 9:
				col = Color("#8a5a24")
			elif x == 7 or x == 8:
				col = INK
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func groove() -> StyleBoxTexture:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(8):
		for x in range(8):
			var col := Color("#081c22")
			if x == 0 or x == 7 or y == 0 or y == 7:
				col = INK
			elif x == 1:
				col = Color("#8a5a24")
			elif x == 6:
				col = Color("#ffe08a")
			elif y % 3 == 0:
				col = Color("#123a44")
			img.set_pixel(x, y, col)
	var sb := StyleBoxTexture.new()
	sb.texture = ImageTexture.create_from_image(img)
	sb.set_texture_margin_all(2)
	sb.content_margin_left = 3
	sb.content_margin_right = 3
	return sb


## A small decorative cog drawn in pixels; `angle` animates it.
static func draw_cog(ci: CanvasItem, c: Vector2, r: float, angle: float, col: Color) -> void:
	var teeth := 8
	for i in range(teeth):
		var a := angle + i * TAU / teeth
		var p := c + Vector2(cos(a), sin(a)) * (r + 1.0)
		ci.draw_rect(Rect2(p.round() - Vector2(1, 1), Vector2(3, 3)), col)
	ci.draw_circle(c, r, INK)
	ci.draw_circle(c, r - 1.0, col)
	ci.draw_circle(c, r * 0.4, INK)
	ci.draw_circle(c, r * 0.4 - 1.0, col.darkened(0.3))
