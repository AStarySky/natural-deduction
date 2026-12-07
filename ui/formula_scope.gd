extends HBoxContainer

## Visual grouping for a tight quantifier scope. The underline spans the whole
## quantifier (binder + variable + dot + body), e.g. `(forall x. P(x)) & Q`
## renders with only `forall x. P(x)` underlined.

const UiStyle = preload("res://ui/ui_style.gd")

const UNDERLINE_BOTTOM_INSET := 2.0
const UNDERLINE_TICK := 2.0
## Breathing room between the bottom of the tallest child (usually a boxed
## predicate) and the bracket ends of the underline.
const CONTENT_CLEARANCE := 2.0
## Nested scopes reserve extra height and lift their underline by the same
## amount, so their brackets stack instead of drawing on top of each other.
const DEPTH_STEP := 3.0

var _depth: int = 0
var _content_height: float = 0.0

func setup(
	token_size: int,
	font_size: int,
	depth: int = 0,
	content_height: float = 0.0
) -> void:
	_depth = depth
	_content_height = content_height
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 1)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Tie the scope height to its content, not to transient child positions.
	# A fixed height keeps the underline in the same place across pick-up/drop
	# and nesting, while the extra room keeps it clear of predicate boxes.
	var text_height := maxf(16.0, float(font_size) * 1.35)
	var body_height := maxf(text_height, maxf(0.0, content_height))
	custom_minimum_size.y = (
		body_height
		+ 2.0 * (UNDERLINE_BOTTOM_INSET + UNDERLINE_TICK + CONTENT_CLEARANCE)
		+ 2.0 * float(_depth) * DEPTH_STEP
	)
	add_to_group("nd_formula_scope")
	resized.connect(queue_redraw)
	minimum_size_changed.connect(queue_redraw)

func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		queue_redraw()

## Local y of the underline. Exposed so tests can assert that it is anchored
## to the scope rather than to transient child layout.
func get_underline_y() -> float:
	return size.y - UNDERLINE_BOTTOM_INSET - float(_depth) * DEPTH_STEP

func _draw() -> void:
	if size.x <= 4.0 or size.y <= 4.0:
		return
	# Draw relative to this scope's own fixed height. Depending on child
	# positions made the line jump when a nested scope re-sorted during a drag.
	var y := get_underline_y()
	var ink := UiStyle.accent()
	if _depth % 2 == 1:
		ink = UiStyle.lavender()
	var points := PackedVector2Array([
		Vector2(1.5, y - UNDERLINE_TICK),
		Vector2(1.5, y),
		Vector2(size.x - 1.5, y),
		Vector2(size.x - 1.5, y - UNDERLINE_TICK),
	])
	draw_polyline(points, ink, UiStyle.STROKE_HAIRLINE, true)
