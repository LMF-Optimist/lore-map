extends RefCounted
## The map and the simulation. Nothing in here touches the screen.

const W := 160
const H := 100
const EMPTY := 0
const WATER := 0
const PLAINS := 1
const HILLS := 2
const MOUNTAINS := 3
const TERRAIN_COST := [0.0, 1.0, 2.0, 4.0]
const START_NAMES := ["Veska", "Orun", "Calder", "Ithil"]

var rng := RandomNumberGenerator.new()
var terrain := PackedByteArray()
var tile_owner := PackedByteArray()  # 0 = unclaimed, otherwise a nation id
var nations: Array = [null]          # index = nation id
var attacks: Array = []
var events: Array = []               # every change to the world is recorded here
var year := 1
var tick := 0


func _init(world_seed: int) -> void:
	rng.seed = world_seed
	terrain.resize(W * H)
	tile_owner.resize(W * H)
	_make_terrain(world_seed)
	_place_nations()


# ---------- setup ----------

func _make_terrain(world_seed: int) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = world_seed
	noise.frequency = 0.025
	for i in W * H:
		var x := i % W
		var y := i / W
		var height := noise.get_noise_2d(x, y)
		if height < -0.12:
			terrain[i] = WATER
		elif height < 0.22:
			terrain[i] = PLAINS
		elif height < 0.38:
			terrain[i] = HILLS
		else:
			terrain[i] = MOUNTAINS


func _largest_landmass() -> Array:
	var seen := {}
	var best: Array = []
	for start in W * H:
		if terrain[start] == WATER or seen.has(start):
			continue
		var group: Array = [start]
		seen[start] = true
		var head := 0
		while head < group.size():
			for n in neighbours(group[head]):
				if terrain[n] != WATER and not seen.has(n):
					seen[n] = true
					group.append(n)
			head += 1
		if group.size() > best.size():
			best = group
	return best


func _place_nations() -> void:
	var land := _largest_landmass()
	var spawns: Array = []
	for id in range(1, START_NAMES.size() + 1):
		# Try random spots and keep the one furthest from the other nations.
		var best_tile: int = land[0]
		var best_distance := -1.0
		for attempt in 200:
			var tile: int = land[rng.randi_range(0, land.size() - 1)]
			var nearest := 100000.0
			for other in spawns:
				nearest = minf(nearest, _position(tile).distance_to(_position(other)))
			if nearest > best_distance:
				best_distance = nearest
				best_tile = tile
		spawns.append(best_tile)
		nations.append({"name": START_NAMES[id - 1], "troops": 200.0, "tiles": 0})
		for i in land:
			if tile_owner[i] == EMPTY and _position(i).distance_to(_position(best_tile)) <= 3.5:
				_claim(i, id)
		record("founded", id, 0, 0, region_name(_position(best_tile)))


# ---------- helpers ----------

func _position(i: int) -> Vector2:
	return Vector2(i % W, i / W)


func neighbours(i: int) -> Array:
	var result: Array = []
	if i % W > 0:
		result.append(i - 1)
	if i % W < W - 1:
		result.append(i + 1)
	if i >= W:
		result.append(i - W)
	if i < W * (H - 1):
		result.append(i + W)
	return result


func is_alive(id: int) -> bool:
	return nations[id].tiles > 0


func share_border(a: int, b: int) -> bool:
	for i in W * H:
		if tile_owner[i] != a:
			continue
		for n in neighbours(i):
			if tile_owner[n] == b and terrain[n] != WATER:
				return true
	return false


func region_name(p: Vector2) -> String:
	var ns := "north" if p.y < H / 3.0 else ("south" if p.y > H * 2.0 / 3.0 else "")
	var ew := "west" if p.x < W / 3.0 else ("east" if p.x > W * 2.0 / 3.0 else "")
	if ns == "" and ew == "":
		return "the heartlands"
	if ns == "" or ew == "":
		return "the " + ns + ew
	return "the " + ns + "-" + ew


func _claim(i: int, id: int) -> void:
	var old := tile_owner[i]
	if old != EMPTY:
		nations[old].tiles -= 1
	tile_owner[i] = id
	nations[id].tiles += 1


func record(type: String, actor: int, target: int, tiles: int, where: String) -> void:
	events.append({"year": year, "type": type, "actor": actor,
		"target": target, "tiles": tiles, "where": where})


## Turns a record into a sentence. Names are looked up now, so renaming
## a nation also updates its past.
func describe(e: Dictionary) -> String:
	var who: String = nations[e.actor].name
	var whom: String = nations[e.target].name if e.target != EMPTY else ""
	match e.type:
		"founded":
			return "%s was founded in %s." % [who, e.where]
		"expand":
			return "%s settled %d lands in %s." % [who, e.tiles, e.where]
		"attack":
			return "%s took %d lands from %s in %s." % [who, e.tiles, whom, e.where]
		"repelled":
			return "%s marched on %s but gained nothing." % [who, whom]
		"stalled":
			return "%s sought new lands but found none." % who
		"fell":
			return "%s was destroyed by %s." % [whom, who]
	return ""


# ---------- rounds ----------

## cards: Array of {"nation": id, "type": "expand" or "attack", "target": id}
func start_resolution(cards: Array) -> void:
	attacks.clear()
	tick = 0
	for card in cards:
		var nation: Dictionary = nations[card.nation]
		var troops: float = nation.troops * 0.4
		nation.troops -= troops
		_add_attack(card.nation, card.target, troops)
	_cancel_opposing_attacks()
	for attack in attacks:
		for i in W * H:
			if tile_owner[i] == attack.actor:
				_queue_neighbours(attack, i)


func _add_attack(actor: int, target: int, troops: float) -> void:
	for attack in attacks:
		if attack.actor == actor and attack.target == target:
			attack.troops += troops
			return
	attacks.append({"actor": actor, "target": target, "troops": troops,
		"heap": [], "queued": {}, "taken": 0, "sum": Vector2.ZERO, "done": false})


func _cancel_opposing_attacks() -> void:
	for a in attacks:
		for b in attacks:
			if a.target == b.actor and b.target == a.actor:
				var clash := minf(a.troops, b.troops)
				a.troops -= clash
				b.troops -= clash


## Advances time by one step. Returns false once every attack has finished.
func step() -> bool:
	tick += 1
	var active := false
	for attack in attacks:
		if attack.done:
			continue
		var quota := maxi(2, int(attack.heap.size() * 0.15))
		while quota > 0 and not attack.done:
			if attack.heap.is_empty() or not is_alive(attack.actor):
				_finish(attack)
			elif _take_next_tile(attack):
				quota -= 1
		if not attack.done:
			active = true
	return active


func _take_next_tile(attack: Dictionary) -> bool:
	var i: int = _heap_pop(attack.heap)[1]
	attack.queued.erase(i)
	if tile_owner[i] != attack.target or not _touches(i, attack.actor):
		return false

	var cost: float = TERRAIN_COST[terrain[i]]
	var defender_loss := 0.0
	if attack.target != EMPTY:
		var defender: Dictionary = nations[attack.target]
		defender_loss = defender.troops / maxf(1.0, defender.tiles)
		cost *= 1.0 + defender_loss
	if attack.troops < cost:
		_finish(attack)
		return false

	attack.troops -= cost
	if attack.target != EMPTY:
		nations[attack.target].troops -= defender_loss
	_claim(i, attack.actor)
	attack.taken += 1
	attack.sum += _position(i)
	if attack.target != EMPTY and not is_alive(attack.target):
		record("fell", attack.actor, attack.target, 0, "")
	_queue_neighbours(attack, i)
	return true


func _touches(i: int, id: int) -> bool:
	for n in neighbours(i):
		if tile_owner[n] == id:
			return true
	return false


func _queue_neighbours(attack: Dictionary, from: int) -> void:
	for n in neighbours(from):
		if terrain[n] == WATER or tile_owner[n] != attack.target or attack.queued.has(n):
			continue
		var owned := 0
		for m in neighbours(n):
			if tile_owner[m] == attack.actor:
				owned += 1
		# Lowest goes first: rough ground waits, gaps fill before spikes grow.
		var priority: float = tick + TERRAIN_COST[terrain[n]] * (rng.randf_range(1.0, 1.5) - 0.2 * owned) * 4.0
		attack.queued[n] = true
		_heap_push(attack.heap, [priority, n])


func _finish(attack: Dictionary) -> void:
	attack.done = true
	nations[attack.actor].troops += attack.troops  # survivors go home
	if attack.taken > 0:
		var type := "expand" if attack.target == EMPTY else "attack"
		record(type, attack.actor, attack.target, attack.taken, region_name(attack.sum / attack.taken))
	elif not is_alive(attack.actor):
		pass  # destroyed before it could act
	elif attack.target == EMPTY:
		record("stalled", attack.actor, 0, 0, "")
	else:
		record("repelled", attack.actor, attack.target, 0, "")


func end_year() -> void:
	year += 1
	for id in range(1, nations.size()):
		var nation: Dictionary = nations[id]
		if is_alive(id):
			var cap: float = 200.0 + nation.tiles * 3.0
			nation.troops = minf(cap, nation.troops + 30.0 + nation.tiles * 0.4)


# ---------- binary heap (smallest priority first) ----------

func _heap_push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var parent := (i - 1) / 2
		if heap[parent][0] <= item[0]:
			break
		heap[i] = heap[parent]
		i = parent
	heap[i] = item


func _heap_pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	var i := 0
	while true:
		var child := i * 2 + 1
		if child >= heap.size():
			break
		if child + 1 < heap.size() and heap[child + 1][0] < heap[child][0]:
			child += 1
		if last[0] <= heap[child][0]:
			break
		heap[i] = heap[child]
		i = child
	heap[i] = last
	return top
