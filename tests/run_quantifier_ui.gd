extends SceneTree

## Headless UI tests for first-order quantifiers: rendering, builder symbols,
## rule cards, the exists_elim witness-marker flow, and chapter 8 loading.

const ParserRes = preload("res://logic/formula_parser.gd")
const FormulaRes = preload("res://logic/formula.gd")
const FormulaVisualRes = preload("res://ui/formula_visual.gd")
const FormulaFitRes = preload("res://ui/formula_fit.gd")
const FormulaBuilderRes = preload("res://ui/formula_builder.gd")
const ProofAdapterRes = preload("res://ui/proof_adapter.gd")

var checks: int = 0
var failures: int = 0
var main = null

func _initialize() -> void:
	await _run()
	print("QUANTIFIER UI RESULT: %d checks, %d failed" % [checks, failures])
	quit(0 if failures == 0 else 1)

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("QUANTIFIER UI CHECK FAILED: " + label)

func _f(text: String):
	return ParserRes.new(text).parse().formula

func _run() -> void:
	main = load("res://ui/main.tscn").instantiate()
	main.progress_path = ""
	root.add_child(main)
	await process_frame
	await process_frame
	main.open_level_by_id("ch8-1")
	await process_frame
	await process_frame

	_test_formula_visual()
	_test_formula_fit()
	await _test_scope_stability()
	await _test_builder()
	await _test_chapter()
	await _test_quantifier_cards()
	await _test_exists_elim()

func _has_group(node: Node, group: String) -> bool:
	return _first_group(node, group) != null

func _first_group(node: Node, group: String):
	if node.is_in_group(group):
		return node
	for child in node.get_children():
		var found = _first_group(child, group)
		if found != null:
			return found
	return null

func _test_formula_visual() -> void:
	for text in ["P(a)", "forall x. P(x)", "exists x. R(x, y)", "forall x. forall y. R(x, y)"]:
		var visual = FormulaVisualRes.new()
		visual.setup(_f(text), 22, 13)
		main.add_child(visual)
		_check(visual.get_child_count() > 0, "formula visual is not blank: " + text)
		if text.begins_with("forall") or text.begins_with("exists"):
			_check(
				_has_group(visual, "nd_formula_quantifier"),
				"quantifier glyph rendered: " + text
			)
			_check(
				_has_group(visual, "nd_formula_scope"),
				"quantifier scope rendered: " + text
			)
		if text.begins_with("P(") or text.contains("R("):
			_check(
				_has_group(visual, "nd_formula_predicate"),
				"predicate token rendered: " + text
			)
			var predicate_box = _first_group(visual, "nd_formula_predicate_box")
			_check(
				predicate_box is PanelContainer,
				"predicate leaf has an outer tile: " + text
			)
			if (
				text.begins_with("forall")
				and predicate_box != null
				and _first_group(visual, "nd_formula_scope") != null
			):
				var scope = _first_group(visual, "nd_formula_scope")
				_check(
					scope.custom_minimum_size.y
					>= predicate_box.custom_minimum_size.y + 10.0,
					"scope reserves room below the predicate tile"
				)
		visual.queue_free()

	var tight = FormulaVisualRes.new()
	tight.setup(_f("forall x. P(x) & Q"), 22, 13)
	main.add_child(tight)
	var scope_count := 0
	for child in tight.get_children():
		if child.is_in_group("nd_formula_scope"):
			scope_count += 1
	_check(scope_count == 1, "tight scope underlines only the quantifier")
	tight.queue_free()

func _test_formula_fit() -> void:
	var wrapper := FormulaFitRes.make_wrapper(30.0)
	wrapper.size = Vector2(180, 30)
	var visual = FormulaVisualRes.new()
	visual.setup(_f("forall x. P(x)"), 28, 16)
	wrapper.add_child(visual)
	FormulaFitRes.fit(wrapper, visual)
	var natural := visual.get_combined_minimum_size()
	_check(
		natural.y > 30.0 and visual.scale.x < 1.0,
		"tall boxed formulas scale down in a short wrapper"
	)
	_check(
		natural.y * visual.scale.y <= 30.01,
		"scale-to-fit respects the wrapper height"
	)
	wrapper.free()

func _collect_scopes(node: Node, out: Array) -> void:
	if node.is_in_group("nd_formula_scope"):
		out.append(node)
	for child in node.get_children():
		_collect_scopes(child, out)

func _test_scope_stability() -> void:
	var block = main.create_formula_block(
		_f("forall x. (exists y. (R(x, y) & P(x)))")
	)
	main._base_canvas.add_child(block)
	block.reset_size()
	block.position = Vector2(520, 160)
	await process_frame
	await process_frame
	var scopes: Array = []
	_collect_scopes(block, scopes)
	_check(scopes.size() == 2, "nested formula exposes two scope underlines")
	if scopes.size() != 2:
		block.queue_free()
		return
	_check(
		scopes[0].get_underline_y() > scopes[1].get_underline_y(),
		"nested underlines stack instead of overlapping"
	)
	var before: Array = []
	for scope in scopes:
		before.append({
			"size": scope.size,
			"y": scope.get_underline_y(),
			"pos": scope.position,
		})
	main.begin_block_drag(block, block.get_global_rect().get_center())
	await process_frame
	main._place_on_canvas(
		block,
		Vector2(650, 300),
		main._base_canvas,
		main._base_canvas_view
	)
	main._end_drag()
	await process_frame
	await process_frame
	for index in range(scopes.size()):
		var scope = scopes[index]
		_check(
			scope.size.is_equal_approx(before[index]["size"]),
			"scope %d size is stable after drag" % index
		)
		_check(
			is_equal_approx(scope.get_underline_y(), float(before[index]["y"])),
			"scope %d underline is stable after drag" % index
		)
		_check(
			scope.position.is_equal_approx(before[index]["pos"]),
			"scope %d position is stable after drag" % index
		)
	_check(int(scopes[1]._depth) == 1, "nested scope carries a deeper underline tint")
	block.queue_free()

func _test_builder() -> void:
	var captured := {}
	var builder = FormulaBuilderRes.new()
	root.add_child(builder)
	builder.setup(
		["P"],
		"formula",
		{"predicates": ["P"], "terms": ["a"], "variables": ["x"]}
	)
	builder.submitted.connect(func(formula) -> void: captured["formula"] = formula)
	for token in ["forall ", "x", ".", "P(", "x", ")"]:
		builder._append_token(token)
	_check(builder._preview_state == 1, "builder accepts a quantified formula")
	_check(not builder._done_button.disabled, "builder enables DONE for quantifiers")
	builder._on_done()
	_check(
		captured.has("formula")
		and captured["formula"].kind == FormulaRes.Kind.FORALL,
		"builder submits a quantified formula"
	)
	builder.queue_free()

	var term_captured := {}
	var term_builder = FormulaBuilderRes.new()
	root.add_child(term_builder)
	var no_atoms: Array[String] = []
	term_builder.setup(no_atoms, "term", {"terms": ["a"]})
	term_builder.term_submitted.connect(
		func(text: String) -> void: term_captured["term"] = text
	)
	term_builder._input_text = "a"
	term_builder._refresh_preview()
	_check(not term_builder._done_button.disabled, "term builder accepts an identifier")
	term_builder._on_done()
	_check(term_captured.get("term", "") == "a", "term builder emits the term")
	term_builder.queue_free()

func _test_chapter() -> void:
	_check(main._current_level_id == "ch8-1", "chapter 8 level loads")
	_check(main._rules_row.get_child_count() == 13, "chapter 8 shelf has 13 cards")
	_check(main._assume_button.visible, "chapter 8 exposes ASSUME")
	_check(
		main.goal_bar._goal_visual.get_child_count() > 0,
		"chapter 8 goal visual is not blank"
	)
	_check(main._premise_flow.get_child_count() >= 1, "chapter 8 premise is listed")
	if main._premise_flow.get_child_count() >= 1:
		var premise_item = main._premise_flow.get_child(0)
		_check(
			premise_item._formula_visual != null
			and premise_item._formula_visual.get_child_count() > 0,
			"chapter 8 premise visual is not blank"
		)

	main.open_assumption_builder()
	await process_frame
	await process_frame
	var builder = main._formula_builder
	_check(builder != null, "chapter 8 opens the formula builder")
	if builder != null:
		var center = builder.get_child(1) if builder.get_child_count() > 1 else null
		var card = center.get_child(0) if center != null and center.get_child_count() > 0 else null
		if card != null:
			var viewport_height := float(
				ProjectSettings.get_setting("display/window/size/viewport_height", 720)
			)
			_check(
				card.size.y <= viewport_height,
				"quantifier formula builder fits the viewport height"
			)
		main._close_formula_builder()
		await process_frame

func _make_premise(text: String):
	var block = main.create_formula_block(_f(text))
	main._base_canvas.add_child(block)
	block.reset_size()
	return block

func _test_quantifier_cards() -> void:

	# forall_elim
	var premise = _make_premise("forall x. P(x)")
	var fe = main.create_rule_block("forall_elim")
	main._base_canvas.add_child(fe)
	fe.reset_size()
	fe.sockets[0].attach_block(premise, false)
	fe.set_named_extra("term", "a")
	_check(
		fe.get_result_formula() != null
		and fe.get_result_formula().to_string() == "P(a)",
		"forall_elim card derives P(a)"
	)
	_check(ProofAdapterRes.validate(fe, _f("P(a)")).ok, "forall_elim card validates")

	var fe_copy = main.duplicate_block(fe)
	_check(
		fe_copy != null
		and fe_copy.get_named_extra("term") == "a"
		and fe_copy.get_result_formula() != null,
		"forall_elim copy keeps its term"
	)
	if fe_copy != null:
		fe_copy.queue_free()

	fe._on_extra_chip_pressed("term")
	await process_frame
	_check(main._formula_builder != null, "TERM chip opens the term builder")
	if main._formula_builder != null:
		main._formula_builder._input_text = "b"
		main._formula_builder._refresh_preview()
		main._formula_builder._on_done()
		await process_frame
	_check(fe.get_named_extra("term") == "b", "term builder updates the card")

	# exists_intro
	var inst = _make_premise("P(a)")
	var ei = main.create_rule_block("exists_intro")
	main._base_canvas.add_child(ei)
	ei.reset_size()
	ei.sockets[0].attach_block(inst, false)
	ei.set_named_extra("var", "x")
	ei.set_named_extra("term", "a")
	_check(
		ei.get_result_formula() != null
		and ei.get_result_formula().to_string() == "exists x. P(x)",
		"exists_intro card derives exists x. P(x)"
	)
	_check(
		ProofAdapterRes.validate(ei, _f("exists x. P(x)")).ok,
		"exists_intro card validates"
	)
	_check(ei._var_buttons.size() == 3, "VAR selector offers x/y/z")
	ei._var_buttons["y"].pressed.emit()
	_check(ei.get_named_extra("var") == "y", "VAR selector selects y")

	# forall_intro positive: forall x.P(x) -> P(c) -> forall x.P(x)
	var uni = _make_premise("forall x. P(x)")
	var inst_card = main.create_rule_block("forall_elim")
	main._base_canvas.add_child(inst_card)
	inst_card.reset_size()
	inst_card.sockets[0].attach_block(uni, false)
	inst_card.set_named_extra("term", "c")
	var fi = main.create_rule_block("forall_intro")
	main._base_canvas.add_child(fi)
	fi.reset_size()
	fi.sockets[0].attach_block(inst_card, false)
	fi.set_named_extra("var", "x")
	_check(fi.get_named_extra("term") == "c", "forall_intro auto-selects the eigenconstant")
	_check(fi._var_buttons.size() == 3, "forall_intro exposes the x/y/z selector")
	_check(fi._fresh_dot != null, "forall_intro exposes a freshness dot")
	_check(
		fi.get_result_formula() != null
		and fi.get_result_formula().to_string() == "forall x. P(x)",
		"forall_intro card generalises"
	)
	_check(
		ProofAdapterRes.validate(fi, _f("forall x. P(x)")).ok,
		"forall_intro card validates"
	)

	# forall_intro negative: the used premise contains the eigenconstant.
	var bad_premise = _make_premise("P(a)")
	var bad = main.create_rule_block("forall_intro")
	main._base_canvas.add_child(bad)
	bad.reset_size()
	bad.sockets[0].attach_block(bad_premise, false)
	bad.set_named_extra("var", "x")
	bad.set_named_extra("term", "a")
	_check(bad.get_result_formula() == null, "forall_intro rejects a non-fresh constant")

func _build_witness_marker():
	main.open_scope_for_formula(_f("P(a)"))
	await process_frame
	var record = main._scope_open[-1]
	var token = main.create_assumption_block(_f("P(a)"), int(record["group"]))
	record["inner_canvas"].add_child(token)
	token.reset_size()
	var intro = main.create_rule_block("exists_intro")
	record["inner_canvas"].add_child(intro)
	intro.reset_size()
	intro.sockets[0].attach_block(token, false)
	intro.set_named_extra("var", "y")
	intro.set_named_extra("term", "a")
	main.finish_scope_window(record["window"])
	await process_frame
	return record["marker"]

func _test_exists_elim() -> void:
	var marker = await _build_witness_marker()
	_check(marker != null, "witness marker is created")

	var exists_premise = _make_premise("exists x. P(x)")
	var ee = main.create_rule_block("exists_elim")
	main._base_canvas.add_child(ee)
	ee.reset_size()
	_check(ee.sockets.size() == 2, "exists_elim card has two inputs")
	ee.sockets[0].attach_block(exists_premise, false)
	ee.sockets[1].attach_block(marker, false)
	ee.refresh()
	_check(
		ee.get_result_formula() != null
		and ee.get_result_formula().to_string() == "exists y. P(y)",
		"exists_elim card consumes the witness marker"
	)
	_check(
		ProofAdapterRes.validate(ee, _f("exists y. P(y)")).ok,
		"exists_elim card validates"
	)
	_check(
		ee._witness_visual != null
		and ee._witness_visual.get_formula_text() == "P(a)",
		"exists_elim shows the inferred witness instance"
	)
	_check(ee._fresh_dot != null, "exists_elim exposes a freshness dot")
	_check(ee._witness_button.disabled, "OPEN BRANCH is disabled once the marker is attached")

	var copy = main.duplicate_block(ee)
	_check(
		copy != null
		and copy.get_input_blocks().size() == 2
		and copy.get_result_formula() != null
		and copy.get_result_formula().to_string() == "exists y. P(y)",
		"exists_elim copy keeps both inputs"
	)
	if copy != null:
		copy.queue_free()

	# WITNESS opens a prefilled Assume window.
	var premise_two = _make_premise("exists x. P(x)")
	var ee_two = main.create_rule_block("exists_elim")
	main._base_canvas.add_child(ee_two)
	ee_two.reset_size()
	ee_two.sockets[0].attach_block(premise_two, false)
	ee_two.refresh()
	_check(not ee_two._witness_button.disabled, "OPEN BRANCH is enabled before the marker")
	var before_scopes: int = main._scope_open.size()
	ee_two._on_witness_pressed()
	await process_frame
	_check(main._scope_open.size() == before_scopes + 1, "WITNESS opens an Assume window")
	if main._scope_open.size() > before_scopes:
		var witness_record = main._scope_open[-1]
		_check(
			witness_record["formula"].to_string() == "P(a)",
			"WITNESS suggests P(a)"
		)
		main.close_scope_window(witness_record["window"])
		await process_frame

	# Non-marker witness input is rejected.
	var not_marker = _make_premise("Q")
	var ee_three = main.create_rule_block("exists_elim")
	main._base_canvas.add_child(ee_three)
	ee_three.reset_size()
	ee_three.sockets[0].attach_block(_make_premise("exists x. P(x)"), false)
	ee_three.sockets[1].attach_block(not_marker, false)
	ee_three.refresh()
	_check(ee_three.get_result_formula() == null, "exists_elim rejects a non-marker witness")
