extends SceneTree

## Render the four quantifier rule cards in every state for before/after review.
## Run the game renderer (not headless):
##   godot --path . -s res://tools/render_quantifier_cards.gd -- before

const ParserRes = preload("res://logic/formula_parser.gd")

var _tag := "before"
var _main = null

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_tag = str(args[0])
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	_main = load("res://ui/main.tscn").instantiate()
	_main.progress_path = ""
	root.add_child(_main)
	await _wait(60)
	_main.open_level_by_id("ch8-1")
	await _wait(8)
	_main._close_rule_intro()
	await _wait(8)

	await _shot("palette", Rect2())

	await _scene_empty()
	await _scene_valid()
	await _scene_error()
	await _scene_nested()
	await _scene_comfort()

	_main.queue_free()
	await process_frame
	quit()

# --- scenes --------------------------------------------------------------

func _scene_empty() -> void:
	await _clear()
	var left := _rule("forall_elim", Vector2(200, 140))
	var right := _rule("forall_intro", Vector2(500, 140))
	_frame([left, right], 1.0)
	await _wait(6)
	await _shot("empty-forall", _crop(left, right))
	await _clear()

	left = _rule("exists_intro", Vector2(200, 140))
	right = _rule("exists_elim", Vector2(500, 140))
	_frame([left, right], 1.0)
	await _wait(6)
	await _shot("empty-exists", _crop(left, right))
	await _clear()

func _scene_valid() -> void:
	await _clear()
	var premise = _premise("forall x. P(x)")
	var elim = _rule("forall_elim", Vector2(200, 140))
	elim.sockets[0].attach_block(premise, false)
	elim.set_named_extra("term", "c")

	var intro = _rule("forall_intro", Vector2(200, 140))
	intro.sockets[0].attach_block(elim, false)
	intro.set_named_extra("var", "x")
	_frame([intro], 0.72)
	await _wait(6)
	await _shot("valid-forall", _crop(intro))
	await _clear()

	var instance = _premise("P(a)")
	var pack = _rule("exists_intro", Vector2(200, 140))
	pack.sockets[0].attach_block(instance, false)
	pack.set_named_extra("var", "y")
	pack.set_named_extra("term", "a")

	var marker = await _witness_marker()
	var exists_premise = _premise("exists x. P(x)")
	var unpack = _rule("exists_elim", Vector2(520, 140))
	unpack.sockets[0].attach_block(exists_premise, false)
	unpack.sockets[1].attach_block(marker, false)
	unpack.refresh()
	_frame([pack, unpack], 0.72)
	await _wait(6)
	await _shot("valid-exists", _crop(pack, unpack))
	await _clear()

func _scene_error() -> void:
	await _clear()
	var used = _premise("P(a)")
	var intro = _rule("forall_intro", Vector2(200, 140))
	intro.sockets[0].attach_block(used, false)
	intro.set_named_extra("var", "x")
	intro.set_named_extra("term", "a")

	var exists_premise = _premise("exists x. P(x)")
	var wrong = _premise("Q")
	var unpack = _rule("exists_elim", Vector2(520, 140))
	unpack.sockets[0].attach_block(exists_premise, false)
	unpack.sockets[1].attach_block(wrong, false)
	unpack.refresh()
	_frame([intro, unpack], 0.8)
	await _wait(6)
	await _shot("error", _crop(intro, unpack))
	await _clear()

	var pending_premise = _premise("exists x. P(x)")
	var pending = _rule("exists_elim", Vector2(200, 140))
	pending.sockets[0].attach_block(pending_premise, false)
	pending.refresh()
	_frame([pending], 1.0)
	await _wait(6)
	await _shot("pending-exists-elim", _crop(pending))
	await _clear()

func _scene_nested() -> void:
	await _clear()
	var block = _premise("forall x. (exists y. (R(x, y) & P(x)))")
	_main._base_canvas.add_child(block)
	block.reset_size()
	block.position = Vector2(200, 160)
	_frame([block], 1.0)
	await _wait(6)
	await _shot("nested", _crop(block))
	await _clear()

func _scene_comfort() -> void:
	await _clear()
	_main.set_card_size_mode("comfort")
	await _wait(4)
	var premise = _premise("forall x. P(x)")
	var elim = _rule("forall_elim", Vector2(200, 140))
	elim.sockets[0].attach_block(premise, false)
	elim.set_named_extra("term", "a")

	var instance = _premise("P(a)")
	var pack = _rule("exists_intro", Vector2(520, 140))
	pack.sockets[0].attach_block(instance, false)
	pack.set_named_extra("var", "x")
	pack.set_named_extra("term", "a")
	_frame([elim, pack], 0.8)
	await _wait(6)
	await _shot("comfort", _crop(elim, pack))
	_main.set_card_size_mode("compact")
	await _wait(4)
	await _clear()

# --- builders ------------------------------------------------------------

func _rule(rule_id: String, pos: Vector2) -> Control:
	var block = _main.create_rule_block(rule_id)
	_main._base_canvas.add_child(block)
	block.reset_size()
	block.position = pos
	return block

func _premise(text: String) -> Control:
	return _main.create_formula_block(_f(text))

func _witness_marker():
	_main.open_scope_for_formula(_f("P(a)"))
	await _wait(3)
	var record = _main._scope_open[-1]
	var token = _main.create_assumption_block(_f("P(a)"), int(record["group"]))
	record["inner_canvas"].add_child(token)
	token.reset_size()
	var intro = _main.create_rule_block("exists_intro")
	record["inner_canvas"].add_child(intro)
	intro.reset_size()
	intro.sockets[0].attach_block(token, false)
	intro.set_named_extra("var", "y")
	intro.set_named_extra("term", "a")
	_main.finish_scope_window(record["window"])
	await _wait(3)
	return record["marker"]

func _clear() -> void:
	_main._close_all_scope_windows()
	for block in _main._base_canvas.get_root_blocks():
		block.queue_free()
	await _wait(3)

# --- framing -------------------------------------------------------------

func _frame(blocks: Array, zoom: float) -> void:
	var view = _main._base_canvas_view
	view.zoom = zoom
	view.world.scale = Vector2(zoom, zoom)
	var rect := Rect2(blocks[0].position, blocks[0].size)
	for block in blocks:
		rect = rect.merge(Rect2(block.position, block.size))
	var view_size: Vector2 = view.size
	var screen_center := Vector2(view_size.x * 0.62, view_size.y * 0.48)
	view.pan = screen_center - rect.get_center() * zoom
	view.world.position = view.pan
	view.queue_redraw()

func _crop(a: Control, b: Control = null) -> Rect2:
	var view = _main._base_canvas_view
	var rect: Rect2 = a.get_global_rect()
	if b != null:
		rect = rect.merge(b.get_global_rect())
	var view_origin: Vector2 = view.get_global_rect().position
	rect = Rect2(rect.position - view_origin, rect.size).grow(18.0)
	return rect

# --- io ------------------------------------------------------------------

func _f(text: String):
	return ParserRes.new(text).parse().formula

func _wait(frames: int) -> void:
	for i in range(frames):
		await process_frame

func _shot(name: String, crop: Rect2) -> void:
	await _wait(2)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var full := image.duplicate() as Image
	full.resize(1920, 1080, Image.INTERPOLATE_LANCZOS)
	full.save_png("res://build/quantifier-%s-%s.png" % [_tag, name])
	if crop.size.x > 0.0 and crop.size.y > 0.0:
		var logical: Vector2 = root.get_visible_rect().size
		var factor := Vector2(image.get_size()) / logical
		var pixel := Rect2(crop.position * factor, crop.size * factor)
		var clipped := pixel.intersection(Rect2(Vector2.ZERO, Vector2(image.get_size())))
		if clipped.size.x > 8.0 and clipped.size.y > 8.0:
			var part := image.get_region(
				Rect2i(Vector2i(clipped.position), Vector2i(clipped.size))
			)
			part.save_png("res://build/quantifier-%s-%s-zoom.png" % [_tag, name])
	print("saved ", name, " ", image.get_size())
