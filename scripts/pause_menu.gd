extends CanvasLayer
## The menu: the game starts paused on it ("Start game"); Esc brings it back ("Resume"); it also carries the tutorial
## option, jump-to-level (development), and dev mode / power toggles. A third form is the pop-up that explains a power
## the moment it is picked up (only while the tutorial option is on): it pauses the game, shows the text, and one
## button continues.

const Levels = preload("res://scripts/levels.gd")
const FlagRow = preload("res://scripts/flag_row.gd")

var physics_mode: Node2D          # set by World: Esc closes the explain-the-physics mode first
var _box: VBoxContainer
var _root: Control
var mode := "pause"               # "start" | "pause" | "tutorial" | "about" (the menu's About page; _about_from is where Back goes)
var _about_from := "pause"
const REPO_URL := "https://github.com/ThomasDuBois/antispinward"
const NOTICES_URL := "https://thomasdubois.github.io/antispinward/licenses/COPYRIGHT.txt"   # (Godot's third-party notices, served with the web build)
var _tutorial_text := ""
var _tutorial_title := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	visible = false
	Powers.changed.connect(_rebuild_if_open)
	Powers.acquired.connect(_on_acquired)


func _input(event: InputEvent) -> void:
	if Game.editing:
		return
	if event.is_action_pressed("pause"):
		if physics_mode != null and physics_mode.active:
			return                              # the physics mode handles Esc itself
		toggle()
		get_viewport().set_input_as_handled()
	elif visible and mode != "tutorial" and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB:
		Game.bonus_menu = not Game.bonus_menu
		_rebuild()
		get_viewport().set_input_as_handled()
	elif visible and mode == "tutorial" and event is InputEventKey and event.pressed and not event.echo \
			and (event.physical_keycode == KEY_ENTER or event.physical_keycode == KEY_SPACE):
		close()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open(new_mode := "pause") -> void:
	mode = new_mode
	visible = true
	get_tree().paused = true
	_rebuild()


## The game opens on this menu, paused, the first time only.
func open_start() -> void:
	open("start")


func close() -> void:
	if mode == "about":
		mode = _about_from                     # (Esc on the About page counts as closing the whole menu)
	if mode == "start":
		Game.started = true
	visible = false
	get_tree().paused = false
	mode = "pause"


func _on_acquired(id: String, level: int) -> void:
	if not Game.tutorial or visible:
		return
	var a = Powers.get_ability(id)
	if a == null or a.tutorial == "":
		return
	_tutorial_title = ("NEW POWER: " if level <= 1 else "UPGRADE: ") + a.title.to_upper() + ("" if level <= 1 else " (level %d)" % level)
	_tutorial_text = a.tutorial if level <= 1 else "Your %s is now level %d: see the status line for its new numbers." % [a.title, level]
	open("tutorial")


func _rebuild_if_open() -> void:
	if visible:
		_rebuild()


func _rebuild() -> void:
	if _root != null:
		_root.queue_free()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.72)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	_box.custom_minimum_size = Vector2(420, 0)
	center.add_child(_box)

	if mode == "tutorial":
		_label(_tutorial_title, 26)
		var body := Label.new()
		body.text = _tutorial_text
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size = Vector2(560, 0)
		_box.add_child(body)
		var ok := _button("Got it (Enter)", close)
		var off := CheckBox.new()
		off.text = "Tutorial pop-ups on"
		off.button_pressed = Game.tutorial
		off.toggled.connect(func(on: bool): Game.tutorial = on)
		_box.add_child(off)
		ok.grab_focus()
		return
	if mode == "about":
		_build_about()
		return
	_label("ANTISPINWARD", 34)
	_label("press Start to begin" if mode == "start" else "paused", 16)
	var resume := _button("Start game" if mode == "start" else "Resume", close)
	var back := _button("Return to last flag", _return_to_last_flag)
	back.disabled = not (get_parent() != null and get_parent().has_method("return_to_last_flag"))
	var tut := CheckBox.new()
	tut.text = "Tutorial pop-ups (explain each power when you find it)"
	tut.button_pressed = Game.tutorial
	tut.toggled.connect(func(on: bool): Game.tutorial = on)
	_box.add_child(tut)
	_label("Bonus levels   (Tab: back to the game's levels)" if Game.bonus_menu else "Jump to level   (Tab: bonus levels)", 18)
	for i in Levels.menu_levels(Game.bonus_menu):
		var row := HBoxContainer.new()
		var b := Button.new()
		b.text = "%s  %s%s" % ["B" if Game.bonus_menu else str(0 if i == Levels.LAB else i + 1) + ".", Levels.NAMES[i], "   (here)" if i == Game.level else ""]
		b.pressed.connect(Game.go_to.bind(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
		var fr := FlagRow.new()
		fr.setup(i)
		row.add_child(fr)
		_box.add_child(row)
	_label("Powers (development)", 18)
	var dev := CheckBox.new()
	dev.text = "Dev mode (everything unlocked)"
	dev.button_pressed = Powers.dev_mode
	dev.toggled.connect(Powers.set_dev_mode)
	_box.add_child(dev)
	var inf := CheckBox.new()
	inf.text = "Dev: thrusters always charged"
	inf.button_pressed = Powers.infinite_thrusters
	inf.disabled = not Powers.dev_mode
	inf.toggled.connect(Powers.set_infinite_thrusters)
	_box.add_child(inf)
	for a in Powers.abilities:
		_ability_row(a)
	_button("About / licenses", _show_about)
	if not Game.web_mode:                                     # (a browser tab cannot quit)
		_button("Quit game", get_tree().quit)
	resume.grab_focus()


## Back to the last checkpoint flag touched in this level (no death counted), for when a fall leaves you somewhere you cannot get out of.
func _return_to_last_flag() -> void:
	if get_parent() != null and get_parent().has_method("return_to_last_flag"):
		get_parent().return_to_last_flag()
	close()


func _label(text: String, size: int) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(l)


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	_box.add_child(b)
	return b


## One row per power: name, and (-) level (+) so any level can be tried. "L0" = not owned.
func _ability_row(a) -> void:
	var row := HBoxContainer.new()
	var name_l := Label.new()
	name_l.text = a.title + ("" if a.built else "  (not built yet)")
	name_l.tooltip_text = a.desc
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_l)
	var minus := Button.new()
	minus.text = "-"
	minus.pressed.connect(func(): Powers.set_level(a.id, a.level - 1))
	row.add_child(minus)
	var lv := Label.new()
	lv.text = " L%d%s " % [a.level, "*" if a.forced and a.level == 0 else ""]
	lv.tooltip_text = "* = unlocked by dev mode"
	row.add_child(lv)
	var plus := Button.new()
	plus.text = "+"
	plus.pressed.connect(func(): Powers.set_level(a.id, a.level + 1))
	row.add_child(plus)
	_box.add_child(row)


func _show_about() -> void:
	_about_from = mode
	mode = "about"
	_rebuild()


func _about_back() -> void:
	mode = _about_from
	_rebuild()


func _build_about() -> void:
	_label("ABOUT ANTISPINWARD", 26)
	var body := Label.new()
	body.text = "A game about walking, jumping and throwing things inside a spinning space station.\n\nThe game's own code, levels and art are public domain (CC0): use them for anything.\nSource code: " + REPO_URL \
		+ "\n\nNOT everything in this download is covered by that: the game runs on the Godot Engine (https://godotengine.org) and its bundled third-party libraries, which are separately licensed " \
		+ "under their own terms (Godot itself is MIT; the libraries it includes have their own notices, linked below). Godot's license:"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(560, 0)
	_box.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, 150)
	var lic := Label.new()
	lic.text = Engine.get_license_text()
	lic.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lic.custom_minimum_size = Vector2(540, 0)
	scroll.add_child(lic)
	_box.add_child(scroll)
	_button("Open the GitHub repository", OS.shell_open.bind(REPO_URL))
	_button("Godot third-party notices (opens a page)", OS.shell_open.bind(NOTICES_URL))
	var back := _button("Back", _about_back)
	back.grab_focus()
