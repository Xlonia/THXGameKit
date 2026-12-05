extends Control
## =============================================================
## hitbox_painter —— 判定盒绘制子窗（作者构思 20261205：放大数十倍
## 方便鼠标绘制；左键单击/拖动=单像素画笔（白=判定区），右键=擦除）
## 产出=黑白 PNG 进编辑器材质池（DanmakuTex.load_from_bytes——
## hitbox_name 引用同材质机制；所见即所判）。
## 无 class_name（编辑器 load 自定位挂接）。
## =============================================================
const C_BG := Color(0.06, 0.07, 0.1)
const C_GRID := Color(0.16, 0.18, 0.24)
const C_BRD := Color(0.45, 0.5, 0.62)

var img: Image = null
var zoom := 14.0 ## 放大倍数（作者：数十倍）
var _painting := false
var _erasing := false
var box_name := "hitbox_custom"
var info: Label = null
var size_o: OptionButton = null
var save_cb: Callable = Callable() ## 保存回调（编辑器注入：存材质池+填 hitbox_name）

func _ready() -> void:
	if img == null:
		_make_image(32)
	custom_minimum_size = Vector2(0, 360)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP

func _make_image(px: int) -> void:
	img = Image.create(px, px, false, Image.FORMAT_RGBA8)
	img.fill(Color.BLACK)
	queue_redraw()

func setup(px: int, name_: String, cb: Callable) -> void:
	box_name = name_
	save_cb = cb
	_make_image(px)

## —— 工具条（编辑器侧组装窗口时调用）——
func build_toolbar() -> HBoxContainer:
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 6)
	var l := Label.new()
	l.text = "画布尺寸"
	tb.add_child(l)
	size_o = OptionButton.new()
	for s in [16, 24, 32, 48, 64]:
		size_o.add_item("%d×%d" % [s, s])
	size_o.selected = 2
	size_o.item_selected.connect(func(i: int):
		_make_image([16, 24, 32, 48, 64][i]))
	tb.add_child(size_o)
	var clear_b := Button.new()
	clear_b.text = "清空"
	clear_b.focus_mode = Control.FOCUS_NONE
	clear_b.pressed.connect(func():
		img.fill(Color.BLACK)
		queue_redraw())
	tb.add_child(clear_b)
	var inv_b := Button.new()
	inv_b.text = "反相"
	inv_b.focus_mode = Control.FOCUS_NONE
	inv_b.pressed.connect(func():
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				img.set_pixel(x, y, Color.WHITE if c.r < 0.5 else Color.BLACK)
		queue_redraw())
	tb.add_child(inv_b)
	var save_b := Button.new()
	save_b.text = "💾 保存判定盒"
	save_b.focus_mode = Control.FOCUS_NONE
	save_b.pressed.connect(_save)
	tb.add_child(save_b)
	info = Label.new()
	info.add_theme_font_size_override("font_size", 11)
	info.text = "左键=画　右键=擦"
	tb.add_child(info)
	return tb

func _save() -> void:
	if img == null:
		return
	var bytes := img.save_png_to_buffer()
	if save_cb.is_valid():
		save_cb.call(box_name, bytes, img.get_width())
	else:
		push_warning("[hitbox_painter] 无保存回调")

func _pixel_at(p: Vector2) -> Vector2i:
	return Vector2i(int(p.x / zoom), int(p.y / zoom))

func _apply(p: Vector2, white: bool) -> void:
	if img == null:
		return
	var px := _pixel_at(p)
	if px.x < 0 or px.y < 0 or px.x >= img.get_width() or px.y >= img.get_height():
		return
	img.set_pixel(px.x, px.y, Color.WHITE if white else Color.BLACK)
	if info != null:
		info.text = "%s (%d, %d)" % ["画" if white else "擦", px.x, px.y]
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_painting = mb.pressed
			if mb.pressed:
				_apply(mb.position, true)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_erasing = mb.pressed
			if mb.pressed:
				_apply(mb.position, false)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _painting:
			_apply(mm.position, true)
		elif _erasing:
			_apply(mm.position, false)

func _draw() -> void:
	if img == null:
		return
	var w := img.get_width()
	var h := img.get_height()
	## 画布底（画布区居左上——窗口宽度大时余白留灰）
	draw_rect(Rect2(Vector2.ZERO, Vector2(w * zoom + 16.0, h * zoom + 16.0)), C_BG)
	## 像素逐格（判定盒尺寸小——直接矩形绘制，零纹理依赖）
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			var pc := Color(0.09, 0.1, 0.15)
			if c.r > 0.5:
				pc = Color(c.r, c.g, c.b, 1.0)
			draw_rect(Rect2(Vector2(x * zoom, y * zoom), Vector2(zoom, zoom)), pc)
	## 网格线
	for x in w + 1:
		draw_line(Vector2(x * zoom, 0), Vector2(x * zoom, h * zoom), C_GRID, 1.0)
	for y in h + 1:
		draw_line(Vector2(0, y * zoom), Vector2(w * zoom, y * zoom), C_GRID, 1.0)
	## 外框
	draw_rect(Rect2(Vector2.ZERO, Vector2(w * zoom, h * zoom)), C_BRD, false, 1.5)
