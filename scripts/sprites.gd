extends RefCounted
## Tiny pixel sprites built from ASCII art, plus procedural coats of arms.

const PAL := {
	"K": Color(0.07, 0.05, 0.04), "L": Color(0.86, 0.83, 0.76), "M": Color(0.68, 0.64, 0.58),
	"D": Color(0.45, 0.42, 0.40), "O": Color(0.28, 0.18, 0.10), "P": Color(0.30, 0.22, 0.12),
	"F": Color(1, 1, 1), "S": Color(0.92, 0.94, 0.97), "s": Color(0.62, 0.65, 0.72),
	"H": Color(0.58, 0.36, 0.14), "G": Color(0.98, 0.80, 0.30),
}

const CASTLE := [
	"....P....",
	"....P....",
	"....P....",
	"....P....",
	"K.K.P.K.K",
	"KLKKKKKLK",
	"KLLLMLLDK",
	"KLMLLLMDK",
	"KLLKKKLDK",
	"KLMKOKMDK",
	"KLLKOKLDK",
	"KKKKKKKKK",
]
const FLAG := [
	".....FFF.",
	".....FF..",
	"....",
	"....",
]
const CROWN := [
	"G.G.G",
	"GGGGG",
	"GGGGG",
]
const SWORDS := [
	"S.....S",
	".S...S.",
	"..S.S..",
	"...s...",
	"..H.H..",
	".H...H.",
	"G.....G",
]


static func image(rows: Array, outline: bool) -> Image:
	var h := rows.size()
	var w := 0
	for r in rows:
		w = maxi(w, str(r).length())
	var pad := 1 if outline else 0
	var img := Image.create_empty(w + pad * 2, h + pad * 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var row := str(rows[y])
		for x in row.length():
			var ch := row[x]
			if PAL.has(ch):
				img.set_pixel(x + pad, y + pad, PAL[ch])
	if outline:
		var src := img.duplicate()
		var ink: Color = PAL["K"]
		for y in img.get_height():
			for x in img.get_width():
				if src.get_pixel(x, y).a > 0.0:
					continue
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + d.x
					var ny: int = y + d.y
					if nx >= 0 and ny >= 0 and nx < img.get_width() and ny < img.get_height() and src.get_pixel(nx, ny).a > 0.0:
						img.set_pixel(x, y, ink)
						break
	return img


static func texture(rows: Array, outline: bool = true) -> ImageTexture:
	return ImageTexture.create_from_image(image(rows, outline))


## A 20x24 heater shield in the realm's colours with one of nine heraldic patterns.
static func arms(k) -> ImageTexture:
	var w := 20
	var h := 24
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var field: Color = k.color
	var metal: Color = Color(0.96, 0.80, 0.30) if k.arms_metal == 0 else Color(0.93, 0.93, 0.96)
	var pattern: int = k.arms_pattern
	var ink: Color = PAL["K"]
	for y in h:
		for x in w:
			if not _in_shield(x, y, w, h):
				continue
			var edge := not _in_shield(x - 1, y, w, h) or not _in_shield(x + 1, y, w, h) or not _in_shield(x, y - 1, w, h) or not _in_shield(x, y + 1, w, h)
			if edge:
				img.set_pixel(x, y, ink)
				continue
			var c := field
			var fx := float(x) / (w - 1)
			var fy := float(y) / (h - 1)
			match pattern:
				0:
					if absf(fx - 0.5) < 0.12 or absf(fy - 0.42) < 0.09:
						c = metal
				1:
					if fx < 0.5:
						c = metal
				2:
					if absf(fy - 0.45) < 0.13:
						c = metal
				3:
					if absf(fy - (0.75 - absf(fx - 0.5) * 1.0)) < 0.1:
						c = metal
				4:
					if absf(fx - fy * 0.83) < 0.1 or absf((1.0 - fx) - fy * 0.83) < 0.1:
						c = metal
				5:
					if (fx < 0.5) == (fy < 0.45):
						c = metal
				6:
					if absf(fx - fy) < 0.13:
						c = metal
				7:
					var dx := fx - 0.5
					var dy := fy - 0.42
					if dx * dx + dy * dy < 0.04:
						c = metal
				_:
					if fy < 0.3:
						c = metal
			# A little pixel shine on the upper left.
			if x + y < 9:
				c = c.lightened(0.18)
			elif x + y > 30:
				c = c.darkened(0.15)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


static func _in_shield(x: int, y: int, w: int, h: int) -> bool:
	if x < 0 or y < 0 or x >= w or y >= h:
		return false
	var top := int(h * 0.5)
	if y < top:
		return true
	var t := float(y - top) / float(h - top)
	var half := (w / 2.0) * sqrt(maxf(0.0, 1.0 - t * t))
	return absf(x + 0.5 - w / 2.0) <= half
