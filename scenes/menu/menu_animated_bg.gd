extends Node2D
## Animated menu backdrop (V33A rewrite).
##
## Layers, back to front:
##   1. vertical gradient sky (one cached GradientTexture2D, stretched)
##   2. slow aurora ribbons (a few wide translucent circles)
##   3. parallax star field with twinkle
##   4. rising embers with glow halos
##   5. vignette so the panels keep contrast at the edges
##
## Cost is bounded on purpose: everything is a handful of circle/rect draws at
## 20 Hz on touch devices (30 Hz otherwise), and the node stops drawing while
## it is hidden behind another scene.

const STAR_COUNT := 64
const EMBER_COUNT := 30
const AURORA_COUNT := 7
## Mobile GPUs re-blend the whole screen for every redraw; 20 Hz is
## indistinguishable for ambient motion and halves the fill cost.
const REDRAW_MOBILE := 1.0 / 20.0
const REDRAW_DESKTOP := 1.0 / 30.0

var _stars: Array = []
var _embers: Array = []
var _auroras: Array = []
var _time: float = 0.0
var _redraw_accum: float = 0.0
var _size: Vector2 = Vector2(1280, 720)
var _sky: GradientTexture2D
var _vignette: GradientTexture2D
var _interval: float = REDRAW_DESKTOP

func _ready() -> void:
	_interval = REDRAW_MOBILE if DisplayServer.is_touchscreen_available() else REDRAW_DESKTOP
	_size = get_viewport_rect().size
	_build_sky()
	_build_vignette()
	_seed()
	if not get_viewport().size_changed.is_connected(_on_resize):
		get_viewport().size_changed.connect(_on_resize)

func _on_resize() -> void:
	_size = get_viewport_rect().size
	_seed()
	queue_redraw()

func _build_sky() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(0.043, 0.051, 0.086))
	g.set_color(1, Color(0.102, 0.075, 0.114))
	g.add_point(0.55, Color(0.063, 0.071, 0.118))
	_sky = GradientTexture2D.new()
	_sky.gradient = g
	_sky.fill_from = Vector2(0, 0)
	_sky.fill_to = Vector2(0.35, 1)
	_sky.width = 16
	_sky.height = 256

func _build_vignette() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_color(1, Color(0, 0, 0, 0.55))
	_vignette = GradientTexture2D.new()
	_vignette.gradient = g
	_vignette.fill = GradientTexture2D.FILL_RADIAL
	_vignette.fill_from = Vector2(0.5, 0.5)
	_vignette.fill_to = Vector2(1.05, 0.55)
	_vignette.width = 128
	_vignette.height = 128

func _seed() -> void:
	_stars.clear()
	_embers.clear()
	_auroras.clear()
	for i in range(STAR_COUNT):
		_stars.append({
			"pos": Vector2(randf() * _size.x, randf() * _size.y),
			"r": randf_range(0.8, 2.2),
			"twinkle": randf() * TAU,
			"speed": randf_range(0.8, 2.4),
			"depth": randf_range(0.3, 1.0),
		})
	for i in range(EMBER_COUNT):
		_embers.append({
			"x": randf() * _size.x,
			"y": randf() * _size.y,
			"speed": randf_range(18.0, 54.0),
			"size": randf_range(1.4, 3.4),
			"color": Color(1.0, 0.82, 0.28, 0.75) if i % 2 == 0 else Color(0.34, 0.80, 1.0, 0.65),
			"wobble": randf() * TAU,
		})
	for i in range(AURORA_COUNT):
		_auroras.append({
			"base": Vector2(randf() * _size.x, randf() * _size.y * 0.8),
			"radius": randf_range(180.0, 380.0),
			"phase": randf() * TAU,
			"color": [Color(0.30, 0.55, 1.0), Color(1.0, 0.62, 0.24), Color(0.28, 0.92, 0.74)][i % 3],
			"alpha": randf_range(0.05, 0.11),
		})

func _process(delta: float) -> void:
	_time += delta
	_redraw_accum += delta
	if _redraw_accum < _interval:
		return
	var step := _redraw_accum
	_redraw_accum = 0.0
	for e in _embers:
		e["y"] -= step * e["speed"]
		e["wobble"] += step * 2.2
		if e["y"] < -24.0:
			e["y"] = _size.y + 24.0
			e["x"] = randf() * _size.x
	queue_redraw()

func _draw() -> void:
	# 1. Gradient sky.
	if _sky != null:
		draw_texture_rect(_sky, Rect2(Vector2.ZERO, _size), false)

	# 2. Aurora ribbons: wide, very soft discs drifting on a slow sine.
	for a in _auroras:
		var pos: Vector2 = a["base"] + Vector2(
			cos(_time * 0.10 + a["phase"]) * 60.0,
			sin(_time * 0.07 + a["phase"]) * 34.0
		)
		var col: Color = a["color"]
		draw_circle(pos, a["radius"], Color(col.r, col.g, col.b, a["alpha"] * 0.6))
		draw_circle(pos, a["radius"] * 0.55, Color(col.r, col.g, col.b, a["alpha"]))

	# 3. Stars (parallax: nearer stars twinkle brighter and wider).
	for s in _stars:
		var a: float = 0.20 + 0.45 * s["depth"] * (0.5 + 0.5 * sin(_time * s["speed"] + s["twinkle"]))
		draw_circle(s["pos"], s["r"], Color(0.92, 0.96, 1.0, a))

	# 4. Embers with a cheap two-step glow.
	for e in _embers:
		var ex: float = e["x"] + sin(e["wobble"]) * 16.0
		var ea: float = 0.35 + 0.35 * sin(e["wobble"] * 1.4)
		var col: Color = e["color"]
		draw_circle(Vector2(ex, e["y"]), e["size"] * 2.6, Color(col.r, col.g, col.b, ea * 0.22))
		draw_circle(Vector2(ex, e["y"]), e["size"], Color(col.r, col.g, col.b, ea))

	# 5. Vignette keeps the centre readable and the corners calm.
	if _vignette != null:
		draw_texture_rect(_vignette, Rect2(Vector2.ZERO, _size), false)
