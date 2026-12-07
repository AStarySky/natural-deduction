extends "res://ui/block_base.gd"

## Icon-first, square-ish rule card. Inputs sit on top, the rule pictogram and
## the result strip live in the body. Rule names are tooltips, never labels.

const BlockSocketRes = preload("res://ui/block_socket.gd")
const FormulaBlockRes = preload("res://ui/formula_block.gd")
const IconButtonRes = preload("res://ui/icon_button.gd")
const RuleIconRes = preload("res://ui/rule_icon.gd")
const RuleSideSwitchRes = preload("res://ui/rule_side_switch.gd")
const RuleMetaRes = preload("res://ui/rule_meta.gd")
const QuantifierTrayRes = preload("res://ui/quantifier_tray.gd")
const FormulaRes = preload("res://logic/formula.gd")
const FormulaOpsRes = preload("res://logic/formula_ops.gd")
const FormulaVisualRes = preload("res://ui/formula_visual.gd")
const ParserRes = preload("res://logic/formula_parser.gd")
const ProofAdapterRes = preload("res://ui/proof_adapter.gd")
const RulesRes = preload("res://logic/rules.gd")
const CardMetrics = preload("res://ui/card_metrics.gd")

enum State { EMPTY, PENDING, ERROR, VALID }

## Width of the ">" gutter on each side of the derived formula.
const OUT_GUTTER := 16.0

signal state_changed(previous: int, current: int)

var rule_id: String = ""
var side: int = 0
var sockets: Array = []
var extra_socket = null
var result_formula: FormulaRes = null
var extra_formula: FormulaRes = null
## Named var/term extras for quantifier rules, keyed by RulesRes.named_extra.
var extra_data: Dictionary = {}
var state: State = State.EMPTY
var error_text: String = ""
var _previous_state: int = State.EMPTY
var _extras_tray: QuantifierTrayRes = null
var _var_buttons: Dictionary = {}
var _term_button: Button = null
var _auto_button: Button = null
var _fresh_dot: Panel = null
var _term_auto: Dictionary = {}
## False until the player edits the term, so a default can read as "we picked
## this" instead of "this is your answer". Survives undo and duplication.
var _term_touched: bool = false
var _last_input_signature: String = ""

var _body_panel: PanelContainer = null
var _icon_plate: PanelContainer = null
var _warning_badge: PanelContainer = null
var _result_visual = null
var _out_tab: ColorRect = null
var _inputs_row: HBoxContainer = null
var _or_separator: Label = null
var _rule_icon = null
var _side_switch = null
var _header: HBoxContainer = null
var _overlay: Control = null
var _corner_warning: PanelContainer = null
var _corner_side_switch = null
var _copy_button = null
var _corner_copy = null
var _mode := CardMetrics.DEFAULT

func setup(p_rule_id: String, p_controller) -> void:
	rule_id = p_rule_id
	side = 1 if rule_id.ends_with("_right") else 0
	controller = p_controller
	_mode = _resolve_mode()
	add_to_group("nd_rule_block")
	var quantifier_card := RulesRes.takes_named_extra(rule_id) or rule_id == "exists_elim"
	custom_minimum_size = Vector2(250 if quantifier_card else 230, 0)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tooltip_text = RuleMetaRes.tooltip(rule_id)
	add_theme_stylebox_override("panel", UiStyle.empty_style())

	var root := VBoxContainer.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("separation", 2)
	add_child(root)

	var inputs := HBoxContainer.new()
	inputs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inputs.alignment = BoxContainer.ALIGNMENT_CENTER
	inputs.add_theme_constant_override("separation", 6)
	inputs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(inputs)
	_inputs_row = inputs

	var has_extra := RulesRes.takes_extra(rule_id)
	var extra_on_left := rule_id == "or_intro_right"
	if has_extra and extra_on_left:
		_add_extra_socket(inputs)
		_or_separator = _make_or_separator()
		inputs.add_child(_or_separator)

	var arity := RulesRes.arity(rule_id)
	var hints := get_input_hints()
	var hint_tips := get_input_hint_tooltips()
	for index in range(arity):
		var socket := BlockSocketRes.new()
		var hint := str(hints[index]) if index < hints.size() else ""
		socket.setup(self, hint, controller)
		if index < hint_tips.size() and not str(hint_tips[index]).is_empty():
			socket.tooltip_text = str(hint_tips[index])
		inputs.add_child(socket)
		sockets.append(socket)

	if has_extra and not extra_on_left:
		_or_separator = _make_or_separator()
		inputs.add_child(_or_separator)
		_add_extra_socket(inputs)

	_body_panel = PanelContainer.new()
	_body_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(_body_panel)

	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 4)
	_body_panel.add_child(body)

	_header = HBoxContainer.new()
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_header)
	var header := _header

	_warning_badge = PanelContainer.new()
	_warning_badge.custom_minimum_size = Vector2(22, 22)
	_warning_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warning_badge.visible = false
	var warning_label := UiStyle.make_option("!", UiStyle.cream())
	warning_label.custom_minimum_size = Vector2(14, 14)
	warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_warning_badge.add_child(warning_label)
	header.add_child(_warning_badge)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(spacer)

	if _is_switchable():
		_side_switch = RuleSideSwitchRes.new()
		_side_switch.setup(side)
		_side_switch.tooltip_text = _side_switch_hint()
		_side_switch.changed.connect(_on_side_changed)
		if controller != null and controller.has_method("play_sfx"):
			_side_switch.mouse_entered.connect(
				func() -> void: controller.play_sfx("button_hover")
			)
		header.add_child(_side_switch)

	_copy_button = IconButtonRes.new()
	_copy_button.setup("copy", "Duplicate this rule and its inputs.", true)
	_copy_button.pressed.connect(_on_copy_pressed)
	header.add_child(_copy_button)

	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_body_panel.add_child(_overlay)

	_corner_warning = PanelContainer.new()
	_corner_warning.custom_minimum_size = Vector2(22, 22)
	_corner_warning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corner_warning.visible = false
	var corner_warning_label := UiStyle.make_option("!", UiStyle.cream())
	corner_warning_label.custom_minimum_size = Vector2(14, 14)
	corner_warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	corner_warning_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_corner_warning.add_child(corner_warning_label)
	_corner_warning.position = Vector2(6, 6)
	_overlay.add_child(_corner_warning)

	if _is_switchable():
		_corner_side_switch = RuleSideSwitchRes.new()
		_corner_side_switch.setup(side)
		_corner_side_switch.tooltip_text = _side_switch_hint()
		_corner_side_switch.changed.connect(_on_side_changed)
		_corner_side_switch.anchor_left = 1.0
		_corner_side_switch.anchor_right = 1.0
		_corner_side_switch.offset_left = -100.0
		_corner_side_switch.offset_top = 6.0
		_corner_side_switch.offset_right = -42.0
		_corner_side_switch.offset_bottom = 32.0
		_overlay.add_child(_corner_side_switch)

	_corner_copy = IconButtonRes.new()
	_corner_copy.setup("copy", "Duplicate this rule and its inputs.", true)
	_corner_copy.pressed.connect(_on_copy_pressed)
	_corner_copy.anchor_left = 1.0
	_corner_copy.anchor_right = 1.0
	_corner_copy.offset_left = -36.0
	_corner_copy.offset_top = 6.0
	_corner_copy.offset_right = -6.0
	_corner_copy.offset_bottom = 36.0
	_overlay.add_child(_corner_copy)
	_apply_mode_geometry()

	var icon_center := CenterContainer.new()
	icon_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(icon_center)

	_icon_plate = PanelContainer.new()
	_icon_plate.custom_minimum_size = Vector2(76, 76)
	_icon_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rule_icon = RuleIconRes.new()
	_rule_icon.setup(rule_id)
	_icon_plate.add_child(_rule_icon)
	icon_center.add_child(_icon_plate)

	if RulesRes.takes_named_extra(rule_id):
		_build_named_extra_row(body)

	var out_panel := PanelContainer.new()
	out_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out_panel.add_theme_stylebox_override(
		"panel",
		UiStyle.slot_style(UiStyle.cream(), UiStyle.border_color())
	)
	body.add_child(out_panel)

	var out_row := HBoxContainer.new()
	out_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out_row.add_theme_constant_override("separation", 5)
	out_panel.add_child(out_row)

	var out_icon := UiStyle.make_heading(">", UiStyle.border_color())
	out_icon.custom_minimum_size = Vector2(OUT_GUTTER, 20)
	out_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	out_icon.tooltip_text = "Derived formula"
	out_row.add_child(out_icon)
	_result_visual = FormulaVisualRes.new()
	_result_visual.setup(null, UiStyle.formula_token_size(UiStyle.FORMULA_RESULT), UiStyle.FORMULA_RESULT)
	_result_visual.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_result_visual.custom_minimum_size = Vector2(0, 34)
	_result_visual.alignment = BoxContainer.ALIGNMENT_CENTER
	out_row.add_child(_result_visual)
	# Mirror the ">" gutter so the formula sits on the panel's centre line
	# instead of the centre of whatever the arrow left over.
	var out_gutter := Control.new()
	out_gutter.custom_minimum_size = Vector2(OUT_GUTTER, 0)
	out_gutter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out_row.add_child(out_gutter)

	_out_tab = ColorRect.new()
	_out_tab.color = UiStyle.border_color()
	_out_tab.custom_minimum_size = Vector2(52, 5)
	_out_tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_out_tab.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(_out_tab)

	refresh()

## Override in specialised cards to customise the input placeholders.
func get_input_hints() -> Array:
	return []

## Per-socket tooltips, indexed like [method get_input_hints]. Empty entries
## fall back to the socket's own generic text.
func get_input_hint_tooltips() -> Array:
	return []

## A parameter-slot tray that groups the quantifier controls in the card body.
## Compact mode hides the header, so these controls must stay here.
func _build_named_extra_row(body: VBoxContainer) -> void:
	var keys := RulesRes.named_extra_keys(rule_id)
	if keys.is_empty():
		return
	_extras_tray = QuantifierTrayRes.new()
	_extras_tray.setup_params(rule_id, keys)
	body.add_child(_extras_tray)
	_var_buttons = _extras_tray.var_buttons
	_term_button = _extras_tray.term_button
	_auto_button = _extras_tray.auto_button
	_fresh_dot = _extras_tray.fresh_dot
	_extras_tray.variable_selected.connect(
		func(option: String) -> void: _select_named_variable("var", option)
	)
	_extras_tray.term_pressed.connect(_on_extra_chip_pressed.bind("term"))
	_extras_tray.auto_pressed.connect(_reset_auto_term)
	_refresh_extra_chips()

func _on_extra_chip_pressed(key: String) -> void:
	if controller != null and controller.has_method("open_term_builder"):
		controller.open_term_builder(self, key)

func _select_named_variable(key: String, option: String) -> void:
	if option == str(extra_data.get(key, "")):
		return
	if controller != null and controller.has_method("record_undo"):
		controller.record_undo()
	set_named_extra(key, option)

## Kept for existing tests/callers; the card UI uses the segmented selector.
func _cycle_named_variable(key: String) -> void:
	var options := ["x", "y", "z"]
	var current := str(extra_data.get(key, "x"))
	var index := options.find(current)
	var next: String = options[(index + 1) % options.size()] if index >= 0 else options[0]
	_select_named_variable(key, next)

func _reset_auto_term() -> void:
	if controller != null and controller.has_method("record_undo"):
		controller.record_undo()
	_term_auto["term"] = true
	_term_touched = false
	_last_input_signature = ""
	refresh()
	notify_board_changed()

func _refresh_extra_chips() -> void:
	if _extras_tray == null:
		return
	_extras_tray.set_var(str(extra_data.get("var", "x")))
	_extras_tray.set_term(
		str(extra_data.get("term", "")),
		bool(_term_auto.get("term", rule_id in ["forall_intro", "exists_intro"])),
		_term_touched
	)
	_refresh_fresh_dot()

## Green/red freshness dot for intro rules that need an eigenconstant.
func _refresh_fresh_dot() -> void:
	if _fresh_dot == null:
		return
	var color := UiStyle.muted_text()
	var tip := "Freshness is checked when the card is complete."
	match state:
		State.VALID:
			color = UiStyle.valid_color()
			tip = "Fresh constant: it is not used by the premises or open assumptions."
		State.ERROR:
			color = UiStyle.error_color()
			tip = "This constant is not fresh (or the inputs are invalid)."
	_extras_tray.set_freshness(color, tip)

## Only the keys declared by this rule's named_extra descriptor reach the core.
func get_extra_data() -> Dictionary:
	var result: Dictionary = {}
	for key in RulesRes.named_extra_keys(rule_id):
		var value := str(extra_data.get(key, ""))
		if not value.is_empty():
			result[key] = value
	return result

func set_extra_data(values: Dictionary) -> void:
	for key in RulesRes.named_extra_keys(rule_id):
		if values.has(key):
			extra_data[key] = str(values[key])
	refresh()
	notify_board_changed()

func set_named_extra(key: String, value: String) -> void:
	extra_data[key] = value
	if key == "term":
		_term_auto["term"] = false
		_term_touched = true
	refresh()
	notify_board_changed()

func get_named_extra(key: String) -> String:
	return str(extra_data.get(key, ""))

func get_ui_state() -> Dictionary:
	return {
		"extra_data": extra_data.duplicate(true),
		"term_auto": _term_auto.duplicate(true),
		"term_touched": _term_touched,
	}

func apply_ui_state(values: Dictionary) -> void:
	extra_data = values.get("extra_data", {}).duplicate(true)
	_term_auto = values.get("term_auto", {}).duplicate(true)
	_term_touched = bool(values.get("term_touched", false))
	refresh()

func _input_signature(formulas: Array) -> String:
	var parts: Array[String] = []
	for formula in formulas:
		parts.append(formula.to_string() if formula != null else "?")
	return "|".join(parts)

func _first_free_term(formula) -> String:
	if formula == null:
		return ""
	var names := FormulaOpsRes.free_terms(formula)
	for key in names.keys():
		return str(key)
	return ""

## Maintain defaults and automatic fresh terms before derive().
func _update_auto_extras(formulas: Array) -> void:
	if not RulesRes.takes_named_extra(rule_id):
		return
	if not _term_auto.has("term"):
		_term_auto["term"] = rule_id in ["forall_intro", "exists_intro"]
	if (
		not extra_data.has("var")
		or not FormulaOpsRes.is_term_name(str(extra_data.get("var", "")))
	):
		extra_data["var"] = "x"
	var signature := _input_signature(formulas)
	var changed := signature != _last_input_signature
	_last_input_signature = signature
	var premise = formulas[0] if not formulas.is_empty() else null
	if rule_id == "forall_intro":
		if bool(_term_auto.get("term", true)) and premise != null and changed:
			var candidate := _first_free_term(premise)
			if candidate.is_empty():
				candidate = FormulaOpsRes.fresh_term_name(
					"c",
					FormulaOpsRes.collect_names(premise)
				)
			extra_data["term"] = candidate
		if (
			not extra_data.has("term")
			or not FormulaOpsRes.is_term_name(str(extra_data.get("term", "")))
		):
			extra_data["term"] = "c"
	elif rule_id == "exists_intro":
		if bool(_term_auto.get("term", true)) and premise != null and changed:
			var candidate := _first_free_term(premise)
			extra_data["term"] = candidate if not candidate.is_empty() else "a"
		if (
			not extra_data.has("term")
			or not FormulaOpsRes.is_term_name(str(extra_data.get("term", "")))
		):
			extra_data["term"] = "a"
	elif rule_id == "forall_elim":
		if (
			not extra_data.has("term")
			or not FormulaOpsRes.is_term_name(str(extra_data.get("term", "")))
		):
			extra_data["term"] = "a"
	_refresh_extra_chips()

func _resolve_mode() -> String:
	if controller != null and controller.has_method("get_card_size_mode"):
		return CardMetrics.normalize(str(controller.get_card_size_mode()))
	return CardMetrics.DEFAULT

func apply_card_size_mode(mode: String) -> void:
	var normalized := CardMetrics.normalize(mode)
	if normalized == _mode:
		return
	_mode = normalized
	_apply_mode_geometry()
	refresh_visuals()
	update_minimum_size()
	reset_size()

func _apply_mode_geometry() -> void:
	var compact := _mode == CardMetrics.COMPACT
	if _header != null:
		_header.visible = not compact
	if _overlay != null:
		_overlay.visible = compact
	if _corner_side_switch != null:
		_corner_side_switch.visible = compact and _is_switchable()
		_corner_side_switch.anchor_left = 0.0
		_corner_side_switch.anchor_right = 0.0
		_corner_side_switch.offset_left = 4.0
		_corner_side_switch.offset_top = 0.0
		_corner_side_switch.offset_right = 62.0
		_corner_side_switch.offset_bottom = 26.0
	if _corner_copy != null:
		_corner_copy.visible = compact
		_corner_copy.anchor_left = 1.0
		_corner_copy.anchor_right = 1.0
		# Flush with the tray and the result strip, so every element in the card
		# shares the same left and right edge.
		_corner_copy.offset_left = -30.0
		_corner_copy.offset_top = 0.0
		_corner_copy.offset_right = 0.0
		_corner_copy.offset_bottom = 30.0
	if _corner_warning != null:
		_corner_warning.visible = compact and state == State.ERROR
		_corner_warning.position = Vector2(0.0, 32.0 if _is_switchable() else 0.0)

## A second, visually separate socket for the other side of a disjunction.
func _add_extra_socket(parent: HBoxContainer) -> void:
	extra_socket = BlockSocketRes.new()
	extra_socket.setup(self, "other", controller)
	extra_socket.set_accepts_replacement(true)
	extra_socket.activated.connect(_on_extra_socket_activated)
	parent.add_child(extra_socket)

func _on_extra_socket_activated() -> void:
	if controller != null and controller.has_method("open_formula_builder"):
		controller.open_formula_builder(self)

func _make_or_separator() -> Label:
	var label := UiStyle.make_heading("|", UiStyle.border_color())
	label.custom_minimum_size = Vector2(12, 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.tooltip_text = "Disjunction: one side | the other side"
	return label

func _is_switchable() -> bool:
	return rule_id in [
		"and_elim_left",
		"and_elim_right",
		"or_intro_left",
		"or_intro_right",
	]

func _side_switch_hint() -> String:
	if rule_id.begins_with("and_elim"):
		return "Click to switch: take the left or right conjunct."
	return "Click to switch: prove the left or right disjunct."

func _on_side_changed(new_side: int) -> void:
	if new_side == side:
		return
	if controller != null and controller.has_method("record_undo"):
		controller.record_undo()
	side = new_side
	if rule_id.begins_with("and_elim"):
		rule_id = "and_elim_right" if side == 1 else "and_elim_left"
	elif rule_id.begins_with("or_intro"):
		rule_id = "or_intro_right" if side == 1 else "or_intro_left"
	else:
		return
	if _rule_icon != null:
		_rule_icon.setup(rule_id)
	if _side_switch != null:
		_side_switch.set_side(side)
		_side_switch.tooltip_text = _side_switch_hint()
	if _corner_side_switch != null:
		_corner_side_switch.set_side(side)
		_corner_side_switch.tooltip_text = _side_switch_hint()
	_reorder_side_inputs()
	tooltip_text = RuleMetaRes.tooltip(rule_id)
	if controller != null and controller.has_method("play_sfx"):
		controller.play_sfx("switch_click")
	refresh()
	notify_board_changed()

## Keep the visual disjunction order matching the selected side.
func _reorder_side_inputs() -> void:
	if _inputs_row == null or _or_separator == null:
		return
	if extra_socket == null or sockets.is_empty():
		return
	if rule_id == "or_intro_left":
		_inputs_row.move_child(sockets[0], 0)
		_inputs_row.move_child(_or_separator, 1)
		_inputs_row.move_child(extra_socket, 2)
	else:
		_inputs_row.move_child(extra_socket, 0)
		_inputs_row.move_child(_or_separator, 1)
		_inputs_row.move_child(sockets[0], 2)

## The root panel is transparent, so its rectangular bounds are larger than
## the visible card. Only the body card and the real input sockets can be
## grabbed; the gap around the inputs falls through to the canvas.
func _has_point(point: Vector2) -> bool:
	var global_point := get_global_transform() * point
	if _body_panel != null and _body_panel.is_visible_in_tree():
		if _body_panel.get_global_rect().has_point(global_point):
			return true
	for socket in sockets:
		if is_instance_valid(socket) and socket.is_visible_in_tree():
			if socket.get_global_rect().has_point(global_point):
				return true
	if extra_socket != null and is_instance_valid(extra_socket) and extra_socket.is_visible_in_tree():
		if extra_socket.get_global_rect().has_point(global_point):
			return true
	return false

## Explicit recursive recompute; no persistent signal graph.
func refresh() -> void:
	if _refreshing:
		return
	_refreshing = true

	var formulas: Array = []
	var missing_count := 0
	var incomplete := false
	for socket in sockets:
		var block = socket.get_attached_block()
		if block == null:
			missing_count += 1
			continue
		block.refresh()
		var child_formula = block.get_result_formula()
		if child_formula == null:
			incomplete = true
		else:
			formulas.append(child_formula)

	result_formula = null
	error_text = ""
	extra_formula = null

	# Read the other side even while proof inputs are still missing, so it
	# survives a partially built card and can be copied/edited independently.
	var extra_missing := false
	var extra_incomplete := false
	if RulesRes.takes_extra(rule_id):
		var extra_block = extra_socket.get_attached_block() if extra_socket != null else null
		if extra_block == null:
			extra_missing = true
		else:
			extra_block.refresh()
			extra_formula = extra_block.get_result_formula()
			if extra_formula == null:
				extra_incomplete = true

	var named_missing := false
	var named_invalid := false
	if RulesRes.takes_named_extra(rule_id):
		_update_auto_extras(formulas)
		for key in RulesRes.named_extra_keys(rule_id):
			var value := str(extra_data.get(key, ""))
			if value.is_empty():
				named_missing = true
			elif not FormulaOpsRes.is_term_name(value):
				named_invalid = true

	if missing_count > 0:
		state = State.EMPTY
		error_text = "waiting for input"
	elif incomplete:
		state = State.PENDING
		error_text = "an input is incomplete"
	elif extra_missing:
		state = State.PENDING
		error_text = "missing other-side formula"
	elif extra_incomplete:
		state = State.PENDING
		error_text = "other side is incomplete"
	elif named_missing:
		state = State.PENDING
		error_text = "enter the term/variable"
	elif named_invalid:
		state = State.ERROR
		error_text = "term/variable must be an identifier"
	else:
		var derivation := RulesRes.derive(
			rule_id,
			formulas,
			extra_formula,
			get_extra_data()
		)
		if derivation.ok:
			result_formula = derivation.formula
			state = State.VALID
			error_text = ""
			if RulesRes.takes_named_extra(rule_id):
				var check := ProofAdapterRes.check_block(self, result_formula, false)
				if not check.ok:
					state = State.ERROR
					result_formula = null
					error_text = (
						str(check.errors[0]) if not check.errors.is_empty()
						else "rule side condition failed"
					)
		else:
			state = State.ERROR
			error_text = derivation.error

	_refreshing = false
	refresh_visuals()
	if state != _previous_state:
		var previous := _previous_state
		_previous_state = state
		state_changed.emit(previous, state)

func get_result_formula():
	return result_formula

func get_rule_id() -> String:
	return rule_id

## Current other-side formula as text (empty when unset).
func get_extra_text() -> String:
	return extra_formula.to_display_string() if extra_formula != null else ""

## Attach a formula block as the other side of the disjunction.
func set_extra_formula(formula) -> void:
	if extra_socket == null:
		return
	var old = extra_socket.get_attached_block()
	if old != null:
		extra_socket.detach_block(false)
		old.queue_free()
	if formula != null:
		var chip = FormulaBlockRes.new()
		chip.controller = controller
		chip.setup(formula)
		extra_socket.attach_block(chip, false)
	refresh()
	notify_board_changed()

## Compatibility helper for tests and text-style callers.
func set_extra_text(text: String) -> void:
	var trimmed := text.strip_edges()
	if trimmed.is_empty():
		set_extra_formula(null)
		return
	var parsed := ParserRes.new(trimmed).parse()
	set_extra_formula(parsed.formula if parsed.ok else null)

func get_display_text() -> String:
	if result_formula != null:
		return "%s => %s" % [rule_id, result_formula.to_display_string()]
	return rule_id

## Input blocks in socket order, with null holes for empty sockets.
func get_input_blocks() -> Array:
	var blocks: Array = []
	for socket in sockets:
		blocks.append(socket.get_attached_block())
	return blocks

## Simple rules keep every assumption used by their proof inputs.
func get_free_assumptions() -> Array:
	var sources: Array = []
	for socket in sockets:
		var block = socket.get_attached_block()
		if block != null:
			sources.append(block)
	return merge_assumption_blocks(sources)

## Parsed explicit other-side formula for or_intro_* after refresh.
func get_extra_formula():
	return extra_formula

## Rebuild body/port colors from the current state.
func refresh_visuals() -> void:
	if _body_panel == null:
		return
	var bg := UiStyle.rule_color(rule_id)
	var border := UiStyle.border_color()
	match state:
		State.VALID:
			border = UiStyle.valid_color()
		State.ERROR:
			border = UiStyle.error_color()
		State.PENDING:
			border = UiStyle.pending_color()
		State.EMPTY:
			border = UiStyle.border_color()
	if is_goal_linked():
		border = UiStyle.valid_color() if state == State.VALID else UiStyle.accent()
	_body_panel.add_theme_stylebox_override(
		"panel",
		UiStyle.card_style(bg, border, 14)
	)
	if _icon_plate != null:
		_icon_plate.add_theme_stylebox_override(
			"panel",
			UiStyle.panel_style(UiStyle.cream(), UiStyle.border_color(), 12, UiStyle.STROKE_BODY, false)
		)
	if _warning_badge != null:
		var compact := _mode == CardMetrics.COMPACT
		_warning_badge.visible = state == State.ERROR and not compact
		if _corner_warning != null:
			_corner_warning.visible = state == State.ERROR and compact
		var warning_box := UiStyle.panel_style(UiStyle.error_color(), UiStyle.border_color(), 11, UiStyle.STROKE_HAIRLINE, false)
		warning_box.content_margin_left = 2.0
		warning_box.content_margin_top = 1.0
		warning_box.content_margin_right = 2.0
		warning_box.content_margin_bottom = 1.0
		_warning_badge.add_theme_stylebox_override("panel", warning_box)
		if _corner_warning != null:
			_corner_warning.add_theme_stylebox_override("panel", warning_box)

	if _result_visual != null:
		_result_visual.set_formula(result_formula)
		_result_visual.tooltip_text = (
			result_formula.to_display_string()
			if result_formula != null
			else (error_text if not error_text.is_empty() else "not derived")
		)

	if _out_tab != null:
		_out_tab.color = UiStyle.valid_color() if state == State.VALID else UiStyle.border_color()

	var tip := RuleMetaRes.tooltip(rule_id)
	if not error_text.is_empty():
		tip += "\n" + error_text
	tooltip_text = tip

	for socket in sockets:
		socket.refresh_slot_visuals()
	_refresh_fresh_dot()
	if _extras_tray != null:
		# The full reason stays in the tooltip; the tray only gets one line.
		var message := ""
		var message_color := UiStyle.error_color()
		if state == State.ERROR or state == State.PENDING:
			message = _short_error(error_text)
			if state == State.PENDING:
				message_color = UiStyle.pending_color()
		_extras_tray.set_message(message, message_color)

## The core already prefixes errors with the rule id, and the card shows the
## rule in its own chrome, so the inline line drops the redundant prefix.
func _short_error(text: String) -> String:
	var result := text
	var prefix := rule_id + ": "
	while result.begins_with(prefix):
		result = result.substr(prefix.length())
	return result

## Duplicate this block via the board.
func _on_copy_pressed() -> void:
	if controller != null and controller.has_method("duplicate_to_canvas"):
		controller.duplicate_to_canvas(self)


