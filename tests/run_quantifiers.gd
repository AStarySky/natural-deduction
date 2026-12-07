extends SceneTree

## Headless tests for the first-order quantifier core and CLI:
## predicate/quantifier parsing, capture-avoiding substitution/abstraction,
## the four rules, freshness side conditions, and apply/validate parity.

const ParserRes = preload("res://logic/formula_parser.gd")
const FormulaRes = preload("res://logic/formula.gd")
const FormulaOpsRes = preload("res://logic/formula_ops.gd")
const RulesRes = preload("res://logic/rules.gd")
const CliSessionRes = preload("res://cli/cli_session.gd")

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run()
	print("QUANTIFIER RESULT: %d checks, %d failed" % [checks, failures])
	quit(0 if failures == 0 else 1)

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("QUANTIFIER CHECK FAILED: " + label)

func _parse(text: String):
	return ParserRes.new(text).parse()

func _f(text: String):
	var parsed = _parse(text)
	if not parsed.ok:
		return null
	return parsed.formula

func _formula_text(text: String) -> String:
	var parsed = _parse(text)
	if not parsed.ok:
		return "<parse error: %s>" % parsed.error
	return parsed.formula.to_string()

func _session(commands: Array) -> Dictionary:
	var session := CliSessionRes.new()
	var results: Array = []
	for command in commands:
		results.append(session.execute(str(command)))
	return {"session": session, "results": results}

func _last(commands: Array):
	return _session(commands)["results"][-1]

func _run() -> void:
	_test_parser()
	_test_formula_ops()
	_test_forall_elim()
	_test_exists_intro()
	_test_forall_intro()
	_test_exists_elim()
	_test_cli_errors()
	_test_existing_propositional_surface()

func _test_parser() -> void:
	_check(_formula_text("forall x. P(x)") == "forall x. P(x)", "parse ASCII forall")
	_check(_formula_text("∀x. P(x)") == "forall x. P(x)", "Unicode forall normalizes to ASCII")
	_check(_formula_text("exists y. R(x, y)") == "exists y. R(x, y)", "parse ASCII exists")
	_check(_formula_text("∃y. R(x,y)") == "exists y. R(x, y)", "Unicode exists normalizes to ASCII")
	_check(_formula_text("forall x P(x)") == "forall x. P(x)", "dot is optional after binder")
	_check(_formula_text("P (x)") == "P(x)", "whitespace before predicate args is ignored")
	_check(_formula_text("R(x,y)") == "R(x, y)", "predicate arguments are comma separated")
	_check(
		_formula_text("forall x. forall y. R(x, y)")
		== "forall x. forall y. R(x, y)",
		"nested quantifiers"
	)

	var tight = _f("forall x. P(x) & Q")
	_check(tight != null and tight.kind == FormulaRes.Kind.AND, "tight scope produces a conjunction")
	_check(
		tight != null and tight.left.kind == FormulaRes.Kind.FORALL,
		"tight scope keeps the quantifier on the left"
	)
	_check(
		_formula_text("forall x. (P(x) & Q)") == "forall x. (P(x) & Q)",
		"parenthesized body quantifies the conjunction"
	)
	_check(
		_formula_text("~forall x. P(x)") == "~forall x. P(x)",
		"negated quantifier"
	)

	# Round-trip every new form.
	for text in [
		"forall x. P(x)",
		"exists y. R(x, y)",
		"forall x. (P(x) & Q)",
		"forall x. forall y. R(x, y)",
		"~forall x. P(x)",
		"P(x) -> exists y. R(x, y)",
	]:
		var parsed = _parse(text)
		_check(parsed.ok, "round-trip parse: " + text)
		if parsed.ok:
			var reparsed = _parse(parsed.formula.to_string())
			_check(
				reparsed.ok and reparsed.formula.equals(parsed.formula),
				"round-trip stable: " + text
			)

	# Malformed inputs must fail cleanly.
	for text in [
		"P(",
		"P()",
		"P(f(x))",
		"forall . P(x)",
		"exists 1. P(x)",
		"forall x.",
		"P(x, y",
		"P(x,)",
	]:
		_check(not _parse(text).ok, "malformed input rejected: " + text)

func _test_formula_ops() -> void:
	_check(FormulaOpsRes.is_term_name("x"), "identifier x")
	_check(FormulaOpsRes.is_term_name("a1"), "identifier a1")
	_check(not FormulaOpsRes.is_term_name("a-b"), "hyphen rejected in identifier")
	_check(not FormulaOpsRes.is_term_name("1a"), "identifier cannot start with a digit")
	_check(
		FormulaOpsRes.fresh_term_name("y", {"y": true}) == "y1",
		"fresh name appends 1"
	)
	_check(
		FormulaOpsRes.fresh_term_name("y", {"y": true, "y1": true}) == "y2",
		"fresh name skips used suffixes"
	)

	var free_formula = _f("forall x. R(x, a)")
	_check(
		free_formula != null
		and FormulaOpsRes.free_terms(free_formula).has("a")
		and not FormulaOpsRes.free_terms(free_formula).has("x"),
		"free terms ignore bound variables"
	)
	_check(
		free_formula != null and not FormulaOpsRes.has_free_term(free_formula, "x"),
		"bound variable is not free"
	)
	_check(
		FormulaOpsRes.abstract_const(_f("P(c)"), "c", "x").to_string() == "P(x)",
		"abstract constant to variable"
	)
	_check(
		FormulaOpsRes.substitute(_f("exists y. R(x, y)"), "x", "c").to_string()
		== "exists y. R(c, y)",
		"basic substitution"
	)
	_check(
		FormulaOpsRes.substitute(_f("exists y. R(x, y)"), "x", "y").to_string()
		== "exists y1. R(y, y1)",
		"substitution avoids capture by renaming the binder"
	)
	_check(
		FormulaOpsRes.substitute(_f("forall x. P(x)"), "x", "a").to_string()
		== "forall x. P(x)",
		"substitution stops at a shadowing binder"
	)
	_check(
		FormulaOpsRes.substitute(_f("R(x, y)"), "x", "a").to_string() == "R(a, y)",
		"substitution in predicate terms"
	)
	_check(
		FormulaOpsRes.abstract_const(_f("forall x. R(c, x)"), "c", "x").to_string()
		== "forall x1. R(x, x1)",
		"abstraction renames a colliding binder"
	)
	_check(
		FormulaOpsRes.abstract_const(_f("forall c. R(c)"), "c", "x").to_string()
		== "forall c. R(c)",
		"abstraction stops at a shadowing binder"
	)

func _test_forall_elim() -> void:
	var results = _session([
		"premise forall x. P(x)",
		"goal P(a)",
		"apply forall_elim p1 a",
		"validate",
	])["results"]
	var applied = results[2]
	var validated = results[3]
	_check(applied.ok, "forall_elim applies")
	_check(
		applied.node != null and applied.node.formula.to_string() == "P(a)",
		"forall_elim result"
	)
	_check(validated.validation != null and validated.validation.ok, "forall_elim validates")

	var capture = _last([
		"premise forall x. exists y. R(x, y)",
		"apply forall_elim p1 y",
	])
	_check(
		capture.ok
		and capture.node.formula.to_string() == "exists y1. R(y, y1)",
		"forall_elim capture avoidance"
	)

	var wrong = _last([
		"premise P(a)",
		"apply forall_elim p1 a",
	])
	_check(not wrong.ok, "forall_elim rejects a non-quantified premise")

	var unicode_results = _session([
		"premise ∀x. P(x)",
		"apply forall_elim p1 a",
	])["results"]
	_check(
		unicode_results[0].lines[0].contains("forall x. P(x)"),
		"CLI displays Unicode quantifier input as ASCII"
	)
	_check(
		unicode_results[1].ok
		and unicode_results[1].node.formula.to_string() == "P(a)",
		"CLI applies a rule to a Unicode quantifier"
	)

func _test_exists_intro() -> void:
	var results = _session([
		"premise P(a)",
		"goal exists x. P(x)",
		"apply exists_intro p1 x a",
		"validate",
	])["results"]
	var applied = results[2]
	var validated = results[3]
	_check(applied.ok, "exists_intro applies")
	_check(
		applied.node != null and applied.node.formula.to_string() == "exists x. P(x)",
		"exists_intro result"
	)
	_check(validated.validation != null and validated.validation.ok, "exists_intro validates")

	var capture = _last([
		"premise forall x. R(c, x)",
		"apply exists_intro p1 x c",
	])
	_check(
		capture.ok
		and capture.node.formula.to_string() == "exists x. forall x1. R(x, x1)",
		"exists_intro abstraction renames a colliding binder"
	)

	var same = _last([
		"premise P(a)",
		"apply exists_intro p1 a a",
	])
	_check(not same.ok, "exists_intro rejects variable == term")

	var free_var = _last([
		"premise R(x)",
		"apply exists_intro p1 x a",
	])
	_check(not free_var.ok, "exists_intro rejects a variable already free in the premise")

func _test_forall_intro() -> void:
	var results = _session([
		"premise forall y. P(y)",
		"goal forall x. P(x)",
		"apply forall_elim p1 c",
		"apply forall_intro n1 x c",
		"validate",
	])["results"]
	var applied = results[3]
	var validated = results[4]
	_check(applied.ok, "forall_intro applies with a fresh constant")
	_check(
		applied.node != null and applied.node.formula.to_string() == "forall x. P(x)",
		"forall_intro result"
	)
	_check(
		validated.validation != null and validated.validation.ok,
		"forall_intro validates"
	)
	_check(
		applied.node != null
		and applied.node.to_line().contains("var: x")
		and applied.node.to_line().contains("term: c"),
		"forall_intro tree line records var and term"
	)

	var used_premise = _last([
		"premise P(a)",
		"apply forall_intro p1 x a",
	])
	_check(not used_premise.ok, "forall_intro rejects a constant used by the premise")
	_check(
		not used_premise.ok
		and str(used_premise.error).contains("used premise"),
		"forall_intro reports the used premise"
	)

	var unrelated_results = _session([
		"premise P(a)",
		"premise forall y. P(y)",
		"goal forall x. P(x)",
		"apply forall_elim p2 c",
		"apply forall_intro n1 x c",
		"validate",
	])["results"]
	_check(
		unrelated_results[4].ok
		and unrelated_results[5].validation != null
		and unrelated_results[5].validation.ok,
		"unused premise does not block forall_intro"
	)

	var open_assumption = _last([
		"assume P(a)",
		"apply forall_intro a1 x a",
	])
	_check(not open_assumption.ok, "forall_intro rejects an undischarged assumption")

	var discharged_results = _session([
		"assume P(a)",
		"apply impl_intro a1 a1",
		"goal forall x. (P(x) -> P(x))",
		"apply forall_intro n1 x a",
		"validate",
	])["results"]
	_check(
		discharged_results[3].ok
		and discharged_results[4].validation != null
		and discharged_results[4].validation.ok,
		"discharged assumption does not block forall_intro"
	)

	var same = _last([
		"premise forall x. P(x)",
		"apply forall_elim p1 x",
		"apply forall_intro n1 x x",
	])
	_check(not same.ok, "forall_intro rejects eigenconstant == bound variable")

	var free_var = _last([
		"premise P(x)",
		"apply forall_intro p1 x a",
	])
	_check(not free_var.ok, "forall_intro rejects a variable already free in the premise")

	var tamper = _session([
		"premise forall y. P(y)",
		"goal forall x. P(x)",
		"apply forall_elim p1 c",
		"apply forall_intro n1 x c",
	])
	var tampered_node = tamper["results"][3].node
	tampered_node.extra["term"] = "a"
	var tampered_validation = tamper["session"].execute("validate")
	_check(
		tampered_validation.validation != null
		and not tampered_validation.validation.ok,
		"tampered forall_intro extra fails validation"
	)

func _test_exists_elim() -> void:
	var results = _session([
		"premise exists x. P(x)",
		"premise Q",
		"goal Q",
		"assume P(a)",
		"apply exists_elim p1 a1 p2 a",
		"validate",
	])["results"]
	var applied = results[4]
	var validated = results[5]
	_check(applied.ok, "exists_elim applies")
	_check(
		applied.node != null and applied.node.formula.to_string() == "Q",
		"exists_elim result"
	)
	_check(
		validated.validation != null and validated.validation.ok,
		"exists_elim validates"
	)
	_check(
		applied.node != null and applied.node.to_line().contains("term: a"),
		"exists_elim tree line records the witness"
	)

	var using_witness_results = _session([
		"premise exists x. P(x)",
		"premise forall x. (P(x) -> Q)",
		"goal Q",
		"assume P(a)",
		"apply forall_elim p2 a",
		"apply impl_elim a1 n1",
		"apply exists_elim p1 a1 n2 a",
		"validate",
	])["results"]
	_check(
		using_witness_results[6].ok
		and using_witness_results[7].validation != null
		and using_witness_results[7].validation.ok,
		"exists_elim discharges a branch that uses the witness"
	)

	var depends_on_witness = _session([
		"premise Q",
		"assume P(a)",
		"apply exists_intro a1 x a",
		"apply exists_elim n1 a1 p1 a",
	])["results"][3]
	_check(
		not depends_on_witness.ok
		and str(depends_on_witness.error).contains("depends on the witness"),
		"exists_elim rejects an existential premise depending on the witness"
	)

	var witness_in_conclusion = _last([
		"premise exists x. P(x)",
		"assume P(a)",
		"apply exists_elim p1 a1 a1 a",
	])
	_check(not witness_in_conclusion.ok, "exists_elim rejects a witness in the conclusion")

	var witness_in_premise = _last([
		"premise exists x. P(x)",
		"premise R(a)",
		"premise R(a) -> Q",
		"assume P(a)",
		"apply impl_elim p2 p3",
		"apply exists_elim p1 a1 n1 a",
	])
	_check(not witness_in_premise.ok, "exists_elim rejects a witness used by a branch premise")

	var wrong_assumption = _last([
		"premise exists x. P(x)",
		"premise Q",
		"assume R(a)",
		"apply exists_elim p1 a1 p2 a",
	])
	_check(not wrong_assumption.ok, "exists_elim rejects a mismatched witness assumption")

	var witness_in_exists = _last([
		"premise exists y. R(a, y)",
		"premise Q",
		"assume R(a, a)",
		"apply exists_elim p1 a1 p2 a",
	])
	_check(not witness_in_exists.ok, "exists_elim rejects a witness in the existential formula")

	var same = _last([
		"premise exists x. P(x)",
		"premise Q",
		"assume P(x)",
		"apply exists_elim p1 a1 p2 x",
	])
	_check(not same.ok, "exists_elim rejects witness == bound variable")

func _test_cli_errors() -> void:
	var missing = _last(["apply forall_elim p1"])
	_check(not missing.ok, "forall_elim missing term errors")
	_check(str(missing.error).contains("usage:"), "forall_elim usage in error")

	var extra = _last(["apply forall_elim p1 a b"])
	_check(not extra.ok, "forall_elim extra argument errors")

	var missing_intro = _last(["apply exists_intro p1 x"])
	_check(not missing_intro.ok, "exists_intro missing term errors")

	var missing_elim = _last(["apply exists_elim p1 a1 p2"])
	_check(not missing_elim.ok, "exists_elim missing term errors")

	var bad_name = _last(["apply forall_elim p1 a-b"])
	_check(not bad_name.ok, "invalid term identifier errors")

	var missing_named = RulesRes.derive(
		"forall_elim",
		[_f("forall x. P(x)")],
		null,
		{}
	)
	_check(
		not missing_named.ok
		and str(missing_named.error).contains("missing named extras"),
		"derive reports missing named extras"
	)

func _test_existing_propositional_surface() -> void:
	_check(_formula_text("P -> Q & R") == "P -> Q & R", "old precedence unchanged")
	_check(
		_formula_text("~P <-> (Q | R)") == "~P <-> Q | R",
		"old parenthesization unchanged"
	)
	var old = _last([
		"premise P",
		"premise P -> Q",
		"goal Q",
		"apply impl_elim p1 p2",
		"validate",
	])
	_check(old.ok and old.validation.ok, "propositional CLI unchanged")
