extends "res://ui/rule_block.gd"

## Existential elimination card: an existential proof plus a finished Assume
## marker `[φ(c)] ... ψ`. The marker supplies both the branch conclusion and
## the witness constant, so no separate term field is needed.

var _witness_button: Button = null
var _witness_label: Label = null
var _witness_visual = null

func _build_named_extra_row(body: VBoxContainer) -> void:
	_extras_tray = QuantifierTrayRes.new()
	_extras_tray.setup_witness(rule_id)
	body.add_child(_extras_tray)
	_witness_button = _extras_tray.witness_button
	_witness_label = _extras_tray.witness_label
	_witness_visual = _extras_tray.witness_visual
	_fresh_dot = _extras_tray.fresh_dot
	_extras_tray.witness_pressed.connect(_on_witness_pressed)
	_refresh_fresh_dot()

func get_input_hints() -> Array:
	return ["exists", "marker"]

func get_input_hint_tooltips() -> Array:
	return [
		"Existential proof: drop a block whose result is exists x. phi.",
		"Finished Assume marker: the witness branch [phi(c)] ... psi.",
	]

func _first_formula():
	var inputs := get_input_blocks()
	if inputs.is_empty() or inputs[0] == null or not is_instance_valid(inputs[0]):
		return null
	return inputs[0].get_result_formula()

func _suggested_term() -> String:
	var exists_formula = _first_formula()
	if (
		exists_formula == null
		or exists_formula.kind != FormulaRes.Kind.EXISTS
	):
		return ""
	return FormulaOpsRes.fresh_term_name(
		"a",
		FormulaOpsRes.collect_names(exists_formula)
	)

func _on_witness_pressed() -> void:
	var exists_formula = _first_formula()
	if (
		exists_formula == null
		or exists_formula.kind != FormulaRes.Kind.EXISTS
	):
		return
	var term := _suggested_term()
	if term.is_empty():
		return
	var witness_formula = FormulaOpsRes.substitute(
		exists_formula.left,
		str(exists_formula.bound_var),
		term
	)
	if controller != null and controller.has_method("open_scope_for_formula"):
		controller.play_sfx("scope_open")
		controller.open_scope_for_formula(witness_formula)

func _refresh_witness_button(
	exists_formula,
	term: String,
	marker_attached: bool
) -> void:
	if _extras_tray == null:
		return
	var ready: bool = (
		exists_formula != null
		and exists_formula.kind == FormulaRes.Kind.EXISTS
	)
	# An attached marker that yields no instance must not fall back to the
	# suggestion, or the slot would advertise a witness the proof never used.
	var shown := term
	if shown.is_empty() and not marker_attached:
		shown = _suggested_term()
	var witness = null
	if ready and not shown.is_empty():
		witness = FormulaOpsRes.substitute(
			exists_formula.left,
			str(exists_formula.bound_var),
			shown
		)
	var button_tip := "Drop an existential proof first."
	var label_tip := "No existential formula yet."
	if ready:
		var name := str(witness) if witness != null else "the witness instance"
		label_tip = "Expected witness instance: " + name
		button_tip = (
			"Witness branch attached. Remove the marker to start a new branch."
			if marker_attached
			else "Open an Assume window for %s, prove the branch, then drop the marker here."
			% name
		)
	_extras_tray.set_witness(witness, ready, marker_attached, button_tip, label_tip)

func refresh() -> void:
	if _refreshing:
		return
	_refreshing = true
	var inputs := get_input_blocks()
	for input_block in inputs:
		if input_block != null and is_instance_valid(input_block):
			input_block.refresh()

	result_formula = null
	error_text = ""
	var exists_formula = null
	var witness_term := ""
	var marker_attached := false
	var marker = inputs[1] if inputs.size() > 1 else null
	if marker != null and not is_instance_valid(marker):
		marker = null
	if inputs.is_empty() or inputs[0] == null:
		state = State.EMPTY
		error_text = "waiting for input"
	elif marker == null:
		exists_formula = _first_formula()
		state = State.PENDING
		error_text = "drop the finished witness marker"
	elif not marker.has_method("is_scope_block") or not marker.is_scope_block():
		exists_formula = _first_formula()
		state = State.ERROR
		error_text = "needs a finished Assume marker"
	else:
		marker_attached = true
		exists_formula = _first_formula()
		if (
			exists_formula == null
			or exists_formula.kind != FormulaRes.Kind.EXISTS
		):
			state = State.PENDING
			error_text = "slot 1 must prove exists x. phi"
		else:
			var assumption_formula = marker.get_scope_assumption_formula()
			var conclusion = marker.get_scope_conclusion_formula()
			if assumption_formula == null or conclusion == null:
				state = State.PENDING
				error_text = "the witness marker is incomplete"
			else:
				var term := FormulaOpsRes.find_instance_term(
					exists_formula,
					assumption_formula
				)
				witness_term = term
				if term.is_empty():
					state = State.ERROR
					error_text = "witness not inferable; use a fresh constant"
				else:
					result_formula = conclusion
					var check := ProofAdapterRes.check_block(self, conclusion, false)
					if check.ok:
						state = State.VALID
						error_text = ""
					else:
						state = State.ERROR
						result_formula = null
						error_text = (
							str(check.errors[0]) if not check.errors.is_empty()
							else "exists_elim side condition failed"
						)
	_refresh_witness_button(exists_formula, witness_term, marker_attached)
	_refreshing = false
	refresh_visuals()
	if state != _previous_state:
		var previous := _previous_state
		_previous_state = state
		state_changed.emit(previous, state)
