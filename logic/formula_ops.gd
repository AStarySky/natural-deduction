extends RefCounted

## Term utilities for the first-order formula AST: free-term occurrence checks,
## capture-avoiding substitution and abstraction. The AST itself stays a plain
## tagged union; all rewriting lives here so rules and proof validation share
## one implementation.
##
## Terms are identifier strings. An identifier is a variable occurrence only
## while it is bound by an enclosing quantifier; otherwise it is a constant /
## parameter. Quantifier rules use fresh constants as eigenconstants.

const FormulaRes = preload("res://logic/formula.gd")

## Whether [param text] is a valid term/binder identifier.
static func is_term_name(text: String) -> bool:
	if text.is_empty():
		return false
	for index in range(text.length()):
		var character := text.substr(index, 1)
		var is_letter := (
			(character >= "a" and character <= "z")
			or (character >= "A" and character <= "Z")
			or character == "_"
		)
		var is_digit := character >= "0" and character <= "9"
		if index == 0:
			if not is_letter:
				return false
		elif not is_letter and not is_digit:
			return false
	return true

## Return [param base] if unused, otherwise base1, base2, ...
static func fresh_term_name(base: String, used: Dictionary) -> String:
	var candidate := base
	var suffix := 1
	while used.has(candidate):
		candidate = base + str(suffix)
		suffix += 1
	return candidate

## Dictionary (used as a set) of free term identifiers in [param formula].
static func free_terms(formula) -> Dictionary:
	var result: Dictionary = {}
	_collect_free_terms(formula, {}, result)
	return result

## Whether [param name] occurs as a free term in [param formula].
static func has_free_term(formula, name: String) -> bool:
	return free_terms(formula).has(name)

## Dictionary (used as a set) of every term and binder name in the formula.
static func collect_names(formula) -> Dictionary:
	var result: Dictionary = {}
	_collect_names(formula, result)
	return result

## Find the unique term t such that quantified = forall/exists x. φ and
## instance equals φ[t/x]. Returns "" when there is no unique match.
static func find_instance_term(quantified, instance) -> String:
	if quantified == null or instance == null:
		return ""
	if (
		quantified.kind != FormulaRes.Kind.FORALL
		and quantified.kind != FormulaRes.Kind.EXISTS
	):
		return ""
	var candidates := free_terms(instance)
	var matches: Array[String] = []
	for item in candidates.keys():
		var term := str(item)
		var candidate = substitute(quantified.left, str(quantified.bound_var), term)
		if candidate != null and candidate.equals(instance):
			matches.append(term)
	if matches.size() == 1:
		return matches[0]
	if matches.size() > 1:
		return ""
	# Vacuous case: the bound variable does not occur in the body, so any fresh
	# constant is a valid witness.
	if not has_free_term(quantified.left, str(quantified.bound_var)):
		var used := collect_names(quantified)
		var instance_names := collect_names(instance)
		for key in instance_names.keys():
			used[key] = true
		return fresh_term_name("a", used)
	return ""

## Capture-avoiding substitution of a free variable by a constant term.
static func substitute(formula, variable: String, term: String):
	return _substitute(formula, variable, term)

## Capture-avoiding abstraction: replace free occurrences of a constant with a
## variable name, so a rule can build the quantified conclusion from an
## instance.
static func abstract_const(formula, const_name: String, variable: String):
	return _abstract(formula, const_name, variable)

static func _collect_free_terms(formula, bound: Dictionary, out: Dictionary) -> void:
	if formula == null:
		return
	match formula.kind:
		FormulaRes.Kind.PRED:
			for item in formula.terms:
				var name := str(item)
				if not bound.has(name):
					out[name] = true
		FormulaRes.Kind.NOT:
			_collect_free_terms(formula.left, bound, out)
		FormulaRes.Kind.AND, FormulaRes.Kind.OR, FormulaRes.Kind.IMPLIES, FormulaRes.Kind.IFF:
			_collect_free_terms(formula.left, bound, out)
			_collect_free_terms(formula.right, bound, out)
		FormulaRes.Kind.FORALL, FormulaRes.Kind.EXISTS:
			var inner := bound.duplicate()
			inner[formula.bound_var] = true
			_collect_free_terms(formula.left, inner, out)

static func _collect_names(formula, out: Dictionary) -> void:
	if formula == null:
		return
	match formula.kind:
		FormulaRes.Kind.PRED:
			for item in formula.terms:
				out[str(item)] = true
		FormulaRes.Kind.NOT:
			_collect_names(formula.left, out)
		FormulaRes.Kind.AND, FormulaRes.Kind.OR, FormulaRes.Kind.IMPLIES, FormulaRes.Kind.IFF:
			_collect_names(formula.left, out)
			_collect_names(formula.right, out)
		FormulaRes.Kind.FORALL, FormulaRes.Kind.EXISTS:
			out[formula.bound_var] = true
			_collect_names(formula.left, out)

static func _substitute(formula, variable: String, term: String):
	if formula == null:
		return null
	match formula.kind:
		FormulaRes.Kind.ATOM:
			return formula
		FormulaRes.Kind.NOT:
			return FormulaRes.new(
				FormulaRes.Kind.NOT,
				"",
				_substitute(formula.left, variable, term)
			)
		FormulaRes.Kind.AND, FormulaRes.Kind.OR, FormulaRes.Kind.IMPLIES, FormulaRes.Kind.IFF:
			return FormulaRes.new(
				formula.kind,
				"",
				_substitute(formula.left, variable, term),
				_substitute(formula.right, variable, term)
			)
		FormulaRes.Kind.PRED:
			var new_terms: Array = []
			for item in formula.terms:
				var name := str(item)
				new_terms.append(term if name == variable else name)
			return FormulaRes.new(
				FormulaRes.Kind.PRED,
				formula.atom_name,
				null,
				null,
				new_terms
			)
		FormulaRes.Kind.FORALL, FormulaRes.Kind.EXISTS:
			var binder: String = str(formula.bound_var)
			if binder == variable:
				return formula
			var body = formula.left
			var new_binder: String = binder
			if binder == term:
				var used := collect_names(formula)
				used[variable] = true
				used[term] = true
				new_binder = fresh_term_name(binder, used)
				body = _rename_free(body, binder, new_binder)
			return FormulaRes.new(
				formula.kind,
				"",
				_substitute(body, variable, term),
				null,
				null,
				new_binder
			)
	return formula

static func _abstract(formula, const_name: String, variable: String):
	if formula == null:
		return null
	match formula.kind:
		FormulaRes.Kind.ATOM:
			return formula
		FormulaRes.Kind.NOT:
			return FormulaRes.new(
				FormulaRes.Kind.NOT,
				"",
				_abstract(formula.left, const_name, variable)
			)
		FormulaRes.Kind.AND, FormulaRes.Kind.OR, FormulaRes.Kind.IMPLIES, FormulaRes.Kind.IFF:
			return FormulaRes.new(
				formula.kind,
				"",
				_abstract(formula.left, const_name, variable),
				_abstract(formula.right, const_name, variable)
			)
		FormulaRes.Kind.PRED:
			var new_terms: Array = []
			for item in formula.terms:
				var name := str(item)
				new_terms.append(variable if name == const_name else name)
			return FormulaRes.new(
				FormulaRes.Kind.PRED,
				formula.atom_name,
				null,
				null,
				new_terms
			)
		FormulaRes.Kind.FORALL, FormulaRes.Kind.EXISTS:
			var binder: String = str(formula.bound_var)
			if binder == const_name:
				return formula
			var body = formula.left
			var new_binder: String = binder
			if binder == variable:
				var used := collect_names(formula)
				used[const_name] = true
				used[variable] = true
				new_binder = fresh_term_name(binder, used)
				body = _rename_free(body, binder, new_binder)
			return FormulaRes.new(
				formula.kind,
				"",
				_abstract(body, const_name, variable),
				null,
				null,
				new_binder
			)
	return formula

## Rename occurrences bound by the current binder. Nested binders with the
## same name shadow it and are left untouched.
static func _rename_free(formula, old_name: String, new_name: String):
	if formula == null:
		return null
	match formula.kind:
		FormulaRes.Kind.ATOM:
			return formula
		FormulaRes.Kind.NOT:
			return FormulaRes.new(
				FormulaRes.Kind.NOT,
				"",
				_rename_free(formula.left, old_name, new_name)
			)
		FormulaRes.Kind.AND, FormulaRes.Kind.OR, FormulaRes.Kind.IMPLIES, FormulaRes.Kind.IFF:
			return FormulaRes.new(
				formula.kind,
				"",
				_rename_free(formula.left, old_name, new_name),
				_rename_free(formula.right, old_name, new_name)
			)
		FormulaRes.Kind.PRED:
			var new_terms: Array = []
			for item in formula.terms:
				var name := str(item)
				new_terms.append(new_name if name == old_name else name)
			return FormulaRes.new(
				FormulaRes.Kind.PRED,
				formula.atom_name,
				null,
				null,
				new_terms
			)
		FormulaRes.Kind.FORALL, FormulaRes.Kind.EXISTS:
			if formula.bound_var == old_name:
				return formula
			return FormulaRes.new(
				formula.kind,
				"",
				_rename_free(formula.left, old_name, new_name),
				null,
				null,
				formula.bound_var
			)
	return formula
