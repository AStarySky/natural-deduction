extends RefCounted

## Registry and stateless semantics for the player-facing rule set, plus the
## scoped introductions and quantifier rules used by the proof core.

const FormulaRes = preload("res://logic/formula.gd")
const FormulaOpsRes = preload("res://logic/formula_ops.gd")
const RuleDerivationRes = preload("res://logic/rule_derivation.gd")

const RULE_ORDER := [
	"impl_elim",
	"and_elim_left",
	"and_elim_right",
	"and_intro",
	"or_intro_left",
	"or_intro_right",
	"iff_elim",
	"or_elim_impl",
	"iff_intro_impl",
	"not_intro_impl",
	"double_neg_elim",
	"double_neg_intro",
	"forall_elim",
	"exists_intro",
	"forall_intro",
	"exists_elim",
]

const RULES := {
	"impl_elim": {"arity": 2, "extra": false},
	"impl_intro": {
		"arity": 1,
		"extra": false,
		"scoped": true,
		"proofs": 1,
		"assumptions": 1,
	},
	"and_elim_left": {"arity": 1, "extra": false},
	"and_elim_right": {"arity": 1, "extra": false},
	"and_intro": {"arity": 2, "extra": false},
	"or_intro_left": {"arity": 1, "extra": true},
	"or_intro_right": {"arity": 1, "extra": true},
	"iff_elim": {"arity": 2, "extra": false},
	"or_elim_impl": {"arity": 3, "extra": false},
	"iff_intro_impl": {"arity": 2, "extra": false},
	"not_intro_impl": {"arity": 2, "extra": false},
	"double_neg_elim": {"arity": 1, "extra": false},
	"double_neg_intro": {"arity": 1, "extra": false},
	"forall_elim": {"arity": 1, "extra": false, "named_extra": ["term"]},
	"exists_intro": {"arity": 1, "extra": false, "named_extra": ["var", "term"]},
	"forall_intro": {"arity": 1, "extra": false, "named_extra": ["var", "term"]},
	"exists_elim": {
		"arity": 2,
		"extra": false,
		"named_extra": ["term"],
		"scoped": true,
		"proofs": 2,
		"assumptions": 1,
	},
}

## UI palette entries. The left variants stand in for their L/R pairs; the
## rule block's side switch selects the concrete rule at runtime.
## Scoped rules are added to the UI after the scope interface is in place.
## Player-facing rules only. DS and LEM remain in the core for CLI/legacy
## proofs, but are shortcuts derivable from the cards below.
const PALETTE_ORDER := [
	"impl_elim",
	"and_elim_left",
	"and_intro",
	"or_intro_left",
	"or_elim_impl",
	"iff_intro_impl",
	"iff_elim",
	"not_intro_impl",
	"double_neg_elim",
]

## CLI argument order for scoped rules: each entry is "proof" or "assumption".
const SCOPED_CLI_LAYOUT := {
	"impl_intro": ["assumption", "proof"],
	"exists_elim": ["proof", "assumption", "proof", "term"],
}

## All rule ids in stable display order.
static func rule_ids() -> Array[String]:
	var ids: Array[String] = []
	for rule_id in RULE_ORDER:
		ids.append(str(rule_id))
	return ids

## Compact rule list used by the in-game palette.
static func palette_ids() -> Array[String]:
	var ids: Array[String] = []
	for rule_id in PALETTE_ORDER:
		ids.append(str(rule_id))
	return ids

## Whether a rule needs assumption scopes and proof branches.
static func is_scoped(rule_id: String) -> bool:
	if not RULES.has(rule_id):
		return false
	return bool(RULES[rule_id].get("scoped", false))

static func proof_count(rule_id: String) -> int:
	if not RULES.has(rule_id):
		return 0
	return int(RULES[rule_id].get("proofs", 0))

static func assumption_count(rule_id: String) -> int:
	if not RULES.has(rule_id):
		return 0
	return int(RULES[rule_id].get("assumptions", 0))

static func scoped_cli_layout(rule_id: String) -> Array:
	if SCOPED_CLI_LAYOUT.has(rule_id):
		return SCOPED_CLI_LAYOUT[rule_id].duplicate()
	return []

## Comma-separated list of supported rules, for help and error messages.
static func rule_names_text() -> String:
	var text := ""
	for rule_id in RULE_ORDER:
		if text != "":
			text += ", "
		text += str(rule_id)
	return text

## Number of premise slots for a rule; -1 when the rule is unknown.
static func arity(rule_id: String) -> int:
	if not RULES.has(rule_id):
		return -1
	return int(RULES[rule_id]["arity"])

## Whether a rule requires an explicitly supplied extra formula.
static func takes_extra(rule_id: String) -> bool:
	if not RULES.has(rule_id):
		return false
	return bool(RULES[rule_id]["extra"])

## Ordered named extra slots for quantifier rules (var/term), or an empty array.
static func named_extra_keys(rule_id: String) -> Array[String]:
	var result: Array[String] = []
	if not RULES.has(rule_id):
		return result
	for key in RULES[rule_id].get("named_extra", []):
		result.append(str(key))
	return result

## Whether a rule takes structured var/term extras instead of a formula.
static func takes_named_extra(rule_id: String) -> bool:
	return not named_extra_keys(rule_id).is_empty()

## Apply one rule to already-parsed premise formulas.
##
## Returns a RuleDerivation whose premise_order lists supplied premise indices
## in canonical rule-slot order. No nodes are created here.
static func derive(
	rule_id: String,
	premises: Array,
	extra_formula = null,
	extra_data: Dictionary = {}
) -> RuleDerivationRes:
	if not RULES.has(rule_id):
		return _failure(
			"unknown rule '%s'; available rules: %s" % [rule_id, rule_names_text()]
		)
	if is_scoped(rule_id):
		return _failure(
			"%s is a scoped rule and needs assumption ids; use the scoped proof application"
			% rule_id
		)

	var expected_arity := arity(rule_id)
	if premises.size() != expected_arity:
		return _failure(
			"%s expects %d premise id(s), got %d" % [rule_id, expected_arity, premises.size()]
		)

	if takes_named_extra(rule_id):
		if extra_formula != null:
			return _failure(
				"%s takes named var/term extras, not a formula" % rule_id
			)
		var extra_error := _named_extra_error(rule_id, extra_data)
		if not extra_error.is_empty():
			return _failure(extra_error)
		return _derive_named(rule_id, premises, extra_data)

	if not extra_data.is_empty():
		return _failure("%s does not take named var/term extras" % rule_id)

	if takes_extra(rule_id):
		if extra_formula == null:
			return _failure(
				"%s: missing extra formula (the other side of the disjunction); usage: apply %s <id> <formula>"
				% [rule_id, rule_id]
			)
	else:
		if extra_formula != null:
			return _failure(
				"%s does not take an extra formula; got '%s'"
				% [rule_id, extra_formula.to_string()]
			)

	match rule_id:
		"impl_elim":
			return _impl_elim(premises[0], premises[1])
		"and_elim_left":
			return _and_elim_left(premises[0])
		"and_elim_right":
			return _and_elim_right(premises[0])
		"and_intro":
			return _success(
				FormulaRes.new(FormulaRes.Kind.AND, "", premises[0], premises[1]),
				[0, 1]
			)
		"or_intro_left":
			return _success(
				FormulaRes.new(FormulaRes.Kind.OR, "", premises[0], extra_formula),
				[0]
			)
		"or_intro_right":
			return _success(
				FormulaRes.new(FormulaRes.Kind.OR, "", extra_formula, premises[0]),
				[0]
			)
		"or_elim_impl":
			return _or_elim_impl(premises)
		"iff_intro_impl":
			return _iff_intro_impl(premises[0], premises[1])
		"not_intro_impl":
			return _not_intro_impl(premises[0], premises[1])
		"iff_elim":
			return _iff_elim(premises[0], premises[1])
		"double_neg_elim":
			return _double_neg_elim(premises[0])
		"double_neg_intro":
			return _double_neg_intro(premises[0])

	return _failure("rule '%s' is registered but has no implementation" % rule_id)

## Validate the named extra dictionary for a quantifier rule.
static func _named_extra_error(rule_id: String, extra_data: Dictionary) -> String:
	var keys := named_extra_keys(rule_id)
	if extra_data.is_empty():
		return "%s: missing named extras (%s); usage: apply %s %s" % [
			rule_id,
			", ".join(keys),
			rule_id,
			" ".join(keys),
		]
	for key in extra_data.keys():
		if not keys.has(str(key)):
			return "%s: unexpected extra '%s'" % [rule_id, str(key)]
	for key in keys:
		if not extra_data.has(key):
			return "%s: missing extra '%s'" % [rule_id, key]
		var value := str(extra_data[key])
		if not FormulaOpsRes.is_term_name(value):
			return "%s: extra '%s' must be an identifier, got '%s'" % [
				rule_id,
				key,
				value,
			]
	return ""

## Formula-level semantics for the three non-scoped quantifier rules.
static func _derive_named(
	rule_id: String,
	premises: Array,
	extra_data: Dictionary
) -> RuleDerivationRes:
	match rule_id:
		"forall_elim":
			return _forall_elim(premises[0], str(extra_data["term"]))
		"exists_intro":
			return _exists_intro(
				premises[0],
				str(extra_data["var"]),
				str(extra_data["term"])
			)
		"forall_intro":
			return _forall_intro(
				premises[0],
				str(extra_data["var"]),
				str(extra_data["term"])
			)
	return _failure("rule '%s' has no named-extra implementation" % rule_id)

## Universal elimination: forall x. φ |- φ[t/x].
static func _forall_elim(premise: FormulaRes, term: String) -> RuleDerivationRes:
	if premise.kind != FormulaRes.Kind.FORALL or premise.left == null:
		return _failure(
			"forall_elim: expected a universally quantified premise 'forall x. φ', got '%s'"
			% premise.to_string()
		)
	var result = FormulaOpsRes.substitute(
		premise.left,
		str(premise.bound_var),
		term
	)
	return _success(result, [0])

## Existential introduction: φ[t/x] |- exists x. φ.
static func _exists_intro(
	premise: FormulaRes,
	variable: String,
	term: String
) -> RuleDerivationRes:
	if variable == term:
		return _failure(
			"exists_intro: witness '%s' must differ from the bound variable" % term
		)
	if FormulaOpsRes.has_free_term(premise, variable):
		return _failure(
			"exists_intro: variable '%s' already occurs free in the premise '%s'"
			% [variable, premise.to_string()]
		)
	var body = FormulaOpsRes.abstract_const(premise, term, variable)
	var result := FormulaRes.new(
		FormulaRes.Kind.EXISTS,
		"",
		body,
		null,
		null,
		variable
	)
	return _success(result, [0])

## Universal introduction: φ[c/x] |- forall x. φ, provided c is fresh.
## Context/premise freshness is checked by ProofTree, which has access to the
## proof context and the premises used by this branch.
static func _forall_intro(
	premise: FormulaRes,
	variable: String,
	term: String
) -> RuleDerivationRes:
	if variable == term:
		return _failure(
			"forall_intro: eigenconstant '%s' must differ from the bound variable" % term
		)
	if FormulaOpsRes.has_free_term(premise, variable):
		return _failure(
			"forall_intro: variable '%s' already occurs free in the premise '%s'"
			% [variable, premise.to_string()]
		)
	var body = FormulaOpsRes.abstract_const(premise, term, variable)
	var result := FormulaRes.new(
		FormulaRes.Kind.FORALL,
		"",
		body,
		null,
		null,
		variable
	)
	return _success(result, [0])

## Modus ponens: A, A -> B |- B (either input order).
static func _impl_elim(first: FormulaRes, second: FormulaRes) -> RuleDerivationRes:
	# Given order: first is the implication, second its antecedent.
	if first.kind == FormulaRes.Kind.IMPLIES and first.left.equals(second):
		return _success(first.right, [1, 0])
	# Swapped order: second is the implication, first its antecedent.
	if second.kind == FormulaRes.Kind.IMPLIES and second.left.equals(first):
		return _success(second.right, [0, 1])
	return _failure(
		"impl_elim: no matching implication found; expected a premise of form 'A -> ?' or '? -> ?' whose antecedent equals the other premise (either order); got '%s' and '%s'"
		% [first.to_string(), second.to_string()]
	)

## Left conjunction elimination: A & B |- A.
static func _and_elim_left(premise: FormulaRes) -> RuleDerivationRes:
	if premise.kind != FormulaRes.Kind.AND:
		return _failure(
			"and_elim_left: expected a conjunction 'A & B', got '%s'" % premise.to_string()
		)
	return _success(premise.left, [0])

## Right conjunction elimination: A & B |- B.
static func _and_elim_right(premise: FormulaRes) -> RuleDerivationRes:
	if premise.kind != FormulaRes.Kind.AND:
		return _failure(
			"and_elim_right: expected a conjunction 'A & B', got '%s'" % premise.to_string()
		)
	return _success(premise.right, [0])

## Derived ∨E: A | B, A -> C, B -> C |- C.
static func _or_elim_impl(premises: Array) -> RuleDerivationRes:
	if premises.size() != 3:
		return _failure("or_elim_impl: expected a disjunction and two implications")
	var disjunction = null
	var implications: Array = []
	for premise in premises:
		if premise.kind == FormulaRes.Kind.OR and disjunction == null:
			disjunction = premise
		elif premise.kind == FormulaRes.Kind.IMPLIES:
			implications.append(premise)
	if disjunction == null or implications.size() != 2:
		return _failure(
			"or_elim_impl: expected one disjunction and two implications; got %s"
			% _formulas_text(premises)
		)
	var left_impl = null
	var right_impl = null
	# Fill each side at most once. When both disjuncts are equal (A | A), the
	# second implication must go to the still-empty right side instead of
	# overwriting the left one.
	for implication in implications:
		if left_impl == null and implication.left.equals(disjunction.left):
			left_impl = implication
		elif right_impl == null and implication.left.equals(disjunction.right):
			right_impl = implication
	if left_impl == null or right_impl == null:
		return _failure(
			"or_elim_impl: implication antecedents must match both sides of '%s'"
			% disjunction.to_string()
		)
	if not left_impl.right.equals(right_impl.right):
		return _failure(
			"or_elim_impl: both implications must have the same consequent; got '%s' and '%s'"
			% [left_impl.right.to_string(), right_impl.right.to_string()]
		)
	return _success(left_impl.right, [0, 1, 2])

## Derived ↔I: A -> B, B -> A |- A <-> B.
static func _iff_intro_impl(first: FormulaRes, second: FormulaRes) -> RuleDerivationRes:
	if first.kind != FormulaRes.Kind.IMPLIES or second.kind != FormulaRes.Kind.IMPLIES:
		return _failure("iff_intro_impl: expected two implications")
	if not first.left.equals(second.right) or not first.right.equals(second.left):
		return _failure(
			"iff_intro_impl: implications must be converses; got '%s' and '%s'"
			% [first.to_string(), second.to_string()]
		)
	return _success(
		FormulaRes.new(FormulaRes.Kind.IFF, "", first.left, first.right),
		[0, 1]
	)

## Derived ¬I: A -> B and A -> ~B |- ~A.
static func _not_intro_impl(first: FormulaRes, second: FormulaRes) -> RuleDerivationRes:
	var pair := _contradictory_implications(first, second)
	if not pair.ok:
		return pair
	return _success(FormulaRes.new(FormulaRes.Kind.NOT, "", pair.formula), [0, 1])

## Shared checker for implication-encoded contradictions.
static func _contradictory_implications(first: FormulaRes, second: FormulaRes) -> RuleDerivationRes:
	if first.kind != FormulaRes.Kind.IMPLIES or second.kind != FormulaRes.Kind.IMPLIES:
		return _failure("expected two implications")
	if not first.left.equals(second.left):
		return _failure("both implications must share the same antecedent")
	var contradiction := false
	if first.right.kind == FormulaRes.Kind.NOT and first.right.left != null and first.right.left.equals(second.right):
		contradiction = true
	if second.right.kind == FormulaRes.Kind.NOT and second.right.left != null and second.right.left.equals(first.right):
		contradiction = true
	if not contradiction:
		return _failure("the consequents must be a contradiction B / ~B")
	var output := RuleDerivationRes.new()
	output.ok = true
	output.formula = first.left
	output.premise_order = [0, 1]
	return output

static func _formulas_text(formulas: Array) -> String:
	var parts: Array[String] = []
	for formula in formulas:
		parts.append(formula.to_string())
	return ", ".join(parts)

## Biconditional elimination in either direction.
static func _iff_elim(first: FormulaRes, second: FormulaRes) -> RuleDerivationRes:
	if first.kind == FormulaRes.Kind.IFF:
		if first.left.equals(second):
			return _success(first.right, [1, 0])
		if first.right.equals(second):
			return _success(first.left, [1, 0])
	if second.kind == FormulaRes.Kind.IFF:
		if second.left.equals(first):
			return _success(second.right, [0, 1])
		if second.right.equals(first):
			return _success(second.left, [0, 1])
	return _failure(
		"iff_elim: expected a formula and a biconditional containing it; got '%s' and '%s'"
		% [first.to_string(), second.to_string()]
	)

## Double-negation elimination: ~~A |- A.
static func _double_neg_elim(premise: FormulaRes) -> RuleDerivationRes:
	if premise.kind != FormulaRes.Kind.NOT or premise.left == null or premise.left.kind != FormulaRes.Kind.NOT:
		return _failure(
			"double_neg_elim: expected a double negation '~~A', got '%s'" % premise.to_string()
		)
	return _success(premise.left.left, [0])

## Double-negation introduction: A |- ~~A.
static func _double_neg_intro(premise: FormulaRes) -> RuleDerivationRes:
	var negated := FormulaRes.new(FormulaRes.Kind.NOT, "", premise)
	return _success(FormulaRes.new(FormulaRes.Kind.NOT, "", negated), [0])

## Build a successful derivation.
static func _success(conclusion: FormulaRes, order: Array = []) -> RuleDerivationRes:
	var result := RuleDerivationRes.new()
	result.ok = true
	result.formula = conclusion
	result.premise_order = order.duplicate()
	return result

## Build a failed derivation.
static func _failure(message: String) -> RuleDerivationRes:
	var result := RuleDerivationRes.new()
	result.ok = false
	result.error = message
	return result
