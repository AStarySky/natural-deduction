extends HBoxContainer

## Render a Formula AST as atom pictures plus logical connectives.
## Known demo atoms use SVG pictograms; other atoms fall back to a tiny
## letter tile so arbitrary player-typed formulas remain readable.

const FormulaRes = preload("res://logic/formula.gd")
const FormulaArrowRes = preload("res://ui/formula_arrow.gd")
const FormulaQuantifierRes = preload("res://ui/formula_quantifier.gd")
const FormulaScopeRes = preload("res://ui/formula_scope.gd")
const UiStyle = preload("res://ui/ui_style.gd")

## Predicate leaves are boxed like standalone atoms, but their box is sized from
## the text rather than the square atom token. The extra vertical room is what
## the quantifier scope underline has to clear.
const PREDICATE_BOX_FONT_PAD := 10.0
const PREDICATE_BOX_PAD_X := 4.0
const PREDICATE_BOX_PAD_Y := 2.0

const PROP_EMOJI := {
	"Rain": "🌧️",
	"Wet": "💧",
	"Slippery": "🍌",
	"Dangerous": "⚠️",
}

const PROP_FALLBACK := {
	"Rain": preload("res://ui/props/rain.svg"),
	"Wet": preload("res://ui/props/wet.svg"),
	"Slippery": preload("res://ui/props/slippery.svg"),
	"Dangerous": preload("res://ui/props/dangerous.svg"),
}

var _formula = null
var _token_size: int = 18
var _font_size: int = 11

func setup(formula, token_size: int = 18, font_size: int = 11) -> void:
	_token_size = token_size
	_font_size = font_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 3)
	_formula = formula
	_rebuild()

## Change only the visual scale and rebuild the token row. Used by formula
## leaf cards when the Compact/Comfort density changes at runtime.
func set_metrics(token_size: int, font_size: int, min_height: float = 0.0) -> void:
	if min_height > 0.0:
		custom_minimum_size.y = min_height
	if token_size == _token_size and font_size == _font_size:
		return
	_token_size = token_size
	_font_size = font_size
	_rebuild()

func set_formula(formula) -> void:
	if _formula != null and formula != null and _formula.equals(formula):
		return
	if _formula == null and formula == null:
		return
	_formula = formula
	_rebuild()

func get_formula_text() -> String:
	return _formula.to_display_string() if _formula != null else ""

func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	tooltip_text = get_formula_text()
	if _formula == null:
		add_child(_make_operator("?", 1.0))
		return
	_emit(_formula, -1, self, 0)

func _emit(node, parent_prec: int, sink: Node = self, scope_depth: int = 0) -> void:
	if node == null:
		return
	match node.kind:
		FormulaRes.Kind.ATOM:
			sink.add_child(_make_atom(node.atom_name))
		FormulaRes.Kind.PRED:
			sink.add_child(_make_predicate(node))
		FormulaRes.Kind.NOT:
			sink.add_child(_make_operator("~", 1.0))
			var wrap := _needs_prefix_parens(node.left, FormulaRes.Kind.NOT)
			if wrap:
				sink.add_child(_make_operator("(", 1.0))
			_emit(node.left, _prec(FormulaRes.Kind.NOT), sink, scope_depth)
			if wrap:
				sink.add_child(_make_operator(")", 1.0))
		FormulaRes.Kind.AND, FormulaRes.Kind.OR, FormulaRes.Kind.IMPLIES, FormulaRes.Kind.IFF:
			var prec := _prec(node.kind)
			var left_wrap := _needs_parens(node.left, prec)
			if left_wrap:
				sink.add_child(_make_operator("(", 1.0))
			_emit(node.left, prec, sink, scope_depth)
			if left_wrap:
				sink.add_child(_make_operator(")", 1.0))
			var op_scale := 1.18 if node.kind in [FormulaRes.Kind.IMPLIES, FormulaRes.Kind.IFF] else 1.0
			sink.add_child(_make_operator(_symbol(node.kind), op_scale))
			var right_wrap := _needs_parens(node.right, prec)
			if right_wrap:
				sink.add_child(_make_operator("(", 1.0))
			_emit(node.right, prec, sink, scope_depth)
			if right_wrap:
				sink.add_child(_make_operator(")", 1.0))
		FormulaRes.Kind.FORALL, FormulaRes.Kind.EXISTS:
			var scope := FormulaScopeRes.new()
			scope.setup(
				_token_size,
				_font_size,
				scope_depth,
				_predicate_box_height()
			)
			sink.add_child(scope)
			scope.add_child(_make_quantifier_symbol(node.kind))
			scope.add_child(
				_make_label_token(
					str(node.bound_var) + ".",
					UiStyle.text_color(),
					1.0
				)
			)
			var body_wrap := _needs_prefix_parens(node.left, node.kind)
			if body_wrap:
				scope.add_child(_make_operator("(", 1.0))
			_emit(node.left, _prec(node.kind), scope, scope_depth + 1)
			if body_wrap:
				scope.add_child(_make_operator(")", 1.0))
			scope.queue_redraw()
		_:
			# Never disappear silently if a future Formula kind is added.
			sink.add_child(_make_operator(node.to_string(), 1.0))

func _make_atom(atom_name: String) -> Control:
	if PROP_EMOJI.has(atom_name):
		var emoji_text: String = PROP_EMOJI[atom_name]
		var emoji_font := UiStyle.emoji_font()
		if emoji_font.has_char(emoji_text.unicode_at(0)):
			var emoji := Label.new()
			emoji.text = emoji_text
			emoji.add_theme_font_override("font", emoji_font)
			emoji.add_theme_font_size_override("font_size", maxi(14, _token_size - 2))
			emoji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			emoji.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			emoji.custom_minimum_size = Vector2(_token_size, _token_size)
			emoji.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			emoji.mouse_filter = Control.MOUSE_FILTER_IGNORE
			emoji.tooltip_text = atom_name
			return emoji
		if PROP_FALLBACK.has(atom_name):
			var icon := TextureRect.new()
			icon.texture = PROP_FALLBACK[atom_name]
			icon.custom_minimum_size = Vector2(_token_size, _token_size)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.tooltip_text = atom_name
			return icon

	var tile := PanelContainer.new()
	tile.custom_minimum_size = Vector2(_token_size + 6, _token_size + 4)
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.tooltip_text = atom_name
	var tile_box := UiStyle.panel_style(UiStyle.cream(), UiStyle.border_color(), 5, UiStyle.STROKE_HAIRLINE, false)
	tile_box.content_margin_left = 4.0
	tile_box.content_margin_top = 2.0
	tile_box.content_margin_right = 4.0
	tile_box.content_margin_bottom = 2.0
	tile.add_theme_stylebox_override("panel", tile_box)
	var abbreviation := atom_name
	if abbreviation.length() > 3:
		abbreviation = abbreviation.substr(0, 2) + "…"
	var label := UiStyle.make_display_label(
		abbreviation,
		maxi(8, _font_size - 1),
		UiStyle.text_color()
	)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tile.add_child(label)
	return tile

## Predicate application P(x, y) as a tightly spaced token group inside the same
## cream/plum tile language as an isolated atom. Do not reuse _make_atom: known
## proposition pictograms and the two-character abbreviation would make
## predicate names unreadable.
func _make_predicate(node) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_theme_constant_override("separation", 1)
	row.tooltip_text = node.to_string()
	row.add_to_group("nd_formula_predicate")
	row.add_child(_make_label_token(node.atom_name, UiStyle.text_color(), 1.05))
	row.add_child(_make_operator("(", 1.0))
	for index in range(node.terms.size()):
		if index > 0:
			row.add_child(_make_operator(",", 1.0))
		row.add_child(
			_make_label_token(str(node.terms[index]), UiStyle.text_color(), 0.95)
		)
	row.add_child(_make_operator(")", 1.0))

	var tile := PanelContainer.new()
	tile.custom_minimum_size = Vector2(0, _predicate_box_height())
	tile.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.tooltip_text = node.to_string()
	tile.add_to_group("nd_formula_predicate_box")
	var tile_box := UiStyle.panel_style(
		UiStyle.cream(),
		UiStyle.border_color(),
		5,
		UiStyle.STROKE_HAIRLINE,
		false
	)
	tile_box.content_margin_left = PREDICATE_BOX_PAD_X
	tile_box.content_margin_top = PREDICATE_BOX_PAD_Y
	tile_box.content_margin_right = PREDICATE_BOX_PAD_X
	tile_box.content_margin_bottom = PREDICATE_BOX_PAD_Y
	tile.add_theme_stylebox_override("panel", tile_box)
	tile.add_child(row)
	return tile

func _predicate_box_height() -> float:
	return maxf(16.0, float(_font_size) + PREDICATE_BOX_FONT_PAD)

func _make_quantifier_symbol(kind: int) -> Control:
	var symbol := "forall" if kind == FormulaRes.Kind.FORALL else "exists"
	var control := FormulaQuantifierRes.new()
	# Size the glyph to the surrounding text's cap height rather than to the
	# atom tile: the old token_size-based size made ∀/∃ dominate the formula.
	control.setup(
		symbol,
		maxf(10.0, _font_size * 0.76),
		maxf(11.0, _font_size * 0.88),
		UiStyle.formula_stroke(_font_size)
	)
	return control

## Text token with a specific color; used for predicate/term/binder names.
func _make_label_token(text: String, color: Color, scale: float) -> Control:
	var size := maxi(9, int(_font_size * scale))
	var label := UiStyle.make_display_label(text, size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(
		UiStyle.measure_text(text, size),
		size + 3
	)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _make_operator(text: String, scale: float) -> Control:
	if text == "→" or text == "↔":
		var arrow := FormulaArrowRes.new()
		arrow.setup(
			text == "↔",
			maxf(18.0, _token_size * 0.72),
			maxf(12.0, _token_size * 0.48),
			UiStyle.formula_stroke(_font_size)
		)
		return arrow
	var size := maxi(9, int(_font_size * scale))
	var label := UiStyle.make_display_label(text, size, UiStyle.border_color())
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(UiStyle.measure_text(text, size), size + 3)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _prec(kind: int) -> int:
	match kind:
		FormulaRes.Kind.NOT, FormulaRes.Kind.FORALL, FormulaRes.Kind.EXISTS:
			return 4
		FormulaRes.Kind.AND:
			return 3
		FormulaRes.Kind.OR:
			return 2
		FormulaRes.Kind.IMPLIES:
			return 1
		FormulaRes.Kind.IFF:
			return 0
	return 5

func _is_binary(node) -> bool:
	return node != null and node.kind in [
		FormulaRes.Kind.AND,
		FormulaRes.Kind.OR,
		FormulaRes.Kind.IMPLIES,
		FormulaRes.Kind.IFF,
	]

## Prefix operators (NOT and quantifiers) only need parentheses around binary
## bodies; nested negations/quantifiers/predicates keep their tight form.
func _needs_prefix_parens(node, parent_kind: int) -> bool:
	if node == null:
		return false
	return _prec(node.kind) < _prec(parent_kind)

func _needs_parens(node, parent_prec: int) -> bool:
	if node == null or node.kind == FormulaRes.Kind.ATOM or node.kind == FormulaRes.Kind.NOT:
		return false
	return _prec(node.kind) <= parent_prec

func _symbol(kind: int) -> String:
	match kind:
		FormulaRes.Kind.AND:
			return "&"
		FormulaRes.Kind.OR:
			return "|"
		FormulaRes.Kind.IMPLIES:
			return "→"
		FormulaRes.Kind.IFF:
			return "↔"
	return "?"
