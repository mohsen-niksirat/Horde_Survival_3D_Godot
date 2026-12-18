extends RefCounted
class_name CompanionCatalog
## The flock: every bird companion the player can own (V33A).
##
## One entry = one fighter. `shot` selects the firing pattern in pet.gd, and the
## numbers below are the base values before the companion's level scaling, so
## the differences the player feels are real:
##
##   rapid   — crow:    chips of damage, very short cooldown (sustained DPS)
##   pierce  — raven:   a shadow lance that punches through a line of enemies
##   heavy   — owl:     slow, heavy orb that also slows what it touches
##   bolt    — falcon:  homing dart, fastest projectile, precise single target
##   scatter — eagle:   three-way fan of talons, brutal at close range
##
## `price` is in gems (0 = the starter bird every save owns). Prices are read by
## StoreCatalog, which mirrors each entry as a purchasable non-consumable.

const BIRDS := [
	{
		"id": "crow",
		"name": "Crow",
		"fa_name": "کلاغ",
		"desc": "Quick, cheap pecks. Never stops firing.",
		"fa_desc": "نوک‌های سریع و ارزان. هیچ‌وقت شلیک را متوقف نمی‌کند.",
		"shot": "rapid",
		"damage": 6.0,
		"cooldown": 0.85,
		"speed": 24.0,
		"count": 1,
		"pierce": 0,
		"homing": false,
		"status": "",
		"status_time": 0.0,
		"leash": 8.0,
		"range": 13.0,
		"move_speed": 15.0,
		"roam_speed": 8.5,
		"height": 1.5,
		"size": 0.7,
		"yaw": 0.0,
		"pitch": -18.0,
		"model": "res://assets/models/companions/crow.glb",
		"tint": Color(0.36, 0.39, 0.46),
		"price": 0,
	},
	{
		"id": "raven",
		"name": "Raven",
		"fa_name": "غراب",
		"desc": "Shadow lance — pierces a whole line of enemies.",
		"fa_desc": "نیزهٔ سایه — یک خط کامل از دشمنان را سوراخ می‌کند.",
		"shot": "pierce",
		"damage": 13.0,
		"cooldown": 1.5,
		"speed": 30.0,
		"count": 1,
		"pierce": 3,
		"homing": false,
		"status": "",
		"status_time": 0.0,
		"leash": 9.5,
		"range": 15.0,
		"move_speed": 15.0,
		"roam_speed": 8.0,
		"height": 1.6,
		"size": 0.85,
		"model": "res://assets/models/companions/raven.glb",
		"tint": Color(0.24, 0.22, 0.34),
		"price": 350,
	},
	{
		"id": "owl",
		"name": "Owl",
		"fa_name": "جغد",
		"desc": "Heavy dusk orb. Slows whatever it hits.",
		"fa_desc": "گوی سنگین گرگ‌ومیش. هر چه را بزند کند می‌کند.",
		"shot": "heavy",
		"damage": 26.0,
		"cooldown": 2.6,
		"speed": 12.0,
		"count": 1,
		"pierce": 1,
		"homing": true,
		"status": "slow",
		"status_time": 2.5,
		"leash": 8.5,
		"range": 13.0,
		"move_speed": 11.0,
		"roam_speed": 6.0,
		"height": 1.8,
		"size": 0.95,
		"model": "res://assets/models/companions/owl.glb",
		"tint": Color(0.62, 0.52, 0.38),
		"price": 600,
	},
	{
		"id": "falcon",
		"name": "Falcon",
		"fa_name": "شاهین",
		"desc": "Homing dart at the fastest speed in the flock.",
		"fa_desc": "دارت هدف‌گیر با سریع‌ترین سرعت گله.",
		"shot": "bolt",
		"damage": 17.0,
		"cooldown": 1.2,
		"speed": 34.0,
		"count": 1,
		"pierce": 1,
		"homing": true,
		"status": "",
		"status_time": 0.0,
		"leash": 11.0,
		"range": 17.0,
		"move_speed": 19.0,
		"roam_speed": 10.0,
		"height": 2.0,
		"size": 1.05,
		"yaw": 0.0,
		"pitch": 0.0,
		"model": "res://assets/models/companions/falcon.glb",
		"tint": Color(0.72, 0.60, 0.46),
		"price": 900,
	},
	{
		"id": "eagle",
		"name": "Eagle",
		"fa_name": "عقاب",
		"desc": "Three-way talon fan. Wrecks anything that gets close.",
		"fa_desc": "سه‌گانهٔ چنگال. هر چه نزدیک شود را داغان می‌کند.",
		"shot": "scatter",
		"damage": 14.0,
		"cooldown": 2.2,
		"speed": 26.0,
		"count": 3,
		"pierce": 1,
		"homing": false,
		"status": "",
		"status_time": 0.0,
		"leash": 10.0,
		"range": 16.0,
		"move_speed": 17.0,
		"roam_speed": 9.0,
		"height": 2.1,
		"size": 1.35,
		"model": "res://assets/models/companions/eagle.glb",
		"tint": Color(0.52, 0.38, 0.25),
		"price": 1400,
	},
]

## The bird every save starts with (free, always owned).
const STARTER := "crow"

static func all() -> Array:
	return BIRDS

static func ids() -> Array:
	var out: Array = []
	for b in BIRDS:
		out.append(str(b["id"]))
	return out

## Look up a bird, or an empty dictionary when the id is unknown.
static func get_bird(bird_id: String) -> Dictionary:
	for b in BIRDS:
		if str(b["id"]) == bird_id:
			return b
	return {}

static func has_bird(bird_id: String) -> bool:
	return not get_bird(bird_id).is_empty()

## Localized display name, falling back to the English one.
## Static funcs cannot reach autoloads, so the locale comes from
## TranslationServer (which Localization drives) instead of the singleton.
static func display_name(bird_id: String) -> String:
	var b := get_bird(bird_id)
	if b.is_empty():
		return bird_id
	var fa := TranslationServer.get_locale().begins_with("fa")
	var name := str(b.get("fa_name", "")) if fa else str(b["name"])
	return name if name != "" else str(b["name"])

## Localized one-line pitch.
static func description(bird_id: String) -> String:
	var b := get_bird(bird_id)
	if b.is_empty():
		return ""
	var fa := TranslationServer.get_locale().begins_with("fa")
	var text := str(b.get("fa_desc", "")) if fa else str(b["desc"])
	return text if text != "" else str(b["desc"])

## Human-readable shot pattern for the shop card.
static func shot_label(shot: String) -> String:
	match shot:
		"rapid": return "RAPID"
		"pierce": return "PIERCE"
		"heavy": return "HEAVY"
		"bolt": return "BOLT"
		"scatter": return "SCATTER"
		_: return shot.to_upper()

## DPS estimate shown on the shop card (damage × count ÷ cooldown).
static func dps(bird: Dictionary) -> float:
	var cd := maxf(float(bird.get("cooldown", 1.0)), 0.05)
	return float(bird.get("damage", 0.0)) * float(bird.get("count", 1)) / cd

## Cheapest bird the player does not own yet, used for the shop's "next" hint.
static func cheapest_unowned(owned: Array) -> Dictionary:
	var best: Dictionary = {}
	for b in BIRDS:
		if owned.has(str(b["id"])):
			continue
		if best.is_empty() or float(b["price"]) < float(best["price"]):
			best = b
	return best
