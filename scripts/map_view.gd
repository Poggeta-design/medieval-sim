extends Control
## Draws the political map, capitals, battles and realm names.

signal region_clicked(rid: int)
signal region_hovered(rid: int)

const World = preload("res://scripts/world.gd")

var world = null
var selected_kingdom := -1
var _tex: ImageTexture = null
var _data := PackedByteArray()
var _right := PackedInt32Array()
var _down := PackedInt32Array()


func setup(w) -> void:
	world = w
	var total := World.W * World.H
	_right.resize(total)
	_down.resize(total)
	var cr: PackedInt32Array = world.cell_region
	for y in World.H:
		for x in World.W:
			var i := y * World.W + x
			_right[i] = cr[i + 1] if x + 1 < World.W else -1
			_down[i] = cr[i + World.W] if y + 1 < World.H else -1
	_tex = null
	refresh()


func refresh() -> void:
	if world == null:
		return
	var nreg: int = world.regions.size()
	var owners := PackedInt32Array()
	owners.resize(nreg)
	# Per region: base colour, inner-border colour, realm-border colour.
	var cols := PackedByteArray()
	cols.resize(nreg * 9)
	for r in world.regions:
		var o: int = -2 if r.terrain == World.WATER else r.owner
		owners[r.id] = o
		var c: Color = World.TERRAIN_COLORS[r.terrain]
		if o >= 0:
			var kc: Color = world.kingdoms[o].color
			c = kc.lerp(c, 0.3)
			if r.terrain == World.MOUNTAINS:
				c = c.darkened(0.2)
			elif r.terrain == World.FOREST:
				c = c.darkened(0.12)
			elif r.terrain == World.HILLS:
				c = c.darkened(0.08)
			if o == selected_kingdom:
				c = c.lightened(0.3)
		var shades := [c, c.darkened(0.12), c.darkened(0.6)]
		for s in 3:
			var sc: Color = shades[s]
			var b: int = r.id * 9 + s * 3
			cols[b] = sc.r8
			cols[b + 1] = sc.g8
			cols[b + 2] = sc.b8

	var total := World.W * World.H
	_data.resize(total * 3)
	var cr: PackedInt32Array = world.cell_region
	for i in total:
		var reg := cr[i]
		var o := owners[reg]
		var level := 0
		var rr := _right[i]
		if rr >= 0 and rr != reg:
			if owners[rr] != o:
				level = 2
			elif o != -2:
				level = 1
		var dd := _down[i]
		if dd >= 0 and dd != reg:
			if owners[dd] != o:
				level = 2
			elif o != -2 and level == 0:
				level = 1
		var src := reg * 9 + level * 3
		var j := i * 3
		_data[j] = cols[src]
		_data[j + 1] = cols[src + 1]
		_data[j + 2] = cols[src + 2]

	var img := Image.create_from_data(World.W, World.H, false, Image.FORMAT_RGB8, _data)
	if _tex == null:
		_tex = ImageTexture.create_from_image(img)
	else:
		_tex.update(img)
	queue_redraw()


func _to_screen(cell_pos: Vector2) -> Vector2:
	return (cell_pos + Vector2(0.5, 0.5)) * Vector2(size.x / World.W, size.y / World.H)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.1, 0.12))
	if _tex == null or world == null:
		return
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, size), false)
	var font := get_theme_default_font()

	# Battles of the last few months: crossed swords, fading with age.
	for b in world.battles:
		var age: int = world.month - int(b["m"])
		if age > 2:
			continue
		var p := _to_screen(world.regions[b["r"]].center)
		var a := 1.0 - age * 0.3
		var col := Color(1.0, 0.25, 0.15, a) if b["won"] else Color(1.0, 0.85, 0.3, a)
		draw_line(p + Vector2(-6, -6), p + Vector2(6, 6), Color(0, 0, 0, a), 4.0)
		draw_line(p + Vector2(6, -6), p + Vector2(-6, 6), Color(0, 0, 0, a), 4.0)
		draw_line(p + Vector2(-6, -6), p + Vector2(6, 6), col, 2.0)
		draw_line(p + Vector2(6, -6), p + Vector2(-6, 6), col, 2.0)

	for k in world.kingdoms:
		if not k.alive or k.capital < 0:
			continue
		var cp := _to_screen(world.regions[k.capital].center)
		draw_circle(cp, 5.0, Color.BLACK)
		draw_circle(cp, 3.5, Color(1.0, 0.85, 0.25))

	for k in world.kingdoms:
		if not k.alive or k.regions.size() < 3:
			continue
		var sum := Vector2.ZERO
		for rid in k.regions:
			sum += world.regions[rid].center
		var p := _to_screen(sum / float(k.regions.size()))
		var fs := clampi(10 + int(k.regions.size() / 2), 11, 24)
		var txt: String = str(k.name).to_upper()
		var pos := p - Vector2(160, -fs * 0.35)
		draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, 320, fs, 5, Color(0, 0, 0, 0.7))
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, 320, fs, Color(1, 1, 1, 0.95))


func _region_at(p: Vector2) -> int:
	var x := clampi(int(p.x / size.x * World.W), 0, World.W - 1)
	var y := clampi(int(p.y / size.y * World.H), 0, World.H - 1)
	return world.cell_region[y * World.W + x]


func _gui_input(event: InputEvent) -> void:
	if world == null:
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		region_clicked.emit(_region_at(mb.position))
		return
	var mm := event as InputEventMouseMotion
	if mm != null:
		region_hovered.emit(_region_at(mm.position))
