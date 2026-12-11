extends RefCounted
## The world: map generation plus the monthly simulation of every realm.

const Region = preload("res://scripts/region.gd")
const Kingdom = preload("res://scripts/kingdom.gd")
const Ruler = preload("res://scripts/ruler.gd")
const War = preload("res://scripts/war.gd")
const Names = preload("res://scripts/names.gd")

const W := 320
const H := 180
const BUCKET := 20
const START_YEAR := 1100
const MAJOR_REALMS := 8

const WATER := 0
const PLAINS := 1
const FOREST := 2
const HILLS := 3
const MOUNTAINS := 4
const DESERT := 5

const TERRAIN_NAMES := ["Sea", "Plains", "Forest", "Hills", "Mountains", "Desert"]
const TERRAIN_COLORS := [
	Color(0.18, 0.32, 0.5), Color(0.62, 0.7, 0.4), Color(0.3, 0.48, 0.28),
	Color(0.6, 0.55, 0.38), Color(0.5, 0.47, 0.45), Color(0.85, 0.76, 0.52),
]
const TERRAIN_DEFENSE := [1.0, 1.0, 1.2, 1.35, 1.7, 1.05]
const TERRAIN_FERTILITY := [0.0, 1.2, 0.85, 0.8, 0.4, 0.45]
const RESOURCES := ["grain", "timber", "iron", "gold", "horses", "salt", "wine", "wool", "furs", "spices"]
const MONTH_NAMES := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const RANK_TITLES := ["County", "Duchy", "Kingdom", "Empire"]
const TRUCE_MONTHS := 60

var rng := RandomNumberGenerator.new()
var world_seed := 0
var month := 0
var regions: Array = []
var kingdoms: Array = []
var wars: Array = []
var cell_region := PackedInt32Array()
var opinions := {}
var events: Array = []
var battles: Array = []
var culture_names := {}
var map_dirty := true
var _adj := {}
var _next_war_id := 0
var player := -1
var decisions: Array = []
var marriages := {}
var _next_decision := 0


# ---------------------------------------------------------------- generation

func generate(s: int) -> void:
	world_seed = s
	rng.seed = s
	month = 0
	regions.clear()
	kingdoms.clear()
	wars.clear()
	opinions.clear()
	events.clear()
	battles.clear()
	culture_names.clear()
	decisions.clear()
	marriages.clear()
	player = -1
	_build_regions(s)
	_assign_terrain(s)
	_populate_regions()
	_place_kingdoms()
	_compute_adjacency()
	log_event("The chronicle begins. %d realms vie for the land." % alive_kingdoms().size(), "info")
	map_dirty = true


func _build_regions(s: int) -> void:
	var bw := W / BUCKET
	var bh := H / BUCKET
	var seeds: Array = []
	for by in bh:
		for bx in bw:
			var r = Region.new()
			r.id = regions.size()
			seeds.append(Vector2(bx * BUCKET + rng.randf_range(3.0, BUCKET - 3.0), by * BUCKET + rng.randf_range(3.0, BUCKET - 3.0)))
			regions.append(r)

	var warp := FastNoiseLite.new()
	warp.seed = s + 7
	warp.frequency = 0.04
	cell_region.resize(W * H)
	var sums: Array = []
	for i in regions.size():
		sums.append(Vector2.ZERO)

	for y in H:
		for x in W:
			var wx: float = x + warp.get_noise_2d(x, y) * 9.0
			var wy: float = y + warp.get_noise_2d(x + 1000, y + 1000) * 9.0
			var cx := clampi(int(wx / BUCKET), 0, bw - 1)
			var cy := clampi(int(wy / BUCKET), 0, bh - 1)
			var best := 0
			var best_d := INF
			for oy in range(-1, 2):
				var ny := cy + oy
				if ny < 0 or ny >= bh:
					continue
				for ox in range(-1, 2):
					var nx := cx + ox
					if nx < 0 or nx >= bw:
						continue
					var idx := ny * bw + nx
					var sp: Vector2 = seeds[idx]
					var d := sp.distance_squared_to(Vector2(wx, wy))
					if d < best_d:
						best_d = d
						best = idx
			cell_region[y * W + x] = best
			sums[best] += Vector2(x, y)
			regions[best].cell_count += 1

	var nsets: Array = []
	for i in regions.size():
		nsets.append({})
	for y in H:
		for x in W:
			var a := cell_region[y * W + x]
			if x + 1 < W:
				var b := cell_region[y * W + x + 1]
				if a != b:
					nsets[a][b] = true
					nsets[b][a] = true
			if y + 1 < H:
				var c := cell_region[(y + 1) * W + x]
				if a != c:
					nsets[a][c] = true
					nsets[c][a] = true

	for r in regions:
		r.neighbors = nsets[r.id].keys()
		if r.cell_count > 0:
			r.center = sums[r.id] / float(r.cell_count)
		else:
			r.center = seeds[r.id]


func _assign_terrain(s: int) -> void:
	var elev := FastNoiseLite.new()
	elev.seed = s
	elev.frequency = 0.012
	elev.fractal_octaves = 4
	var moist := FastNoiseLite.new()
	moist.seed = s + 31
	moist.frequency = 0.02

	var edge_regions := {}
	for x in W:
		edge_regions[cell_region[x]] = true
		edge_regions[cell_region[(H - 1) * W + x]] = true
	for y in H:
		edge_regions[cell_region[y * W]] = true
		edge_regions[cell_region[y * W + W - 1]] = true

	# Rank regions by elevation so the land/sea ratio is always sensible.
	var e_vals: Array = []
	for r in regions:
		var c: Vector2 = r.center
		var dx: float = (c.x / W - 0.5) * 2.0
		var dy: float = (c.y / H - 0.5) * 2.0
		var d := sqrt(dx * dx + dy * dy)
		var e: float = elev.get_noise_2d(c.x, c.y) - d * d * 0.45
		if r.cell_count == 0:
			e = -99.0
		# Keep a ring of sea around the world so land never runs off the map edge.
		if edge_regions.has(r.id):
			e = -50.0
		e_vals.append([e, r.id])
	e_vals.sort_custom(func(a, b): return a[0] < b[0])
	var n := e_vals.size()
	var lowland: Array = []
	for i in n:
		var r = regions[e_vals[i][1]]
		var frac := float(i) / n
		if frac < 0.43 or edge_regions.has(r.id):
			r.terrain = WATER
		elif frac > 0.93:
			r.terrain = MOUNTAINS
		elif frac > 0.82:
			r.terrain = HILLS
		else:
			r.terrain = PLAINS
			lowland.append(r)

	var m_vals: Array = []
	for r in lowland:
		m_vals.append([moist.get_noise_2d(r.center.x, r.center.y), r])
	m_vals.sort_custom(func(a, b): return a[0] < b[0])
	var m := m_vals.size()
	for i in m:
		var r = m_vals[i][1]
		var frac := float(i) / maxi(1, m)
		if frac < 0.14:
			r.terrain = DESERT
		elif frac > 0.62:
			r.terrain = FOREST


func _populate_regions() -> void:
	for r in regions:
		if r.terrain == WATER:
			r.pop = 0.0
			continue
		r.name = Names.region(rng)
		var fert: float = TERRAIN_FERTILITY[r.terrain]
		r.pop = fert * rng.randf_range(6.0, 16.0) + 2.0
		r.dev = rng.randi_range(1, 3)
		if rng.randf() < 0.4:
			r.resource = str(RESOURCES[rng.randi() % RESOURCES.size()])
		if r.terrain == MOUNTAINS or r.terrain == HILLS:
			r.fort = rng.randi_range(0, 1)


func _place_kingdoms() -> void:
	var land: Array = []
	for r in regions:
		if r.terrain != WATER:
			land.append(r.id)
	if land.is_empty():
		return

	# Spread capitals apart with farthest-point sampling.
	var caps: Array = [land[rng.randi() % land.size()]]
	while caps.size() < MAJOR_REALMS and caps.size() < land.size():
		var best := -1
		var best_d := -1.0
		for rid in land:
			if rid in caps:
				continue
			var md := INF
			for c in caps:
				var d: float = regions[rid].center.distance_to(regions[c].center)
				md = minf(md, d)
			if md > best_d:
				best_d = md
				best = rid
		caps.append(best)

	var target_size := int(land.size() * 0.72 / MAJOR_REALMS)
	var majors: Array = []
	for c in caps:
		var k = _new_kingdom(Names.place(rng), -1)
		_claim(c, k.id)
		k.capital = c
		majors.append(k)

	var growing := true
	while growing:
		growing = false
		for k in majors:
			if k.regions.size() >= target_size:
				continue
			var frontier: Array = []
			for rid in k.regions:
				for nid in regions[rid].neighbors:
					if regions[nid].owner == -1 and regions[nid].terrain != WATER:
						frontier.append(nid)
			if frontier.is_empty():
				continue
			_claim(frontier[rng.randi() % frontier.size()], k.id)
			growing = true

	# Whatever is left becomes small counties and duchies.
	for rid in land:
		if regions[rid].owner != -1:
			continue
		var k = _new_kingdom(Names.place(rng), -1)
		var queue: Array = [rid]
		var want := rng.randi_range(1, 5)
		while not queue.is_empty() and k.regions.size() < want:
			var cur = queue.pop_front()
			if regions[cur].owner != -1:
				continue
			_claim(cur, k.id)
			for nid in regions[cur].neighbors:
				if regions[nid].owner == -1 and regions[nid].terrain != WATER:
					queue.append(nid)
		k.capital = k.regions[0]

	for k in kingdoms:
		_update_rank(k, false)
		var pop := total_pop(k)
		k.troops = pop * 0.08
		k.manpower = pop * 0.04
		k.gold = rng.randf_range(30.0, 120.0)
		regions[k.capital].fort = maxi(regions[k.capital].fort, 1)
	for a in kingdoms:
		for b in kingdoms:
			if a.id < b.id:
				opinions[_key(a.id, b.id)] = rng.randf_range(-15.0, 15.0)


func _claim(rid: int, kid: int) -> void:
	var r = regions[rid]
	r.owner = kid
	r.culture = kingdoms[kid].culture
	kingdoms[kid].regions.append(rid)


func _new_kingdom(kname: String, culture: int):
	var k = Kingdom.new()
	k.id = kingdoms.size()
	k.name = kname
	k.culture = k.id if culture < 0 else culture
	if culture < 0:
		culture_names[k.id] = kname
	k.color = _pick_color()
	k.arms_pattern = rng.randi_range(0, 8)
	k.arms_metal = rng.randi_range(0, 1)
	k.founded = month
	kingdoms.append(k)
	_crown(k, _new_ruler(Names.dynasty(rng)))
	return k


func _pick_color() -> Color:
	var best := Color.WHITE
	var best_score := -1.0
	for i in 24:
		var c := Color.from_hsv(rng.randf(), rng.randf_range(0.45, 0.8), rng.randf_range(0.65, 0.95))
		var score := 10.0
		for k in kingdoms:
			if not k.alive:
				continue
			var kc: Color = k.color
			score = minf(score, absf(kc.r - c.r) + absf(kc.g - c.g) + absf(kc.b - c.b))
		if score > best_score:
			best_score = score
			best = c
	return best


func _new_ruler(dyn: String, min_age: int = 18, max_age: int = 50):
	var r = Ruler.new()
	r.female = rng.randf() < 0.25
	r.first_name = Names.person(rng, r.female)
	r.dynasty = dyn
	r.age = rng.randi_range(min_age, max_age)
	r.ambition = rng.randf()
	r.honor = rng.randf()
	r.martial = rng.randf()
	r.diplomacy = rng.randf()
	return r


func _crown(k, r) -> void:
	var count: int = int(k.regnal.get(r.first_name, 0)) + 1
	k.regnal[r.first_name] = count
	r.ordinal = count
	r.crowned = month
	k.ruler = r


# ---------------------------------------------------------------- helpers

func _key(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


func opinion(a: int, b: int) -> float:
	return float(opinions.get(_key(a, b), 0.0))


func add_opinion(a: int, b: int, v: float) -> void:
	var k := _key(a, b)
	opinions[k] = clampf(float(opinions.get(k, 0.0)) + v, -100.0, 100.0)


func alive_kingdoms() -> Array:
	return kingdoms.filter(func(k): return k.alive)


func total_pop(k) -> float:
	var p := 0.0
	for rid in k.regions:
		p += regions[rid].pop
	return p


func date_str(m: int = -1) -> String:
	if m < 0:
		m = month
	return "%s %d" % [MONTH_NAMES[m % 12], START_YEAR + m / 12]


func date_short(m: int) -> String:
	return "%s %d" % [str(MONTH_NAMES[m % 12]).substr(0, 3), START_YEAR + m / 12]


func kname(kid: int) -> String:
	return kingdoms[kid].display_name()


func ruler_title(k) -> String:
	var f: bool = k.ruler.female
	if k.title == "Free League":
		return "Lord Protector"
	match k.rank:
		0:
			return "Countess" if f else "Count"
		1:
			return "Duchess" if f else "Duke"
		2:
			return "Queen" if f else "King"
	return "Empress" if f else "Emperor"


func ruler_name(k) -> String:
	var r = k.ruler
	return "%s %s %s" % [ruler_title(k), r.first_name, Names.roman(r.ordinal)]


func log_event(text: String, kind: String, involved: Array = []) -> void:
	events.append({"m": month, "text": text, "kind": kind, "k": involved})


func borders(a: int, b: int) -> bool:
	return _adj.has(a) and _adj[a].has(b)


func at_war(a: int, b: int) -> bool:
	for w in wars:
		if (a in w.attackers and b in w.defenders) or (b in w.attackers and a in w.defenders):
			return true
	return false


func is_at_war(a: int) -> bool:
	for w in wars:
		if a in w.attackers or a in w.defenders:
			return true
	return false


func wars_of(a: int) -> Array:
	return wars.filter(func(w): return a in w.attackers or a in w.defenders)


func enemies_of(a: int) -> Array:
	var out: Array = []
	for w in wars:
		var other: Array = []
		if a in w.attackers:
			other = w.defenders
		elif a in w.defenders:
			other = w.attackers
		for e in other:
			if not e in out:
				out.append(e)
	return out


func has_truce(a: int, b: int) -> bool:
	return int(kingdoms[a].truces.get(b, -1)) > month


func _side_troops(side: Array) -> float:
	var t := 0.0
	for kid in side:
		t += kingdoms[kid].troops
	return t


func _compute_adjacency() -> void:
	_adj.clear()
	for k in kingdoms:
		if k.alive:
			_adj[k.id] = {}
	for r in regions:
		if r.owner < 0 or not _adj.has(r.owner):
			continue
		for nid in r.neighbors:
			var o: int = regions[nid].owner
			if o >= 0 and o != r.owner:
				_adj[r.owner][o] = true


# ---------------------------------------------------------------- monthly tick

func step_month() -> void:
	month += 1
	_compute_adjacency()
	for k in kingdoms:
		if k.alive:
			_economy(k)
	_update_unrest()
	_diplomacy()
	_process_wars()
	_rulers()
	_internal_strife()
	_cleanup()
	if player >= 0 and kingdoms[player].alive and decisions.is_empty() and rng.randf() < 0.035:
		_player_event()
	if month % 12 == 0:
		_yearly()


func _economy(k) -> void:
	var income := 0.0
	var pop := 0.0
	var at_war_now := is_at_war(k.id)
	for rid in k.regions:
		var r = regions[rid]
		var fert: float = TERRAIN_FERTILITY[r.terrain]
		var growth: float = 0.0015 * fert * (1.0 - r.devastation) - 0.004 * r.devastation
		r.pop = clampf(r.pop * (1.0 + growth), 1.0, 40.0 + r.dev * 6.0)
		r.devastation = maxf(0.0, r.devastation - 0.01)
		var base: float = r.pop * 0.1 * (1.0 + r.dev * 0.15) * (1.0 - r.devastation * 0.7)
		if r.resource != "":
			base += 0.4
		if r.culture != k.culture:
			base *= 0.8
		base *= 1.0 - r.unrest / 200.0
		income += base
		pop += r.pop
	income *= 1.0 + 0.08 * k.trade.size()
	income *= 1.0 + k.stability * 0.05
	income *= [0.8, 1.0, 1.25][k.tax]
	k.income = income
	if k.loan_months > 0:
		k.loan_months -= 1
		k.gold -= k.loan_payment
	k.gold += income - k.troops * 0.35

	k.max_manpower = pop * 0.08
	k.manpower = minf(k.max_manpower, k.manpower + k.max_manpower / 48.0)

	if k.gold < 0.0:
		k.stability -= 0.05
		k.troops *= 0.97

	if at_war_now:
		k.war_exhaustion = minf(20.0, k.war_exhaustion + 0.1)
	else:
		k.war_exhaustion = maxf(0.0, k.war_exhaustion - 0.15)
	var target_stab: float = 1.0 + (k.ruler.diplomacy - 0.5) * 2.0 - k.war_exhaustion * 0.15 + (1 - k.tax) * 0.6
	k.stability = clampf(k.stability + (target_stab - k.stability) * 0.02, -3.0, 3.0)

	if not k.is_player:
		_ai_spend(k, pop, at_war_now)


func _threat(k) -> float:
	var t := 0.0
	if not _adj.has(k.id):
		return t
	for o in _adj[k.id].keys():
		if opinion(k.id, o) < 10.0 or at_war(k.id, o):
			t += kingdoms[o].troops
	return t


func _ai_spend(k, pop: float, war_now: bool) -> void:
	var r = k.ruler
	var target: float = pop * (0.07 + r.martial * 0.04 + r.ambition * 0.03)
	if war_now:
		target *= 1.4
	target = maxf(target, minf(_threat(k) * 0.8, pop * 0.2))
	if k.troops < target and k.manpower > 0.2 and k.gold > 5.0:
		var amt: float = minf(minf(target - k.troops, k.manpower), k.gold / 3.0)
		amt = minf(amt, maxf(1.0, target * 0.1))
		k.troops += amt
		k.manpower -= amt
		k.gold -= amt * 3.0

	if k.gold > 120.0 and not war_now and not k.regions.is_empty():
		if rng.randf() < 0.6:
			var best = null
			for rid in k.regions:
				var reg = regions[rid]
				if reg.dev < 10 and (best == null or reg.pop > best.pop):
					best = reg
			if best != null:
				var cost: float = 40.0 + best.dev * 20.0
				if k.gold > cost + 60.0:
					k.gold -= cost
					best.dev += 1
		else:
			var best_f = null
			for rid in k.regions:
				var reg = regions[rid]
				if reg.fort >= 3:
					continue
				var exposed := false
				for nid in reg.neighbors:
					var o: int = regions[nid].owner
					if o >= 0 and o != k.id:
						exposed = true
						break
				if exposed and (best_f == null or rid == k.capital):
					best_f = reg
			if best_f != null:
				var fcost: float = 80.0 * (best_f.fort + 1)
				if k.gold > fcost + 60.0:
					k.gold -= fcost
					best_f.fort += 1


# ---------------------------------------------------------------- unrest & revolts

func _update_unrest() -> void:
	for k in kingdoms.duplicate():
		if not k.alive:
			continue
		var n: int = k.regions.size()
		var garrison: float = k.troops / maxf(1.0, n)
		var over: float = maxf(0.0, n - 20.0) * 0.8
		for rid in k.regions.duplicate():
			var r = regions[rid]
			if r.owner != k.id:
				continue
			var target: float = 5.0 + over + (k.tax - 1) * 10.0
			if r.culture != k.culture:
				target += 35.0
			target += -k.stability * 8.0 + k.war_exhaustion * 1.5 + r.devastation * 25.0
			target -= minf(20.0, garrison * 3.0)
			if rid == k.capital:
				target -= 15.0
			r.unrest = clampf(r.unrest + (target - r.unrest) * 0.05 + rng.randf_range(-1.5, 1.5), 0.0, 100.0)
			if r.unrest > 70.0 and rng.randf() < (r.unrest - 70.0) / 600.0:
				_uprising(r, k)
				if not k.alive:
					break


func _uprising(r, k) -> void:
	var rebels: float = r.pop * 0.12 * (0.5 + r.unrest / 100.0)
	var defense: float = k.troops * 0.4
	if rebels * rng.randf_range(0.6, 1.6) <= defense * rng.randf_range(0.6, 1.4):
		k.troops = maxf(0.0, k.troops - rebels * 0.3)
		r.pop *= 0.92
		r.unrest = 35.0
		r.devastation = minf(1.0, r.devastation + 0.2)
		log_event("An uprising in %s is crushed by the %s." % [r.name, k.display_name()], "revolt", [k.id])
		return

	k.troops = maxf(0.0, k.troops - defense * 0.3)
	r.unrest = 20.0

	# A neighbouring realm of the same people? The region defects to it.
	var kin = null
	for nid in r.neighbors:
		var o: int = regions[nid].owner
		if o >= 0 and o != k.id and kingdoms[o].culture == r.culture:
			kin = kingdoms[o]
			break
	if kin != null:
		transfer_region(r.id, kin.id)
		log_event("%s rises against the %s and joins its kin in the %s." % [r.name, k.display_name(), kin.display_name()], "revolt", [k.id, kin.id])
		add_opinion(k.id, kin.id, -25.0)
		return

	# Otherwise the rebels found their own realm, taking restless neighbours along.
	var taken: Array = [r.id]
	for nid in r.neighbors:
		var nr = regions[nid]
		if nr.owner == k.id and nr.culture == r.culture and nr.unrest > 50.0 and nid != k.capital and taken.size() < 4:
			taken.append(nid)
	var nk
	if r.culture != k.culture:
		var old_name := str(culture_names.get(r.culture, r.name))
		nk = _new_kingdom(old_name, r.culture)
		log_event("Rebellion! %s throws off the rule of the %s. The %s is reborn." % [r.name, k.display_name(), "realm of " + old_name], "revolt", [k.id, nk.id])
	else:
		nk = _new_kingdom(r.name, r.culture)
		nk.title = "Free League"
		nk.fixed_title = true
		log_event("Peasant revolt! The people of %s overthrow their lords and form the Free League of %s." % [r.name, r.name], "revolt", [k.id, nk.id])
	for rid in taken:
		transfer_region(rid, nk.id)
	nk.capital = taken[0]
	nk.troops = rebels * 0.8
	nk.manpower = rebels * 0.3
	nk.gold = 20.0
	if not fixed(nk):
		_update_rank(nk, false)
	add_opinion(k.id, nk.id, -60.0)
	if k.alive:
		declare_war(k, nk, "reconquest", false)
	map_dirty = true


func fixed(k) -> bool:
	return k.fixed_title


# ---------------------------------------------------------------- diplomacy

func _diplomacy() -> void:
	var alive := alive_kingdoms()
	var enemy_sets := {}
	for k in alive:
		enemy_sets[k.id] = enemies_of(k.id)
	for i in alive.size():
		for j in range(i + 1, alive.size()):
			var a = alive[i]
			var b = alive[j]
			var target := 0.0
			if borders(a.id, b.id):
				target -= 15.0
			if b.id in a.allies:
				target += 40.0
			if b.id in a.trade:
				target += 15.0
			if b.id in enemy_sets[a.id]:
				target -= 70.0
			else:
				for e in enemy_sets[a.id]:
					if e in enemy_sets[b.id]:
						target += 25.0
						break
			target += (a.ruler.diplomacy + b.ruler.diplomacy - 1.0) * 10.0
			var key := _key(a.id, b.id)
			var cur := float(opinions.get(key, 0.0))
			opinions[key] = clampf(cur + (target - cur) * 0.03 + rng.randf_range(-1.0, 1.0), -100.0, 100.0)

	alive.shuffle()
	for k in alive:
		if k.alive and not k.is_player:
			_ai_diplomacy(k)


func _ai_diplomacy(k) -> void:
	var r = k.ruler
	for aid in k.allies.duplicate():
		if opinion(k.id, aid) < -10.0:
			_break_alliance(k.id, aid)
			log_event("The alliance between the %s and the %s collapses amid bitter quarrels." % [k.display_name(), kname(aid)], "alliance", [k.id, aid])
	for tid in k.trade.duplicate():
		if opinion(k.id, tid) < -20.0:
			k.trade.erase(tid)
			kingdoms[tid].trade.erase(k.id)

	# Seek an alliance.
	if k.allies.size() < 2 and rng.randf() < 0.05:
		var best = null
		var best_score := 25.0
		for o in alive_kingdoms():
			if o.id == k.id or o.id in k.allies or at_war(k.id, o.id) or o.allies.size() >= 2:
				continue
			var sc := opinion(k.id, o.id)
			if sc > best_score:
				best_score = sc
				best = o
		if best != null and best.is_player:
			if month - k.last_offer > 24 and not _has_pending("alliance_offer", k.id):
				k.last_offer = month
				_push_decision("alliance_offer", "An offer of alliance", "Envoys of the %s propose a sworn alliance with your realm. Allies are called to each other's wars." % k.display_name(), ["Swear the alliance", "Politely decline"], {"k": k.id})
		elif best != null and rng.randf() < 0.6:
			k.allies.append(best.id)
			best.allies.append(k.id)
			if rng.randf() < 0.4:
				add_opinion(k.id, best.id, 10.0)
				log_event("A royal marriage seals an alliance between the %s and the %s." % [k.display_name(), best.display_name()], "alliance", [k.id, best.id])
			else:
				log_event("The %s and the %s swear an alliance." % [k.display_name(), best.display_name()], "alliance", [k.id, best.id])

	# Seek a trade pact.
	if k.trade.size() < 3 and rng.randf() < 0.05:
		var cands: Array = []
		for o in alive_kingdoms():
			if o.id == k.id or o.id in k.trade or at_war(k.id, o.id) or o.trade.size() >= 3:
				continue
			if (borders(k.id, o.id) or o.id in k.allies) and opinion(k.id, o.id) > 5.0:
				cands.append(o)
		if not cands.is_empty():
			var o = cands[rng.randi() % cands.size()]
			if o.is_player:
				if month - k.last_offer > 24 and not _has_pending("trade_offer", k.id):
					k.last_offer = month
					_push_decision("trade_offer", "Merchants at the gate", "Merchants of the %s ask to open a trade route with your realm. Each route raises your income by 8%%." % k.display_name(), ["Open the route", "Turn them away"], {"k": k.id})
			else:
				k.trade.append(o.id)
				o.trade.append(k.id)
				log_event("Merchants of the %s and the %s open a trade route." % [k.display_name(), o.display_name()], "trade", [k.id, o.id])

	# Consider war.
	var leading := 0
	for w in wars:
		if w.att_leader == k.id:
			leading += 1
	if leading > 0 or k.war_exhaustion > 5.0 or k.stability < -2.0 or k.troops < 2.0 or k.gold < 0.0:
		return
	if rng.randf() > 0.03 + r.ambition * 0.06:
		return
	if not _adj.has(k.id):
		return
	var best_t = null
	var best_ratio := 0.0
	var best_reason := ""
	for oid in _adj[k.id].keys():
		var t = kingdoms[oid]
		if at_war(k.id, oid) or has_truce(k.id, oid):
			continue
		var betrayal := false
		if oid in k.allies:
			if r.honor > 0.25 or rng.randf() > 0.1:
				continue
			betrayal = true
		if opinion(k.id, oid) > 25.0 and not betrayal:
			continue
		var my_side: float = k.troops
		for aid in k.allies:
			if aid != oid:
				my_side += kingdoms[aid].troops * 0.5
		var their_side: float = t.troops + 0.5
		for aid in t.allies:
			if aid != k.id:
				their_side += kingdoms[aid].troops * 0.8
		var ratio := my_side / their_side
		var reason := "conquest"
		var threshold: float = 1.6 - r.ambition * 0.7
		for rid in t.regions:
			if regions[rid].culture == k.culture:
				threshold -= 0.2
				reason = "claims"
				break
		if betrayal:
			reason = "betrayal"
		if ratio > threshold and ratio > best_ratio:
			best_ratio = ratio
			best_t = t
			best_reason = reason
	if best_t != null:
		declare_war(k, best_t, best_reason, true)


func _break_alliance(a: int, b: int) -> void:
	kingdoms[a].allies.erase(b)
	kingdoms[b].allies.erase(a)


func declare_war(att, def, reason: String, call_allies: bool) -> void:
	var w = War.new()
	w.id = _next_war_id
	_next_war_id += 1
	w.attackers = [att.id]
	w.defenders = [def.id]
	w.att_leader = att.id
	w.def_leader = def.id
	w.start = month
	w.reason = reason
	w.name = "%s-%s War" % [att.name, def.name]
	wars.append(w)
	opinions[_key(att.id, def.id)] = -60.0
	att.trade.erase(def.id)
	def.trade.erase(att.id)

	match reason:
		"betrayal":
			_break_alliance(att.id, def.id)
			att.stability -= 1.0
			for o in alive_kingdoms():
				if o.id != att.id and o.id != def.id:
					add_opinion(o.id, att.id, -15.0)
			log_event("Treachery! %s of the %s betrays the alliance and marches on the %s." % [ruler_name(att), att.display_name(), def.display_name()], "war", [att.id, def.id])
		"claims":
			log_event("The %s declares war on the %s to reclaim its ancestral lands." % [att.display_name(), def.display_name()], "war", [att.id, def.id])
		"reconquest":
			log_event("The %s raises its banners to crush the rebels of %s." % [att.display_name(), def.name], "war", [att.id, def.id])
		"civil war":
			pass
		_:
			log_event("War! The %s invades the %s." % [att.display_name(), def.display_name()], "war", [att.id, def.id])

	if not call_allies:
		return
	for aid in def.allies.duplicate():
		var ally = kingdoms[aid]
		if not ally.alive or aid == att.id or aid in w.attackers or aid in w.defenders:
			continue
		if ally.is_player:
			_push_decision("ally_call", "Your ally calls for aid", "The %s has attacked your ally, the %s. Will you honour the alliance and join the war?" % [att.display_name(), def.display_name()], ["Honour the alliance (join the war)", "Refuse (the alliance will break)"], {"w": w.id, "side": -1, "ally": def.id})
			continue
		if rng.randf() < 0.5 + ally.ruler.honor * 0.5:
			w.defenders.append(aid)
			log_event("The %s honours its alliance and joins the war against the %s." % [ally.display_name(), att.display_name()], "war", [aid, att.id])
		else:
			_break_alliance(aid, def.id)
			add_opinion(aid, def.id, -40.0)
			log_event("The %s abandons its ally, the %s, in its hour of need." % [ally.display_name(), def.display_name()], "alliance", [aid, def.id])
	for aid in att.allies.duplicate():
		var ally = kingdoms[aid]
		if not ally.alive or aid in w.attackers or aid in w.defenders or aid in def.allies:
			continue
		if ally.is_player:
			_push_decision("ally_call", "Your ally marches to war", "Your ally, the %s, has declared war on the %s and asks you to join. Refusing an offensive war costs nothing but goodwill." % [att.display_name(), def.display_name()], ["Join the war", "Stay out of it"], {"w": w.id, "side": 1, "ally": att.id})
			continue
		if rng.randf() < opinion(aid, att.id) / 100.0 + ally.ruler.ambition * 0.5:
			w.attackers.append(aid)
			log_event("The %s joins the %s in the war." % [ally.display_name(), att.display_name()], "war", [aid, att.id])


# ---------------------------------------------------------------- war

func _process_wars() -> void:
	for w in wars.duplicate():
		if w.ended:
			continue
		_war_turn(w, 1)
		if not w.ended:
			_war_turn(w, -1)
		if not w.ended:
			_check_peace(w)


func _war_turn(w, side: int) -> void:
	var us: Array = w.attackers if side == 1 else w.defenders
	var them: Array = w.defenders if side == 1 else w.attackers
	var our_str := _side_troops(us)
	if our_str < 0.5:
		return
	var ratio: float = our_str / maxf(0.5, _side_troops(them))
	if rng.randf() > clampf(0.25 + 0.35 * ratio, 0.1, 0.9):
		return

	var options: Array = []
	for kid in us:
		if kingdoms[kid].is_player and kingdoms[kid].stance == 1:
			continue
		for rid in kingdoms[kid].regions:
			for nid in regions[rid].neighbors:
				var o: int = regions[nid].owner
				if o >= 0 and o in them:
					options.append([nid, kid])
					if nid == kingdoms[o].capital or regions[nid].culture == kingdoms[kid].culture:
						options.append([nid, kid])
	if options.is_empty():
		return
	var pick = options[rng.randi() % options.size()]
	var target = regions[pick[0]]
	var attacker = kingdoms[pick[1]]
	var defender = kingdoms[target.owner]

	var att_commit: Array = [[attacker, attacker.troops * 0.5]]
	for kid in us:
		if kid != attacker.id:
			att_commit.append([kingdoms[kid], kingdoms[kid].troops * 0.15])
	var def_commit: Array = [[defender, defender.troops * 0.5]]
	for kid in them:
		if kid != defender.id:
			def_commit.append([kingdoms[kid], kingdoms[kid].troops * 0.15])
	var att_force := 0.0
	for c in att_commit:
		att_force += c[1]
	var def_force: float = 0.5 + target.fort * 1.0
	for c in def_commit:
		def_force += c[1]

	var att_power: float = att_force * (0.8 + attacker.ruler.martial * 0.4) * rng.randf_range(0.7, 1.3)
	var def_power: float = def_force * TERRAIN_DEFENSE[target.terrain] * (1.0 + target.fort * 0.15) * (0.8 + defender.ruler.martial * 0.4) * rng.randf_range(0.7, 1.3)
	if defender.is_player and defender.stance == 1:
		def_power *= 1.25
	var att_wins := att_power > def_power
	var lose_frac := rng.randf_range(0.15, 0.3)
	var win_frac := rng.randf_range(0.05, 0.12)
	for c in att_commit:
		c[0].troops = maxf(0.0, c[0].troops - c[1] * (win_frac if att_wins else lose_frac))
		c[0].war_exhaustion += 0.3
	for c in def_commit:
		c[0].troops = maxf(0.0, c[0].troops - c[1] * (lose_frac if att_wins else win_frac))
		c[0].war_exhaustion += 0.3
	target.devastation = minf(1.0, target.devastation + 0.15)
	battles.append({"m": month, "r": target.id, "won": att_wins})

	var size_k: int = int(round((att_force + def_force) * 1000.0))
	var bname: String = "Battle of %s" % target.name
	var loser = defender if att_wins else attacker
	if att_wins:
		log_event("%s: the %s defeats the %s (%d men in the field)." % [bname, attacker.display_name(), defender.display_name(), size_k], "battle", [attacker.id, defender.id])
	else:
		log_event("%s: the %s repels the %s (%d men in the field)." % [bname, defender.display_name(), attacker.display_name(), size_k], "battle", [attacker.id, defender.id])

	if rng.randf() < 0.03:
		log_event("%s falls in the %s!" % [ruler_name(loser), bname], "ruler", [loser.id])
		_succession(loser, "battle")

	if att_wins:
		w.score += side * 3.0
		if rng.randf() < 0.7 - target.fort * 0.15:
			var was_capital: bool = target.id == defender.capital
			transfer_region(target.id, attacker.id)
			target.devastation = minf(1.0, target.devastation + 0.15)
			w.score += side * (8.0 + (20.0 if was_capital else 0.0))
			if was_capital:
				log_event("The capital of the %s, %s, falls to the %s!" % [defender.display_name(), target.name, attacker.display_name()], "war", [attacker.id, defender.id])
			else:
				log_event("The %s captures %s from the %s." % [attacker.display_name(), target.name, defender.display_name()], "war", [attacker.id, defender.id])
	else:
		w.score -= side * 4.0


func _check_peace(w) -> void:
	var dur: int = month - w.start
	var att = kingdoms[w.att_leader]
	var def = kingdoms[w.def_leader]
	if not att.alive:
		_end_war(w, -1)
	elif not def.alive:
		_end_war(w, 1)
	elif w.score >= 50.0 or (_side_troops(w.defenders) < 0.5 and w.score > 15.0 and dur > 6):
		_end_war(w, 1)
	elif w.score <= -40.0 or (_side_troops(w.attackers) < 0.5 and dur > 6):
		_end_war(w, -1)
	elif dur > 24 and rng.randf() < 0.02 * (att.war_exhaustion + def.war_exhaustion) / 10.0:
		_end_war(w, 0)
	elif dur > 120:
		_end_war(w, 0)
	else:
		_maybe_offer_peace(w)
		# Allies may sue for a separate peace.
		for side in [w.attackers, w.defenders]:
			for kid in side.duplicate():
				if kid == w.att_leader or kid == w.def_leader:
					continue
				if kingdoms[kid].war_exhaustion > 12.0 and rng.randf() < 0.05:
					side.erase(kid)
					log_event("The %s makes a separate peace and leaves the %s." % [kname(kid), w.name], "peace", [kid])


func _end_war(w, result: int) -> void:
	w.ended = true
	wars.erase(w)
	var att = kingdoms[w.att_leader]
	var def = kingdoms[w.def_leader]
	for a in w.attackers:
		for d in w.defenders:
			kingdoms[a].truces[d] = month + TRUCE_MONTHS
			kingdoms[d].truces[a] = month + TRUCE_MONTHS
			opinions[_key(a, d)] = -30.0
	if not att.alive or not def.alive:
		return
	if result == 1:
		var pay: float = clampf(def.gold * 0.5, 0.0, 80.0)
		def.gold -= pay
		att.gold += pay
		def.stability -= 1.0
		att.stability = minf(3.0, att.stability + 0.5)
		log_event("Peace: the %s ends in victory for the %s. The %s pays %d gold in tribute." % [w.name, att.display_name(), def.display_name(), int(pay)], "peace", [att.id, def.id])
	elif result == -1:
		var pay2: float = clampf(att.gold * 0.5, 0.0, 80.0)
		att.gold -= pay2
		def.gold += pay2
		att.stability -= 1.0
		def.stability = minf(3.0, def.stability + 0.5)
		log_event("Peace: the %s ends in humiliation for the %s. The %s stands firm." % [w.name, att.display_name(), def.display_name()], "peace", [att.id, def.id])
	else:
		log_event("Peace: the exhausted sides of the %s agree to a truce." % w.name, "peace", [att.id, def.id])


# ---------------------------------------------------------------- territory

func transfer_region(rid: int, new_owner: int) -> void:
	var r = regions[rid]
	var old: int = r.owner
	if old == new_owner:
		return
	if old >= 0:
		kingdoms[old].regions.erase(rid)
	r.owner = new_owner
	kingdoms[new_owner].regions.append(rid)
	map_dirty = true
	if old < 0:
		return
	var ok = kingdoms[old]
	if ok.regions.is_empty():
		_destroy(ok, new_owner)
	elif ok.capital == rid:
		_relocate_capital(ok)


func _relocate_capital(k) -> void:
	var best := -1
	var best_pop := -1.0
	for rid in k.regions:
		if regions[rid].pop > best_pop:
			best_pop = regions[rid].pop
			best = rid
	k.capital = best
	k.stability -= 1.0
	if best >= 0:
		log_event("The court of the %s flees to %s." % [k.display_name(), regions[best].name], "war", [k.id])


func _destroy(k, by: int) -> void:
	k.alive = false
	k.fell = month
	k.troops = 0.0
	for o in kingdoms:
		o.allies.erase(k.id)
		o.trade.erase(k.id)
	log_event("The %s has fallen, conquered by the %s." % [k.display_name(), kname(by)], "fall", [k.id, by])
	if k.id == player:
		k.is_player = false
		player = -1
		decisions.clear()
		_push_decision("fallen", "Your reign is over", "The %s has fallen to the %s. Its banners are torn down and its name passes into the chronicles." % [k.display_name(), kname(by)], ["Watch the world go on", "Rule another realm"], {})


func _update_rank(k, announce: bool) -> void:
	if k.fixed_title:
		return
	var n: int = k.regions.size()
	var new_rank := 0
	if n >= 25:
		new_rank = 3
	elif n >= 8:
		new_rank = 2
	elif n >= 3:
		new_rank = 1
	if new_rank == k.rank and k.title == RANK_TITLES[new_rank]:
		return
	var old_title: String = k.display_name()
	var rose: bool = new_rank > k.rank
	k.rank = new_rank
	k.title = RANK_TITLES[new_rank]
	if announce and rose:
		log_event("The %s has grown mighty and is proclaimed the %s." % [old_title, k.display_name()], "rise", [k.id])


# ---------------------------------------------------------------- rulers & strife

func _rulers() -> void:
	for k in kingdoms:
		if not k.alive:
			continue
		var age: int = k.ruler.age
		var p := 0.0005
		if age > 45:
			p += (age - 45) * 0.0006
		if rng.randf() < p:
			_succession(k, "death")


func _succession(k, cause: String) -> void:
	var old = k.ruler
	var old_name := ruler_name(k)
	if cause == "death":
		log_event("%s of the %s dies at the age of %d." % [old_name, k.display_name(), old.age], "ruler", [k.id])
	if rng.randf() < 0.1:
		var nr = _new_ruler(Names.dynasty(rng), 20, 45)
		k.stability -= 1.5
		_crown(k, nr)
		log_event("The House of %s dies out. After a bitter succession crisis, %s of House %s takes the throne of the %s." % [old.dynasty, ruler_name(k), nr.dynasty, k.display_name()], "ruler", [k.id])
		return
	var heir = _new_ruler(old.dynasty, 1, 40)
	k.stability -= 0.5
	_crown(k, heir)
	if heir.age < 16:
		k.stability -= 0.5
		log_event("The child %s, aged %d, inherits the %s under a regency." % [ruler_name(k), heir.age, k.display_name()], "ruler", [k.id])
	else:
		log_event("%s is crowned ruler of the %s." % [ruler_name(k), k.display_name()], "ruler", [k.id])


func _internal_strife() -> void:
	for k in kingdoms.duplicate():
		if not k.alive or k.stability >= -1.5 or k.regions.size() < 6:
			continue
		if rng.randf() < 0.01 * -k.stability:
			if rng.randf() < 0.5:
				_coup(k)
			else:
				_civil_war(k)


func _coup(k) -> void:
	var old_name := ruler_name(k)
	var old_dyn: String = k.ruler.dynasty
	var nr = _new_ruler(Names.dynasty(rng), 30, 50)
	nr.martial = maxf(nr.martial, 0.6)
	nr.ambition = maxf(nr.ambition, 0.6)
	_crown(k, nr)
	k.stability = 0.5
	k.troops *= 0.85
	log_event("Overthrow! In a palace coup, the general %s seizes the throne of the %s, deposing %s and ending the House of %s." % [nr.first_name, k.display_name(), old_name, old_dyn], "revolt", [k.id])


func _civil_war(k) -> void:
	# The pretender's power base is far from the capital.
	var cap_c: Vector2 = regions[k.capital].center
	var far := -1
	var far_d := -1.0
	for rid in k.regions:
		var d: float = regions[rid].center.distance_to(cap_c)
		if d > far_d:
			far_d = d
			far = rid
	if far < 0 or far == k.capital:
		return
	var want := int(k.regions.size() * 0.4)
	var owned := {}
	for rid in k.regions:
		owned[rid] = true
	var taken: Array = []
	var queue: Array = [far]
	var seen := {far: true}
	while not queue.is_empty() and taken.size() < want:
		var cur = queue.pop_front()
		if cur == k.capital:
			continue
		taken.append(cur)
		for nid in regions[cur].neighbors:
			if owned.has(nid) and not seen.has(nid):
				seen[nid] = true
				queue.append(nid)
	if taken.is_empty():
		return
	var base_name: String = regions[far].name
	var nk = _new_kingdom(base_name, k.culture)
	var share: float = float(taken.size()) / k.regions.size()
	nk.troops = k.troops * share
	k.troops -= nk.troops
	nk.gold = k.gold * share
	k.gold -= nk.gold
	for rid in taken:
		transfer_region(rid, nk.id)
	nk.capital = far
	_update_rank(nk, false)
	k.stability = minf(3.0, k.stability + 1.5)
	log_event("Civil war! %s of House %s claims the crown and leads %d provinces of the %s into rebellion, forming the %s." % [nk.ruler.first_name, nk.ruler.dynasty, taken.size(), k.display_name(), nk.display_name()], "revolt", [k.id, nk.id])
	declare_war(k, nk, "civil war", false)


func _cleanup() -> void:
	for w in wars.duplicate():
		w.attackers = w.attackers.filter(func(i): return kingdoms[i].alive)
		w.defenders = w.defenders.filter(func(i): return kingdoms[i].alive)
		if not kingdoms[w.att_leader].alive:
			_end_war(w, -1)
		elif not kingdoms[w.def_leader].alive:
			_end_war(w, 1)
	battles = battles.filter(func(b): return month - int(b["m"]) <= 3)
	for k in kingdoms:
		if k.alive:
			_update_rank(k, true)


func _yearly() -> void:
	for k in kingdoms:
		if not k.alive:
			continue
		k.ruler.age += 1
		for t in k.truces.keys():
			if int(k.truces[t]) <= month:
				k.truces.erase(t)
		for rid in k.regions:
			var r = regions[rid]
			if r.culture != k.culture and r.unrest < 30.0 and rng.randf() < 0.02:
				r.culture = k.culture


# ---------------------------------------------------------------- the player's realm

func set_player(kid: int) -> void:
	if player >= 0:
		kingdoms[player].is_player = false
	player = kid
	decisions.clear()
	if kid >= 0:
		kingdoms[kid].is_player = true
		log_event("%s takes up the rule of the %s. A new chapter begins." % [ruler_name(kingdoms[kid]), kname(kid)], "rise", [kid])


func war_by_id(wid: int):
	for w in wars:
		if w.id == wid:
			return w
	return null


func _push_decision(kind: String, title: String, text: String, options: Array, data: Dictionary) -> void:
	decisions.append({"id": _next_decision, "kind": kind, "title": title, "text": text, "options": options, "data": data})
	_next_decision += 1


func _has_pending(kind: String, kid: int) -> bool:
	for d in decisions:
		if d["kind"] == kind and int(d["data"].get("k", -1)) == kid:
			return true
	return false


func _maybe_offer_peace(w) -> void:
	if player < 0:
		return
	var player_side := 0
	if w.att_leader == player:
		player_side = 1
	elif w.def_leader == player:
		player_side = -1
	if player_side == 0:
		return
	var foe = kingdoms[w.def_leader if player_side == 1 else w.att_leader]
	var ps: float = w.score * player_side
	if foe.war_exhaustion > 6.0 and ps > 10.0 and rng.randf() < 0.04:
		for d in decisions:
			if d["kind"] == "peace_offer" and int(d["data"]["w"]) == w.id:
				return
		var tribute := int(clampf(foe.gold * 0.5, 10.0, 80.0))
		_push_decision("peace_offer", "Envoys sue for peace", "The %s is weary of the %s and offers peace, with %d gold in tribute." % [foe.display_name(), w.name, tribute], ["Accept their surrender", "Fight on"], {"w": w.id})


## Apply the player's answer to a pending decision.
func resolve_decision(d: Dictionary, choice: int) -> void:
	decisions.erase(d)
	var data: Dictionary = d["data"]
	var p = kingdoms[player] if player >= 0 else null
	match d["kind"]:
		"alliance_offer":
			var o = kingdoms[data["k"]]
			if p == null or not o.alive:
				return
			if choice == 0 and p.allies.size() < 3 and not at_war(p.id, o.id):
				p.allies.append(o.id)
				o.allies.append(p.id)
				add_opinion(p.id, o.id, 10.0)
				log_event("The %s and the %s swear an alliance." % [p.display_name(), o.display_name()], "alliance", [p.id, o.id])
			else:
				add_opinion(p.id, o.id, -10.0)
		"trade_offer":
			var o = kingdoms[data["k"]]
			if p == null or not o.alive:
				return
			if choice == 0 and not o.id in p.trade:
				p.trade.append(o.id)
				o.trade.append(p.id)
				log_event("Merchants of the %s and the %s open a trade route." % [o.display_name(), p.display_name()], "trade", [p.id, o.id])
			elif choice != 0:
				add_opinion(p.id, o.id, -5.0)
		"ally_call":
			var w = war_by_id(int(data["w"]))
			var ally = kingdoms[data["ally"]]
			if p == null or w == null:
				return
			if choice == 0:
				var side: Array = w.defenders if int(data["side"]) == -1 else w.attackers
				var other: Array = w.attackers if int(data["side"]) == -1 else w.defenders
				if not p.id in side and not p.id in other:
					side.append(p.id)
					add_opinion(p.id, ally.id, 15.0)
					log_event("The %s answers the call and joins the %s." % [p.display_name(), w.name], "war", [p.id, ally.id])
			elif int(data["side"]) == -1:
				_break_alliance(p.id, ally.id)
				add_opinion(p.id, ally.id, -40.0)
				p.stability -= 0.5
				log_event("The %s abandons its ally, the %s, in its hour of need." % [p.display_name(), ally.display_name()], "alliance", [p.id, ally.id])
			else:
				add_opinion(p.id, ally.id, -10.0)
		"peace_offer":
			var w = war_by_id(int(data["w"]))
			if w == null or choice != 0:
				return
			_end_war(w, 1 if w.att_leader == player else -1)
		"event":
			_resolve_event(data, choice)


# ---------------------------------------------------------------- court events

func _player_event() -> void:
	var p = kingdoms[player]
	if p.regions.is_empty():
		return
	var r = regions[p.regions[rng.randi() % p.regions.size()]]
	var roll := rng.randi_range(0, 7)
	match roll:
		0:
			_push_decision("event", "The nobles grow restless", "Your great lords demand new privileges in return for their loyalty.", ["Grant them (+1 stability, -40 gold)", "Refuse (-1 stability)"], {"e": "nobles"})
		1:
			_push_decision("event", "Plague in %s" % r.name, "A pestilence has broken out in %s. The physicians beg for coin to quarantine the province." % r.name, ["Pay for a quarantine (-40 gold, few deaths)", "Pray for deliverance (many deaths, unrest)"], {"e": "plague", "r": r.id})
		2:
			_push_decision("event", "A bountiful harvest", "The granaries overflow after the finest harvest in living memory.", ["Sell the surplus (+60 gold)", "Hold a great feast (+0.5 stability, unrest falls)"], {"e": "harvest"})
		3:
			_push_decision("event", "A sellsword captain", "A famous mercenary captain offers his company of 3,000 veterans.", ["Hire them (-70 gold, +3,000 men)", "Send him away"], {"e": "mercs"})
		4:
			_push_decision("event", "A preacher in %s" % r.name, "A fiery preacher in %s rails against your court and the people flock to hear him." % r.name, ["Arrest him (+0.3 stability, unrest rises there)", "Let him preach (-0.5 stability, unrest falls there)"], {"e": "preacher", "r": r.id})
		5:
			_push_decision("event", "The merchant guild", "The merchant guild offers a loan of 150 gold, repaid at 4 gold a month for four years.", ["Take the loan", "Decline"], {"e": "loan"})
		6:
			var raider = null
			for o in _adj.get(p.id, {}).keys():
				if opinion(p.id, o) < 0.0:
					raider = kingdoms[o]
					break
			if raider == null:
				return
			_push_decision("event", "Border raid", "Riders from the %s have burned villages in %s." % [raider.display_name(), r.name], ["Retaliate (lose some men, they respect you more)", "Let it pass (-0.3 stability)"], {"e": "raid", "r": r.id, "k": raider.id})
		_:
			_push_decision("event", "A wandering scholar", "A learned scholar offers to serve at your court, for a price.", ["Fund his works (-50 gold, +1 development in the capital)", "Decline"], {"e": "scholar"})


func _resolve_event(data: Dictionary, choice: int) -> void:
	if player < 0:
		return
	var p = kingdoms[player]
	var r = regions[data["r"]] if data.has("r") else null
	match str(data["e"]):
		"nobles":
			if choice == 0:
				p.stability = minf(3.0, p.stability + 1.0)
				p.gold -= 40.0
			else:
				p.stability -= 1.0
		"plague":
			if choice == 0:
				p.gold -= 40.0
				r.pop *= 0.95
			else:
				r.pop *= 0.8
				r.unrest = minf(100.0, r.unrest + 20.0)
		"harvest":
			if choice == 0:
				p.gold += 60.0
			else:
				p.stability = minf(3.0, p.stability + 0.5)
				for rid in p.regions:
					regions[rid].unrest = maxf(0.0, regions[rid].unrest - 15.0)
		"mercs":
			if choice == 0:
				p.gold -= 70.0
				p.troops += 3.0
		"preacher":
			if choice == 0:
				p.stability = minf(3.0, p.stability + 0.3)
				r.unrest = minf(100.0, r.unrest + 15.0)
			else:
				p.stability -= 0.5
				r.unrest = maxf(0.0, r.unrest - 10.0)
		"loan":
			if choice == 0:
				p.gold += 150.0
				p.loan_months += 48
				p.loan_payment = 4.0
		"raid":
			if choice == 0:
				p.troops = maxf(0.0, p.troops - 0.4)
				add_opinion(p.id, int(data["k"]), -10.0)
				kingdoms[data["k"]].troops = maxf(0.0, kingdoms[data["k"]].troops - 0.6)
			else:
				p.stability -= 0.3
				r.devastation = minf(1.0, r.devastation + 0.2)
		"scholar":
			if choice == 0:
				p.gold -= 50.0
				regions[p.capital].dev = mini(10, regions[p.capital].dev + 1)


# ---------------------------------------------------------------- player actions
# Each returns a short message describing what happened.

const RECRUIT_COST := 3.0


func develop_cost(rid: int) -> float:
	return 40.0 + regions[rid].dev * 20.0


func fort_cost(rid: int) -> float:
	return 80.0 * (regions[rid].fort + 1)


func act_recruit() -> String:
	var p = kingdoms[player]
	var amt: float = minf(1.0, p.manpower)
	if amt < 0.1:
		return "There are no more men to levy. Wait for your reserves to refill."
	if p.gold < amt * RECRUIT_COST:
		return "The treasury cannot pay for more soldiers."
	p.troops += amt
	p.manpower -= amt
	p.gold -= amt * RECRUIT_COST
	return "%d men answer your call to arms." % int(amt * 1000)


func act_disband() -> String:
	var p = kingdoms[player]
	if p.troops < 1.0:
		return "Your army is already too small."
	p.troops -= 1.0
	p.manpower = minf(p.max_manpower, p.manpower + 0.8)
	return "1,000 men return to their fields."


func act_develop(rid: int) -> String:
	var p = kingdoms[player]
	var r = regions[rid]
	var cost := develop_cost(rid)
	if r.dev >= 10:
		return "%s is as developed as it can be." % r.name
	if p.gold < cost:
		return "You need %d gold." % int(cost)
	p.gold -= cost
	r.dev += 1
	return "Markets and mills rise in %s (development %d)." % [r.name, r.dev]


func act_fort(rid: int) -> String:
	var p = kingdoms[player]
	var r = regions[rid]
	var cost := fort_cost(rid)
	if r.fort >= 3:
		return "%s is already a fortress." % r.name
	if p.gold < cost:
		return "You need %d gold." % int(cost)
	p.gold -= cost
	r.fort += 1
	return "New walls rise around %s (fort level %d)." % [r.name, r.fort]


func act_gift(kid: int) -> String:
	var p = kingdoms[player]
	if p.gold < 50.0:
		return "You need 50 gold for a worthy gift."
	p.gold -= 50.0
	kingdoms[kid].gold += 50.0
	add_opinion(player, kid, 15.0)
	return "The %s receives your gift warmly." % kname(kid)


func act_alliance(kid: int) -> String:
	var p = kingdoms[player]
	var o = kingdoms[kid]
	if at_war(player, kid):
		return "You cannot ally with an enemy."
	if o.allies.size() >= 2:
		return "The %s already has as many allies as it wants." % o.display_name()
	if opinion(player, kid) < 20.0:
		return "The %s does not trust you enough (opinion %d, needs 20)." % [o.display_name(), int(opinion(player, kid))]
	p.allies.append(kid)
	o.allies.append(player)
	log_event("The %s and the %s swear an alliance." % [p.display_name(), o.display_name()], "alliance", [player, kid])
	return "The alliance is sworn."


func act_break_alliance(kid: int) -> String:
	_break_alliance(player, kid)
	add_opinion(player, kid, -40.0)
	log_event("The %s renounces its alliance with the %s." % [kname(player), kname(kid)], "alliance", [player, kid])
	return "The alliance is broken."


func act_trade(kid: int) -> String:
	var p = kingdoms[player]
	var o = kingdoms[kid]
	if p.trade.size() >= 4 or o.trade.size() >= 3:
		return "Neither side can support another trade route."
	if opinion(player, kid) < 0.0:
		return "Their merchants refuse to deal with you (opinion %d, needs 0)." % int(opinion(player, kid))
	p.trade.append(kid)
	o.trade.append(player)
	log_event("Merchants of the %s and the %s open a trade route." % [p.display_name(), o.display_name()], "trade", [player, kid])
	return "A trade route opens."


func act_marriage(kid: int) -> String:
	var key := _key(player, kid)
	if marriages.has(key):
		return "Your houses are already joined by marriage."
	if opinion(player, kid) < 30.0 and not kid in kingdoms[player].allies:
		return "They will only consider a marriage with a friend or ally (opinion 30)."
	marriages[key] = month
	add_opinion(player, kid, 25.0)
	log_event("A royal wedding joins House %s and House %s." % [kingdoms[player].ruler.dynasty, kingdoms[kid].ruler.dynasty], "alliance", [player, kid])
	return "The bells ring for a royal wedding."


func act_declare_war(kid: int) -> String:
	var p = kingdoms[player]
	var o = kingdoms[kid]
	if at_war(player, kid):
		return "You are already at war."
	if has_truce(player, kid):
		return "You are bound by a truce until %s." % date_str(int(p.truces[kid]))
	var reason := "conquest"
	if kid in p.allies:
		reason = "betrayal"
	else:
		for rid in o.regions:
			if regions[rid].culture == p.culture:
				reason = "claims"
				break
	declare_war(p, o, reason, true)
	return "The war banners are raised."


func act_peace(w, mode: String) -> String:
	var side := 1 if w.att_leader == player else -1
	var ps: float = w.score * side
	var foe = kingdoms[w.def_leader if side == 1 else w.att_leader]
	match mode:
		"demand":
			if ps < 25.0:
				return "You have not won enough to dictate terms."
			_end_war(w, side)
			return "The %s submits to your terms." % foe.display_name()
		"white":
			if ps < -10.0 or (ps < 5.0 and foe.war_exhaustion < 4.0):
				return "The %s refuses. They believe they are winning." % foe.display_name()
			_end_war(w, 0)
			return "A truce is signed."
		"concede":
			_end_war(w, -side)
			return "You yield to the %s." % foe.display_name()
		"leave":
			var others: Array = w.defenders if player in w.attackers else w.attackers
			for e in others:
				kingdoms[player].truces[e] = month + 24
				kingdoms[e].truces[player] = month + 24
			w.attackers.erase(player)
			w.defenders.erase(player)
			kingdoms[player].stability -= 0.5
			log_event("The %s makes a separate peace and leaves the %s." % [kname(player), w.name], "peace", [player])
			return "You withdraw from the war."
	return ""
