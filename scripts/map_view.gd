extends Control
## The map: a pixel-art terrain layer, a shader that paints realm colours and
## borders on top, and an overlay with castles, battles and realm names.

signal region_clicked(rid: int)
signal region_hovered(rid: int)

const World = preload("res://scripts/world.gd")
const TerrainArt = preload("res://scripts/terrain_art.gd")
const Sprites = preload("res://scripts/sprites.gd")
const MAP_SHADER = preload("res://scripts/map.gdshader")

var world = null
var selected_kingdom := -1
var hovered_region := -1
var label_font: Font = null

var _map_rect: TextureRect
var _overlay: Control
var _mat: ShaderMaterial
var _realm_tex: ImageTexture = null
var _castle: ImageTexture
var _flag: ImageTexture
var _swords: ImageTexture
var _crown: ImageTexture


func _ready() -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	var sea := ColorRect.new()
	sea.color = Color("#1d3857")
	sea.set_anchors_preset(PRESET_FULL_RECT)
	sea.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(sea)
	_map_rect = TextureRect.new()
	_map_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_map_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_map_rect.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_map_rect)
	_mat = ShaderMaterial.new()
	_mat.shader = MAP_SHADER
	_map_rect.material = _mat

	_overlay = Control.new()
	_overlay.mouse_filter = MOUSE_FILTER_IGNORE
	_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_overlay)
	_overlay.draw.connect(_draw_overlay)

	_castle = Sprites.texture(Sprites.CASTLE)
	_flag = Sprites.texture(Sprites.FLAG)
	_swords = Sprites.texture(Sprites.SWORDS)
	_crown = Sprites.texture(Sprites.CROWN)
	resized.connect(_layout)
	_layout()


## Fit the map inside this control, keeping its aspect ratio (sea fills the rest).
func _layout() -> void:
	var aspect := float(TerrainArt.AW) / TerrainArt.AH
	var w := size.x
	var h := w / aspect
	if h > size.y:
		h = size.y
		w = h * aspect
	var r := Rect2(((size - Vector2(w, h)) * 0.5).floor(), Vector2(w, h).floor())
	for c in [_map_rect, _overlay]:
		c.position = r.position
		c.size = r.size
	if _overlay != null:
		_overlay.queue_redraw()


func setup(w) -> void:
	world = w
	_map_rect.texture = ImageTexture.create_from_image(TerrainArt.build(world))

	var cr: PackedInt32Array = world.cell_region
	var bytes := PackedByteArray()
	bytes.resize(World.W * World.H * 4)
	for i in World.W * World.H:
		var id := cr[i]
		bytes[i * 4] = id & 255
		bytes[i * 4 + 1] = (id >> 8) & 255
		bytes[i * 4 + 2] = 0
		bytes[i * 4 + 3] = 255
	var rimg := Image.create_from_data(World.W, World.H, false, Image.FORMAT_RGBA8, bytes)
	_mat.set_shader_parameter("region_tex", ImageTexture.create_from_image(rimg))
	_mat.set_shader_parameter("grid", Vector2(World.W, World.H))
	_mat.set_shader_parameter("art", Vector2(TerrainArt.AW, TerrainArt.AH))
	_realm_tex = null
	refresh()


## Re-upload who owns what. Cheap: one pixel per region.
func refresh() -> void:
	if world == null:
		return
	var n: int = world.regions.size()
	var bytes := PackedByteArray()
	bytes.resize(n * 2 * 4)
	for r in world.regions:
		var o: int = -1 if r.terrain == World.WATER else r.owner
		var c := Color(0, 0, 0)
		if o >= 0:
			c = world.kingdoms[o].color
		var i: int = r.id * 4
		bytes[i] = c.r8
		bytes[i + 1] = c.g8
		bytes[i + 2] = c.b8
		bytes[i + 3] = 255
		var j: int = (n + r.id) * 4
		bytes[j] = (o + 1) & 255
		bytes[j + 1] = ((o + 1) >> 8) & 255
		bytes[j + 2] = 0
		bytes[j + 3] = 255
	var img := Image.create_from_data(n, 2, false, Image.FORMAT_RGBA8, bytes)
	if _realm_tex == null:
		_realm_tex = ImageTexture.create_from_image(img)
		_mat.set_shader_parameter("realm_tex", _realm_tex)
	else:
		_realm_tex.update(img)
	_mat.set_shader_parameter("selected", selected_kingdom)
	_mat.set_shader_parameter("hovered", hovered_region)
	_overlay.queue_redraw()


func redraw_overlay() -> void:
	_overlay.queue_redraw()


func set_hovered(rid: int) -> void:
	hovered_region = rid
	_mat.set_shader_parameter("hovered", rid)


func _art_scale() -> float:
	return _overlay.size.x / float(TerrainArt.AW)


## Overlay-local position of a map cell coordinate.
func _to_screen(cell_pos: Vector2) -> Vector2:
	return (cell_pos + Vector2(0.5, 0.5)) * Vector2(_overlay.size.x / World.W, _overlay.size.y / World.H)


func _draw_sprite(tex: Texture2D, center: Vector2, s: float, modulate_color: Color = Color.WHITE) -> void:
	var sz := tex.get_size() * s
	_overlay.draw_texture_rect(tex, Rect2((center - sz * 0.5).round(), sz), false, modulate_color)


func _draw_overlay() -> void:
	if world == null:
		return
	var s := maxf(1.0, round(_art_scale()))
	var font: Font = label_font if label_font != null else get_theme_default_font()

	for b in world.battles:
		var age: int = world.month - int(b["m"])
		if age > 2:
			continue
		var p := _to_screen(world.regions[b["r"]].center)
		_draw_sprite(_swords, p, s, Color(1, 1, 1, 1.0 - age * 0.3))

	for k in world.kingdoms:
		if not k.alive or k.capital < 0:
			continue
		var cp := _to_screen(world.regions[k.capital].center) - Vector2(0, 4 * s)
		_draw_sprite(_castle, cp, s)
		var flag_size := _flag.get_size() * s
		var top_left := (cp - _castle.get_size() * s * 0.5).round()
		_overlay.draw_texture_rect(_flag, Rect2(top_left, flag_size), false, k.color.lightened(0.15))
		if k.is_player:
			_draw_sprite(_crown, cp - Vector2(0, (_castle.get_size().y * 0.5 + 5) * s), s)

	for k in world.kingdoms:
		if not k.alive or k.regions.size() < 3:
			continue
		var sum := Vector2.ZERO
		for rid in k.regions:
			sum += world.regions[rid].center
		var p := _to_screen(sum / float(k.regions.size()))
		if k.capital >= 0:
			var cp := _to_screen(world.regions[k.capital].center) - Vector2(0, 4 * s)
			if absf(cp.x - p.x) < 70.0 and absf(cp.y - p.y) < 22.0 * s / 2.0 + 10.0:
				p.y = cp.y + 10.0 * s + 8.0
		var fs := clampi(14 + int(k.regions.size() / 2), 16, 34)
		var txt: String = str(k.name)
		var pos := p + Vector2(-200, fs * 0.3)
		var col := Color(1.0, 0.96, 0.86, 0.95)
		if k.id == selected_kingdom:
			col = Color(1.0, 0.88, 0.45)
		_overlay.draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, 400, fs, 6, Color(0.08, 0.05, 0.03, 0.85))
		_overlay.draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, 400, fs, col)


func _region_at(p: Vector2) -> int:
	var q := p - _overlay.position
	if q.x < 0 or q.y < 0 or q.x >= _overlay.size.x or q.y >= _overlay.size.y:
		return -1
	var x := clampi(int(q.x / _overlay.size.x * World.W), 0, World.W - 1)
	var y := clampi(int(q.y / _overlay.size.y * World.H), 0, World.H - 1)
	return world.cell_region[y * World.W + x]


func _gui_input(event: InputEvent) -> void:
	if world == null:
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		var crid := _region_at(mb.position)
		if crid >= 0:
			region_clicked.emit(crid)
		return
	var mm := event as InputEventMouseMotion
	if mm != null:
		var rid := _region_at(mm.position)
		if rid >= 0 and rid != hovered_region:
			set_hovered(rid)
			region_hovered.emit(rid)
