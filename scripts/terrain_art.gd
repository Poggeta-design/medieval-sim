extends RefCounted
## Paints the static pixel-art terrain layer: 2 art pixels per map cell,
## dithered hill shading, coastlines, shallow water, trees, peaks and dunes.

const World = preload("res://scripts/world.gd")

const S := 2
const AW := 640
const AH := 360
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
const AMP := [0.0, 3.0, 2.5, 9.0, 12.0, 6.0]

const OAK := [".L.", "LMD", "MDD", ".T."]
const PINE := [".M.", ".MD", "LMD", "MDD", ".T."]
const PEAK := ["...W...", "..WwD..", ".LLMDD.", "LLMMDDD"]
const PEAK_SMALL := ["..W..", ".LMD.", "LLMDD"]
const HILL := [".LLM.", "LLMMD"]
const DUNE := ["..LLD.", "LLD..."]
const WAVE := [".ww", "w.."]


static func _palettes() -> Dictionary:
	return {
		"water": [Color("#1d3857"), Color("#25496f"), Color("#2f6089"), Color("#4a86ad")],
		"foam": Color("#a9d6e5"),
		"sand": Color("#d9c58b"),
		"cliff": Color("#4b443e"),
		World.PLAINS: [Color("#66873b"), Color("#7a9c45"), Color("#90b352")],
		World.FOREST: [Color("#3a6131"), Color("#466f37"), Color("#527d3e")],
		World.HILLS: [Color("#7f7d4b"), Color("#959259"), Color("#aaa66a")],
		World.MOUNTAINS: [Color("#655d56"), Color("#7a7068"), Color("#8f857b")],
		World.DESERT: [Color("#c4a262"), Color("#d4b574"), Color("#e2c88c")],
	}


static func build(world) -> Image:
	var cw: int = World.W
	var chh: int = World.H
	var cell_t := PackedByteArray()
	cell_t.resize(cw * chh)
	for i in cw * chh:
		cell_t[i] = world.regions[world.cell_region[i]].terrain
	var wdist := _water_distance(cell_t, cw, chh)
	var pal := _palettes()

	var hn := FastNoiseLite.new()
	hn.seed = world.world_seed + 101
	hn.frequency = 0.035
	hn.fractal_octaves = 3
	var gn := FastNoiseLite.new()
	gn.seed = world.world_seed + 202
	gn.frequency = 0.15

	var data := PackedByteArray()
	data.resize(AW * AH * 3)
	var terr := PackedByteArray()
	terr.resize(AW * AH)
	var water_pal: Array = pal["water"]
	var foam: Color = pal["foam"]
	var sand: Color = pal["sand"]
	var cliff: Color = pal["cliff"]

	for y in AH:
		var cy := y / S
		for x in AW:
			var ci := cy * cw + x / S
			var t := cell_t[ci]
			terr[y * AW + x] = t
			var b: float = float(BAYER[(y % 4) * 4 + (x % 4)]) / 16.0
			var near_water := false
			var near_land := false
			if x > 0:
				var n1 := cell_t[cy * cw + (x - 1) / S]
				near_water = near_water or n1 == World.WATER
				near_land = near_land or n1 != World.WATER
			if x < AW - 1:
				var n2 := cell_t[cy * cw + (x + 1) / S]
				near_water = near_water or n2 == World.WATER
				near_land = near_land or n2 != World.WATER
			if y > 0:
				var n3 := cell_t[((y - 1) / S) * cw + x / S]
				near_water = near_water or n3 == World.WATER
				near_land = near_land or n3 != World.WATER
			if y < AH - 1:
				var n4 := cell_t[((y + 1) / S) * cw + x / S]
				near_water = near_water or n4 == World.WATER
				near_land = near_land or n4 != World.WATER

			var c: Color
			if t == World.WATER:
				var d: float = wdist[ci] + gn.get_noise_2d(x, y) * 0.8 + (b - 0.5) * 0.9
				var idx := 0
				if d < 1.6:
					idx = 3
				elif d < 2.7:
					idx = 2
				elif d < 4.3:
					idx = 1
				c = water_pal[idx]
				if near_land and b < 0.6:
					c = foam
			else:
				var amp: float = AMP[t]
				var sl: float = hn.get_noise_2d(x - 1.0, y - 1.0) - hn.get_noise_2d(x + 1.0, y + 1.0)
				var tone: float = 1.0 + sl * amp + gn.get_noise_2d(x, y) * 0.35
				var ti := clampi(int(floor(tone + b - 0.5)), 0, 2)
				var tp: Array = pal[t]
				c = tp[ti]
				if near_water:
					c = cliff if t == World.MOUNTAINS else sand
			var j := (y * AW + x) * 3
			data[j] = c.r8
			data[j + 1] = c.g8
			data[j + 2] = c.b8

	var rng := RandomNumberGenerator.new()
	rng.seed = world.world_seed + 303
	var tree_c := {"L": Color("#5f9a4c"), "M": Color("#33603a"), "D": Color("#21422a"), "T": Color("#4a3422")}
	var peak_c := {"W": Color("#eef2f4"), "w": Color("#b9c4cc"), "L": Color("#a39a8f"), "M": Color("#7d746b"), "D": Color("#4e4741")}
	var hill_c := {"L": Color("#b8b476"), "M": Color("#8c8a52"), "D": Color("#666440")}
	var dune_c := {"L": Color("#ead39b"), "D": Color("#b5944f")}
	var wave_c := {"w": Color("#3f7aa3")}

	# Waves on open water.
	for gy in range(2, AH - 2, 6):
		for gx in range(2, AW - 3, 10):
			var x := gx + rng.randi_range(-3, 3)
			var y := gy + rng.randi_range(-1, 1)
			if wdist[(y / S) * cw + x / S] >= 3 and rng.randf() < 0.45:
				_stamp(data, terr, x, y, WAVE, wave_c, World.WATER)

	# Grass tufts and wildflowers on the plains.
	var flowers := [Color("#e6d36a"), Color("#f0eee0"), Color("#d8704f")]
	var tuft := Color("#557433")
	for i in 9000:
		var x := rng.randi_range(0, AW - 1)
		var y := rng.randi_range(0, AH - 2)
		if terr[y * AW + x] != World.PLAINS:
			continue
		if rng.randf() < 0.25:
			_put(data, x, y, flowers[rng.randi() % flowers.size()])
		else:
			_put(data, x, y, tuft)
			if terr[(y + 1) * AW + x] == World.PLAINS:
				_put(data, x, y + 1, tuft)

	# Dunes, hills, mountains and forests, drawn top to bottom so they overlap.
	for gy in range(1, AH - 2, 5):
		for gx in range(1, AW - 6, 8):
			var x := gx + rng.randi_range(-2, 2)
			var y := gy + rng.randi_range(-1, 1)
			if x < 0 or y < 0 or terr[y * AW + x] != World.DESERT or rng.randf() > 0.5:
				continue
			_stamp(data, terr, x, y, DUNE, dune_c, World.DESERT)
	for gy in range(1, AH - 2, 4):
		for gx in range(1, AW - 5, 6):
			var x := gx + rng.randi_range(-1, 1)
			var y := gy + rng.randi_range(-1, 1)
			if x < 0 or y < 0 or terr[y * AW + x] != World.HILLS or rng.randf() > 0.6:
				continue
			_stamp(data, terr, x, y, HILL, hill_c, World.HILLS)
	for gy in range(0, AH - 4, 4):
		for gx in range(0, AW - 7, 5):
			var x := gx + rng.randi_range(0, 2)
			var y := gy + rng.randi_range(0, 1)
			if terr[y * AW + x] != World.MOUNTAINS or rng.randf() > 0.8:
				continue
			_stamp(data, terr, x, y, PEAK if rng.randf() < 0.6 else PEAK_SMALL, peak_c, World.MOUNTAINS)
	for gy in range(0, AH - 5, 3):
		for gx in range(0, AW - 3, 3):
			var x := gx + rng.randi_range(0, 1)
			var y := gy + rng.randi_range(0, 1)
			if terr[y * AW + x] != World.FOREST or rng.randf() > 0.7:
				continue
			_stamp(data, terr, x, y, PINE if rng.randf() < 0.4 else OAK, tree_c, World.FOREST)

	return Image.create_from_data(AW, AH, false, Image.FORMAT_RGB8, data)


static func _put(data: PackedByteArray, x: int, y: int, c: Color) -> void:
	var j := (y * AW + x) * 3
	data[j] = c.r8
	data[j + 1] = c.g8
	data[j + 2] = c.b8


static func _stamp(data: PackedByteArray, terr: PackedByteArray, x0: int, y0: int, rows: Array, cmap: Dictionary, t: int) -> void:
	for ry in rows.size():
		var row: String = rows[ry]
		var y := y0 + ry
		if y < 0 or y >= AH:
			continue
		for rx in row.length():
			var ch := row[rx]
			if not cmap.has(ch):
				continue
			var x := x0 + rx
			if x < 0 or x >= AW or terr[y * AW + x] != t:
				continue
			_put(data, x, y, cmap[ch])


static func _water_distance(cell_t: PackedByteArray, cw: int, chh: int) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(cw * chh)
	dist.fill(99)
	var q := PackedInt32Array()
	for i in cw * chh:
		if cell_t[i] != World.WATER:
			dist[i] = 0
			q.append(i)
	var head := 0
	while head < q.size():
		var i := q[head]
		head += 1
		var d := dist[i]
		if d >= 8:
			continue
		var x := i % cw
		var y := i / cw
		var nbs: Array = []
		if x > 0:
			nbs.append(i - 1)
		if x < cw - 1:
			nbs.append(i + 1)
		if y > 0:
			nbs.append(i - cw)
		if y < chh - 1:
			nbs.append(i + cw)
		for ni in nbs:
			if dist[ni] > d + 1:
				dist[ni] = d + 1
				q.append(ni)
	return dist
