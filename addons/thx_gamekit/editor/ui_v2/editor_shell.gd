extends VBoxContainer
## =============================================================
## editor_shell —— 编辑器 v2 五区壳（m130 UI 翻新第一步）
## 依据：20261126_编辑器新UI两版设计与批复解答案.md §1-§2（实现唯一依据）
## 布局（1280×800 基准）：
##   ┌──────────────────────────────────┐
##   │ 主行：左素材库 220 ｜ 中央 ｜ 右检查器 330 │
##   ├──────────────────────────────────┤
##   │ 底坞（最小高=最内侧 UI 内容驱动——m199 作者令：不定值）│
##   ├──────────────────────────────────┤
##   │ 切换条：[角色][弹幕][关卡剪辑][逻辑][场地] Ctrl+1..5｜状态字幕｜常驻工具钮 │
##   └──────────────────────────────────┘
## 【m199 作者令】原独立底栏（状态字幕+试炼场/弹幕预览/运算工具/参数工具）与顶栏
## 「角色/弹幕」行撤销：前者并入切换条同一行，后者迁角色工作区·位置页右坞。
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
var _vsplit: VSplitContainer = null
var _bottom_hug := false ## 【m199 作者令】底坞紧贴内容（最小高=最内侧 UI——不定值）
var _bottom_init := 0.0 ## 未拖动时的初始高（>0=下限为它·内容 min 更大则让位）
var _bottom_custom := {} ## 工作区键→用户拖定的底坞高（会话内记忆）
var _bottom_key := "" ## 当前底坞的工作区键
var _bottom_pref := 0.0 ## 紧贴内容时的偏好高（内容下限之上的"此刻需要高"——宿主 set_bottom_pref）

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
	_right = _dock_panel(270.0, true) ## 【m187 纠偏】纵向滚动（横滚撤销——内容自适配停靠）
	inner_split.add_child(_right)
	_vsplit = vsplit
	## 底坞（预览/时间轴——竖分割下半，用户可拖）
	## 【m138 修正】底坞不吃 EXPAND（曾与中部对半分多余高度=左坞被裁成 240
	## 高"一下子没了"）——多余全归中部行；拖柄仍可放大
	## 【m199 作者令】最小高**不定值**——"总是有莫名其妙的空缺，又不能拖动"根因=
	## 定值 150/200 下限高于内容所需（几何取证：时间轴 4 行只需 164 被撑到 200）；
	## 改=最小高由最内侧 UI 决定（内容 min 驱动·set_bottom_fit 按工作区给初始高）
	_bottom = _dock_panel(0.0, false)
	_bottom.custom_minimum_size = Vector2.ZERO
	_bottom.size_flags_vertical = Control.SIZE_FILL
	vsplit.add_child(_bottom)
	## split_offset 负值=从末端计（m138：曾靠 EXPAND 旗标=VSplit 仍 50/50 对半分）
	vsplit.split_offset = -150.0
	vsplit.dragged.connect(_on_split_dragged) ## 用户拖过=自定义尺寸（会话内按工作区记忆）
	_bottom.minimum_size_changed.connect(_on_bottom_min_changed)
	## 切换条 32（VBox 最后一行=永远不被分割挤占）
	## 【m199 作者令】底栏（状态字幕+试炼场/弹幕预览/运算工具/参数工具）并入本行——
	## 五切换钮｜字幕｜四按钮靠右（原独立底栏 44px 整行撤销）
	_switchbar = HBoxContainer.new()
	_switchbar.custom_minimum_size = Vector2(0, 32)
	_switchbar.add_theme_constant_override("separation", 2)
	add_child(_switchbar)
	## 【m141 UIDIAG】真实 GUI 几何取证（THX_UIDIAG=1 触发——headless 探针
	## 两次假绿后的实证通道：整树位置/尺寸/可见性写盘）
	if OS.get_environment("THX_UIDIAG") != "":
		_uidiag_run()

func _uidiag_walk(n: Node, lines: Array, depth: int) -> void:
	var pad := ""
	for i in depth:
		pad += "  "
	if n is Control:
		var c := n as Control
		lines.append("%s%s [%s] vis=%s size=%s gpos=%s min=%s" % [pad, n.get_class(), n.name,
			str(c.is_visible_in_tree()), str(c.size), str(c.global_position), str(c.get_combined_minimum_size())])
	else:
		lines.append("%s%s [%s]" % [pad, n.get_class(), n.name])
	if depth < 7:
		for c in n.get_children():
			_uidiag_walk(c, lines, depth + 1)

func _uidiag_run() -> void:
	for i in 6:
		await get_tree().process_frame
	var lines: Array = []
	_uidiag_walk(self, lines, 0)
	var f := FileAccess.open("res://Tests/uidiag_last.txt", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines))
		f.close()
	if OS.get_environment("THX_UIDIAG_QUIT") != "":
		get_tree().quit()

## 【m187 作者纠偏】scroll_h 撤销（m186 误装）——超宽根因=长提示行不换行已修；
## split 分隔柄本就可拖调宽（m137 两级分割）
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
	## 【m141 根因修】wrap 无 EXPAND=VBox 主轴只拿最小高（8px 边距线）→
	## 面板压扁内容全裁（UIDIAG 实锤：左坞 8px/右坞 74px/底坞 40px——
	## m130 起就病着，此前探针只量外层 d 未量到内层面板=假绿根源）
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	d.add_child(wrap)
	var content: Control = wrap
	if scroll:
		## 【m137】内容超尺寸对策=纵向滚动（左坞素材树等——永不重叠裁切）
		## 【m187 作者纠偏】横滚撤销（m186 误装——作者语义=内容自适配停靠而非加
		## 滚动条；超宽根因=长提示行不换行已修）
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		wrap.add_child(sc)
		content = sc
	var inner := VBoxContainer.new()
	inner.name = "Inner"
	inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	## 【m199 作者令】右坞"UI 显示不全/有空缺"根因=内层不横向撑满（几何取证：滚动
	## 视口 262px 宽内层只占 200/69px——标签页被截+右侧空条）——补横向 EXPAND
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(inner)
	## 【m140 撤销 m139 min-sync】"坞最小高≥内容最小高"与滚动对策**相克**：
	## 下限上抬后 左坞347+底坞150=497 > 默认窗(1152×648)可用≈494 → 几像素
	## 溢出=SplitContainer 挤压失效=左坞整个消失（作者实锤"编辑器模式下都
	## 无法弹出"；探针 1280×800 面积 650 碰不到该边界=假绿）。滚动才是超
	## 尺寸对策本体；防重叠由 split 尊重 min（min 保持小）+窗口 min_size 承担。
	d.set_meta("inner", inner)
	return d

## 【m199 作者令】底坞最小高=最内侧 UI 决定（不定值）：
##   initial>0=未拖动时的初始高（内容 min 更大则让位——弹幕等真内容坞沿用）；
##   initial<=0=紧贴内容（内容 min 变化时分割条自动跟随）；key=工作区键——用户拖过
##   分割条后该工作区记住拖定的高（切走再切回不丢·内容 min 更大则让位）
func set_bottom_fit(initial: float, key: String = "") -> void:
	_bottom_key = key
	_bottom_pref = 0.0
	if key != "" and _bottom_custom.has(key):
		_bottom_hug = false
		_bottom_init = float(_bottom_custom[key])
	else:
		_bottom_hug = initial <= 0.0
		_bottom_init = maxf(initial, 0.0)
	_apply_bottom_fit()

## 紧贴内容时的偏好高（宿主给"内容此刻需要的高"——如时间轴行数；比内容下限大则按它，
## 比下限小则按内层滚动框的下限=用户仍可把坞拖到更小·内容在坞内滚动）
func set_bottom_pref(h: float) -> void:
	if is_equal_approx(_bottom_pref, maxf(h, 0.0)):
		return
	_bottom_pref = maxf(h, 0.0)
	if _bottom_hug:
		_apply_bottom_fit()

func _on_split_dragged(ofs: int) -> void:
	_bottom_hug = false
	if _bottom_key != "":
		_bottom_custom[_bottom_key] = _vsplit.size.y - float(ofs) - 4.0 ## 分割条之下=底坞高

func _apply_bottom_fit() -> void:
	if _vsplit == null or _bottom == null:
		return
	var mn: float = _bottom.get_combined_minimum_size().y
	var want: float = maxf(mn, _bottom_pref) if _bottom_hug else maxf(_bottom_init, mn)
	_vsplit.split_offset = -maxf(want, 1.0)

func _on_bottom_min_changed() -> void:
	if _bottom_hug:
		_apply_bottom_fit()

## 中部⇅底坞 竖分割（宿主量取可用高——时间轴等"内容驱动最小高"的封顶计算用）
func main_split() -> VSplitContainer:
	return _vsplit

## 切换条（五工作区钮之后由宿主追加：状态字幕+常驻工具按钮——m199 底栏并入）
func switchbar() -> HBoxContainer:
	return _switchbar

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

## —— 右坞标签头钮样式（【m199】等分坞宽自绘标签头——TabContainer 自带标签条在 270px
## 坞宽内放不下五页=只显两个；激活=主红底白字/未激活=透明底次字——中央头部页签同语言）——
func style_dock_tab(b: Button, on: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_ACCENT if on else Color.TRANSPARENT
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(3)
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", Color.WHITE if on else C_TEXT_DIM)
	b.add_theme_color_override("font_hover_color", C_TEXT)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)

## —— 工作区次级页签（中央头部行：如 角色=[角色|杂兵]）——
## colors=页签键→激活底色（缺省主红——m172 作者令：消望插件"杂兵"页签独立铁青色）
func set_header_tabs(tabs: Array, on_pick: Callable, current: String, colors: Dictionary = {}) -> void:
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
		sb.bg_color = (colors.get(t[0], C_ACCENT) as Color) if t[0] == current else Color.TRANSPARENT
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
	if dim:
		l.modulate.a = 0.55 ## 【m163 A10 二段（作者批复）】提示行透明化——纯可交给
		## UI 悬停的冗余提示降存在感（悬停 tooltip 承载细节；状态数据不受影响）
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
