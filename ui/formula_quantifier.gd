extends Control

## Custom-drawn forall/exists glyph. The embedded display font does not cover
## these symbols reliably, so they are drawn as polylines like FormulaArrow.

const UiStyle = preload("res://ui/ui_style.gd")

var symbol: String = "forall"
var thickness: float = 2.0

func setup(p_symbol: String, width: float, height: float, p_thickness: float) -> void:
	symbol = p_symbol
	thickness = p_thickness
	custom_minimum_size = Vector2(width, height)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_text = "forall" if symbol == "forall" else "exists"
	add_to_group("nd_formula_quantifier")
	queue_redraw()

func _ready() -> void:
	resized.connect(queue_redraw)

func _draw() -> void:
	var width := size.x
	var height := size.y
	if width <= 4.0 or height <= 4.0:
		return
	var pad := 2.0
	var ink := UiStyle.border_color()
	if symbol == "forall":
		# Upside-down A: a bar at the top with two legs descending to a point.
		var left := Vector2(width * 0.15, pad)
		var bottom := Vector2(width * 0.50, height - pad)
		var right := Vector2(width * 0.85, pad)
		draw_polyline(PackedVector2Array([left, bottom, right]), ink, thickness, true)
		draw_line(
			Vector2(width * 0.30, height * 0.40),
			Vector2(width * 0.70, height * 0.40),
			ink,
			thickness,
			true
		)
	else:
		# Reversed E: the vertical spine is on the right, arms extend left.
		draw_polyline(
			PackedVector2Array([
				Vector2(width * 0.18, pad),
				Vector2(width * 0.82, pad),
				Vector2(width * 0.82, height - pad),
				Vector2(width * 0.18, height - pad),
			]),
			ink,
			thickness,
			true
		)
		draw_line(
			Vector2(width * 0.36, height * 0.5),
			Vector2(width * 0.82, height * 0.5),
			ink,
			thickness,
			true
		)
