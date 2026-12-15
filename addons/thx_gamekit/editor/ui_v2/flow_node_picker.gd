extends PopupPanel
## =============================================================
## flow_node_picker —— 【流程 F2·作者 20261216】节点菜单窗口
## 作者原话："触发器和新增节点那里，下拉菜单的内容太多有些不方便，建议这样：用户用
## 下拉菜单选取范围是角色/……/章节 的作用方向，然后在点击“+操作”等按钮后弹出相关
## 方面的节点的菜单窗口，顺便用额外窗口的空间介绍这个流程是干什么的"
## 一处实现三处用：逻辑页工具条「+操作」「+触发器」／触发器节点内「预设」槽双击／
## 右坞检查器。内容=内核表（PresetTriggers.groups / FlowSignature.groups + OP_DOC）
## ——本文件只管窗口：顶部切范围·左列=该范围的节点·右栏=介绍（含义/形参/可挂载/
## 实装状态/出处）。低等级操作在任何脚本中都可用（切范围即可添加）。
## 无 class_name（编辑器 load 自定位挂接）。
## =============================================================
signal picked(kind: String, item: String)  ## 选中并确认（trig 的 item=""=留空）
signal scope_changed(scope: String)         ## 窗口内切了作用范围（工具条下拉同步）

const W := 700
const H := 470
const C_DIM := Color("9a9aa5")
const C_TEXT := Color("e8e8e8")
const C_BAD := Color("ff4d4d")
const C_WARN := Color("eeb30b")
const C_OK := Color("3bff40")
const C_HEAD := Color("c887ff")

var kind := "func"   ## func=操作节点菜单 / trig=触发器预设菜单（须在入树前设好）
var scope := "chara" ## 打开时的作用范围（chara/spell/chapter/field/level）

var _tabs: Dictionary = {}          ## scope → Button
var _title: Label = null
var _filter: LineEdit = null
var _list: VBoxContainer = null
var _list_sv: ScrollContainer = null
var _detail: VBoxContainer = null
var _hint: Label = null
var _items: Array = []              ## 当前可见项 [{name, zh, group, impl}]
var _rows: Array = []               ## 可见行 Button（与 _items 对齐；组头不占位）
var _sel := -1
var _last_click_ms := 0

func _ready() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	## 行 1：标题 + 作用范围页签（窗口内直接切——工具条下拉同步）
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	v.add_child(head)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 14)
	head.add_child(_title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	for s0 in PresetTriggers.SCOPES:
		var s := str(s0)
		var b := Button.new()
		b.text = PresetTriggers.scope_zh(s)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 12)
		b.tooltip_text = "只列「%s」方面的节点" % PresetTriggers.scope_zh(s)
		b.pressed.connect(_set_scope.bind(s))
		_tabs[s] = b
		head.add_child(b)
	## 行 2：搜索
	_filter = LineEdit.new()
	_filter.placeholder_text = "搜索名称/含义——回车=添加选中项，↑↓ 选择，Esc 关闭"
	_filter.text_changed.connect(func(_t: String): _rebuild())
	_filter.gui_input.connect(_on_filter_input)
	v.add_child(_filter)
	## 行 3：左列节点清单 | 右栏介绍
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.split_offset = 340
	v.add_child(body)
	_list_sv = ScrollContainer.new()
	_list_sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_sv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list_sv.custom_minimum_size = Vector2(340, 0)
	body.add_child(_list_sv)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	_list_sv.add_child(_list)
	var dsv := ScrollContainer.new()
	dsv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dsv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dsv.custom_minimum_size = Vector2(290, 0)
	body.add_child(dsv)
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 5)
	dsv.add_child(_detail)
	## 行 4：页脚提示 + 确认/取消
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	v.add_child(foot)
	_hint = Label.new()
	_hint.clip_text = true
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.add_theme_font_size_override("font_size", 11)
	_hint.add_theme_color_override("font_color", C_DIM)
	foot.add_child(_hint)
	if kind == "trig":
		var blank := Button.new()
		blank.text = "留空（不触发）"
		blank.focus_mode = Control.FOCUS_NONE
		blank.tooltip_text = "触发器节点留空=false：脚本不检测任何东西、永不触发"
		blank.pressed.connect(func():
			picked.emit("trig", "")
			hide())
		foot.add_child(blank)
	var add := Button.new()
	add.text = "添加"
	add.pressed.connect(_confirm)
	foot.add_child(add)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.pressed.connect(hide)
	foot.add_child(cancel)
	about_to_popup.connect(func():
		_filter.grab_focus())
	_refresh_head()
	_rebuild()

func _refresh_head() -> void:
	_title.text = ("添加操作节点" if kind == "func" else "选择触发器预设") + "——%s" % PresetTriggers.scope_zh(scope)
	_title.add_theme_color_override("font_color", Color("f05565") if kind == "func" else C_HEAD)
	for s in _tabs:
		(_tabs[s] as Button).button_pressed = (str(s) == scope)

func _set_scope(s: String) -> void:
	if s == scope:
		return
	scope = s
	_refresh_head()
	_rebuild()
	scope_changed.emit(s)

## 该范围的相关节点（内核分组表）→ _items
func _collect() -> void:
	_items.clear()
	var src: Array = FlowSignature.groups(scope) if kind == "func" else PresetTriggers.groups(scope)
	for g0 in src:
		var g: Array = g0
		for nm0 in g[1]:
			var nm := str(nm0)
			var zh := ""
			var impl := ""
			if kind == "func":
				var doc := FlowSignature.doc_of(nm)
				zh = str(doc.get("zh", ""))
				impl = str(doc.get("impl", ""))
			else:
				zh = PresetTriggers.zh_of(nm)
			_items.append({"name": nm, "zh": zh, "group": str(g[0]), "impl": impl})
	var q := _filter.text.strip_edges().to_lower()
	if q != "":
		var kept: Array = []
		for it in _items:
			if str(it["name"]).to_lower().contains(q) or str(it["zh"]).contains(q) or str(it["group"]).contains(q):
				kept.append(it)
		_items = kept

func _rebuild() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	_collect()
	var last_group := ""
	for i in _items.size():
		var it: Dictionary = _items[i]
		if str(it["group"]) != last_group:
			last_group = str(it["group"])
			var gh := Label.new()
			gh.text = "— " + last_group
			gh.clip_text = true
			gh.add_theme_font_size_override("font_size", 11)
			gh.add_theme_color_override("font_color", C_HEAD if kind == "trig" else Color("f05565"))
			_list.add_child(gh)
		var b := Button.new()
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 12)
		## 行文本=名称　含义［未实装/部分］（含义全宽排布；悬停看全名）
		b.text = str(it["name"]) + "\u3000" + str(it["zh"]) + (("［未实装］" if str(it["impl"]).begins_with("未实装") else ("［部分］" if str(it["impl"]) != "" else "")))
		b.tooltip_text = "%s\n%s" % [it["name"], it["zh"]]
		b.pressed.connect(_on_row_pressed.bind(i))
		_list.add_child(b)
		_rows.append(b)
	if _items.is_empty():
		var e := Label.new()
		e.text = "（该范围没有匹配的节点——换个关键词，或点右上角切换作用范围）"
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.add_theme_font_size_override("font_size", 11)
		e.add_theme_color_override("font_color", C_DIM)
		_list.add_child(e)
	_sel = 0 if not _items.is_empty() else -1
	_show_detail()
	_hint.text = "单击=看介绍　再点一次/回车=添加　低等级操作在任何脚本中都可用（切范围即可添加）" if kind == "func" \
		else "单击=看介绍　再点一次/回车=选用　留空=false 不触发"
	if _sel >= 0 and _sel < _rows.size():
		_list_sv.ensure_control_visible.call_deferred(_rows[_sel]) ## 选中项滚入视野（容器布局后才有滚动范围）

func _on_row_pressed(i: int) -> void:
	var now := Time.get_ticks_msec()
	if _sel == i and now - _last_click_ms < 420:
		_confirm()
		return
	_last_click_ms = now
	_sel = i
	_show_detail()
	if _sel >= 0 and _sel < _rows.size():
		_list_sv.ensure_control_visible(_rows[_sel])

func _move_sel(d: int) -> void:
	if _items.is_empty():
		return
	_sel = clampi(_sel + d, 0, _items.size() - 1)
	_show_detail()
	_list_sv.ensure_control_visible(_rows[_sel])

func _confirm() -> void:
	if _sel < 0 or _sel >= _items.size():
		return
	picked.emit(kind, str(_items[_sel]["name"]))
	hide()

func _on_filter_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not (ev as InputEventKey).pressed or (ev as InputEventKey).echo:
		return
	var k: int = (ev as InputEventKey).keycode
	if k == KEY_DOWN:
		_move_sel(1)
		_filter.accept_event()
	elif k == KEY_UP:
		_move_sel(-1)
		_filter.accept_event()
	elif k == KEY_ENTER or k == KEY_KP_ENTER:
		_confirm()
		_filter.accept_event()
	elif k == KEY_ESCAPE:
		hide()
		_filter.accept_event()

func _lbl(txt: String, col: Color, size := 12) -> Label:
	var l := Label.new()
	l.text = txt
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l

func _show_detail() -> void:
	## 选中行高亮（flat 按钮无选中态——选中=实底框+强调色字，其余=扁平行）
	for i in _rows.size():
		var rb: Button = _rows[i]
		var on: bool = (i == _sel)
		rb.flat = not on
		rb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if on:
			rb.add_theme_color_override("font_color", C_HEAD if kind == "trig" else Color("ffb3bd"))
			rb.add_theme_color_override("font_hover_color", C_HEAD if kind == "trig" else Color("ffb3bd"))
		else:
			rb.remove_theme_color_override("font_color")
			rb.remove_theme_color_override("font_hover_color")
	for c in _detail.get_children():
		_detail.remove_child(c)
		c.queue_free()
	if _sel < 0 or _sel >= _items.size():
		_detail.add_child(_lbl("（左侧选中一个节点查看介绍）", C_DIM, 12))
		return
	var it: Dictionary = _items[_sel]
	var nm := str(it["name"])
	var lv := OpLevels.level_of(nm) if kind == "func" else (PresetTriggers.level_of(nm) if PresetTriggers.has(nm) else -1)
	var lv_txt: String = (PresetTriggers.LEVEL_NAMES[lv] + "级") if (lv >= 0 and lv < PresetTriggers.LEVEL_NAMES.size()) else ""
	_detail.add_child(_lbl(nm + ("　［%s］" % lv_txt if lv_txt != "" else ""), Color("f05565") if kind == "func" else C_HEAD, 15))
	_detail.add_child(_lbl(str(it["group"]), C_DIM, 11))
	_detail.add_child(_lbl("含义", C_TEXT, 12))
	_detail.add_child(_lbl(str(it["zh"]) if str(it["zh"]) != "" else "（未登记说明）", C_TEXT, 12))
	## 形参
	var ps: Array = FlowSignature.params_of(nm) if kind == "func" else PresetTriggers.params_of(nm)
	var plines := ""
	if kind == "func" and not FlowSignature.has_signature(nm):
		var doc := FlowSignature.doc_of(nm)
		plines = "· 策划案形参：%s" % str(doc.get("args", "（无形参）"))
		plines += "\n· 节点内暂为单个「参数」框（宿主实装后按形参拆分）"
	else:
		for sp0 in ps:
			var sp: Dictionary = sp0
			var opt := "（可留空）" if bool(sp.get("opt", false)) else ""
			var hint := str(sp.get("hint", ""))
			plines += "· %s［%s］%s%s%s" % [str(sp.get("name", "")), str(sp.get("type", "")), opt,
				"：" if hint != "" else "", hint]
			if str(sp.get("dflt", "")) != "":
				plines += "　默认=%s" % str(sp.get("dflt", ""))
			plines += "\n"
		if ps.is_empty():
			plines = "（无形参）"
	_detail.add_child(_lbl("形参", C_TEXT, 12))
	_detail.add_child(_lbl(plines.strip_edges(), C_DIM, 11))
	if kind == "trig":
		## 触发时提供的语境量 + 运行域
		var ctx: Array = PresetTriggers.get_preset(nm).get("ctx", [])
		if not ctx.is_empty():
			_detail.add_child(_lbl("触发时提供", C_TEXT, 12))
			_detail.add_child(_lbl("、".join(PackedStringArray(ctx)), C_DIM, 11))
		var mount_txt := {"chara": "角色（本角色）", "spell": "符卡（源实体=符卡本身）", "chapter": "章节（本章节）",
			"level": "关卡（所有章节）", "field": "场地规则（起始=进入范围／结束=离开／逐帧=在范围内每事件帧）"}
		_detail.add_child(_lbl("挂载于", C_TEXT, 12))
		_detail.add_child(_lbl(str(mount_txt.get(PresetTriggers.scope_of(nm), "")), C_DIM, 11))
		var host := PresetTriggers.host_of(nm)
		_detail.add_child(_lbl("运行", C_TEXT, 12))
		_detail.add_child(_lbl("实机宿主＋章节运行预览（ChapterFlow）" if host == "chapter" else "实机宿主角色/符卡/场地挂载运行时", C_DIM, 11))
		if scope == "field":
			_detail.add_child(_lbl("场地挂载的时机映射", C_WARN, 12))
			_detail.add_child(_lbl("起始=处理对象（角色）进入规则范围／结束=离开／逐帧=在范围内每个事件帧；角色触发器=对范围内的处理对象生效。" \
				+ "其余时机（阈值/反馈/Next/关卡起止）在场地上暂不执行。策划案场地规则节未定义触发时机——此映射待作者核对", C_DIM, 11))
	else:
		## 可挂载范围（等级规则：操作节点不得高于挂载实体；章节例外放行关卡操作）
		var mtxt := ""
		match lv:
			PresetTriggers.LV_CHARA:
				mtxt = "角色 / 符卡 / 章节 / 场地 / 关卡 的脚本"
			PresetTriggers.LV_CHAPTER:
				mtxt = "章节 / 场地 / 关卡 的脚本"
			PresetTriggers.LV_LEVEL:
				mtxt = "关卡的脚本；章节脚本也可执行（章节例外）"
			_:
				mtxt = "未登记等级——按角色级放行"
		_detail.add_child(_lbl("可用于", C_TEXT, 12))
		_detail.add_child(_lbl(mtxt, C_DIM, 11))
		var impl := str(it["impl"])
		_detail.add_child(_lbl("实装", C_TEXT, 12))
		if impl == "":
			_detail.add_child(_lbl("✓ 已实装", C_OK, 11))
		elif impl.begins_with("未实装"):
			_detail.add_child(_lbl("⚠ " + impl, C_BAD, 11))
		else:
			_detail.add_child(_lbl("⚠ " + impl, C_WARN, 11))
		_detail.add_child(_lbl("出处：%s" % str(FlowSignature.doc_of(nm).get("src", "")), C_DIM, 10))
