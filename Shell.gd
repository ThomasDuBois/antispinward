extends Node
## The main scene: hosts the World. On a phone or tablet (touch detected) it carves the screen into the
## game window and control strips, Switch style: strips on the left and right in landscape, one along the
## bottom in portrait. The strips are drawn by TouchControls; the World runs inside a SubViewport that
## fills the rest, so it simply sees a smaller window. Anywhere else the World is added as it always was.
##
## Touch detection: a coarse pointer in a browser (override with ?touch=1 or ?touch=0 in the URL), a
## mobile OS, or `-- --touch` on the command line (try the layout on a desktop with the mouse).

const TouchControls = preload("res://scripts/touch_controls.gd")
const BuildId = preload("res://scripts/build_id.gd")

const MIN_WORLD_WIDTH := 1100.0         # the World is given at least this many (virtual) pixels across...
const WORLD_HEIGHT := 720.0             # ...or this many down, whichever allows the smaller scale

var touch := false
var _container: SubViewportContainer
var _sv: SubViewport
var _controls: Control


func _ready() -> void:
	touch = _wants_touch()
	var world: Node = load("res://World.tscn").instantiate()
	if not touch:
		add_child(world)
		return
	_container = SubViewportContainer.new()
	_container.stretch = true
	_container.process_mode = Node.PROCESS_MODE_ALWAYS          # the menu pauses the game; the container must still pass taps on to it
	add_child(_container)
	_sv = SubViewport.new()
	_sv.size_2d_override_stretch = true
	_container.add_child(_sv)
	_sv.add_child(world)
	world.process_mode = Node.PROCESS_MODE_PAUSABLE               # (the game itself does pause)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_controls = TouchControls.new()
	layer.add_child(_controls)
	get_window().size_changed.connect(_relayout)
	_relayout()


static func _wants_touch() -> bool:
	if "--touch" in OS.get_cmdline_user_args():
		return true
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('touch')")
		if q == "1":
			return true
		if q == "0":
			return false
		return bool(JavaScriptBridge.eval("window.matchMedia('(pointer: coarse)').matches"))
	return OS.has_feature("mobile")


func _relayout() -> void:
	var sz := Vector2(get_window().size)
	var left: Rect2
	var right: Rect2
	var game: Rect2
	if sz.x >= sz.y:                                    # landscape: a strip each side
		var sw := minf(0.19 * sz.x, 0.6 * sz.y)
		left = Rect2(0, 0, sw, sz.y)
		right = Rect2(sz.x - sw, 0, sw, sz.y)
		game = Rect2(sw, 0, sz.x - 2.0 * sw, sz.y)
	else:                                               # portrait: one strip along the bottom, split in two
		var sh := minf(0.28 * sz.y, 0.6 * sz.x)
		left = Rect2(0, sz.y - sh, sz.x / 2.0, sh)
		right = Rect2(sz.x / 2.0, sz.y - sh, sz.x / 2.0, sh)
		game = Rect2(0, 0, sz.x, sz.y - sh)
	_container.position = game.position
	_container.size = game.size
	# The World thinks in "virtual" pixels (so its menus and text keep their size); it renders at full resolution.
	var s := maxf(minf(game.size.y / WORLD_HEIGHT, game.size.x / MIN_WORLD_WIDTH), 0.2)
	_sv.size_2d_override = Vector2i((game.size / s).round())
	_controls.set_strips(left, right)
