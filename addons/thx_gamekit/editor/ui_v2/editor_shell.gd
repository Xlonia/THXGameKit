extends VBoxContainer
## =============================================================
## editor_shell —— 编辑器 v2 五区壳（m130 UI 翻新第一步）
## 依据：20261126_编辑器新UI两版设计与批复解答案.md §1-§2（实现唯一依据）
## 布局（1280×800 基准）：
##   ┌──────────────────────────────────┐
##   │ 主行：左素材库 220 ｜ 中央 ｜ 右检查器 330 │
##   ├──────────────────────────────────┤
##   │ 底坞 232（预览/时间轴——对换批复）          │
##   ├──────────────────────────────────┤
##   │ 切换条 32：[角色][弹幕][剪辑][逻辑][场地][关卡] Ctrl+1..6 │
##   └──────────────────────────────────┘
## 顶栏（文件/编辑/帮助+可行性检查+角色弹幕切换按钮+版本号）=编辑器层已有
## MenuBar 顶栏，v2 顶栏件随角色/弹幕工作区批次迁入。
## 无 class_name（编辑器 load 自定位挂接——免全局类缓存依赖）。
## =============================================================

## —— 设计令牌（解答案 §1）——
const C_SHELL := Color("1a1a1e")        ## 壳背景
const C_PANEL := Color("22222a")        ## 面板
const C_CANVAS := Color("141419")       ## 画布深
const C_BORDER := Color("33333d")       ## 边框
const C_ACCENT := Color("b50321")       ## 主强调（俄赤尼安红）
const C_ACCENT2 := Color("eeb30b")      ## 次强调（桂花金）
const C_INFO := Color("3bc5ff")         ## 信息（鲜青）
const C_OK := Color("3bff40")           ## 成功（伊岗绿）
const C_TRIG := Color("c887ff")         ## 触发器紫
const C_TEXT := Color("e8e8e8")         ## 文字主
const C_TEXT_DIM := Color("9a9aa5")     ## 文字次

signal workspace_selected(key: String)

var _left: VBoxContainer
var _center: VBoxContainer
var _center_header: HBoxContainer
var _center_body: VBoxContainer
var _right: VBoxContainer
var _bottom: VBoxContainer
var _switchbar: HBoxContainer

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = C_SHELL
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.show_behind_parent = true
	add_child(bg)
	## 【m137 遮挡对策（作者令：坞=被动适配大小，不能遮挡别的 UI 而毫无对策）】
	## 布局从固定像素改**两级分割条**：竖分割（中部 ⇅ 底坞）+两级横分割
	## （左坞 ⇔ 中央 ⇔ 右坞）——用户可拖调比例；左坞内容加纵向滚动（超尺寸
	## 对策）；固定像素值全部降级为最小值（split 尊重 min 不重叠）。
	var vsplit := VSplitContainer.new()
	vsplit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vsplit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(vsplit)
	## 中部行：左坞 ⇔ (中央 ⇔ 右坞)
	var row := HSplitContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 4)
	vsplit.add_child(row)
	_left = _dock_panel(180.0, true) ## 左坞=可拖调+内容滚动
	row.add_child(_left)
	var inner_split := HSplitContainer.new()
	inner_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inner_split.add_theme_constant_override("separation", 4)
	row.add_child(inner_split)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 4)
	mid.custom_minimum_size = Vector2(360, 240) ## 中央最小工作面（split 硬尊重=不被挤压重叠）
	inner_split.add_child(mid)
	_center_header = HBoxContainer.new()
	_center_header.add_theme_constant_override("separation", 2)
	_center_header.custom_minimum_size = Vector2(0, 26)
	mid.add_child(_center_header)
	_center_body = VBoxContainer.new()
	_center_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_child(_center_body)
	_center = mid ## 中央槽=含头部行+主体的容器（编辑器往 _center_body 塞页）
	_right = _dock_panel(270.0, false)
	inner_split.add_child(_right)
	## 底坞（预览/时间轴——竖分割下半，用户可拖；最小 150）
	## 【m138 修正】底坞不吃 EXPAND（曾与中部对半分多余高度=左坞被裁成 240
	## 高"一下子没了"）——默认吃最小值 150，多余全归中部行；拖柄仍可放大
	_bottom = _dock_panel(0.0, false)
	_bottom.custom_minimum_size = Vector2(0, 150)
	_bottom.size_flags_vertical = Control.SIZE_FILL
	vsplit.add_child(_bottom)
	## 【m138 确定性初始分割】split_offset 负值=从末端计——底坞初始固定吃
	## 150（曾靠 EXPAND 旗标=VSplit 仍 50/50 对半分=左坞被裁成 240 高"没了"）
	vsplit.split_offset = -150.0
	## 切换条 32（VBox 最后一行=永远不被分割挤占）
	_switchbar = HBoxContainer.new()
	_switchbar.custom_minimum_size = Vector2(0, 32)
	_switchbar.add_theme_constant_override("separation", 2)
	add_child(_switchbar)

func _dock_panel(min_w: float, scroll: bool) -> VBoxContainer:
	var d := VBoxContainer.new()
	if min_w > 0.0:
		d.custom_minimum_size = Vector2(min_w, 0)
	d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_PANEL
	sb.border_color = C_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(4)
	var wrap := PanelContainer.new()
	wrap.add_theme_stylebox_override("panel", sb)
	d.add_child(wrap)
	var content: Control = wrap
	if scroll:
		## 【m137】内容超尺寸对策=纵向滚动（左坞素材树等——永不重叠裁切）
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		wrap.add_child(sc)
		content = sc
	var inner := VBoxContainer.new()
	inner.name = "Inner"
	inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(inner)
	## 【m139 硬保证】坞最小高 ≥ 内容最小高——分割/缩窗永远裁不到坞内容
	## （左坞坍缩类问题的根治面：布局任何回流都同步下限）
	inner.resized.connect(_dock_min_sync.bind(d, inner))
	d.set_meta("inner", inner)
	return d

func _dock_min_sync(d: VBoxContainer, inner: VBoxContainer) -> void:
	var cm := inner.get_combined_minimum_size().y + 12.0
	if d.custom_minimum_size.y < cm:
		d.custom_minimum_size.y = cm

## —— 槽访问（编辑器挂接点；返回各坞实际内容容器）——
func left_dock() -> VBoxContainer:
	return _left.get_meta("inner")

func center_dock() -> VBoxContainer:
	return _center_body

func center_header() -> HBoxContainer:
	return _center_header

func right_dock() -> VBoxContainer:
	return _right.get_meta("inner")

func bottom_dock() -> VBoxContainer:
	return _bottom.get_meta("inner")

## —— 工作区切换条（六工作区 Ctrl+1..6——解答案 §2）——
func build_switchbar(workspaces: Array) -> void:
	var group := ButtonGroup.new()
	for i in workspaces.size():
		var ws: Array = workspaces[i]
		var b := Button.new()
		b.text = "%d %s" % [i + 1, ws[1]]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(64, 0)
		_style_switch_button(b, false)
		b.toggled.connect(func(on: bool): _style_switch_button(b, on))
		b.pressed.connect(func(): workspace_selected.emit(ws[0]))
		_switchbar.add_child(b)
		if i < 9:
			var sc := Shortcut.new()
			var ev := InputEventKey.new()
			ev.ctrl_pressed = true
			ev.keycode = KEY_1 + i
			sc.events = [ev]
			b.shortcut = sc
		if i == 0:
			b.button_pressed = true

func _style_switch_button(b: Button, on: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(3)
	sb.bg_color = C_ACCENT if on else C_PANEL
	sb.border_color = C_ACCENT if on else C_BORDER
	sb.set_border_width_all(1)
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", Color.WHITE if on else C_TEXT_DIM)
	b.add_theme_color_override("font_hover_color", C_TEXT)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)

## —— 工作区次级页签（中央头部行：如 角色=[角色|杂兵]）——
func set_header_tabs(tabs: Array, on_pick: Callable, current: String) -> void:
	for c in _center_header.get_children():
		c.queue_free()
	var group := ButtonGroup.new()
	for t in tabs:
		var b := Button.new()
		b.text = t[1]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = C_ACCENT if t[0] == current else Color.TRANSPARENT
		sb.set_corner_radius_all(3)
		sb.set_content_margin_all(3)
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, sb)
		b.add_theme_color_override("font_color", Color.WHITE if t[0] == current else C_TEXT_DIM)
		b.pressed.connect(func(): on_pick.call(t[0]))
		_center_header.add_child(b)

## —— 通用小元件（后续工作区批次复用）——
static func make_label(text: String, dim := false, size := 12) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", C_TEXT_DIM if dim else C_TEXT)
	return l

static func make_field_placeholder(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_CANVAS
	sb.border_color = C_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(make_label(text, true, 11))
	return p
