extends Control
## =============================================================
## motion_panel —— 角色运动（运动树）面板（m172 作者令·角色工作区"位置"页右侧竖框）
## 上=运动轨：**单轨**（策划案"每个角色同一时间只能有一个运动片段"）——段=名@tick
##   块（后到覆盖先到），空缺被"静止"覆盖；点选高亮/拖块=tick（帧·右键/Shift 滚轮
##   定位）/素材库"角色运动"（📥 kind=motion）拖入=插入段/🗑 删选中。
## 下=运动数据七字段（新二定稿）：begin_x/begin_y（空=继承上一片段）·
##   vanish/appear（渐隐/渐显）·x/y/speed（运动参数与运算——作者令不冠"弹幕"）——回车/失焦写回
##   chara/motion/<名>.thx（THX1 role=motion——MotionData 序列化；不存在则建档）。
## 轨道存储=characters.csv `motion_track` 列（`名@tick;…`·tick=章节局部帧同事件
##   帧语义——chara_db 写侧自愈补头）；【m178 B4b 口径45】内存工作集优先——
##   MotionData 编辑先入 _ws（未保存修改实时可见），写盘=尽力而为（失败响亮不丢）。
## 【m178 B4b D-06/C10"两张皮"根治】⤓落地本章=运动轨逐帧积分成关键帧写回当前章
##   moves 单元格（运动=关键帧——作者令；恒速段逐位同拍·预览/实机同一消费者）。
## 无 class_name（编辑器 load 自定位挂接——新类类缓存免疫 m126 范式）。
## =============================================================
const C_CANVAS := Color("141419")
const C_BORDER := Color("33333d")
const C_TEXT_DIM := Color("9a9aa5")
const C_ACCENT := Color("b50321")
const C_SEG := Color("2a4a5a")      ## 运动段=青灰底
const C_SEG_TXT := Color("bcd8e8")
const C_STILL := Color("232630")    ## 静止=暗灰
const FIELDS := [["begin_x", "起点X(空=继承·场地px)"], ["begin_y", "起点Y(空=继承·场地px)"], ["vanish", "渐隐帧数(上动作)"],
	["appear", "渐显帧数(本片段)"], ["x", "X速度(px/帧)"], ["y", "Y速度(px/帧)"], ["speed", "速度倍乘"]]

const TAIL_DEMO_FRAMES := 300 ## 【m180 B6 M-10】轨无终止符——末段演示窗=5s（预览回卷点+积分尾关键帧·非运动终点语义）
var chara_name := ""
var entries: Array = [] ## [{name, tick}]（track 单轨——tick 升序渲染，后到覆盖先到）
var sel_idx := -1 ## 选中段 idx（entries 序）
var on_status: Callable = Callable() ## 编辑器状态栏回调
var _track: Control = null
var _fields := {} ## 字段键 → LineEdit
var _sel_lbl: Label = null
var _open_o: OptionButton = null ## 【m173】打开=池清单（三目录扫描）
var _ppf := 0.9 ## 轨道 px/帧
var _tr_drag := -1 ## 拖动段 idx
var _rt_drag := false ## 【m188】右键拖动播放头中
var _tr_drag_off := 0.0
## —— 【m175】运动预览（主画布播放——面板持播放态·帧回调桥接 firemap）——
var on_playhead: Callable = Callable() ## (t_f, pos, alpha, playing) → 编辑器桥 _firemap.set_motion_frame
var _pv_btn: CheckBox = null
var _pv_playing := false
var _pv_fp_mode := false ## 【m186 作者令·反转】默认=运动预览（剪影常显·可拖模设定继承起点·轨点击看任一帧）；勾选=火力点预览（模特+火力点编辑视图）
var on_fp_mode: Callable = Callable() ## 火力点模式切换桥（编辑器→firemap.set_fp_mode）
var on_model_drag: Callable = Callable() ## 剪影拖动桥（firemap→_pv_drag_to）
var _pv_t := 0.0 ## 播放头帧（轨上点击=定位）
var _pv_pos := Vector2(200, 200)
var _pv_alpha := 1.0
var _pv_seg_key := ""
var _ws: Dictionary = {} ## 【m178 B4b 口径45】内存工作集（名→MotionData）——编辑先入此，文件=尽力落
var on_land: Callable = Callable() ## 【m178 B4b D-06】⤓落地本章 moves（编辑器接线 _motion_land_to_chapter）
var _tn_in: LineEdit = null ## 【m189】轨资产名输入（独立分组——用户命名）
var _pv_md: Variant = null ## 段内 MotionData 缓存（段切换才读——逐帧两次文件读撤除）

func _ready() -> void:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	add_child(v)
	var cap := Label.new()
	cap.text = "角色运动（单轨——空缺被「静止」覆盖；tick=帧·拖块/右键/Shift 滚轮定位）"
	cap.add_theme_font_size_override("font_size", 12)
	cap.add_theme_color_override("font_color", C_TEXT_DIM)
	cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cap.custom_minimum_size = Vector2(0, 30)
	v.add_child(cap)
	_track = Control.new()
	_track.custom_minimum_size = Vector2(0, 46)
	_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track.draw.connect(_draw_track)
	_track.gui_input.connect(_track_input)
	_track.mouse_filter = Control.MOUSE_FILTER_PASS ## 【m175】点击本控件收+拖放透传面板
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 50)
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS ## 【m172 作者令】轨道向右无限延伸
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.add_child(_track)
	v.add_child(sc)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 2)
	v.add_child(tools)
	var delb := Button.new()
	delb.text = "🗑"
	delb.focus_mode = Control.FOCUS_NONE
	delb.tooltip_text = "删除选中运动段（该段回归「静止」）"
	delb.pressed.connect(_del_sel)
	tools.add_child(delb)
	## 【m173 作者令】新建/打开/保存三件套（此前缺失=没法测试拖入）
	var nm_in := LineEdit.new()
	nm_in.placeholder_text = "新运动名"
	nm_in.custom_minimum_size = Vector2(76, 0)
	nm_in.tooltip_text = "输入运动名→「＋」建档（chara/motion/<名>.thx·默认空字段）"
	tools.add_child(nm_in)
	var newb := Button.new()
	newb.text = "＋"
	newb.focus_mode = Control.FOCUS_NONE
	newb.tooltip_text = "新建运动文件并挂到轨尾（0.1 秒帧语义）"
	newb.pressed.connect(func(): _new_motion(nm_in.text))
	tools.add_child(newb)
	_open_o = OptionButton.new()
	_open_o.custom_minimum_size = Vector2(96, 0)
	_open_o.tooltip_text = "打开=池中运动载入到轨上编辑（已在轨=直接选中）"
	_open_o.item_selected.connect(func(i: int): _open_motion(str(_open_o.get_item_metadata(i))))
	tools.add_child(_open_o)
	## 【m185 作者令】保存=保存到资源库（不再写 characters.csv——轨=资产
	## motion_track 池·素材库「角色运动」分类可见）；⤓落地本章=另一职责（写 moves）
	## 【m189 作者令】轨=独立分组资产（不绑角色——由用户命名分组）；装载=拖到轨套用
	var tn_in := LineEdit.new()
	tn_in.placeholder_text = "轨名（默认角色名）"
	tn_in.custom_minimum_size = Vector2(120, 0)
	tn_in.tooltip_text = "轨资产名（独立于角色——用户自行分组命名；空=用角色名）"
	tools.add_child(tn_in)
	_tn_in = tn_in
	var saveb := Button.new()
	saveb.text = "💾 保存到资源库"
	saveb.focus_mode = Control.FOCUS_NONE
	saveb.tooltip_text = "保存：字段写回运动文件+运动轨存为资源库资产（motion_track 池——素材库可见）；不再写 characters.csv"
	saveb.pressed.connect(func():
		_save_motion()
		_save_track()
		_refresh_open_list())
	tools.add_child(saveb)
	## 【m178 B4b D-06/C10】⤓落地本章=运动轨积分成关键帧写回当前章 moves（"两张皮"根治）
	var landb := Button.new()
	landb.text = "⤓ 落地本章"
	landb.focus_mode = Control.FOCUS_NONE
	landb.tooltip_text = "把本角色运动轨逐帧积分成 moves 关键帧，写回当前选定章节（运动=关键帧；轨改后可再点重新落地覆盖）"
	landb.pressed.connect(func():
		if on_land.is_valid():
			on_land.call()
		elif on_status.is_valid():
			on_status.call("落地入口未接线（编辑器未就绪）"))
	tools.add_child(landb)
	var hint := Label.new()
	hint.text = "素材库可拖入"
	hint.add_theme_font_size_override("font_size", 10)
	hint.add_theme_color_override("font_color", C_TEXT_DIM)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(hint)
	## 【m175 作者澄清】预览=位置页主场地画布（左上大块·带网格）——面板小窗撤除；
	## ▶=按运动轨在主画布播放（on_playhead 桥接 firemap——begin 绝对/继承·x/y/speed
	## 积分·appear 渐显）；**模特=当前选中角色**（右坞检查器切换）
	var pv_row := HBoxContainer.new()
	pv_row.add_theme_constant_override("separation", 4)
	v.add_child(pv_row)
	## 【m185 作者令】预览=勾选门（默认没有——勾选才预览；播放时主画布火力点模特暂时消失）
	var playb := Button.new()
	playb.text = "▶ 播放"
	playb.focus_mode = Control.FOCUS_NONE
	playb.tooltip_text = "从 0 播放运动轨（每次从 0 播放=覆盖角色坐标为起始点——begin 留空段从拖动的剪影位/中心继承）"
	playb.pressed.connect(_pv_play_from_start)
	pv_row.add_child(playb)
	_pv_btn = CheckBox.new()
	_pv_btn.text = "火力点预览"
	_pv_btn.button_pressed = false
	_pv_btn.tooltip_text = "默认=运动预览（运动剪影常显——拖动剪影摆继承起点·轨上点击定位看任一帧位置）；勾选=火力点预览（模特+火力点编辑视图）"
	_pv_btn.toggled.connect(_pv_set_enabled)
	_pv_btn.custom_minimum_size = Vector2(110, 0)
	pv_row.add_child(_pv_btn)
	var pv_note := Label.new()
	pv_note.text = "轨上点击=播放定位"
	pv_note.add_theme_font_size_override("font_size", 10)
	pv_note.add_theme_color_override("font_color", C_TEXT_DIM)
	pv_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv_row.add_child(pv_note)
	_sel_lbl = Label.new()
	_sel_lbl.text = "（未选中段——点轨上运动块编辑其数据）"
	_sel_lbl.add_theme_font_size_override("font_size", 11)
	_sel_lbl.add_theme_color_override("font_color", C_SEG_TXT)
	_sel_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_sel_lbl)
	var g := GridContainer.new()
	g.columns = 2
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 8)
	v.add_child(g)
	for fd in FIELDS:
		## 【m188 作者令】标签=字段名（begin_x…——中文说明入 tooltip；此前显示中文
		## 描述且换行自适应=文字竖排/输入框巨大滑稽现状撤销——右坞宽内正常排布）
		var l := Label.new()
		l.text = fd[0]
		l.add_theme_color_override("font_color", C_TEXT_DIM)
		l.tooltip_text = fd[1]
		g.add_child(l)
		var e := LineEdit.new()
		e.custom_minimum_size = Vector2(100, 0)
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		e.placeholder_text = "表达式/数值"
		var col: String = fd[0]
		e.text_submitted.connect(func(_t: String): _save_motion())
		e.focus_exited.connect(func(): _save_motion())
		_fields[col] = e
		g.add_child(e)
	var note := Label.new()
	note.text = "字段保存=写回 chara/motion/<名>.thx（THX1 role=motion·不存在自动建档）"
	note.add_theme_font_size_override("font_size", 10)
	note.add_theme_color_override("font_color", C_TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(0, 26)
	v.add_child(note)

func set_chara(nm: String) -> void:
	chara_name = nm
	## 【m185】轨装载=资源库轨资产优先（motion_track/<名>.thx）→characters.csv 旧列回落（兼容）
	var cell := ""
	var tp := _track_path(nm)
	if tp != "":
		cell = _cell_of(_parse_track_thx(FileAccess.get_file_as_string(tp))["segs"])
	if cell == "":
		cell = str(CharaDB.get_by_name(nm).get("motion_track", ""))
	entries = _parse_track(cell)
	sel_idx = -1
	if _sel_lbl != null:
		_sel_lbl.text = "模特=%s（未选中段——点轨上运动块编辑其数据）" % nm
	for k in _fields:
		(_fields[k] as LineEdit).text = ""
	queue_redraw()
	_refresh_open_list() ## 【m173】池清单随角色刷新（新建建档后立即可打开）
	if _track != null:
		_track.queue_redraw()

## 【m173 作者令】打开=池清单刷新（【m174】content 池走 ContentFS.list_dir 双环境）
func _refresh_open_list() -> void:
	if _open_o == null:
		return
	_open_o.clear()
	_open_o.add_item("打开…")
	_open_o.set_item_metadata(0, "")
	var seen := {}
	for f10 in ContentFS.list_dir(POOL_REL):
		var bn := str(f10).get_basename()
		if str(f10).to_lower().ends_with(".thx") and bn != "" and not seen.has(bn):
			seen[bn] = true
			_open_o.add_item(bn)
			_open_o.set_item_metadata(_open_o.item_count - 1, bn)
	for pth in [THXKit.kpath("res://addons/thx_gamekit/data/chara/motion"),
			THXKit.PROJECTS_DIR.path_join("thx_export")]: ## 【m179 B5 二期 E-07】固定导出目录（user://——裸 res 相对路径双环境漏文件）
		var da := DirAccess.open(pth)
		if da == null:
			continue
		da.list_dir_begin()
		var f9 := da.get_next()
		while f9 != "":
			if f9.to_lower().ends_with(".thx") and not seen.has(f9.get_basename()):
				seen[f9.get_basename()] = true
				_open_o.add_item(f9.get_basename())
				_open_o.set_item_metadata(_open_o.item_count - 1, f9.get_basename())
			f9 = da.get_next()
	## 轨上但池中暂无的段名也列进去（字段保存建档前可见）
	for e in entries:
		var nmm := str(e["name"])
		if not seen.has(nmm):
			_open_o.add_item(nmm + "（未建档）")
			_open_o.set_item_metadata(_open_o.item_count - 1, nmm)

func _new_motion(nm: String) -> void:
	## 【m173 作者令】新建=建档默认空字段运动文件+挂轨尾
	nm = nm.strip_edges()
	if nm == "":
		if on_status.is_valid():
			on_status.call("先输入新运动名再点 ＋")
		return
	if _motion_path(nm) != "":
		if on_status.is_valid():
			on_status.call("运动 %s 已存在——「打开…」载入即可" % nm)
		return
	var md_cls: GDScript = load(THXKit.kpath("res://addons/thx_gamekit/core/flow/motion_data.gd"))
	var md: Variant = md_cls.new()
	md.name = nm
	_ws[nm] = md ## 【m178 B4b 口径45】建档先入工作集（写盘尽力——失败仍可编辑/预览）
	if not ContentFS.write_text(POOL_REL.path_join(nm + ".thx"), md.to_thx()):
		if on_status.is_valid():
			on_status.call("⚠ 运动 %s 已入工作集但建档写盘失败（content 不可写）——素材库暂不可见" % nm)
	else:
		_refresh_open_list()
	var tk := (int(entries[entries.size() - 1]["tick"]) + 100) if not entries.is_empty() else 0
	entries.append({"name": nm, "tick": tk})
	entries.sort_custom(func(a, b): return int(a["tick"]) < int(b["tick"]))
	for i in entries.size():
		if str(entries[i]["name"]) == nm and int(entries[i]["tick"]) == tk:
			sel_idx = i
	_save_track()
	_select_seg(sel_idx)
	if _track != null:
		_track.queue_redraw()
	if on_status.is_valid():
		on_status.call("已新建运动 %s（chara/motion/<名>.thx·挂轨 @%d）" % [nm, tk])

func _open_motion(nm: String) -> void:
	## 【m173 作者令】打开=池中运动载入到轨上编辑（已在轨=直接选中）
	if nm == "" or chara_name == "":
		return
	for i in entries.size():
		if str(entries[i]["name"]) == nm:
			_select_seg(i)
			return
	var tk := (int(entries[entries.size() - 1]["tick"]) + 100) if not entries.is_empty() else 0
	entries.append({"name": nm, "tick": tk})
	entries.sort_custom(func(a, b): return int(a["tick"]) < int(b["tick"]))
	for i in entries.size():
		if str(entries[i]["name"]) == nm and int(entries[i]["tick"]) == tk:
			sel_idx = i
	_save_track()
	_select_seg(sel_idx)
	if _track != null:
		_track.queue_redraw()
	if on_status.is_valid():
		on_status.call("已打开运动 %s（挂轨 @%d——拖块调时点）" % [nm, tk])

## —— 轨道 cell（`名@tick;…`——tick 升序序列化）——
static func _parse_track(cell: String) -> Array:
	var out: Array = []
	for seg in cell.split(";", false):
		var t := seg.strip_edges()
		if t == "":
			continue
		var ai := t.find("@")
		if ai < 0:
			continue
		var nmm := t.substr(0, ai).strip_edges()
		var tk := maxi(t.substr(ai + 1).strip_edges().to_int(), 0)
		if nmm != "":
			out.append({"name": nmm, "tick": tk})
	out.sort_custom(func(a, b): return int(a["tick"]) < int(b["tick"]))
	return out

func _cell_of(list: Array) -> String:
	var parts: PackedStringArray = []
	for e in list:
		parts.append("%s@%d" % [str(e["name"]), int(e["tick"])])
	return ";".join(parts)

## —— 【m185 作者令】运动轨=资源库资产（不再写 characters.csv）——
## 轨存 `motion_track/<角色名>.thx`（THX1 role=motion_track·段列表 序列化）——
## 素材库「角色运动」分类可见（motion 池+motion_track 池双扫）；杂兵/临时角色
## 同样可存（不再依赖 characters.csv 在册）。
const TRACK_POOL_REL := "gameAssetBase/chara/motion_track"

func _track_to_thx() -> String:
	var ls: Array = ["role=motion_track", "chara=" + chara_name, "version=1"]
	for e in entries:
		ls.append("seg=%s@%d" % [str(e["name"]), int(e["tick"])])
	return "\n".join(ls)

static func _parse_track_thx(txt: String) -> Dictionary:
	var out := {"chara": "", "segs": []}
	for ln in txt.split("\n", false):
		var t := ln.strip_edges()
		var eq := t.find("=")
		if eq <= 0:
			continue
		var k := t.substr(0, eq).strip_edges()
		var v := t.substr(eq + 1).strip_edges()
		if k == "chara":
			out["chara"] = v
		elif k == "seg":
			var at := v.find("@")
			if at > 0:
				out["segs"].append({"name": v.substr(0, at).strip_edges(), "tick": maxi(v.substr(at + 1).to_int(), 0)})
	return out

func _track_path(nm: String) -> String:
	var rp := ContentFS.rpath(TRACK_POOL_REL.path_join(nm + ".thx"))
	if rp != "" and FileAccess.file_exists(rp):
		return rp
	return ""

func _save_track() -> bool:
	## 【m185】保存到资源库（轨资产）——原 characters.csv 写回废弃（口径 45：
	## 不锁死文件层；轨常驻工作集——保存=落资源库一份供素材库/跨会话）
	if chara_name == "":
		if on_status.is_valid():
			on_status.call("⚠ 先在右坞检查器选定角色（运动轨为空）")
		return false
	var tname := _track_asset_name()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ContentFS.content_root().path_join(TRACK_POOL_REL)))
	if not ContentFS.write_text(TRACK_POOL_REL.path_join(tname + ".thx"), _track_to_thx()):
		if on_status.is_valid():
			on_status.call("⚠ 运动轨已入工作集但资源库写盘失败（content 不可写）——素材库暂不可见，预览不受影响")
		return false
	if on_status.is_valid():
		on_status.call("运动轨已保存到资源库：%s（轨名 %s·%d 段——素材库「角色运动」可见）" % [TRACK_POOL_REL.path_join(tname + ".thx"), tname, entries.size()])
	return true

## 【m189】轨资产名（独立分组——用户命名优先·缺省=角色名）
func _track_asset_name() -> String:
	if _tn_in != null and _tn_in.text.strip_edges() != "":
		return _tn_in.text.strip_edges()
	return chara_name

func _del_sel() -> void:
	if sel_idx < 0 or sel_idx >= entries.size():
		if on_status.is_valid():
			on_status.call("先点选轨上一个运动段")
		return
	var nm: String = str(entries[sel_idx]["name"])
	entries.remove_at(sel_idx)
	sel_idx = -1
	if _sel_lbl != null:
		_sel_lbl.text = "（未选中段）"
	for k in _fields:
		(_fields[k] as LineEdit).text = ""
	_save_track()
	if _track != null:
		_track.queue_redraw()
	if on_status.is_valid():
		on_status.call("已删运动段 %s（该时段回归「静止」）" % nm)

## —— 轨道绘制（单轨：段块+空缺静止块+刻度）——
func _track_w_frames() -> int:
	var mx := 600
	for e in entries:
		mx = maxi(mx, int(e["tick"]) + 300)
	return mx

func _draw_track() -> void:
	if _track == null:
		return
	var w: float = maxf(_track.size.x, _track_w_frames() * _ppf) ## 轨道向右无限（超出控件=横向滚动看）
	_track.set_deferred("custom_minimum_size", Vector2(w, 46)) ## 【m176 B4 M-05】横向滚动范围=内容宽（deferred 防绘制期改布局）
	_track.draw_rect(Rect2(Vector2.ZERO, Vector2(w, _track.size.y)), C_CANVAS)
	## 刻度（每 100 事件帧=10 秒）
	var f := 0
	while f * _ppf < w:
		var x := f * _ppf
		_track.draw_line(Vector2(x, 0), Vector2(x, _track.size.y), C_BORDER, 1.0)
		_track.draw_string(ThemeDB.fallback_font, Vector2(x + 2, 10), str(f), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, C_TEXT_DIM)
		f += 100
	var lane_y := 14.0
	var lane_h := _track.size.y - lane_y - 2.0
	## 空缺=静止（首段前——author 令"空缺被静止覆盖"；首段后=该运动持续到被替换）
	var first_t: int = int(entries[0]["tick"]) if not entries.is_empty() else 0
	if first_t > 0:
		var still := Rect2(0, lane_y, first_t * _ppf, lane_h)
		_track.draw_rect(still, C_STILL)
		_track.draw_string(ThemeDB.fallback_font, still.position + Vector2(4, lane_h - 5), "静止",
			HORIZONTAL_ALIGNMENT_LEFT, maxf(still.size.x - 6, 10), 9, C_TEXT_DIM)
	## 段块（tick 升序——[tick_i, tick_{i+1})；尾段到轨道尾=持续到被替换/离场）
	for i in entries.size():
		var e: Dictionary = entries[i]
		var x0 := int(e["tick"]) * _ppf
		var x1: float = (int(entries[i + 1]["tick"]) * _ppf) if i + 1 < entries.size() else w
		var rect := Rect2(x0, lane_y, maxf(x1 - x0, 12.0), lane_h)
		var sel := i == sel_idx
		_track.draw_rect(rect, C_SEG if not sel else C_SEG.lightened(0.2))
		_track.draw_rect(rect, C_ACCENT if sel else C_BORDER, false, 2.0 if sel else 1.0)
		_track.draw_string(ThemeDB.fallback_font, rect.position + Vector2(4, lane_h - 5), str(e["name"]),
			HORIZONTAL_ALIGNMENT_LEFT, maxf(rect.size.x - 6, 10), 9, C_SEG_TXT)
	if entries.is_empty():
		_track.draw_string(ThemeDB.fallback_font, Vector2(6, lane_y + lane_h - 5), "静止（整轨无运动——素材库「角色运动」拖入，或字段保存建档后挂轨）",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 9, C_TEXT_DIM)
	## 【m175 作者令】播放头（轨上点击=定位·▶ 预览随动）
	var phx := _pv_t * _ppf
	_track.draw_line(Vector2(phx, 0), Vector2(phx, _track.size.y), C_ACCENT, 1.5)
	_track.draw_colored_polygon(PackedVector2Array([Vector2(phx - 5, 0), Vector2(phx + 5, 0), Vector2(phx, 8)]), C_ACCENT)

func _track_hit(p: Vector2) -> int:
	for i in entries.size():
		var e: Dictionary = entries[i]
		var x0 := int(e["tick"]) * _ppf
		var x1: float = (int(entries[i + 1]["tick"]) * _ppf) if i + 1 < entries.size() else _track_w_frames() * _ppf
		if p.x >= x0 and p.x <= maxf(x1 - x0, 12.0) + x0 and p.y >= 14.0:
			return i
	return -1

func _track_input(event: InputEvent) -> void:
	## 【m188 作者令】右键=按住实时拖动播放头，放开右键落定（弹幕时间轴同款语义升级）
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		var mrb := event as InputEventMouseButton
		if mrb.pressed:
			_rt_drag = true
			_pv_t = _snap10(maxi(int(round(mrb.position.x / _ppf)), 0))
		else:
			_rt_drag = false
		_pv_seg_key = ""
		if on_playhead.is_valid():
			on_playhead.call(_pv_t, _pv_pos, _pv_alpha, _pv_playing)
		if _track != null:
			_track.queue_redraw()
		return
	## 右键按住拖动=播放头实时跟随
	if event is InputEventMouseMotion and _rt_drag:
		_pv_t = _snap10(maxi(int(round((event as InputEventMouseMotion).position.x / _ppf)), 0))
		_pv_seg_key = ""
		if on_playhead.is_valid():
			on_playhead.call(_pv_t, _pv_pos, _pv_alpha, _pv_playing)
		if _track != null:
			_track.queue_redraw()
		return
	## 【m187 作者令】Shift+滚轮=播放头滚读 ±10 帧（弹幕时间轴同款·几轮补齐）
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and (event as InputEventMouseButton).pressed and Input.is_key_pressed(KEY_SHIFT):
		_track.accept_event() ## 【m189 作者令】阻止父 ScrollContainer 的 shift+滚=横滚同发（播放头滚读优先独占）
		_pv_t = maxf(_pv_t + (10.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -10.0), 0.0)
		_pv_seg_key = ""
		if on_playhead.is_valid():
			on_playhead.call(_pv_t, _pv_pos, _pv_alpha, _pv_playing)
		if _track != null:
			_track.queue_redraw()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_tr_drag = _track_hit(mb.position)
			if _tr_drag >= 0:
				_tr_drag_off = mb.position.x - int(entries[_tr_drag]["tick"]) * _ppf
				_select_seg(_tr_drag)
			else:
				## 【m186 反转】运动预览态（默认）=轨点击定位看任一帧位置
				if not _pv_fp_mode:
					_pv_t = _snap10(maxi(int(round(mb.position.x / _ppf)), 0)) ## 【m175 作者令】播放定位
					_pv_seg_key = ""
					if on_playhead.is_valid():
						on_playhead.call(_pv_t, _pv_pos, _pv_alpha, _pv_playing)
		elif _tr_drag >= 0:
			_tr_drag = -1
			_save_track()
	elif event is InputEventMouseMotion and _tr_drag >= 0:
		var nt := _snap10(maxi(int(round(((event as InputEventMouseMotion).position.x - _tr_drag_off) / _ppf)), 0))
		if nt != int(entries[_tr_drag]["tick"]):
			var nm_drag: String = str(entries[_tr_drag]["name"]) ## 排序后按名找回拖动段索引
			entries[_tr_drag]["tick"] = nt
			entries.sort_custom(func(a, b): return int(a["tick"]) < int(b["tick"]))
			_tr_drag = 0
			for i in entries.size():
				if str(entries[i]["name"]) == nm_drag:
					_tr_drag = i
					break
			sel_idx = _tr_drag
			_track.queue_redraw()

func _snap10(t: int) -> int:
	return int(round(float(t) / 10.0)) * 10

func _select_seg(i: int) -> void:
	if _sel_lbl == null:
		sel_idx = i ## 裸实例（headless 探针）——只定索引不动 UI
		return
	sel_idx = i
	var nm: String = str(entries[i]["name"])
	var md: Variant = _load_motion(nm)
	_sel_lbl.text = "选中：%s（%s——字段即改即存）" % [nm, "已建档" if md != null else "未建档·保存时创建"]
	for k in _fields:
		(_fields[k] as LineEdit).text = str(md.get(k)) if md != null and k in md else ""
	_track.queue_redraw()

## —— 素材库拖入（kind=motion）=插入段（【m175 ⑦断点修复】_track.mouse_filter=PASS
## —— 落点查询透传到面板虚拟方法；此前挂在面板但被轨控件 STOP 截停=永远收不到）——
func _can_drop_data(_pos: Vector2, data: Variant) -> bool:
	if data is Dictionary and str((data as Dictionary).get("kind", "")) == "motion_track":
		return true ## 【m185】轨资产拖到轨=载入整轨
	return data is Dictionary and str((data as Dictionary).get("kind", "")) == "motion"

func _drop_data(pos: Vector2, data: Variant) -> void:
	## 【m185】轨资产（▤）拖到轨=载入该轨全部段（替换本角色轨——资源库套用）
	if str((data as Dictionary).get("kind", "")) == "motion_track":
		var tp := str((data as Dictionary).get("path", ""))
		if tp == "" or not FileAccess.file_exists(tp):
			if on_status.is_valid():
				on_status.call("⚠ 轨资产文件缺失：%s" % tp)
			return
		var td: Dictionary = _parse_track_thx(FileAccess.get_file_as_string(tp))
		if chara_name == "":
			chara_name = str(td.get("chara", ""))
		entries = (td["segs"] as Array).duplicate(true)
		entries.sort_custom(func(a, b): return int(a["tick"]) < int(b["tick"]))
		sel_idx = -1
		if _track != null:
			_track.queue_redraw()
		if on_status.is_valid():
			on_status.call("已载入运动轨资产：%s（角色 %s·%d 段——💾 保存到资源库落盘）" % [tp.get_file().get_basename(), chara_name, entries.size()])
		return
	var nm := str((data as Dictionary).get("name", ""))
	if nm == "" or chara_name == "":
		return
	var tk := _snap10(maxi(int(round(pos.x / _ppf)), 0))
	for e in entries:
		if str(e["name"]) == nm and int(e["tick"]) == tk:
			if on_status.is_valid():
				on_status.call("同 tick 已有该运动段（单轨去重）")
			return
	entries.append({"name": nm, "tick": tk})
	entries.sort_custom(func(a, b): return int(a["tick"]) < int(b["tick"]))
	sel_idx = entries.size() - 1
	for i in entries.size():
		if str(entries[i]["name"]) == nm and int(entries[i]["tick"]) == tk:
			sel_idx = i
	_save_track()
	_select_seg(sel_idx)
	_track.queue_redraw()
	if on_status.is_valid():
		on_status.call("已挂运动段 %s@%d（角色 %s——空缺时段=静止）" % [nm, tk, chara_name])

## —— 运动文件（【m174 作者实锤"没法正确保存"】IO 全走 ContentFS——此前
## globalize_path 相对路径在双环境不可靠；读序=content 项目池（ContentFS 铺底）
## →kit 数据池→thx_export；写=ContentFS 项目池（同名遮蔽 kit 池——m159 语义））——
const POOL_REL := "gameAssetBase/chara/motion"

func _motion_path(nm: String) -> String:
	var rp := ContentFS.rpath(POOL_REL.path_join(nm + ".thx"))
	if rp != "" and FileAccess.file_exists(rp):
		return rp
	var kp := THXKit.kpath("res://addons/thx_gamekit/data/chara/motion").path_join(nm + ".thx")
	if FileAccess.file_exists(kp):
		return kp
	var xp := THXKit.PROJECTS_DIR.path_join("thx_export").path_join(nm + ".thx") ## 【m179 E-07】user:// 固定目录（同编辑器 _thx_export_dir 语义）
	if FileAccess.file_exists(xp):
		return xp
	return ""

func _load_motion(nm: String) -> Variant:
	if _ws.has(nm): ## 【m178 B4b 口径45】内存工作集优先——未保存修改实时可见
		return _ws[nm]
	var rp := ContentFS.rpath(POOL_REL.path_join(nm + ".thx"))
	if rp != "" and FileAccess.file_exists(rp):
		var md = (load(THXKit.kpath("res://addons/thx_gamekit/core/flow/motion_data.gd")) as GDScript).parse_thx(FileAccess.get_file_as_string(rp))
		if md != null:
			return md
	var p := _motion_path(nm)
	if p == "" or not FileAccess.file_exists(p):
		return null
	return (load(THXKit.kpath("res://addons/thx_gamekit/core/flow/motion_data.gd")) as GDScript).parse_thx(FileAccess.get_file_as_string(p))

func _save_motion() -> void:
	if sel_idx < 0 or sel_idx >= entries.size():
		return
	var nm: String = str(entries[sel_idx]["name"])
	var md_cls: GDScript = load(THXKit.kpath("res://addons/thx_gamekit/core/flow/motion_data.gd"))
	var md: Variant = _load_motion(nm)
	if md == null:
		md = md_cls.new()
		md.name = nm
	for fd in FIELDS:
		md.set(fd[0], (_fields[fd[0]] as LineEdit).text.strip_edges())
	_ws[nm] = md ## 【m178 B4b 口径45】工作集即存——写盘失败也不丢（预览立即可见）
	if not ContentFS.write_text(POOL_REL.path_join(nm + ".thx"), md.to_thx()):
		if on_status.is_valid():
			on_status.call("⚠ 运动 %s 已入工作集但写盘失败（content 不可写）——素材库暂不可见，预览不受影响" % nm)
		return
	_sel_lbl.text = "选中：%s（已保存 %s.thx——素材库「角色运动」可见）" % [nm, nm]
	if on_status.is_valid():
		on_status.call("运动 %s 已保存至 %s（素材库「角色运动」刷新可见）" % [nm, POOL_REL])

## —— 【m175】运动预览（主画布播放——积分仍在面板·帧回调 on_playhead 桥 firemap）——
func _process(delta: float) -> void:
	if not _pv_playing or _pv_fp_mode:
		return
	_pv_t += delta * 60.0 ## 【m176 B4 M-01】按真实时间折算 60fps 帧（不随渲染帧率漂移——审计 C3）
	_pv_step()
	if _track != null:
		_track.queue_redraw() ## 轨上播放头随动
	if on_playhead.is_valid():
		on_playhead.call(_pv_t, _pv_pos, _pv_alpha, true)

## 【m188 作者令】空格=播放/暂停切换（▶ 同源——不重置坐标·续播/暂停）
func _pv_toggle_play() -> void:
	if _pv_fp_mode: ## 火力点编辑态先切回运动预览
		_pv_btn.button_pressed = false
		_pv_set_enabled(false)
	_pv_playing = not _pv_playing
	if on_playhead.is_valid():
		on_playhead.call(_pv_t, _pv_pos, _pv_alpha, _pv_playing)
	if _track != null:
		_track.queue_redraw()

## 【m188 作者令】Enter=停止/从头（停播+播放头与坐标归起始点）
func _pv_stop_rewind() -> void:
	_pv_playing = false
	_pv_t = 0.0
	_pv_seg_key = ""
	_pv_pos = Vector2(200, 200)
	_pv_alpha = 1.0
	if on_playhead.is_valid():
		on_playhead.call(_pv_t, _pv_pos, _pv_alpha, false)
	if _track != null:
		_track.queue_redraw()

## 【m187 作者令】▶=从 0 播放（覆盖角色坐标为起始点——不保留上次末位/拖点位）
func _pv_play_from_start() -> void:
	if _pv_fp_mode: ## 火力点编辑态先切回运动预览
		_pv_btn.button_pressed = false
		_pv_set_enabled(false)
	_pv_t = 0.0
	_pv_seg_key = ""
	_pv_pos = Vector2(200, 200) ## 起始点（begin 绝对段=切换时重锚·空=继承此位）
	_pv_alpha = 1.0
	_pv_playing = true
	if on_playhead.is_valid():
		on_playhead.call(_pv_t, _pv_pos, _pv_alpha, true)
	if _track != null:
		_track.queue_redraw()

func _pv_set_enabled(on: bool) -> void:
	## 【m186 作者令·反转】默认不勾=运动预览（剪影常显）；勾选=火力点预览（模特恢复·剪影隐藏）
	_pv_fp_mode = on
	if on:
		_pv_playing = false ## 火力点编辑态不推进播放
	if on_fp_mode.is_valid():
		on_fp_mode.call(on)
	if on_playhead.is_valid():
		on_playhead.call(_pv_t, Vector2.INF if on else _pv_pos, _pv_alpha, _pv_playing and not on)
	if _track != null:
		_track.queue_redraw()

## 【m186 作者令】拖动预览剪影=摆运动起点（begin 留空段继承此位——继承起点调试）
func _pv_drag_to(field_pos: Vector2) -> void:
	if _pv_fp_mode:
		return
	_pv_pos = field_pos
	_pv_seg_key = "" ## 下帧重积分（从新位起步）
	if on_playhead.is_valid():
		on_playhead.call(_pv_t, _pv_pos, _pv_alpha, _pv_playing)

func _pv_num(s2: String, t_f: float, dflt: float) -> float:
	## 弹幕参数与运算（数值直读/表达式 t=段内帧）
	var ss := s2.strip_edges()
	if ss == "":
		return dflt
	if ss.is_valid_float():
		return ss.to_float()
	var ex := DanmakuExpr.new()
	if ex.compile(ss, PackedStringArray(["t"])):
		return ex.execute_dict({"t": t_f}, dflt)
	return dflt

func _pv_step() -> void:
	var seg_i := -1
	for i in entries.size():
		if float(entries[i]["tick"]) <= _pv_t:
			seg_i = i
	if seg_i < 0:
		_pv_pos = Vector2(200, 200) ## 静止段（轨首空缺=原地）
		_pv_alpha = 1.0
		return
	var e: Dictionary = entries[seg_i]
	var key := str(e["name"]) + "@" + str(e["tick"])
	if key != _pv_seg_key:
		_pv_seg_key = key
		_pv_md = _load_motion(str(e["name"])) ## 【m178 B4b】段切换才读（工作集优先）
		if _pv_md != null:
			## 【m180 B6 M-09】begin_x/y 两轴独立（只填一轴=该轴重锚·另一轴继承上段终点——
			## 此前要求同时非空=只填一个被整组忽略）
			var bx := str(_pv_md.get("begin_x")).strip_edges()
			var by := str(_pv_md.get("begin_y")).strip_edges()
			if bx != "":
				_pv_pos.x = _pv_num(bx, 0.0, _pv_pos.x)
			if by != "":
				_pv_pos.y = _pv_num(by, 0.0, _pv_pos.y)
	var md: Variant = _pv_md
	var vx := 0.0
	var vy := 0.0
	var spd := 1.0
	if md != null:
		var seg_f := _pv_t - float(e["tick"])
		vx = _pv_num(str(md.get("x")), seg_f, 0.0)
		vy = _pv_num(str(md.get("y")), seg_f, 0.0)
		spd = _pv_num(str(md.get("speed")), seg_f, 1.0)
		var ap := str(md.get("appear")).strip_edges()
		if ap != "" and ap.is_valid_float() and ap.to_float() > 0.0:
			_pv_alpha = clampf(seg_f / ap.to_float(), 0.0, 1.0) ## appear=渐显帧数（单位=帧）
		else:
			_pv_alpha = 1.0
		## 【m176 B4 M-04】vanish=段尾渐隐帧数（下一 tick 前线性淡出——上动作渐隐）
		var vh := str(md.get("vanish")).strip_edges()
		var next_t: float = float(entries[seg_i + 1]["tick"]) if seg_i + 1 < entries.size() else -1.0
		if vh != "" and vh.is_valid_float() and vh.to_float() > 0.0 and next_t > 0.0:
			var remain: float = next_t - _pv_t
			if remain < vh.to_float():
				_pv_alpha *= clampf(remain / vh.to_float(), 0.0, 1.0)
	_pv_pos += Vector2(vx, vy) * spd
	## 【m176 B4 M-03】不 clamp（出屏/场外可见——与宿主 _ch_char_drive 边界一致）
	var end_f: float = (float(entries[entries.size() - 1]["tick"]) + float(TAIL_DEMO_FRAMES)) if not entries.is_empty() else 600.0
	if _pv_t >= end_f:
		_pv_t = 0.0
		_pv_seg_key = ""
		_pv_pos = Vector2(200, 200)

## —— 【m178 B4b D-06/C10】轨→关键帧积分（⤓落地本章 moves 的数据面）——
## 运动段=速度语义（x/y px/帧·speed 乘·t=段内帧）→ 逐帧积分（步长 1 帧=内核
## phy 同拍——恒速段关键帧链逐位复现原运动）；段界=关键帧（作者令"运动在剪辑中
## 相当于关键帧"）；begin_x/y=绝对起点（空=继承上一段终点——首段继承出场锚点）。
## 末段开尾=积分至轨尾（末 tick+300·同预览 end_f 语义）落尾关键帧。
## 返回 [{tick, pos}]——tick=章节局部帧·pos=场地px。
func integrate_track(anchor: Vector2) -> Array:
	var pos := anchor
	var out: Array = []
	for i in entries.size():
		var e: Dictionary = entries[i]
		var t0 := int(e["tick"])
		var t1: int = int(entries[i + 1]["tick"]) if i + 1 < entries.size() else t0 + TAIL_DEMO_FRAMES
		var md: Variant = _load_motion(str(e["name"]))
		if md != null:
			## 【m180 B6 M-09】begin_x/y 两轴独立重锚（同 _pv_step）
			var bx := str(md.get("begin_x")).strip_edges()
			var by := str(md.get("begin_y")).strip_edges()
			if bx != "":
				pos.x = _pv_num(bx, 0.0, pos.x)
			if by != "":
				pos.y = _pv_num(by, 0.0, pos.y)
		if out.is_empty() or int((out[out.size() - 1] as Dictionary)["tick"]) != t0:
			out.append({"tick": t0, "pos": pos}) ## 段界关键帧（同 tick 去重）
		var dur := mini(t1 - t0, 3600) ## 开尾段封顶（轨无终止符语义——防失控积分）
		for f in dur:
			var seg_f := float(f)
			var vx := 0.0
			var vy := 0.0
			var spd := 1.0
			if md != null:
				vx = _pv_num(str(md.get("x")), seg_f, 0.0)
				vy = _pv_num(str(md.get("y")), seg_f, 0.0)
				spd = _pv_num(str(md.get("speed")), seg_f, 1.0)
			pos += Vector2(vx, vy) * spd
		if i + 1 == entries.size() and dur > 0:
			out.append({"tick": t1, "pos": pos}) ## 尾关键帧（末段速度以关键帧链近似）
	return out
