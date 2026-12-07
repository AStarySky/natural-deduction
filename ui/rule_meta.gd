extends RefCounted

## Human-readable names and one-line semantics for icon-only rule blocks.

static func title(rule_id: String) -> String:
	match rule_id:
		"impl_elim":
			return "Implication elimination"
		"impl_intro":
			return "Implication introduction"
		"and_intro":
			return "Conjunction introduction"
		"and_elim_left", "and_elim_right":
			return "Conjunction elimination (L/R)"
		"or_intro_left", "or_intro_right":
			return "Disjunction introduction (L/R)"
		"or_elim_impl":
			return "Disjunction elimination"
		"iff_intro_impl":
			return "Biconditional introduction"
		"iff_elim":
			return "Biconditional elimination"
		"not_intro_impl":
			return "Negation introduction"
		"double_neg_elim":
			return "Double negation elimination"
		"double_neg_intro":
			return "Double negation introduction"
		"forall_elim":
			return "Universal elimination"
		"forall_intro":
			return "Universal introduction"
		"exists_intro":
			return "Existential introduction"
		"exists_elim":
			return "Existential elimination"
	return rule_id

static func description(rule_id: String) -> String:
	match rule_id:
		"impl_elim":
			return "A and A -> B give B."
		"impl_intro":
			return "Assume A, prove B, get A -> B."
		"and_intro":
			return "A and B give A & B."
		"and_elim_left", "and_elim_right":
			return "A & B gives A or B; switch L/R."
		"or_intro_left", "or_intro_right":
			return "Prove one side, pick the other: A | B."
		"or_elim_impl":
			return "A | B, A -> C and B -> C give C."
		"iff_intro_impl":
			return "A -> B and B -> A give A <-> B."
		"iff_elim":
			return "A and A <-> B give B (either order)."
		"not_intro_impl":
			return "A -> B and A -> ~B give ~A."
		"double_neg_elim":
			return "~~A gives A."
		"double_neg_intro":
			return "A gives ~~A."
		"forall_elim":
			return "forall x. P(x) gives P(a) for any a."
		"forall_intro":
			return "P(c) gives forall x. P(x), if c is a new constant."
		"exists_intro":
			return "P(a) gives exists x. P(x), with a as the witness."
		"exists_elim":
			return "exists x. P(x) and a WITNESS branch give what it proves."
	return ""

static func tooltip(rule_id: String) -> String:
	var text := title(rule_id)
	var detail := description(rule_id)
	if detail.is_empty():
		return text
	return text + "\n" + detail
