extends RefCounted

## Shared scale-to-fit helper for FormulaVisual inside a clipped wrapper.
## Long quantified formulas stay readable in narrow surfaces without widening
## the surrounding layout.

static func make_wrapper(min_height: float) -> Control:
	var wrapper := Control.new()
	wrapper.custom_minimum_size = Vector2(0, min_height)
	wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrapper.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wrapper.clip_contents = true
	wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return wrapper

static func fit(wrapper: Control, visual: Control) -> void:
	if wrapper == null or not is_instance_valid(wrapper):
		return
	if visual == null or not is_instance_valid(visual):
		return
	var available := wrapper.size
	if available.x <= 0.0 or available.y <= 0.0:
		return
	var natural: Vector2 = visual.get_combined_minimum_size()
	if natural.x <= 0.0 or natural.y <= 0.0:
		return
	# Boxed predicates and stacked quantifier underlines made formulas taller.
	# Fit both axes so a short wrapper clips nothing.
	var scale := minf(1.0, minf(available.x / natural.x, available.y / natural.y))
	visual.scale = Vector2(scale, scale)
	visual.position = Vector2(
		0.0,
		maxf(0.0, (wrapper.size.y - natural.y * scale) * 0.5)
	)
