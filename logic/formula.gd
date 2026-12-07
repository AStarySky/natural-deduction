extends RefCounted

## Immutable formula AST, represented as a tagged union. Propositional atoms
## live alongside predicate applications and first-order quantifiers.
##
## Build nodes with the script constructor via the preloaded FormulaRes alias:
##   FormulaRes.new(FormulaRes.Kind.ATOM, "A")
##   FormulaRes.new(FormulaRes.Kind.IMPLIES, "", left, right)
##   FormulaRes.new(FormulaRes.Kind.PRED, "P", null, null, ["x"])
##   FormulaRes.new(FormulaRes.Kind.FORALL, "", body, null, null, "x")
## Nodes are never mutated after construction; rules always build new formulas.
## No class_name is declared so headless -s runs do not depend on the editor's
## global class cache.

enum Kind { ATOM, NOT, AND, OR, IMPLIES, IFF, PRED, FORALL, EXISTS }

## Which kind of formula this node is.
var kind: Kind = Kind.ATOM
## Atom name (ATOM) or predicate name (PRED).
var atom_name: String = ""
## Left operand; for NOT this is the negated child, for quantified formulas
## this is the body. Untyped for headless preload compatibility; values are
## always Formula script instances or null.
var left = null
## Right operand (unused for atoms, negations and quantifiers).
var right = null
## PRED arguments; term identifiers in source order.
var terms: Array = []
## Bound variable name for FORALL/EXISTS.
var bound_var: String = ""

func _init(
	p_kind: Kind,
	p_atom_name: String = "",
	p_left = null,
	p_right = null,
	p_terms = null,
	p_bound_var: String = ""
) -> void:
	kind = p_kind
	atom_name = p_atom_name
	left = p_left
	right = p_right
	terms = []
	if p_terms != null:
		for term in p_terms:
			terms.append(str(term))
	bound_var = p_bound_var

## Structural equality; atom/predicate/binder names and terms must match.
func equals(other) -> bool:
	if other == null:
		return false
	if kind != other.kind:
		return false
	match kind:
		Kind.ATOM:
			return atom_name == other.atom_name
		Kind.NOT:
			return left.equals(other.left)
		Kind.AND, Kind.OR, Kind.IMPLIES, Kind.IFF:
			return left.equals(other.left) and right.equals(other.right)
		Kind.PRED:
			if atom_name != other.atom_name or terms.size() != other.terms.size():
				return false
			for index in range(terms.size()):
				if str(terms[index]) != str(other.terms[index]):
					return false
			return true
		Kind.FORALL, Kind.EXISTS:
			return bound_var == other.bound_var and left.equals(other.left)
	return false

## Render the formula with explicit structure using ASCII connectives.
func to_string() -> String:
	return _render()

## Unicode display form for UI labels and tooltips. The canonical CLI/test
## form stays ASCII so scripts and stored proof text remain stable.
func to_display_string() -> String:
	return _render()

## Keep print()/str() consistent with [method to_string].
func _to_string() -> String:
	return _render()

## Return the display form of this formula.
func _render() -> String:
	match kind:
		Kind.ATOM:
			return atom_name
		Kind.NOT:
			return "~" + _render_child(left, Kind.NOT)
		Kind.AND:
			return _render_child(left, Kind.AND) + " & " + _render_child(right, Kind.AND)
		Kind.OR:
			return _render_child(left, Kind.OR) + " | " + _render_child(right, Kind.OR)
		Kind.IMPLIES:
			return _render_child(left, Kind.IMPLIES) + " -> " + _render_child(right, Kind.IMPLIES)
		Kind.IFF:
			return _render_child(left, Kind.IFF) + " <-> " + _render_child(right, Kind.IFF)
		Kind.PRED:
			return atom_name + "(" + _join_terms(terms) + ")"
		Kind.FORALL:
			return "forall " + bound_var + ". " + _render_child(left, Kind.FORALL)
		Kind.EXISTS:
			return "exists " + bound_var + ". " + _render_child(left, Kind.EXISTS)
	return ""

## Join predicate arguments without relying on PackedStringArray conversion.
func _join_terms(items: Array) -> String:
	var text := ""
	for index in range(items.size()):
		if index > 0:
			text += ", "
		text += str(items[index])
	return text

## Precedence used only for parenthesization: terms > quantifiers/~ > & > | > ->.
func _precedence(which: Kind) -> int:
	match which:
		Kind.ATOM, Kind.PRED:
			return 5
		Kind.NOT, Kind.FORALL, Kind.EXISTS:
			return 4
		Kind.AND:
			return 3
		Kind.OR:
			return 2
		Kind.IMPLIES:
			return 1
		Kind.IFF:
			return 0
	return 0

## Render a child, adding parentheses only where structure would change.
func _render_child(child, parent_kind: Kind) -> String:
	if child == null:
		return "<?>"
	var text: String = child._render()
	if (
		parent_kind == Kind.NOT
		or parent_kind == Kind.FORALL
		or parent_kind == Kind.EXISTS
	):
		# Prefix operators need parentheses only around binary expressions;
		# quantifiers have tight scope, so their body is a unary expression.
		if _precedence(child.kind) < _precedence(parent_kind):
			return "(" + text + ")"
		return text
	# For binary parents, parenthesize equal-precedence children so the
	# displayed text reflects the actual AST (e.g. A -> (B -> C)).
	if _precedence(child.kind) <= _precedence(parent_kind):
		return "(" + text + ")"
	return text
