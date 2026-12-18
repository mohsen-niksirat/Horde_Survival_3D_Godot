class_name UIKit
extends RefCounted
## Single source of truth for the 2D look and feel (V33A UI rewrite).
##
## Every menu sheet, overlay and HUD element builds its styles here instead of
## hard-coding colors, so the whole game reads as one product and a palette
## change touches one file. Values are tuned for a phone held in landscape:
## 48 px minimum touch height, 16 px body text, 14–18 px radii, and glass
## panels dark enough that white text keeps contrast over the animated
## background.

# ------------------------------------------------------------------ palette
const INK := Color(0.055, 0.063, 0.098, 1.0)
const INK_SOFT := Color(0.086, 0.098, 0.145, 1.0)
const GLASS := Color(0.098, 0.114, 0.169, 0.90)
const GLASS_HOVER := Color(0.153, 0.180, 0.259, 0.96)
const GLASS_PRESS := Color(0.071, 0.082, 0.125, 0.98)
const LINE := Color(0.290, 0.365, 0.522, 0.65)
const LINE_HOT := Color(0.451, 0.765, 1.0, 0.95)
const GOLD := Color(1.0, 0.788, 0.263, 1.0)
const GOLD_DEEP := Color(0.851, 0.588, 0.098, 1.0)
const CYAN := Color(0.435, 0.847, 1.0, 1.0)
const MINT := Color(0.549, 0.949, 0.769, 1.0)
const DANGER := Color(1.0, 0.412, 0.412, 1.0)
const TEXT := Color(0.945, 0.961, 1.0, 1.0)
const TEXT_MUTED := Color(0.663, 0.714, 0.831, 1.0)
const TEXT_DIM := Color(0.478, 0.529, 0.647, 1.0)
const TEXT_SECTION := Color(0.545, 0.678, 0.827, 1.0)

## Minimum touch target height, in design pixels (Material/HIG guidance is
## 44–48; the game's 720 px design height makes 48 comfortably reachable).
const TOUCH_MIN := 48.0
const RADIUS := 14
const RADIUS_LG := 20

# --------------------------------------------------------------- styleboxes

## Translucent dark panel with a hairline border — the base "card".
static func glass(alpha := 0.90, radius := RADIUS, border := LINE) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(GLASS.r, GLASS.g, GLASS.b, alpha)
	box.set_corner_radius_all(radius)
	box.corner_detail = 8
	box.set_border_width_all(1)
	box.border_color = border
	box.anti_aliasing = true
	return box

## Big sheet used by full panels: deeper shadow, wider radius.
static func sheet(radius := RADIUS_LG) -> StyleBoxFlat:
	var box := glass(0.94, radius, LINE)
	box.shadow_color = Color(0, 0, 0, 0.55)
	box.shadow_size = 18
	box.shadow_offset = Vector2(0, 6)
	box.set_content_margin_all(22)
	return box

## Filled accent box (primary call to action).
static func accent(color: Color, radius := RADIUS) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.corner_detail = 8
	box.set_border_width_all(2)
	box.border_color = color.lightened(0.35)
	box.shadow_color = Color(color.r, color.g, color.b, 0.40)
	box.shadow_size = 12
	box.shadow_offset = Vector2(0, 3)
	box.anti_aliasing = true
	return box

## Stylebox pair (normal/hover/pressed/disabled) for one button family.
static func button_set(kind: String) -> Dictionary:
	match kind:
		"primary":
			var norm := accent(GOLD)
			var hover := accent(GOLD.lightened(0.18))
			hover.shadow_size = 20
			var press := accent(GOLD_DEEP)
			press.shadow_size = 4
			return {"normal": norm, "hover": hover, "pressed": press, "disabled": glass(0.55)}
		"danger":
			var norm_d := accent(Color(0.62, 0.18, 0.20))
			return {"normal": norm_d, "hover": accent(Color(0.74, 0.24, 0.26)), "pressed": accent(Color(0.46, 0.12, 0.14)), "disabled": glass(0.55)}
		"ghost":
			var ghost := StyleBoxFlat.new()
			ghost.bg_color = Color(0, 0, 0, 0)
			ghost.set_corner_radius_all(RADIUS)
			ghost.set_border_width_all(1)
			ghost.border_color = LINE
			var ghost_h := ghost.duplicate() as StyleBoxFlat
			ghost_h.bg_color = Color(1, 1, 1, 0.06)
			ghost_h.border_color = LINE_HOT
			return {"normal": ghost, "hover": ghost_h, "pressed": glass(0.9), "disabled": ghost}
		_:
			var norm := glass(0.90)
			var hover := glass(0.96, RADIUS, LINE_HOT)
			hover.shadow_color = Color(0.29, 0.62, 1.0, 0.28)
			hover.shadow_size = 10
			hover.shadow_offset = Vector2(0, 2)
			var press := glass(0.98, RADIUS, LINE)
			return {"normal": norm, "hover": hover, "pressed": press, "disabled": glass(0.55)}

# ------------------------------------------------------------------ helpers

## Style one button in place. `kind`: primary | secondary | ghost | danger.
static func apply_button(b: Button, kind := "secondary", font_size := 18, min_height := TOUCH_MIN) -> void:
	if b == null:
		return
	var set := button_set(kind)
	for state in set.keys():
		b.add_theme_stylebox_override(state, set[state])
	var focus_box := glass(0.0, RADIUS, GOLD)
	focus_box.set_border_width_all(2)
	b.add_theme_stylebox_override("focus", focus_box)
	if kind == "primary":
		b.add_theme_color_override("font_color", Color(0.09, 0.08, 0.05))
		b.add_theme_color_override("font_hover_color", Color(0.04, 0.04, 0.02))
		b.add_theme_color_override("font_pressed_color", Color(0.09, 0.08, 0.05))
		b.add_theme_color_override("font_disabled_color", Color(0.35, 0.33, 0.28))
	else:
		b.add_theme_color_override("font_color", TEXT)
		b.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
		b.add_theme_color_override("font_pressed_color", TEXT_MUTED)
		b.add_theme_color_override("font_disabled_color", TEXT_DIM)
	b.add_theme_font_size_override("font_size", font_size)
	b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, min_height)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_constant_override("outline_size", 0)

## Style a panel/card container.
static func apply_panel(p: Control, style: StyleBoxFlat = null) -> void:
	if p == null:
		return
	p.add_theme_stylebox_override("panel", style if style != null else glass(0.92))

static func apply_slider(s: HSlider, accent_color: Color = CYAN) -> void:
	if s == null:
		return
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.12)
	track.set_corner_radius_all(6)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	var filled := StyleBoxFlat.new()
	filled.bg_color = accent_color
	filled.set_corner_radius_all(6)
	filled.content_margin_top = 6
	filled.content_margin_bottom = 6
	var hot := filled.duplicate() as StyleBoxFlat
	hot.bg_color = accent_color.lightened(0.25)
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", filled)
	s.add_theme_stylebox_override("grabber_area_highlight", hot)
	s.custom_minimum_size.y = maxf(s.custom_minimum_size.y, 40.0)

static func apply_progress(p: ProgressBar, fill: Color, back: Color = Color(0, 0, 0, 0.45)) -> void:
	if p == null:
		return
	var bg := StyleBoxFlat.new()
	bg.bg_color = back
	bg.set_corner_radius_all(6)
	bg.set_border_width_all(1)
	bg.border_color = Color(1, 1, 1, 0.10)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	fg.set_corner_radius_all(6)
	var hi := fg.duplicate() as StyleBoxFlat
	hi.bg_color = fill.lerp(Color.WHITE, 0.22)
	p.add_theme_stylebox_override("background", bg)
	p.add_theme_stylebox_override("fill", hi)

static func apply_check(c: BaseButton, font_size := 16) -> void:
	if c == null:
		return
	c.add_theme_color_override("font_color", TEXT)
	c.add_theme_color_override("font_hover_color", Color.WHITE)
	c.add_theme_color_override("font_pressed_color", TEXT_MUTED)
	c.add_theme_font_size_override("font_size", font_size)
	c.custom_minimum_size.y = maxf(c.custom_minimum_size.y, 40.0)

# ------------------------------------------------------------------- labels

static func title(text: String, size := 44) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", GOLD)
	l.add_theme_color_override("font_outline_color", Color(0.06, 0.05, 0.02, 0.95))
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	l.add_theme_constant_override("shadow_offset_y", 3)
	return l

static func section(text: String) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", TEXT_SECTION)
	l.add_theme_constant_override("outline_size", 0)
	return l

static func body(text: String, size := 16, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

## Small rounded "pill" label used for stat chips (gold/gems/kills).
static func chip(text: String, accent_color: Color = CYAN, size := 15) -> PanelContainer:
	var pill := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0.42)
	box.set_corner_radius_all(14)
	box.set_border_width_all(1)
	box.border_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.55)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	pill.add_theme_stylebox_override("panel", box)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", accent_color)
	pill.add_child(label)
	pill.set_meta("chip_label", label)
	return pill

## Reused vertical gap so layouts stay consistent without magic numbers.
static func gap(height := 10) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

## Keep a full-rect overlay clear of the notch / punch-hole.
static func apply_safe_area(control: Control, min_pad := 0.0) -> void:
	if control == null or not control.is_inside_tree():
		return
	var pads := SafeArea.insets_for(control)
	control.offset_left = maxf(pads.x, min_pad)
	control.offset_top = maxf(pads.y, min_pad)
	control.offset_right = -maxf(pads.z, min_pad)
	control.offset_bottom = -maxf(pads.w, min_pad)

## True when the viewport is short enough that menus must use compact metrics.
static func is_compact(control: Control) -> bool:
	if control == null or not control.is_inside_tree():
		return false
	return control.get_viewport_rect().size.y < 760.0
