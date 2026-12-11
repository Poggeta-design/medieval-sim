extends Control
## Builds the UI and drives the simulation clock.

const World = preload("res://scripts/world.gd")
const MapView = preload("res://scripts/map_view.gd")

const SPEEDS := [0.0, 1.0, 3.0, 8.0, 20.0]
const SPEED_LABELS := ["Pause", "1x", "2x", "3x", "4x"]
const KIND_COLORS := {
	"war": "#ff8a7a", "peace": "#9be29b", "alliance": "#8ec5ff", "revolt": "#ffb454",
	"ruler": "#d9b8ff", "fall": "#ff5050", "battle": "#a89a88", "trade": "#9fd3c3",
	"info": "#e8e8e8", "rise": "#ffe08a",
}
const MAX_LOG_LINES := 400

var world = null
var map_view = null
var speed := 1
var last_speed := 1
var acc := 0.0
var since_map := 0.0
var selected_kingdom := -1
var selected_region := -1
var hover_region := -1
var last_event := 0
var log_lines := 0
var show_battles := false
var only_selected := false

var date_label: Label
var hover_label: Label
var info: RichTextLabel
var ranking: RichTextLabel
var log_box: RichTextLabel
var seed_edit: LineEdit
var speed_buttons: Array = []


func _ready() -> void:
	_build_ui()
	_new_world(randi() % 1000000)


# ---------------------------------------------------------------- UI construction

func _build_ui() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.08, 0.07)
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

	var aspect := AspectRatioContainer.new()
	aspect.ratio = float(World.W) / World.H
	aspect.size_flags_vertical = SIZE_EXPAND_FILL
	aspect.size_flags_stretch_ratio = 4.0
	left.add_child(aspect)

	map_view = MapView.new()
	aspect.add_child(map_view)
	map_view.region_clicked.connect(_on_region_clicked)
	map_view.region_hovered.connect(_on_region_hovered)

	var log_panel := PanelContainer.new()
	log_panel.size_flags_vertical = SIZE_EXPAND_FILL
	log_panel.size_flags_stretch_ratio = 1.0
	log_panel.custom_minimum_size = Vector2(0, 150)
	left.add_child(log_panel)
	var log_v := VBoxContainer.new()
	log_panel.add_child(log_v)
	var log_bar := HBoxContainer.new()
	log_v.add_child(log_bar)
	var log_title := Label.new()
	log_title.text = "Chronicle"
	log_title.add_theme_font_size_override("font_size", 15)
	log_bar.add_child(log_title)
	var cb_battles := CheckBox.new()
	cb_battles.text = "Show battles"
	cb_battles.toggled.connect(_on_battles_toggled)
	log_bar.add_child(cb_battles)
	var cb_sel := CheckBox.new()
	cb_sel.text = "Only selected realm"
	cb_sel.toggled.connect(_on_only_selected_toggled)
	log_bar.add_child(cb_sel)
	log_box = RichTextLabel.new()
	log_box.bbcode_enabled = true
	log_box.scroll_following = true
	log_box.size_flags_vertical = SIZE_EXPAND_FILL
	log_box.add_theme_font_size_override("normal_font_size", 13)
	log_v.add_child(log_box)

	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(340, 0)
	root.add_child(side)
	var margin := MarginContainer.new()
	for m in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(m, 10)
	side.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	margin.add_child(v)

	var title := Label.new()
	title.text = "Chronicles of the Realms"
	title.add_theme_font_size_override("font_size", 20)
	v.add_child(title)

	date_label = Label.new()
	date_label.add_theme_font_size_override("font_size", 18)
	v.add_child(date_label)

	var speeds := HBoxContainer.new()
	v.add_child(speeds)
	for i in SPEEDS.size():
		var b := Button.new()
		b.text = SPEED_LABELS[i]
		b.toggle_mode = true
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.pressed.connect(_set_speed.bind(i))
		speeds.add_child(b)
		speed_buttons.append(b)

	var seed_row := HBoxContainer.new()
	v.add_child(seed_row)
	seed_edit = LineEdit.new()
	seed_edit.placeholder_text = "seed"
	seed_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	seed_row.add_child(seed_edit)
	var regen := Button.new()
	regen.text = "New world"
	regen.pressed.connect(_on_new_world_pressed)
	seed_row.add_child(regen)

	hover_label = Label.new()
	hover_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hover_label.custom_minimum_size = Vector2(0, 40)
	hover_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.75))
	v.add_child(hover_label)

	info = RichTextLabel.new()
	info.bbcode_enabled = true
	info.size_flags_vertical = SIZE_EXPAND_FILL
	info.size_flags_stretch_ratio = 1.4
	info.add_theme_font_size_override("normal_font_size", 13)
	info.meta_clicked.connect(_on_meta_clicked)
	v.add_child(info)

	ranking = RichTextLabel.new()
	ranking.bbcode_enabled = true
	ranking.size_flags_vertical = SIZE_EXPAND_FILL
	ranking.add_theme_font_size_override("normal_font_size", 13)
	ranking.meta_clicked.connect(_on_meta_clicked)
	v.add_child(ranking)

	var help := Label.new()
	help.text = "Click a province to inspect a realm. Space: pause, 1-4: speed."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_color_override("font_color", Color(0.6, 0.6, 0.55))
	help.add_theme_font_size_override("font_size", 12)
	v.add_child(help)


# ---------------------------------------------------------------- world lifecycle

func _new_world(s: int) -> void:
	world = World.new()
	world.generate(s)
	seed_edit.text = str(s)
	selected_kingdom = -1
	selected_region = -1
	last_event = 0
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
			map_view.queue_redraw()
	if world.map_dirty and since_map > 0.15:
		world.map_dirty = false
		since_map = 0.0
		map_view.refresh()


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
	if rid == hover_region:
		return
	hover_region = rid
	var r = world.regions[rid]
	if r.terrain == World.WATER:
		hover_label.text = "Open sea"
		return
	var owner_name := "nobody"
	if r.owner >= 0:
		owner_name = world.kname(r.owner)
	hover_label.text = "%s (%s) - held by the %s" % [r.name, World.TERRAIN_NAMES[r.terrain], owner_name]


# ---------------------------------------------------------------- panels

func _hex(c: Color) -> String:
	return "#" + c.to_html(false)


func _klink(kid: int) -> String:
	var k = world.kingdoms[kid]
	return "[url=%d][color=%s]%s[/color][/url]" % [kid, _hex(k.color), k.display_name()]


func _refresh_panels() -> void:
	date_label.text = world.date_str()
	_refresh_info()
	_refresh_ranking()


func _refresh_info() -> void:
	var t := ""
	if selected_kingdom < 0:
		t = "[color=#999]Click a province on the map to inspect the realm that holds it.[/color]"
		info.text = t
		return
	var k = world.kingdoms[selected_kingdom]
	t += "[font_size=18][color=%s]%s[/color][/font_size]\n" % [_hex(k.color), k.display_name()]
	if not k.alive:
		t += "[color=#ff6060]Fell in %s.[/color]\n" % world.date_str(k.fell)
		info.text = t
		return
	var r = k.ruler
	var traits: Array = r.traits()
	t += "%s of House %s, age %d\n" % [world.ruler_name(k), r.dynasty, r.age]
	if not traits.is_empty():
		t += "[color=#c8b8e8]%s[/color]\n" % ", ".join(PackedStringArray(traits))
	t += "Capital: %s\n" % world.regions[k.capital].name
	t += "Provinces: %d   Population: %dk\n" % [k.regions.size(), int(world.total_pop(k))]
	t += "Army: %d men   Manpower: %d\n" % [int(k.troops * 1000), int(k.manpower * 1000)]
	t += "Treasury: %d gold (%+.1f/month)\n" % [int(k.gold), k.income - k.troops * 0.35]
	t += "Stability: %+.1f   War weariness: %.1f\n" % [k.stability, k.war_exhaustion]
	var enemies: Array = world.enemies_of(k.id)
	if not enemies.is_empty():
		t += "[color=#ff8a7a]At war with:[/color] %s\n" % _klinks(enemies)
	if not k.allies.is_empty():
		t += "[color=#8ec5ff]Allies:[/color] %s\n" % _klinks(k.allies)
	if not k.trade.is_empty():
		t += "[color=#9fd3c3]Trade:[/color] %s\n" % _klinks(k.trade)
	if selected_region >= 0 and world.regions[selected_region].owner == k.id:
		var reg = world.regions[selected_region]
		t += "\n[b]%s[/b] (%s)\n" % [reg.name, World.TERRAIN_NAMES[reg.terrain]]
		t += "Pop %dk, development %d, fort %d\n" % [int(reg.pop), reg.dev, reg.fort]
		t += "Unrest %d%%" % int(reg.unrest)
		if reg.resource != "":
			t += ", produces %s" % reg.resource
		if reg.culture != k.culture:
			t += "\n[color=#ffb454]Foreign people (%s)[/color]" % str(world.culture_names.get(reg.culture, "?"))
	info.text = t


func _klinks(ids: Array) -> String:
	var parts: Array = []
	for kid in ids:
		parts.append(_klink(kid))
	return ", ".join(PackedStringArray(parts))


func _refresh_ranking() -> void:
	var alive: Array = world.alive_kingdoms()
	alive.sort_custom(func(a, b): return a.regions.size() > b.regions.size())
	var t := "[b]Great powers[/b] (%d realms)\n" % alive.size()
	for i in mini(12, alive.size()):
		var k = alive[i]
		var war_mark := " [color=#ff8a7a](at war)[/color]" if world.is_at_war(k.id) else ""
		t += "%s  %d prov, %dk men%s\n" % [_klink(k.id), k.regions.size(), int(k.troops), war_mark]
	ranking.text = t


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
	return "[color=#7d7466]%s[/color]  [color=%s]%s[/color]\n" % [world.date_short(e["m"]), col, e["text"]]


func _flush_events() -> void:
	while last_event < world.events.size():
		var e = world.events[last_event]
		last_event += 1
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
