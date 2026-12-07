extends RefCounted

## Formula semantics for rules whose premises include proof branches and
## assumptions. Scope/context checks live in ProofTree; this module only
## validates shapes and produces the resulting formula.

const FormulaRes = preload("res://logic/formula.gd")
const FormulaOpsRes = preload("res://logic/formula_ops.gd")
const RuleDerivationRes = preload("res://logic/rule_derivation.gd")
const RulesRes = preload("res://logic/rules.gd")

## Derive the conclusion formula for a scoped rule.
static func derive(
	rule_id: String,
	proofs: Array,
	assumptions: Array,
	extra_data: Dictionary = {}
) -> RuleDerivationRes:
	if not extra_data.is_empty() and rule_id != "exists_elim":
		return _failure("%s does not take named var/term extras" % rule_id)
	match rule_id:
		"impl_intro":
			return _impl_intro(proofs, assumptions)
		"exists_elim":
			return _exists_elim(proofs, assumptions, extra_data)
	return _failure("%s is not a scoped rule" % rule_id)

## Existential elimination: exists x. φ, [φ[c/x]] ... ψ |- ψ.
## The witness assumption must be the instance for the supplied fresh constant.
static func _exists_elim(
	proofs: Array,
	assumptions: Array,
	extra_data: Dictionary
) -> RuleDerivationRes:
	if proofs.size() != 2 or assumptions.size() != 1:
		return _failure("exists_elim: expected an existential proof and one branch proof")
	var existence = proofs[0]
	if existence.kind != FormulaRes.Kind.EXISTS or existence.left == null:
		return _failure(
			"exists_elim: first proof must conclude a formula 'exists x. φ', got '%s'"
			% existence.to_string()
		)
	var term := str(extra_data.get("term", ""))
	if not FormulaOpsRes.is_term_name(term):
		return _failure("exists_elim: missing or invalid witness term")
	if term == str(existence.bound_var):
		return _failure(
			"exists_elim: witness '%s' must differ from the bound variable" % term
		)
	if FormulaOpsRes.has_free_term(existence, term):
		return _failure(
			"exists_elim: witness '%s' occurs free in '%s'"
			% [term, existence.to_string()]
		)
	var expected = FormulaOpsRes.substitute(
		existence.left,
		str(existence.bound_var),
		term
	)
	if not assumptions[0].equals(expected):
		return _failure(
			"exists_elim: witness assumption '%s' must be '%s'"
			% [assumptions[0].to_string(), expected.to_string()]
		)
	return _success(proofs[1])

static func _impl_intro(proofs: Array, assumptions: Array) -> RuleDerivationRes:
	if proofs.size() != 1 or assumptions.size() != 1:
		return _failure("impl_intro: expected one proof and one assumption")
	var implication := FormulaRes.new(FormulaRes.Kind.IMPLIES, "", assumptions[0], proofs[0])
	return _success(implication)

static func _success(formula: FormulaRes) -> RuleDerivationRes:
	var result := RuleDerivationRes.new()
	result.ok = true
	result.formula = formula
	return result

static func _failure(message: String) -> RuleDerivationRes:
	var result := RuleDerivationRes.new()
	result.ok = false
	result.error = message
	return result
