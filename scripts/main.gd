extends Control
## Builds the UI and drives the simulation clock.

const World = preload("res://scripts/world.gd")
const MapView = preload("res://scripts/map_view.gd")
const Sprites = preload("res://scripts/sprites.gd")

const SPEEDS := [0.0, 1.0, 3.0, 8.0, 20.0]
const SPEED_LABELS := ["II", ">", ">>", ">>>", ">>>>"]
const KIND_COLORS := {
	"war": "#ff8a7a", "peace": "#9be29b", "alliance": "#8ec5ff", "revolt": "#ffb454",
	"ruler": "#d9b8ff", "fall": "#ff5a4a", "battle": "#a89a88", "trade": "#9fd3c3",
	"info": "#efe4c8", "rise": "#ffd86a",
}
const BANNER_PREFIXES := ["Civil war!", "Overthrow!", "Treachery!", "Rebellion!", "Peasant revolt!"]
const MAX_LOG_LINES := 400

# Palette for the UI chrome.
const C_BG := Color(0.082, 0.067, 0.051)
const C_PANEL := Color(0.129, 0.102, 0.075)
const C_PANEL_DARK := Color(0.09, 0.07, 0.05)
const C_BORDER := Color(0.42, 0.325, 0.188)
const C_GOLD := Color(0.89, 0.75, 0.416)
const C_TEXT := Color(0.918, 0.875, 0.769)
const C_MUTED := Color(0.64, 0.588, 0.486)

var world = null
var map_view = null
var speed := 1
var last_speed := 1
var acc := 0.0
var since_map := 0.0
var selected_kingdom := -1
var selected_region := -1
var last_event := 0
var log_lines := 0
var show_battles := false
var only_selected := false

var body_font: FontFile
var title_font: FontFile
var arms_cache := {}

var date_label: Label
var hover_label: Label
var realm_name: Label
var realm_arms: TextureRect
var info: RichTextLabel
var ranking: RichTextLabel
var log_box: RichTextLabel
var seed_edit: LineEdit
var speed_buttons: Array = []
var banner: PanelContainer
var banner_label: Label
var banner_queue: Array = []
var banner_time := 0.0


func _ready() -> void:
	body_font = _load_font("res://fonts/PixelifySans.ttf")
	title_font = _load_font("res://fonts/Jacquard12-Regular.ttf")
	theme = _make_theme()
	_build_ui()
	_new_world(randi() % 1000000)


func _load_font(path: String) -> FontFile:
	var f := FontFile.new()
	f.load_dynamic_font(path)
	return f


# ---------------------------------------------------------------- theme

func _box(bg: Color, border: Color, width: int = 2, pad: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	return sb


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = body_font
	t.default_font_size = 15

	var panel := _box(C_PANEL, C_BORDER, 2, 8)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)

	t.set_stylebox("normal", "Button", _box(Color(0.212, 0.161, 0.11), Color(0.49, 0.376, 0.212)))
	t.set_stylebox("hover", "Button", _box(Color(0.275, 0.208, 0.122), Color(0.788, 0.635, 0.353)))
	t.set_stylebox("pressed", "Button", _box(Color(0.42, 0.31, 0.165), C_GOLD))
	t.set_stylebox("hover_pressed", "Button", _box(Color(0.478, 0.357, 0.192), C_GOLD))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", C_TEXT)
	t.set_color("font_hover_color", "Button", Color(1.0, 0.945, 0.784))
	t.set_color("font_pressed_color", "Button", Color(1.0, 0.878, 0.541))
	t.set_color("font_hover_pressed_color", "Button", Color(1.0, 0.878, 0.541))

	t.set_stylebox("normal", "LineEdit", _box(C_PANEL_DARK, C_BORDER, 2, 5))
	t.set_stylebox("focus", "LineEdit", _box(C_PANEL_DARK, C_GOLD, 2, 5))
	t.set_color("font_color", "LineEdit", C_TEXT)
	t.set_color("font_placeholder_color", "LineEdit", C_MUTED)

	t.set_color("font_color", "Label", C_TEXT)
	t.set_color("font_color", "CheckBox", C_MUTED)
	t.set_color("font_hover_color", "CheckBox", C_TEXT)
	t.set_color("font_pressed_color", "CheckBox", C_TEXT)
	t.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())

	t.set_color("default_color", "RichTextLabel", C_TEXT)
	t.set_font("normal_font", "RichTextLabel", body_font)
	t.set_font("bold_font", "RichTextLabel", body_font)
	t.set_font_size("normal_font_size", "RichTextLabel", 14)
	t.set_font_size("bold_font_size", "RichTextLabel", 14)
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_stylebox("focus", "RichTextLabel", StyleBoxEmpty.new())
	return t


func _title(text: String, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", title_font)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = C_BORDER
	r.custom_minimum_size = Vector2(0, 2)
	return r


# ---------------------------------------------------------------- UI construction

func _build_ui() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_preset(PRESET_FULL_RECT)
	add_child(bg)

	var root := HBoxContainer.new()
	root.set_anchors_preset(PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	root.add_child(left)

	# Map with a dark wooden frame.
	var frame := PanelContainer.new()
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio = 4.0
	frame.add_theme_stylebox_override("panel", _box(Color(0.055, 0.043, 0.031), C_BORDER, 3, 3))
	left.add_child(frame)
	map_view = MapView.new()
	map_view.label_font = title_font
	frame.add_child(map_view)
	map_view.region_clicked.connect(_on_region_clicked)
	map_view.region_hovered.connect(_on_region_hovered)

	# Event banner floating over the top of the map.
	var banner_holder := CenterContainer.new()
	banner_holder.set_anchors_preset(PRESET_BOTTOM_WIDE)
	banner_holder.offset_top = -90
	banner_holder.offset_bottom = -16
	banner_holder.mouse_filter = MOUSE_FILTER_IGNORE
	map_view.add_child(banner_holder)
	banner = PanelContainer.new()
	var bbox := _box(Color(0.12, 0.08, 0.05, 0.92), C_GOLD, 3, 12)
	bbox.content_margin_left = 24
	bbox.content_margin_right = 24
	banner.add_theme_stylebox_override("panel", bbox)
	banner.mouse_filter = MOUSE_FILTER_IGNORE
	banner.visible = false
	banner_holder.add_child(banner)
	banner_label = _title("", 24, C_GOLD)
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner_label.custom_minimum_size = Vector2(560, 0)
	banner.add_child(banner_label)

	# Chronicle.
	var log_panel := PanelContainer.new()
	log_panel.size_flags_vertical = SIZE_EXPAND_FILL
	log_panel.custom_minimum_size = Vector2(0, 160)
	left.add_child(log_panel)
	var log_v := VBoxContainer.new()
	log_v.add_theme_constant_override("separation", 2)
	log_panel.add_child(log_v)
	var log_bar := HBoxContainer.new()
	log_bar.add_theme_constant_override("separation", 16)
	log_v.add_child(log_bar)
	log_bar.add_child(_title("Chronicle", 24, C_GOLD))
	var cb_battles := CheckBox.new()
	cb_battles.text = "Show battles"
	cb_battles.focus_mode = FOCUS_NONE
	cb_battles.toggled.connect(_on_battles_toggled)
	log_bar.add_child(cb_battles)
	var cb_sel := CheckBox.new()
	cb_sel.text = "Only selected realm"
	cb_sel.focus_mode = FOCUS_NONE
	cb_sel.toggled.connect(_on_only_selected_toggled)
	log_bar.add_child(cb_sel)
	hover_label = Label.new()
	hover_label.size_flags_horizontal = SIZE_EXPAND_FILL
	hover_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hover_label.clip_text = true
	hover_label.add_theme_color_override("font_color", C_MUTED)
	hover_label.add_theme_font_size_override("font_size", 14)
	log_bar.add_child(hover_label)
	log_box = RichTextLabel.new()
	log_box.bbcode_enabled = true
	log_box.scroll_following = true
	log_box.size_flags_vertical = SIZE_EXPAND_FILL
	log_v.add_child(log_box)

	# Side panel.
	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(360, 0)
	root.add_child(side)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	side.add_child(v)

	var title := _title("Chronicles of the Realms", 30, C_GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	date_label = Label.new()
	date_label.add_theme_font_size_override("font_size", 20)
	date_label.add_theme_color_override("font_color", C_TEXT)
	date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(date_label)

	var speeds := HBoxContainer.new()
	speeds.add_theme_constant_override("separation", 4)
	v.add_child(speeds)
	for i in SPEEDS.size():
		var b := Button.new()
		b.text = SPEED_LABELS[i]
		b.toggle_mode = true
		b.focus_mode = FOCUS_NONE
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.tooltip_text = "Pause (Space)" if i == 0 else "Speed %d (key %d)" % [i, i]
		b.pressed.connect(_set_speed.bind(i))
		speeds.add_child(b)
		speed_buttons.append(b)

	var seed_row := HBoxContainer.new()
	v.add_child(seed_row)
	seed_edit = LineEdit.new()
	seed_edit.placeholder_text = "world seed"
	seed_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	seed_row.add_child(seed_edit)
	var regen := Button.new()
	regen.text = "New world"
	regen.focus_mode = FOCUS_NONE
	regen.pressed.connect(_on_new_world_pressed)
	seed_row.add_child(regen)

	v.add_child(_rule())

	# Realm card: coat of arms and name.
	var card := HBoxContainer.new()
	card.add_theme_constant_override("separation", 10)
	v.add_child(card)
	realm_arms = TextureRect.new()
	realm_arms.custom_minimum_size = Vector2(60, 72)
	realm_arms.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	realm_arms.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	realm_arms.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	card.add_child(realm_arms)
	realm_name = _title("Select a realm", 24, C_TEXT)
	realm_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	realm_name.size_flags_horizontal = SIZE_EXPAND_FILL
	realm_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.add_child(realm_name)

	info = RichTextLabel.new()
	info.bbcode_enabled = true
	info.fit_content = true
	info.scroll_active = false
	info.meta_clicked.connect(_on_meta_clicked)
	v.add_child(info)

	v.add_child(_rule())
	v.add_child(_title("Great Powers", 22, C_GOLD))
	ranking = RichTextLabel.new()
	ranking.bbcode_enabled = true
	ranking.size_flags_vertical = SIZE_EXPAND_FILL
	ranking.meta_clicked.connect(_on_meta_clicked)
	v.add_child(ranking)


# ---------------------------------------------------------------- world lifecycle

func _new_world(s: int) -> void:
	world = World.new()
	world.generate(s)
	seed_edit.text = str(s)
	selected_kingdom = -1
	selected_region = -1
	last_event = 0
	arms_cache.clear()
	banner_queue.clear()
	banner.visible = false
	map_view.selected_kingdom = -1
	map_view.setup(world)
	world.map_dirty = false
	log_box.clear()
	log_lines = 0
	_flush_events()
	_refresh_panels()
	_set_speed(speed)


func _on_new_world_pressed() -> void:
	var t := seed_edit.text.strip_edges()
	if t.is_valid_int():
		_new_world(t.to_int())
	else:
		_new_world(randi() % 1000000 if t.is_empty() else t.hash())


func _set_speed(i: int) -> void:
	speed = i
	if i > 0:
		last_speed = i
	for j in speed_buttons.size():
		speed_buttons[j].button_pressed = j == i


func _process(delta: float) -> void:
	if world == null:
		return
	since_map += delta
	if speed > 0:
		acc += delta * float(SPEEDS[speed])
		var steps := 0
		while acc >= 1.0 and steps < 6:
			acc -= 1.0
			world.step_month()
			steps += 1
		if acc > 3.0:
			acc = 0.0
		if steps > 0:
			_flush_events()
			_refresh_panels()
			map_view.redraw_overlay()
	if world.map_dirty and since_map > 0.15:
		world.map_dirty = false
		since_map = 0.0
		map_view.refresh()
	_update_banner(delta)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_SPACE:
			_set_speed(0 if speed > 0 else last_speed)
		KEY_1:
			_set_speed(1)
		KEY_2:
			_set_speed(2)
		KEY_3:
			_set_speed(3)
		KEY_4:
			_set_speed(4)


# ---------------------------------------------------------------- banners

func _queue_banner(text: String) -> void:
	if banner_queue.size() >= 3:
		banner_queue.pop_front()
	banner_queue.append(text)


func _update_banner(delta: float) -> void:
	if banner.visible:
		banner_time -= delta
		banner.modulate.a = clampf(banner_time / 0.5, 0.0, 1.0)
		if banner_time <= 0.0:
			banner.visible = false
	elif not banner_queue.is_empty():
		banner_label.text = str(banner_queue.pop_front())
		banner.visible = true
		banner.modulate.a = 1.0
		banner_time = 3.5


# ---------------------------------------------------------------- selection

func _on_region_clicked(rid: int) -> void:
	selected_region = rid
	var o: int = world.regions[rid].owner
	_select_kingdom(o if o >= 0 else -1)


func _select_kingdom(kid: int) -> void:
	selected_kingdom = kid
	map_view.selected_kingdom = kid
	map_view.refresh()
	_refresh_panels()
	if only_selected:
		_rebuild_log()


func _on_meta_clicked(meta) -> void:
	var s := str(meta)
	if s.is_valid_int():
		selected_region = -1
		_select_kingdom(s.to_int())


func _on_region_hovered(rid: int) -> void:
	var r = world.regions[rid]
	if r.terrain == World.WATER:
		hover_label.text = "The open sea"
		return
	var owner_name := "nobody"
	if r.owner >= 0:
		owner_name = world.kname(r.owner)
	hover_label.text = "%s, %s. Held by the %s." % [r.name, World.TERRAIN_NAMES[r.terrain], owner_name]


# ---------------------------------------------------------------- panels

func _arms(kid: int) -> ImageTexture:
	if not arms_cache.has(kid):
		arms_cache[kid] = Sprites.arms(world.kingdoms[kid])
	return arms_cache[kid]


func _hex(c: Color) -> String:
	return "#" + c.to_html(false)


func _klink(kid: int) -> String:
	var k = world.kingdoms[kid]
	return "[url=%d][color=%s]%s[/color][/url]" % [kid, _hex(k.color.lightened(0.25)), k.display_name()]


func _klinks(ids: Array) -> String:
	var parts: Array = []
	for kid in ids:
		parts.append(_klink(kid))
	return ", ".join(PackedStringArray(parts))


func _stat(label: String, value: String) -> String:
	return "[color=#a3967c]%s[/color]  %s\n" % [label, value]


func _refresh_panels() -> void:
	date_label.text = world.date_str()
	_refresh_info()
	_refresh_ranking()


func _refresh_info() -> void:
	if selected_kingdom < 0:
		realm_arms.texture = null
		realm_name.text = "Select a realm"
		realm_name.add_theme_color_override("font_color", C_TEXT)
		info.text = "[color=#a3967c]Click a province on the map, or a name below, to inspect a realm.[/color]"
		return
	var k = world.kingdoms[selected_kingdom]
	realm_arms.texture = _arms(k.id)
	realm_name.text = k.display_name()
	var kc: Color = k.color
	realm_name.add_theme_color_override("font_color", kc.lightened(0.35))
	if not k.alive:
		info.text = "[color=#ff6a5a]This realm fell in %s.[/color]" % world.date_str(k.fell)
		return
	var r = k.ruler
	var t := ""
	t += "[color=#e3bf6a]%s[/color] of House %s, aged %d\n" % [world.ruler_name(k), r.dynasty, r.age]
	var traits: Array = r.traits()
	if not traits.is_empty():
		t += "[color=#c8b8e8]%s[/color]\n" % ", ".join(PackedStringArray(traits))
	t += "\n"
	t += _stat("Capital", world.regions[k.capital].name)
	t += _stat("Provinces", "%d   [color=#a3967c]Population[/color]  %dk" % [k.regions.size(), int(world.total_pop(k))])
	t += _stat("Army", "%d men   [color=#a3967c]Reserves[/color]  %d" % [int(k.troops * 1000), int(k.manpower * 1000)])
	t += _stat("Treasury", "%d gold (%+.1f a month)" % [int(k.gold), k.income - k.troops * 0.35])
	t += _stat("Stability", "%+.1f   [color=#a3967c]War weariness[/color]  %.1f" % [k.stability, k.war_exhaustion])
	var enemies: Array = world.enemies_of(k.id)
	if not enemies.is_empty():
		t += "[color=#ff8a7a]At war with[/color]  %s\n" % _klinks(enemies)
	if not k.allies.is_empty():
		t += "[color=#8ec5ff]Allies[/color]  %s\n" % _klinks(k.allies)
	if not k.trade.is_empty():
		t += "[color=#9fd3c3]Trade[/color]  %s\n" % _klinks(k.trade)
	if selected_region >= 0 and world.regions[selected_region].owner == k.id:
		var reg = world.regions[selected_region]
		t += "\n[color=#e3bf6a]%s[/color] (%s)\n" % [reg.name, World.TERRAIN_NAMES[reg.terrain]]
		t += "Pop %dk, development %d, fort %d, unrest %d%%" % [int(reg.pop), reg.dev, reg.fort, int(reg.unrest)]
		if reg.resource != "":
			t += ", produces %s" % reg.resource
		if reg.culture != k.culture:
			t += "\n[color=#ffb454]Its people are %s folk, not %s.[/color]" % [str(world.culture_names.get(reg.culture, "foreign")), str(world.culture_names.get(k.culture, k.name))]
	info.text = t


func _refresh_ranking() -> void:
	var alive: Array = world.alive_kingdoms()
	alive.sort_custom(func(a, b): return a.regions.size() > b.regions.size())
	ranking.clear()
	ranking.append_text("[color=#a3967c]%d realms remain[/color]\n" % alive.size())
	for i in mini(10, alive.size()):
		var k = alive[i]
		ranking.add_image(_arms(k.id), 15, 18)
		var war_mark := "  [color=#ff8a7a]at war[/color]" if world.is_at_war(k.id) else ""
		ranking.append_text("  %s  [color=#a3967c]%d prov, %dk men[/color]%s\n" % [_klink(k.id), k.regions.size(), int(k.troops), war_mark])


# ---------------------------------------------------------------- chronicle

func _on_battles_toggled(on: bool) -> void:
	show_battles = on
	_rebuild_log()


func _on_only_selected_toggled(on: bool) -> void:
	only_selected = on
	_rebuild_log()


func _event_visible(e) -> bool:
	if e["kind"] == "battle" and not show_battles:
		return false
	if only_selected and selected_kingdom >= 0 and not selected_kingdom in e["k"]:
		return false
	return true


func _format_event(e) -> String:
	var col: String = KIND_COLORS.get(e["kind"], "#dddddd")
	return "[color=#7d7059]%s[/color]   [color=%s]%s[/color]\n" % [world.date_short(e["m"]), col, e["text"]]


func _is_major(e) -> bool:
	if e["kind"] == "fall" or e["kind"] == "rise":
		return true
	var text: String = e["text"]
	for p in BANNER_PREFIXES:
		if text.begins_with(p):
			return true
	return false


func _flush_events() -> void:
	while last_event < world.events.size():
		var e = world.events[last_event]
		last_event += 1
		if e["m"] > 0 and _is_major(e):
			_queue_banner(str(e["text"]))
		if not _event_visible(e):
			continue
		log_box.append_text(_format_event(e))
		log_lines += 1
	if log_lines > MAX_LOG_LINES:
		_rebuild_log()


func _rebuild_log() -> void:
	log_box.clear()
	log_lines = 0
	var picked: Array = []
	var i: int = world.events.size() - 1
	while i >= 0 and picked.size() < MAX_LOG_LINES / 2:
		if _event_visible(world.events[i]):
			picked.append(world.events[i])
		i -= 1
	picked.reverse()
	var text := ""
	for e in picked:
		text += _format_event(e)
	log_box.append_text(text)
	log_lines = picked.size()
