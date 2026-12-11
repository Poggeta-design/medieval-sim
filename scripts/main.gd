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
var actions: VBoxContainer
var status_label: Label
var actions_sig := ""
var dialog_layer: Control
var dialog_title: Label
var dialog_text: Label
var dialog_buttons: VBoxContainer
var dialog_open := false
var dialog_decision = null
var speed_before_dialog := 1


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

	actions = VBoxContainer.new()
	actions.add_theme_constant_override("separation", 4)
	v.add_child(actions)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_color_override("font_color", C_GOLD)
	status_label.add_theme_font_size_override("font_size", 14)
	v.add_child(status_label)

	v.add_child(_rule())
	v.add_child(_title("Great Powers", 22, C_GOLD))
	ranking = RichTextLabel.new()
	ranking.bbcode_enabled = true
	ranking.size_flags_vertical = SIZE_EXPAND_FILL
	ranking.meta_clicked.connect(_on_meta_clicked)
	v.add_child(ranking)

	_build_dialog()


func _build_dialog() -> void:
	dialog_layer = Control.new()
	dialog_layer.set_anchors_preset(PRESET_FULL_RECT)
	dialog_layer.visible = false
	add_child(dialog_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(PRESET_FULL_RECT)
	dialog_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	dialog_layer.add_child(center)
	var panel := PanelContainer.new()
	var pbox := _box(C_PANEL, C_GOLD, 3, 20)
	panel.add_theme_stylebox_override("panel", pbox)
	center.add_child(panel)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 12)
	dv.custom_minimum_size = Vector2(520, 0)
	panel.add_child(dv)
	dialog_title = _title("", 34, C_GOLD)
	dialog_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(dialog_title)
	dv.add_child(_rule())
	dialog_text = Label.new()
	dialog_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog_text.add_theme_font_size_override("font_size", 17)
	dv.add_child(dialog_text)
	dialog_buttons = VBoxContainer.new()
	dialog_buttons.add_theme_constant_override("separation", 6)
	dv.add_child(dialog_buttons)


## Pause the world and ask the player something. on_choice receives the option index.
func _show_dialog(title_text: String, body: String, options: Array, on_choice: Callable) -> void:
	if not dialog_open:
		speed_before_dialog = speed if speed > 0 else last_speed
	dialog_open = true
	_set_speed(0)
	dialog_title.text = title_text
	dialog_text.text = body
	for c in dialog_buttons.get_children():
		c.queue_free()
	for i in options.size():
		var b := Button.new()
		b.text = str(options[i])
		b.focus_mode = FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 34)
		b.add_theme_font_size_override("font_size", 16)
		b.pressed.connect(_on_dialog_choice.bind(on_choice, i))
		dialog_buttons.add_child(b)
	dialog_layer.visible = true


func _on_dialog_choice(on_choice: Callable, i: int) -> void:
	dialog_open = false
	dialog_layer.visible = false
	on_choice.call(i)
	if not dialog_open:
		_set_speed(speed_before_dialog)
	_after_change()


func _after_change() -> void:
	actions_sig = ""
	map_view.refresh()
	_refresh_panels()
	_flush_events()


func _check_decisions() -> void:
	if dialog_open or world.decisions.is_empty():
		return
	var d = world.decisions[0]
	dialog_decision = d
	_show_dialog(str(d["title"]), str(d["text"]), d["options"], _on_decision_choice)


func _on_decision_choice(i: int) -> void:
	var d = dialog_decision
	dialog_decision = null
	var kind: String = d["kind"]
	world.resolve_decision(d, i)
	if kind == "fallen":
		if i == 1:
			_offer_start(true)
		else:
			speed_before_dialog = last_speed


func _offer_start(again: bool) -> void:
	var title_text := "Choose another realm" if again else "Choose your destiny"
	_show_dialog(title_text, "Click any realm on the map to see who rules it, then press \"Rule this realm\" in the side panel. Or simply sit back and watch history unfold.", ["Choose a realm to rule", "Just watch"], _on_start_choice)


func _on_start_choice(i: int) -> void:
	if i == 0:
		speed_before_dialog = 0
		status_label.text = "Click a realm on the map, then press \"Rule this realm\"."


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
	status_label.text = ""
	dialog_open = false
	dialog_layer.visible = false
	_offer_start(false)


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
	_check_decisions()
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
			if not dialog_open:
				_set_speed(0 if speed > 0 else last_speed)
		KEY_1, KEY_2, KEY_3, KEY_4:
			if not dialog_open:
				_set_speed(key.keycode - KEY_0)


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
	if o < 0 and world.player >= 0:
		o = world.player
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
	_refresh_actions()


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
		if k.is_player:
			war_mark = "  [color=#e3bf6a](you)[/color]" + war_mark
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
	var mark := ""
	if world.player >= 0 and world.player in e["k"]:
		mark = "[color=#e3bf6a]>> [/color]"
	return "[color=#7d7059]%s[/color]   %s[color=%s]%s[/color]\n" % [world.date_short(e["m"]), mark, col, e["text"]]


func _is_major(e) -> bool:
	if e["kind"] == "fall" or e["kind"] == "rise":
		return true
	if world.player >= 0 and world.player in e["k"] and (e["kind"] == "war" or e["kind"] == "peace"):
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


# ---------------------------------------------------------------- player actions

func _spec_button(text: String, cb: Callable, enabled: bool = true, pressed: bool = false) -> Dictionary:
	return {"t": "button", "text": text, "cb": cb, "on": enabled, "pressed": pressed}


func _spec_label(text: String, color: Color = C_MUTED) -> Dictionary:
	return {"t": "label", "text": text, "color": color}


func _spec_row(items: Array) -> Dictionary:
	return {"t": "row", "items": items}


func _action_spec() -> Array:
	var spec: Array = []
	var pid: int = world.player
	if pid < 0:
		if selected_kingdom >= 0 and world.kingdoms[selected_kingdom].alive:
			spec.append(_spec_button("Rule this realm", _do_rule.bind(selected_kingdom)))
		return spec
	var p = world.kingdoms[pid]
	if not p.alive:
		return spec
	if selected_kingdom == pid or selected_kingdom < 0:
		spec.append(_spec_label("Your court"))
		spec.append(_spec_row([
			_spec_label("Taxes"),
			_spec_button("Low", _do_tax.bind(0), true, p.tax == 0),
			_spec_button("Normal", _do_tax.bind(1), true, p.tax == 1),
			_spec_button("High", _do_tax.bind(2), true, p.tax == 2),
		]))
		spec.append(_spec_row([
			_spec_label("Armies"),
			_spec_button("Attack", _do_stance.bind(0), true, p.stance == 0),
			_spec_button("Defend", _do_stance.bind(1), true, p.stance == 1),
		]))
		spec.append(_spec_row([
			_spec_button("Levy 1,000 men (%d gold)" % int(World.RECRUIT_COST), _do_msg.bind(Callable(world, "act_recruit")), p.manpower >= 0.1 and p.gold >= World.RECRUIT_COST * minf(1.0, p.manpower)),
			_spec_button("Disband 1,000", _do_msg.bind(Callable(world, "act_disband")), p.troops >= 1.0),
		]))
		if selected_region >= 0 and world.regions[selected_region].owner == pid:
			var r = world.regions[selected_region]
			var dc: float = world.develop_cost(r.id)
			var fc: float = world.fort_cost(r.id)
			spec.append(_spec_row([
				_spec_button("Develop %s (%d)" % [r.name, int(dc)], _do_msg.bind(Callable(world, "act_develop").bind(r.id)), r.dev < 10 and p.gold >= dc),
				_spec_button("Fortify (%d)" % int(fc), _do_msg.bind(Callable(world, "act_fort").bind(r.id)), r.fort < 3 and p.gold >= fc),
			]))
		else:
			spec.append(_spec_label("Click one of your provinces to develop or fortify it."))
		for w in world.wars_of(pid):
			var side := 1 if pid in w.attackers else -1
			var ps: float = w.score * side
			spec.append(_spec_label("%s (war score %+d)" % [w.name, int(ps)], Color("#ff8a7a")))
			if w.att_leader == pid or w.def_leader == pid:
				spec.append(_spec_row([
					_spec_button("Demand terms", _do_msg.bind(Callable(world, "act_peace").bind(w, "demand")), ps >= 25.0),
					_spec_button("Offer truce", _do_msg.bind(Callable(world, "act_peace").bind(w, "white"))),
					_spec_button("Concede", _do_msg.bind(Callable(world, "act_peace").bind(w, "concede"))),
				]))
			else:
				spec.append(_spec_button("Leave this war", _do_msg.bind(Callable(world, "act_peace").bind(w, "leave"))))
		return spec

	var o = world.kingdoms[selected_kingdom]
	if not o.alive:
		return spec
	var kid: int = o.id
	var op: float = world.opinion(pid, kid)
	spec.append(_spec_label("Diplomacy  (their opinion of you: %+d)" % int(op)))
	var allied: bool = kid in p.allies
	var trading: bool = kid in p.trade
	var war_now: bool = world.at_war(pid, kid)
	spec.append(_spec_row([
		_spec_button("Send a gift (50)", _do_msg.bind(Callable(world, "act_gift").bind(kid)), p.gold >= 50.0 and not war_now),
		_spec_button("Royal marriage", _do_msg.bind(Callable(world, "act_marriage").bind(kid)), not war_now and not world.marriages.has(world._key(pid, kid))),
	]))
	spec.append(_spec_row([
		_spec_button("Break alliance" if allied else "Propose alliance", _do_msg.bind(Callable(world, "act_break_alliance").bind(kid) if allied else Callable(world, "act_alliance").bind(kid)), not war_now),
		_spec_button("Open trade", _do_msg.bind(Callable(world, "act_trade").bind(kid)), not trading and not war_now),
	]))
	if not war_now:
		var can_war: bool = world.borders(pid, kid) and not world.has_truce(pid, kid)
		var war_label := "Declare war"
		if allied:
			war_label = "Betray and attack"
		elif world.has_truce(pid, kid):
			war_label = "Truce in force"
		elif not world.borders(pid, kid):
			war_label = "No shared border"
		spec.append(_spec_button(war_label, _do_msg.bind(Callable(world, "act_declare_war").bind(kid)), can_war))
	return spec


func _spec_sig(spec: Array) -> String:
	var parts := PackedStringArray()
	for it in spec:
		if it["t"] == "row":
			parts.append("[" + _spec_sig(it["items"]) + "]")
		else:
			parts.append("%s|%s|%s" % [it["text"], str(it.get("on", "")), str(it.get("pressed", ""))])
	return ";".join(parts)


func _make_spec_node(it: Dictionary) -> Control:
	if it["t"] == "label":
		var l := Label.new()
		l.text = it["text"]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_color_override("font_color", it["color"])
		l.add_theme_font_size_override("font_size", 14)
		return l
	if it["t"] == "row":
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		for sub in it["items"]:
			var n := _make_spec_node(sub)
			if sub["t"] == "button":
				n.size_flags_horizontal = SIZE_EXPAND_FILL
			else:
				(n as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
				n.custom_minimum_size = Vector2(56, 0)
			row.add_child(n)
		return row
	var b := Button.new()
	b.text = it["text"]
	b.focus_mode = FOCUS_NONE
	b.disabled = not it["on"]
	b.add_theme_font_size_override("font_size", 14)
	b.clip_text = true
	if it["pressed"]:
		b.add_theme_stylebox_override("normal", _box(Color(0.42, 0.31, 0.165), C_GOLD))
		b.add_theme_color_override("font_color", Color(1.0, 0.878, 0.541))
	b.pressed.connect(it["cb"])
	return b


func _refresh_actions() -> void:
	var spec := _action_spec()
	var sig := "%d/%d/%d/%d:" % [world.player, selected_kingdom, selected_region, world.wars.size()] + _spec_sig(spec)
	if sig == actions_sig:
		return
	actions_sig = sig
	for c in actions.get_children():
		c.queue_free()
	for it in spec:
		actions.add_child(_make_spec_node(it))


func _do_msg(action: Callable) -> void:
	status_label.text = str(action.call())
	_after_change()


func _do_tax(level: int) -> void:
	world.kingdoms[world.player].tax = level
	status_label.text = ["Taxes lowered. The people rejoice, the treasury does not.", "Taxes set to the customary rate.", "Taxes raised. Gold flows in, but so does discontent."][level]
	_after_change()


func _do_stance(st: int) -> void:
	world.kingdoms[world.player].stance = st
	status_label.text = "Your armies will take the offensive." if st == 0 else "Your armies will hold the line and defend (+25% defence, no attacks)."
	_after_change()


func _do_rule(kid: int) -> void:
	world.set_player(kid)
	selected_kingdom = kid
	map_view.selected_kingdom = kid
	status_label.text = "Long live %s! Press > or Space to let time flow." % world.ruler_name(world.kingdoms[kid])
	_after_change()
