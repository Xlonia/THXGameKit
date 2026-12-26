extends PopupPanel
## =============================================================
## flow_param_wizard —— 【m210·作者 20261226】参数选取向导窗口
## 作者原话："查询器等节点，你在下拉选框把太多的选项都放在了一起，导致下拉框有时
## 甚至超出了屏幕，所以建议给它们专门做一个向导窗口""选择器那里应该选取已有的
## 选择器，而非填写""应该做一个向导，负责方便用户选择到想要的参数（而减少帮助/
## 外部介绍文档的依赖）"
## 一处实现四处用（kind——入树前设好）：
##   query     查询节点的数据目录（实体/角色/行为/场地/章节/关卡/循环 分类）
##   selector  选择器——选择器节点的种类槽，与各操作的「角色选择器」槽
##   sparam    「取参」的实体参数目录
##   list_src  「列表运算」「取位」的列表来源
##   ext       外部目录（编辑器层按需供给——dyn:events 弹幕事件/dyn:clips 片段/dyn:spells 符卡/
##             dyn:ops 操作名/dyn:rule_tags 规则 tag：弹幕事件名这类此前只能打字的槽）
## 任何向导都有「或直接填写」兜底（减少打字、不禁止打字）：填了字就以它为准。
## 结构同 flow_node_picker：顶部搜索·左=分类+条目·右=介绍（含义/返回什么/怎么接）。
## selector 另给「条件」（命题）与「实体类型」——不填也行：留空后用「命题嵌套」节点
## 拉线到选择器节点的「条件」槽（不打字的路径）。
## 无 class_name（编辑器 load 自定位挂接）。
## =============================================================
signal picked(kind: String, value: Dictionary)
## query/sparam/list_src → {"text": 键}；selector → {"key","cond","extra","text"=整段选择器文本}

const W := 780
const H := 470
const C_DIM := Color("9a9aa5")
const C_TEXT := Color("e8e8e8")
const C_OK := Color("3bff40")
const C_HEAD := Color("c887ff")
const C_ENT := Color("7dffb0")

const KIND_TITLE := {
	"query": "选取要查询的数据", "selector": "选取角色选择器",
	"sparam": "选取要取的实体参数", "list_src": "选取列表来源", "ext": "选取要填进这一格的内容",
}
## 「取参」语境下的说明覆盖（与查询目录同键——但主体不是"触发者"而是给定编号的实体）
const SPARM_DESC := {
	"uid": "该实体的编号（与输入的编号相同——用来把编号往下传）",
}

var kind := "query"
var cur_key := ""   ## 打开时的当前值（selector 可为整段文本——这里自己拆出 种类/条件/类型）
var cur_cond := ""
var cur_extra := ""
var ext_items: Array = []  ## kind=ext 的目录 [[键, 显示名], …]（编辑器层供给）

var _title: Label = null
var _filter: LineEdit = null
var _group: OptionButton = null
var _list: VBoxContainer = null
var _list_sv: ScrollContainer = null
var _detail: VBoxContainer = null
var _extra: VBoxContainer = null
var _hint: Label = null
var _cond: LineEdit = null
var _free: LineEdit = null  ## 「或直接填写」兜底
var _free_dirty := false    ## 兜底框被改过（=以它为准；点了条目=以条目为准）
var _kind_o: OptionButton = null
var _items: Array = []   ## 当前可见项 [{key, zh, group, shape, cond, extra, desc}]
var _rows: Array = []    ## 可见行 Button（与 _items 对齐；组头不占位）
var _sel := -1
var _last_click_ms := 0

func _ready() -> void:
	_parse_cur()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	## 行 1：标题
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 14)
	_title.add_theme_color_override("font_color", C_HEAD)
	v.add_child(_title)
	## 行 2：搜索 + 分类下拉
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	v.add_child(row2)
	_filter = LineEdit.new()
	_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter.placeholder_text = "搜索名称/含义——回车=选定，↑↓ 选择，Esc 关闭"
	_filter.text_changed.connect(func(_t: String): _rebuild())
	_filter.gui_input.connect(_on_filter_input)
	row2.add_child(_filter)
	_group = OptionButton.new()
	_group.fit_to_longest_item = false
	_group.custom_minimum_size = Vector2(210, 0)
	_group.tooltip_text = "按所属分类只列这一类（「全部」=不筛）"
	_group.item_selected.connect(func(_i: int): _rebuild())
	row2.add_child(_group)
	## 行 3：左列条目 | 右栏介绍
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.split_offset = 380
	v.add_child(body)
	_list_sv = ScrollContainer.new()
	_list_sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_sv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list_sv.custom_minimum_size = Vector2(380, 0)
	body.add_child(_list_sv)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	_list_sv.add_child(_list)
	var dsv := ScrollContainer.new()
	dsv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dsv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dsv.custom_minimum_size = Vector2(320, 0)
	body.add_child(dsv)
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 5)
	dsv.add_child(_detail)
	_extra = VBoxContainer.new()
	_extra.add_theme_constant_override("separation", 4)
	dsv.add_child(_extra)
	## 行 4：页脚提示 + 确定/取消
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
	var ok := Button.new()
	ok.text = "确定"
	ok.pressed.connect(_confirm)
	foot.add_child(ok)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.pressed.connect(hide)
	foot.add_child(cancel)
	about_to_popup.connect(func():
		_filter.grab_focus())
	_refresh_head()
	_rebuild()
	## 预选当前值（不在目录里=不预选：直接确定=保持原值；要换就从上面选，或走「或直接填写」）
	var found_cur := false
	for i in _items.size():
		if str((_items[i] as Dictionary)["key"]) == cur_key:
			_sel = i
			found_cur = true
			break
	if not found_cur and cur_key != "":
		_sel = -1
	if _sel >= 0 and _sel < _rows.size():
		_list_sv.ensure_control_visible.call_deferred(_rows[_sel])
	_show_detail()

func _refresh_head() -> void:
	_title.text = str(KIND_TITLE.get(kind, "选取"))

## 打开时的当前值：selector 的整段文本 → 种类/条件/类型（closest / iterate(hp>1) / geniterate(hp>1,private)）
func _parse_cur() -> void:
	if kind != "selector":
		return
	var s := cur_key.strip_edges().to_lower()
	var lp := s.find("(")
	if lp <= 0:
		cur_key = s.trim_suffix("()")
		return
	var inner := s.substr(lp + 1, maxf(s.length() - lp - 2, 0))
	cur_key = s.substr(0, lp).strip_edges()
	var segs := inner.split(",")
	cur_cond = segs[0].strip_edges() if segs.size() > 0 else ""
	cur_extra = segs[1].strip_edges() if segs.size() > 1 else ""

## 目录（内核表）→ _items
func _collect() -> void:
	_items.clear()
	if kind == "query":
		for q0 in FlowGraph.QUERY_ITEMS:
			var q: Array = q0
			var zh := str(q[1])
			_items.append({"key": str(q[0]), "zh": zh, "group": zh.split("·")[0], "shape": "num",
				"cond": "", "extra": "", "desc": FlowGraph.query_desc(str(q[0]))})
	elif kind == "selector":
		for s0 in FlowGraph.SELECTORS:
			var m := FlowGraph.selector_meta(str((s0 as Array)[0]))
			_items.append({"key": str(m["key"]), "zh": str(m["zh"]),
				"group": "单数（返回一个角色）" if str(m["shape"]) == FlowGraph.SHAPE_ENT else "复数（返回角色列表）",
				"shape": str(m["shape"]), "cond": str(m["cond"]), "extra": str(m["extra"]), "desc": str(m["desc"])})
	elif kind == "sparam":
		for u0 in FlowGraph.UBY_PARAMS:
			var u: Array = u0
			var uk := str(u[0])
			_items.append({"key": uk, "zh": str(u[1]), "group": "该实体的参数", "shape": "num",
				"cond": "", "extra": "", "desc": str(SPARM_DESC.get(uk, FlowGraph.query_desc(uk)))})
	elif kind == "ext":
		for e0 in ext_items:
			var e: Array = e0
			_items.append({"key": str(e[0]), "zh": str(e[1]), "group": "可选取的项", "shape": "str", "cond": "", "extra": "", "desc": ""})
	else:
		for l0 in FlowGraph.LIST_CHOICES:
			var l: Array = l0
			_items.append({"key": str(l[0]), "zh": str(l[1]), "group": "列表来源", "shape": "list", "cond": "", "extra": "",
				"desc": "场上当前全部存活的角色" if str(l[0]) == "chara" else "场上当前全部弹幕"})
	var q1 := _filter.text.strip_edges().to_lower()
	var g1 := str(_group.get_item_metadata(_group.selected)) if (_group != null and _group.selected >= 0) else ""
	for it0 in _items.duplicate():
		var it: Dictionary = it0
		if q1 != "" and not (str(it["key"]).to_lower().contains(q1) or str(it["zh"]).contains(q1) or str(it["desc"]).contains(q1)):
			_items.erase(it)
		elif g1 != "" and str(it["group"]) != g1:
			_items.erase(it)

func _rebuild() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	## 分类下拉（保留当前选择）
	if _group.item_count == 0:
		_group.add_item("分类：全部")
		_group.set_item_metadata(0, "")
		var seen: Array = []
		var src: Array = FlowGraph.LIST_CHOICES
		if kind == "query":
			src = FlowGraph.QUERY_ITEMS
		elif kind == "selector":
			src = FlowGraph.SELECTORS
		elif kind == "sparam":
			src = FlowGraph.UBY_PARAMS
		for it0 in src:
			var g := ""
			if kind == "query":
				g = str((it0 as Array)[1]).split("·")[0]
			elif kind == "selector":
				g = "单数（返回一个角色）" if str(FlowGraph.selector_meta(str((it0 as Array)[0]))["shape"]) == FlowGraph.SHAPE_ENT else "复数（返回角色列表）"
			elif kind == "sparam":
				g = "该实体的参数"
			elif kind == "ext":
				g = "可选取的项"
			else:
				g = "列表来源"
			if not seen.has(g):
				seen.append(g)
		for g2 in seen:
			_group.add_item("分类：" + str(g2))
			_group.set_item_metadata(_group.item_count - 1, str(g2))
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
			gh.add_theme_color_override("font_color", C_HEAD)
			_list.add_child(gh)
		var b := Button.new()
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 12)
		b.text = str(it["zh"]) + "\u3000［" + str(it["key"]) + "］"
		b.tooltip_text = "%s\n%s" % [it["key"], it["desc"]]
		b.pressed.connect(_on_row_pressed.bind(i))
		_list.add_child(b)
		_rows.append(b)
	if _items.is_empty():
		var e := Label.new()
		e.text = "（没有匹配的项——换个关键词，或把分类切回「全部」）"
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.add_theme_font_size_override("font_size", 11)
		e.add_theme_color_override("font_color", C_DIM)
		_list.add_child(e)
	_sel = 0 if not _items.is_empty() else -1
	_show_detail()
	_hint.text = "单击=看介绍　再点一次/回车=选定" if kind != "selector" \
		else "单击=看介绍　再点一次/回车=选定　单数=返回一个角色（菱形口）·复数=返回角色列表（日字口）"
	if _sel >= 0 and _sel < _rows.size():
		_list_sv.ensure_control_visible.call_deferred(_rows[_sel])

func _on_row_pressed(i: int) -> void:
	var now := Time.get_ticks_msec()
	if _sel == i and now - _last_click_ms < 420:
		_confirm()
		return
	_last_click_ms = now
	_free_dirty = false ## 点了条目=以条目为准
	_sel = i
	_show_detail()
	if _sel >= 0 and _sel < _rows.size():
		_list_sv.ensure_control_visible(_rows[_sel])

func _move_sel(d: int) -> void:
	if _items.is_empty():
		return
	_sel = clampi(_sel + d, 0, _items.size() - 1)
	_free_dirty = false
	_show_detail()
	_list_sv.ensure_control_visible(_rows[_sel])

func _confirm() -> void:
	var free := _free.text.strip_edges() if _free != null else ""
	if (_free_dirty or _sel < 0) and free != "": ## 「或直接填写」——填了字就以它为准（选择器的整段文本同理）；没选中项时=当前值/手填值
		picked.emit(kind, {"text": free} if kind != "selector" else {"key": free, "cond": "", "extra": "", "text": free})
		hide()
		return
	if _sel < 0 or _sel >= _items.size():
		return
	var it: Dictionary = _items[_sel]
	var v := {"text": str(it["key"])}
	if kind == "selector":
		var cd := _cond.text.strip_edges() if _cond != null else cur_cond
		var ex := ""
		if _kind_o != null and _kind_o.selected >= 0:
			ex = str(_kind_o.get_item_metadata(_kind_o.selected))
		v = {"key": str(it["key"]), "cond": cd, "extra": ex, "text": FlowGraph.selector_text(str(it["key"]), cd, ex)}
	picked.emit(kind, v)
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
			rb.add_theme_color_override("font_color", Color("e6d4ff"))
			rb.add_theme_color_override("font_hover_color", Color("e6d4ff"))
		else:
			rb.remove_theme_color_override("font_color")
			rb.remove_theme_color_override("font_hover_color")
	for c in _detail.get_children():
		_detail.remove_child(c)
		c.queue_free()
	## 附加参数区重建前先留住所填的条件（换一个"满足命题的…"选择器时沿用）
	if _cond != null:
		cur_cond = _cond.text
	for c2 in _extra.get_children():
		_extra.remove_child(c2)
		c2.queue_free()
	_cond = null
	_kind_o = null
	if _sel < 0 or _sel >= _items.size():
		_detail.add_child(_lbl("（目录是空的——可以直接在下面填写）", C_DIM) if _items.is_empty()
			else _lbl("（没有选中任何项）——当前值是手填的或目录里没有；直接确定=保持原值，也可以在下面改", C_DIM))
		_add_free()
		return
	var it: Dictionary = _items[_sel]
	var is_ent: bool = str(it["shape"]) == FlowGraph.SHAPE_ENT
	_detail.add_child(_lbl(str(it["zh"]), C_ENT if is_ent else (C_OK if str(it["shape"]) == "list" else C_TEXT), 15))
	var how := str(it["key"])
	if kind == "selector":
		how = FlowGraph.selector_text(str(it["key"]), "条件", "类型") ## 示意写法（条件/类型是占位）
	_detail.add_child(_lbl("写法：" + how, C_DIM, 11))
	_detail.add_child(_lbl(str(it["desc"]) if str(it["desc"]) != "" else "（暂无说明）", C_TEXT))
	match str(it["shape"]):
		"num":
			_detail.add_child(_lbl("返回：一个数字（方口）——可拉线接到数值形参槽，或接「运算」节点参与算式", C_DIM, 11))
		FlowGraph.SHAPE_ENT:
			_detail.add_child(_lbl("返回：一个角色（单实体·菱形口）——可直接接「取参」的编号槽、接「角色选择器」这类列表口（按单个计）；它本身不是一个列表", C_DIM, 11))
		_:
			_detail.add_child(_lbl("返回：角色列表（日字口）——接到「角色选择器」这类列表口；要取出其中单个，请经「取位」或「检索器」", C_DIM, 11))
	if kind == "selector" and str(it["cond"]) != "":
		_detail.add_child(_lbl("这个选择器需要「条件」（命题）——只在满足它的角色里选。可以在下面直接写（如 hp>1），或留空后把「命题嵌套」节点的输出拉线到选择器节点的「条件」槽。", C_DIM, 11))
		_extra.add_child(_lbl("条件（命题）", C_TEXT, 11))
		_cond = LineEdit.new()
		_cond.placeholder_text = "例：hp>1　hpper<0.5　x>200"
		_cond.text = cur_cond
		_extra.add_child(_cond)
	if kind == "selector" and str(it["extra"]) == "kind":
		_extra.add_child(_lbl("实体类型", C_TEXT, 11))
		_kind_o = OptionButton.new()
		for k0 in FlowGraph.SEL_KINDS:
			_kind_o.add_item("（未选）" if str(k0) == "" else str(k0))
			_kind_o.set_item_metadata(_kind_o.item_count - 1, str(k0))
			if str(k0) == cur_extra:
				_kind_o.select(_kind_o.item_count - 1)
		_extra.add_child(_kind_o)
	_add_free()

## 【m210】「或直接填写」兜底（任何向导都有——减少打字、不禁止打字）：初值=打开时的当前值
func _add_free() -> void:
	_extra.add_child(_lbl("或直接填写（填了字以它为准；留空=用上面选中的项）", C_DIM, 11))
	_free = LineEdit.new()
	_free.text = cur_key if kind != "selector" else (FlowGraph.selector_text(cur_key, cur_cond, cur_extra) if cur_key != "" else "")
	_free.text_changed.connect(func(_t: String): _free_dirty = true)
	_free.text_submitted.connect(func(_t: String): _confirm())
	_extra.add_child(_free)
