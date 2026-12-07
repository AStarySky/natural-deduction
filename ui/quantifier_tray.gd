extends PanelContainer

## Parameter-slot tray for quantifier rule cards. VAR/TERM/AUTO reuse the slot
## language of proof sockets so they read as inputs rather than decoration.
## Compact mode hides the card header, so these controls must stay in the body.

const FormulaVisualRes = preload("res://ui/formula_visual.gd")
const UiStyle = preload("res://ui/ui_style.gd")

signal variable_selected(option: String)
signal term_pressed
signal auto_pressed
signal witness_pressed

const SLOT_HEIGHT := 30.0
const CAPTION_WIDTH := 34.0
const DOT_SIZE := 10.0
const AUTO_WIDTH := 52.0
## Every caption starts this far inside its row, so the rows of the tray share
## one text column and the slot captions line up with the bare ones.
const ROW_INSET := 8.0
const ROW_SEP := 4.0
## Narrowest a control may get before the card itself has to grow; the rows
## stretch to whatever width the card actually has.
const TERM_MIN_WIDTH := 120.0
const VAR_MIN_WIDTH := 32.0

var rule_id: String = ""
var var_buttons: Dictionary = {}
var term_button: Button = null
var auto_button: Button = null
var fresh_dot: Panel = null
var witness_label: Label = null
var witness_visual = null
var witness_button: Button = null

var _accent: Color = Color.WHITE
var _box: VBoxContainer = null
var _term_value: Label = null
var _auto_dot: Panel = null
var _message: Label = null
var _fresh_tip: String = ""

func setup_params(p_rule_id: String, keys: Array) -> void:
	rule_id = p_rule_id
	_accent = UiStyle.rule_color(rule_id)
	_build_chrome()
	if keys.has("var"):
		_build_var_row()
	if keys.has("term"):
		_build_term_row()
	_build_message()

func setup_witness(p_rule_id: String) -> void:
	rule_id = p_rule_id
	_accent = UiStyle.rule_color(rule_id)
	_build_chrome()
	_build_witness_slot()
	_build_witness_button()
	_build_message()

# --- chrome --------------------------------------------------------------

func _build_chrome() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var chrome := UiStyle.panel_style(UiStyle.cream(), UiStyle.border_color(), 10, UiStyle.STROKE_HAIRLINE, false)
	chrome.content_margin_left = 6.0
	chrome.content_margin_top = 5.0
	chrome.content_margin_right = 6.0
	chrome.content_margin_bottom = 5.0
	add_theme_stylebox_override("panel", chrome)
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 4)
	add_child(_box)

func _build_message() -> void:
	_message = UiStyle.make_caption("", UiStyle.error_color())
	_message.custom_minimum_size = Vector2(0, 15)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.visible = false
	_box.add_child(_message)

## Slot-skinned button: same cream/plum rim as an empty proof socket, so the
## value inside reads as "currently holding this", not "already finished".
func _slot_button(width: float) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(width, SLOT_HEIGHT)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", UiStyle.display_font(800))
	button.add_theme_font_size_override("font_size", UiStyle.LABEL)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(color_name, UiStyle.text_color())
	button.add_theme_color_override("font_disabled_color", UiStyle.muted_text())
	_apply_slot(button, UiStyle.cream(), UiStyle.border_color())
	return button

func _apply_slot(button: Button, bg: Color, border: Color) -> void:
	button.add_theme_stylebox_override("normal", UiStyle.block_control_style(bg, border))
	button.add_theme_stylebox_override("hover", UiStyle.block_control_style(bg.lightened(0.10), border))
	button.add_theme_stylebox_override("pressed", UiStyle.block_control_style(bg.darkened(0.08), border))
	button.add_theme_stylebox_override("focus", UiStyle.block_control_style(bg, UiStyle.accent()))
	button.add_theme_stylebox_override("disabled", UiStyle.block_control_style(bg, border))

## Buttons are not containers, so inner labels need their own anchors.
func _inner_row(button: Button, left: float, right: float) -> HBoxContainer:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The value label is taller than the slot, so let the overflow grow both
	# ways instead of pushing the text below the slot's centre line.
	margin.grow_vertical = Control.GROW_DIRECTION_BOTH
	margin.add_theme_constant_override("margin_left", int(left))
	margin.add_theme_constant_override("margin_right", int(right))
	button.add_child(margin)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)
	return row

func _spacer() -> Control:
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return spacer

func _gap(width: float) -> Control:
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.custom_minimum_size = Vector2(width, 0)
	return gap

## Role labels clip, which zeroes their minimum width; inside a slot row that
## would collapse the caption, so inner labels opt out of clipping.
func _inner_label(label: Label) -> Label:
	label.clip_text = false
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	return label

func _make_dot() -> Panel:
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(DOT_SIZE, DOT_SIZE)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_dot(dot, UiStyle.muted_text(), false)
	return dot

func _apply_dot(dot: Panel, fill: Color, solid: bool) -> void:
	var box := UiStyle.panel_style(
		fill if solid else UiStyle.cream(),
		UiStyle.border_color(),
		5,
		UiStyle.STROKE_HAIRLINE,
		false
	)
	box.content_margin_left = 0.0
	box.content_margin_top = 0.0
	box.content_margin_right = 0.0
	box.content_margin_bottom = 0.0
	dot.add_theme_stylebox_override("panel", box)

# --- params tray ---------------------------------------------------------

func _build_var_row() -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", int(ROW_SEP))
	row.add_child(_gap(ROW_INSET - ROW_SEP))
	var caption := UiStyle.make_caption("VAR", UiStyle.text_color())
	caption.custom_minimum_size = Vector2(CAPTION_WIDTH, SLOT_HEIGHT)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(caption)
	for option in ["x", "y", "z"]:
		var button := Button.new()
		button.text = str(option)
		button.custom_minimum_size = Vector2(VAR_MIN_WIDTH, SLOT_HEIGHT)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.tooltip_text = "Use %s as the bound variable." % str(option)
		button.add_theme_font_override("font", UiStyle.display_font(800))
		button.add_theme_font_size_override("font_size", UiStyle.CAPTION)
		button.pressed.connect(_emit_variable.bind(str(option)))
		row.add_child(button)
		var_buttons[str(option)] = button
	_box.add_child(row)

func _build_term_row() -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)

	term_button = _slot_button(TERM_MIN_WIDTH)
	term_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	term_button.pressed.connect(term_pressed.emit)
	var inner := _inner_row(term_button, ROW_INSET, ROW_INSET)
	inner.add_theme_constant_override("separation", 4)
	var caption := _inner_label(UiStyle.make_caption("TERM", UiStyle.text_color()))
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inner.add_child(caption)
	inner.add_child(_spacer())
	_term_value = _inner_label(UiStyle.make_heading("?", UiStyle.muted_text()))
	_term_value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inner.add_child(_term_value)
	if rule_id == "forall_intro":
		fresh_dot = _make_dot()
		inner.add_child(fresh_dot)
	row.add_child(term_button)

	if rule_id == "forall_intro" or rule_id == "exists_intro":
		auto_button = _slot_button(AUTO_WIDTH)
		auto_button.pressed.connect(auto_pressed.emit)
		var auto_inner := _inner_row(auto_button, 5.0, 5.0)
		auto_inner.alignment = BoxContainer.ALIGNMENT_CENTER
		auto_inner.add_theme_constant_override("separation", 4)
		_auto_dot = _make_dot()
		_auto_dot.custom_minimum_size = Vector2(8, 8)
		auto_inner.add_child(_auto_dot)
		var auto_label := _inner_label(UiStyle.make_caption("AUTO", UiStyle.text_color()))
		auto_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		auto_inner.add_child(auto_label)
		row.add_child(auto_button)

	_box.add_child(row)

func _emit_variable(option: String) -> void:
	variable_selected.emit(option)

func set_var(selected: String) -> void:
	for option in var_buttons.keys():
		var button: Button = var_buttons[option]
		var active := str(option) == selected
		_apply_slot(
			button,
			_accent if active else UiStyle.cream(),
			UiStyle.border_color()
		)
		var ink := UiStyle.text_color() if active else UiStyle.muted_text()
		for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(color_name, ink)

## [param touched] is false while the card still holds the default it picked
## for itself, so the value reads as "we chose this, click to change".
func set_term(term: String, automatic: bool, touched: bool) -> void:
	if _term_value != null:
		_term_value.text = term if not term.is_empty() else "?"
		_term_value.add_theme_color_override(
			"font_color",
			UiStyle.text_color() if touched else UiStyle.muted_text()
		)
	if auto_button != null:
		_apply_slot(
			auto_button,
			_accent if automatic else UiStyle.cream(),
			UiStyle.border_color()
		)
		auto_button.tooltip_text = (
			"Automatic term. Click to regenerate a fresh constant."
			if automatic
			else "Click to return to an automatic term."
		)
	if _auto_dot != null:
		_apply_dot(_auto_dot, UiStyle.text_color(), automatic)
	_apply_term_tooltip()

func set_freshness(color: Color, tip: String) -> void:
	_fresh_tip = tip
	if fresh_dot != null:
		_apply_dot(fresh_dot, color, true)
	_apply_term_tooltip()

func _apply_term_tooltip() -> void:
	if term_button == null:
		return
	var lines: Array[String] = ["Click to type a term / fresh constant."]
	if not _fresh_tip.is_empty():
		lines.append(_fresh_tip)
	term_button.tooltip_text = "\n".join(lines)

# --- witness tray --------------------------------------------------------

func _build_witness_slot() -> void:
	var slot := PanelContainer.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.custom_minimum_size = Vector2(0, SLOT_HEIGHT)
	var box := UiStyle.slot_style(UiStyle.cream(), UiStyle.border_color())
	box.content_margin_left = ROW_INSET
	box.content_margin_top = 3.0
	box.content_margin_right = ROW_INSET
	box.content_margin_bottom = 3.0
	slot.add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	slot.add_child(row)
	witness_label = _inner_label(UiStyle.make_caption("WITNESS", UiStyle.text_color()))
	witness_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(witness_label)
	row.add_child(_spacer())
	witness_visual = FormulaVisualRes.new()
	witness_visual.setup(null, UiStyle.formula_token_size(UiStyle.FORMULA_CARD), UiStyle.FORMULA_CARD)
	witness_visual.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(witness_visual)
	fresh_dot = _make_dot()
	row.add_child(fresh_dot)
	_box.add_child(slot)

func _build_witness_button() -> void:
	witness_button = _slot_button(0.0)
	witness_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	witness_button.text = "OPEN BRANCH"
	witness_button.pressed.connect(witness_pressed.emit)
	_box.add_child(witness_button)

func set_witness(
	formula,
	ready: bool,
	attached: bool,
	button_tip: String,
	label_tip: String
) -> void:
	if witness_label != null:
		witness_label.tooltip_text = label_tip
	if witness_visual != null:
		witness_visual.set_formula(formula)
	if witness_button != null:
		witness_button.disabled = not ready or attached
		witness_button.text = "BRANCH ATTACHED" if attached else "OPEN BRANCH"
		witness_button.tooltip_text = button_tip

# --- shared --------------------------------------------------------------

func set_message(text: String, color: Color) -> void:
	if _message == null:
		return
	_message.visible = not text.is_empty()
	_message.text = text
	_message.add_theme_color_override("font_color", color)
