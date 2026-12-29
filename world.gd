extends RefCounted
## The map and the simulation. Nothing in here touches the screen.

const Traits := preload("res://traits.gd")

const W := 160 * 2
const H := 100 * 2
const EMPTY := 0
const WATER := 0
const PLAINS := 1
const HILLS := 2
const MOUNTAINS := 3
const TERRAINCOST := [1.0, 1.0, 2.0, 4.0]
const STARTTROOPS := 200.0
const FORTRADIUS := 8.0
const SEARANGE := 60
const LANDINGSITES := 10

var setup: Array = []  # one {"name", "colour", "troops"} per nation
var rng := RandomNumberGenerator.new()
var terrain := PackedByteArray()
var tileOwner := PackedByteArray()   # 0 = unclaimed, otherwise a nation id
var nations: Array = [null]          # index = nation id
var attacks: Array = []
var events: Array = []               # every change to the world is recorded here
var buildings := {}  # tile -> kind
var year := 0
var timePeriod := 5
var tick := 0


func _init(worldSeed: int, heightMap: Image = null, nationSetup: Array = []) -> void:
	setup = nationSetup
	rng.seed = worldSeed
	terrain.resize(W * H)
	tileOwner.resize(W * H)
	if heightMap == null:
		MakeTerrain(worldSeed)
	else:
		MakeTerrainFromImage(heightMap)


# ---------- setup ----------

func MakeTerrain(worldSeed: int) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = worldSeed
	noise.frequency = 10.0 / W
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


func MakeTerrainFromImage(source: Image) -> void:
	var picture: Image = source.duplicate()
	picture.resize(W, H, Image.INTERPOLATE_NEAREST)
	for i in W * H:
		var shade := picture.get_pixel(i % W, i / W).get_luminance()
		if shade > 0.75 or picture.get_pixel(i % W, i / W).a < 0.5:
			terrain[i] = WATER
		elif shade > 0.4:
			terrain[i] = PLAINS
		elif shade > 0.2:
			terrain[i] = HILLS
		else:
			terrain[i] = MOUNTAINS


func FoundNation(tile: int) -> bool:
	var id := nations.size()
	if id > setup.size() or tileOwner[tile] != EMPTY:
		return false
	var chosen: Dictionary = setup[id - 1]
	var aquatic: bool = Traits.TRAITS[chosen.traitId].get("aquatic", false)
	if (terrain[tile] == WATER) != aquatic:
		return false
	nations.append({"name": chosen.name, "colour": chosen.colour, "traitId": chosen.traitId,
		"tiles": 0, "troops": chosen.troops})
	for i in W * H:
		if tileOwner[i] == EMPTY and CanEnter(id, i) and Position(i).distance_to(Position(tile)) < 3.5:
			Claim(i, id)
	Record("founded", id, EMPTY, 0, RegionName(Position(tile)))
	return true


func Build(actor: int, tile: int, kind: String) -> void:
	if buildings.has(tile) or tileOwner[tile] != actor:
		return
	buildings[tile] = kind
	Record("built", actor, EMPTY, 0, "%s in %s" % [kind, RegionName(Position(tile))])


func CountBuildings(id: int, kind: String) -> int:
	var count := 0
	for tile in buildings:
		if buildings[tile] == kind and tileOwner[tile] == id:
			count += 1
	return count


func IsFortified(id: int, at: int) -> bool:
	for tile in buildings:
		if buildings[tile] == "fort" and tileOwner[tile] == id and Position(tile).distance_to(Position(at)) <= FORTRADIUS:
			return true
	return false


func IsCoast(tile: int) -> bool:
	if terrain[tile] == WATER:
		return false
	for n in Neighbours(tile):
		if terrain[n] == WATER:
			return true
	return false


## Coasts owned by target that can be reached by water from id's ports.
func SeaLandings(id: int, target: int) -> Array:
	var found: Array = []
	if TraitValue(id, "aquatic", false):
		return found
	var frontier: Array = []
	var seen := {}
	for tile in buildings:
		if buildings[tile] == "port" and tileOwner[tile] == id:
			frontier.append(tile)
			seen[tile] = true
	for distance in SEARANGE:
		var nextFrontier: Array = []
		for tile in frontier:
			for n in Neighbours(tile):
				if seen.has(n):
					continue
				seen[n] = true
				if terrain[n] == WATER:
					nextFrontier.append(n)
				elif tileOwner[n] == target and terrain[tile] == WATER:
					found.append(n)
					if found.size() >= LANDINGSITES:
						return found
		frontier = nextFrontier
	return found


# ---------- helpers ----------

func Position(i: int) -> Vector2:
	return Vector2(i % W, i / W)


func CanEnter(id: int, tile: int) -> bool:
	return (terrain[tile] == WATER) == TraitValue(id, "aquatic", false)


func Neighbours(i: int) -> Array:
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


func IsAlive(id: int) -> bool:
	return nations[id].tiles > 0


func ShareBorder(a: int, b: int) -> bool:
	for i in W * H:
		if tileOwner[i] != a:
			continue
		for n in Neighbours(i):
			if tileOwner[n] == b and CanEnter(a, n):
				return true
	return not SeaLandings(a, b).is_empty()


func RegionName(p: Vector2) -> String:
	var ns := "north" if p.y < H / 3.0 else ("south" if p.y > H * 2.0 / 3.0 else "")
	var ew := "west" if p.x < W / 3.0 else ("east" if p.x > W * 2.0 / 3.0 else "")
	if ns == "" and ew == "":
		return "the heartlands"
	if ns == "" or ew == "":
		return "the " + ns + ew
	return "the " + ns + "-" + ew


func Claim(i: int, id: int) -> void:
	var old := tileOwner[i]
	if old != EMPTY:
		nations[old].tiles -= 1
	tileOwner[i] = id
	nations[id].tiles += 1


func Record(type: String, actor: int, target: int, tiles: int, where: String) -> void:
	events.append({"year": year, "type": type, "actor": actor,
		"target": target, "tiles": tiles, "where": where})


## Turns a Record into a sentence. Names are looked up now, so renaming
## a nation also updates its past.
func Describe(e: Dictionary) -> String:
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
		"built":
			return "%s built a %s." % [who, e.where]
	return ""


func TraitValue(id: int, key: String, fallback: Variant) -> Variant:
	return Traits.TRAITS[nations[id].traitId].get(key, fallback)


func TerrainCost(id: int, tile: int) -> float:
	var costs: Array = TraitValue(id, "terrain", TERRAINCOST)
	return costs[terrain[tile]]


# ---------- rounds ----------

## cards: Array of {"nation": id, "type": "expand" or "attack", "target": id}
func StartResolution(cards: Array) -> void:
	year += timePeriod
	attacks.clear()
	tick = 0
	for play in cards:
		play.card.Resolve(self, play.nation, play.target)
	CancelOpposingAttacks()
	for attack in attacks:
		for i in W * H:
			if tileOwner[i] == attack.actor:
				QueueNeighbours(attack, i)
		for tile in SeaLandings(attack.actor, attack.target):
			attack.landings[tile] = true
			if not attack.queued.has(tile):
				attack.queued[tile] = true
				HeapPush(attack.heap, [rng.randf_range(4.0, 12.0), tile])


func SendTroops(actor: int, target: int, share: float) -> void:
	var troops: float = nations[actor].troops * share
	nations[actor].troops -= troops
	AddAttack(actor, target, troops)


func AddAttack(actor: int, target: int, troops: float) -> void:
	for attack in attacks:
		if attack.actor == actor and attack.target == target:
			attack.troops += troops
			return
	attacks.append({"actor": actor, "target": target, "troops": troops,
		"heap": [], "queued": {}, "taken": 0, "sum": Vector2.ZERO, "done": false,"landings": {},})


func CancelOpposingAttacks() -> void:
	for a in attacks:
		for b in attacks:
			if a.target == b.actor and b.target == a.actor:
				var clash := minf(a.troops, b.troops)
				a.troops -= clash
				b.troops -= clash


## Advances time by one Step. Returns false once every attack has finished.
func Step() -> bool:
	tick += 1
	var active := false
	for attack in attacks:
		if attack.done:
			continue
		var quota := maxi(2, int(attack.heap.size() * 0.15))
		while quota > 0 and not attack.done:
			if attack.heap.is_empty() or not IsAlive(attack.actor):
				Finish(attack)
			elif TakeNextTile(attack):
				quota -= 1
		if not attack.done:
			active = true
	return active


func TakeNextTile(attack: Dictionary) -> bool:
	var i: int = HeapPop(attack.heap)[1]
	attack.queued.erase(i)
	var byLand := Touches(i, attack.actor)

	if tileOwner[i] != attack.target or not (byLand or attack.landings.has(i)):
		return false

	var cost := TerrainCost(attack.actor, i)
	var defenderLoss := 0.0
	if attack.target == EMPTY:
		cost *= TraitValue(attack.actor, "expandCost", 1.0)
	else:
		var defender: Dictionary = nations[attack.target]
		defenderLoss = defender.troops / maxf(1.0, defender.tiles)
		cost *= 1.0 + defenderLoss
		cost *= TraitValue(attack.actor, "attackCost", 1.0)
		cost *= TraitValue(attack.target, "defence", 1.0)
	
	if not byLand:
		cost *= 2.0
	if attack.target != EMPTY and IsFortified(attack.target, i):
		cost *= 2.0

	if attack.troops < cost:
		Finish(attack)
		return false

	attack.troops -= cost
	if attack.target != EMPTY:
		nations[attack.target].troops -= defenderLoss
	Claim(i, attack.actor)
	attack.taken += 1
	attack.sum += Position(i)
	if attack.target != EMPTY and not IsAlive(attack.target):
		Record("fell", attack.actor, attack.target, 0, "")
	QueueNeighbours(attack, i)
	return true


func Touches(i: int, id: int) -> bool:
	for n in Neighbours(i):
		if tileOwner[n] == id:
			return true
	return false


func QueueNeighbours(attack: Dictionary, from: int) -> void:
	for n in Neighbours(from):
		if not CanEnter(attack.actor, n) or tileOwner[n] != attack.target or attack.queued.has(n):
			continue
		var owned := 0
		for m in Neighbours(n):
			if tileOwner[m] == attack.actor:
				owned += 1
		# Lowest goes first: rough ground waits, gaps fill before spikes grow.
		var priority: float = tick + TerrainCost(attack.actor, n) * (rng.randf_range(1.0, 1.5) - 0.2 * owned) * 4.0
		attack.queued[n] = true
		HeapPush(attack.heap, [priority, n])


func Finish(attack: Dictionary) -> void:
	attack.done = true
	nations[attack.actor].troops += attack.troops  # survivors go home
	if attack.taken > 0:
		var type := "expand" if attack.target == EMPTY else "attack"
		Record(type, attack.actor, attack.target, attack.taken, RegionName(attack.sum / attack.taken))
	elif not IsAlive(attack.actor):
		pass  # destroyed before it could act
	elif attack.target == EMPTY:
		Record("stalled", attack.actor, 0, 0, "")
	else:
		Record("repelled", attack.actor, attack.target, 0, "")


func EndPeriod() -> void:
	for id in range(1, nations.size()):
		var nation: Dictionary = nations[id]
		if IsAlive(id):
			var cap: float = 200.0 + nation.tiles * 3.0 + CountBuildings(id, "barracks") * 150.0
			var growth: float = 30.0 + nation.tiles * 0.4 + CountBuildings(id, "farm") * 15.0
			nation.troops = minf(cap, nation.troops + growth * TraitValue(id, "growth", 1.0))


# ---------- binary heap (smallest priority first) ----------

func HeapPush(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var parent := (i - 1) / 2
		if heap[parent][0] <= item[0]:
			break
		heap[i] = heap[parent]
		i = parent
	heap[i] = item


func HeapPop(heap: Array) -> Array:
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
