extends Container
class_name FlowColumns
## Responsive menu flow: lays children out in 1–3 equal columns, wrapping row
## by row, while keeping them DIRECT children of this node.
##
## Why not GridContainer: the menu needs a full-width hero button followed by a
## grid of secondary entries, and GridContainer cannot span cells. Keeping the
## entries as direct children also preserves every existing node path
## (`Center/Layout/UpgradesButton`), so gameplay/UI tests stay valid.
##
## `span_first` entries (and any child whose `span` meta is true) occupy their
## own full-width row before the columns start.

@export var columns: int = 2
@export var span_first: int = 2
@export var h_sep: float = 14.0
@export var v_sep: float = 10.0
@export var pad_h: float = 0.0
@export var pad_v: float = 0.0
## Cells never shrink below this height, even if their own min size is smaller.
const TOUCH_FLOOR := 44.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_SORT_CHILDREN:
			_sort_children()
		NOTIFICATION_RESIZED:
			queue_sort()
		NOTIFICATION_THEME_CHANGED:
			update_minimum_size()
			queue_sort()

func _sort_children() -> void:
	var kids: Array = []
	for c in get_children():
		if c is Control and not (c as Control).is_queued_for_deletion() and (c as Control).visible:
			kids.append(c)
	if kids.is_empty():
		return

	var cols := maxi(1, columns)
	var inner_w := maxf(size.x - pad_h * 2.0, 1.0)
	var col_w := (inner_w - h_sep * float(cols - 1)) / float(cols)
	var y := pad_v
	var i := 0
	# Hero rows: the first `span_first` entries own a full-width row.
	while i < kids.size() and i < span_first:
		var hero: Control = kids[i]
		var hero_h: float = maxf(hero.get_combined_minimum_size().y, 1.0)
		hero.position = Vector2(pad_h, y)
		hero.size = Vector2(inner_w, hero_h)
		y += hero_h + v_sep
		i += 1
	# Grid rows for everything else.
	while i < kids.size():
		var row: Array = []
		while row.size() < cols and i < kids.size():
			row.append(kids[i])
			i += 1
		var row_h := 0.0
		for cell in row:
			row_h = maxf(row_h, (cell as Control).get_combined_minimum_size().y)
		for idx in range(row.size()):
			var cell: Control = row[idx]
			cell.position = Vector2(pad_h + float(idx) * (col_w + h_sep), y)
			# Stretch shorter cells to the tallest one so the grid stays tidy.
			cell.size = Vector2(col_w, maxf(row_h, TOUCH_FLOOR))
		y += row_h + v_sep

func _get_minimum_size() -> Vector2:
	var cols := maxi(1, columns)
	var width_one := 0.0
	var total_h := pad_v * 2.0
	var i := 0
	var kids: Array = []
	for c in get_children():
		if c is Control and not (c as Control).is_queued_for_deletion() and (c as Control).visible:
			kids.append(c)
	while i < kids.size() and i < span_first:
		var hero: Control = kids[i]
		width_one = maxf(width_one, hero.get_combined_minimum_size().x)
		total_h += hero.get_combined_minimum_size().y + v_sep
		i += 1
	while i < kids.size():
		var row_h := 0.0
		var row_n := 0
		while row_n < cols and i + row_n < kids.size():
			var cell: Control = kids[i + row_n]
			width_one = maxf(width_one, cell.get_combined_minimum_size().x)
			row_h = maxf(row_h, cell.get_combined_minimum_size().y)
			row_n += 1
		total_h += maxf(row_h, TOUCH_FLOOR) + v_sep
		i += maxi(row_n, 1)
	var min_w := width_one * float(cols) + h_sep * float(cols - 1) + pad_h * 2.0
	return Vector2(min_w, total_h)
