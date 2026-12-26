extends Control
## =============================================================
## danmaku_editor —— 第①期重构（对齐作者批复的编辑器设计案）
## 【布局（批复）】
##   顶栏：文件(新建/打开/导入材质/导出.thx/导出为官方数据(仅工程环境)/返回游戏标题)
##         编辑(撤销/重做/项目信息/查找)　帮助(游戏信息/文档链接)
##   左栏：事件列表（增/删/复制）
##   主区：标签页——①通用参数 ②弹幕表达（按 tag 互斥只显示核心参数）
##          ③使用者（该事件被哪些角色/火力槽引用）
##   底栏：状态栏（编译错误/操作反馈）+ 试炼场预览按钮
## 【功能】
##   运算/参数引入工具浮窗：全角注释插入（log(“底数”,“真数”)）+搜索+置顶
##   # 字符拦截（Godot 注释符会损毁文件）
##   可行性检查：全部表达式编译 → 状态栏报告
##   工程环境检测：res://gameAssetBase 可写时才显示“导出为官方数据”
## =============================================================

## 表单字段模式：[属性名, 标签, 控件类型, 选项?]
const SCHEMA_COMMON := [
	["event_name", "事件名(弹幕命名)", "str"],
	## 【批复 2026-10-03】归属角色/槽位由角色页"角色弹幕"绑定框管理，
	## 事件表单不再出现归属选栏（避免两处编辑打架）
	## 【批复 20261019】弹幕事件不设火力点参数——各类火力点自由分配弹幕，
	## 槽位完全由角色页绑定决定，事件侧空位即歧义，故彻底移除
	["timeline_frame", "时间轴帧(-1=火控循环)", "int"],
	["texture", "材质名", "opt_tex"],
	## 【0.0.9·③ 偏心中心+特殊判定盒】
	["spin_x", "旋转-运动中心X(像素,默认0)", "num"],
	["spin_y", "旋转-运动中心Y(像素,默认0)", "num"],
	["hitbox", "判定盒图(黑白PNG·特殊判定盒用)", "opt_tex"],
	## 【m155 A3②】color_adv 移色板"事件颜色"节（直接在色板处配置 AB 面颜色=A5 归位）
	["dmg", "伤害(整式)", "num_expr"],
	## 【N/I/S 残余清除 20261112（作者）】裸本体不可再选取伤害模式——
	## 结算=N/I/S 属自走棋插件（BattleEntity.take_hit），编辑器不再提供选取入口；
	## dmg_mode 数据列保留（CSV 往返无损：to_csv_row 固定写加载值），宿主侧可用
	["dmg_allow_moderate", "允许伤害调整", "check"],
	["repeat_time", "重复时间(整式,帧,副本间隔)", "num_expr"],
	["repeat_freq", "重复频率(整式,补发次数,0=禁用)", "num_expr"],
	## 【m84 方案C（作者裁定 20261117）】超阈值打压豁免——战场弹数过阈值时
	## 高重复类弹幕出生即"存活/重复减半"（运行时护栏）；勾选=该弹幕不参与
	["suppress_exempt", "超阈值打压豁免(到弹幕阈值不减半)", "check"],
	## 【m88 特殊弹设四钩（0.0.9 计划书）】发射时/死亡时/被弹冷却
	["nearclear", "就近消弹(整式,发射时半径px,0=关)", "num_expr"],
	["death_evs", "亡计弹幕(事件名;分隔——本弹死亡时原位释放)", "str"],
	["spawn_conv", "反弹弹设(事件名,半径——发射时就近转化敌对弹)", "str"],
	["is_cannon", "选取：火炮(勾选)/无人机(不勾)", "check"],
	## ——通用弹幕旋转重复参数（弹幕编辑器-新 20261015；类型批复 20261019）——
	## range/offset=浮点式；div/rate=整式（浮点结果向下取整）；pingpong=式/命题
	["rotate_range", "旋转散布范围(浮点式,弧度,≥π=全圆)", "expr"],
	["rotate_div", "旋转等分(整式,0=不旋转重复)", "expr"],
	["rotate_rate", "旋转重复次数(整式,0=按等分一次)", "expr"],
	["rotate_offset", "旋转偏差(浮点式,弧度)", "expr"],
	["rotate_sequence", "旋转时序(cw/ccw/mid_sync/mid_left/mid_right)", "opt",
		["cw", "ccw", "mid_sync", "mid_left", "mid_right"]],
	["rotate_pingpong", "旋转回弹基数(式/命题,0=不回弹)", "expr"],
	["rotate_delay", "旋转重复延时(整式,帧,0=同帧)", "num_expr"],
	["range_frames", "航程/存活时间(整式,帧)", "num_expr"],
	["is_abs_coord", "坐标定值(绝对坐标)", "check"],
	["x_offset", "x偏差(整式,遮罩起点)", "num_expr"],
	["y_offset", "y偏差(整式,遮罩起点)", "num_expr"],
	["rate", "概率rate(空=无门)", "gate"],
	["pattern", "规律pattern(空=无门)", "gate"],
	["danmaku_size_muti", "规格参数(式/命题)", "num_expr"],
	["is_phy", "物弹(友伤)", "check"],
	["oob_mode", "出界处理", "opt", ["出界销毁", "出界后反射", "出界不处理"]],
	["alpha", "不透明度表达式(256=全)", "expr"],
	["pass_cond", "隐藏条件(命题)", "expr"],
]
## 弹幕表达（按 tag 互斥；tag 在通用区切换，此处只显示对应核心参数）
const SCHEMA_BY_TAG := {
	"IsDanmakuRegular": [
		["speed", "速度(像素/帧)", "expr", "", "danmaku"],
		["x", "x权重(方向向量)", "expr", "", "danmaku"],
		["y", "y权重(方向向量)", "expr", "", "danmaku"],
	],
	"IsDanmakuPhysical": [
		["speed", "速度乘数(常数)", "expr", "", "danmaku"],
		["x", "x速度表达式", "expr", "", "danmaku"],
		["y", "y速度表达式", "expr", "", "danmaku"],
	],
	"IsDanmakuFuncted": [
		["speed", "函数运行速度(x行进)", "expr", "", "danmaku"],
		["x", "坐标系x轴向x", "expr", "", "danmaku"],
		["y", "坐标系x轴向y", "expr", "", "danmaku"],
		["func_expr", "函数表达式(垂直偏移)", "expr", "", "danmaku"],
	],
	"IsDanmakuLaser": [
		["x", "x坐标表达式 n()遍历", "expr", "", "laser"],
		["y", "y坐标表达式 n()遍历", "expr", "", "laser"],
		["laser_n_step", "n()采样频率(像素)", "int"],
		["alarm", "预警时长(帧)", "int"],
		["alarm_shader_alpha", "预警期不透明度比值(可表达式)", "laser_param", "", "laser"],
		["laser_render_scale", "渲染规模(可表达式)", "laser_param", "", "laser"],
	],
	"Nodes": [
		["speed", "初速度", "expr", "", "danmaku"],
		["targe", "目标", "opt", ["", "enemy", "self"]],
		["targe_offsetx", "目标x偏移", "float"],
		["targe_offsety", "目标y偏移", "float"],
		["acc", "追踪加速度", "float"],
		["turn_arg", "最大转向角(弧度/帧)", "float"],
		["speed_max", "速度上限(0=无限)", "float"],
		["lost_max", "远失锁(0=永不)", "float"],
		["lost_min", "近失锁(0=永不)", "float"],
		["lost_if", "锁定条件(命题)", "expr"],
		## 【节点类扩充 20261020】对撞/激活/继承（新列）+ 旧列兼容
		["clash_s", "对撞(命题,真=参与DDM可被摧毁)", "expr"],
		["active_s", "激活(命题,接触即触发释放)", "expr"],
		["clash_ddm_s", "对撞弹幕图数列(占位)", "str"],
		["inherit_when_s", "引爆条件(命题)", "expr"],
		["inherit_s", "引爆事件列表(逗号分隔)", "str"],
		["release_when_s", "释放条件(命题,上升沿)", "expr"],
		["release", "释放事件列表(逗号分隔)", "str"],
		["can_destroy", "可摧毁(旧clash别名)", "check"],
	],
	"NodesB": [
		## 【新节点类 20261020】标准物理节点（弹幕推弹幕）
		["speed", "速度乘数(式)", "expr", "", "danmaku"],
		["x", "x速度表达式", "expr", "", "danmaku"],
		["y", "y速度表达式", "expr", "", "danmaku"],
		["func_expr", "函数表达式(填后转轨道式)", "expr", "", "danmaku"],
		["clash_s", "对撞(命题,真=互推+可被摧毁)", "expr"],
		["active_s", "激活(命题,接触即触发释放)", "expr"],
		["clash_ddm_s", "对撞弹幕图数列(占位)", "str"],
		["inherit_when_s", "引爆条件(命题)", "expr"],
		["inherit_s", "引爆事件列表(逗号分隔)", "str"],
		["release_when_s", "释放条件(命题,上升沿)", "expr"],
		["release", "释放事件列表(逗号分隔)", "str"],
	],
}
## HSL 颜色区
const SCHEMA_COLOR := [
	## 【量纲迁移 20261019】hue=-256~256（相对 color 的偏移）、saturation=0~256
	["hue", "色相(-256~256,相对color偏移)", "expr_num"],
	["saturation", "饱和度(0~256浮点,式)", "expr_num"],
]

## 运算引入工具目录（全角注释；插入格式：运算(“注释”,“注释”)）
## 【批复 2026-10-02：提供所有所属功能支持的运算】文档运算 + Godot 原生常用
## 域标签：danmaku=弹幕通用 / laser=瞬时类 / poi=火力点排布 / formation=杂兵排布 / all

var events: Array[DanmakuEventData] = []
var selected_idx := -1
var _widgets: Dictionary = {}
var _list: ItemList
var _tabs: TabContainer
var _assets: ItemList
var _asset_users: ItemList ## 材质引用反查列表（批复#6）
var _asset_cap: Label = null ## 素材库空态反馈标签（m138）
var _tool_pinned: Dictionary = {} ## 工具条目置顶（批复#9：name/sig -> true）
var _pages: Dictionary = {}
var _shell_v2 = null ## v2 五区壳实例（m130——load 自定位免类缓存）
var _shell_cls_v2: GDScript = null
var _ws_current := "chara"
## 【m131 角色工作区】顶栏切换按钮+中央火力点图+右坞四标签检查器
var _top_switch_chara: Button = null
var _switch_popup: PopupPanel = null
var _chara_current := "" ## 角色选择状态（火图/检查器/顶栏联动）
var _firemap = null ## 火力点图 canvas 实例
var _motion_panel = null ## 【m172】角色运动（运动树）面板实例——位置页右竖框
var _inspector_pick: OptionButton = null
var _ins_ratio_warn: PanelContainer = null
var _ws_dock_cache := {} ## workspace -> {right, bottom}（惰性建一次）
## 【m132 板03 弹幕工作区】中央预览+底坞参数对换+右坞色板
var _dm_preview_holder: ScrollContainer = null
var _dm_preview_wrap: VBoxContainer = null
var _palette: Array = [] ## 色板（"rrggbb" hex 列表——user://thx_gamekit/palette.json）
var _palette_grid: GridContainer = null
var _palette_color_box: VBoxContainer = null ## 【m155 A3②】色板内嵌颜色表单容器

func _palette_color_refresh() -> void:
	## 事件颜色（AB 面）表单——随选中事件重挂（color_adv+hue/saturation）
	if _palette_color_box == null:
		return
	for c in _palette_color_box.get_children():
		_palette_color_box.remove_child(c)
	if selected_idx < 0 or selected_idx >= events.size():
		var l := Label.new()
		l.text = "（选中一个弹幕事件后在此配置 AB 面颜色）"
		l.add_theme_font_size_override("font_size", 11)
		_palette_color_box.add_child(l)
		return
	_palette_color_box.add_child(_make_form_page("事件颜色",
		[["color_adv", "颜色(#hex)·高级RGB", "color_adv"]] + SCHEMA_COLOR, events[selected_idx]))
var _palette_sel := -1
var _palette_edit_idx := -1 ## -1=新建
var _palette_popup: PopupPanel = null
var _status: Label
var _file_dialog: FileDialog
var _pending_action := ""
var _quit_after_save := false ## 【退出保存流 20261114】对话框保存完成后才结束编辑器进程
var _pending_exit_mode := "" ## 同上：退出模式暂存（close/title/quit）
var _exit_panel: PanelContainer = null ## 自绘退出确认面板（20261112 换 ConfirmationDialog）
var _project_path := "" ## 当前 .thxp 工程路径（保存/退出存取用；空=未保存过）
## 【③-B 顶栏标签页 20261112】编辑器/设置/探针 三页（设置/探针懒建）
var _page_holder: VBoxContainer = null
var _top_pages: Dictionary = {} ## key->Control（editor=body；settings/probe 懒建）
var _expr_insert_target: LineEdit = null
var _slash_last := 0 ## 【m158 A10】双击"/"计时
var _help_panel: PanelContainer = null
var _tool_build: Dictionary = {} ## 工具浮窗当前组装（lambda 捕获共享）
var _tool_widgets: Array = [] ## 工具浮窗参数控件
var _tool_popup: PopupPanel = null

## =============================================================
## 事件数组唯一赋值入口：编辑器工作集与 GameGlobals.editor_events 恒为同一实例
## 【严重bug修复 20261019】旧版只有"试炼场预览"才同步——绑定弹幕后不经预览按钮
## 走自定义对战时 editor_events 为空，火力点读不到绑定（出不了弹）
## =============================================================
func _set_events(arr: Array[DanmakuEventData]) -> void:
	events = arr
	GameGlobals.editor_events = arr
	GameGlobals.sync_official_events(events, _deleted_names) ## 变更即落盘（合并-排除删除项）

var _deleted_names: PackedStringArray = [] ## 本会话真删除的事件名（同步时排除）
const RECENT_PATH := "user://thx_gamekit/recent.txt" ## 【继续按钮】最近工程（标题正中读取）

func _recent_write(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(RECENT_PATH.get_base_dir())
	var f := FileAccess.open(RECENT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(path)
		f.close()

## =============================================================
## 杂兵页（批复 20261020）：privates.csv 元数据编辑 + shoot_evs 弹幕分配
## （杂兵无火力点——弹幕从自身发射，ShootCd=自身发射冷却，单位 0.1秒）
## =============================================================
func _build_privates_page() -> Control:
	var box := VBoxContainer.new()
	var top := HBoxContainer.new()
	box.add_child(top)
	var pick := OptionButton.new()
	pick.custom_minimum_size = Vector2(220, 0)
	## 【0.0.9·新建杂兵（作者 20261111）】弹窗输入键名 → 以默认值建档
	var newpname := LineEdit.new()
	newpname.placeholder_text = "新杂兵键名"
	newpname.custom_minimum_size = Vector2(180, 0)
	top.add_child(newpname)
	var newpb := Button.new()
	newpb.text = "新建杂兵"
	newpb.pressed.connect(func():
		var nm: String = newpname.text.strip_edges()
		if nm == "":
			_set_status("新建杂兵：请先输入键名")
			return
		if CharaDB.get_private_by_name(nm) != null and not CharaDB.get_private_by_name(nm).is_empty():
			_set_status("新建失败：%s 已存在" % nm)
			return
		if CharaDB.new_private(nm):
			_set_status("已新建杂兵 %s" % nm)
			pick.add_item(nm)
			pick.set_item_metadata(pick.item_count - 1, nm)
			pick.select(pick.item_count - 1)
			pick.item_selected.emit(pick.item_count - 1)
		else:
			_set_status("新建失败：写盘错误"))
	top.add_child(newpb)
	for prow in CharaDB.load_privates():
		pick.add_item("%s　%s" % [prow.get("Name", "?"), prow.get("NameZH", "")])
		pick.set_item_metadata(pick.item_count - 1, String(prow.get("Name", "")))
	top.add_child(pick)
	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(detail)
	var render := func():
		for c in detail.get_children():
			c.queue_free()
		var cname: String = pick.get_item_metadata(pick.selected) if pick.selected >= 0 else ""
		var prow: Dictionary = CharaDB.get_private_by_name(cname)
		if prow.is_empty():
			return
		var edit_row: Dictionary = {}
		for k in prow:
			edit_row[k] = str(prow[k])
		var meta := Label.new()
		meta.text = "【杂兵元数据】 %s" % cname
		detail.add_child(meta)
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 12)
		detail.add_child(grid)
		for k in ["Normal", "Determine", "Defend", "ShootCd", "NameZH", "NameJP", "NameEN"]:
			var lb := Label.new()
			lb.text = k
			grid.add_child(lb)
			var e := LineEdit.new()
			e.text = str(edit_row.get(k, ""))
			e.text_changed.connect(func(t): edit_row[k] = t.replace("#", ""))
			grid.add_child(e)
		var dl := Label.new()
		dl.text = "【杂兵弹幕（自身发射；ShootCd 冷却；保存杂兵数据后生效）】"
		detail.add_child(dl)
		var col := "shoot_evs"
		var evs_list: PackedStringArray = String(edit_row.get(col, "")).split(";", false)
		var sl := Label.new()
		sl.text = "  发射列表（%d 项）" % evs_list.size()
		detail.add_child(sl)
		for ev_name in evs_list:
			var nm0 := ev_name.strip_edges()
			if nm0 == "":
				continue
			var row2 := HBoxContainer.new()
			detail.add_child(row2)
			var nm := Label.new()
			nm.text = "    ▸ " + nm0
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row2.add_child(nm)
			var rm := Button.new()
			rm.text = "移除"
			rm.pressed.connect(func():
				var cur: PackedStringArray = String(edit_row.get(col, "")).split(";", false)
				cur.erase(nm0)
				edit_row[col] = ";".join(cur)
				if CharaDB.save_private_row(cname, edit_row):
					_set_status("已移除并写入 privates.csv")
				_priv_render.call())
			row2.add_child(rm)
		var add := HBoxContainer.new()
		detail.add_child(add)
		var ev_o := OptionButton.new()
		for ev in events:
			ev_o.add_item(ev.event_name)
			ev_o.set_item_metadata(ev_o.item_count - 1, ev.event_name)
		if ev_o.item_count > 0:
			ev_o.select(0)
		add.add_child(ev_o)
		var addb := Button.new()
		addb.text = "挂载到自身发射"
		addb.pressed.connect(func():
			if ev_o.selected >= 0:
				var nm2: String = str(ev_o.get_item_metadata(ev_o.selected))
				var cur2: PackedStringArray = String(edit_row.get(col, "")).split(";", false)
				if nm2 != "" and not cur2.has(nm2):
					cur2.append(nm2)
					edit_row[col] = ";".join(cur2)
					if CharaDB.save_private_row(cname, edit_row):
						_set_status("已挂载 %s 并写入 privates.csv" % nm2)
					_priv_render.call())
		add.add_child(addb)
		var saverow := HBoxContainer.new()
		detail.add_child(saverow)
		var save := Button.new()
		save.text = "保存杂兵数据到 privates.csv"
		save.pressed.connect(func():
			if CharaDB.save_private_row(cname, edit_row):
				_set_status("已写回 %s（privates.csv）" % cname)
			else:
				_set_status("写回失败：%s" % cname))
		saverow.add_child(save)
	pick.item_selected.connect(func(_i): _priv_render.call())
	_priv_render = render ## lambda 无法自引用（同角色页方案）
	if pick.item_count > 0:
		pick.select(0)
		_priv_render.call()
	return box

func _notification(what: int) -> void:
	## 【OS 窗口 X 按钮 20261113】独立进程关窗=走退出提问（不静默丢改动）
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _in_window_mode():
		_confirm_exit("close")
		return
	if what == NOTIFICATION_EXIT_TREE and not events.is_empty():
		## 【裸本体防污染 20261112】兜底落盘=官方表写回，仅工程环境执行——
		## 裸本体写内核 data/ 会把工作集混进内核官方库（作者克隆仓库即被污染）；
		## 裸本体工作集经 THXKit.editor_events 内存保留（试炼场往返不丢）
		if _is_project_env():
			GameGlobals.sync_official_events(events) ## 退出编辑器兜底落盘

## 【键位 20261114（作者指定）】Ctrl+S=保存 / Ctrl+Shift+S=另存——用 _input 前置：
## LineEdit 焦点内也响应（_unhandled_key 会被文本框吞掉），标记 handled 防 S 落入文本框
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_S and (event.ctrl_pressed or event.command_pressed):
		get_viewport().set_input_as_handled()
		_save_flow(event.shift_pressed)
	## 【m158 A10】双击"/"=呼出指引窗（当前工作区说明+常用键位；输入态豁免——作者令）
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SLASH:
		var fo9: Control = get_viewport().gui_get_focus_owner()
		if not (fo9 is LineEdit or fo9 is TextEdit):
			var now9 := Time.get_ticks_msec()
			if now9 - _slash_last < 400:
				_slash_last = 0
				get_viewport().set_input_as_handled()
				_open_help_panel()
			else:
				_slash_last = now9
	## 【m154 A2 作者模型】空格=从锚点播放/暂停（剪辑/关卡 ws；输入态让路——双击"/"同款豁免）
	## 【m188 作者令】角色工作区（位置页预览）空格=运动预览播放/暂停；Enter=停止/从头（剪辑+运动同步）
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		var fo: Control = get_viewport().gui_get_focus_owner()
		if not (fo is LineEdit or fo is TextEdit):
			if _ws_current == "clip" or _ws_current == "chapter":
				get_viewport().set_input_as_handled()
				_tl_toggle_play()
			elif _ws_current == "chara" and _motion_panel != null:
				get_viewport().set_input_as_handled()
				_motion_panel._pv_toggle_play()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ENTER:
		var fo2: Control = get_viewport().gui_get_focus_owner()
		if not (fo2 is LineEdit or fo2 is TextEdit):
			if _ws_current == "clip" or _ws_current == "chapter":
				get_viewport().set_input_as_handled()
				_tl_stop_rewind() ## 停止/从头（⏹ 同款——锚点与播放头归零）
			elif _ws_current == "chara" and _motion_panel != null:
				get_viewport().set_input_as_handled()
				_motion_panel._pv_stop_rewind()
	## 【m194 作者流程定稿】双击 Esc=退出章节剪辑/预览返回关卡剪辑（输入态豁免）
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		var fo3: Control = get_viewport().gui_get_focus_owner()
		if fo3 == null or not (fo3 is LineEdit or fo3 is TextEdit):
			var now3 := Time.get_ticks_msec()
			if now3 - _esc_last < 400:
				_esc_last = 0
				if _clip_mode != "chain" and (_ws_current == "clip"):
					get_viewport().set_input_as_handled()
					_clip_exit_to_chain()
			else:
				_esc_last = now3

var _esc_last := 0 ## 【m194】双 Esc 节拍

## 【m188】剪辑页停止/从头（Enter 与 ⏹ 同款语义）
func _tl_stop_rewind() -> void:
	if _tl_canvas == null:
		return
	_tl_canvas.set_anchor_frame(0)
	_tl_canvas.set_playhead(0)
	_tl_canvas.head_visible = false ## 【m199】播放头=纯播放指示器（停止即移除——同 ⏹）
	_set_status("已停止（锚点与播放头归零——Enter）")

func _ready() -> void:
	## 【m137 遮挡硬底】窗口模式最小尺寸（分割条被动适配的下限保护）
	if _in_window_mode() and get_window() != null:
		get_window().min_size = Vector2i(1024, 600)
		if get_window() == get_tree().root and not get_window().size_changed.is_connected(_win_prefs_schedule_save):
			## 【m200 作者裁定】记住上次窗口：窗口尺寸变化（含最大化/还原）=延迟落盘。
			## 用 Window.size_changed 信号——NOTIFICATION_WM_SIZE_CHANGED 在 4.7.2 不派发给
			## 根窗口的普通子节点（探针实测收到的通知数=0）
			get_window().size_changed.connect(_win_prefs_schedule_save)
		_apply_window_prefs() ## 【m200 作者裁定】启动最大化/记住上次窗口（默认均关）
	_build_ui()
	if GameGlobals.editor_events.is_empty():
		_load_official_csv()
	else:
		_set_events(GameGlobals.editor_events)
	_refresh_list()
	if not events.is_empty():
		_select(0)
	## 【m83 探针启动符（作者 20261117：手动/批处理/启动符按需启动——工程师
	## 带工具箱去检修，而不是背一房子工具）】用户参数含 probe=编辑器直接
	## 展开探针页（探针页本身懒建+手动刷新，无自动加载）
	for uarg in OS.get_cmdline_user_args():
		if uarg.strip_edges() == "probe":
			_show_top_page("probe")
			break
	## 【独立进程启动参数 20261114】标题"继续"=独立编辑器进程+工程路径随 -- 传递：
	## 命令行带 .thxp/.thx/.thxe 时启动即自动载入（等价"打开"菜单，含工程路径记忆）
	for uarg in OS.get_cmdline_user_args():
		if uarg.get_extension() in ["thxp", "thx", "thxe"] and FileAccess.file_exists(uarg):
			_load_package(uarg)
			if uarg.ends_with(".thxp"):
				_project_path = uarg
			_recent_write(uarg)
			break

## =============================================================
## UI 构建：顶栏 / 左侧主页面签+素材栏 / 主区 / 底栏
## 【布局对齐 scheme/图片示意（作者批复 2026-10-02）】
##   左侧竖排主页面签：角色 / 弹幕（时间轴页已退役归章节——m119 作者令）；其下为素材栏（媒体库式）
##   弹幕页 = 事件列表 + 三标签（通用参数[含颜色HSL]/弹幕表达/使用者）
##   角色页 = 元数据/表现/性格/角色弹幕 四节（BoardBasic）
##   弹幕显示浮窗：[Z] 或按钮唤出，2x 缩放，全屏=窗口最大化（BoardBasic/2）
##   表达式输入框旁挂"参/运"小按钮（BoardBasic2：变量用按钮点选代替键盘输入）
## =============================================================
func _build_ui() -> void:
	## 【布局 20261003b·三段锚定】顶栏锚顶 / 中段填满 / 底栏锚底——
	## 任意窗口尺寸下底栏按钮都可见可点（作者批复：下方按钮锚定底部）。
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var menubar := _build_menubar()
	menubar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	add_child(menubar)
	## 【m133 菜单化（作者：场景/设置/探针收进顶栏菜单，不喧宾夺主）】页签全撤——
	## "视图"菜单承载（radio 勾选态=当前页指示）
	## 【m199 作者令】顶栏「角色: —▾／弹幕 ▾」行撤销——"不能让它专门占据一行顶栏
	## 的空间"：角色/弹幕切换钮迁角色工作区·位置页右坞（_build_chara_dock_pos）；
	## 版本号=菜单行右端小字（不占行）；几何取证：该行 34px=非最大化窗 648 的 5%
	var ver := Label.new()
	ver.text = "v0.2.0"
	ver.add_theme_color_override("font_color", Color("9a9aa5"))
	ver.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	ver.offset_left = -76.0
	ver.offset_right = -10.0
	ver.offset_top = 0.0
	ver.offset_bottom = menubar.get_combined_minimum_size().y
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ver.mouse_filter = Control.MOUSE_FILTER_IGNORE ## 菜单点击不被版本号遮挡
	add_child(ver)
	_page_holder = VBoxContainer.new()
	_page_holder.anchor_left = 0.0
	_page_holder.anchor_right = 1.0
	_page_holder.anchor_top = 0.0
	_page_holder.anchor_bottom = 1.0
	_page_holder.offset_top = menubar.get_combined_minimum_size().y + 2.0
	_page_holder.offset_bottom = -4.0 ## 【m199】底栏撤销（并入壳切换条）——中央吃到底
	add_child(_page_holder)
	menubar.resized.connect(func(): _page_holder.offset_top = menubar.size.y + 2.0) ## 顶随菜单行实际高
	## 编辑器页=v2 五区壳（m130 UI 翻新第一步——解答案§2：左素材库 220｜中央｜
	## 右检查器 330＋底坞 232＋切换条 32 六工作区 Ctrl+1..6；load 自定位免类
	## 缓存。现有八页整体挂中央，右坞/底坞占位——随工作区批次逐页迁移）
	var shell_cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/editor_shell.gd")
	var body: Control = shell_cls.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_holder.add_child(body)
	_top_pages = {"editor": body}
	_shell_v2 = body
	_shell_cls_v2 = shell_cls
	## 左坞=素材库（v2 类别标签页骨架——批复④六标签；现有材质列表暂挂
	## "纹理"，搜索/树形随弹幕工作区批次补全）
	var left: VBoxContainer = body.left_dock()
	left.add_child(shell_cls.make_label("素材库", false, 12))
	_asset_cat_row = HFlowContainer.new()
	_asset_cat_row.add_theme_constant_override("h_separation", 2)
	_asset_cat_row.add_theme_constant_override("v_separation", 2)
	left.add_child(_asset_cat_row)
	_rebuild_asset_cat_row(_WS_ASSET_CATS["chara"]) ## 【m191】初始=角色工作区分类集
	_asset_cap = shell_cls.make_label("材质（纹理）", true, 10)
	left.add_child(_asset_cap)
	var al_cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/assets_list.gd")
	_assets = al_cls.new() ## 【m151 #6 拖出源】get_drag_data 按类别供给
	_assets.payload_cb = _asset_payload
	_assets.custom_minimum_size = Vector2(0, 96)
	_assets.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_assets.item_selected.connect(_on_asset_selected)
	_assets.item_activated.connect(func(idx: int):
		if _asset_mode == "纹理":
			_on_asset_double(idx)
		else:
			_on_asset_cat_activated(idx)) ## 【m147 类别双击跳转】
	left.add_child(_assets)
	left.add_child(shell_cls.make_label("引用反查（选中任意素材→引用者·超5折叠）", true, 10))
	_asset_users = ItemList.new()
	_asset_users.custom_minimum_size = Vector2(0, 64)
	left.add_child(_asset_users)
	_refresh_assets()
	## 中央=工作区次级页签行 + 现有页（v2 六工作区映射：角色=chara+privates/
	## 弹幕=danmaku+spell/剪辑=clip/逻辑=logic 占位/场地=field+formation/
	## 关卡=chapter——零功能丢失，全部可达）
	_pages = { "danmaku": _build_danmaku_page(), "chara": ScrollContainer.new(), "privates": ScrollContainer.new(), "spell": ScrollContainer.new(), "clip": ScrollContainer.new(), "formation": _build_formation_page(), "field": ScrollContainer.new(), "chapter": ScrollContainer.new(), "logic": Control.new(), "firemap": Control.new(), "clipview": Control.new(), "fieldcv": Control.new(), "chain": Control.new() }
	for k in _pages:
		_pages[k].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pages[k].size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.center_dock().add_child(_pages[k])
	_pages["chara"].name = "CharaPage"
	_pages["privates"].name = "PrivatesPage"
	_pages["formation"].name = "FormationPage"
	## 右坞检查器/底坞预览=占位（解答案§4 随工作区批次迁移）
	var rph: Control = shell_cls.make_field_placeholder("检查器\n\n随各工作区批次迁移至此\n（角色四标签/剪辑三标签/弹幕色板…）")
	rph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.right_dock().add_child(rph)
	var bph: Control = shell_cls.make_field_placeholder("预览 / 总剪辑时间轴（对换批复——剪辑/弹幕工作区批次实装）")
	bph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.bottom_dock().add_child(bph)
	## 切换条（六工作区 Ctrl+1..6）
	## 【m184 作者令·三催】关卡剪辑与章节剪辑合并——不再有"关卡"独立工作区：
	## 主界面=关卡剪辑（时间轴章块横排·双击章进入章节剪辑·⏴返回）；跨章流转
	## （goto/skip/transition）=节点图承担（作者拍板）——chain 章节链页舍去不上台。
	body.build_switchbar([["chara", "角色"], ["danmaku", "弹幕"], ["clip", "关卡剪辑"], ["logic", "逻辑"], ["field", "场地"]])
	body.workspace_selected.connect(_on_ws_selected)
	_on_ws_selected("chara")
	## 【m199 作者令】底栏并入切换条同一行：[五切换钮][状态字幕][靠右：试炼场｜
	## 弹幕预览｜运算工具｜参数工具]——原独立底栏（44px 整行·几何取证）撤销；
	## 四按钮"差不多可以退休但保留·只改位置"（原按钮文案/行为不变）
	var swbar: HBoxContainer = body.switchbar()
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.add_theme_font_size_override("font_size", 12)
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS ## 单行省略（全文=悬停提示）
	_status.clip_text = true
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	swbar.add_child(_status)
	for tb in [["▶ 试炼场", _on_preview, "进试炼场实机试打当前配置"],
			["弹幕预览(Z发射)", _open_preview_window, "弹幕显示浮窗（Z=发射）"],
			["运算工具", _show_tool_popup.bind(false, null), "运算工具窗（算数/原生分类）"],
			["参数工具", _show_tool_popup.bind(true, null), "参数工具窗（变量引用）"]]:
		var tb_b := Button.new()
		tb_b.text = str(tb[0])
		tb_b.focus_mode = Control.FOCUS_NONE ## 与切换钮同规格（空格/回车不误触）
		tb_b.tooltip_text = str(tb[2])
		tb_b.pressed.connect(tb[1])
		swbar.add_child(tb_b)
	## 文件对话框（挂在编辑器节点下——独立窗口模式里随窗口走）
	_file_dialog = FileDialog.new()
	_file_dialog.use_native_dialog = true
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_selected.connect(_on_file_selected)
	_file_dialog.canceled.connect(_on_dialog_canceled) ## 【取消 20261114】退出保存流取消=留在编辑器
	_dialog_reparent(_file_dialog, Vector2i(), false) ## 仅挂载，不弹出（修复：开屏弹保存窗）

## —— 顶栏标签页切换（编辑器/设置/探针；设置探针懒建）——
func _show_top_page(key: String) -> void:
	if key == "settings" and not _top_pages.has("settings"):
		_top_pages["settings"] = _build_settings_page()
	if key == "scene" and not _top_pages.has("scene"):
		## 【单源 20261114】场景编辑器=ScenarioEditor（与 EditorPlugin 主屏同一实现）
		var se := Control.new()
		se.set_script(load(THXKit.kpath("res://addons/thx_gamekit/editor/scenario_editor.gd")))
		se.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		se.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_page_holder.add_child(se)
		se.visible = false
		_top_pages["scene"] = se
	if key == "probe" and not _top_pages.has("probe"):
		_top_pages["probe"] = _build_probe_page()
	for k in _top_pages:
		var pg: Control = _top_pages[k]
		## 【m200】懒建页在此挂载（构建函数不再自挂）；已挂在项目设置页签里的页不动
		if pg.get_parent() == null:
			_page_holder.add_child(pg)
		if pg.get_parent() == _page_holder:
			pg.visible = (k == key)
	if key == "probe":
		_refresh_probe()


## =============================================================
## 【m135 项目设置子窗口】“项目”菜单→“项目设置…”弹出配置窗（三子分区=
## 场景/设置/探针 TabContainer——编辑器恒为主面，窗口关闭=隐藏保态）。
## =============================================================
var _proj_win: Window = null
var _proj_tabs: TabContainer = null

func _open_project_settings(_id: int = 0) -> void:
	if _proj_win == null:
		_proj_win = Window.new()
		_proj_win.title = "项目设置"
		var mc := MarginContainer.new()
		for m in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
			mc.add_theme_constant_override(m, 8)
		_proj_win.add_child(mc)
		_proj_tabs = TabContainer.new()
		_proj_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_proj_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_proj_tabs.custom_minimum_size = Vector2(940, 620)
		mc.add_child(_proj_tabs)
		var se := Control.new()
		se.name = "场景"
		se.set_script(load(THXKit.kpath("res://addons/thx_gamekit/editor/scenario_editor.gd")))
		se.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		se.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_proj_tabs.add_child(se)
		var st := _build_settings_page()
		st.name = "设置"
		_proj_tabs.add_child(st)
		_top_pages["settings"] = st ## 【m200】登记顶页表（_show_top_page/_refresh_probe 回读）
		var pb := _build_probe_page()
		pb.name = "探针"
		_proj_tabs.add_child(pb)
		_top_pages["probe"] = pb ## 【m200】同上——再次打开设置窗时 _refresh_probe 有页可刷
		## 【m148 验收#7】插件启用/关闭分区（内容域插件列表——keshinozo 等）
		var pg := VBoxContainer.new()
		## 【m159 A9③ 作者定稿】模块归属标记（游戏数据/关卡数据——解压界线判定，
		## 导出/解压按标记分流——分流执行随 public.thxe 实装轮）
		var og := VBoxContainer.new()
		og.name = "归属"
		og.add_theme_constant_override("separation", 6)
		og.add_child(_shell_cls_v2.make_label("模块归属：每个模块=游戏数据（public.thxe 共用）还是关卡数据（各关卡 thxe）", true, 11))
		for mod in ["事件分表", "片段", "符卡", "角色", "场地规则", "章节链", "背景音乐"]:
			var hb9 := HBoxContainer.new()
			hb9.add_theme_constant_override("separation", 8)
			og.add_child(hb9)
			var l9 := Label.new()
			l9.text = mod
			l9.custom_minimum_size = Vector2(90, 0)
			hb9.add_child(l9)
			var ob9 := OptionButton.new()
			ob9.add_item("游戏数据")
			ob9.add_item("关卡数据")
			ob9.select(_module_owner(mod))
			var modc: String = mod
			ob9.item_selected.connect(func(i9: int):
				var mo9: Dictionary = THXKit.scenario_cfg.get("module_owner", {})
				mo9[modc] = i9
				THXKit.scenario_cfg["module_owner"] = mo9
				ContentFS.write_json("gameAssetBase/thx_kernel_cfg.json", THXKit.scenario_cfg))
			hb9.add_child(ob9)
		var pub_btn := Button.new()
		pub_btn.text = "📦 立即生成/更新共用包 public.thxe（按游戏数据归属）"
		pub_btn.focus_mode = Control.FOCUS_NONE
		pub_btn.pressed.connect(_export_public_thxe_now)
		og.add_child(pub_btn)
		## 【m176 作者令】假设自机（两类预览的参照角色——敌方运动/剪辑预览缺自机）
		var ap9 := HBoxContainer.new()
		ap9.add_theme_constant_override("separation", 8)
		og.add_child(ap9)
		var apl9 := Label.new()
		apl9.text = "假设自机"
		apl9.custom_minimum_size = Vector2(90, 0)
		apl9.tooltip_text = "敌方运动/剪辑预览中渲染的自机参照（角色名——空=不画）"
		ap9.add_child(apl9)
		var ape := LineEdit.new()
		ape.text = str(THXKit.scenario_cfg.get("assumed_player", ""))
		ape.custom_minimum_size = Vector2(140, 0)
		ape.text_submitted.connect(func(t9: String):
			THXKit.scenario_cfg["assumed_player"] = t9.strip_edges()
			ContentFS.write_json("gameAssetBase/thx_kernel_cfg.json", THXKit.scenario_cfg)
			_set_status("假设自机=%s 已落盘（预览即生效）" % t9.strip_edges()))
		ape.focus_exited.connect(func():
			var t10: String = ape.text.strip_edges()
			if t10 != str(THXKit.scenario_cfg.get("assumed_player", "")):
				THXKit.scenario_cfg["assumed_player"] = t10
				ContentFS.write_json("gameAssetBase/thx_kernel_cfg.json", THXKit.scenario_cfg))
		ap9.add_child(ape)
		## 【m182 作者令】角色统一（内核设置统一血量/受击判定——空=不统一·
		## 各角色 CSV 自定义对战表现最终不变；设值=全体角色覆盖）
		var uh_cap: Label = _shell_cls_v2.make_label(
			"角色统一（消望插件内核设置——留空=不统一，各角色用自己在角色页设定的血量与判定；填值=全体角色覆盖）", true, 10)
		uh_cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		uh_cap.custom_minimum_size = Vector2(0, 34)
		og.add_child(uh_cap)
		for uh in [["unify_hp", "统一血量", "如 10,20,10（武器,机体,机动 三部位）或 10（三部位同值）"],
				["unify_hit", "统一判定", "形状:规格——如 circle:3（判定圆半径）或 box:4（判定盒半边长）"]]:
			var uh9 := HBoxContainer.new()
			uh9.add_theme_constant_override("separation", 8)
			og.add_child(uh9)
			var uhl := Label.new()
			uhl.text = uh[1]
			uhl.custom_minimum_size = Vector2(90, 0)
			uhl.tooltip_text = uh[2]
			uh9.add_child(uhl)
			var uhe := LineEdit.new()
			uhe.text = str(THXKit.scenario_cfg.get(uh[0], ""))
			uhe.placeholder_text = "（不统一）"
			uhe.custom_minimum_size = Vector2(140, 0)
			uhe.tooltip_text = uh[2]
			var uhkey: String = uh[0]
			uhe.text_submitted.connect(func(t9: String):
				THXKit.scenario_cfg[uhkey] = t9.strip_edges()
				ContentFS.write_json("gameAssetBase/thx_kernel_cfg.json", THXKit.scenario_cfg)
				_set_status("%s=%s 已落盘（空=各角色自定义）" % [uh[1], t9.strip_edges()]))
			uhe.focus_exited.connect(func():
				var t11: String = uhe.text.strip_edges()
				if t11 != str(THXKit.scenario_cfg.get(uhkey, "")):
					THXKit.scenario_cfg[uhkey] = t11
					ContentFS.write_json("gameAssetBase/thx_kernel_cfg.json", THXKit.scenario_cfg))
			uh9.add_child(uhe)
		_proj_tabs.add_child(og)
		pg.name = "插件"
		pg.add_theme_constant_override("separation", 6)
		pg.add_child(_shell_cls_v2.make_label("内容域插件（关闭=对应功能域不注册，重启后生效）", true, 11))
		var cfg_en: Dictionary = THXKit.scenario_cfg.get("plugin_enabled", {})
		## 【m149 #7】清单=可用注册表（关闭者不消失）∪已激活（兜底旧路径）
		var _pg_ids: Array = []
		var _pg_seen := {}
		for pid0 in THXKit.known_plugin_ids():
			_pg_ids.append(str(pid0))
			_pg_seen[str(pid0)] = true
		for pid0 in THXKit.content_plugin_ids():
			if not _pg_seen.has(str(pid0)):
				_pg_ids.append(str(pid0))
		for pid in _pg_ids:
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 6)
			pg.add_child(hb)
			var cb := CheckBox.new()
			cb.text = str(pid)
			cb.button_pressed = bool(cfg_en.get(str(pid), true))
			var pidc: String = str(pid)
			cb.toggled.connect(func(on: bool):
				var en: Dictionary = THXKit.scenario_cfg.get("plugin_enabled", {})
				en[pidc] = on
				THXKit.scenario_cfg["plugin_enabled"] = en
				ContentFS.write_json("gameAssetBase/thx_kernel_cfg.json", THXKit.scenario_cfg)
				_set_status("插件 %s=%s（重启后生效）" % [pidc, "开" if on else "关"]))
			hb.add_child(cb)
		_proj_tabs.add_child(pg)
		_proj_win.close_requested.connect(_proj_win_hide)
		add_child(_proj_win) ## 嵌入式子窗口挂编辑器（随场景释放——空转教训范式）
	else:
		_refresh_probe() ## 探针=切面即刷新（③-C 原语义）
	_proj_win.popup_centered(Vector2i(980, 680))

func _proj_win_hide() -> void:
	if _proj_win != null:
		_proj_win.hide()

## =============================================================
## 【m136 剪辑工作区批（解答案 §4.2 板02）】
##   中央=剪辑预览骨架（画布+缩放控件+播放操作组）
##   底坞=总剪辑时间轴（工具条+TimelineCanvas——章节链五泳道+楔形旗+播放头）
##   右坞=三标签（片段属性｜运动走向｜触发器可折叠两段式）
## =============================================================
var _tl_canvas = null ## TimelineCanvas 实例
var _tl_zoom := 0.35
var _tl_playing := false ## 【m149 #4】▶ 播放=播放头逐帧推进（tick=帧 60fps）
var _tl_loop := false ## 【m149 #4】Z 循环=到链尾回 0 续播
var _cp_canvas = null ## clip_preview_canvas 实例（中央演练画面）
var _clip_rsel := -1 ## 右坞选片段 idx（editor_clips）
var _trig_sel := -1 ## 触发器标签选章节 idx（_ch_rows）
var _clip_prop_pick: OptionButton = null
var _kf_box: VBoxContainer = null
var _kf_pick: OptionButton = null ## 【m166 A4 重构】运动走向=章节维度（选章联动）
var _trig_pick: OptionButton = null
var _trig_list: VBoxContainer = null
var _trig_scope := 0 ## 【m166 A4】旧格式触发器作用域 0=局部章节(local_triggers) 1=全局章节(globe_triggers)
var _trig_level_pick: OptionButton = null ## 【流程 F1·批复 6】关卡挂载脚本下拉
var _trig_level_list: VBoxContainer = null ## 关卡已挂脚本列表（THXKit.scenario_cfg.level_scripts）
var _trig_chap_pick: OptionButton = null  ## 章节挂载脚本下拉
var _trig_chap_list: VBoxContainer = null  ## 本章已挂脚本列表（chapters.csv scripts 列）

## —— 中央：剪辑预览骨架（章节演练画面位——播放接线随二段）——
func _build_clipview_page() -> Control:
	## 【m194 作者流程定稿】两态结构：
	## · 关卡态（chain）=中央章节节点图（单击选中/左双击进章/右双击直接预览）+顶部总体预览
	## · 章节/预览态（edit/preview）=中央预览本体（大块）——返回=底坞工具条+双击 Esc
	## 【m199 作者令】"不想再看到中央工作区的预览有任何别的东西了"：中央**只有画布**——
	## 介绍字幕两条撤（内容入指引窗·双击"/"）；预览缩放四按钮迁底坞时间轴工具条右侧；
	## 【m198b 遗留根因·几何取证】缩放条先挂外层再挂横排（add_child 两次=Godot 报
	## already has a parent 拒绝）→四按钮竖排在画布下方吃 136px：默认窗 1152×648 下画布
	## 视口仅剩 20px 高（"还是这个尺寸根本不能预览"实锤）
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	## 顶部操作行（仅关卡态：总体预览）
	var toprow := HBoxContainer.new()
	toprow.alignment = BoxContainer.ALIGNMENT_CENTER
	toprow.add_theme_constant_override("separation", 6)
	v.add_child(toprow)
	_chain_toprow = toprow
	var opb := Button.new()
	opb.text = "▶ 总体预览（从头开始）"
	opb.focus_mode = Control.FOCUS_NONE
	opb.tooltip_text = "全链预览：从第一章起点逐帧播放（章间流转按 transition/goto/skip——预览=帧状态重建）"
	opb.pressed.connect(_clip_overall_preview)
	toprow.add_child(opb)
	_overall_btn = opb
	## 关卡态：章节节点图
	var cc_cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/chain_canvas.gd")
	_chain_cv = cc_cls.new()
	_chain_cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chain_cv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chain_cv.custom_minimum_size = Vector2(520, 200) ## 【m197】小窗防溢出
	_chain_cv.set_rows(_ch_rows)
	if not _chain_cv.chapter_picked.is_connected(_chain_on_pick):
		_chain_cv.chapter_picked.connect(_chain_on_pick)
	if not _chain_cv.chapter_edit_req.is_connected(_clip_on_edit_req):
		_chain_cv.chapter_edit_req.connect(_clip_on_edit_req)
	if not _chain_cv.chapter_preview_req.is_connected(_clip_on_preview_req):
		_chain_cv.chapter_preview_req.connect(_clip_on_preview_req)
	v.add_child(_chain_cv)
	## 章节/预览态：预览本体=ScrollContainer（【m198】1:1 超视口出滚动条·不整体拉伸；
	## 【m199】画布自适应高度=吃满中央——适配基准见 clip_preview_canvas._sync_layout）
	_cp_box = VBoxContainer.new()
	_cp_box.visible = false
	_cp_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cp_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_cp_box)
	var canvas := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = _shell_cls_v2.C_CANVAS
	csb.border_color = _shell_cls_v2.C_BORDER
	csb.set_border_width_all(1)
	csb.set_corner_radius_all(4)
	canvas.add_theme_stylebox_override("panel", csb)
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var csc := ScrollContainer.new()
	csc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	csc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	csc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	csc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	csc.add_child(_build_preview_canvas())
	canvas.add_child(csc)
	_cp_scroll = csc
	if not csc.resized.is_connected(_cp_fit_sync):
		csc.resized.connect(_cp_fit_sync)
	_cp_box.add_child(canvas)
	_apply_clip_mode_vis() ## 【m194】先进章/右双预览后再进 clipview 页的时序同样成立
	return v

## 【m199】两态显隐（关卡态=总体预览行+节点图；章节/预览态=画布+底坞返回钮）
func _apply_clip_mode_vis() -> void:
	var chain_now: bool = (_clip_mode == "chain")
	if _chain_toprow != null:
		_chain_toprow.visible = chain_now
	if _chain_cv != null:
		_chain_cv.visible = chain_now
	if _cp_box != null:
		_cp_box.visible = not chain_now
	if _tl_exit_btn != null:
		_tl_exit_btn.visible = not chain_now

func _cp_fit_sync() -> void:
	## 【m199】适配基准=ScrollContainer **外框高**（不是内视口——滚动条显隐会改内视口高
	## =适配反馈振荡源）；画布内自留滚动条厚度（clip_preview_canvas.FIT_RESERVE）
	if _cp_scroll != null and _cp_canvas != null:
		_cp_canvas.set_fit_viewport(_cp_scroll.size.y)

## —— 【m194 作者流程定稿】关卡剪辑/章节剪辑两态状态机 ——
var _clip_mode := "chain" ## chain=关卡节点图｜edit=章节剪辑（中央=该章预览）｜preview=直接预览
var _clip_preview_ri := -1 ## preview 态锁定章（右双进入；总体预览=-1 全链自动）
var _cp_box: VBoxContainer = null
var _cp_scroll: ScrollContainer = null
var _overall_btn: Button = null
var _chain_toprow: HBoxContainer = null ## 【m199】关卡态顶部行（总体预览——edit/preview 态整行隐藏=画布吃满）

func _clip_set_mode(mode: String, pri: int = -1) -> void:
	_clip_mode = mode
	if mode == "preview":
		_clip_preview_ri = pri
	_apply_clip_mode_vis()
	_cp_refresh()
	_cp_fit_sync.call_deferred() ## 显隐后待布局生效再量（画布随新视口高自适应）

## 总体预览=从头开始（全链自动选章——章间流转语义）
func _clip_overall_preview() -> void:
	_clip_set_mode("preview", -1)
	if _tl_canvas != null:
		_tl_canvas.set_anchor_frame(0)
		_tl_canvas.set_playhead(0)
	_tl_playing = false
	_tl_toggle_play() ## 从锚点 0 开播（播放头联动预览帧重建）

## 返回关卡剪辑（章节剪辑态=退时间轴 edit_mode；预览态=直接回）
func _clip_exit_to_chain() -> void:
	if _tl_canvas != null and bool(_tl_canvas.edit_mode) and _tl_canvas.has_method("exit_edit_mode"):
		_tl_canvas.exit_edit_mode() ## edit_mode_changed→_tl_on_edit_mode_changed→回 chain 态
	else:
		_clip_set_mode("chain")
	_set_status("已返回关卡剪辑")

func _clip_on_edit_req(ri: int) -> void:
	## 【m194】节点图左双击=进入该章节的章节剪辑（时间轴单章满幅+中央预览锁定该章）
	if _tl_canvas != null and _tl_canvas.has_method("set_edit_mode"):
		_tl_canvas.set_edit_mode(ri)

func _clip_on_preview_req(ri: int) -> void:
	## 【m194】节点图右双击=直接预览该章（不进入剪辑——底坞时间轴保持关卡态）
	_clip_set_mode("preview", ri)
	_set_status("预览章节 %s（右双直接预览——未进入剪辑）" % (str(_ch_rows[ri].get("id", "")) if ri >= 0 and ri < _ch_rows.size() else "?"))

func _tl_zoom_by(k: float) -> void:
	_tl_set_zoom(_tl_zoom * k)

func _tl_set_zoom(ppf: float) -> void:
	_tl_zoom = ppf
	if _tl_canvas != null:
		_tl_canvas.set_zoom(ppf)

func _tl_step(d: int) -> void:
	if _tl_canvas != null:
		_tl_canvas.set_playhead(_tl_canvas.playhead_frame + d)

## —— 【m149 #4/#5】播放状态机+演练画面联动 ——
var _tl_play_btn: Button = null

func _tl_chain_max() -> int:
	var mx := 600
	for ch in _ch_rows:
		for seg in str(ch.get("entrance_clips", "")).split(";", false):
			var at := seg.find("@")
			var nm := seg.substr(0, at) if at >= 0 else seg
			var tk := seg.substr(at + 1).to_int() if at >= 0 else 0
			mx = maxi(mx, tk + int(_clip_lengths_map().get(nm, 100)))
	return mx

func _tl_toggle_play() -> void:
	## 【m154 A2 作者模型】空格语义：从锚点播放/暂停——暂停移除播放头（锚点不动）
	_tl_playing = not _tl_playing
	if _tl_canvas != null:
		_tl_canvas.playing = _tl_playing ## 【m155 A2】镜像（拖锚点不碰播放头）
	if _tl_playing and _tl_canvas != null:
		_tl_canvas.head_visible = true
		_tl_canvas.set_playhead(_tl_canvas.anchor_frame) ## 从锚点起播
	if (not _tl_playing) and _tl_canvas != null:
		_tl_canvas.head_visible = false ## 暂停=移除播放头（锚点不动）
	if _tl_play_btn != null:
		_tl_play_btn.text = "⏸" if _tl_playing else "▶"
	var st := "已暂停（播放头移除·锚点 tick %d）" % (_tl_canvas.anchor_frame if _tl_canvas != null else 0)
	if _tl_playing:
		st = "中——从锚点 tick %d 推进" % (_tl_canvas.anchor_frame if _tl_canvas != null else 0)
	var lp := ""
	if _tl_loop:
		lp = "｜Z 循环=开"
	_set_status("播放%s（tick=帧 60fps%s·空格=播放/暂停）" % [st, lp])

func _tl_stop() -> void:
	## 【m154 A2】停止=移除播放头+锚点回开头
	_tl_playing = false
	if _tl_canvas != null:
		_tl_canvas.head_visible = false
		_tl_canvas.set_anchor_frame(0)
		_tl_canvas.set_playhead(0)
	if _tl_play_btn != null:
		_tl_play_btn.text = "▶"
	_set_status("已停止（锚点回开头）")

func _process(delta: float) -> void:
	if _tl_playing and _tl_canvas != null:
		var nf: int = _tl_canvas.playhead_frame + 1
		if nf >= _tl_chain_max():
			if _tl_loop:
				nf = 0
			else:
				_tl_playing = false
				if _tl_play_btn != null:
					_tl_play_btn.text = "▶"
		_tl_canvas.set_playhead(nf)
		_tl_canvas.playhead_moved.emit(nf)

func _cp_refresh(_f: int = -1) -> void:
	## 【m196 预览终极根因】playhead_moved(frame) 信号派发时调无参 _cp_refresh=
	## **参数不匹配→Godot 4 报 ERROR 且不调用**——播放头拖动/推进的帧重建自 m149
	## 连接以来从未执行过（作者"根本没法预览"最终根因；切子页时直调 _cp_refresh()
	## 无参合法=那次有效——故"切走再回来圈才出现"）。默认参兼容信号 1 参与直调。
	if _cp_canvas != null and _tl_canvas != null:
		## 【m194 作者流程定稿】预览锁定三态：edit=编辑章（时间轴章节剪辑模式）/
		## preview=_clip_preview_ri（右双直接预览·总体预览=-1 全链）/chain=画布隐藏
		var eri: int = -1
		match _clip_mode:
			"edit":
				eri = int(_tl_canvas.edit_ri) if bool(_tl_canvas.edit_mode) else -1
			"preview":
				eri = _clip_preview_ri
			_:
				eri = -1
		_cp_canvas.set_state(_ch_rows, _tl_canvas.playhead_frame, _clip_lengths_map(), eri)
		if _tl_frame_lbl != null:
			_tl_frame_lbl.text = "帧 %d" % int(_tl_canvas.playhead_frame) ## 【m199】帧读数（中央画布信息行迁底坞——"中央只留预览"）

func _build_preview_canvas() -> Control:
	var cpc_cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/clip_preview_canvas.gd")
	_cp_canvas = cpc_cls.new()
	_cp_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cp_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	## 【m193】初次构建同样带编辑章锁定+当前播放头（此前恒帧 0+全链——进页第一次显示错对象）
	var eri0: int = (int(_tl_canvas.edit_ri) if (_tl_canvas != null and bool(_tl_canvas.edit_mode)) else -1)
	var ph0: int = (int(_tl_canvas.playhead_frame) if _tl_canvas != null else 0)
	_cp_canvas.set_state(_ch_rows, ph0, _clip_lengths_map(), eri0)
	return _cp_canvas

func _preview_active_clip() -> void:
	## 预演当前片段=播放头激活片段的首事件→弹幕预览浮窗（Z 发射）
	if _tl_canvas == null:
		return
	var ph: int = _tl_canvas.playhead_frame
	var act_nm := ""
	for ch in _ch_rows:
		for seg in str(ch.get("entrance_clips", "")).split(";", false):
			var at := seg.find("@")
			var nm := seg.substr(0, at) if at >= 0 else seg
			var tk := seg.substr(at + 1).to_int() if at >= 0 else 0
			if ph >= tk and ph < tk + int(_clip_lengths_map().get(nm, 100)):
				act_nm = nm
	if act_nm == "":
		_set_status("预演：播放头不在任何片段上——拖播放头或点片段条")
		return
	var cd: Variant = null
	for c in GameGlobals.editor_clips:
		if str(c.clip_name) == act_nm:
			cd = c
			break
	if cd == null:
		_set_status("预演：片段 %s 不在工作集（编辑器态工作集种子见验收#3 修复）" % act_nm)
		return
	var ev_nm := ""
	var evs_names: Array = cd.ticks.keys() if "ticks" in cd else []
	if not evs_names.is_empty():
		ev_nm = str(evs_names[0])
	for i in events.size():
		if events[i].event_name == ev_nm:
			selected_idx = i
			_open_preview_window()
			return
	_set_status("预演：片段 %s 的事件 %s 不在事件表" % [act_nm, ev_nm])

## —— 底坞：工具条+总剪辑时间轴 ——
var _tl_scroll: ScrollContainer = null ## 【m199】时间轴竖滚保护（行数超中央保底时坞内滚·不挤没中央）
var _tl_exit_btn: Button = null ## 返回关卡剪辑（编辑/预览态可见——原画布内手绘假按钮撤销）
var _tl_frame_lbl: Label = null ## 帧读数（中央画布信息行迁此——"中央只留预览"）

## 工具条小按钮（紧凑 13 号字：行高 31→27·按钮变窄——【m199】顶底空间浪费整治）
func _tl_tool_btn(parent: Control, text: String, cb: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	if tip != "":
		b.tooltip_text = tip
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _build_timeline_panel() -> Control:
	var v := VBoxContainer.new()
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 2)
	v.add_child(tools)
	var cap_lbl := func(t: String, tip: String) -> Label:
		var l: Label = _shell_cls_v2.make_label(t, true, 10)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.tooltip_text = tip
		tools.add_child(l)
		return l
	var gap := func(w: float) -> void:
		var g := Control.new()
		g.custom_minimum_size = Vector2(w, 0)
		tools.add_child(g)
	## 播放/步进组（【m198】自中央迁入——预览区只留画布）
	_tl_tool_btn(tools, "‹", func(): _tl_step(-10), "后退 10 帧")
	_tl_play_btn = _tl_tool_btn(tools, "▶", _tl_toggle_play, "播放/暂停（空格=从锚点播放·暂停移除播放头）")
	_tl_tool_btn(tools, "⏹", _tl_stop, "停止（锚点回开头·Enter）")
	_tl_tool_btn(tools, "›", func(): _tl_step(10), "前进 10 帧")
	gap.call(8.0)
	## 【m199】返回关卡剪辑=真按钮（原时间轴画布顶部手绘"⏴ 退出本章节的编辑"与章名带
	## 重叠且被播放头线贯穿——撤销；双击 Esc 同效）
	_tl_exit_btn = _tl_tool_btn(tools, "⏴ 返回关卡剪辑", _clip_exit_to_chain, "退出章节剪辑/预览回到关卡剪辑（双击 Esc 同效）")
	_tl_exit_btn.visible = false
	_tl_frame_lbl = _shell_cls_v2.make_label("帧 0", false, 12)
	_tl_frame_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tl_frame_lbl.tooltip_text = "当前预览帧（=播放头）\n时间轴上：滚轮=±10 帧读帧｜Ctrl+滚轮=时间轴缩放\n右键=锚点定位（播放起点）"
	tools.add_child(_tl_frame_lbl)
	gap.call(10.0)
	for tn in [["✂ 切片", _tl_tool_stub.bind("切片")],
			["⧉ 复制", _tl_tool_stub.bind("复制（Ctrl+拖片段块=复制条目）")],
			["🗑 删除选中片段", _tl_del_sel_clip],
			["🧲 吸附", _tl_toggle_snap],
			["＋ 新建章节", _tl_add_chapter],
			["＋ 新建片段", _tl_add_clip]]:
		_tl_tool_btn(tools, str(tn[0]), tn[1])
	gap.call(10.0)
	## 时间轴缩放（横轴像素/帧——与预览缩放是两回事）
	cap_lbl.call("时间轴", "时间轴缩放（横轴像素/帧）")
	_tl_tool_btn(tools, "－", _tl_zoom_out, "时间轴缩小")
	_tl_tool_btn(tools, "100%", _tl_zoom_reset, "时间轴缩放复位")
	_tl_tool_btn(tools, "＋", _tl_zoom_in, "时间轴放大")
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(sp)
	gap.call(6.0)
	## 【m199 作者令】预览缩放四按钮=时间轴工具条**右侧**（右坞正下方）——
	## ＋/－/1:1/适配（中央画布周边不留任何别的元素）
	cap_lbl.call("预览", "预览画布缩放（画布上滚轮同效·角色界面预览同款）")
	_tl_tool_btn(tools, "＋", func(): _cp_canvas.zoom_in(), "预览画布放大")
	_tl_tool_btn(tools, "－", func(): _cp_canvas.zoom_out(), "预览画布缩小")
	_tl_tool_btn(tools, "1:1", func(): _cp_canvas.zoom_100(), "预览 1:1（每像素对应——超出视口出滚动条）")
	_tl_tool_btn(tools, "适配", func(): _cp_canvas.zoom_fit(), "预览自适应高度（默认规格）")
	var tl_cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/timeline_canvas.gd")
	_tl_canvas = tl_cls.new()
	_tl_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tl_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tl_canvas.custom_minimum_size = Vector2(0, 200)
	_tl_canvas.chapter_picked.connect(_tl_on_pick_chapter)
	_tl_canvas.clip_moved.connect(_tl_on_clip_moved)
	_tl_canvas.clip_lengths = _clip_lengths_map()
	if not _tl_canvas.thx_dropped.is_connected(_import_thx_code):
		_tl_canvas.thx_dropped.connect(_import_thx_code) ## 【m168】📥 .thx 拖入=并入
	if not _tl_canvas.chara_dropped.is_connected(_tl_on_chara_dropped):
		_tl_canvas.chara_dropped.connect(_tl_on_chara_dropped) ## 【m169 作者纠正】角色拖入=出场条目
	if not _tl_canvas.playhead_moved.is_connected(_cp_refresh):
		_tl_canvas.playhead_moved.connect(_cp_refresh) ## 【m149 #4】演练画面随播放头
	if not _tl_canvas.clip_dropped.is_connected(_tl_on_clip_dropped):
		_tl_canvas.clip_dropped.connect(_tl_on_clip_dropped) ## 【m151 #6】素材片段拖入落轨
	if not _tl_canvas.music_dur_written.is_connected(_tl_on_music_dur):
		_tl_canvas.music_dur_written.connect(_tl_on_music_dur) ## 【m152】音乐结尾拖动=改播放时长
	if not _tl_canvas.moves_moved.is_connected(_tl_on_moves_moved):
		_tl_canvas.moves_moved.connect(_tl_on_moves_moved) ## 【m154 #10】关键帧菱形拖动
		if not _tl_canvas.anim_moved.is_connected(_tl_on_anim_moved):
			_tl_canvas.anim_moved.connect(_tl_on_anim_moved) ## 【m191 点41】动画菱形拖动写回
		if not _tl_canvas.anim_selected.is_connected(_tl_on_anim_selected):
			_tl_canvas.anim_selected.connect(_tl_on_anim_selected)
		if not _tl_canvas.edit_mode_changed.is_connected(_tl_on_edit_mode_changed):
			_tl_canvas.edit_mode_changed.connect(_tl_on_edit_mode_changed) ## 【m193】进出编辑章→画布锁定跟随
	if not _tl_canvas.chara_moved.is_connected(_tl_on_chara_moved):
		_tl_canvas.chara_moved.connect(_tl_on_chara_moved) ## 【m171 轨道树】角色出场块平移
	if not _tl_canvas.chara_selected.is_connected(_tl_on_chara_selected):
		_tl_canvas.chara_selected.connect(_tl_on_chara_selected) ## 【m173 作者令】角色块点选
	if not _tl_canvas.entrance_len_written.is_connected(_tl_on_entrance_len):
		_tl_canvas.entrance_len_written.connect(_tl_on_entrance_len) ## 【m174】入场片段裁剪写回
	if not _tl_canvas.motion_dropped.is_connected(_tl_on_motion_dropped):
		_tl_canvas.motion_dropped.connect(_tl_on_motion_dropped) ## 【m189 作者令】运动事件拖入=moves phy 条目
	if not _tl_canvas.kf_selected.is_connected(_tl_on_kf_selected):
		_tl_canvas.kf_selected.connect(_tl_on_kf_selected) ## 【m187 作者令】选中运动关键帧→右坞跳转
	if not _tl_canvas.cclip_moved.is_connected(_tl_on_cclip_moved):
		_tl_canvas.cclip_moved.connect(_tl_on_cclip_moved) ## 【m171】角色片段子轨拖 tick
	if not _tl_canvas.cclip_moved_cross.is_connected(_tl_on_cclip_moved_cross):
		_tl_canvas.cclip_moved_cross.connect(_tl_on_cclip_moved_cross) ## 【m172 作者令】跨章=条目搬家
	if not _tl_canvas.cclip_selected.is_connected(_tl_on_cclip_selected):
		_tl_canvas.cclip_selected.connect(_tl_on_cclip_selected) ## 【m172】点选高亮联动状态栏
	if not _tl_canvas.cclip_len_written.is_connected(_tl_on_cclip_len):
		_tl_canvas.cclip_len_written.connect(_tl_on_cclip_len) ## 【m171】角色片段右缘拖长度
	if not _tl_canvas.trig_moved.is_connected(_tl_on_trig_moved):
		_tl_canvas.trig_moved.connect(_tl_on_trig_moved) ## 【m171】触发器楔形旗拖 tick
	if not _tl_canvas.bg_moved.is_connected(_tl_on_bg_moved):
		_tl_canvas.bg_moved.connect(_tl_on_bg_moved) ## 【m171】背景换装点拖 tick
	if not _tl_canvas.chara_clip_dropped.is_connected(_tl_on_chara_clip_dropped):
		_tl_canvas.chara_clip_dropped.connect(_tl_on_chara_clip_dropped) ## 【m171】素材片段拖到角色轨=搭载
	_tl_canvas.set_rows(_ch_rows)
	## 【m199 作者令】时间轴最小高=最内侧 UI（行数）决定——外层竖滚保护
	var tsc := ScrollContainer.new()
	tsc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tsc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tsc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	tsc.add_child(_tl_canvas)
	v.add_child(tsc)
	_tl_scroll = tsc
	_tl_canvas.minimum_size_changed.connect(_tl_fit_scroll)
	if _shell_v2 != null and _shell_v2.main_split() != null:
		if not _shell_v2.main_split().resized.is_connected(_tl_fit_scroll):
			_shell_v2.main_split().resized.connect(_tl_fit_scroll)
	_tl_fit_scroll.call_deferred()
	return v

## 【m199 作者令】时间轴最小高=行数驱动（timeline_canvas._relayout 按行数即时重算——
## 不再定值 200/420：空缺=下限高于内容所需·末行被裁=行数变多最小高不跟随）。
## 坞的"此刻需要高"=行数（封顶=中部行保底 240——行数多到放不下时坞内竖滚）→分割条
## 贴合它（无空缺）；**可拖缩下限**=基础四轨高（内层滚动框 min——"又不能拖动"根除：
## 角色多时仍可把坞拖小·时间轴在坞内滚动，把高度让给预览）
func _tl_fit_scroll() -> void:
	if _tl_scroll == null or _tl_canvas == null or _shell_v2 == null or not _tl_scroll.is_inside_tree():
		return
	var need: float = _tl_canvas.get_combined_minimum_size().y
	var vs: VSplitContainer = _shell_v2.main_split()
	var avail: float = maxf(vs.size.y - 240.0 - 4.0 - 48.0, 70.0) ## 48=工具条 27+间距 4+坞内边距 8+余量
	var want: float = minf(need, avail)
	_tl_scroll.custom_minimum_size = Vector2(0, minf(_tl_canvas.base_floor_h(), need))
	_shell_v2.set_bottom_pref(want + 39.0) ## 39=工具条 27+间距 4+坞内边距 8（实测坞 233−时间轴 194）

## 片段名→长度映射（块宽+拖动锚定用）
func _clip_lengths_map() -> Dictionary:
	var out := {}
	for cd2 in GameGlobals.editor_clips:
		out[cd2.clip_name] = cd2.effective_length() ## 【m154 A1】终止符=权威时长源
	for k in THXKit.clips:
		if not out.has(str(k)):
			out[str(k)] = THXKit.clips[k].effective_length()
	return out

## 【m146 片段拖动落地】写回 _ch_rows 的 entrance_clips@tick（刚需=锚定起止时间；
## 【m174】len 段 `:n` 保留——拖动不丢裁剪）
func _tl_on_clip_moved(chapter_idx: int, clip_name: String, old_tick: int, new_tick: int) -> void:
	if chapter_idx < 0 or chapter_idx >= _ch_rows.size():
		return
	var cur := String(_ch_rows[chapter_idx].get("entrance_clips", ""))
	var parts: PackedStringArray = cur.split(";", false)
	for i in parts.size():
		var seg := parts[i].strip_edges()
		var at := seg.find("@")
		var nm := seg.substr(0, at) if at >= 0 else seg
		if nm == clip_name and ((at >= 0 and seg.substr(at + 1).split(":")[0].to_int() == old_tick) or at < 0):
			var keep_len := ""
			if at >= 0 and seg.substr(at + 1).contains(":"):
				keep_len = ":" + seg.substr(at + 1).split(":")[1]
			parts[i] = "%s@%d%s" % [nm, new_tick, keep_len]
			_ch_rows[chapter_idx]["entrance_clips"] = ";".join(parts)
			_tl_canvas.clip_lengths = _clip_lengths_map()
			_tl_canvas.set_rows(_ch_rows)
			_set_status("片段 %s 已锚定至 tick %d（章节页「保存」后落盘）" % [clip_name, new_tick])
			return

func _tl_on_entrance_len(ri: int, clip_name: String, tick: int, len_ticks: int) -> void:
	## 【m174 作者令】入场片段右缘拖裁（len≤终止符——内核/宿主/预览按裁剪播放）
	if ri < 0 or ri >= _ch_rows.size():
		return
	var entries := ChapterData.parse_entrance(String(_ch_rows[ri].get("entrance_clips", "")))
	var changed := false
	for e in entries:
		if str(e["name"]) == clip_name and int(e["tick"]) == tick:
			e["len"] = clampi(len_ticks, 1, maxi(int(_clip_lengths_map().get(clip_name, 16)), 1))
			changed = true
	if not changed:
		return
	var parts: PackedStringArray = []
	for e in entries:
		parts.append("%s@%d%s" % [str(e["name"]), int(e["tick"]), ":%d" % int(e["len"]) if int(e.get("len", -1)) > 0 else ""])
	_ch_rows[ri]["entrance_clips"] = ";".join(parts)
	_tl_canvas.clip_lengths = _clip_lengths_map()
	_tl_canvas.set_rows(_ch_rows)
	_set_status("片段 %s@%d 已裁剪至 %dtick（≤终止符·不完整播放——章节页「保存」后落盘）" % [clip_name, tick, clampi(len_ticks, 1, 9999)])

func _tl_on_clip_dropped(ri: int, clip_name: String, tick_rel: int) -> void:
	## 【m151 #6】素材库片段拖入时间轴=落成该章节 entrance_clips@tick_rel（刚需锚定）
	if ri < 0 or ri >= _ch_rows.size():
		_set_status("落点不在章节段内——拖到时间轴的章节横带上")
		return
	if clip_name == "":
		return
	var cur := String(_ch_rows[ri].get("entrance_clips", ""))
	_ch_rows[ri]["entrance_clips"] = (cur + ";" if cur != "" else "") + "%s@%d" % [clip_name, maxi(tick_rel, 0)]
	_tl_canvas.set_rows(_ch_rows)
	_set_status("已落片段 %s@%d（章节 %s）——章节页「保存」后落盘" % [clip_name, maxi(tick_rel, 0), _ch_rows[ri].get("id", "")])

func _tl_on_chara_dropped(ri: int, chara_name: String, tick: int) -> void:
	## 【m169 作者纠正】角色素材拖入时间轴=该章 chars 出场条目（角色本身作为剪辑
	## 内容进入剪辑，然后角色再搭载片段——出场=落点 tick·不离场·位=场地中心）
	## 【m174 作者令·实例化】同章已有同名=自动标实例 #2/#3…（轨道行 ABCA 不合并）
	if ri < 0 or ri >= _ch_rows.size():
		return
	if chara_name == "":
		return
	var cur := String(_ch_rows[ri].get("chars", ""))
	var max_no := 1 ## 【m176 B2 T-17】编号=现有最大标+1（删中间不重复）
	for seg in cur.split(";", false):
		var tg := ChapterData.split_chara_tag(seg.split(":")[0])
		if str(tg["base"]) == chara_name and str(tg["tag"]) != chara_name:
			max_no = maxi(max_no, int(str(tg["tag"]).trim_prefix(chara_name + "#")) if str(tg["tag"]).is_valid_int() == false and str(tg["tag"]).contains("#") else 1)
	var tag_name := chara_name if max_no == 1 and not _has_untagged(cur, chara_name) else "%s#%d" % [chara_name, max_no + 1]
	var entry := "%s:%d:-1:200,200:stay" % [tag_name, maxi(tick, 0)]
	_ch_rows[ri]["chars"] = (cur + ";" if cur != "" else "") + entry
	_tl_canvas.set_rows(_ch_rows)
	if _chain_cv != null:
		_chain_cv.set_rows(_ch_rows)
	_set_status("已落角色出场 %s@%d（章节 %s·实例行——位/离场在章节属性页细调）" % [tag_name, maxi(tick, 0), _ch_rows[ri].get("id", "")])

func _has_untagged(cell: String, base: String) -> bool:
	for seg in cell.split(";", false):
		var tg := ChapterData.split_chara_tag(seg.split(":")[0])
		if str(tg["base"]) == base and str(tg["tag"]) == base:
			return true
	return false

func _chap_drop_clip(payload: Dictionary) -> void:
	## 【m151 #6】章节检查器片段落点区：追加 名@0（位置去时间轴拖）
	if _chap_insp_pick == null or _chap_insp_pick.item_count == 0:
		return
	var ri: int = _chap_insp_pick.selected
	if ri < 0 or ri >= _ch_rows.size():
		return
	var nm := str(payload.get("name", ""))
	if nm == "":
		return
	var cur := String(_ch_rows[ri].get("entrance_clips", ""))
	_ch_rows[ri]["entrance_clips"] = (cur + ";" if cur != "" else "") + "%s@0" % nm
	_refresh_chap_fields()
	_set_status("已追加片段 %s@0（章节 %s）——位置去时间轴拖动，章节页「保存」后落盘" % [nm, _ch_rows[ri].get("id", "")])

## 【m198b 作者令"越界还是出现"根修】chara_clips 变更（安放/拖动/改长/跨章搬家）
## 时——既有 moves **主动清钳**到新区间（先运动后片段的顺序残留根除）
func _clamp_moves_to_spans(ri: int) -> void:
	if ri < 0 or ri >= _ch_rows.size():
		return
	var cell := String(_ch_rows[ri].get("moves", ""))
	if cell.strip_edges() == "":
		return
	var out: PackedStringArray = []
	var clamped := 0
	for seg in cell.split(";", false):
		var s2 := seg.strip_edges()
		var ai := s2.find("@")
		var ci := s2.find(":")
		if ai >= 0 and ci > ai:
			var nm := s2.substr(0, ai).strip_edges()
			var span := _chara_clip_span(ri, str(ChapterData.split_chara_tag(nm)["base"]))
			var tk_s := s2.substr(ai + 1, ci - ai - 1).strip_edges()
			var tk2 := (tk_s.to_int() if tk_s.is_valid_int() else -1)
			if span.x >= 0 and tk2 >= 0 and (tk2 < span.x or tk2 >= span.y):
				var nt := clampi(tk2, span.x, maxi(span.y - 1, span.x))
				s2 = "%s@%d:%s" % [nm, nt, s2.substr(ci + 1)]
				clamped += 1
		out.append(s2)
	if clamped > 0:
		_ch_rows[ri]["moves"] = ";".join(out)
		if _tl_canvas != null:
			_tl_canvas.set_rows(_ch_rows)
		if _kf_box != null:
			_refresh_kf()
		_set_status("已钳 %d 条运动到角色片段区间（运动不越过片段左右侧）" % clamped)

## 【m198】该角色 chara_clips 覆盖区间 [first, last)（帧）——无搭载片段=(-1,-1)
func _chara_clip_span(ri: int, base: String) -> Vector2i:
	var first := -1
	var last := -1
	if ri < 0 or ri >= _ch_rows.size():
		return Vector2i(-1, -1)
	for cc2 in ChapterData.parse_chara_clips(str(_ch_rows[ri].get("chara_clips", ""))):
		if str(ChapterData.split_chara_tag(str(cc2["chara"]))["base"]) != base:
			continue
		var ct2: int = int(cc2["tick"])
		var cl2: int = int(cc2.get("len", -1))
		if cl2 <= 0:
			cl2 = int(_clip_lengths_map().get(str(cc2["clip"]), 100)) * ChapterData.TICK_FRAMES
		first = (mini(first, ct2) if first >= 0 else ct2)
		last = (maxi(last, ct2 + maxi(cl2, 1)) if last >= 0 else ct2 + maxi(cl2, 1))
	return Vector2i(first, last)

func _tl_on_moves_moved(ri: int, mv_name: String, old_tick: int, new_tick: int) -> void:
	## 【m154 #10】关键帧拖动写回 moves（段前缀"名@旧tick:"→"名@新tick:"——phy/ctrl 修饰保留）
	## 【m198 作者令】菱形拖动钳到角色片段区间（放置不越界——写回前钳）
	if ri < 0 or ri >= _ch_rows.size():
		return
	var mv_span: Vector2i = _chara_clip_span(ri, mv_name)
	var final_t := new_tick
	if mv_span.x >= 0:
		final_t = clampi(new_tick, mv_span.x, maxi(mv_span.y - 1, mv_span.x))
	var raw := str(_ch_rows[ri].get("moves", ""))
	var out: PackedStringArray = []
	for seg in raw.split(";", false):
		var s2 := seg.strip_edges()
		var ai := s2.find("@")
		var ci := s2.find(":")
		if ai >= 0 and ci > ai:
			var nm := s2.substr(0, ai).strip_edges()
			var tk2 := int(s2.substr(ai + 1, ci - ai - 1).strip_edges()) if s2.substr(ai + 1, ci - ai - 1).strip_edges().is_valid_int() else -1
			if nm == mv_name and tk2 == old_tick:
				s2 = "%s@%d:%s" % [nm, final_t, s2.substr(ci + 1)]
		out.append(s2)
	_ch_rows[ri]["moves"] = ";".join(out)
	_tl_canvas.set_rows(_ch_rows)
	if final_t != new_tick:
		_set_status("已钳到 %s 的角色片段区间 [%d,%d)——运动不越过片段左右侧" % [mv_name, mv_span.x, mv_span.y])
	else:
		_set_status("运动关键帧 %s 已移至 tick %d（章节页「保存」后落盘）" % [mv_name, final_t])

func _tl_on_anim_moved(ri: int, idx: int, old_tick: int, new_tick: int) -> void:
	## 【m191 点41 作者旧计划】动画关键帧拖动=char_anims 条目 tick 改写（格内 idx 定位——
	## 条目格式"角色:类型@tick:参数"·参数无分号=split 序稳定）
	if ri < 0 or ri >= _ch_rows.size():
		return
	var cell := str(_ch_rows[ri].get("char_anims", ""))
	var items := cell.split(";", false)
	if idx < 0 or idx >= items.size():
		return
	var t := items[idx].strip_edges()
	var c1 := t.find(":")
	if c1 <= 0:
		return
	var nm := t.substr(0, c1).strip_edges()
	var rest := t.substr(c1 + 1) ## 类型@tick:参数
	var at := rest.find("@")
	var c2 := rest.find(":")
	if at < 0 or c2 < at:
		return
	var ty := rest.substr(0, at).strip_edges()
	var arg := rest.substr(c2 + 1).strip_edges()
	items[idx] = "%s:%s@%d:%s" % [nm, ty, maxi(new_tick, 0), arg]
	_ch_rows[ri]["char_anims"] = ";".join(items)
	_tl_canvas.set_rows(_ch_rows)
	_set_status("动画关键帧 %s:%s 已移至 tick %d（章节页「保存」后落盘）" % [nm, ty, maxi(new_tick, 0)])

func _tl_on_anim_selected(ri: int, idx: int, tick: int) -> void:
	## 【m191 点41】动画菱形点选=状态提示（右坞编辑随后续批）
	if ri < 0 or ri >= _ch_rows.size():
		return
	var items := str(_ch_rows[ri].get("char_anims", "")).split(";", false)
	if idx < 0 or idx >= items.size():
		return
	_set_status("已选动画关键帧：%s（tick %d）——拖动改 tick；动画编辑=右坞随后续批" % [items[idx].strip_edges(), tick])

func _tl_on_edit_mode_changed(on: bool, ri: int) -> void:
	## 【m194 作者流程定稿】进出章节剪辑=中央两态切换（节点图⇄预览本体）
	## +【m193】预览画布锁定跟随该章
	_clip_set_mode("edit" if on else "chain")
	_cp_refresh()
	if on:
		_set_status("章节剪辑模式——中央=本章预览（播放头=章内帧）｜⏴ 返回按钮或双击 Esc=退出到关卡剪辑")

func _tl_on_music_dur(ri: int, dur: int) -> void:
	## 【m152 #6 追加】音乐条目结尾拖动=调整播放时长（章节属性 music_dur——表尾列）
	if ri < 0 or ri >= _ch_rows.size():
		return
	_ch_rows[ri]["music_dur"] = str(dur)
	_set_status("音乐播放时长已调至 %dtick（章节 %s）——章节页「保存」后落盘" % [dur, _ch_rows[ri].get("id", "")])

## =============================================================
## 【m171 轨道树一期写回（作者实现案批复——角色块平移/角色片段 tick+长度/
## 触发器旗 tick/背景换装点 tick/片段拖到角色轨=搭载）】
## =============================================================
func _tl_on_chara_moved(ri: int, chara_name: String, seg_i: int, old_enter: int, old_exit: int, new_enter: int) -> void:
	## 角色出场块拖动=出场/离场整体平移（时长不变；exit=-1 不离场只动出场）
	if ri < 0 or ri >= _ch_rows.size():
		return
	var d := new_enter - old_enter
	if d == 0:
		return
	var parts: PackedStringArray = String(_ch_rows[ri].get("chars", "")).split(";", false)
	if seg_i < 0 or seg_i >= parts.size():
		return
	var seg := parts[seg_i].strip_edges()
	var pp := seg.split(":")
	if pp.size() < 3 or pp[0].strip_edges() != chara_name:
		return
	pp[1] = str(maxi(new_enter, 0))
	if old_exit >= 0:
		pp[2] = str(maxi(old_exit + d, 0))
	parts[seg_i] = ":".join(pp)
	_ch_rows[ri]["chars"] = ";".join(parts)
	if _chain_cv != null:
		_chain_cv.set_rows(_ch_rows)
	_tl_canvas.set_rows(_ch_rows)
	_set_status("角色出场 %s 平移至 tick %d（章节页「保存」后落盘）" % [chara_name, maxi(new_enter, 0)])

func _cc_cell(entries: Array) -> String:
	## chara_clips 单元重建（角色:片段@tick[:长度];…——解析→序列化忠实回写）
	var parts: PackedStringArray = []
	for e in entries:
		var tail := ""
		if int(e.get("len", -1)) > 0:
			tail = ":%d" % int(e["len"])
		parts.append("%s:%s@%d%s" % [str(e["chara"]), str(e["clip"]), int(e["tick"]), tail])
	return ";".join(parts)

## —— 【m189 作者令】剪辑右坞「角色属性」（碰撞/HP 乘数/逻辑/指令——不用双击
## 弹窗；选中角色块自动切到本页填充该角色）——
var _cp_grid: GridContainer = null
var _cp_chara := ""
var _cp_ri := -1
var _cp_tag := ""
var _cp_mul_e: LineEdit = null

func _build_chara_props_tab() -> Control:
	var v := VBoxContainer.new()
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	var cap: Label = _shell_cls_v2.make_label("选中时间轴角色块=填充本页（该角色属性直改——碰撞/HP 乘数/逻辑/指令）", true, 10)
	cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(cap)
	var pick := OptionButton.new()
	for d in CharaDB.load_all():
		pick.add_item(str(d["Name"]))
		pick.set_item_metadata(pick.item_count - 1, str(d["Name"]))
	if _chara_current != "":
		for i in pick.item_count:
			if str(pick.get_item_metadata(i)) == _chara_current:
				pick.select(i)
				break
	pick.item_selected.connect(func(i: int): _cp_fill(str(pick.get_item_metadata(i))))
	v.add_child(pick)
	_cp_grid = GridContainer.new()
	_cp_grid.columns = 2
	_cp_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cp_grid.add_theme_constant_override("h_separation", 8)
	v.add_child(_cp_grid)
	if _chara_current != "":
		_cp_fill(_chara_current)
	## chars 条目 HP 乘数（当前章该角色——第 8 位）
	var mul_lab: Label = _shell_cls_v2.make_label("本章 chars HP 乘数（该角色条目第 8 位·空=1）", true, 10)
	mul_lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mul_lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(mul_lab)
	_cp_mul_e = LineEdit.new()
	_cp_mul_e.placeholder_text = "1"
	_cp_mul_e.text_submitted.connect(func(t: String): _cp_mul_save(t))
	_cp_mul_e.focus_exited.connect(func(): _cp_mul_save(_cp_mul_e.text))
	v.add_child(_cp_mul_e)
	if _tl_canvas != null and not _tl_canvas.chara_selected.is_connected(_on_chara_sel_props):
		_tl_canvas.chara_selected.connect(_on_chara_sel_props)
	return v

func _on_chara_sel_props(_ri: int, chara_name: String, _seg: int) -> void:
	## 【m189】选中角色块=自动切「角色属性」页+填充
	if _clip_dock_tabs != null:
		for i in _clip_dock_tabs.get_tab_count():
			if str(_clip_dock_tabs.get_tab_title(i)) == "角色属性":
				_clip_dock_tabs.current_tab = i
				break
	_cp_fill(ChapterData.split_chara_tag(chara_name)["base"])

func _cp_fill(chara_name: String) -> void:
	## 角色属性字段填充（碰撞/HP0/逻辑指令——CharaDB 直改写回）
	if _cp_grid == null:
		return
	_cp_chara = chara_name
	for c in _cp_grid.get_children():
		_cp_grid.remove_child(c)
	var row := CharaDB.get_by_name(chara_name)
	for fd in [["Determine", "判定半径(px)"], ["Hit_Shape", "受击形状 circle/box"], ["Hit_Scale", "受击规格倍乘"], ["HP0", "初始HP(10,20,10 或单值)"],
			["main_evs", "主机弹幕逻辑"], ["sub_evs", "僚机弹幕逻辑"], ["skill_evs", "能力逻辑"], ["spell_evs", "符卡逻辑"]]:
		var l := Label.new()
		l.text = fd[0]
		l.tooltip_text = fd[1]
		l.add_theme_color_override("font_color", _shell_cls_v2.C_TEXT_DIM)
		_cp_grid.add_child(l)
		var e := LineEdit.new()
		e.text = str(row.get(fd[0], "")) if not row.is_empty() else ""
		e.custom_minimum_size = Vector2(70, 0)
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var col: String = fd[0]
		e.text_submitted.connect(func(t: String): _chara_field_save(col, t))
		e.focus_exited.connect(func(): _chara_field_save(col, e.text))
		_cp_grid.add_child(e)
	_cp_mul_refresh()

func _cp_mul_refresh() -> void:
	## 当前章选中角色条目的 hp_mul 回填
	if _cp_mul_e == null:
		return
	_cp_mul_e.text = ""
	if _trig_sel < 0 or _trig_sel >= _ch_rows.size():
		return
	for ce in ChapterData.parse_char_entries(String(_ch_rows[_trig_sel].get("chars", ""))):
		if str(ce["base"]) == _cp_chara:
			var hm: float = float(ce.get("hp_mul", 1.0))
			_cp_mul_e.text = "" if is_equal_approx(hm, 1.0) else str(hm)
			_cp_ri = _trig_sel
			_cp_tag = str(ce["name"])
			return

func _cp_mul_save(t: String) -> void:
	## chars 条目第 8 位 hp_mul 写回（该角色全条目统一倍乘——实例共享属性）
	if _cp_chara == "" or _trig_sel < 0 or _trig_sel >= _ch_rows.size():
		return
	var val := t.strip_edges()
	var mul := 1.0
	if val != "" and val.is_valid_float() and val.to_float() > 0.0:
		mul = val.to_float()
	var entries := ChapterData.parse_char_entries(String(_ch_rows[_trig_sel].get("chars", "")))
	var changed := false
	for ce in entries:
		if str(ce["base"]) == _cp_chara:
			ce["hp_mul"] = mul
			changed = true
	if not changed:
		_set_status("⚠ 本章 chars 无角色 %s（HP 乘数无处写——先拖角色出场）" % _cp_chara)
		return
	var parts: PackedStringArray = []
	for ce in entries:
		parts.append("%s:%d:%d:%d,%d:%s:%s:%s:%s" % [str(ce["name"]), int(ce["enter"]), int(ce["exit"]),
			int((ce["pos"] as Vector2).x), int((ce["pos"] as Vector2).y), str(ce["move"]),
			str(int(ce.get("timeout", -1))), "1" if int(ce.get("looping", 0)) == 1 else "",
			"" if is_equal_approx(float(ce.get("hp_mul", 1.0)), 1.0) else str(ce["hp_mul"])])
	_ch_rows[_trig_sel]["chars"] = ";".join(parts)
	if _tl_canvas != null:
		_tl_canvas.set_rows(_ch_rows)
	_set_status("HP 乘数 %s=%s 已写回本章 chars 条目（出场/复活血量×倍乘）" % [_cp_chara, "1" if is_equal_approx(mul, 1.0) else str(mul)])

## 【m189 作者令】单个运动事件拖到角色行=该角色 moves phy 编排条目（运动=速度
## 语义与内核 phy 同源——x/y/speed 直转 phy(x,y,speed)；预览/实机同一 moves_tick
## 消费者；运动事件=独立资产·用户在剪辑中自行编排分组）
func _tl_on_motion_dropped(ri: int, motion_name: String, tick: int, chara_name: String = "") -> void:
	## 【m193】chara_name=落点角色行（拖给谁编谁——此前恒写首个角色行=拖给 B 编到 A）
	if ri < 0 or ri >= _ch_rows.size() or motion_name == "":
		return
	var vx := "0"
	var vy := "0"
	var spd := "1"
	var mtxt: String = ""
	var rp := ContentFS.rpath("gameAssetBase/chara/motion/" + motion_name + ".thx")
	if rp != "" and FileAccess.file_exists(rp):
		mtxt = FileAccess.get_file_as_string(rp)
	else:
		var kp := THXKit.kpath("res://addons/thx_gamekit/data/chara/motion").path_join(motion_name + ".thx")
		if FileAccess.file_exists(kp):
			mtxt = FileAccess.get_file_as_string(kp)
	if mtxt != "":
		var md = (load(THXKit.kpath("res://addons/thx_gamekit/core/flow/motion_data.gd")) as GDScript).parse_thx(mtxt)
		if md != null:
			vx = str(md.get("x")) if str(md.get("x")).strip_edges() != "" else "0"
			vy = str(md.get("y")) if str(md.get("y")).strip_edges() != "" else "0"
			spd = str(md.get("speed")) if str(md.get("speed")).strip_edges() != "" else "1"
	var cn := str(chara_name).strip_edges()
	if cn == "":
		for vr in _tl_canvas._vrows: ## 兼容回落（无落点行信息=首行——旧行为）
			if str(vr.get("kind")) == "chara":
				cn = str(vr["name"])
				break
	if cn == "":
		return
	## 【m198 作者令：角色运动不能放置在超过角色片段长度的区域】拖入 tick 钳到
	## 该角色 chara_clips 覆盖区间（与内核/预览冻结门同口径；无搭载片段=不钳）
	var clamped_note := ""
	var cn_base: String = str(ChapterData.split_chara_tag(cn)["base"])
	var span: Vector2i = _chara_clip_span(ri, cn_base)
	var place_t := maxi(tick, 0)
	if span.x >= 0:
		place_t = clampi(place_t, span.x, maxi(span.y - 1, span.x))
		if place_t != maxi(tick, 0):
			clamped_note = "（已钳到 %s 的角色片段区间 [%d,%d)——运动不越过片段左右侧）" % [cn_base, span.x, span.y]
	## 【m190 专项】引用注解 |m=运动名（内核忽略·引用面板反查该角色用过的运动事件）
	var entry := "%s@%d:phy(%s,%s,%s)|m=%s" % [cn, place_t, vx, vy, spd, motion_name]
	var cur := String(_ch_rows[ri].get("moves", ""))
	_ch_rows[ri]["moves"] = (cur + ";" if cur != "" else "") + entry
	if _tl_canvas != null:
		_tl_canvas.set_rows(_ch_rows)
	if _kf_box != null:
		_refresh_kf()
	_set_status("已编排运动事件 %s → %s@%d phy(%s,%s,%s)（moves·运动=编排事件）%s" % [motion_name, cn, place_t, vx, vy, spd, clamped_note])

## 【m187 作者令】选中角色运动关键帧=仅右坞跳转运动数据界面（不换主页面——
## 运动数据编辑本体=位置页右侧竖框七字段；此处=编排视角定位）
func _tl_on_kf_selected(ri: int, mv_name: String, tick: int) -> void:
	if _clip_dock_tabs != null:
		for i in _clip_dock_tabs.get_tab_count():
			if str(_clip_dock_tabs.get_tab_title(i)) == "运动走向":
				_clip_dock_tabs.current_tab = i
				break
	_trig_sel = ri
	if _kf_pick != null and ri >= 0 and ri < _kf_pick.item_count:
		_kf_pick.select(ri)
	_refresh_kf()
	_set_status("已选中运动关键帧 %s@%d——右坞「运动走向」=本章编排视角（运动数据编辑=位置页右侧竖框）" % [mv_name, tick])

func _tl_on_cclip_moved(ri: int, chara: String, clip: String, old_tick: int, new_tick: int) -> void:
	## 【m198b】片段块拖动→moves 主动清钳
	## 角色片段子轨拖动=锚定 tick（长度保留）
	if ri < 0 or ri >= _ch_rows.size():
		return
	var entries := ChapterData.parse_chara_clips(String(_ch_rows[ri].get("chara_clips", "")))
	var changed := false
	for e in entries:
		if str(e["chara"]) == chara and str(e["clip"]) == clip and int(e["tick"]) == old_tick:
			e["tick"] = maxi(new_tick, 0)
			changed = true
	if not changed:
		return
	_ch_rows[ri]["chara_clips"] = _cc_cell(entries)
	_tl_canvas.set_rows(_ch_rows)
	_clamp_moves_to_spans(ri)
	_set_status("角色片段 %s→%s 已锚定至 tick %d（章节页「保存」后落盘）" % [chara, clip, maxi(new_tick, 0)])

func _tl_on_cclip_len(ri: int, chara: String, clip: String, tick: int, len_ticks: int) -> void:
	## 【m198b】长度改→moves 主动清钳
	## 角色片段右缘拖长度（:len——宿主按此截断播放；=自身长度等长时可回 -1 缺省）
	if ri < 0 or ri >= _ch_rows.size():
		return
	var entries := ChapterData.parse_chara_clips(String(_ch_rows[ri].get("chara_clips", "")))
	var changed := false
	for e in entries:
		if str(e["chara"]) == chara and str(e["clip"]) == clip and int(e["tick"]) == tick:
			e["len"] = maxi(len_ticks, 1)
			changed = true
	if not changed:
		return
	_ch_rows[ri]["chara_clips"] = _cc_cell(entries)
	_tl_canvas.clip_lengths = _clip_lengths_map()
	_tl_canvas.set_rows(_ch_rows)
	_clamp_moves_to_spans(ri)
	_set_status("角色片段 %s→%s 长度已定 %dtick（章节页「保存」后落盘）" % [chara, clip, maxi(len_ticks, 1)])

func _tl_on_trig_moved(ri: int, scope: String, idx: int, old_tick: int, new_tick: int) -> void:
	## 触发器旗拖动=改写条目首个两位数字（与画布摆放同一约定——精确编辑在章节页）
	if ri < 0 or ri >= _ch_rows.size():
		return
	var field := "local_triggers" if scope == "local" else "globe_triggers"
	var parts: PackedStringArray = String(_ch_rows[ri].get(field, "")).split(";", false)
	if idx < 0 or idx >= parts.size():
		return
	parts[idx] = _renum_nth(parts[idx], new_tick)
	_ch_rows[ri][field] = ";".join(parts)
	_tl_canvas.set_rows(_ch_rows)
	_set_status("触发器已移至 tick %d（%s·章节页「保存」后落盘）" % [maxi(new_tick, 0), field])

func _renum_nth(text: String, new_tick: int) -> String:
	## 【m176】只改写 chaptertime 条件数字（帧——内核 chaptertime=章内帧）；
	## 阈值常量/脚本内数字一律不动（外部审计 E-04/T-12）
	var re := RegEx.new()
	re.compile("chaptertime(\\s*(?:>=|<=|>|<|==|=)\\s*)(\\d+)")
	var m := re.search(text)
	if m == null:
		return text
	return text.substr(0, m.get_start(2)) + str(maxi(new_tick, 0)) + text.substr(m.get_end(2))

func _tl_on_bg_moved(ri: int, idx: int, old_tick: int, new_tick: int) -> void:
	## 背景换装点拖动=tick（名保留——单目无 @ 拖动即成 名@tick 换装列）
	if ri < 0 or ri >= _ch_rows.size():
		return
	var parts: PackedStringArray = String(_ch_rows[ri].get("background", "")).split(";", false)
	if idx < 0 or idx >= parts.size():
		return
	var nm := parts[idx]
	var ai := nm.find("@")
	if ai >= 0:
		nm = nm.substr(0, ai)
	parts[idx] = "%s@%d" % [nm.strip_edges(), maxi(new_tick, 0)]
	_ch_rows[ri]["background"] = ";".join(parts)
	_tl_canvas.set_rows(_ch_rows)
	_set_status("背景换装点已移至 tick %d（章节页「保存」后落盘）" % maxi(new_tick, 0))

func _tl_on_chara_selected(ri: int, chara_name: String, seg_i: int) -> void:
	var tg_s: Dictionary = ChapterData.split_chara_tag(chara_name)
	if str(tg_s["base"]) != _chara_current:
		_select_chara(str(tg_s["base"])) ## 【m176 B2 T-16 作者实锤】点角色块=切模特（运动预览/火力点图随动）
	_set_status("已选中角色出场 %s#%d（🗑 可删此条目·拖块=平移·模特已切至 %s）" % [chara_name, seg_i + 1, str(tg_s["base"])])

func _tl_on_chara_clip_dropped(ri: int, chara: String, clip: String, tick: int) -> void:
	## 【m198b】安放片段→moves 主动清钳（先运动后片段顺序残留根除）
	## 【m171 策划案"角色承接弹幕片段"】素材片段拖到角色轨行=搭载（chara_clips）
	if ri < 0 or ri >= _ch_rows.size() or chara == "" or clip == "":
		return
	var cur := String(_ch_rows[ri].get("chara_clips", ""))
	_ch_rows[ri]["chara_clips"] = (cur + ";" if cur != "" else "") + "%s:%s@%d" % [chara, clip, maxi(tick, 0)]
	_tl_canvas.clip_lengths = _clip_lengths_map()
	_tl_canvas.set_rows(_ch_rows)
	_clamp_moves_to_spans(ri)
	_set_status("已搭载 %s←%s@%d（角色片段子轨双击角色行展开查看——章节页「保存」后落盘）" % [chara, clip, maxi(tick, 0)])

func _tl_on_cclip_selected(_ri: int, chara: String, clip: String, tick: int) -> void:
	_set_status("已选中角色片段 %s→%s@%d（🗑 可删·拖块=tick·右缘拖=长度≤终止符·拖出章节横带=跨章搬家）" % [chara, clip, tick])

func _tl_on_cclip_moved_cross(src_ri: int, dst_ri: int, chara: String, clip: String, src_tick: int, dst_tick: int) -> void:
	## 【m198b】跨章搬家→源/目标章 moves 主动清钳
	## 【m172 作者令】角色片段拖出章节横带=搬家（源章摘除→目标章按新 tick 挂载·长度保留）
	if src_ri < 0 or src_ri >= _ch_rows.size() or dst_ri < 0 or dst_ri >= _ch_rows.size() or dst_ri == src_ri:
		return
	var len_keep := -1
	var src_entries := ChapterData.parse_chara_clips(String(_ch_rows[src_ri].get("chara_clips", "")))
	var kept: Array = []
	for e in src_entries:
		if str(e["chara"]) == chara and str(e["clip"]) == clip and int(e["tick"]) == src_tick:
			len_keep = int(e.get("len", -1))
			continue ## 摘除
		kept.append(e)
	_ch_rows[src_ri]["chara_clips"] = _cc_cell(kept)
	var dst_entries := ChapterData.parse_chara_clips(String(_ch_rows[dst_ri].get("chara_clips", "")))
	dst_entries.append({"chara": chara, "clip": clip, "tick": maxi(dst_tick, 0), "len": len_keep})
	_ch_rows[dst_ri]["chara_clips"] = _cc_cell(dst_entries)
	## 【m176 B2 E-03】目标章无该实例出场条目=自动补建（否则片段静默不发射）
	var has_char := false
	for seg in String(_ch_rows[dst_ri].get("chars", "")).split(";", false):
		if seg.split(":")[0].strip_edges() == chara:
			has_char = true
			break
	if not has_char:
		var entry := "%s:%d:-1:200,200:stay" % [chara, maxi(dst_tick, 0)]
		var cur := String(_ch_rows[dst_ri].get("chars", ""))
		_ch_rows[dst_ri]["chars"] = (cur + ";" if cur != "" else "") + entry
	_tl_canvas.clip_lengths = _clip_lengths_map()
	_tl_canvas.set_rows(_ch_rows)
	if _chain_cv != null:
		_chain_cv.set_rows(_ch_rows)
	_clamp_moves_to_spans(dst_ri)
	_clamp_moves_to_spans(src_ri)
	_set_status("角色片段 %s→%s 已跨章搬至 章节%s@%d%s（章节页「保存」后落盘）" % [chara, clip, str(_ch_rows[dst_ri].get("id", "?")), maxi(dst_tick, 0), "·目标章已自动建出场" if not has_char else ""])

func _tl_toggle_snap() -> void:
	if _tl_canvas == null:
		return
	_tl_canvas.snap_step = 10 if _tl_canvas.snap_step == 1 else 1
	_set_status("🧲 吸附：%s（对齐事件帧=10）" % ("开" if _tl_canvas.snap_step == 10 else "关"))

func _tl_del_sel_clip() -> void:
	if _tl_canvas == null:
		return
	## 【m173 作者令】角色出场条目点选优先（三套点选态——最近点选者生效；
	## 【m174 实例化】删实例=其搭载片段随删——不再"易手"给另一同名实例）
	if _tl_canvas._ch_sel_ri >= 0 and _tl_canvas._ch_sel_ri < _ch_rows.size():
		var ri_b: int = _tl_canvas._ch_sel_ri
		var seg_b: int = _tl_canvas._ch_sel_seg
		var nm_b: String = _tl_canvas._ch_sel_name
		var parts_b: PackedStringArray = String(_ch_rows[ri_b].get("chars", "")).split(";", false)
		if seg_b >= 0 and seg_b < parts_b.size():
			parts_b.remove_at(seg_b)
			_ch_rows[ri_b]["chars"] = ";".join(parts_b)
			var cc_b := ChapterData.parse_chara_clips(String(_ch_rows[ri_b].get("chara_clips", "")))
			var kept_b: Array = []
			var n_orphan := 0
			for e in cc_b:
				if str(e["chara"]) == nm_b:
					n_orphan += 1
					continue ## 实例的搭载片段随删
				kept_b.append(e)
			if n_orphan > 0:
				_ch_rows[ri_b]["chara_clips"] = _cc_cell(kept_b)
			_tl_canvas._ch_sel_ri = -1
			_tl_canvas._ch_sel_seg = -1
			_tl_canvas._ch_sel_name = ""
			if _chain_cv != null:
				_chain_cv.set_rows(_ch_rows)
			_tl_canvas.set_rows(_ch_rows)
			_set_status("已删角色出场条目 %s（含 %d 个搭载片段随删——章节页「保存」后落盘）" % [nm_b, n_orphan])
		else:
			_set_status("出场条目未找到（数据已变？）")
		return
	## 【m172】角色片段点选优先（画布两套点选态——最近点选者生效）
	if _tl_canvas._cc_sel_ri >= 0 and _tl_canvas._cc_sel_ri < _ch_rows.size():
		var ri_c: int = _tl_canvas._cc_sel_ri
		var cn_c: String = _tl_canvas._cc_sel_chara
		var cl_c: String = _tl_canvas._cc_sel_clip
		var tk_c: int = _tl_canvas._cc_sel_tick
		var entries := ChapterData.parse_chara_clips(String(_ch_rows[ri_c].get("chara_clips", "")))
		var kept2: Array = []
		var removed := false
		for e in entries:
			if str(e["chara"]) == cn_c and str(e["clip"]) == cl_c and int(e["tick"]) == tk_c:
				removed = true
				continue
			kept2.append(e)
		if removed:
			_ch_rows[ri_c]["chara_clips"] = _cc_cell(kept2)
			_tl_canvas._cc_sel_ri = -1
			_tl_canvas._cc_sel_chara = ""
			_tl_canvas._cc_sel_clip = ""
			_tl_canvas._cc_sel_tick = -1
			_tl_canvas.set_rows(_ch_rows)
			_set_status("已删角色片段 %s→%s@%d（章节页「保存」后落盘）" % [cn_c, cl_c, tk_c])
		else:
			_set_status("角色片段条目未找到（数据已变？）")
		return
	if _tl_canvas._clip_sel_ri < 0 or _tl_canvas._clip_sel_ri >= _ch_rows.size():
		_set_status("先点选一个片段块")
		return
	var ri: int = _tl_canvas._clip_sel_ri
	var nm: String = _tl_canvas._clip_sel_name
	var tk: int = _tl_canvas._clip_sel_tick
	var cur: PackedStringArray = String(_ch_rows[ri].get("entrance_clips", "")).split(";", false)
	var parts: PackedStringArray = []
	for seg in cur:
		var at := seg.find("@")
		var snm := seg.substr(0, at) if at >= 0 else seg
		var stk := seg.substr(at + 1).to_int() if at >= 0 else 0
		if not (snm == nm and stk == tk):
			parts.append(seg)
	_ch_rows[ri]["entrance_clips"] = ";".join(parts)
	_tl_canvas._clip_sel_ri = -1
	_tl_canvas.set_rows(_ch_rows)
	_set_status("已删片段 %s@%d（章节页「保存」后落盘）" % [nm, tk])

func _tl_zoom_out() -> void:
	_tl_set_zoom(_tl_zoom / 1.2)

func _tl_zoom_reset() -> void:
	_tl_set_zoom(0.35)

func _tl_zoom_in() -> void:
	_tl_set_zoom(_tl_zoom * 1.2)

func _tl_add_clip() -> void:
	## 【m155 A1】新建片段直达（片段管理在第二页签=发现性真因——作者令仔细看原因）
	_on_ws_selected("clip")
	_ws_pick("clip") ## 片段管理页签
	_on_clip_btn("新建")
	_set_status("已新建片段并在片段管理页选中——帧时间轴点选 tick 安放事件，「保存片段」落盘")

## 【m177 作者实锤"新建章节有时做不到"】统一出口：唯一 id（去重）+order 顺延+
## **全表面同步**（时间轴/块链/右坞章选/章节列表——此前两入口各刷一半=时灵时不灵）
func _ch_id_taken(id: String) -> bool:
	for r in _ch_rows:
		if str(r.get("id", "")) == id:
			return true
	return false

func _ch_max_order() -> int:
	var mx := 0
	for r in _ch_rows:
		mx = maxi(mx, int(float(str(r.get("order", "0")))))
	return mx

func _ch_create_now() -> void:
	var new_id := "chapter_%d" % [_ch_rows.size() + 1]
	var k := 1
	while _ch_id_taken(new_id):
		k += 1
		new_id = "chapter_%d_%d" % [_ch_rows.size() + 1, k]
	var row := {"id": new_id, "name": "新章节", "order": str(_ch_max_order() + 1),
		"transition": "next", "loop": "flow", "goto": "", "skip": "", "select": "", "fix": "",
		"music_plan": "", "music_track": "", "music_start": "", "enemypcs": "", "boss_data": "",
		"entrance_clips": "", "local_triggers": "", "globe_triggers": "", "background": "", "moves": "", "midboss": "",
		"chars": "", "chara_clips": "", "scripts": ""}
	_ch_rows.append(row)
	_tl_sync_rows()
	_set_status("已新建章节 %s（三入口同款·全表面已同步——「保存」后落盘）" % new_id)

func _tl_sync_rows() -> void:
	## 章节工作集变化的全表面同步（单一出口——两入口半刷=作者"时灵时不灵"根因）
	if _tl_canvas != null:
		_tl_canvas.clip_lengths = _clip_lengths_map()
		_tl_canvas.set_rows(_ch_rows)
	if _chain_cv != null:
		_chain_cv.set_rows(_ch_rows)
	if _chap_insp_pick != null and _chap_insp_pick.item_count != _ch_rows.size():
		_chap_insp_pick.clear()
		for i in _ch_rows.size():
			_chap_insp_pick.add_item("%s（%s）" % [_ch_rows[i].get("name", ""), _ch_rows[i].get("id", "")])
		_chap_insp_pick.select(_ch_rows.size() - 1)
		_refresh_chap_fields()
	if _trig_pick != null and _trig_pick.item_count != _ch_rows.size():
		_trig_pick.clear()
		for i_t in _ch_rows.size():
			_trig_pick.add_item("%s（%s）" % [_ch_rows[i_t].get("name", ""), _ch_rows[i_t].get("id", "")])
		if _trig_pick.item_count > 0:
			_trig_sel = clampi(_trig_sel, 0, _ch_rows.size() - 1)
			_trig_pick.select(_trig_sel)
		_refresh_trigger_list()
	if _ch_list != null:
		_ch_list.clear()
		for i in _ch_rows.size():
			var r: Dictionary = _ch_rows[i]
			_ch_list.add_item("%s（%s） 顺序%s %s/%s 片段[%s]" % [str(r.get("id", "")), str(r.get("name", "")),
				str(r.get("order", "")), str(r.get("transition", "")), str(r.get("loop", "")), str(r.get("entrance_clips", ""))])
		_ch_list.select(_ch_rows.size() - 1)
	if _ch_strip != null:
		_ch_strip.queue_redraw()
	## 【m184 合并】章属性检查器并入关卡剪辑右坞（第四标签）——章集变化时同步刷新
	## （合并前章坞独立建=建时数据即位；并入后坞常驻缓存·必须显式刷）
	if _ci2_grid != null:
		_refresh_ci2()

func _tl_add_chapter() -> void:
	_ch_create_now() ## 【m177】统一出口（唯一 id+全表面同步）

## —— 左坞素材库类别标签实装（m147：点击切换列表内容，双击跳转对应工作区）——
var _asset_mode := "纹理"
var _asset_cat_row: HFlowContainer = null

## 【m191 作者令】左坞素材库按工作区差异化：
## · 角色=选取模特角色+示范弹幕片段+角色材质贴图相关文件夹图片（不再全量纹理）
## · 弹幕=只展示弹幕素材库（像很久以前的版本那样）
## · 关卡剪辑=全部保留
## · 逻辑=只展示脚本库（gameAssetBase/scripts/*.script.json——一脚本一文件）
## · 场地=左坞暂时消去（作者征询后同意——场地页素材库无用途，背景素材需求
##   出现时再以"背景图"分类回归）
const _WS_ASSET_CATS := {
	"chara": ["角色", "片段", "角色贴图"],
	"danmaku": ["弹幕"],
	"clip": ["纹理", "音效", "弹幕", "片段", "符卡", "角色", "角色运动"],
	"logic": ["逻辑"],
}

func _rebuild_asset_cat_row(cats: Array) -> void:
	if _asset_cat_row == null:
		return
	for c in _asset_cat_row.get_children():
		_asset_cat_row.remove_child(c)
		c.queue_free()
	var cat_group := ButtonGroup.new()
	var cat_first := true
	for cat in cats:
		var cb := Button.new()
		cb.text = str(cat)
		cb.toggle_mode = true
		cb.button_group = cat_group
		cb.focus_mode = Control.FOCUS_NONE
		cb.custom_minimum_size = Vector2(0, 20)
		cb.add_theme_font_size_override("font_size", 11)
		cb.tooltip_text = "运动" if cat == "角色运动" else ""
		if cat == "角色运动":
			cb.tooltip_text = "角色运动文件（chara/motion 的 .thx 代码态·role=motion——begin_x/y/vanish/appear/x/y/speed）"
		elif cat == "角色贴图":
			cb.tooltip_text = "角色材质贴图（textures/chars 内核默认+用户目录——CharaTex 同源扫描）"
		elif cat == "逻辑":
			cb.tooltip_text = "流程脚本文件（gameAssetBase/scripts/*.script.json——一张图=一个脚本）"
		cb.pressed.connect(_asset_cat.bind(cat))
		if cat_first:
			cb.button_pressed = true
			cat_first = false
		_asset_cat_row.add_child(cb)

## 工作区→素材库换装（_on_ws_selected 挂钩——场地=左坞消去）
func _apply_ws_assets(ws: String) -> void:
	if _shell_v2 == null:
		return
	var left: VBoxContainer = _shell_v2.left_dock()
	if not _WS_ASSET_CATS.has(ws):
		left.visible = false
		return
	left.visible = true
	_rebuild_asset_cat_row(_WS_ASSET_CATS[ws])
	_asset_cat(str(_WS_ASSET_CATS[ws][0]))

func _asset_cat(cat: String) -> void:
	_asset_mode = cat
	_assets.clear()
	call_deferred("_asset_apply_used_marks") ## 【m155 A6】列表建完后统一标记（帧末——add_item 完成后）
	match cat:
		"纹理":
			_refresh_assets()
			_asset_cap.text = "材质（纹理）— %d 项" % _assets.item_count
		"弹幕":
			for i in events.size():
				_assets.add_item("▸ %s [%s]" % [events[i].event_name, events[i].tag])
				_assets.set_item_metadata(_assets.item_count - 1, i)
			_asset_cap.text = "弹幕事件— %d 项（双击跳转）" % _assets.item_count
		"片段":
			var seen := {}
			for cd3 in GameGlobals.editor_clips:
				_assets.add_item("▸ %s（%dtick）" % [cd3.clip_name, cd3.length_ticks])
				_assets.set_item_metadata(_assets.item_count - 1, cd3.clip_name) ## 【m151 拖出 payload 源】
				seen[cd3.clip_name] = true
			for k in THXKit.clips:
				if not seen.has(str(k)):
					_assets.add_item("▸ %s（%dtick）" % [str(k), THXKit.clips[k].length_ticks])
					_assets.set_item_metadata(_assets.item_count - 1, str(k)) ## 【m162②】兜底循环漏 metadata=拖入 null 实锤
			## 【m168 作者令】.thx 池分区（固定目录+模板库——双击/拖入=并入工作集·只要能用就能拖）
			_thx_pool.clear()
			for d8 in [_thx_export_dir(), THXKit.kpath("res://addons/thx_gamekit/data/clips_thx"),
					ContentFS.content_root().path_join("gameAssetBase/clips_thx")]:
				var da8 := DirAccess.open(ProjectSettings.globalize_path(d8))
				if da8 == null:
					continue
				da8.list_dir_begin()
				var f8 := da8.get_next()
				while f8 != "":
					if f8.to_lower().ends_with(".thx"):
						var p8: String = ProjectSettings.globalize_path(d8).path_join(f8)
						_assets.add_item("📥 %s" % f8.get_basename())
						_assets.set_item_metadata(_assets.item_count - 1, f8.get_basename())
						_thx_pool[f8.get_basename()] = p8
					f8 = da8.get_next()
			_asset_cap.text = "片段— %d 项（双击跳转片段管理；📥=.thx 子文件——双击/拖入时间轴=并入）" % _assets.item_count
		"符卡":
			for k in THXKit.spell_cards:
				_assets.add_item("▸ %s" % str(k))
			_asset_cap.text = "符卡— %d 项（双击跳转符卡页）" % _assets.item_count
		"角色":
			for d in CharaDB.load_all():
				_assets.add_item("▸ %s  %s" % [d["Name"], d["NameZH"]])
				_assets.set_item_metadata(_assets.item_count - 1, d["Name"])
			_asset_cap.text = "角色— %d 项（双击跳转角色工作区）" % _assets.item_count
		"角色运动":
			## 【m170 作者策划案"角色剪辑·角色本身的运动"·m172 改名"角色运动"·m186 修复=match 键同步（此前分类永不命中=素材库空）】
			## 运动文件=chara/motion 的 .thx 代码态（role=motion）——扫描固定导出目录+内核/内容侧 chara/motion
			_thx_pool.clear()
			var scan_dirs9 := [THXKit.kpath("res://addons/thx_gamekit/data/chara/motion"),
				_thx_export_dir()] ## 【m179 B5 二期 E-07】固定导出目录（user:// 双环境可靠——裸 res 相对路径漏文件）
			## 【m175 ⑥断点修复】content 项目池走 ContentFS（与 motion_panel 写入同语义——
			## 此前 globalize 相对路径扫描漏文件=素材库看不见）
			for f11 in ContentFS.list_dir("gameAssetBase/chara/motion"):
				if str(f11).to_lower().ends_with(".thx"):
					## 【m190 AT1 破案】content 池文件**直读直列**（此前 rp11=文件路径被
					## 当目录 open=null→continue——content 池事件永不显示=素材库老样子真因）
					var rp11 := ContentFS.rpath("gameAssetBase/chara/motion/" + str(f11))
					if rp11 != "" and FileAccess.file_exists(rp11):
						var txt11 := FileAccess.get_file_as_string(rp11)
						var md11 = (load(THXKit.kpath("res://addons/thx_gamekit/core/flow/motion_data.gd")) as GDScript).parse_thx(txt11)
						var summ11 := "?"
						if md11 != null:
							summ11 = "begin(%s,%s) x=%s y=%s spd=%s%s" % [md11.begin_x if md11.begin_x != "" else "继承",
								md11.begin_y if md11.begin_y != "" else "继承", md11.x, md11.y, md11.speed,
								"｜vanish/appear" if md11.vanish != "" or md11.appear != "" else ""]
						_assets.add_item("▸ %s（%s）" % [str(f11).get_basename(), summ11])
						_assets.set_item_metadata(_assets.item_count - 1, rp11)
			for d9 in scan_dirs9:
				var da9 := DirAccess.open(d9)
				if da9 == null:
					continue
				da9.list_dir_begin()
				var f9 := da9.get_next()
				while f9 != "":
					if f9.to_lower().ends_with(".thx"):
						var txt9 := FileAccess.get_file_as_string(d9.path_join(f9))
						var md = (load(THXKit.kpath("res://addons/thx_gamekit/core/flow/motion_data.gd")) as GDScript).parse_thx(txt9) ## 【m170】load 式（类缓存免疫——m126 范式）
						var summ := "?"
						if md != null:
							summ = "begin(%s,%s) x=%s y=%s spd=%s%s" % [md.begin_x if md.begin_x != "" else "继承",
								md.begin_y if md.begin_y != "" else "继承", md.x, md.y, md.speed,
								"｜vanish/appear" if md.vanish != "" or md.appear != "" else ""]
						_assets.add_item("▸ %s（%s）" % [f9.get_basename(), summ])
						_assets.set_item_metadata(_assets.item_count - 1, d9.path_join(f9))
					f9 = da9.get_next()
			## 【m190 专项·分离定稿】纯独立运动事件列表（轨资产概念退役——分组=剪辑
			## 编排 moves phy；旧 motion_track 池文件不再显示，可手动删）
			_asset_cap.text = "角色运动— %d 项（独立运动事件——拖到剪辑时间轴角色行=moves 编排条目；拖到位置页运动轨=参考轨挂段）" % _assets.item_count
		"角色贴图":
			## 【m191 作者令】角色页素材库=仅角色材质贴图相关文件夹图片
			## （THXKit.content_scan_dirs("chara_tex") 同源扫描——内核默认
			## textures/chars+用户目录；res:// 域走 ContentFS——m129e 教训）
			var seen_ct := {}
			for d_ct in THXKit.content_scan_dirs("chara_tex"):
				if str(d_ct).begins_with("res://"):
					var rel_ct: String = str(d_ct).trim_prefix("res://")
					for f_ct in ContentFS.list_dir(rel_ct):
						if str(f_ct).to_lower().ends_with(".png") and not seen_ct.has(str(f_ct).get_basename().to_lower()):
							seen_ct[str(f_ct).get_basename().to_lower()] = true
							_assets.add_item("▸ %s" % str(f_ct).get_basename())
							_assets.set_item_metadata(_assets.item_count - 1, ContentFS.rpath(rel_ct.path_join(str(f_ct))))
				else:
					var da_ct := DirAccess.open(str(d_ct))
					if da_ct == null:
						continue
					da_ct.list_dir_begin()
					var f2_ct := da_ct.get_next()
					while f2_ct != "":
						if f2_ct.to_lower().ends_with(".png") and not seen_ct.has(f2_ct.get_basename().to_lower()):
							seen_ct[f2_ct.get_basename().to_lower()] = true
							_assets.add_item("▸ %s" % f2_ct.get_basename())
							_assets.set_item_metadata(_assets.item_count - 1, str(d_ct).path_join(f2_ct))
						f2_ct = da_ct.get_next()
			_asset_cap.text = "角色贴图— %d 项（textures/chars 角色材质——CharaTex 同源扫描）" % _assets.item_count
		"逻辑":
			## 【流程 F1·批复 10】一脚本一文件：列出 gameAssetBase/scripts/*.script.json
			for sn in FlowScriptStore.list_names():
				var sc_lg: FlowScript = FlowScriptStore.load_script(sn)
				var tag_lg: String = (str(PresetTriggers.LEVEL_NAMES[sc_lg.level()]) + "级") if sc_lg != null else "错"
				_assets.add_item("▸ %s  [%s]" % [sn, tag_lg])
				_assets.set_item_metadata(_assets.item_count - 1, sn)
			_asset_cap.text = "流程脚本— %d 项（双击编辑）" % _assets.item_count
		_:
			_asset_cap.text = "音效—（空——内容库未提供音效库）"

func _on_asset_cat_activated(idx: int) -> void:
	if _asset_mode == "弹幕" and idx < events.size():
		_on_ws_selected("danmaku")
		_select(idx)
	elif _asset_mode == "片段":
		_on_ws_selected("clip")
		_ws_pick("clip") ## 【m156 A1 根因②】素材库双击只回默认剪辑预览页——补切片段管理页
		## 【m157 A1 锦上添花】双击=加载该片段（选中+详情立即出现——修改已有片段）
		var cn := str(_assets.get_item_metadata(idx))
		for ci in GameGlobals.editor_clips.size():
			if str(GameGlobals.editor_clips[ci].clip_name) == cn:
				_clip_sel = ci
				_clip_rsel = ci
				break
		_refresh_clip_list()
		_refresh_clip_detail()
	elif _asset_mode == "符卡":
		_on_ws_selected("danmaku")
		_ws_pick("spell")
	elif _asset_mode == "角色":
		if idx < _assets.item_count:
			_select_chara(str(_assets.get_item_metadata(idx)).split("  ")[0])
			_on_ws_selected("chara")
	elif _asset_mode == "逻辑":
		## 【流程 F1】双击脚本文件=跳逻辑工作区并载入该脚本
		var sn_lg := str(_assets.get_item_metadata(idx))
		_on_ws_selected("logic")
		_ng_load_script(sn_lg)

func _tl_tool_stub(tname: String) -> void:
	_set_status("【%s】随剪辑批二段接线（当前选中与播放头已可用）" % tname)

func _tl_on_pick_chapter(idx: int) -> void:
	_trig_sel = idx
	if _trig_pick != null and idx < _trig_pick.item_count:
		_trig_pick.select(idx)
	_refresh_trigger_list()
	if _chap_insp_pick != null and idx < _chap_insp_pick.item_count:
		_chap_insp_pick.select(idx)
		_refresh_chap_fields()

## —— 右坞三标签（片段属性｜运动走向｜触发器——批复③各自独立标签页）——
func _build_clip_right_dock() -> Control:
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_clip_dock_tabs = tabs ## 【m187】引用化（运动关键帧选中→跳「运动走向」页）
	## —— 片段属性 ——
	var pa := VBoxContainer.new()
	pa.name = "片段属性"
	pa.add_theme_constant_override("separation", 4)
	_clip_prop_pick = OptionButton.new()
	for i in GameGlobals.editor_clips.size():
		_clip_prop_pick.add_item(str(GameGlobals.editor_clips[i].clip_name))
	_clip_prop_pick.item_selected.connect(_clip_prop_pick_changed)
	pa.add_child(_clip_prop_pick)
	var pinfo := VBoxContainer.new()
	pinfo.name = "Info"
	pa.add_child(pinfo)
	var mg := Button.new()
	mg.text = "打开片段管理（完整编辑）"
	mg.pressed.connect(_clip_prop_manage)
	pa.add_child(mg)
	tabs.add_child(pa)
	## —— 运动走向（【m166 A4 作者排查令重构】策划案运动=moves=章节维度——
	## 旧版挂片段事件位=名不符+只读不刷新+remove_child 泄漏）——
	var kf := VBoxContainer.new()
	kf.name = "运动走向"
	kf.add_theme_constant_override("separation", 4)
	_kf_pick = OptionButton.new()
	for i in _ch_rows.size():
		_kf_pick.add_item("%s（%s）" % [_ch_rows[i].get("name", ""), _ch_rows[i].get("id", "")])
	_kf_pick.item_selected.connect(func(_i: int): _refresh_kf())
	kf.add_child(_kf_pick)
	_kf_box = VBoxContainer.new()
	_kf_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	kf.add_child(_shell_cls_v2.make_label("moves 关键帧（名@tick:目标点｜弯曲点·phy(x速度式,y速度式)=积分段）+chars 出场位——时间轴金菱形=拖动编辑", true, 10))
	kf.add_child(_kf_box)
	tabs.add_child(kf)
	## —— 触发器 / 脚本挂载（【流程 F1·批复 6/9】关卡挂载 UI 放关卡剪辑旁边 + 章节挂载 + 旧格式只读与一键迁移）——
	## 右坞外层本身已是 ScrollContainer——切勿再套内层 ScrollContainer（否则 TabContainer min.y=0 塌缩空白！）
	var tr := VBoxContainer.new()
	tr.name = "触发器"
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.add_theme_constant_override("separation", 4)
	## ① 关卡脚本挂载（批复 6：对所有章节生效，存内核 cfg level_scripts）
	var lv_head := HBoxContainer.new()
	lv_head.add_theme_constant_override("separation", 2)
	var lv_lbl: Label = _shell_cls_v2.make_label("关卡脚本（全关卡）", false, 11)
	lv_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv_head.add_child(lv_lbl)
	var go_logic := Button.new()
	go_logic.text = "打开节点图"
	go_logic.focus_mode = Control.FOCUS_NONE
	go_logic.add_theme_font_size_override("font_size", 10)
	go_logic.pressed.connect(func(): _on_ws_selected("logic"))
	lv_head.add_child(go_logic)
	tr.add_child(lv_head)
	var lv_add_row := HBoxContainer.new()
	lv_add_row.add_theme_constant_override("separation", 2)
	_trig_level_pick = OptionButton.new()
	_trig_level_pick.clip_text = true
	_trig_level_pick.fit_to_longest_item = false
	_trig_level_pick.add_theme_font_size_override("font_size", 11)
	_trig_level_pick.custom_minimum_size = Vector2(90, 0)
	_trig_level_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv_add_row.add_child(_trig_level_pick)
	var lv_add_btn := Button.new()
	lv_add_btn.text = "+挂载"
	lv_add_btn.focus_mode = Control.FOCUS_NONE
	lv_add_btn.add_theme_font_size_override("font_size", 11)
	lv_add_btn.pressed.connect(func():
		if _trig_level_pick.item_count == 0:
			_set_status("暂无可用脚本——先到「逻辑」工作区新建并保存脚本")
			return
		var sn := str(_trig_level_pick.get_item_metadata(_trig_level_pick.selected))
		var err := _mount_level_script(sn)
		_set_status("已挂载关卡脚本「%s」（已落盘）" % sn if err == "" else err))
	lv_add_row.add_child(lv_add_btn)
	tr.add_child(lv_add_row)
	_trig_level_list = VBoxContainer.new()
	_trig_level_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trig_level_list.add_theme_constant_override("separation", 2)
	tr.add_child(_trig_level_list)
	tr.add_child(HSeparator.new())
	## ② 章节脚本挂载（当前选中章节的 scripts 列——含等级规则校验）
	tr.add_child(_shell_cls_v2.make_label("章节脚本（本章节）", false, 11))
	_trig_pick = OptionButton.new()
	_trig_pick.clip_text = true
	_trig_pick.fit_to_longest_item = false
	_trig_pick.add_theme_font_size_override("font_size", 11)
	_trig_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in _ch_rows.size():
		_trig_pick.add_item("%s（%s）" % [_ch_rows[i].get("name", ""), _ch_rows[i].get("id", "")])
	_trig_pick.item_selected.connect(_trig_pick_changed)
	tr.add_child(_trig_pick)
	var ch_add_row := HBoxContainer.new()
	ch_add_row.add_theme_constant_override("separation", 2)
	_trig_chap_pick = OptionButton.new()
	_trig_chap_pick.clip_text = true
	_trig_chap_pick.fit_to_longest_item = false
	_trig_chap_pick.add_theme_font_size_override("font_size", 11)
	_trig_chap_pick.custom_minimum_size = Vector2(90, 0)
	_trig_chap_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch_add_row.add_child(_trig_chap_pick)
	var ch_add_btn := Button.new()
	ch_add_btn.text = "+挂载"
	ch_add_btn.focus_mode = Control.FOCUS_NONE
	ch_add_btn.add_theme_font_size_override("font_size", 11)
	ch_add_btn.pressed.connect(func():
		if _trig_chap_pick.item_count == 0:
			_set_status("暂无可用脚本——先到「逻辑」工作区新建并保存脚本")
			return
		var sn := str(_trig_chap_pick.get_item_metadata(_trig_chap_pick.selected))
		var err := _mount_chapter_script(_trig_sel, sn)
		_set_status("已挂载章节脚本「%s」——章节页「保存」后落盘" % sn if err == "" else err))
	ch_add_row.add_child(ch_add_btn)
	tr.add_child(ch_add_row)
	_trig_chap_list = VBoxContainer.new()
	_trig_chap_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trig_chap_list.add_theme_constant_override("separation", 2)
	tr.add_child(_trig_chap_list)
	tr.add_child(HSeparator.new())
	## ③ 旧格式文本触发器（批复 9：只读兼容展示 + 一键迁移为脚本）
	var leg_head := HBoxContainer.new()
	leg_head.add_theme_constant_override("separation", 2)
	var leg_lbl: Label = _shell_cls_v2.make_label("旧文本触发器（只读）", true, 10)
	leg_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leg_head.add_child(leg_lbl)
	var mig_btn := Button.new()
	mig_btn.text = "迁移为脚本"
	mig_btn.focus_mode = Control.FOCUS_NONE
	mig_btn.add_theme_font_size_override("font_size", 10)
	mig_btn.tooltip_text = "把本章 local_triggers / globe_triggers 迁移为 gameAssetBase/scripts/*.script.json 并自动挂载（批复 9）"
	mig_btn.pressed.connect(func():
		var res := _trig_migrate_chapter(_trig_sel)
		_set_status(str(res.get("msg", ""))))
	leg_head.add_child(mig_btn)
	tr.add_child(leg_head)
	var scope_o := OptionButton.new()
	scope_o.clip_text = true
	scope_o.fit_to_longest_item = false
	scope_o.add_theme_font_size_override("font_size", 11)
	scope_o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scope_o.add_item("旧局部（local_triggers）")
	scope_o.add_item("旧全局（globe_triggers）")
	scope_o.tooltip_text = "旧格式作用域——局部章节：local_triggers（迁出为 l_* 挂章节）；全局章节：globe_triggers（globe_ 前缀语义，迁出为 g_*/stage/settle 挂关卡）"
	scope_o.item_selected.connect(func(i: int):
		_trig_scope = i
		_refresh_trigger_list())
	tr.add_child(scope_o)
	_trig_list = VBoxContainer.new()
	_trig_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trig_list.add_theme_constant_override("separation", 2)
	tr.add_child(_trig_list)
	tr.add_child(_shell_cls_v2.make_label("章节挂载随章节页「保存」落盘；关卡挂载即时落盘内核 cfg。", true, 10))
	tabs.add_child(tr)
	## 【m184 作者令·三催】关卡剪辑合并——章节属性检查器并入本右坞（原"关卡"
	## 工作区撤除·章节数据页同区——章节编辑不再跨工作区）
	var chp := _build_chapter_insp2()
	chp.name = "章节属性"
	tabs.add_child(chp)
	## 【m189 作者令】右坞「角色属性」——修改片段与角色属性（碰撞/HP 乘数/逻辑/
	## 指令——原双击弹窗内容直入右坞；选中角色块自动切到本页）
	var cpt := _build_chara_props_tab()
	cpt.name = "角色属性"
	tabs.add_child(cpt)
	_refresh_clip_prop()
	_refresh_trigger_list()
	## 【m199 作者令】右坞"UI 显示不全"：五个标签页标题在 270px 坞宽内放不下（TabContainer
	## 自带标签条溢出=只显两个+翻页箭头）——改**等分坞宽的自绘标签头**（11 号字·五页全显）；
	## 容器自带标签条隐藏；current_tab 语义不变（tab_changed 双向同步·外部跳转照旧）
	tabs.tabs_visible = false
	var wrap := VBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 4)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 2)
	wrap.add_child(head)
	var tgroup := ButtonGroup.new()
	for ti in tabs.get_tab_count():
		var tb := Button.new()
		tb.text = tabs.get_tab_title(ti)
		tb.toggle_mode = true
		tb.button_group = tgroup
		tb.focus_mode = Control.FOCUS_NONE
		tb.button_pressed = (ti == 0)
		tb.add_theme_font_size_override("font_size", 11)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_shell_v2.style_dock_tab(tb, ti == 0)
		tb.toggled.connect(func(on: bool):
			_shell_v2.style_dock_tab(tb, on)
			if on:
				tabs.current_tab = ti)
		head.add_child(tb)
	tabs.tab_changed.connect(func(idx: int):
		for bi in head.get_child_count():
			var hb := head.get_child(bi) as Button
			hb.set_pressed_no_signal(bi == idx)
			_shell_v2.style_dock_tab(hb, bi == idx)
		if idx == 2:
			_refresh_trigger_list())
	wrap.add_child(tabs)
	return wrap

func _clip_prop_manage() -> void:
	_ws_pick("clip")

## —— 片段属性（选中片段字段展示）——
func _clip_prop_pick_changed(i: int) -> void:
	_clip_rsel = i
	_refresh_clip_prop()
	_refresh_kf()

func _refresh_clip_prop() -> void:
	if _clip_prop_pick == null:
		return
	var info: VBoxContainer = _clip_prop_pick.get_parent().get_node("Info")
	for c in info.get_children():
		info.remove_child(c)
	if _clip_rsel < 0 or _clip_rsel >= GameGlobals.editor_clips.size():
		return
	var cd = GameGlobals.editor_clips[_clip_rsel]
	for pair in [["clip_name", cd.clip_name], ["length_ticks", str(cd.length_ticks)], ["group", cd.group], ["事件位", "%d 处" % cd.ticks.size()]]:
		info.add_child(_shell_cls_v2.make_label("%s = %s" % [pair[0], pair[1]], false, 11))

## —— 运动走向（【m166 A4 重构】当前选中章的 moves 关键帧+chars 出场位——
## 策划案口径：运动关键帧=名@tick:目标点|贝塞尔弯曲点；phy=函数积分段）——
func _refresh_kf() -> void:
	if _kf_box == null:
		return
	for c in _kf_box.get_children():
		(c as Node).queue_free()
	if _kf_pick != null and _kf_pick.item_count > 0 and _kf_pick.selected < 0:
		_kf_pick.select(0)
	var ri: int = _kf_pick.selected if _kf_pick != null else -1
	if ri < 0 or ri >= _ch_rows.size():
		_kf_box.add_child(_shell_cls_v2.make_label("（无章节——先新建章节）", false, 11))
		return
	var ch: Dictionary = _ch_rows[ri]
	## chars 出场位（运动基准点）
	var ent_map := {}
	for ce in ChapterData.parse_char_entries(str(ch.get("chars", ""))):
		ent_map[str(ce["name"])] = ce["pos"] as Vector2
		_kf_box.add_child(_shell_cls_v2.make_label("□ %s 出场 @%d→%d (%.0f, %.0f)" % [
			str(ce["name"]), int(ce["enter"]), int(ce["exit"]), (ce["pos"] as Vector2).x, (ce["pos"] as Vector2).y], false, 11))
	## moves 关键帧（贝塞尔/phy 分形态）
	var mvs: Array = ChapterData.parse_moves(str(ch.get("moves", "")))
	if mvs.is_empty() and ent_map.is_empty():
		_kf_box.add_child(_shell_cls_v2.make_label("（本章无 chars/moves——章节属性页填写后保存）", false, 11))
		return
	for mv0 in mvs:
		var mv: Dictionary = mv0
		var head := str(mv["name"]) + " @" + str(int(mv["tick"])) + " → "
		var lab: Label
		if mv.has("phy"):
			lab = _shell_cls_v2.make_label(head + "phy(" + str(mv["phy"]) + ")", false, 11)
			lab.add_theme_color_override("font_color", _shell_cls_v2.C_ACCENT2)
		else:
			var txt := head + "(%.0f, %.0f)" % [(mv["pos"] as Vector2).x, (mv["pos"] as Vector2).y]
			if bool(mv.get("has_ctrl", false)):
				txt += "｜弯曲(%.0f, %.0f)" % [(mv["ctrl"] as Vector2).x, (mv["ctrl"] as Vector2).y]
			lab = _shell_cls_v2.make_label(txt, false, 11)
			lab.add_theme_color_override("font_color", _shell_cls_v2.C_INFO)
		_kf_box.add_child(lab)

## —— 脚本挂载与旧格式迁移（【流程 F1·批复 6/9】关卡挂载 + 章节挂载 + 旧格式只读与迁移）——
func _trig_cell() -> String:
	## 当前旧格式作用域单元格原文（local/globe）
	if _trig_sel < 0 or _trig_sel >= _ch_rows.size():
		return ""
	var key := "globe_triggers" if _trig_scope == 1 else "local_triggers"
	return String(_ch_rows[_trig_sel].get(key, ""))

func _trig_cell_write(entries: PackedStringArray) -> void:
	if _trig_sel < 0 or _trig_sel >= _ch_rows.size():
		return
	var key := "globe_triggers" if _trig_scope == 1 else "local_triggers"
	_ch_rows[_trig_sel][key] = ";".join(entries)
	_refresh_trigger_list()
	if _tl_canvas != null:
		_tl_canvas.set_rows(_ch_rows)

func _trig_pick_changed(i: int) -> void:
	_trig_sel = i
	_refresh_trigger_list()

func _split_trigger(s: String) -> Array:
	## 两段式=条件[裸等号]行为（前邻 <,>,=,! 的=属比较——m118 解析口径的轻量版）
	for i in s.length():
		if s[i] == "=" and i > 0 and not (s[i - 1] in ["<", ">", "=", "!"]):
			return [s.substr(0, i), s.substr(i + 1)]
	return [s, ""]

func _mount_level_script(sn: String) -> String:
	var s := sn.strip_edges()
	if s == "":
		return "未选择脚本"
	var sc: FlowScript = FlowScriptStore.load_script(s)
	if sc == null:
		return "无法挂载「%s」：脚本不存在或存在结构错误" % s
	var vi := sc.level_violations("level")
	if not vi.is_empty():
		return "拒绝挂载「%s」：%s" % [s, "；".join(vi)]
	var cur := FlowScriptStore.level_scripts()
	if cur.has(s):
		return "关卡已挂载脚本「%s」" % s
	cur.append(s)
	var err := FlowScriptStore.set_level_scripts(cur)
	if err != "":
		return err
	_refresh_trigger_list()
	_ng_on_graph_changed()
	return ""

func _unmount_level_script(sn: String) -> void:
	var cur := FlowScriptStore.level_scripts()
	var kept := PackedStringArray()
	for x in cur:
		if x != sn:
			kept.append(x)
	FlowScriptStore.set_level_scripts(kept)
	_refresh_trigger_list()
	_ng_on_graph_changed()

func _mount_chapter_script(ri: int, sn: String) -> String:
	if ri < 0 or ri >= _ch_rows.size():
		return "未选中章节"
	var s := sn.strip_edges()
	if s == "":
		return "未选择脚本"
	var sc: FlowScript = FlowScriptStore.load_script(s)
	if sc == null:
		return "无法挂载「%s」：脚本不存在或存在结构错误" % s
	var vi := sc.level_violations("chapter")
	if not vi.is_empty():
		return "拒绝挂载「%s」到章节：%s" % [s, "；".join(vi)]
	var cur := FlowScriptStore.parse_list(str(_ch_rows[ri].get("scripts", "")))
	if cur.has(s):
		return "本章节已挂载脚本「%s」" % s
	cur.append(s)
	_ch_rows[ri]["scripts"] = FlowScriptStore.join_list(cur)
	_refresh_trigger_list()
	if _tl_canvas != null:
		_tl_canvas.set_rows(_ch_rows)
	_ng_on_graph_changed()
	return ""

func _unmount_chapter_script(ri: int, sn: String) -> void:
	if ri < 0 or ri >= _ch_rows.size():
		return
	var cur := FlowScriptStore.parse_list(str(_ch_rows[ri].get("scripts", "")))
	var kept := PackedStringArray()
	for x in cur:
		if x != sn:
			kept.append(x)
	_ch_rows[ri]["scripts"] = FlowScriptStore.join_list(kept)
	_refresh_trigger_list()
	if _tl_canvas != null:
		_tl_canvas.set_rows(_ch_rows)
	_ng_on_graph_changed()

func _make_script_row(parent: VBoxContainer, sn: String, mount_kind: String, on_remove: Callable) -> void:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 1)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 2)
	var sc: FlowScript = FlowScriptStore.load_script(sn)
	var tag := "[%s]" % PresetTriggers.LEVEL_NAMES[sc.level()] if sc != null else "[缺/错]"
	var lbl: Label = _shell_cls_v2.make_label("%s %s" % [sn, tag], false, 11)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.clip_text = true
	lbl.tooltip_text = sn
	if sc == null or not sc.level_violations(mount_kind).is_empty():
		lbl.add_theme_color_override("font_color", Color("ff4d4d"))
	hb.add_child(lbl)
	var edb := Button.new()
	edb.text = "编"
	edb.focus_mode = Control.FOCUS_NONE
	edb.add_theme_font_size_override("font_size", 10)
	edb.tooltip_text = "在逻辑工作区打开「%s」" % sn
	edb.pressed.connect(func():
		_on_ws_selected("logic")
		_ng_load_script(sn))
	hb.add_child(edb)
	var rm := Button.new()
	rm.text = "−"
	rm.focus_mode = Control.FOCUS_NONE
	rm.add_theme_font_size_override("font_size", 10)
	rm.tooltip_text = "卸载「%s」（不删脚本文件）" % sn
	rm.pressed.connect(on_remove)
	hb.add_child(rm)
	box.add_child(hb)
	if sc == null:
		var er: Label = _shell_cls_v2.make_label("  ✕ 脚本文件缺失或存在结构错误", false, 10)
		er.add_theme_color_override("font_color", Color("ff4d4d"))
		er.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(er)
	else:
		for vmsg in sc.level_violations(mount_kind):
			var vl: Label = _shell_cls_v2.make_label("  ✕ " + str(vmsg), false, 10)
			vl.add_theme_color_override("font_color", Color("ff4d4d"))
			vl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(vl)
	parent.add_child(box)

func _fill_mount_pick(ob: OptionButton, mount_kind: String) -> void:
	if ob == null:
		return
	var prev := str(ob.get_item_metadata(ob.selected)) if ob.item_count > 0 and ob.selected >= 0 else ""
	ob.clear()
	var sel_i := 0
	for sn in FlowScriptStore.list_names():
		var sc: FlowScript = FlowScriptStore.load_script(sn)
		var mark := ""
		if sc == null:
			mark = " [错]"
		elif not sc.mount_allowed(mount_kind):
			mark = " [越界]"
		else:
			mark = " [%s]" % PresetTriggers.LEVEL_NAMES[sc.level()]
		ob.add_item(sn + mark)
		ob.set_item_metadata(ob.item_count - 1, sn)
		if sn == prev:
			sel_i = ob.item_count - 1
	if ob.item_count > 0:
		ob.select(sel_i)

## =============================================================
## 【流程 F2·作者 20261216（实践案七：符卡/角色/章节/场地/关卡各加一处引用）】
## 挂载区（角色/符卡/场地共用构件——与剪辑右坞「触发器」页同形）：
## 各实体页提供 list_get()/list_set(names)（读写各自数据源；list_set 返回空串=成功）；
## 本构件=脚本下拉（[等级]/[越界]/[错]）+「+挂载」+已挂行（编/卸载/越界明细）+统一刷新。
##   角色=characters.csv scripts 列（挂载即写回）｜符卡=spell.csv 第五列（随符卡保存）
##   场地=field_rules.csv 末列（挂载即落盘并重注册）
## =============================================================
var _ms_sections: Dictionary = {} ## mount_kind → {pick, rows, get, set, refresh}

## 全部挂载区刷新 + 逻辑页右坞「已挂载」反查（挂载/卸载/改名/删除/迁移后调用）
func _ms_refresh_all() -> void:
	for k in _ms_sections:
		var sec: Dictionary = _ms_sections[k]
		if is_instance_valid(sec.get("rows")) and (sec.get("refresh", Callable()) as Callable).is_valid():
			(sec["refresh"] as Callable).call()
	if _ng != null:
		_ng_on_graph_changed()

## 挂载一个脚本到某实体（等级门：脚本的触发者不能僭越实体；已挂=提示；空串=成功）
func _ms_mount(mount_kind: String, sn0: String, list_get: Callable, list_set: Callable) -> String:
	var s := sn0.strip_edges()
	if s == "":
		return "未选择脚本"
	var sc: FlowScript = FlowScriptStore.load_script(s)
	if sc == null:
		return "无法挂载「%s」：脚本不存在或存在结构错误" % s
	var vi := sc.level_violations(mount_kind)
	if not vi.is_empty():
		return "拒绝挂载「%s」到%s：%s" % [s, FlowScript.mount_zh(mount_kind), "；".join(vi)]
	var cur: PackedStringArray = list_get.call()
	if cur.has(s):
		return "%s已挂载脚本「%s」" % [FlowScript.mount_zh(mount_kind), s]
	cur.append(s)
	return str(list_set.call(cur))

## 挂载区构件（见上）
func _build_mount_section(mount_kind: String, list_get: Callable, list_set: Callable) -> VBoxContainer:
	var sec := VBoxContainer.new()
	sec.name = "MountSec_" + mount_kind
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec.add_theme_constant_override("separation", 2)
	var cap: Label = _shell_cls_v2.make_label("▸ 流程脚本（挂载于%s）" % FlowScript.mount_zh(mount_kind), false, 12)
	sec.add_child(cap)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 3)
	sec.add_child(head)
	var pick := OptionButton.new()
	pick.clip_text = true
	pick.fit_to_longest_item = false
	pick.add_theme_font_size_override("font_size", 11)
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.tooltip_text = "选择要挂载的脚本：[等级]=脚本等级；[越界]=脚本的触发者高于本实体（不能挂）；[错]=文件缺失或结构错误"
	head.add_child(pick)
	var addb := Button.new()
	addb.text = "+挂载"
	addb.custom_minimum_size = Vector2(50, 0) ## 窄坞里 34px 会把「+挂载」挤到贴边裁字
	addb.focus_mode = Control.FOCUS_NONE
	addb.add_theme_font_size_override("font_size", 10)
	head.add_child(addb)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 1)
	sec.add_child(rows)
	var refresh := func():
		var names: PackedStringArray = list_get.call()
		_fill_mount_pick(pick, mount_kind)
		for c in rows.get_children():
			rows.remove_child(c)
			c.queue_free()
		if names.is_empty():
			rows.add_child(_shell_cls_v2.make_label("（未挂载脚本）", true, 10))
			return
		for sn0 in names:
			var sn_cap := str(sn0)
			_make_script_row(rows, sn_cap, mount_kind, func():
				var kept := PackedStringArray()
				for x in list_get.call():
					if str(x) != sn_cap:
						kept.append(str(x))
				var m2: String = str(list_set.call(kept))
				_ms_refresh_all()
				_set_status(("卸载失败：" + m2) if m2 != "" else "已从%s卸载脚本「%s」（脚本文件保留）" % [FlowScript.mount_zh(mount_kind), sn_cap]))
	_ms_sections[mount_kind] = {"pick": pick, "rows": rows, "get": list_get, "set": list_set, "refresh": refresh}
	addb.pressed.connect(func():
		var pi := pick.selected
		var sn := str(pick.get_item_metadata(pi)) if pi >= 0 and pi < pick.item_count else ""
		var msg := _ms_mount(mount_kind, sn, list_get, list_set)
		if msg != "":
			_set_status(msg)
			return
		_ms_refresh_all()
		_set_status("已把脚本「%s」挂载到%s" % [sn.strip_edges(), FlowScript.mount_zh(mount_kind)]))
	refresh.call()
	return sec

func _refresh_trigger_list() -> void:
	if _trig_pick != null and _trig_pick.item_count != _ch_rows.size():
		_trig_pick.clear()
		for i_ch in _ch_rows.size():
			_trig_pick.add_item("%s（%s）" % [_ch_rows[i_ch].get("name", ""), _ch_rows[i_ch].get("id", "")])
		if _trig_pick.item_count > 0:
			_trig_sel = clampi(_trig_sel, 0, _ch_rows.size() - 1)
			_trig_pick.select(_trig_sel)
	if _trig_pick != null and _trig_pick.item_count > 0 and _trig_sel < 0:
		_trig_pick.select(0)
		_trig_sel = 0
	## ① 关卡脚本挂载区
	_fill_mount_pick(_trig_level_pick, "level")
	if _trig_level_list != null:
		for c in _trig_level_list.get_children():
			(c as Node).queue_free()
		var lvs := FlowScriptStore.level_scripts()
		if lvs.is_empty():
			_trig_level_list.add_child(_shell_cls_v2.make_label("（未挂载关卡脚本）", true, 10))
		else:
			for sn in lvs:
				var s_cap: String = sn
				_make_script_row(_trig_level_list, s_cap, "level", func(): _unmount_level_script(s_cap))
	## ② 章节脚本挂载区
	_fill_mount_pick(_trig_chap_pick, "chapter")
	if _trig_chap_list != null:
		for c in _trig_chap_list.get_children():
			(c as Node).queue_free()
		if _trig_sel < 0 or _trig_sel >= _ch_rows.size():
			_trig_chap_list.add_child(_shell_cls_v2.make_label("（无章节）", true, 10))
		else:
			var chs := FlowScriptStore.parse_list(str(_ch_rows[_trig_sel].get("scripts", "")))
			if chs.is_empty():
				_trig_chap_list.add_child(_shell_cls_v2.make_label("（本章未挂载脚本）", true, 10))
			else:
				var ri_cap: int = _trig_sel
				for sn2 in chs:
					var s_cap2: String = sn2
					_make_script_row(_trig_chap_list, s_cap2, "chapter", func(): _unmount_chapter_script(ri_cap, s_cap2))
	## ③ 旧格式文本触发器（只读展示——运行时仍兼容，可点「迁移为脚本」）
	if _trig_list == null:
		return
	for c in _trig_list.get_children():
		(c as Node).queue_free()
	var entries: PackedStringArray = _trig_cell().split(";", false)
	if entries.is_empty():
		_trig_list.add_child(_shell_cls_v2.make_label("（无旧格式触发器）", true, 10))
		return
	for i in entries.size():
		var e := entries[i].strip_edges()
		if e == "":
			continue
		var rl: Label = _shell_cls_v2.make_label("%d. %s" % [i + 1, e], true, 10)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_trig_list.add_child(rl)

## 旧格式触发器一键迁移为脚本文件（批复 9）
func _sanitize_script_base(s: String) -> String:
	var out := ""
	for ch in s.strip_edges():
		var c := ch.unicode_at(0)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) \
			or c == 95 or c == 45 or (c >= 0x4e00 and c <= 0x9fff)
		out += ch if ok else "_"
	return out if out != "" else "migrated"

func _unique_script_name(base: String) -> String:
	var clean := _sanitize_script_base(base).substr(0, 56)
	if not FlowScriptStore.exists(clean):
		return clean
	var k := 2
	while FlowScriptStore.exists("%s_%d" % [clean, k]):
		k += 1
	return "%s_%d" % [clean, k]

func _trig_migrate_chapter(ri: int = -1) -> Dictionary:
	var idx := _trig_sel if ri < 0 else ri
	if idx < 0 or idx >= _ch_rows.size():
		return {"ok": false, "created": PackedStringArray(), "skipped": PackedStringArray(), "msg": "未选中章节，无法迁移"}
	var row: Dictionary = _ch_rows[idx]
	var cid := str(row.get("id", "chapter"))
	var created := PackedStringArray()
	var skipped := PackedStringArray()
	var chap_scripts := FlowScriptStore.parse_list(str(row.get("scripts", "")))
	var lv_scripts := FlowScriptStore.level_scripts()
	var lv_dirty := false
	for pair in [["local_triggers", "local"], ["globe_triggers", "globe"]]:
		var col: String = pair[0]
		var scope: String = pair[1]
		var raw := str(row.get(col, "")).strip_edges()
		if raw == "":
			continue
		var kept_raw := PackedStringArray()
		for seg in raw.split(";", false):
			var seg_s := seg.strip_edges()
			if seg_s == "":
				continue
			var parsed := ChapterData.parse_triggers(seg_s)
			if parsed.is_empty():
				kept_raw.append(seg_s)
				skipped.append(seg_s)
				continue
			var tr: Dictionary = parsed[0]
			var preset := FlowScriptStore.legacy_preset(str(tr.get("type", "")), scope)
			if preset == "" or not PresetTriggers.has(preset):
				kept_raw.append(seg_s)
				skipped.append(seg_s)
				continue
			var tparams := {}
			var fire := PresetTriggers.fire_of(preset)
			if fire == "threshold":
				tparams["条件"] = str(tr.get("cond", ""))
			elif fire == "feedback":
				tparams["事件"] = str(tr.get("cond", ""))
			var ops: Array = []
			var stxt := str(tr.get("script", "")).strip_edges()
			if stxt != "":
				var pt := FlowSignature.parse_text(stxt)
				if str(pt.get("op", "")) != "":
					ops.append(pt)
			var sname := _unique_script_name("%s_%s" % [cid, preset])
			var sc := FlowScript.make(sname, preset, tparams, ops)
			var nodes := FlowGraph.nodes_from_script(sc)
			var wr := FlowScriptStore.write_graph(sname, nodes)
			if not bool(wr.get("ok", false)):
				kept_raw.append(seg_s)
				skipped.append("%s（%s）" % [seg_s, str(wr.get("msg", ""))])
				continue
			created.append(sname)
			if PresetTriggers.level_of(preset) == PresetTriggers.LV_LEVEL:
				if not lv_scripts.has(sname):
					lv_scripts.append(sname)
					lv_dirty = true
			else:
				if not chap_scripts.has(sname):
					chap_scripts.append(sname)
		row[col] = ";".join(kept_raw)
	row["scripts"] = FlowScriptStore.join_list(chap_scripts)
	if lv_dirty:
		FlowScriptStore.set_level_scripts(lv_scripts)
	_refresh_trigger_list()
	_refresh_ng_scripts(_ng_script_name)
	if _asset_mode == "逻辑":
		_asset_cat("逻辑")
	if _tl_canvas != null:
		_tl_canvas.set_rows(_ch_rows)
	if created.is_empty() and skipped.is_empty():
		return {"ok": true, "created": created, "skipped": skipped, "msg": "本章没有需要迁移的旧格式触发器"}
	var msg := "已迁移 %d 条旧触发器为脚本：%s（章节挂载请章节页「保存」落盘）" % [created.size(), "、".join(created)]
	if not skipped.is_empty():
		msg += "；另有 %d 条未能识别已保留原文" % skipped.size()
	return {"ok": true, "created": created, "skipped": skipped, "msg": msg}

func _trig_row_write(ti: int, cond_t: String, act_t: String) -> void:
	## 兼容保留：外部/旧脚本仍可写回旧格式触发器条目
	var cur: PackedStringArray = _trig_cell().split(";", false)
	if ti < 0 or ti >= cur.size():
		return
	var c := cond_t.strip_edges()
	var a := act_t.strip_edges()
	var merged := (c + "=" + a) if a != "" else c
	cur[ti] = merged
	_trig_cell_write(cur)

func _trig_add() -> void:
	var cur: PackedStringArray = _trig_cell().split(";", false)
	cur.append("threshold:chaptertime>=60=toast(到位)")
	_trig_cell_write(cur)
	_set_status("已加旧格式触发器模板——建议点「迁移为脚本」改用节点图脚本")

## =============================================================
## 【m142 关卡工作区批（解答案 §4.4 板04）】右坞=章节属性检查器：
## 选中章+全字段行（回车/失焦写章节副本——章节页「保存」后落盘）；
## 底坞=总剪辑时间轴（与剪辑 ws 同源同构件）；中央=章节页块链/表单维持。
## =============================================================
const _CH_INSP_FIELDS := ["name", "order", "loop", "goto", "skip", "select", "fix",
	"midboss", "music_plan", "music_track", "music_start", "background",
	"enemypcs", "boss_data", "chars", "entrance_clips", "moves", ## 【m152 纠偏恢复】m148 误删 enemypcs——#8 原意=恶性输入框堆叠而非数据本身
	"scripts", "local_triggers", "globe_triggers"]
var _clip_dock_tabs: TabContainer = null ## 【m187】关卡剪辑右坞标签组（运动走向跳转用）
var _chap_insp_pick: OptionButton = null

func _build_chapter_inspector() -> Control:
	var v := VBoxContainer.new()
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	_chap_insp_pick = OptionButton.new()
	for i in _ch_rows.size():
		_chap_insp_pick.add_item("%s（%s）" % [_ch_rows[i].get("name", ""), _ch_rows[i].get("id", "")])
	_chap_insp_pick.item_selected.connect(_chap_insp_changed)
	v.add_child(_chap_insp_pick)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var g := GridContainer.new()
	g.name = "Fields"
	g.columns = 2
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 10)
	sc.add_child(g)
	if _chap_insp_pick.item_count > 0:
		_chap_insp_pick.select(0)
		_refresh_chap_fields()
	var cdw := Control.new() ## 落点区壳（drop_wrap 满锚包裹）
	cdw.custom_minimum_size = Vector2(0, 44)
	cdw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var dwc: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/drop_wrap.gd")
	var cdw2 := dwc.new()
	cdw2.accept_kind = "clip"
	cdw2.hint = "从素材库拖「片段」到此处=追加为本章节出场片段（名@0）"
	cdw2.data_dropped.connect(_chap_drop_clip)
	cdw2.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cdw.add_child(cdw2)
	v.add_child(cdw)
	var mg := Button.new()
	mg.text = "打开章节管理（块链/保存落盘）"
	mg.focus_mode = Control.FOCUS_NONE
	mg.pressed.connect(func(): _ws_pick("chapter"))
	v.add_child(mg)
	v.add_child(_shell_cls_v2.make_label("字段回车/失焦写章节副本——章节页「保存」后落盘", true, 10))
	return v

func _chap_insp_changed(i: int) -> void:
	_refresh_chap_fields()

func _refresh_chap_fields() -> void:
	if _chap_insp_pick == null or _chap_insp_pick.item_count == 0:
		return
	var g: GridContainer = _chap_insp_pick.get_parent().get_node_or_null("ScrollContainer/Fields")
	if g == null:
		for c in _chap_insp_pick.get_parent().get_children():
			if c is GridContainer:
				g = c
				break
	if g == null:
		return
	for c in g.get_children():
		g.remove_child(c)
	var idx: int = _chap_insp_pick.selected
	if idx < 0 or idx >= _ch_rows.size():
		return
	var row: Dictionary = _ch_rows[idx]
	for k in _CH_INSP_FIELDS:
		var l: Label = _shell_cls_v2.make_label(k, true, 11)
		g.add_child(l)
		var e := LineEdit.new()
		e.text = str(row.get(k, ""))
		e.custom_minimum_size = Vector2(150, 0)
		var col: String = k
		e.text_submitted.connect(func(t: String): _chap_field_save(col, t))
		e.focus_exited.connect(func(): _chap_field_save(col, e.text))
		g.add_child(e)

func _chap_field_save(col: String, t: String) -> void:
	if _chap_insp_pick == null or _chap_insp_pick.item_count == 0:
		return
	var idx: int = _chap_insp_pick.selected
	if idx < 0 or idx >= _ch_rows.size():
		return
	var val := t.replace("#", "")
	if str(_ch_rows[idx].get(col, "")) == val:
		return
	_ch_rows[idx][col] = val
	if _tl_canvas != null:
		_tl_canvas.set_rows(_ch_rows)
	_set_status("已写章节副本 %s.%s——章节页「保存」后落盘" % [_ch_rows[idx].get("id", idx), col])

## =============================================================
## 【m146 场地工作区批（解答案 §4.6/H1）】中央=规则范围画布（框线拖拽+
## smooth 渐变高亮+特许虚线+mutual/require 关系连线）；右坞=选中规则
## 检查器（10 字段回车/失焦写副本——规则表单页「保存」后落盘）。
## =============================================================
var _fc = null ## field_canvas 实例
var _fc_sel := -1
var _fc_grid: GridContainer = null
const _FC_FIELDS := [["id", "ID"], ["tag", "本地化键名"], ["chara", "处理角色(1/0)"],
	["danmaku", "处理弹幕(1/0)"], ["box", "主范围 x0,y0,x1,y1"],
	["sattle", "特许范围 x0,y0,x1,y1"], ["mutual", "互斥(分号)"], ["require", "需要(分号)"],
	["multi", "倍乘值"], ["overwrite", "覆盖(1=数值先者)"]]

func _build_fieldcv_page() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	if _fr_rows.is_empty():
		_build_field_page()
	var fc_cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/field_canvas.gd")
	_fc = fc_cls.new()
	_fc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_fc.set_rows(_fr_rows)
	_fc.rule_picked.connect(_fc_on_pick)
	_fc.box_written.connect(_fc_on_box)
	var ftools := HBoxContainer.new()
	ftools.add_theme_constant_override("separation", 2)
	v.add_child(ftools)
	var newr := Button.new()
	newr.text = "＋ 新建规则"
	newr.focus_mode = Control.FOCUS_NONE
	newr.pressed.connect(_fc_add_rule)
	ftools.add_child(newr)
	ftools.add_child(_shell_cls_v2.make_label("点选规则框→右坞编辑字段｜拖框体/角柄=改范围", true, 10))
	## 【m199 顺手】重复 connect 撤（上方已接——每次建场地画布报 ERROR "already connected"）
	v.add_child(_fc)
	v.add_child(_shell_cls_v2.make_label("场地 400×400（与战场同坐标）——框线拖拽编辑范围，保存走规则表单页", true, 10))
	return v

func _fc_add_rule() -> void:
	_fr_rows.append({"id": "rule_%d" % (_fr_rows.size() + 1), "tag": "新规则",
		"chara": "1", "danmaku": "0", "box": "50,50,200,200",
		"sattle": "", "mutual": "", "require": "", "multi": "", "overwrite": ""})
	_fc_sel = _fr_rows.size() - 1
	if _fc != null:
		_fc.set_rows(_fr_rows)
		_fc.select(_fc_sel)
	_refresh_fc_fields()
	_set_status("已新建规则——规则表单页「保存」后落盘")

func _fc_on_pick(idx: int) -> void:
	_fc_sel = idx
	_refresh_fc_fields()

func _fc_on_box(idx: int, box: String) -> void:
	_fc_sel = idx
	_refresh_fc_fields()

func _build_field_inspector() -> Control:
	var v := VBoxContainer.new()
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	v.add_child(_shell_cls_v2.make_label("规则检查器", false, 12))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var g := GridContainer.new()
	g.name = "FCFields"
	g.columns = 2
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 10)
	sc.add_child(g)
	_fc_grid = g
	v.add_child(_shell_cls_v2.make_label("回车/失焦写规则副本——规则表单页「保存」后落盘", true, 10))
	## 【流程 F2】流程脚本挂载区（field_rules.csv 末列——挂载即落盘并重注册）
	v.add_child(_build_mount_section("field",
		func():
			var frs: Array = _fr_rows_get()
			if _fc_sel < 0 or _fc_sel >= frs.size():
				return PackedStringArray()
			return FlowScriptStore.parse_list(str((frs[_fc_sel] as Dictionary).get("scripts", ""))),
		func(names):
			var frs2: Array = _fr_rows_get()
			if _fc_sel < 0 or _fc_sel >= frs2.size():
				return "未选中场地规则（先在场地画布点选规则框）"
			(frs2[_fc_sel] as Dictionary)["scripts"] = FlowScriptStore.join_list(names)
			return _fr_rows_save()))
	_refresh_fc_fields()
	return v

## 某一类挂载区单独刷新（选中实体变化时——不触发逻辑页重编译）
func _ms_refresh_kind(mount_kind: String) -> void:
	if not _ms_sections.has(mount_kind):
		return
	var sec: Dictionary = _ms_sections[mount_kind]
	if is_instance_valid(sec.get("rows")) and (sec.get("refresh", Callable()) as Callable).is_valid():
		(sec["refresh"] as Callable).call()

func _refresh_fc_fields() -> void:
	if _fc_grid == null:
		return
	_fc_sel = clampi(_fc_sel, -1, _fr_rows.size() - 1)
	_ms_refresh_kind("field") ## 【流程 F2】选中规则变化=挂载区跟随
	for c in _fc_grid.get_children():
		_fc_grid.remove_child(c)
	if _fc_sel < 0 or _fc_sel >= _fr_rows.size():
		_fc_grid.add_child(_shell_cls_v2.make_label("（点选场地画布中的规则框）", true, 11))
		return
	var row: Dictionary = _fr_rows[_fc_sel]
	for cf in _FC_FIELDS:
		_fc_grid.add_child(_shell_cls_v2.make_label(cf[1], true, 11))
		var e := LineEdit.new()
		e.text = str(row.get(cf[0], ""))
		e.custom_minimum_size = Vector2(150, 0)
		var col: String = cf[0]
		e.text_submitted.connect(func(t: String): _fc_field_save(col, t))
		e.focus_exited.connect(func(): _fc_field_save(col, e.text))
		_fc_grid.add_child(e)

func _fc_field_save(col: String, t2: String) -> void:
	if _fc_sel < 0 or _fc_sel >= _fr_rows.size():
		return
	if str(_fr_rows[_fc_sel].get(col, "")) == t2:
		return
	_fr_rows[_fc_sel][col] = t2
	if _fc != null:
		_fc.queue_redraw()
	_set_status("已写规则副本 %s.%s——规则表单页「保存」后落盘" % [_fr_rows[_fc_sel].get("id", _fc_sel), col])

## —— 设置页（③-B：存档与游戏格式 + 内容文件夹配置）——
func _build_settings_page() -> Control:
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.name = "SettingsPage"
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	sc.add_child(box)
	## 【m200】不在构建函数内自挂 _page_holder——由调用方挂载（项目设置子窗口页签
	## 或 _show_top_page 顶页）。此前这里先挂 _page_holder，项目设置再 add_child
	## 被 Godot 拒绝（already has a parent）=「设置」页签自 m135 起一直是空的。
	## 存档与游戏格式（作者 20261112：保存→对应 .thxp；draft 机制保留）
	var l1 := Label.new()
	l1.text = "【存档与游戏格式】"
	l1.add_theme_font_size_override("font_size", 16)
	box.add_child(l1)
	var proj_l := Label.new()
	proj_l.text = "当前工程：%s" % (_project_path if _project_path != "" else "（未保存——退出保存时存入 PROJECTS_DIR/untitled.thxp）")
	proj_l.name = "ProjectPath"
	box.add_child(proj_l)
	var fmt_l := Label.new()
	fmt_l.text = "格式：.thxp=工程（全量可编辑）｜.thx=拓展包（SHA-256 签名）｜.thxe=发布包（强校验）｜官方数据写回=仅游戏工程环境（gameAssetBase 可写）"
	fmt_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(fmt_l)
	var draft_l := Label.new()
	draft_l.text = "draft.csv（user://thx_gamekit/draft.csv）=每次保存/导出前的还原点；「不保存退出」按其回滚。"
	box.add_child(draft_l)
	var srow := HBoxContainer.new()
	box.add_child(srow)
	var save_b := Button.new()
	save_b.text = "保存当前工程(.thxp)"
	save_b.pressed.connect(func():
		_collect_form()
		var p := _project_path if _project_path != "" else String(THXKit.PROJECTS_DIR).path_join("untitled.thxp")
		_save_package(p, "thxp")
		_project_path = p
		(proj_l as Label).text = "当前工程：%s" % p
		_set_status("已保存工程：%s" % p))
	srow.add_child(save_b)
	var reload_b := Button.new()
	reload_b.text = "重扫内容文件夹"
	reload_b.pressed.connect(func():
		DanmakuTex.invalidate_scan()
		CharaTex.invalidate_all()
		_refresh_assets()
		_set_status("内容文件夹已重扫（材质/角色贴图缓存已失效）"))
	srow.add_child(reload_b)
	## 【③-B 深化 20261112】运行开关归入设置页（与设置菜单同一状态源）
	var sw_row := HBoxContainer.new()
	sw_row.add_theme_constant_override("separation", 10)
	box.add_child(sw_row)
	var shb := Button.new()
	shb.toggle_mode = true
	shb.button_pressed = Bullet.special_hitbox_enabled
	shb.text = "特殊判定盒：%s" % ("开" if shb.button_pressed else "关")
	shb.pressed.connect(func():
		Bullet.special_hitbox_enabled = shb.button_pressed
		shb.text = "特殊判定盒：%s" % ("开" if shb.button_pressed else "关")
		_set_status("特殊判定盒（黑白位图判定）：%s——仅带 hitbox 列/同显示的弹幕生效，新弹生效" % ("开" if shb.button_pressed else "关")))
	sw_row.add_child(shb)
	var spv := Button.new()
	spv.toggle_mode = true
	spv.button_pressed = _show_spin_overlay
	spv.text = "旋转中心覆盖显示：%s" % ("开" if spv.button_pressed else "关")
	spv.pressed.connect(func():
		_show_spin_overlay = spv.button_pressed
		spv.text = "旋转中心覆盖显示：%s" % ("开" if spv.button_pressed else "关"))
	sw_row.add_child(spv)
	## 【m200 作者裁定】窗口行为两勾选框（默认均关=1152×648 默认窗）——本机偏好，
	## 存 user://thx_gamekit/editor_prefs.json（不随工程/导出走）；两项互斥
	var lw := Label.new()
	lw.text = "【编辑器窗口】（独立进程窗口；本机偏好，不随工程走；两项互斥；下次启动生效）"
	lw.add_theme_font_size_override("font_size", 16)
	box.add_child(lw)
	var prefs0: Dictionary = _load_editor_prefs()
	var cb_max := CheckBox.new()
	cb_max.name = "WinStartMax"
	cb_max.button_pressed = bool(prefs0.get("win_start_max", false))
	cb_max.text = "启动时最大化窗口"
	cb_max.tooltip_text = "每次启动编辑器即最大化（与「记住上次」互斥）"
	var cb_rem := CheckBox.new()
	cb_rem.name = "WinRemember"
	cb_rem.button_pressed = bool(prefs0.get("win_remember", false))
	cb_rem.text = "记住上次窗口尺寸与最大化状态"
	cb_rem.tooltip_text = "记住关闭前的窗口大小/位置/是否最大化，下次启动还原（与「启动最大化」互斥）"
	cb_max.toggled.connect(func(on: bool):
		_set_editor_pref("win_start_max", on)
		if on and cb_rem.button_pressed:
			cb_rem.button_pressed = false ## 互斥（其 toggled(False) 落盘 win_remember=false）
		_set_status("启动时最大化窗口：%s（下次启动生效）" % ("开" if on else "关")))
	cb_rem.toggled.connect(func(on: bool):
		_set_editor_pref("win_remember", on)
		if on and cb_max.button_pressed:
			cb_max.button_pressed = false ## 互斥（其 toggled(False) 落盘 win_start_max=false）
		_set_status("记住上次窗口：%s（下次启动生效）" % ("开" if on else "关")))
	box.add_child(cb_max)
	box.add_child(cb_rem)
	## 【m210·作者 20261226】"建议添加钝角折线和交叉点隧道功能，并将其放在设置中允许用户修改"
	## ——本机偏好（editor_prefs.json）；与工具条「连线样式」菜单同源，改哪边都一样
	var lnl := Label.new()
	lnl.text = "【节点图连线】（本机偏好，不随工程走；工具条「连线样式」菜单同源，改哪边都一样）"
	lnl.add_theme_font_size_override("font_size", 16)
	box.add_child(lnl)
	var cb_bev := CheckBox.new()
	cb_bev.name = "NgLinkBevel"
	cb_bev.button_pressed = bool(prefs0.get("ng_link_bevel", true)) ## 【m210·补丁 J】缺省开启（作者：直角折线阅读难受）
	cb_bev.text = "钝角折线连线"
	cb_bev.tooltip_text = "连线转角处切成 45° 斜边，不走直角（复杂的节点图更好读）"
	cb_bev.toggled.connect(_ng_linestyle_set.bind(0))
	var cb_tun := CheckBox.new()
	cb_tun.name = "NgLinkTunnel"
	cb_tun.button_pressed = bool(prefs0.get("ng_link_tunnel", true))
	cb_tun.text = "交叉点隧道"
	cb_tun.tooltip_text = "两条连线交叉处，下层线断开一小段——好认哪条是哪条"
	cb_tun.toggled.connect(_ng_linestyle_set.bind(1))
	box.add_child(cb_bev)
	box.add_child(cb_tun)
	## 内容文件夹配置（③-B 归入；与标题画面选项页同数据源 THXKit.content_dirs）
	## 【资源管理器浏览 20261114（作者：手动定位处加浏览）】
	var l2 := Label.new()
	l2.text = "【内容文件夹】（用户指定目录；内核默认在前、此处追加在后，后扫者覆盖同名）"
	l2.add_theme_font_size_override("font_size", 16)
	box.add_child(l2)
	for kind in [["danmaku_tex", "弹幕材质"], ["hitbox_tex", "判定盒图"], ["chara_tex", "角色贴图"], ["audio", "音乐/音效"]]:
		box.add_child(_settings_content_row(kind[0], kind[1]))
	return sc

func _settings_content_row(kind: String, label: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(80, 0)
	row.add_child(l)
	var cur := Label.new()
	cur.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cur.clip_text = true
	var dirs: Array = THXKit.content_dirs.get(kind, [])
	cur.text = str(dirs[0]) if not dirs.is_empty() else "（未指定）"
	row.add_child(cur)
	var dlg := FileDialog.new()
	dlg.use_native_dialog = true
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	dlg.title = "选择 %s 目录" % label
	dlg.size = Vector2i(720, 480)
	row.add_child(dlg)
	var pick := Button.new()
	pick.text = "选取"
	pick.focus_mode = Control.FOCUS_NONE
	pick.pressed.connect(func(): dlg.popup_centered())
	row.add_child(pick)
	var clr := Button.new()
	clr.text = "清除"
	clr.focus_mode = Control.FOCUS_NONE
	row.add_child(clr)
	dlg.dir_selected.connect(func(fp: String):
		THXKit.set_content_dir(kind, fp)
		DanmakuTex.invalidate_scan()
		CharaTex.invalidate_all()
		cur.text = fp
		_refresh_assets()
		_set_status("%s 目录已设置：%s" % [label, fp]))
	var brw := Button.new()
	brw.text = "浏览"
	brw.tooltip_text = "用系统资源管理器打开该类资源的当前目录"
	brw.pressed.connect(func():
		var scan_dirs: Array = THXKit.content_scan_dirs(kind)
		var open_dir: String = scan_dirs[scan_dirs.size() - 1] if not scan_dirs.is_empty() else "res://"
		OS.shell_open(ProjectSettings.globalize_path(open_dir)))
	row.add_child(brw)
	clr.pressed.connect(func():
		THXKit.set_content_dir(kind, "")
		DanmakuTex.invalidate_scan()
		CharaTex.invalidate_all()
		cur.text = "（未指定）"
		_set_status("%s 目录已清除" % label))
	return row

## —— 探针页（③-C 框架：编辑模式调试数据收集）——
func _build_probe_page() -> Control:
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.name = "ProbePage"
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	sc.add_child(box)
	## 【m200】不在构建函数内自挂 _page_holder（同 _build_settings_page——「探针」页签空根因）
	var tip := Label.new()
	tip.text = "探针面板（③-C）：编辑模式调试数据一览——切到本页即刷新。"
	tip.add_theme_font_size_override("font_size", 12)
	box.add_child(tip)
	## 【m91 探针开关（作者令：给所有探针提供开关，下次启动后生效）】
	## 写入 scenario_cfg 并立即落盘 thx_kernel_cfg.json——游戏侧启动读取
	var probe_tip := Label.new()
	probe_tip.text = "运行探针开关（勾选=下次启动后开启）："
	probe_tip.add_theme_font_size_override("font_size", 13)
	box.add_child(probe_tip)
	for spec in [["probe_draw_timing", "绘制层计时（painter µs 计时）", true],
		["probe_heat_stats", "热力图统计控制台输出（[Heatmap] 行）", false],
		["probe_fam_contour", "族图/等高线 GPU 推进（He/Hd/Hv 期望系——关=AI 深层功能停摆，仅性能定位用）", true],
		["probe_mm_stats", "弹幕 MM 统计（纹理种/实例数/大尺寸弹计数——审计§7 验证）", false]]:
		var pr := HBoxContainer.new()
		box.add_child(pr)
		var cb := CheckBox.new()
		cb.button_pressed = bool(THXKit.scenario_cfg.get(spec[0], spec[2]))
		cb.text = spec[1]
		cb.toggled.connect(func(on: bool):
			THXKit.scenario_cfg[spec[0]] = on
			## 【m129 B3 收口①】thx_kernel_cfg.json 写 content/（ContentFS——
			## 发布环境=exe 同级外置；开发环境=项目根外置——结构开放批复）
			if ContentFS.write_json("gameAssetBase/thx_kernel_cfg.json", THXKit.scenario_cfg):
				_set_status("探针 %s=%s 已落盘 content/（下次启动生效）" % [spec[0], "开" if on else "关"])
			else:
				_set_status("探针开关写盘失败（content/ 不可写）"))
		pr.add_child(cb)
	var sep := HSeparator.new()
	box.add_child(sep)
	var out := Label.new()
	out.name = "ProbeOut"
	out.text = "（待刷新）"
	out.add_theme_font_size_override("font_size", 13)
	box.add_child(out)
	return sc

func _refresh_probe() -> void:
	var page: Control = _top_pages.get("probe")
	if page == null:
		return
	var out: Label = page.find_child("ProbeOut", true, false)
	if out == null:
		return
	_collect_form()
	## 事件统计：按 tag 分组+材质引用缺失名单+表达式量
	var by_tag := {}
	var miss_tex: Array[String] = []
	var all_names: Array[String] = DanmakuTex.list_names()
	for k in GameGlobals.editor_textures:
		if not all_names.has(k):
			all_names.append(k)
	for ev in events:
		by_tag[ev.tag] = int(by_tag.get(ev.tag, 0)) + 1
		var tname := str(ev.texture).strip_edges()
		if tname != "" and not all_names.has(tname):
			miss_tex.append("%s→材质「%s」缺失" % [ev.event_name, tname])
	var lines: Array[String] = []
	lines.append("事件总数：%d" % events.size())
	for t in by_tag:
		lines.append("　%s：%d" % [t, by_tag[t]])
	lines.append("材质库：%d 种（含用户文件夹）" % all_names.size())
	lines.append("当前工程：%s" % (_project_path if _project_path != "" else "未保存"))
	lines.append("特殊判定盒开关：%s（Bullet.special_hitbox_enabled）" % ("开" if Bullet.special_hitbox_enabled else "关"))
	if miss_tex.is_empty():
		lines.append("材质引用缺失：无 ✓")
	else:
		lines.append("材质引用缺失：%d 处" % miss_tex.size())
		for m in miss_tex:
			lines.append("　" + m)
	## 编译状态（可行性检查轻量版：编译不落状态）
	var err_n := 0
	for ev2 in events:
		var errs: Array = ev2.compile()
		if not errs.is_empty():
			err_n += 1
	lines.append("编译错误事件：%d/%d" % [err_n, events.size()])
	## 【③-C 深化 20261112】角色表/时间轴/导入材质/判定盒绑定统计
	lines.append("角色表：%d 行｜时间轴：%d 条" % [CharaDB.load_all().size(), GameGlobals.editor_timelines.size()])
	lines.append("导入材质：%d 件（随 .thxp texture/ 打包）" % GameGlobals.editor_textures.size())
	var hb_n := 0
	for ev3 in events:
		if str(ev3.hitbox_name).strip_edges() != "":
			hb_n += 1
	lines.append("判定盒绑定：%d 件（含同显示）" % hb_n)
	out.text = "\n".join(lines)

## —— 主页面切换（懒建角色/时间轴页）——
func _show_main_page(key: String) -> void:
	for k in _pages:
		_pages[k].visible = (k == key)
	if key == "chara" and _pages["chara"].get_child_count() == 0:
		_pages["chara"].add_child(_build_chara_page())
	if key == "privates" and _pages["privates"].get_child_count() == 0:
		_pages["privates"].add_child(_build_privates_page())
	if key == "spell" and _pages["spell"].get_child_count() == 0:
		_pages["spell"].add_child(_build_spell_page())
	if key == "clip" and _pages["clip"].get_child_count() == 0:
		_pages["clip"].add_child(_build_clip_page()) ## 【m86 片段页】
	if key == "field" and _pages["field"].get_child_count() == 0:
		_pages["field"].add_child(_build_field_page()) ## 【m109 场地规则页】
	if key == "chapter" and _pages["chapter"].get_child_count() == 0:
		_pages["chapter"].add_child(_build_chapter_page()) ## 【m116 章节页（0.2.0 第一批）】
	if key == "firemap" and _pages["firemap"].get_child_count() == 0:
		_mount_page("firemap", _build_firemap_page()) ## 【m131 火力点配置图】
	if key == "clipview" and _pages["clipview"].get_child_count() == 0:
		_mount_page("clipview", _build_clipview_page()) ## 【m136 剪辑预览】
	if key == "logic" and _pages["logic"].get_child_count() == 0:
		_mount_page("logic", _build_logic_page()) ## 【m144 节点图】
	if key == "fieldcv" and _pages["fieldcv"].get_child_count() == 0:
		_mount_page("fieldcv", _build_fieldcv_page())
	if key == "chain" and _pages["chain"].get_child_count() == 0:
		_mount_page("chain", _build_chain_page()) ## 【m153 #9 顺序块链】 ## 【m146 场地画布】

## —— v2 工作区（m130 解答案§4：切换条→次级页签→现有页零丢失映射）——
## 【m172 作者令】火力点图→位置（火力点=位置设置的一种·页面重构=左网格+下火力点/右角色运动）
const _WS_TABS := {
	"chara": [["firemap", "位置"], ["chara", "数据表单"], ["privates", "杂兵"]],
	"danmaku": [["danmaku", "弹幕事件"], ["spell", "符卡"]],
	## 【m184 作者令·三催】关卡剪辑工作区=时间轴主界面（双击章进入章节剪辑）+
	## 章节数据+片段管理——"章节链"标签舍去（跨章流转=节点图承担）；"关卡"工作区撤除
	"clip": [["clipview", "关卡剪辑"], ["chapter", "章节数据"], ["clip", "片段管理"]],
	"logic": [["logic", "节点图"]],
	"field": [["fieldcv", "场地画布"], ["field", "规则表单"], ["formation", "排布"]],
}
## 【m172 作者令】页签独立配色（缺省=主红；消望插件"杂兵"=铁青——插件归属可辨）
const _WS_TAB_COLORS := {"privates": Color("3e5f6e")}

func _mount_page(key: String, ctrl: Control) -> void:
	## 【m149 #2 根因修复】_pages 四页宿主=Control.new()（非容器不布局子级）
	## ——builder 返回的 VBox/CenterContainer 无锚点=尺寸塌缩到 min（fieldcv
	## 画布 0×0 全空白；node_graph 溢出绘制=可见但判定区一条高=拖拽失效真根因）。
	## 满锚点挂载=子级随宿主满幅。
	_pages[key].add_child(ctrl)
	ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _on_ws_selected(key: String) -> void:
	_ws_current = key
	var tabs: Array = _WS_TABS.get(key, [[key, key]])
	if _shell_v2 != null:
		_shell_v2.set_header_tabs(tabs, _ws_pick, tabs[0][0], _WS_TAB_COLORS)
	_show_main_page(tabs[0][0])
	_mount_ws_docks(tabs[0][0])
	_apply_ws_assets(key) ## 【m191 作者令】左坞素材库随工作区换装（场地=消去）

func _ws_pick(page_key: String) -> void:
	_show_main_page(page_key)
	_mount_ws_docks(page_key) ## 【m189 作者令】子页切换=右坞随子页换装（位置=运动+模特/数据表单=弹幕）
	if page_key == "clipview":
		_cp_refresh() ## 【m192】切回剪辑预览页=按当前播放头重刷（改片段/章节后画布陈旧根除）
	if _shell_v2 != null:
		for k in _WS_TABS:
			for t in _WS_TABS[k]:
				if t[0] == page_key:
					_shell_v2.set_header_tabs(_WS_TABS[k], _ws_pick, page_key, _WS_TAB_COLORS)
					return

## =============================================================
## 【流程系统 F1·作者批复 20261214（批复 8/10）】逻辑工作区原地改造
## 一张节点图 = 一个脚本文件（gameAssetBase/scripts/<脚本名>.script.json，thx_flow_v2）；
## 节点语义与编译由内核 FlowGraph/FlowScriptStore 承担，编辑器不另开界面：
##   工具条行1=脚本文件管理（选择/新建/改名/删脚本/保存/示例）
##   工具条行2=作用范围下拉 + 添加节点（操作/触发器=节点菜单窗口；命题/选择器/代码块/删节点）
##   右坞=脚本实时检查（红错/琥珀提醒/等级/挂载反查）+ 选中节点检查器
##   底坞=编译产物预览（触发器 → 操作执行序列）
## 【流程 F2·作者 20261216】"下拉菜单的内容太多有些不方便"→ 工具条不再铺全量下拉：
##   作用范围下拉（角色/符卡/章节/场地/关卡）+「+操作/+触发器」弹节点菜单窗口
##   （ui_v2/flow_node_picker.gd：窗口内切范围·搜索·右栏介绍含义/形参/实装状态/出处）；
##   触发器节点内预设槽双击、右坞检查器换预设/换操作=同一个窗口。
## 【流程 F3 20261217·代码块（if/for）】作者批复"有分支或代码块（if/for）→顶部开口"。
## 【m206 20261219·作者批复】术语对齐：节点=一行代码/句式/数据；语块=花括号括注的若干行——
##   if/for/while 是**语句节点**（括号+语块起点/终点圆环）；「+语句」/菜单窗口「语句节点」组；
##   新节点接入位置=_ng_link_plan（选中节点之后／选中语句=接到它第一个语块末尾／链尾）——
##   只建新线、不重排、不补接（手动摆位+不自动接线）；右坞语句检查器=换种类+各语块成员；
##   底坞编译预览显示 if(…){…}else{…} / for(…){…} / while(…){…} 伪文本；warning 节点=琥珀框。
## =============================================================
var _ng = null ## node_graph 实例
var _ng_link_bevel := true ## 【m210】连线样式（本机偏好镜像——真源=editor_prefs.json；缺省开启·补丁 J）
var _ng_link_tunnel := true
var _ng_link_pm: PopupMenu = null ## 工具条「连线样式」菜单
var _ng_flow_pick: OptionButton = null
var _ng_script_name := "" ## 当前编辑脚本名（空=未命名草稿）
var _ng_scope_pick: OptionButton = null
var _ng_scope := "chara" ## 作用范围（PresetTriggers.SCOPES 键）——「+操作/+触发器」菜单窗口只列该范围的节点
var _ng_insp_title: LineEdit = null
var _ng_insp_box: VBoxContainer = null
var _ng_check_box: VBoxContainer = null
var _ng_bottom_lbl: Label = null
var _ng_loading := false

## 节点菜单窗口（每次打开新建实例——同符卡页流程工具范式；picked→on_pick）
func _ng_open_picker(kind: String, scope: String, on_pick: Callable) -> void:
	var cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/flow_node_picker.gd")
	var pk: PopupPanel = cls.new()
	pk.set("kind", kind)
	pk.set("scope", scope if scope != "" else _ng_scope)
	pk.connect("picked", func(_k: String, item: String): on_pick.call(item))
	pk.connect("scope_changed", _ng_set_scope)
	_dialog_reparent(pk, Vector2i(700, 470))

func _ng_set_scope(s: String) -> void:
	_ng_scope = s
	if _ng_scope_pick != null:
		for i in _ng_scope_pick.item_count:
			if str(_ng_scope_pick.get_item_metadata(i)) == s:
				_ng_scope_pick.select(i)
				break

## 范围下拉默认值=跟随当前脚本：挂载处（取最高等级者）→ 触发器预设的范围 → 最高操作的范围 → 保持
func _ng_scope_default() -> String:
	if _ng_script_name != "":
		var mounts := _ng_script_mounts(_ng_script_name)
		for s in ["level", "field", "chapter", "spell", "chara"]:
			if mounts.has(s):
				return s
	if _ng == null:
		return _ng_scope
	var trig_pre := ""
	var best_lv := -1
	for n0 in _ng.nodes:
		var n: Dictionary = n0
		if str(n.get("type", "")) == "trig":
			trig_pre = FlowGraph.preset_of(n)
		elif str(n.get("type", "")) == "func":
			var ol := OpLevels.level_of(str(n.get("func_op", "")))
			if ol > best_lv:
				best_lv = ol
	if trig_pre != "" and PresetTriggers.has(trig_pre):
		return PresetTriggers.scope_of(trig_pre)
	if best_lv >= 0:
		for op0 in _ng.nodes:
			if str((op0 as Dictionary).get("type", "")) == "func" and OpLevels.level_of(str((op0 as Dictionary).get("func_op", ""))) == best_lv:
				return FlowSignature.scope_of_op(str((op0 as Dictionary).get("func_op", "")))
	return _ng_scope

## 选中节点的换预设/换操作：范围默认=该节点当前项的方面（没有则=工具条范围）
func _ng_pick_for_node(nid: String, kind: String) -> void:
	var nd: Dictionary = _ng.get_node_by_id(nid)
	if nd.is_empty():
		return
	var sc := ""
	if kind == "trig":
		var pr := FlowGraph.preset_of(nd)
		sc = PresetTriggers.scope_of(pr) if pr != "" else _ng_scope
	else:
		var op := str(nd.get("func_op", ""))
		sc = FlowSignature.scope_of_op(op) if op != "" else _ng_scope
	_ng_open_picker(kind, sc, func(item: String):
		if not _ng.get_node_by_id(nid).is_empty():
			if kind == "trig":
				_ng.apply_preset_pick(nid, item)
			elif item != "":
				_ng.set_node_op(nid, item))

## 接续链尾节点（触发器→操作→操作…的最后一个；无触发器=空）
## 【流程 F3】只沿块后接续走（from_port 留空）——块体成员链首也从块 id 接续（from_port=
## body/else），不算链尾的下游，否则新节点会被接进块体
func _ng_chain_tail() -> Dictionary:
	var cur := {}
	for n0 in _ng.nodes:
		if str((n0 as Dictionary).get("type", "")) == "trig":
			cur = n0
			break
	if cur.is_empty():
		return {}
	## 步数上限=节点数（成环时编译器另报错，这里只防死循环）
	for _i in _ng.nodes.size() + 1:
		var nxt := {}
		for n1 in _ng.nodes:
			var ps: Array = (n1 as Dictionary).get("params", [])
			if ps.is_empty():
				continue
			var p0: Dictionary = ps[0]
			if str(p0.get("name", "")) == FlowGraph.SLOT_EXEC and str(p0.get("from", "")) == str(cur["id"]) \
					and str(p0.get("from_port", "")) == "":
				nxt = n1
				break
		if nxt.is_empty():
			break
		cur = nxt
	return cur

## 【流程 F3/m206】新节点接入接续链的位置（加节点前先取当前选中——add_node 会把选中改成新节点）：
##   选中操作/触发器节点=接在它之后（已有下游=插在中间）；选中的是语句节点=接到它第一个语块
##   的末尾（「终点」之前）；其余（未选/命题/选择器）=接续链尾。无触发器=落在画布中央，待手动接线。
##   落点坐标：所选节点右侧一步／语块末位成员右侧一步（空语块=语块标题行下方）——不排版，
##   新节点落定后由用户自己挪。返回 {"pos": 新节点落点, "after": {"node", "port"}（空=不接线）}
func _ng_link_plan(prev_sel: Dictionary) -> Dictionary:
	## 【m207·作者 20261224】画布取值=40px 网格（游戏场地取值档位沿用）——新建落点吸附 40 的倍数
	var plan := {"pos": _ng_node_base_pos().snapped(Vector2(40, 40)), "after": {}}
	if not prev_sel.is_empty():
		if FlowGraph.is_block_node(prev_sel):
			var port := str(FlowGraph.block_regions(prev_sel)[0])
			var tail := FlowGraph.block_end(_ng.nodes, str(prev_sel["id"]), port)
			if not tail.is_empty():
				plan["after"] = {"node": tail, "port": ""}
				plan["pos"] = (tail["pos"] as Vector2) + Vector2(FlowGraph.node_w(tail, _ng.nodes) + (FlowGraph.STEP_X - FlowGraph.NODE_W), 0.0)
			else:
				plan["after"] = {"node": prev_sel, "port": port}
				plan["pos"] = (prev_sel["pos"] as Vector2) + Vector2(FlowGraph.BLK_PAD_OUT + FlowGraph.BLK_PAD_IN,
					FlowGraph.BLK_HEAD + FlowGraph.BLK_ROW * ((prev_sel.get("params", []) as Array).size()) + FlowGraph.BLK_ROW + 6.0)
			return plan
		var pt := str(prev_sel.get("type", ""))
		if pt == "trig" or pt == "func" or pt == "flow":
			plan["after"] = {"node": prev_sel, "port": ""}
			plan["pos"] = (prev_sel["pos"] as Vector2) + Vector2(FlowGraph.node_w(prev_sel, _ng.nodes) + (FlowGraph.STEP_X - FlowGraph.NODE_W), 0.0)
			return plan
	## 【m207·作者裁定 2/3】没有选取=单独成节点（不自动接链尾）——接线全部手动；
	## 有选取才直接接续在所选节点之后
	return plan

## 按 _ng_link_plan 的方案把新节点 nid 接入（返回状态栏说明）。只建这一次插入要求的线
## （FlowGraph.insert_after：接在指定上游之后，上游原来的下游改接在它后面）——不重排、不补接
func _ng_link_apply(nid: String, plan: Dictionary) -> String:
	var nn: Dictionary = _ng.get_node_by_id(nid)
	if nn.is_empty():
		return "（未接线）"
	var after: Variant = plan.get("after", {})
	if after is Dictionary and (after as Dictionary).is_empty():
		return "（未选取——节点单独放置；手动拉线接入，或拖到语块的起点/终点圆环）"
	if after is Dictionary and not (after as Dictionary).is_empty():
		var ab: Dictionary = after
		var up: Dictionary = ab["node"]
		if FlowGraph.insert_after(_ng.nodes, up, str(ab.get("port", "")), nn):
			_ng.graph_changed.emit() ## 接线后立即重编译（新节点接入的那一刻就出红/琥珀框与检查面板）
			if FlowGraph.is_block_node(up):
				return "（已接进「%s」的「%s」语块）" % [FlowScript.block_zh(FlowGraph.block_kind_of(up)), FlowGraph.port_zh(up, str(ab.get("port", "")))]
			return "（已接在所选节点之后）" if not FlowGraph.successors(_ng.nodes, nid, "").is_empty() else "（已接在链尾）"
		return "（未接线：把「接续」槽连到上游右侧出口，或把节点拖到语块的「起点」/「终点」圆环上）"
	return "（未接线：把「接续」槽连到上游右侧出口）"

func _ng_node_base_pos() -> Vector2:
	var base: Vector2 = _ng.size / 2.0 - Vector2(130, 40)
	if base.x < 40.0 or base.y < 40.0:
		base = Vector2(140, 100)
	return base

func _build_logic_page() -> Control:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 3)
	## 工具条行 1：脚本文件管理（拆两行+11 号字防 1152×648 默认窗横向溢出）
	var tools_file := HBoxContainer.new()
	tools_file.add_theme_constant_override("separation", 3)
	v.add_child(tools_file)
	_ng_flow_pick = OptionButton.new()
	_ng_flow_pick.clip_text = true
	_ng_flow_pick.fit_to_longest_item = false
	_ng_flow_pick.add_theme_font_size_override("font_size", 11)
	_ng_flow_pick.custom_minimum_size = Vector2(150, 0)
	_ng_flow_pick.item_selected.connect(func(i: int):
		if _ng_loading or i < 0 or i >= _ng_flow_pick.item_count:
			return
		var sn := str(_ng_flow_pick.get_item_metadata(i))
		if sn != "":
			_ng_load_script(sn))
	tools_file.add_child(_ng_flow_pick)
	for fbtn in [["+新建", Callable(self, "_ng_new_script_dialog").bind(false)],
		["改名", Callable(self, "_ng_rename_script_dialog")],
		["删脚本", Callable(self, "_ng_delete_script_dialog")],
		["💾保存", Callable(self, "_ng_flow_save")],
		["↺示例", Callable(self, "_ng_demo")]]:
		var b := Button.new()
		b.text = str(fbtn[0])
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 11)
		b.pressed.connect(fbtn[1])
		tools_file.add_child(b)
	## 工具条行 2：【流程 F2】作用范围下拉 + 添加节点（操作/触发器=节点菜单窗口）
	## 【m210·作者 20261226】"顶上的新建按钮太多，最好适当隔开，但不要分组"——间距 3→10、
	## 窄窗口自动折行（HFlowContainer）；不加分组框/分隔线/组名
	var tools_node := HFlowContainer.new()
	tools_node.add_theme_constant_override("h_separation", 10)
	tools_node.add_theme_constant_override("v_separation", 4)
	v.add_child(tools_node)
	var scope_o := OptionButton.new()
	scope_o.clip_text = true
	scope_o.fit_to_longest_item = false
	scope_o.add_theme_font_size_override("font_size", 11)
	scope_o.custom_minimum_size = Vector2(96, 0)
	scope_o.tooltip_text = "作用范围：「+操作」「+触发器」的节点菜单窗口只列这一方面的节点（窗口内也能切换）\n低等级操作在任何脚本中都可用"
	for s0 in PresetTriggers.SCOPES:
		scope_o.add_item("范围：" + PresetTriggers.scope_zh(str(s0)))
		scope_o.set_item_metadata(scope_o.item_count - 1, str(s0))
	_ng_scope_pick = scope_o
	_ng_set_scope(_ng_scope)
	scope_o.item_selected.connect(func(i: int): _ng_set_scope(str(scope_o.get_item_metadata(i))))
	tools_node.add_child(scope_o)
	var tn_tips := {
		"func": "操作节点：选一个操作——弹出节点菜单窗口（按作用范围分组，右栏介绍这个操作是干什么的）。\n新节点接在所选节点之后（未选=接续链尾）",
		"trig": "触发器节点：选一个预设——弹出节点菜单窗口（按作用范围分组，右栏介绍这个触发器是干什么的）。\n一张图只有一个触发器节点：已有则改它的预设",
		"prop": "命题嵌套：左式 比较 右式 → 输出一条命题（三角端口）。\n例：chaptertime >= 60——拉线接到触发器的「条件」槽或操作的命题形参",
		"tsel": "目标选择器：单击「选择器」槽=向导选取已有的选择器。种类决定返回：单数=一个角色（菱形口）／复数=角色列表（日字口）。\n「满足命题的…」类可填条件，或把「命题」节点拉线到「条件」槽——输出拉线接到「目标」「角色选择器」形参槽",
		"blk": "语句节点（如果 if／循环 for／当…时 while）——括号内是条件/遍历，花括号部分=语块：每个语块有「起点」「终点」两个圆环，语块范围=起点→成员链→终点的连线。\n成员由你自己摆；从「起点」圆环拉线到节点=接最前，从节点拉线到「终点」圆环=接最后，拖着节点放到圆环/连线上同理。\n「循环」的括号填数字=重复 N 次（循环变量 i），填任何角色选择器=逐个执行。\n「如果」可加「否则如果」分支（选中语句→右坞检查器「＋否则如果」）。新语句接在所选节点之后（选中语句=接到它的语块末尾）",
		"q": "查询节点：单击右侧=向导窗口选取要查询的数据（分类+搜索+右栏介绍）→ 输出数字。\n单行节点——按住右侧输出口拉线接到数值形参槽；实体·触发者编号uid=当前触发主体、实体·符卡发送者编号=符卡的主人",
		"op": "运算节点：左·运算符（下拉）·右 → 数字（输出自带括号，不怕优先级）。\n例：查询「当前血量」× 常量「10」",
		"cst": "常量节点：一行文本（数字/文本/选择器裸名 self、player、enemies）",
		"qury": "检索器：选择器（向导选取）＋方式（第一个/随机/最近/第N位）→ 场上一个个体（单实体·菱形口）。\n直接接「取参」的编号槽可查它的任何参数",
		"uby": "取参：按实体编号（uid）查它的参数当前值（x/y/hp/ap/pp…——单击「参数」槽=向导选取）。\n相当于当年弹幕的 getChara()——按编号查参数",
		"lget": "列表运算：场内角色列表/场内弹幕列表（或选择器节点拉线）的 合并+、交集&、差集-、拼接pair。\n交集遇单数一侧时结果=要么空要么那一个（输出变单实体口）",
		"nth": "取位：从列表取出第 N 位（单实体·菱形口）——列表喂给单数参数前先取位",
	}
	## 【流程 F3/m206】「+流程」（旧直通块）→「+语句」（如果/循环/当…时——括号+语块起点/终点）
	## 【m209·补投】m208 承诺的＋查询/＋运算/＋常量三按钮在调试迭代中遗失（提交说明有、代码无）——
	## 本轮补投并新增四节点按钮；数据节点一律单独成节点·40px 网格落点
	for tn in [["+操作", "func"], ["+触发器", "trig"], ["+命题", "prop"], ["+选择器", "tsel"], ["+语句", "blk"],
		["+查询", "q"], ["+运算", "op"], ["+常量", "cst"], ["+检索器", "qury"], ["+取参", "uby"],
		["+列表", "lget"], ["+取位", "nth"]]:
		var b2 := Button.new()
		b2.text = str(tn[0])
		b2.focus_mode = Control.FOCUS_NONE
		b2.add_theme_font_size_override("font_size", 11)
		b2.tooltip_text = str(tn_tips.get(str(tn[1]), ""))
		b2.pressed.connect(_ng_add.bind(str(tn[1])))
		tools_node.add_child(b2)
	var delb := Button.new()
	delb.text = "🗑删节点"
	delb.tooltip_text = "删除选中节点（左键拖框/Shift+左键 多选=一并删；多选的整体拖动同理）——指向它的连线一并断开，不会自动接到别处（要接请自己拉线）"
	delb.focus_mode = Control.FOCUS_NONE
	delb.add_theme_font_size_override("font_size", 11)
	delb.pressed.connect(_ng_del_sel)
	tools_node.add_child(delb)
	## 【m210·作者 20261226】"建议添加钝角折线和交叉点隧道功能，并将其放在设置中允许用户修改"
	## ——工具条「连线样式」菜单（两项可同时开；与设置页「节点图连线」勾选框同源）
	var lb_mb := MenuButton.new()
	lb_mb.text = "连线样式"
	lb_mb.flat = false
	lb_mb.focus_mode = Control.FOCUS_NONE
	lb_mb.add_theme_font_size_override("font_size", 11)
	lb_mb.tooltip_text = "节点之间连线的画法（本机偏好，不随工程走；「项目设置→设置」里也能改）"
	var lb_pm: PopupMenu = lb_mb.get_popup()
	lb_pm.add_check_item("钝角折线（转角处切成 45° 斜边，不走直角）", 0)
	lb_pm.add_check_item("交叉点隧道（两线交叉处，下层线断开一小段——好认哪条是哪条）", 1)
	lb_pm.hide_on_checkable_item_selection = false ## 勾完不关菜单——两项可以连着勾
	lb_pm.about_to_popup.connect(_ng_linestyle_sync)
	lb_pm.index_pressed.connect(_ng_linestyle_toggled)
	_ng_link_pm = lb_pm
	tools_node.add_child(lb_mb)
	var ng_cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/node_graph.gd")
	_ng = ng_cls.new()
	_ng.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ng.size_flags_vertical = Control.SIZE_EXPAND_FILL
	## 【流程 F3】画布包滚动容器：节点图内容随节点范围撑大（node_graph._update_content_size），
	## 链/代码块超出可视区时出滚动条——默认窗 1152×648 下画布仅 659×439，第三个链节点起
	## 原本被右缘裁掉且无法到达
	var ng_scroll := ScrollContainer.new()
	ng_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ng_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	ng_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	ng_scroll.add_child(_ng)
	_ng.selection_changed.connect(_ng_sel_changed)
	_ng.graph_changed.connect(_ng_on_graph_changed)
	_ng.preset_pick_requested.connect(func(nid: String): _ng_pick_for_node(nid, "trig"))
	_ng.wizard_requested.connect(_ng_open_wizard) ## 【m210】长目录的选取向导（查询/选择器/参数目录/列表来源）
	_ng_linestyle_apply() ## 【m210】连线样式偏好（本机偏好）
	v.add_child(ng_scroll)
	_refresh_ng_scripts()
	var existing := FlowScriptStore.list_names()
	if not existing.is_empty():
		_ng_load_script(existing[0])
	else:
		_ng_demo()
	return v

func _refresh_ng_scripts(select_name := "") -> void:
	if _ng_flow_pick == null:
		return
	var prev := select_name if select_name != "" else _ng_script_name
	_ng_loading = true
	_ng_flow_pick.clear()
	var names := FlowScriptStore.list_names()
	var sel_i := -1
	for sn in names:
		_ng_flow_pick.add_item(sn)
		var idx := _ng_flow_pick.item_count - 1
		_ng_flow_pick.set_item_metadata(idx, sn)
		if sn == prev:
			sel_i = idx
	if _ng_flow_pick.item_count == 0 or sel_i < 0:
		var draft_lbl := "（未命名草稿）" if prev == "" else ("（草稿：" + prev + "）")
		_ng_flow_pick.add_item(draft_lbl)
		_ng_flow_pick.set_item_metadata(_ng_flow_pick.item_count - 1, "")
		_ng_flow_pick.select(_ng_flow_pick.item_count - 1)
	else:
		_ng_flow_pick.select(sel_i)
	_ng_loading = false

func _ng_load_script(sname: String) -> bool:
	if _ng == null or sname.strip_edges() == "":
		return false
	var g := FlowScriptStore.read_graph(sname)
	if not bool(g.get("ok", false)):
		_set_status("载入脚本失败：%s" % str(g.get("msg", "")))
		return false
	_ng_loading = true
	_ng_script_name = sname.strip_edges()
	_ng.set_nodes(g.get("nodes", []))
	_ng_loading = false
	_refresh_ng_scripts(_ng_script_name)
	_ng_set_scope(_ng_scope_default()) ## 【流程 F2】范围下拉跟随脚本
	_ng_sel_changed({})
	_ng_on_graph_changed()
	_set_status("已载入脚本「%s」（%s）" % [_ng_script_name, FlowScriptStore.path_of(_ng_script_name)])
	return true

## 脚本的挂载处（种类键 chara/spell/chapter/field/level——范围下拉默认值与右坞反查共用）
func _ng_script_mounts(sn: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not FlowScriptStore.charas_mounting(sn).is_empty():
		out.append("chara")
	if not FlowScriptStore.spells_mounting(sn, _spell_dataset()).is_empty():
		out.append("spell")
	if not FlowScriptStore.chapters_mounting(sn, _ch_rows).is_empty():
		out.append("chapter")
	if not FlowScriptStore.field_mounting_rows(sn, _fr_rows_get()).is_empty():
		out.append("field")
	if FlowScriptStore.level_mounting(sn):
		out.append("level")
	return out

## 符卡数据集（编辑器工作集优先；未建工作集=内核注册表）
func _spell_dataset() -> Array:
	return GameGlobals.editor_spells if not GameGlobals.editor_spells.is_empty() else THXKit.spell_cards.values()

## 场地规则编辑工作副本（首次取用=读盘；场地画布/表单页同源）
func _fr_rows_get() -> Array:
	if _fr_rows.is_empty():
		_fr_rows = FieldRules.csv_rows()
	return _fr_rows

## 场地规则工作副本落盘并重注册（挂载引用同步后用——与规则表单页「保存」同口径）
func _fr_rows_save() -> String:
	var err: String = FieldRules.save_csv_rows(_fr_rows, THXKit.kpath("res://addons/thx_gamekit/data/field_rules.csv"))
	if err == "":
		FieldRules.clear()
		FieldRules.load_csv(THXKit.kpath("res://addons/thx_gamekit/data/field_rules.csv"))
	return err

func _ng_create_script_apply(sname: String, use_current := false) -> String:
	var clean := sname.strip_edges()
	var ne := FlowScriptStore.name_error(clean)
	if ne != "":
		return ne
	if FlowScriptStore.exists(clean):
		return "已存在同名脚本：%s" % clean
	var nodes_to_save: Array = _ng.nodes if (use_current and _ng != null) else [FlowGraph.make_node("trig", FlowGraph.START_POS, "trig")]
	var w := FlowScriptStore.write_graph(clean, nodes_to_save)
	if not bool(w.get("ok", false)):
		return str(w.get("msg", "保存失败"))
	_ng_script_name = clean
	if not use_current and _ng != null:
		_ng_loading = true
		_ng.set_nodes(nodes_to_save)
		_ng_loading = false
	_refresh_ng_scripts(clean)
	_ng_sel_changed({})
	_ng_on_graph_changed()
	_refresh_trigger_list()
	if _asset_mode == "逻辑":
		_asset_cat("逻辑")
	return ""

func _ng_new_script_dialog(save_current := false) -> void:
	var dlg := AcceptDialog.new()
	dlg.title = "保存为新脚本" if save_current else "新建流程脚本"
	dlg.dialog_text = "输入脚本名（即文件名，保存于 gameAssetBase/scripts/<名>.script.json）："
	var le := LineEdit.new()
	le.placeholder_text = "例如 ch1_opener"
	dlg.add_child(le)
	_dialog_reparent(dlg)
	dlg.confirmed.connect(func():
		var err := _ng_create_script_apply(le.text, save_current)
		_set_status("已创建并保存脚本「%s」" % _ng_script_name if err == "" else "新建失败：" + err))
	dlg.popup_centered(Vector2i(420, 140))

func _ng_rename_script_apply(old_name: String, new_name: String) -> String:
	var on := old_name.strip_edges()
	var nn := new_name.strip_edges()
	if on == "" or not FlowScriptStore.exists(on):
		return "当前未打开已保存的脚本"
	if nn == on:
		return "新旧脚本名相同"
	var err := FlowScriptStore.rename(on, nn)
	if err != "":
		return err
	## 同步挂载引用：章节 scripts 列 + 关卡 level_scripts
	var ch_touched := 0
	for r0 in _ch_rows:
		var r: Dictionary = r0
		var lst := FlowScriptStore.parse_list(str(r.get("scripts", "")))
		var changed := false
		for i in lst.size():
			if lst[i] == on:
				lst[i] = nn
				changed = true
		if changed:
			r["scripts"] = FlowScriptStore.join_list(lst)
			ch_touched += 1
	var lvs := FlowScriptStore.level_scripts()
	var lv_changed := false
	for i2 in lvs.size():
		if lvs[i2] == on:
			lvs[i2] = nn
			lv_changed = true
	if lv_changed:
		FlowScriptStore.set_level_scripts(lvs)
	## 【流程 F2】角色/符卡（内核直接写回）+ 场地规则工作副本（落盘并重注册）
	var n_ref: int = FlowScriptStore.rename_refs(on, nn, _spell_dataset())
	var n_fr: int = FlowScriptStore.rename_refs_rows(_fr_rows_get(), on, nn)
	if n_fr > 0:
		_fr_rows_save()
	_ng_script_name = nn
	_refresh_ng_scripts(nn)
	_ng_on_graph_changed()
	_refresh_trigger_list()
	if _asset_mode == "逻辑":
		_asset_cat("逻辑")
	var extra := ""
	if n_ref > 0 or n_fr > 0:
		extra = "；同步 角色/符卡 %d 处、场地规则 %d 处挂载" % [n_ref, n_fr]
	if ch_touched > 0:
		_set_status("已重命名「%s」→「%s」（同步 %d 个章节挂载，请章节页保存落盘%s）" % [on, nn, ch_touched, extra])
	else:
		_set_status("已重命名脚本「%s」→「%s」%s" % [on, nn, extra])
	return ""

func _ng_rename_script_dialog() -> void:
	if _ng_script_name == "" or not FlowScriptStore.exists(_ng_script_name):
		_set_status("请先保存或打开一个脚本再改名")
		return
	var old_n := _ng_script_name
	var dlg := AcceptDialog.new()
	dlg.title = "重命名流程脚本"
	dlg.dialog_text = "将脚本「%s」改名为（会同步更新章节与关卡挂载引用）：" % old_n
	var le := LineEdit.new()
	le.text = old_n
	dlg.add_child(le)
	_dialog_reparent(dlg)
	dlg.confirmed.connect(func():
		var err := _ng_rename_script_apply(old_n, le.text)
		if err != "":
			_set_status("改名失败：" + err))
	dlg.popup_centered(Vector2i(440, 140))

func _ng_delete_script_apply(sname: String) -> bool:
	var sn := sname.strip_edges()
	if sn == "" or not FlowScriptStore.exists(sn):
		return false
	if not FlowScriptStore.delete(sn):
		return false
	for r0 in _ch_rows:
		var r: Dictionary = r0
		var lst := FlowScriptStore.parse_list(str(r.get("scripts", "")))
		if lst.has(sn):
			var kept := PackedStringArray()
			for x in lst:
				if x != sn:
					kept.append(x)
			r["scripts"] = FlowScriptStore.join_list(kept)
	var lvs := FlowScriptStore.level_scripts()
	if lvs.has(sn):
		var kept_lv := PackedStringArray()
		for x2 in lvs:
			if x2 != sn:
				kept_lv.append(x2)
		FlowScriptStore.set_level_scripts(kept_lv)
	## 【流程 F2】角色/符卡（内核直接写回）+ 场地规则工作副本
	FlowScriptStore.remove_refs(sn, _spell_dataset())
	if FlowScriptStore.remove_refs_rows(_fr_rows_get(), sn) > 0:
		_fr_rows_save()
	if _ng_script_name == sn:
		_ng_script_name = ""
		var rem := FlowScriptStore.list_names()
		if not rem.is_empty():
			_ng_load_script(rem[0])
		elif _ng != null:
			_ng_loading = true
			_ng.set_nodes([FlowGraph.make_node("trig", FlowGraph.START_POS, "trig")])
			_ng_loading = false
			_refresh_ng_scripts()
			_ng_on_graph_changed()
	else:
		_refresh_ng_scripts(_ng_script_name)
	_refresh_trigger_list()
	if _asset_mode == "逻辑":
		_asset_cat("逻辑")
	return true

func _ng_delete_script_dialog() -> void:
	if _ng_script_name == "" or not FlowScriptStore.exists(_ng_script_name):
		_set_status("当前草稿尚未保存，无需删除文件")
		return
	var sn := _ng_script_name
	var refs: PackedStringArray = FlowScriptStore.chapters_mounting(sn, _ch_rows)
	var lv_ref := FlowScriptStore.level_mounting(sn)
	var ref_txt := ""
	if lv_ref:
		ref_txt += "关卡、"
	if not refs.is_empty():
		ref_txt += "章节(" + ",".join(refs) + ")、"
	## 【流程 F2】角色/符卡/场地挂载反查
	var cs := FlowScriptStore.charas_mounting(sn)
	if not cs.is_empty():
		ref_txt += "角色(" + ",".join(cs) + ")、"
	var ss := FlowScriptStore.spells_mounting(sn, _spell_dataset())
	if not ss.is_empty():
		ref_txt += "符卡(" + ",".join(ss) + ")、"
	var fs := FlowScriptStore.field_mounting_rows(sn, _fr_rows_get())
	if not fs.is_empty():
		ref_txt += "场地(" + ",".join(fs) + ")、"
	var dlg := ConfirmationDialog.new()
	dlg.title = "删除流程脚本"
	dlg.dialog_text = "确认删除脚本文件「%s」？%s" % [sn,
		"\n⚠ 当前被挂载于：" + ref_txt.trim_suffix("、") + "（删除后将自动卸载）" if ref_txt != "" else ""]
	_dialog_reparent(dlg)
	dlg.confirmed.connect(func():
		if _ng_delete_script_apply(sn):
			_set_status("已删除脚本「%s」" % sn)
		else:
			_set_status("删除脚本失败：「%s」" % sn))
	dlg.popup_centered(Vector2i(420, 140))

func _ng_flow_save() -> void:
	if _ng == null:
		return
	if _ng_script_name == "":
		_ng_new_script_dialog(true)
		return
	var w := FlowScriptStore.write_graph(_ng_script_name, _ng.nodes)
	_ng_on_graph_changed()
	if not bool(w.get("ok", false)):
		_set_status("拒存「%s」：%s" % [_ng_script_name, str(w.get("msg", ""))])
		return
	_refresh_ng_scripts(_ng_script_name)
	_refresh_trigger_list()
	if _asset_mode == "逻辑":
		_asset_cat("逻辑")
	var wc: int = (w.get("warnings", PackedStringArray()) as PackedStringArray).size()
	_set_status("已保存脚本「%s」%s（%s）" % [_ng_script_name,
		"（含 %d 条提醒）" % wc if wc > 0 else "", FlowScriptStore.path_of(_ng_script_name)])

## 【流程 F2】添加节点入口：「+操作」「+触发器」=节点菜单窗口（按作用范围分组+介绍）；
## 命题/选择器=单种节点直接加（介绍见按钮悬停提示）；「+语句」=加一个如果语句
## （循环/当…时=节点菜单窗口「+操作→语句节点」组里选，或选中语句后在右坞换成别的种类）
func _ng_add(type: String) -> void:
	if _ng == null:
		return
	if type == "func":
		_ng_open_picker("func", _ng_scope, _ng_add_func_op)
		return
	if type == "trig":
		_ng_open_picker("trig", _ng_scope, _ng_pick_trig_add)
		return
	if type == "blk":
		_ng_add_func_op("if")
		return
	var pos: Vector2 = _ng_node_base_pos().snapped(Vector2(40, 40))
	var _ov := 0
	for n0 in _ng.nodes: ## 【m208】同位叠放会让点击命中的只是顶层节点——新节点向上逐格错开
		if (n0["pos"] as Vector2).distance_to(pos) < 8.0:
			_ov += 1
	pos.y -= 40.0 * _ov ## 【m207】画布取值=40px 网格
	_ng.add_node(type, pos)

## 菜单窗口选定了操作/语句节点：新节点接入接续链（接入位置见 _ng_link_plan——
## 选中节点之后／选中语句=接到它的语块末尾／链尾；无触发器=落在画布中央，待手动接线）
func _ng_add_func_op(op: String) -> void:
	if _ng == null or op == "":
		return
	var prev_sel: Dictionary = _ng.get_node_by_id(_ng.sel_id) ## 加节点前先取（add_node 会改选中）
	var plan := _ng_link_plan(prev_sel)
	if op in FlowSignature.BLOCK_OPS:
		## 【流程 F3/m206】语句节点（如果/循环/当…时——括号+语块起点/终点圆环）
		var bid: String = _ng.add_node("blk", plan["pos"] as Vector2, op)
		var how := _ng_link_apply(bid, plan)
		var bdoc := FlowSignature.doc_of(op)
		_set_status("已添加语句节点「%s」%s——%s；从它的「语块起点」圆环拉线到某个节点=接进语块" % [op, how, str(bdoc.get("zh", ""))])
		return
	var nid: String = _ng.add_node("func", plan["pos"] as Vector2)
	_ng.set_node_op(nid, op)
	var how2 := _ng_link_apply(nid, plan)
	var doc := FlowSignature.doc_of(op)
	_set_status("已添加操作节点「%s」%s——%s" % [op, how2, str(doc.get("zh", ""))])

## 菜单窗口选定了触发器预设：已有触发器节点=改它的预设（一张图只能有一个），没有=新建
func _ng_pick_trig_add(preset: String) -> void:
	for n0 in _ng.nodes:
		if str((n0 as Dictionary).get("type", "")) == "trig":
			_ng.apply_preset_pick(str((n0 as Dictionary)["id"]), preset)
			_set_status("已有触发器节点——已把它的预设改为「%s」" % preset)
			return
	var nid: String = _ng.add_node("trig", FlowGraph.START_POS)
	_ng.apply_preset_pick(nid, preset)

func _ng_del_sel() -> void:
	if _ng != null:
		var cnt: int = _ng.sel_ids.size() ## 【m210】多选一并删
		_ng.delete_selected()
		if cnt > 0:
			_set_status("已删除 %d 个节点——指向它们的连线一并断开，不会自动接到别处（要接请自己拉线）" % cnt)

## 【m210·作者 20261226】"应该做一个向导，负责方便用户选择到想要的参数（而减少帮助/外部介绍
## 文档的依赖）"——长目录不塞下拉：查询目录/选择器/实体参数/列表来源 走向导窗口
## （分类+搜索+右栏介绍：含义/返回什么/怎么接）。当前值带入预选。
func _ng_open_wizard(nid: String, pi: int, kind: String) -> void:
	if _ng == null:
		return
	var n: Dictionary = _ng.get_node_by_id(nid)
	if n.is_empty() or pi >= (n["params"] as Array).size():
		return
	var cur := str(((n["params"] as Array)[pi] as Dictionary).get("value", ""))
	if kind == "selector" and str(n.get("type", "")) == "tsel":
		var ps: Array = n["params"] ## 选择器节点=种类/条件/类型分写三槽 → 整段文本带入向导
		cur = FlowGraph.selector_text(str((ps[0] as Dictionary).get("value", "")),
			str((ps[1] as Dictionary).get("value", "")) if ps.size() > 1 else "",
			str((ps[2] as Dictionary).get("value", "")) if ps.size() > 2 else "")
	if kind.begins_with("dyn:"): ## 数据源目录（弹幕事件/片段/符卡/操作名/规则 tag）——此前只能打字的槽
		var ext: Array = _ng_dyn_items(kind.substr(4))
		kind = "ext"
		cur = str(((n["params"] as Array)[pi] as Dictionary).get("value", ""))
		_ext_items = ext
	var cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/flow_param_wizard.gd")
	var wz: PopupPanel = cls.new()
	wz.set("kind", kind)
	wz.set("cur_key", cur)
	if kind == "ext":
		wz.set("ext_items", _ext_items)
	wz.connect("picked", _ng_wizard_picked.bind(nid, pi))
	_dialog_reparent(wz, Vector2i(780, 470))

func _ng_wizard_picked(kind: String, v: Dictionary, nid: String, pi: int) -> void:
	if _ng == null:
		return
	if kind == "selector":
		_ng.apply_selector_pick(nid, pi, str(v.get("key", "")), str(v.get("cond", "")), str(v.get("extra", "")))
		_set_status("已选选择器「%s」——单数=返回一个角色（菱形口）／复数=返回角色列表（日字口）" % str(v.get("text", "")))
	else:
		_ng.apply_param_pick(nid, pi, str(v.get("text", "")))
		_set_status("已选取「%s」（拉线接入的槽以线为准）" % str(v.get("text", "")))

var _ext_items: Array = [] ## 向导的外部目录（_ng_open_wizard → 向导实例，同帧传递）

## 【m210·地毯式盘点】本该选取却靠打字的槽——数据源目录（向导 kind=dyn:<源>）
##   events=弹幕事件名（弹幕操作/弹幕选择）  clips=片段名  spells=符卡名  ops=操作名  rule_tags=场地规则 tag
func _ng_dyn_items(src: String) -> Array:
	var out: Array = []
	var seen := {}
	match src:
		"events":
			for ev in events:
				var nm := str(ev.event_name).strip_edges()
				if nm != "" and not seen.has(nm):
					seen[nm] = true
					out.append([nm, "弹幕事件「%s」" % nm])
		"clips":
			for k in THXKit.clips.keys():
				var nm2 := str(k)
				if nm2 != "" and not seen.has(nm2):
					seen[nm2] = true
					out.append([nm2, "片段「%s」" % nm2])
		"spells":
			for sp0 in _spell_dataset():
				if sp0 is SpellData:
					var nm3 := str((sp0 as SpellData).spell_name).strip_edges()
					if nm3 != "" and not seen.has(nm3):
						seen[nm3] = true
						out.append([nm3, "符卡「%s」" % nm3])
		"ops":
			for sc in ["chara", "spell", "chapter", "field", "level"]:
				for op0 in FlowSignature.op_names(sc):
					var opn := str(op0)
					if opn == "" or seen.has(opn):
						continue
					seen[opn] = true
					var od: Dictionary = FlowSignature.doc_of(opn)
					out.append([opn, "%s——%s" % [opn, str(od.get("zh", "")) if not od.is_empty() else "（无说明）"]])
		"rule_tags":
			for r0 in _fr_rows_get():
				var tg := str((r0 as Dictionary).get("tag", "")).strip_edges()
				if tg != "" and not seen.has(tg):
					seen[tg] = true
					out.append([tg, "规则 %s" % tg])
	return out

## 【m210】连线样式偏好：读 editor_prefs.json（本机偏好）→ 节点图
func _ng_linestyle_apply() -> void:
	if _ng == null:
		return
	var prefs: Dictionary = _load_editor_prefs()
	_ng_link_bevel = bool(prefs.get("ng_link_bevel", true)) ## 缺省开启（本机偏好里没存过=开）
	_ng_link_tunnel = bool(prefs.get("ng_link_tunnel", true))
	_ng.set_link_prefs(_ng_link_bevel, _ng_link_tunnel)
	_ng_linestyle_sync()

## 工具条菜单点选（新状态=取反——不依赖菜单自带的勾选翻转时序）
func _ng_linestyle_toggled(idx: int) -> void:
	_ng_linestyle_set(not (_ng_link_bevel if idx == 0 else _ng_link_tunnel), idx)

## 写偏好→节点图→各处勾选态同步（工具条菜单/设置页勾选框；设置页可有两份=顶页与项目设置窗）
func _ng_linestyle_set(on: bool, idx: int) -> void:
	var nm := "钝角折线连线" if idx == 0 else "交叉点隧道"
	if idx == 0:
		_ng_link_bevel = on
		_set_editor_pref("ng_link_bevel", on)
	else:
		_ng_link_tunnel = on
		_set_editor_pref("ng_link_tunnel", on)
	if _ng != null:
		_ng.set_link_prefs(_ng_link_bevel, _ng_link_tunnel)
	_ng_linestyle_sync()
	_set_status("节点图连线·%s：%s（本机偏好——立即生效）" % [nm, "开" if on else "关"])

func _ng_linestyle_sync() -> void:
	if _ng_link_pm != null:
		_ng_link_pm.set_item_checked(0, _ng_link_bevel)
		_ng_link_pm.set_item_checked(1, _ng_link_tunnel)
	var roots: Array = [_page_holder, _proj_win]
	for r0 in roots:
		if r0 == null:
			continue
		var cbv: CheckBox = (r0 as Node).find_child("NgLinkBevel", true, false)
		if cbv != null:
			cbv.set_pressed_no_signal(_ng_link_bevel)
		var ctv: CheckBox = (r0 as Node).find_child("NgLinkTunnel", true, false)
		if ctv != null:
			ctv.set_pressed_no_signal(_ng_link_tunnel)

## 【m210】右坞检查器：增减「否则如果」分支（写口在 node_graph.set_node_eif）
func _ng_set_eif(nid: String, cnt: int) -> void:
	if _ng == null:
		return
	_ng.set_node_eif(nid, cnt)
	_set_status("「否则如果」分支现为 %d 条——新分支的语块排在「则」的下方，条件格在语句头部；成员由你自己拖进去" % maxi(cnt, 0))

## 【流程 F3/m206】右坞检查器：语句换种类（如果⇄循环⇄当…时——写口在 node_graph.set_node_block_kind）
func _ng_set_block_kind(nid: String, kind: String) -> void:
	if _ng == null:
		return
	_ng.set_node_block_kind(nid, kind)
	_set_status("语句已换成「%s」（语句前接续与语块链接保留；换成没有「否则」语块的种类时，原「否则」成员留在原处、接续断开）" % FlowGraph.blk_title(kind))

func _ng_demo() -> void:
	if _ng == null:
		return
	_ng_loading = true
	_ng.nodes.clear()
	## 紧凑双行排版：1152×648 默认窗全貌 5 节点同屏可见、零重叠
	var t0: String = _ng.add_node("trig", Vector2(20, 24))
	_ng.set_node_preset(t0, "l_threshold")
	var f1: String = _ng.add_node("func", Vector2(340, 24))
	_ng.set_node_op(f1, "danmaku")
	var f1n: Dictionary = _ng.get_node_by_id(f1)
	(f1n["params"][1] as Dictionary)["value"] = "demo_aimed"
	var p1: String = _ng.add_node("prop", Vector2(20, 130))
	var p1n: Dictionary = _ng.get_node_by_id(p1)
	(p1n["params"][0] as Dictionary)["value"] = "chaptertime"
	(p1n["params"][1] as Dictionary)["value"] = ">="
	(p1n["params"][2] as Dictionary)["value"] = "60"
	var f2: String = _ng.add_node("func", Vector2(340, 148))
	_ng.set_node_op(f2, "toast")
	var f2n: Dictionary = _ng.get_node_by_id(f2)
	(f2n["params"][1] as Dictionary)["value"] = "阈值到位"
	var s1: String = _ng.add_node("tsel", Vector2(20, 250))
	_ng.try_connect(t0, f1, 0) ## 接续：触发器→操作1（flow→flow）
	_ng.try_connect(f1, f2, 0) ## 接续：操作1→操作2（flow→flow）
	_ng.try_connect(p1, t0, 1) ## 数据线：命题三角→条件（prop→prop）
	_ng.try_connect(s1, f1, 2) ## 数据线：目标选择器→目标（list→list）
	_ng.sel_id = ""
	_ng_loading = false
	_ng.queue_redraw()
	_ng_sel_changed({})
	_ng_on_graph_changed()
	_set_status("已载入示例脚本：l_threshold(chaptertime>=60) → danmaku(demo_aimed,closest()) → toast(阈值到位)")

## 实时编译 + 节点红/琥珀框 + 右坞检查汇总 + 底坞编译预览
func _ng_on_graph_changed() -> void:
	if _ng == null or _ng_loading:
		return
	var cmp: Dictionary = FlowGraph.compile(_ng.nodes, _ng_script_name)
	var sc: FlowScript = cmp.get("script")
	var errs := PackedStringArray()
	for e in cmp.get("errors", PackedStringArray()):
		errs.append(str(e))
	if sc != null:
		for e2 in sc.errors():
			errs.append(str(e2))
	var warns := PackedStringArray()
	for w in cmp.get("warnings", PackedStringArray()):
		warns.append(str(w))
	if sc != null:
		for w2 in sc.warnings():
			warns.append(str(w2))
	var eids := {}
	var wids := {}
	for n0 in _ng.nodes:
		var n: Dictionary = n0
		var nid := str(n["id"])
		var lbl := FlowGraph.label(n)
		for em in errs:
			if em.contains(lbl) or em.contains(nid):
				eids[nid] = true
				break
		if not eids.has(nid):
			for wm in warns:
				if wm.contains(lbl) or wm.contains(nid) or (str(n["type"]) == "trig" and wm.contains("留空")):
					wids[nid] = true
					break
		## 【m206】手动警告节点（通用流程 warning）：只要存在就琥珀框（检查面板同时留一条黄色警告）
		if str(n.get("type", "")) == "func" and str(n.get("func_op", "")) == "warning":
			wids[nid] = true
	_ng.error_ids = eids
	_ng.warn_ids = wids
	_ng.queue_redraw()
	## 刷新右坞脚本检查汇总区
	if _ng_check_box != null:
		for c in _ng_check_box.get_children():
			_ng_check_box.remove_child(c)
			(c as Node).queue_free()
		var sname_show := _ng_script_name if _ng_script_name != "" else "（未命名草稿）"
		if sc != null:
			var mounts: PackedStringArray = []
			for m in sc.allowed_mounts():
				mounts.append(FlowScript.mount_zh(str(m)))
			var head_l: Label = _shell_cls_v2.make_label("脚本：%s｜%s级｜可挂：%s" % [
				sname_show, str(PresetTriggers.LEVEL_NAMES[sc.level()]), "/".join(mounts)], false, 10)
			head_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_ng_check_box.add_child(head_l)
		else:
			_ng_check_box.add_child(_shell_cls_v2.make_label("脚本：" + sname_show, false, 10))
		if _ng_script_name != "":
			var ref_chs := FlowScriptStore.chapters_mounting(_ng_script_name, _ch_rows)
			var ref_lv := FlowScriptStore.level_mounting(_ng_script_name)
			var rparts := PackedStringArray()
			if ref_lv:
				rparts.append("关卡")
			for cid in ref_chs:
				rparts.append("章:" + cid)
			## 【流程 F2】角色/符卡/场地挂载反查
			for cn in FlowScriptStore.charas_mounting(_ng_script_name):
				rparts.append("角色:" + cn)
			for sn0 in FlowScriptStore.spells_mounting(_ng_script_name, _spell_dataset()):
				rparts.append("符卡:" + sn0)
			for fn in FlowScriptStore.field_mounting_rows(_ng_script_name, _fr_rows_get()):
				rparts.append("场地:" + fn)
			var ref_l: Label = _shell_cls_v2.make_label("已挂载：" + ("、".join(rparts) if not rparts.is_empty() else "（未挂载）"), true, 10)
			ref_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_ng_check_box.add_child(ref_l)
		for em2 in errs:
			var el: Label = _shell_cls_v2.make_label("✕ " + em2, false, 10)
			el.add_theme_color_override("font_color", Color("ff4d4d"))
			el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_ng_check_box.add_child(el)
		for wm2 in warns:
			var wl: Label = _shell_cls_v2.make_label("⚠ " + wm2, false, 10)
			wl.add_theme_color_override("font_color", Color("eeb30b"))
			wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_ng_check_box.add_child(wl)
		if errs.is_empty():
			var ok_l: Label = _shell_cls_v2.make_label("✓ 结构合规，可保存" + ("（有提醒）" if not warns.is_empty() else ""), false, 10)
			ok_l.add_theme_color_override("font_color", Color("3bff40"))
			_ng_check_box.add_child(ok_l)
	## 刷新底坞编译预览（单行截断+悬停看全文——勿开 autowrap 避免首次入树 1px 宽折成 15 行撑爆底坞）
	if _ng_bottom_lbl != null:
		if not errs.is_empty():
			var etxt := "✕ 编译错（%d）：%s" % [errs.size(), " ｜ ".join(errs)]
			_ng_bottom_lbl.text = etxt
			_ng_bottom_lbl.tooltip_text = etxt
			_ng_bottom_lbl.add_theme_color_override("font_color", Color("ff4d4d"))
		elif sc != null:
			var tdesc := "（留空·不触发）" if sc.is_blank() else (sc.trigger_preset + ("" if sc.trigger_params.is_empty() else str(sc.trigger_params)))
			var op_txts := PackedStringArray()
			for oi in sc.ops.size():
				op_txts.append(sc.op_text(oi))
			var otxt := "触发器：%s  →  操作(%d)：%s" % [tdesc, op_txts.size(),
				"  →  ".join(op_txts) if not op_txts.is_empty() else "（无）"]
			_ng_bottom_lbl.text = otxt
			_ng_bottom_lbl.tooltip_text = otxt
			_ng_bottom_lbl.add_theme_color_override("font_color", Color("eeb30b") if not warns.is_empty() else Color("e8e8e8"))

func _ng_sel_changed(n: Dictionary) -> void:
	if _ng_insp_title == null or _ng_insp_box == null:
		return
	for c in _ng_insp_box.get_children():
		_ng_insp_box.remove_child(c)
		(c as Node).queue_free()
	if n.is_empty():
		_ng_insp_title.text = ""
		_ng_insp_title.editable = false
		_ng_insp_box.add_child(_shell_cls_v2.make_label("（点选画布中的节点后在此编辑）", true, 10))
		return
	var nid: String = str(n["id"])
	var nty: String = str(n.get("type", ""))
	_ng_insp_title.text = str(n["title"])
	_ng_insp_title.editable = (nty != "trig" and nty != "func" and nty != "blk")
	## 【流程 F2】换预设/换操作=按钮弹节点菜单窗口（带介绍）——不再铺全量下拉
	if nty == "trig":
		_ng_insp_box.add_child(_shell_cls_v2.make_label("预设触发器", true, 10))
		var pr := FlowGraph.preset_of(n)
		var pb := Button.new()
		pb.text = "预设：%s ▾" % (pr if pr != "" else "（留空·不触发）")
		pb.clip_text = true
		pb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pb.focus_mode = Control.FOCUS_NONE
		pb.tooltip_text = "点击打开节点菜单窗口（按作用范围分组+介绍这个触发器是干什么的）"
		pb.pressed.connect(_ng_pick_for_node.bind(nid, "trig"))
		_ng_insp_box.add_child(pb)
		var pdesc: String = PresetTriggers.zh_of(pr) if pr != "" else "留空=false：不检测任何东西、永不触发（双击节点内「预设」槽或点上方按钮选择）"
		var pl: Label = _shell_cls_v2.make_label(pdesc, true, 10)
		pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_ng_insp_box.add_child(pl)
	elif nty == "func":
		_ng_insp_box.add_child(_shell_cls_v2.make_label("执行操作", true, 10))
		var opn := str(n.get("func_op", ""))
		var oob := Button.new()
		oob.text = "操作：%s ▾" % (opn if opn != "" else "（未选操作）")
		oob.clip_text = true
		oob.alignment = HORIZONTAL_ALIGNMENT_LEFT
		oob.focus_mode = Control.FOCUS_NONE
		oob.tooltip_text = "点击打开节点菜单窗口（按作用范围分组+介绍这个操作是干什么的）"
		oob.pressed.connect(_ng_pick_for_node.bind(nid, "func"))
		_ng_insp_box.add_child(oob)
		var odoc := FlowSignature.doc_of(opn)
		var odesc := str(odoc.get("zh", "")) if not odoc.is_empty() else "（未选操作——点上方按钮选择）"
		if str(odoc.get("impl", "")) != "":
			odesc += "\n⚠ " + str(odoc.get("impl", ""))
		var ol: Label = _shell_cls_v2.make_label(odesc, true, 10)
		ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_ng_insp_box.add_child(ol)
	elif nty == "blk":
		## 【流程 F3/m206】语句节点检查器：换种类（如果⇄循环⇄当…时）+ 用法 + 各语块成员
		var kind := FlowGraph.block_kind_of(n)
		_ng_insp_box.add_child(_shell_cls_v2.make_label("语句节点（括号＋语块起点/终点）", true, 10))
		if kind == "if":
			## 【m210·作者 20261226 批复"本批次做特殊语序嵌套没问题"】否则如果（elseif）多分支
			var eif_now: int = FlowGraph.eif_count(n)
			var eif_row := HBoxContainer.new()
			eif_row.add_theme_constant_override("separation", 6)
			var eb_add := Button.new()
			eb_add.text = "＋否则如果"
			eb_add.focus_mode = Control.FOCUS_NONE
			eb_add.disabled = eif_now >= FlowGraph.EIF_MAX
			eb_add.tooltip_text = "在「则」与「否则」之间加一条「否则如果」分支（上限 %d 条）：语句头部多一格它的条件，语块排在「则」下方。\n前面的条件都不成立、而它成立时执行这一支——多条件分支不必嵌套多层" % FlowGraph.EIF_MAX
			eb_add.pressed.connect(_ng_set_eif.bind(nid, eif_now + 1))
			eif_row.add_child(eb_add)
			var eb_del := Button.new()
			eb_del.text = "－否则如果"
			eb_del.focus_mode = Control.FOCUS_NONE
			eb_del.disabled = eif_now <= 0
			eb_del.tooltip_text = "去掉末尾那条「否则如果」分支：它的成员留在原处、接续断开（不自动接到别处）"
			eb_del.pressed.connect(_ng_set_eif.bind(nid, eif_now - 1))
			eif_row.add_child(eb_del)
			_ng_insp_box.add_child(eif_row)
		for kind2 in ["if", "for", "while"]:
			if kind2 == kind:
				continue
			var kb := Button.new()
			kb.text = "换成" + FlowGraph.blk_title(kind2)
			kb.clip_text = true
			kb.focus_mode = Control.FOCUS_NONE
			kb.tooltip_text = "语句前接续与语块链接保留；换成没有「否则」语块的种类时，原「否则」「否则如果」成员留在原处、接续断开"
			kb.pressed.connect(_ng_set_block_kind.bind(nid, kind2))
			_ng_insp_box.add_child(kb)
		var bdesc := ""
		match kind:
			"if":
				bdesc = "括号内是条件：成立执行「则」语块，否则执行「否则」语块。可加「否则如果」分支（多条件分支）：自上而下逐条判断，执行第一条成立的，都不成立才走「否则」。"
			"for":
				bdesc = "括号内是「遍历」：填任何角色选择器（enemies()/player()/closest()/iterate(命题)/geniterate(命题,类型)…）=对每个选中角色执行一次语块；填数字=重复 N 次（循环变量 i 可用在语块内的条件与形参文本里）。"
			_:
				bdesc = "括号内是条件：成立就反复执行语块（每次重新判断；单次触发最多 256 次）。"
		bdesc += "\n语块=花括号部分：从「语块起点」圆环拉线到节点=接最前，从节点拉线到「语块终点」圆环=接最后，拖着节点放到圆环或连线上同理；成员位置由你定，删除/切断不会自动接线。"
		bdesc += "\n条件可用：实体语境 hp/hpper/allhp/x/y/ap/pp；章节/关卡语境 chaptertime/graze/miss/life/extend/bonus；章节数据 historyc/historyt（该玩家此前通关/进入本章的次数）；随机数 rand()；留空=成立。"
		var bkl: Label = _shell_cls_v2.make_label(bdesc, true, 10)
		bkl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_ng_insp_box.add_child(bkl)
		for port0 in FlowGraph.block_regions(n):
			var names := PackedStringArray()
			for m0 in FlowGraph.block_members(_ng.nodes, nid, str(port0)):
				var m: Dictionary = m0
				names.append(("语句「%s」" % FlowScript.block_zh(FlowGraph.block_kind_of(m))) if FlowGraph.is_block_node(m) else str(m.get("func_op", "")))
			_ng_insp_box.add_child(_shell_cls_v2.make_label("语块「%s」：%s" % [FlowGraph.region_title(n, str(port0)), "（空）" if names.is_empty() else " ".join(names)], true, 10))
	for pi in n["params"].size():
		var p: Dictionary = n["params"][pi]
		if nty == "trig" and str(p["name"]) == FlowGraph.SLOT_PRESET:
			continue
		var from_s := str(p.get("from", ""))
		var lbl: Label = _shell_cls_v2.make_label("%s [%s]" % [str(p["name"]), str(p.get("dtype", "flow"))], true, 10)
		lbl.tooltip_text = str(p.get("hint", ""))
		_ng_insp_box.add_child(lbl)
		if str(p["kind"]) == "conn":
			var from_txt: String = str(_ng.src_text(n, pi)) if from_s != "" else ""
			var cl: Label = _shell_cls_v2.make_label("← " + (from_txt if from_txt != "" else "（未连接——从上游右侧出口拉线）"), true, 10)
			cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_ng_insp_box.add_child(cl)
			if from_s != "":
				var unl := Button.new()
				unl.text = "断开接续"
				unl.focus_mode = Control.FOCUS_NONE
				unl.pressed.connect(_ng_param_unlink.bind(nid, pi))
				_ng_insp_box.add_child(unl)
		elif from_s != "":
			_ng_insp_box.add_child(_shell_cls_v2.make_label("外供 ← " + _ng.src_text(n, pi), false, 10))
			var unl2 := Button.new()
			unl2.text = "断开外供"
			unl2.focus_mode = Control.FOCUS_NONE
			unl2.pressed.connect(_ng_param_unlink.bind(nid, pi))
			_ng_insp_box.add_child(unl2)
		else:
			var e := LineEdit.new()
			e.text = str(p.get("value", ""))
			e.placeholder_text = str(p.get("hint", ""))
			e.tooltip_text = str(p.get("hint", ""))
			e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var pi_cap: int = pi
			e.text_submitted.connect(func(t: String): _ng_param_edit(t, nid, pi_cap))
			e.focus_exited.connect(func(): _ng_param_edit(e.text, nid, pi_cap))
			_ng_insp_box.add_child(e)

func _ng_param_edit(t: String, nid: String, pi: int) -> void:
	if _ng == null:
		return
	var nd: Dictionary = _ng.get_node_by_id(nid)
	if not nd.is_empty() and pi < nd["params"].size():
		if str(nd["params"][pi].get("value", "")) == t:
			return
		nd["params"][pi]["value"] = t
		_ng.queue_redraw()
		_ng_on_graph_changed()

func _ng_param_unlink(nid: String, pi: int) -> void:
	if _ng == null:
		return
	_ng.unlink(nid, pi)
	var nd: Dictionary = _ng.get_node_by_id(nid)
	if not nd.is_empty():
		_ng_sel_changed(nd)

func _build_ng_inspector() -> Control:
	## 右坞本身已包外层 ScrollContainer——直用 VBoxContainer 防内层滚动塌缩
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	v.add_child(_shell_cls_v2.make_label("脚本检查与挂载", false, 12))
	_ng_check_box = VBoxContainer.new()
	_ng_check_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ng_check_box.add_theme_constant_override("separation", 2)
	v.add_child(_ng_check_box)
	v.add_child(HSeparator.new())
	v.add_child(_shell_cls_v2.make_label("选中节点", false, 12))
	_ng_insp_title = LineEdit.new()
	_ng_insp_title.editable = false
	_ng_insp_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_ng_insp_title)
	_ng_insp_box = VBoxContainer.new()
	_ng_insp_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ng_insp_box.add_theme_constant_override("separation", 3)
	v.add_child(_ng_insp_box)
	v.add_child(_shell_cls_v2.make_label("双击节点内槽位快速编辑；右端口拖到下游「接续」建立流程链，或拖到形参槽外供数据；右键划过断线。", true, 10))
	_ng_on_graph_changed()
	return v

func _build_ng_bottom() -> Control:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	_ng_bottom_lbl = _shell_cls_v2.make_label("脚本编译预览（修改节点图实时刷新）", true, 11)
	_ng_bottom_lbl.clip_text = true
	_ng_bottom_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_ng_bottom_lbl.custom_minimum_size = Vector2(0, 24)
	_ng_bottom_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_ng_bottom_lbl)
	_ng_on_graph_changed()
	return v


## =============================================================
## 【m131 角色工作区（解答案 §4.1 板01）】
##   中央=火力点配置图（firemap_canvas：剪影+结界圈+判定点+火力点拖拽写回）
##   右坞=四标签检查器（元数据/表现/性格/弹幕——回车·失焦落盘+占比警示）
##   顶栏=角色切换按钮（呼出列表卡+新建）+弹幕切换按钮（显引用材质）+版本号
## =============================================================
const _RATIO_COLS := ["main_para_rat", "main_seco_rat", "sub_para_rat"]

func _build_firemap_page() -> Control:
	## 【m172 作者令·角色工作区"位置"页 v2】左 3/4=上场地网格与角色可视化（滚轮
	## 缩放画布）+下火力点设置；右竖框=角色运动（单轨·空缺=静止·七字段——motion_panel）
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.add_theme_constant_override("separation", 6)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 3.0 ## 3/4 区
	left.add_theme_constant_override("separation", 4)
	h.add_child(left)
	var fm_cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/firemap_canvas.gd")
	var fm: Control = fm_cls.new()
	fm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fm.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fm.custom_minimum_size = Vector2(360, 360)
	fm.on_saved = func(): _set_status("火力点排布已写回 %s" % _chara_current)
	left.add_child(fm)
	_firemap = fm
	## —— 火力点设置（与角色运动不混谈——可视化下方独立条；数值列写回同检查器）——
	var fp_cap := Label.new()
	fp_cap.text = "火力点设置（主机/僚机排布位——px；剪影=中心·拖图即改｜角色运动=右坞「角色运动」页）"
	fp_cap.add_theme_font_size_override("font_size", 11)
	fp_cap.add_theme_color_override("font_color", _shell_cls_v2.C_TEXT_DIM)
	left.add_child(fp_cap)
	var fp_row := HBoxContainer.new()
	fp_row.add_theme_constant_override("separation", 8)
	left.add_child(fp_row)
	var fmrow: Dictionary = CharaDB.get_by_name(_chara_current) if _chara_current != "" else {}
	for fp in [["main_y", "主机 main_y"], ["sub_x", "僚机 sub_x"], ["sub_y", "僚机 sub_y"]]:
		var fl := Label.new()
		fl.text = fp[1]
		fp_row.add_child(fl)
		var fe := LineEdit.new()
		fe.text = str(fmrow.get(fp[0], "0"))
		fe.custom_minimum_size = Vector2(90, 0)
		var fcol: String = fp[0]
		fe.text_submitted.connect(func(t: String): _fp_field_save(fcol, t))
		fe.focus_exited.connect(func(): _fp_field_save(fcol, fe.text))
		fp_row.add_child(fe)
	if _chara_current != "":
		fm.set_chara(_chara_current)
	return h

func _fp_field_save(col: String, val: String) -> void:
	## 火力点设置条数值列写回（同检查器路径——CharaDB.save_row）
	if _chara_current == "":
		return
	var row := CharaDB.get_by_name(_chara_current).duplicate()
	row[col] = val.strip_edges()
	if CharaDB.save_row(_chara_current, row):
		if _firemap != null:
			_firemap.set_chara(_chara_current)
		_set_status("火力点 %s=%s 已写回（角色 %s）" % [col, val.strip_edges(), _chara_current])

## —— 【m178 B4b D-06/C10"两张皮"根治】⤓轨→本章 moves 落地——
## 运动轨（速度语义）逐帧积分成关键帧（integrate_track），写回当前选定章节
## （_trig_sel=右坞共用选章）moves 单元格：本角色旧键全替换（重落地幂等）、
## 其余角色键（含 phy 形态）原样保留。出场锚点=本章 chars 该角色（base）出场位。
## 轨=源：轨改后可再点重新落地；预览/实机经 moves_tick 同一消费者。
func _motion_land_to_chapter() -> void:
	if _motion_panel == null:
		return
	if _trig_sel < 0 or _trig_sel >= _ch_rows.size():
		_set_status("⚠ 落地失败：先在时间轴/章节数据页选定目标章节")
		return
	var nm: String = _motion_panel.chara_name
	if nm == "":
		_set_status("⚠ 落地失败：先在右坞检查器选定角色（运动轨空）")
		return
	var anchor := Vector2(200, 200)
	var in_chars := false
	for ce in ChapterData.parse_char_entries(String(_ch_rows[_trig_sel].get("chars", ""))):
		if str(ce["base"]) == nm:
			anchor = ce["pos"] as Vector2
			in_chars = true
			break
	var kfs: Array = _motion_panel.integrate_track(anchor)
	if kfs.is_empty():
		_set_status("⚠ 落地失败：角色 %s 运动轨为空（先在右侧竖框拖入/新建运动段）" % nm)
		return
	var keep: PackedStringArray = []
	for mv in ChapterData.parse_moves(String(_ch_rows[_trig_sel].get("moves", ""))):
		if str(mv["name"]) == nm:
			continue
		if mv.has("phy"):
			keep.append("%s@%d:phy(%s)" % [str(mv["name"]), int(mv["tick"]), str(mv["phy"])])
		elif bool(mv.get("has_ctrl", false)):
			keep.append("%s@%d:%.1f,%.1f|%.1f,%.1f" % [str(mv["name"]), int(mv["tick"]), (mv["pos"] as Vector2).x, (mv["pos"] as Vector2).y, (mv["ctrl"] as Vector2).x, (mv["ctrl"] as Vector2).y])
		else:
			keep.append("%s@%d:%.1f,%.1f" % [str(mv["name"]), int(mv["tick"]), (mv["pos"] as Vector2).x, (mv["pos"] as Vector2).y])
	for kf in kfs:
		var p: Vector2 = kf["pos"]
		keep.append("%s@%d:%.1f,%.1f" % [nm, int(kf["tick"]), p.x, p.y])
	_ch_rows[_trig_sel]["moves"] = ";".join(keep)
	if _tl_canvas != null:
		_tl_canvas.set_rows(_ch_rows)
	if _kf_box != null:
		_refresh_kf()
	var warn := "" if in_chars else "（⚠ 本章 chars 无此角色——关键帧在其出场后才生效）"
	_set_status("已落地 %s 运动轨 → %d 个关键帧入章节「%s」moves%s（轨=源·重编后可再点重新落地）" % [nm, kfs.size(), str(_ch_rows[_trig_sel].get("name", _ch_rows[_trig_sel].get("id", "?"))), warn])

## —— 右坞四标签检查器（字段行回车/失焦写回——旧表单页保留为"数据表单"次级页签）——
func _build_chara_inspector() -> Control:
	## 【m190 作者定稿】数据表单子页右坞=**引用面板**——该角色在剪辑中被引用过的
	## 资源（弹幕事件/角色运动/片段——全章扫描·点击跳转对应页）；不再放编辑表单。
	var v := VBoxContainer.new()
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	var pick := OptionButton.new()
	_inspector_pick = pick
	var chars := CharaDB.load_all()
	for d in chars:
		pick.add_item("%s %s" % [d["Name"], d["NameZH"]])
		pick.set_item_metadata(pick.item_count - 1, d["Name"])
	if _chara_current == "" and pick.item_count > 0:
		_chara_current = str(pick.get_item_metadata(0))
	for i in pick.item_count:
		if str(pick.get_item_metadata(i)) == _chara_current:
			pick.select(i)
			break
	pick.item_selected.connect(func(i: int): _select_chara(str(pick.get_item_metadata(i))))
	v.add_child(pick)
	## 【流程 F2】流程脚本挂载区（characters.csv scripts 列——挂载即写回）
	v.add_child(_build_mount_section("chara",
		func():
			var row := CharaDB.get_by_name(_chara_current)
			return FlowScriptStore.parse_list(str(row.get("scripts", ""))) if not row.is_empty() else PackedStringArray(),
		func(names):
			var row2 := CharaDB.get_by_name(_chara_current)
			if row2.is_empty():
				return "读不到角色数据：%s" % _chara_current
			row2["scripts"] = FlowScriptStore.join_list(names)
			return "" if CharaDB.save_row(_chara_current, row2) else "写回 Characters.csv 失败：%s" % _chara_current))
	## 【流程 F2·批复 9】旧格式 CHARFLOW（只读兼容·可迁移为脚本）
	_charflow_box = VBoxContainer.new()
	_charflow_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_charflow_box.add_theme_constant_override("separation", 1)
	v.add_child(_charflow_box)
	## 【F2 顺手修】引用面板随当前角色重建（此前右坞建好后切角色不刷新）
	_chara_ref_holder = VBoxContainer.new()
	_chara_ref_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_chara_ref_holder)
	_rebuild_chara_refs()
	_refresh_charflow_box()
	var gob := Button.new()
	gob.text = "打开数据表单（全字段编辑）"
	gob.pressed.connect(func(): _ws_pick("chara"))
	v.add_child(gob)
	return v

var _charflow_box: VBoxContainer = null
var _chara_ref_holder: VBoxContainer = null

func _rebuild_chara_refs() -> void:
	if _chara_ref_holder == null or not is_instance_valid(_chara_ref_holder):
		return
	for c in _chara_ref_holder.get_children():
		_chara_ref_holder.remove_child(c)
		c.queue_free()
	_chara_ref_holder.add_child(_build_chara_ref_panel(_chara_current))

## 本角色的旧格式 CHARFLOW 流程（本体 morerule.gd／部署 progess.gd——运行时照旧执行的只读兼容）
func _charflow_legacy(chara_name: String) -> Array:
	var out: Array = []
	for fl0 in THXKit.char_flows.values():
		var fl: CharFlowData = fl0
		if fl != null and (fl.owner.strip_edges() == chara_name or fl.owner.strip_edges() == "*"):
			out.append(fl)
	return out

func _refresh_charflow_box() -> void:
	if _charflow_box == null or not is_instance_valid(_charflow_box):
		return
	for c in _charflow_box.get_children():
		_charflow_box.remove_child(c)
		c.queue_free()
	var legacy := _charflow_legacy(_chara_current)
	if legacy.is_empty():
		_charflow_box.add_child(_shell_cls_v2.make_label("旧格式 CHARFLOW（morerule.gd／progess.gd）：本角色 0 条", true, 10))
		return
	_charflow_box.add_child(_shell_cls_v2.make_label("旧格式 CHARFLOW（只读兼容——运行时照旧执行）：%d 条" % legacy.size(), false, 11))
	for fl in legacy:
		var tg: String = fl.trigger if fl.trigger != "" else "（无触发器）"
		var rl: Label = _shell_cls_v2.make_label("· %s｜%s｜%d 步" % [fl.flow_name, tg, fl.steps.size()], true, 10)
		rl.clip_text = true
		rl.tooltip_text = "流程 %s｜属主 %s｜触发器 %s" % [fl.flow_name, fl.owner, tg]
		_charflow_box.add_child(rl)
	var mig := Button.new()
	mig.text = "迁移为脚本并挂载到本角色"
	mig.focus_mode = Control.FOCUS_NONE
	mig.tooltip_text = "每条旧流程 → 一个脚本文件（触发器节点=同名预设·参数=dist/cond/sel；操作节点=F 步骤），挂到本角色；\n已迁条目从旧文件移除（防新旧双执行），迁不掉的原样保留并报告"
	var cname_cap: String = _chara_current
	mig.pressed.connect(func():
		_charflow_migrate(cname_cap)
		_set_status(_charflow_migrate_msg))
	_charflow_box.add_child(mig)

var _charflow_migrate_msg := "" ## 最近一次 CHARFLOW 迁移结果（探针读取）

## 旧格式 CHARFLOW 一键迁移（批复 9）：返回 {ok, created, skipped, msg}
func _charflow_migrate(chara_name: String) -> Dictionary:
	var created: PackedStringArray = PackedStringArray()
	var skipped: PackedStringArray = PackedStringArray()
	var notes_all: PackedStringArray = PackedStringArray()
	var mounts := FlowScriptStore.parse_list(str(CharaDB.get_by_name(chara_name).get("scripts", "")))
	for fl0 in _charflow_legacy(chara_name):
		var fl: CharFlowData = fl0
		var res := FlowScriptStore.from_char_flow(fl)
		if res.get("script") == null:
			for n0 in res.get("notes", []):
				skipped.append("%s：%s" % [fl.flow_name, str(n0)])
			continue
		var sc: FlowScript = res["script"]
		var vi := sc.level_violations("chara")
		if not vi.is_empty():
			skipped.append("%s：%s" % [fl.flow_name, "；".join(vi)])
			continue
		var sname := _unique_script_name(_sanitize_script_base(fl.flow_name))
		var w := FlowScriptStore.write_graph(sname, FlowGraph.nodes_from_script(sc))
		if not bool(w.get("ok", false)):
			skipped.append("%s：%s" % [fl.flow_name, str(w.get("msg", "写入失败"))])
			continue
		for n1 in res.get("notes", []):
			notes_all.append("%s：%s" % [fl.flow_name, str(n1)])
		if not mounts.has(sname):
			mounts.append(sname)
		created.append(sname)
		## 已迁条目移出注册表 + 重写来源文件（防新旧双执行）
		var src_p := str(THXKit.char_flow_src.get(fl.flow_name, ""))
		THXKit.char_flows.erase(fl.flow_name)
		THXKit.char_flow_src.erase(fl.flow_name)
		if src_p != "":
			FlowScriptStore.rewrite_char_flow_file(src_p, THXKit.char_flows, THXKit.char_flow_src)
	if not created.is_empty():
		var row := CharaDB.get_by_name(chara_name)
		row["scripts"] = FlowScriptStore.join_list(mounts)
		if not CharaDB.save_row(chara_name, row):
			_charflow_migrate_msg = "脚本已生成但写回 Characters.csv 失败（请手动挂载：%s）" % ";".join(created)
			return {"ok": false, "created": created.size(), "skipped": skipped, "msg": _charflow_migrate_msg}
	var msg := "已迁移 %d 条旧流程为脚本并挂载到「%s」：%s" % [created.size(), chara_name, "、".join(created)] if not created.is_empty() else "没有可迁移的旧流程"
	if not notes_all.is_empty():
		msg += "｜提示：%s" % "；".join(notes_all)
	if not skipped.is_empty():
		msg += "｜未迁移：%s" % "；".join(skipped)
	_charflow_migrate_msg = msg
	_refresh_ng_scripts()
	_ms_refresh_all()
	_refresh_charflow_box()
	return {"ok": true, "created": created.size(), "skipped": skipped, "msg": msg}

## 【m190】引用面板：全章扫描该角色引用（弹幕事件/角色运动 note=m=/片段）——
## 引用=剪辑编排的事实记录（非表单）
func _build_chara_ref_panel(chara_name: String) -> Control:
	var sv := ScrollContainer.new()
	sv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv.add_child(v)
	var row := CharaDB.get_by_name(chara_name)
	## ①弹幕事件（该角色四槽挂载列表去重）
	var evs: Array = []
	for col in ["main_evs", "sub_evs", "rest_evs", "skill_evs", "spell_evs"]:
		for seg in str(row.get(col, "")).split(";", false):
			var nm := seg.strip_edges()
			if nm != "" and not evs.has(nm):
				evs.append(nm)
	var cap1: Label = _shell_cls_v2.make_label("▸ 弹幕事件（该角色挂载）— %d" % evs.size(), true, 11)
	v.add_child(cap1)
	for ev in evs:
		var b := Button.new()
		b.text = "▸ " + str(ev)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.flat = true
		var evn := str(ev)
		b.pressed.connect(func():
			_on_ws_selected("danmaku")
			for ei in events.size():
				if str(events[ei].event_name) == evn:
					_select(ei)
					break)
		v.add_child(b)
	## ②角色运动（全章 moves 该角色条目的 note=m= 注解去重——引用事实）
	var motions: Array = []
	for ch2 in _ch_rows:
		for mv2 in ChapterData.parse_moves(str(ch2.get("moves", ""))):
			if str(mv2["name"]) != chara_name:
				continue
			var nt := str(mv2.get("note", ""))
			if nt.begins_with("m="):
				var mn := nt.trim_prefix("m=").strip_edges()
				if mn != "" and not motions.has(mn):
					motions.append(mn)
	var cap2: Label = _shell_cls_v2.make_label("▸ 角色运动（剪辑编排引用）— %d" % motions.size(), true, 11)
	v.add_child(cap2)
	for mn2 in motions:
		var b2 := Button.new()
		b2.text = "▸ " + str(mn2)
		b2.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b2.flat = true
		v.add_child(b2)
	## ③片段（chara_clips 该角色条目）
	var clips: Array = []
	for ch3 in _ch_rows:
		for cc3 in ChapterData.parse_chara_clips(str(ch3.get("chara_clips", ""))):
			if str(cc3["chara"]) == chara_name and not clips.has(str(cc3["clip"])):
				clips.append(str(cc3["clip"]))
	var cap3: Label = _shell_cls_v2.make_label("▸ 片段（剪辑搭载）— %d" % clips.size(), true, 11)
	v.add_child(cap3)
	for cl in clips:
		var b3 := Button.new()
		b3.text = "▸ " + str(cl)
		b3.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b3.flat = true
		v.add_child(b3)
	if evs.is_empty() and motions.is_empty() and clips.is_empty():
		v.add_child(_shell_cls_v2.make_label("（该角色尚无剪辑引用——拖角色出场/拖片段/拖运动事件组建后在此汇总）", true, 10))
	return sv

## 【m189 作者令】位置子页右坞=角色运动+模特配置（+运动轨时间轴）——随右坞宽度
## 调整而调整；角色运动/模特配置必须绑定当前选中角色（"不能让它不属于任何角色"）
func _build_chara_dock_pos() -> Control:
	var v := VBoxContainer.new()
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	## 【m199 作者令】角色/弹幕切换钮归位——原顶栏专行撤销（"不能让它专门占据一行
	## 顶栏的空间…放进角色运动的右坞"）：位置页右坞首行（_select_chara 仍同步其文案）
	var swrow := HBoxContainer.new()
	swrow.add_theme_constant_override("separation", 4)
	v.add_child(swrow)
	_top_switch_chara = Button.new()
	_top_switch_chara.text = "角色: %s ▾" % (_chara_current if _chara_current != "" else "—")
	_top_switch_chara.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_switch_chara.focus_mode = Control.FOCUS_NONE
	_top_switch_chara.tooltip_text = "角色列表（双击=切换当前调整的角色；可新建）"
	_top_switch_chara.pressed.connect(_open_chara_switcher)
	swrow.add_child(_top_switch_chara)
	var dm_btn := Button.new()
	dm_btn.text = "弹幕 ▾"
	dm_btn.focus_mode = Control.FOCUS_NONE
	dm_btn.tooltip_text = "弹幕事件列表（双击=跳到该事件）"
	dm_btn.pressed.connect(_open_danmaku_switcher)
	swrow.add_child(dm_btn)
	var mp_cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/motion_panel.gd")
	var mp: Control = mp_cls.new()
	mp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mp.on_status = func(t: String): _set_status(t)
	mp.on_playhead = func(t: float, pos: Vector2, alpha: float, playing: bool):
		if _firemap != null:
			_firemap.set_motion_frame(pos, alpha, playing) ## 【m175 作者令】运动预览=主画布
	mp.on_fp_mode = func(on: bool):
		if _firemap != null:
			_firemap.set_fp_mode(on) ## 【m186 反转】默认运动预览·勾选=火力点预览
	_firemap.on_silhouette_drag = func(fp: Vector2):
		if _motion_panel != null:
			_motion_panel._pv_drag_to(fp) ## 【m186】拖动剪影=摆继承起点
	mp.on_land = func(): _motion_land_to_chapter() ## 【m178 B4b D-06】⤓轨→本章 moves 落地
	v.add_child(mp)
	if _chara_current != "":
		mp.set_chara(_chara_current)
	_motion_panel = mp
	## —— 模特配置（主机/僚机排布位——从位置页下条迁入右坞·随选中角色）——
	var fp_cap: Label = _shell_cls_v2.make_label("模特配置（主机/僚机排布位——px；剪影=中心·拖图即改）", true, 10)
	fp_cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fp_cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(fp_cap)
	var fmrow: Dictionary = CharaDB.get_by_name(_chara_current) if _chara_current != "" else {}
	for fp in [["main_y", "main_y"], ["sub_x", "sub_x"], ["sub_y", "sub_y"]]:
		var fl := Label.new()
		fl.text = fp[1]
		fl.tooltip_text = "模特排布位（%s）" % fp[1]
		v.add_child(fl)
		var fe := LineEdit.new()
		fe.text = str(fmrow.get(fp[0], "0"))
		fe.custom_minimum_size = Vector2(0, 0)
		var fcol: String = fp[0]
		fe.text_submitted.connect(func(t: String): _fp_field_save(fcol, t))
		fe.focus_exited.connect(func(): _fp_field_save(fcol, fe.text))
		v.add_child(fe)
	return v

## 字段写回（检查器统一出口——回车/失焦；占比>1 拒绝写回=警示语义）
func _on_insp_field_changed(new_text: String, e: LineEdit, is_ratio: bool, ratio_check: Callable) -> void:
	if is_ratio:
		ratio_check.call("")
	if e.text.contains("#"):
		e.text = e.text.replace("#", "")

func _chara_field_save(col: String, t: String) -> void:
	if _chara_current == "":
		return
	var d := CharaDB.get_by_name(_chara_current)
	if d.is_empty():
		return
	var val := t.replace("#", "")
	if String(d.get(col, "")) == val:
		return
	if col in _RATIO_COLS:
		var sum := 0.0
		for rc in _RATIO_COLS:
			sum += val.to_float() if rc == col else String(d.get(rc, "0")).to_float()
		if sum > 1.0:
			_set_status("⚠ 占比合计 %.2f > 1——禁止应用（像输错密码一样：请改正）" % sum)
			return
	d[col] = val
	if CharaDB.save_row(_chara_current, d):
		_set_status("已写回 %s.%s = %s" % [_chara_current, col, val])
	else:
		_set_status("写盘失败：%s" % _chara_current)

## —— 角色选择状态（火图/检查器/顶栏三处联动）——
func _select_chara(nm: String) -> void:
	_chara_current = nm
	if _firemap != null:
		_firemap.set_chara(nm)
	if _motion_panel != null:
		_motion_panel.set_chara(nm) ## 【m172】运动树面板随角色切换
	if _inspector_pick != null:
		for i in _inspector_pick.item_count:
			if str(_inspector_pick.get_item_metadata(i)) == nm:
				_inspector_pick.select(i)
				break
	if _top_switch_chara != null:
		_top_switch_chara.text = "角色: %s ▾" % nm
	## 【流程 F2】挂载区/旧格式 CHARFLOW/引用面板随当前角色刷新
	_ms_refresh_all()
	_refresh_charflow_box()
	_rebuild_chara_refs()

## —— 坞装载（workspace 切换时右坞/底坞换内容——惰性建一次缓存复用）——
func _mount_ws_docks(page_key: String) -> void:
	if _shell_v2 == null:
		return
	var ws := page_key
	for k in _WS_TABS:
		for t in _WS_TABS[k]:
			if t[0] == page_key:
				ws = k
				break
	var rd: VBoxContainer = _shell_v2.right_dock()
	var bc: VBoxContainer = _shell_v2.bottom_dock()
	for c in rd.get_children():
		rd.remove_child(c)
	for c in bc.get_children():
		bc.remove_child(c)
	## 【m189】缓存键按子页细分（角色工作区两子页右坞不同套——firemap=运动+模特/chara=弹幕）
	var cache_key := ws
	if ws == "chara":
		cache_key = "chara:firemap" if page_key == "firemap" else "chara:chara"
	if not _ws_dock_cache.has(cache_key):
		match ws:
			"chara":
				## 【m189 作者令】右坞按子页切换：数据表单=角色弹幕；位置=角色运动+模特配置
				var ckey := "chara:firemap" if page_key == "firemap" else "chara:chara"
				if page_key == "firemap":
					_ws_dock_cache[cache_key] = {"right": _build_chara_dock_pos(),
						"bottom": _build_dock_note("弹幕显示预览——随弹幕工作区批次接入（角色主火力挂载预览）")}
				else:
					_ws_dock_cache[cache_key] = {"right": _build_chara_inspector(),
						"bottom": _build_dock_note("弹幕显示预览——随弹幕工作区批次接入（角色主火力挂载预览）")}
				
			"danmaku":
				## 【m154 A3】底坞=弹幕事件列表+符卡列表（中部面板下沉·m152 语义）
				## +表达式速查框（下坞右侧·m124 批复2）；中央=参数+预览（见 _build_danmaku_page）
				_ws_dock_cache["danmaku"] = {"right": _build_dm_dock_right(), "bottom": _build_dm_dock_bottom()} ## 【m155 A3③】〔色板|展示〕
				if selected_idx >= 0 and selected_idx < events.size():
					_select(selected_idx) ## 【m155】坞懒建后展示卡/颜色节补刷（否则等下次选中）
			"clip":
				## 【m136 剪辑批】底坊=总剪辑时间轴（工具条+TimelineCanvas）；右坊=三标签
				if _ch_rows.is_empty():
					_build_chapter_page() ## 补载章节副本（数据同源）
				_ws_dock_cache["clip"] = {"right": _build_clip_right_dock(), "bottom": _build_timeline_panel()}
			"logic":
				## 【流程 F1】右坞=脚本检查+选中节点检查器；底坞=实时编译预览
				_ws_dock_cache["logic"] = {"right": _build_ng_inspector(), "bottom": _build_ng_bottom()}
			"field":
				## 【m146 场地批】右坞=选中规则检查器（拖画布写回 box）
				if _fr_rows.is_empty():
					_build_field_page()
				_ws_dock_cache["field"] = {"right": _build_field_inspector(), "bottom": _build_dock_note("场地规则作用于对战（field_rules.csv 装载）——范围编辑=场地画布拖拽")}
			"chapter":
				## 【m142 关卡批】右坞=章节属性检查器（板04）；底坞=总剪辑时间轴（与剪辑 ws 同源同构件）
				if _ch_rows.is_empty():
					_build_chapter_page()
				_ws_dock_cache["chapter"] = {"right": _build_chapter_insp2(), "bottom": _build_timeline_panel()} ## 【m153 #10 专用控件版】
			_:
				_ws_dock_cache[cache_key] = {"right": _build_dock_note("检查器（%s 工作区）——随批次迁移（解答案§4）" % ws),
					"bottom": _build_dock_note("预览 / 总剪辑时间轴（对换批复）——随批次迁移")}
	_dock_autowrap(_ws_dock_cache[cache_key]["right"])
	rd.add_child(_ws_dock_cache[cache_key]["right"])
	bc.add_child(_ws_dock_cache[cache_key]["bottom"])
	## 【m199 作者令】底坞最小高=最内侧 UI 决定（不定值）：时间轴坞/占位说明坞=紧贴内容
	## （内容 min 变化分割条自动跟随·用户拖过=自定义不再跟随）；真内容坞（弹幕列表）
	## 沿用初始 150（内容更大则让位）——几何取证：占位说明坞曾定值 150 白吃 110px
	_shell_v2.set_bottom_fit(150.0 if ws == "danmaku" else 0.0, ws)
	if ws == "clip":
		_tl_fit_scroll.call_deferred() ## set_bottom_fit 清偏好高→挂载后按行数重给

## 【m199 作者令】右坞"UI 显示不全/有空缺"根治之一：长说明字不换行=标签最小宽=整段字宽
## （实测单条 ≈480px）→切到该页右坞被撑宽、中央被挤——坞内长标签一律自动换行
func _dock_autowrap(n: Node) -> void:
	if n is Label:
		var l: Label = n
		if l.autowrap_mode == TextServer.AUTOWRAP_OFF and l.text.length() >= 16:
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for c in n.get_children():
		_dock_autowrap(c)

func _build_dock_note(text: String) -> Control:
	var p: Control = _shell_cls_v2.make_field_placeholder(text)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return p

## —— 顶栏切换弹窗（v1-3 角色列表卡+新建；v1-9 弹幕列表显引用材质）——
func _open_chara_switcher() -> void:
	_close_switch_popup()
	var pp := PopupPanel.new()
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(360, 420)
	pp.add_child(v)
	v.add_child(_shell_cls_v2.make_label("角色列表（双击=调整原版角色）", true, 10))
	var lst := ItemList.new()
	lst.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for d in CharaDB.load_all():
		lst.add_item("%s  %s" % [d["Name"], d["NameZH"]])
		lst.set_item_metadata(lst.item_count - 1, d["Name"])
	lst.item_activated.connect(func(i: int):
		_select_chara(str(lst.get_item_metadata(i)))
		_on_ws_selected("chara")
		_close_switch_popup())
	v.add_child(lst)
	var nrow := HBoxContainer.new()
	var ne := LineEdit.new()
	ne.placeholder_text = "新角色键名（如 MyChara）"
	nrow.add_child(ne)
	var nb := Button.new()
	nb.text = "＋新建角色"
	nb.pressed.connect(func():
		var nm: String = ne.text.strip_edges()
		if nm == "" or not CharaDB.get_by_name(nm).is_empty():
			_set_status("新建失败：键名空或已存在")
			return
		if CharaDB.new_character(nm):
			_set_status("已新建角色 %s（必填列默认值）" % nm)
			lst.add_item(nm)
			lst.set_item_metadata(lst.item_count - 1, nm)
			ne.text = "")
	nrow.add_child(nb)
	v.add_child(nrow)
	add_child(pp)
	pp.popup_centered(Vector2i(380, 460))
	_switch_popup = pp

func _open_danmaku_switcher() -> void:
	_close_switch_popup()
	var pp := PopupPanel.new()
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(420, 440)
	pp.add_child(v)
	v.add_child(_shell_cls_v2.make_label("弹幕事件列表（下拉显引用材质——双击=切换）", true, 10))
	var lst := ItemList.new()
	lst.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var idx_map := {}
	for i in events.size():
		var ev: DanmakuEventData = events[i]
		var tex := str(ev.get("texture")) if ev.get("texture") != null else "—"
		lst.add_item("%s [%s] 材质:%s" % [ev.event_name, ev.tag, tex])
		idx_map[lst.item_count - 1] = i
	lst.item_activated.connect(func(i: int):
		_on_ws_selected("danmaku")
		_select(idx_map[i])
		_close_switch_popup())
	v.add_child(lst)
	add_child(pp)
	pp.popup_centered(Vector2i(440, 480))
	_switch_popup = pp

func _close_switch_popup() -> void:
	if _switch_popup != null:
		_switch_popup.queue_free()
		_switch_popup = null

## =============================================================
## 【m132 板03 右坞色板（Krita 式——批复 v2-1/v2-2）】密集网格+创建/修改/
## 删除工具条；修改=画图式调色窗（Godot ColorPicker=SV 大区+色相条+RGB+
## hex——成熟范式直接用）。点色块=复制 HEX；双击=修改。
## =============================================================
const PALETTE_PATH := "user://thx_gamekit/palette.json"
const PALETTE_DEFAULT := ["b50321", "eeb30b", "3bc5ff", "3bff40", "c887ff", "e8e8e8", "9a9aa5", "ffffff", "141419", "ff5555", "ffd700", "7fffd4", "ff8dc5", "9d7bff", "5ac8fa", "ffb26b", "2e4a35", "3d1420", "33291a", "1e2c3d"]

func _build_palette_panel() -> Control:
	var v := VBoxContainer.new()
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	v.add_child(_shell_cls_v2.make_label("色板", false, 12))
	_palette_grid = GridContainer.new()
	_palette_grid.columns = 6
	_palette_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_palette_grid)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 2)
	v.add_child(tools)
	for t in [["＋ 新建", _palette_new], ["✎ 修改", _palette_edit_sel], ["🗑 删除", _palette_del_sel]]:
		var b := Button.new()
		b.text = t[0]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(t[1])
		tools.add_child(b)
	## 【m155 A3②/A5】事件颜色（AB 面）节——直接在色板处配置（_select 动态重挂）
	v.add_child(HSeparator.new())
	v.add_child(_shell_cls_v2.make_label("事件颜色（AB 面·随选中事件）", false, 11))
	var cbox := VBoxContainer.new()
	cbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cbox)
	_palette_color_box = cbox
	_palette_color_refresh()
	## 【m135 联运（批复：色板选色=A 面）+B 面浮窗入口】
	var link := HBoxContainer.new()
	link.add_theme_constant_override("separation", 2)
	v.add_child(link)
	var apply_a := Button.new()
	apply_a.text = "应用到 A 面"
	apply_a.focus_mode = Control.FOCUS_NONE
	apply_a.pressed.connect(_palette_apply_a)
	link.add_child(apply_a)
	var open_b := Button.new()
	open_b.text = "B 面浮窗"
	open_b.focus_mode = Control.FOCUS_NONE
	open_b.pressed.connect(_open_bface_popup)
	link.add_child(open_b)
	v.add_child(_shell_cls_v2.make_label("点色块=复制 HEX｜双击=修改（调色窗）", true, 10))
	_palette_load()
	return v

## 色板选色→A 面（events[selected_idx].color=HEX；表单重挂同步）
func _palette_apply_a() -> void:
	if selected_idx < 0 or selected_idx >= events.size():
		_set_status("先选择一个弹幕事件")
		return
	if _palette_sel < 0 or _palette_sel >= _palette.size():
		_set_status("先点选一个色块")
		return
	var hex: String = _palette[_palette_sel]
	var ev := events[selected_idx]
	ev.set("color", "#" + hex)
	_build_tabs(ev)
	_set_status("已应用 A 面 color=#%s（%s）" % [hex, ev.event_name])

## —— B 面浮窗（批复 v2-3 原批复复刻：RGB 三渐变条+color_ab 表达式框）——
var _bface_popup: PopupPanel = null
var _bf_sliders: Array = []
var _bf_vals: Array = []
const _BF_COLS := ["color_r", "color_g", "color_b"]

func _open_bface_popup() -> void:
	_close_bface_popup()
	var pp := PopupPanel.new()
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(380, 0)
	v.add_theme_constant_override("separation", 6)
	pp.add_child(v)
	v.add_child(_shell_cls_v2.make_label("B 面颜色（color_r/g/b——经 color_ab 命题启用）", true, 11))
	_bf_sliders.clear()
	_bf_vals.clear()
	var ev: DanmakuEventData = events[selected_idx] if selected_idx >= 0 and selected_idx < events.size() else null
	for ci in 3:
		var col: String = _BF_COLS[ci]
		var rawv = ev.get(col) if ev != null else null
		var cur := str(rawv) if rawv != null else "0"
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		v.add_child(row)
		var lb: Label = _shell_cls_v2.make_label(col.replace("color_", "").to_upper(), false, 12)
		lb.custom_minimum_size = Vector2(16, 0)
		lb.add_theme_color_override("font_color", [Color("ff5555"), Color("55ff55"), Color("5599ff")][ci])
		row.add_child(lb)
		var sl := HSlider.new()
		sl.min_value = 0
		sl.max_value = 255
		sl.step = 1
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.custom_minimum_size = Vector2(0, 22)
		sl.value = cur.to_float() if cur.is_valid_float() else 0.0
		row.add_child(sl)
		var le := LineEdit.new()
		le.text = cur
		le.custom_minimum_size = Vector2(64, 0)
		row.add_child(le)
		_bf_sliders.append(sl)
		_bf_vals.append(le)
		sl.value_changed.connect(_bf_on_slide.bind(ci))
		le.text_submitted.connect(_bf_on_text.bind(ci))
	var abrow := VBoxContainer.new()
	abrow.add_theme_constant_override("separation", 2)
	v.add_child(abrow)
	abrow.add_child(_shell_cls_v2.make_label("color_ab（命题式——未开高级=假用 color）", true, 10))
	var ab := LineEdit.new()
	var abraw = ev.get("color_ab") if ev != null else null
	ab.text = str(abraw) if abraw != null else ""
	ab.text_submitted.connect(_bf_on_ab)
	abrow.add_child(ab)
	var close_b := Button.new()
	close_b.text = "应用并关闭"
	close_b.pressed.connect(_bface_apply)
	v.add_child(close_b)
	add_child(pp)
	pp.popup_centered(Vector2i(410, 320))
	_bface_popup = pp

func _bf_write(col: String, val: String) -> void:
	if selected_idx < 0 or selected_idx >= events.size():
		return
	events[selected_idx].set(col, val)

func _bf_on_slide(val: float, ci: int) -> void:
	var txt := str(int(val))
	(_bf_vals[ci] as LineEdit).text = txt
	_bf_write(_BF_COLS[ci], txt)

func _bf_on_text(t: String, ci: int) -> void:
	(_bf_sliders[ci] as HSlider).value = t.to_float() if t.is_valid_float() else 0.0
	_bf_write(_BF_COLS[ci], t.replace("#", ""))

func _bf_on_ab(t: String) -> void:
	_bf_write("color_ab", t)

func _bface_apply() -> void:
	if selected_idx >= 0 and selected_idx < events.size():
		_build_tabs(events[selected_idx])
		_set_status("B 面已应用（%s）" % events[selected_idx].event_name)
	_close_bface_popup()

func _close_bface_popup() -> void:
	if _bface_popup != null:
		_bface_popup.queue_free()
		_bface_popup = null

func _palette_load() -> void:
	_palette.clear()
	var f := FileAccess.open(PALETTE_PATH, FileAccess.READ)
	if f != null:
		var d: Variant = JSON.parse_string(f.get_as_text())
		if d is Array:
			for x in d:
				_palette.append(str(x))
	if _palette.is_empty():
		for h in PALETTE_DEFAULT:
			_palette.append(h)
	_palette_rebuild()

func _palette_save() -> void:
	var f := FileAccess.open(PALETTE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_palette))

func _palette_rebuild() -> void:
	if _palette_grid == null:
		return
	for c in _palette_grid.get_children():
		_palette_grid.remove_child(c)
	_palette_sel = -1
	for i in _palette.size():
		var hex: String = _palette[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(26, 26)
		b.tooltip_text = "#" + hex
		b.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(hex)
		sb.set_corner_radius_all(3)
		sb.set_border_width_all(1)
		sb.border_color = Color("33333d")
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, sb)
		b.pressed.connect(_palette_copy.bind(hex, i))
		b.gui_input.connect(_palette_block_input.bind(i))
		_palette_grid.add_child(b)

## —— 使用者反查栏（m133 板03 底坞条目：谁在引用本事件——角色表五槽扫描）——
var _event_users_list: ItemList = null

func _build_event_users_panel() -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(260, 0)
	v.add_theme_constant_override("separation", 4)
	v.add_child(_shell_cls_v2.make_label("使用者（引用本事件）", false, 11))
	_event_users_list = ItemList.new()
	_event_users_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_event_users_list)
	return v

func _refresh_event_users(ev: DanmakuEventData) -> void:
	if _event_users_list == null:
		return
	_event_users_list.clear()
	var slots := [["main_evs", "主机"], ["sub_evs", "僚机"], ["rest_evs", "休止"], ["skill_evs", "能力"], ["spell_evs", "符卡"]]
	for d in CharaDB.load_all():
		var hits := []
		for sl in slots:
			var lst: PackedStringArray = String(d.get(sl[0], "")).split(";", false)
			for nm in lst:
				if nm.strip_edges() == ev.event_name:
					hits.append(sl[1])
		if not hits.is_empty():
			_event_users_list.add_item("▸ %s（%s）" % [d["Name"], "+".join(hits)])
	if _event_users_list.item_count == 0:
		_event_users_list.add_item("（无——尚无角色槽位挂载此事件）")
	if not _event_users_list.item_activated.is_connected(_on_user_jump):
		_event_users_list.item_activated.connect(_on_user_jump) ## 【m152 重定向·口径确认】双击使用者=跳角色工作区
	_event_users_list.tooltip_text = "双击使用者=跳转角色工作区（重定向=片段/角色绑定——自检批深化）"

func _on_user_jump(idx: int) -> void:
	## 【m152】使用者条目双击=跳角色工作区（重定向轻量——完整改绑自检批）
	if idx < 0 or idx >= _event_users_list.item_count:
		return
	var txt := _event_users_list.get_item_text(idx)
	if txt.begins_with("（"):
		return
	_on_ws_selected("chara")
	_set_status("已跳转角色工作区：%s——槽位绑定在此查看/修改（重定向完整操作自检批深化）" % txt.trim_prefix("▸ "))

func _palette_copy(hex: String, idx: int) -> void:
	_palette_sel = idx
	DisplayServer.clipboard_set("#" + hex)
	_set_status("已复制 #%s（粘进颜色字段即可）" % hex)

func _palette_block_input(ev: InputEvent, idx: int) -> void:
	if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).double_click:
		_palette_sel = idx
		_palette_edit_idx = idx
		_open_color_picker(Color(str(_palette[idx])))

func _palette_new() -> void:
	_palette_edit_idx = -1
	_open_color_picker(Color(_palette[_palette_sel] if _palette_sel >= 0 and _palette_sel < _palette.size() else "b50321"))

func _palette_edit_sel() -> void:
	if _palette_sel < 0 or _palette_sel >= _palette.size():
		_set_status("先点选一个色块（✎ 修改作用于选中块）")
		return
	_palette_edit_idx = _palette_sel
	_open_color_picker(Color(str(_palette[_palette_sel])))

func _palette_del_sel() -> void:
	if _palette_sel < 0 or _palette_sel >= _palette.size():
		_set_status("先点选一个色块")
		return
	_palette.remove_at(_palette_sel)
	_palette_save()
	_palette_rebuild()
	_set_status("已删除色块")

## 调色窗（画图式——ColorPicker：SV 大区+色相条+RGB/HSV 输入+hex）
func _open_color_picker(col: Color) -> void:
	_close_palette_popup()
	var pp := PopupPanel.new()
	var v := VBoxContainer.new()
	pp.add_child(v)
	var cp := ColorPicker.new()
	cp.color = col
	cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(cp)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(row)
	var ok := Button.new()
	ok.text = "确定"
	ok.pressed.connect(_palette_commit.bind(cp))
	row.add_child(ok)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.pressed.connect(_close_palette_popup)
	row.add_child(cancel)
	add_child(pp)
	pp.popup_centered(Vector2i(440, 500))
	_palette_popup = pp

func _palette_commit(cp: ColorPicker) -> void:
	var hex: String = cp.color.to_html(false)
	if _palette_edit_idx >= 0 and _palette_edit_idx < _palette.size():
		_palette[_palette_edit_idx] = hex
		_set_status("已修改色块 #%s" % hex)
	else:
		_palette.append(hex)
		_set_status("已新建色块 #%s" % hex)
	_palette_edit_idx = -1
	_palette_save()
	_palette_rebuild()
	_close_palette_popup()

func _close_palette_popup() -> void:
	if _palette_popup != null:
		_palette_popup.queue_free()
		_palette_popup = null

## —— 场地规则页（m109：scheme 弹幕编辑器新二"场地规则"节——
## 规则头 tag/ID+处理对象+规则范围（缺省段=条带）+sattle 特许+mutual/require+
## ops 场地操作文本（执行器随章节系统）。数据=field_rules.csv（keep 导入，
## 宿主开战装载进 FieldRules；保存即写穿重注册）——
var _fr_rows: Array = []      ## 编辑工作副本（字符串字典）
var _fr_list: ItemList = null

func _build_field_page() -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(box)
	var title := Label.new()
	title.text = "场地规则（区域=框线，缺省段=条带；sattle=框内不应用；mutual=整体覆盖先者；require=需要；multi=倍乘+overwrite=数值覆盖先者——作者 20261123）"
	title.add_theme_font_size_override("font_size", 15)
	box.add_child(title)
	var row0 := HBoxContainer.new()
	box.add_child(row0)
	var newb := Button.new()
	newb.text = "新建规则"
	row0.add_child(newb)
	var delb := Button.new()
	delb.text = "删除选中"
	row0.add_child(delb)
	var saveb := Button.new()
	saveb.text = "保存并应用（field_rules.csv）"
	row0.add_child(saveb)
	var reloadb := Button.new()
	reloadb.text = "重读文件"
	row0.add_child(reloadb)
	_fr_list = ItemList.new()
	_fr_list.custom_minimum_size = Vector2(760, 160)
	box.add_child(_fr_list)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	box.add_child(grid)
	var cells := {}
	var col_fields := [
		["id", "ID"], ["tag", "本地化键名"], ["chara", "处理角色(1/0)"], ["danmaku", "处理弹幕(1/0)"],
		["box", "主范围 x0,y0,x1,y1"], ["sattle", "特许范围 x0,y0,x1,y1"], ["mutual", "互斥(分号)"], ["require", "需要(分号)"],
		["multi", "倍乘值(multi——空=非倍乘规则)"], ["overwrite", "覆盖(1=数值先者)"],
	]
	var editors := {}
	for cf in col_fields:
		var l := Label.new()
		l.text = cf[1]
		grid.add_child(l)
		var e := LineEdit.new()
		e.custom_minimum_size = Vector2(200, 0)
		grid.add_child(e)
		editors[cf[0]] = e
	var status := Label.new()
	status.text = ""
	status.add_theme_font_size_override("font_size", 12)
	box.add_child(status)

	var refresh_list := func():
		_fr_list.clear()
		for i in _fr_rows.size():
			var r: Dictionary = _fr_rows[i]
			_fr_list.add_item("%s（%s） 框[%s] 特许[%s]" % [str(r.get("id", "")), str(r.get("tag", "")), str(r.get("box", "")), str(r.get("sattle", ""))])

	var load_from_row := func(idx: int):
		if idx < 0 or idx >= _fr_rows.size():
			return
		var r: Dictionary = _fr_rows[idx]
		for cf in col_fields:
			(editors[cf[0]] as LineEdit).text = str(r.get(cf[0], ""))

	newb.pressed.connect(func():
		_fr_rows.append({"id": "rule_%d" % (_fr_rows.size() + 1), "tag": "新规则", "chara": "1", "danmaku": "0",
			"box": "", "sattle": "", "mutual": "", "require": "", "ops": ""})
		refresh_list.call()
		_fr_list.select(_fr_rows.size() - 1)
		load_from_row.call(_fr_rows.size() - 1))
	delb.pressed.connect(func():
		var sel := _fr_list.get_selected_items()
		if sel.is_empty():
			status.text = "先选中要删除的规则"
			return
		_fr_rows.remove_at(sel[0])
		status.text = "已删除（保存后生效）"
		refresh_list.call())
	reloadb.pressed.connect(func():
		_fr_rows = FieldRules.csv_rows()
		refresh_list.call()
		status.text = "已重读 field_rules.csv（%d 条）" % _fr_rows.size())
	saveb.pressed.connect(func():
		var sel := _fr_list.get_selected_items()
		if not sel.is_empty():
			var idx: int = sel[0]
			if idx < _fr_rows.size():
				for cf in col_fields:
					_fr_rows[idx][cf[0]] = (editors[cf[0]] as LineEdit).text.strip_edges()
		var err: String = FieldRules.save_csv_rows(_fr_rows, THXKit.kpath("res://addons/thx_gamekit/data/field_rules.csv"))
		if err == "":
			FieldRules.clear()
			var n: int = FieldRules.load_csv(THXKit.kpath("res://addons/thx_gamekit/data/field_rules.csv"))
			status.text = "已保存并应用（%d 条规则活跃）" % n
		else:
			status.text = "保存失败：" + err)
	_fr_rows = FieldRules.csv_rows()
	refresh_list.call()
	return sc

## —— 章节页（m116·0.2.0 第一批：章节主表编辑——scheme"关卡设置/总剪辑/章节"节）
## 数据=chapters.csv（keep 导入）：id/name/order/transition(continue|next)/
## loop(flow|trigged|slug|loop)/goto/skip/select/fix/music_plan/track/start/
## entrance_clips(分号片段名)/local_triggers/globe_triggers(分号"类型:脚本")/
## enemypcs/boss_data——角色出场条目/运动关键帧/动画剪辑=后续批消费
var _ch_rows: Array = []
var _ch_list: ItemList = null
var _ch_strip: Control = null ## 总剪辑时间轴条（m120 可视化起步件）

func _build_chapter_page() -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(box)
	var title := Label.new()
	title.text = "章节（总剪辑=关卡时间轴；章节=组成单元。转场 continue/next；循环 flow/trigged/slug/loop；逻辑 goto=目标[|条件]/skip=id[|条件];…/select=条件/fix=起始,结束（the_start~the_fin）；音乐方案 continue/hard/soft/sfx/loop:A[,B]；tick=章节局部帧）"
	title.add_theme_font_size_override("font_size", 14)
	box.add_child(title)
	var row0 := HBoxContainer.new()
	box.add_child(row0)
	var newb := Button.new()
	newb.text = "新建章节"
	row0.add_child(newb)
	var delb := Button.new()
	delb.text = "删除选中"
	row0.add_child(delb)
	var upb := Button.new()
	upb.text = "上移"
	row0.add_child(upb)
	var saveb := Button.new()
	saveb.text = "保存并应用（chapters.csv）"
	row0.add_child(saveb)
	var reloadb := Button.new()
	reloadb.text = "重读文件"
	row0.add_child(reloadb)
	_ch_list = ItemList.new()
	_ch_list.custom_minimum_size = Vector2(760, 150)
	box.add_child(_ch_list)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	box.add_child(grid)
	var col_fields := [
		["id", "ID"], ["name", "章节名"], ["order", "顺序"], ["transition", "转场(continue/next)"],
		["loop", "循环(flow/trigged/slug/loop)"], ["goto", "跳转(目标[|条件])"], ["skip", "跳过(id[|条件];…)"], ["select", "抉择(条件)"],
		["fix", "并列混合(起始,结束)"], ["music_plan", "音乐方案"], ["music_track", "音乐轨"], ["music_start", "起始点(秒)"],
		["enemypcs", "章节敌机出场数"], ["boss_data", "boss 数据(键=值;…)"],
		["background", "背景画面(png/bmp/ogv 名或路径)"], ["moves", "运动关键帧(名@tick:x,y|cx,cy;…)"],
		["midboss", "midboss 标签(1=道中boss章——击破认定 dochuhit)"],
	]
	var editors := {}
	for cf in col_fields:
		var l := Label.new()
		l.text = cf[1]
		grid.add_child(l)
		var e := LineEdit.new()
		e.custom_minimum_size = Vector2(180, 0)
		grid.add_child(e)
		editors[cf[0]] = e
	var l_ch := Label.new()
	l_ch.text = "角色出场（名:进:出:x,y:运动;…；tick=章节局部帧）"
	grid.add_child(l_ch)
	var e_chars := LineEdit.new()
	e_chars.custom_minimum_size = Vector2(430, 0)
	grid.add_child(e_chars)
	var l_ccl := Label.new()
	l_ccl.text = "角色片段（角色:片段@tick[:长度];…——轨道树角色行双击展开/拖块编排）"
	grid.add_child(l_ccl)
	var e_cclips := LineEdit.new()
	e_cclips.custom_minimum_size = Vector2(430, 0)
	grid.add_child(e_cclips)
	var l2 := Label.new()
	l2.text = "入场片段（分号=片段名序列）"
	grid.add_child(l2)
	var e_clips := LineEdit.new()
	e_clips.custom_minimum_size = Vector2(430, 0)
	grid.add_child(e_clips)
	var l3 := Label.new()
	l3.text = "章节触发器（分号=类型:脚本；globe_/l_ 前缀；starter/finner/ticker/threshold/feedback）"
	grid.add_child(l3)
	var e_loc := LineEdit.new()
	e_loc.custom_minimum_size = Vector2(430, 0)
	grid.add_child(e_loc)
	var e_glb := LineEdit.new()
	e_glb.custom_minimum_size = Vector2(430, 0)
	grid.add_child(e_glb)
	var status := Label.new()
	status.text = ""
	status.add_theme_font_size_override("font_size", 12)
	box.add_child(status)

	var refresh_list := func():
		_ch_list.clear()
		for i in _ch_rows.size():
			var r: Dictionary = _ch_rows[i]
			_ch_list.add_item("%s（%s） 顺序%s %s/%s 片段[%s]" % [str(r.get("id", "")), str(r.get("name", "")),
				str(r.get("order", "")), str(r.get("transition", "")), str(r.get("loop", "")), str(r.get("entrance_clips", ""))])
		if _ch_strip != null:
			_ch_strip.queue_redraw()

	var load_from_row := func(idx: int):
		if idx < 0 or idx >= _ch_rows.size():
			return
		var r: Dictionary = _ch_rows[idx]
		for cf in col_fields:
			(editors[cf[0]] as LineEdit).text = str(r.get(cf[0], ""))
		(e_clips as LineEdit).text = str(r.get("entrance_clips", ""))
		(e_chars as LineEdit).text = str(r.get("chars", ""))
		(e_cclips as LineEdit).text = str(r.get("chara_clips", ""))
		(e_loc as LineEdit).text = str(r.get("local_triggers", ""))
		(e_glb as LineEdit).text = str(r.get("globe_triggers", ""))

	## —— 总剪辑时间轴条（m120 可视化起步件：数据驱动自绘——ordered 块芯片/
	## skip 灰/fix 橙/select 菱形/goto 记号；点击芯片=选中行。剪辑可视化的
	## 第一格——等作者 SVG 规格再标准化）——
	var strip := Control.new()
	strip.custom_minimum_size = Vector2(760, 46)
	box.add_child(strip)
	_ch_strip = strip
	var strip_draw := func():
		strip.draw_rect(Rect2(Vector2.ZERO, strip.size), Color(0.08, 0.09, 0.12))
		var arr: Array = _ch_rows.duplicate()
		arr.sort_custom(func(p, q): return int(float(str(p.get("order", "0")))) < int(float(str(q.get("order", "0")))))
		var n := maxi(1, arr.size())
		var cw := strip.size.x / float(n)
		for i2 in arr.size():
			var r2: Dictionary = arr[i2]
			var rect := Rect2(Vector2(i2 * cw + 2, 4), Vector2(maxf(6.0, cw - 4.0), 26))
			var col := Color(0.45, 0.65, 0.9)
			if str(r2.get("skip", "")) != "":
				col = Color(0.32, 0.32, 0.36)
			if str(r2.get("fix", "")) != "":
				col = Color(0.9, 0.6, 0.3)
			strip.draw_rect(rect, col)
			strip.draw_rect(rect, Color(1, 1, 1, 0.25), false, 1.0)
			if str(r2.get("select", "")) != "":
				strip.draw_circle(Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + 4.0), 3.0, Color(1, 1, 1, 0.9))
			strip.draw_string(ThemeDB.fallback_font, rect.position + Vector2(3, 19), str(r2.get("id", "")),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.95))
			if str(r2.get("goto", "")) != "":
				strip.draw_string(ThemeDB.fallback_font, rect.position + Vector2(3, 40), "→" + str(r2.get("goto", "")),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 0.85, 0.5))
	strip.draw.connect(strip_draw)
	strip.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			var arr2: Array = _ch_rows.duplicate()
			arr2.sort_custom(func(p, q): return int(float(str(p.get("order", "0")))) < int(float(str(q.get("order", "0")))))
			var n2 := maxi(1, arr2.size())
			var cw2 := strip.size.x / float(n2)
			var i3 := clampi(int(ev.position.x / cw2), 0, n2 - 1)
			var rid := str(arr2[i3].get("id", ""))
			for li in _ch_rows.size():
				if str(_ch_rows[li].get("id", "")) == rid:
					_ch_list.select(li)
					load_from_row.call(li)
					break)

	newb.pressed.connect(func():
		var prev := _ch_rows.size()
		_ch_create_now() ## 【m177】统一出口（时间轴/块链/右坞章选同步由 _tl_sync_rows 承担）
		refresh_list.call()
		if _ch_rows.size() > prev:
			_ch_list.select(_ch_rows.size() - 1)
			load_from_row.call(_ch_rows.size() - 1))
	delb.pressed.connect(func():
		var sel := _ch_list.get_selected_items()
		if sel.is_empty():
			status.text = "先选中要删除的章节"
			return
		_ch_rows.remove_at(sel[0])
		status.text = "已删除（保存后生效）"
		refresh_list.call())
	upb.pressed.connect(func():
		var sel := _ch_list.get_selected_items()
		if sel.is_empty() or sel[0] == 0:
			return
		var i: int = sel[0]
		var rowtmp = _ch_rows[i - 1]
		_ch_rows[i - 1] = _ch_rows[i]
		_ch_rows[i] = rowtmp
		refresh_list.call()
		_ch_list.select(i - 1))
	reloadb.pressed.connect(func():
		_ch_rows = _ch_rows_ordered_load()
		refresh_list.call()
		status.text = "已重读 chapters.csv（%d 章）" % _ch_rows.size())
	saveb.pressed.connect(func():
		var sel := _ch_list.get_selected_items()
		if not sel.is_empty():
			var idx: int = sel[0]
			if idx < _ch_rows.size():
				for cf in col_fields:
					_ch_rows[idx][cf[0]] = (editors[cf[0]] as LineEdit).text.strip_edges()
				_ch_rows[idx]["entrance_clips"] = (e_clips as LineEdit).text.strip_edges()
				_ch_rows[idx]["chars"] = (e_chars as LineEdit).text.strip_edges()
				_ch_rows[idx]["chara_clips"] = (e_cclips as LineEdit).text.strip_edges()
			_ch_rows[idx]["local_triggers"] = (e_loc as LineEdit).text.strip_edges()
			_ch_rows[idx]["globe_triggers"] = (e_glb as LineEdit).text.strip_edges()
		## 【m179 B5 二期 E-01】保存按编辑器行序重写 order 列（行序=真章序——
		## 上下移/新建/重排后保存即定序；重读按 order 排序=行序回放·三面一致）
		_ch_renumber_orders()
		## 【m162 A9 分流（作者定稿）】模块归属：章节链=关卡数据→不写官方基线
		## （写工程/发布包落盘）；=游戏数据→照旧基线
		var mo_ch: int = int(THXKit.scenario_cfg.get("module_owner", {}).get("章节链", 1))
		if mo_ch == 1:
			status.text = "章节链已按归属〔关卡数据〕跳过官方基线——请通过保存工程(.thxp)/发布包落盘（工作集保留）"
			return
		var err: String = ChapterData.save_csv_rows(_ch_rows, THXKit.kpath("res://addons/thx_gamekit/data/chapters.csv"))
		if err == "":
			ChapterData.clear()
			var n: int = ChapterData.load_csv(THXKit.kpath("res://addons/thx_gamekit/data/chapters.csv"))
			status.text = "已保存并应用（%d 章活跃）" % n
		else:
			status.text = "保存失败：" + err)
	## 【m184 口径45】工作集优先——页首挂载不再无条件重读 csv（此前时间轴/块链上
	## 的未保存章集会被本页首开吞掉——空集重读覆盖族第二例）；空才读盘·有=刷新显示
	if _ch_rows.is_empty():
		_ch_rows = _ch_rows_ordered_load()
	else:
		refresh_list.call()
	return sc

## —— 【m179 B5 二期 E-01/K-12 P0】章序 ordered 化（编辑器/预览/实机三面一致）——
## 加载即按 order 列稳定排序（order 升序·注册序次键——与游戏 ChapterData.ordered()
## 同法）；保存侧按编辑器行序重写 order 列（行序=真章序）——order 与行序永一致，
## "order 列与物理行序不同则章序错"（审计 D1/E-01）不再可能。
func _ch_rows_ordered_load() -> Array:
	return ChapterData.order_rows(ChapterData.csv_rows())

func _ch_renumber_orders() -> void:
	## 【m179 B5 二期 E-01】行序=真章序——保存前把 order 列重写为行序 1..n
	## （上下移/新建/重排后保存即定序；重读按 order 排序=行序回放）
	for i in _ch_rows.size():
		_ch_rows[i]["order"] = str(i + 1)

## —— 弹幕页（原主体：事件列表 + 标签页）——
func _build_danmaku_page() -> HSplitContainer:
	## 【m154 A3 最终布局（Penpot m124 批复×m152 对换合并稿·作者确认）】
	## 中央=HSplit〔参数面板（通用参数/弹幕表达/使用者=主编辑位·m152）｜
	## 弹幕显示预览+右下角操作条（预览画布尺寸·批复1；播放操作右下角·批复3）〕
	## 底坞=弹幕事件列表+符卡列表（中部面板下沉·m152）+表达式速查框（下坞右侧·批复2）
	var split := HSplitContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pside := VBoxContainer.new()
	pside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pside.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(pside)
	var prow := HBoxContainer.new()
	prow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	prow.add_theme_constant_override("separation", 8)
	pside.add_child(prow)
	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	prow.add_child(_tabs)
	## 【m155 A3④】右侧使用者栏删去（重复——作者令；反查数据 _refresh_event_users 判空安全）
	## 【m155 A3③】中央预览区移右坞〔色板|展示〕双标签页——中央=参数满幅
	return split

## —— 中央预览操作（浮窗 stage 联动——真实发射链）——
func _build_dm_tool_tab() -> Control:
	## 【m158 A4】右坞工具标签——变量/运算目录常驻（搜索+分类+双击插入焦点表达式框）
	var v := VBoxContainer.new()
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	var cat_o := OptionButton.new()
	for c in TOOL_CATS:
		cat_o.add_item(c)
	cat_o.select(2)
	v.add_child(cat_o)
	var search := LineEdit.new()
	search.placeholder_text = "搜索变量/运算…"
	v.add_child(search)
	var lst := ItemList.new()
	lst.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(lst)
	var tip := Label.new()
	tip.text = "双击条目=插入到最近编辑的表达式框（先点击目标输入框）"
	tip.add_theme_font_size_override("font_size", 11)
	v.add_child(tip)
	var rebuild := func():
		lst.clear()
		var kw := search.text.strip_edges()
		for entry in _tool_entries(cat_o.selected, kw):
			lst.add_item(entry)
		if lst.item_count == 0:
			lst.add_item("（无匹配条目）")
	cat_o.item_selected.connect(func(_i: int): rebuild.call())
	search.text_changed.connect(func(_t: String): rebuild.call())
	rebuild.call()
	lst.item_activated.connect(func(i: int):
		if i >= 0 and i < lst.item_count:
			var txt := lst.get_item_text(i)
			var pi2 := txt.find("→ ")
			_expr_insert(txt.substr(pi2 + 2) if pi2 >= 0 else txt))
	return v

## 【m159 A10 延伸（作者令）】参数解释表（策划案口径——悬停参数文字显示注释标签，
## Label tooltip_text=引擎原生悬停显示/离开关闭；随字段扩充）
const _PARAM_DOCS := {
	"event_name": "弹幕事件命名——弹幕变量：在此命名后可被片段/角色槽位引用",
	"timeline_frame": "时间轴帧：-1=火控循环（随火力点节拍触发）；正数=时间轴定点帧触发",
	"texture": "材质名：弹幕贴图（粒子=2 的次方、方向朝右；激光=单像素线）",
	"spin_x": "旋转-运动中心 X（像素，默认 0）：贴图旋转与运动参考点",
	"spin_y": "旋转-运动中心 Y（像素，默认 0）：贴图旋转与运动参考点",
	"hitbox": "判定盒图（黑白 PNG）：白像素=判定区——所见即所判",
	"color_adv": "颜色（#hex）·高级 RGB：支持 A/B 面双颜色（color_ab 命题切换）",
	"dmg": "伤害（整式）：命中时结算的伤害值，支持表达式",
	"hue": "色相偏移（-256~256，相对 color 的偏移量）",
	"saturation": "饱和度（0~256 浮点，支持表达式）",
	"alarm": "预警时长（帧）：瞬时类弹幕出现前的预警显示帧数",
	"x_offset": "x偏差：弹幕相对于火力点的起始 x 坐标；绝对坐标（is_abs_coord）为真则从绝对坐标发起；也作为物弹友伤屏蔽遮罩起点 x（整式）",
	"y_offset": "y偏差：弹幕相对于火力点的起始 y 坐标；绝对坐标为真则从绝对坐标发起；也作为物弹友伤屏蔽遮罩起点 y（整式，遮罩起点）",
	"is_abs_coord": "坐标定值：决定弹幕事件以战场绝对坐标还是火力点当前相对坐标",
	"color": "颜色：弹幕的 HSL 渲染颜色——弹幕材质本是黑白单通道图（如 ZUN 原作），需指定颜色；可填十六进制（如 b50321）或十进制数组 [181,3,33]",
	"alpha": "不透明度：透明度随时间的表达式，全不透明=256；建议维持 180 以上（180 视觉上半透明，再低人眼难捕捉）",
	"pass": "隐藏条件（命题）：为真时弹幕继续运行但不注册弹幕图/热力图、不渲染显示",
	"rate": "弹幕概率：随机释放的可能性——rate_roll<=rate 时弹幕释放",
	"danmaku_size_muti": "弹幕规格参数（发射规格）：乘以所属材质包规格=弹幕实际画布规格",
	"repeat_time": "弹幕重复时间（帧）：事件出现后重新释放一个副本的间隔",
	"repeat_freq": "弹幕重复频率：持续时间中重复发射弹幕的次数；0=禁用重复",
	"dmg_allow_moderate": "允许伤害调整：该伤害是否允许被道具、回路等调整",
	"is_phy": "物弹选取：启用友伤并参与双方弹幕图，父类渲染自动加 24×getChara(normal) 跳过遮罩",
	"is_cannon": "火炮选取：启用单独释放——按重复时间/频率按时序生成重复频率为 0 的弹幕粒子节点",
	"rotate_range": "旋转散布范围（弧度，浮点式）：≥π=全圆散布",
	## 【m165 A10 备忘续扩（作者令：输入框注释扩充留清单备忘——策划案逐字段）】
	"rotate_div": "旋转散布分割数（整式）：散布扇内均分的副本数量（0=不分割）",
	"rotate_rate": "旋转速率（浮点式）：整扇随时间旋转的角速度（弧度/帧）",
	"rotate_offset": "旋转偏移（浮点式）：散布整体朝向的偏转角",
	"rotate_sequence": "旋转序列（序列式）：副本角度的自定义序列（替代均分）",
	"rotate_pingpong": "旋转往复：散布角随时间来回摆动（开/关）",
	"rotate_delay": "旋转延时（帧）：各分割副本间错峰出现的间隔帧数",
	"speed": "初速度（浮点式）：弹幕出膛初速（像素/帧）",
	"x": "x 速度/运动式（浮点式）：物弹/Functed 类的 x 方向速度表达式",
	"y": "y 速度/运动式（浮点式）：物弹/Functed 类的 y 方向速度表达式",
	"acc": "加速度（浮点式）：速度随时间的变化率（Functed 积分项）",
	"turn_arg": "转向参数（浮点式）：点向/弯曲类转向的速率或半径参数",
	"speed_max": "速度上限（浮点式）：加速度积分不得超过的最大速度",
	"lost_max": "失控上限（浮点式）：lost_if 失锁后航程/时间的最大值",
	"lost_min": "失控下限（浮点式）：lost_if 失锁前必须保持锁定的最小值",
	"lost_if": "失锁条件（命题）：为真时暂时脱离目标锁定转直线飞行（点向类）",
	"explode_condit": "消弹条件（命题）：为真时弹幕消亡（结算爆炸/消弹特效）",
	"release_condit": "释放条件（命题）：为真时触发子事件（release 列）释放",
	"explode": "消弹事件：消弹时承接的子弹幕事件（空=直接消失）",
	"release": "释放事件：释放条件满足时承接的子弹幕事件",
	"can_destroy": "可摧毁（对撞）：命题为真时本弹可被对方弹幕摧毁",
	"laser_n_step": "激光采样步（整数）：n(k) 换元遍历的采样密度",
	"alarm_shader_alpha": "预警透明度：预警期激光线的显示透明度",
	"laser_render_scale": "激光渲染规模：激光宽度的渲染倍乘（表达式可变，6 帧一拍）",
	"clash_ddm": "对撞名单（对撞域）：可被摧毁的来源弹幕族（ddms/ddme/ddmp 系，空=敌侧）",
	"clash": "对撞（命题）：真=参与对撞检测——可被物弹/敌弹摧毁（NodesB 间互推）",
	"active": "激活（命题）：真=任何弹幕接触即跳过释放条件触发释放事件",
	"targe": "点向目标（目标选择器式）：Nodes/点向类的追踪目标",
}
const _HELP_WS := {
	"danmaku": "弹幕工作区：中央=参数面板（通用参数/弹幕表达/使用者）；右坞=色板（含事件颜色 AB 面）/展示/工具；底坞=表达式速查。",
	"clip": "关卡剪辑工作区（主界面）\n· 关卡态：中央=章节节点图——单击=选中章节（底坞=该章时间轴）｜左键双击=进入章节剪辑（中央=该章预览·底坞时间轴编辑）｜右键双击=直接预览该章｜顶部「▶ 总体预览」=从头开始。\n· 章节剪辑/预览态：中央只有预览画布（场地背景+角色贴图+弹幕快照=播放头帧状态重建）；返回=底坞「⏴ 返回关卡剪辑」或双击 Esc。\n· 底坞工具条：‹/›=±10 帧｜▶=逐帧播放（空格=从锚点播放/暂停——暂停移除播放头）｜⏹=停止（Enter 同效·锚点回开头）｜「帧 N」=当前预览帧。\n· 底坞右侧「预览」组=预览画布缩放：＋/－/1:1（每像素对应·超出视口出滚动条）/适配（自适应高度·默认规格）；画布上滚轮同效。「时间轴」组=时间轴横轴缩放（两回事）。\n· 时间轴操作：滚轮=±10 帧读帧｜Ctrl+滚轮=时间轴缩放｜拖片段块=锚定起始 tick｜Ctrl+拖=复制｜点选+🗑=删除｜🧲=对齐事件帧｜右键=锚点定位（播放起点·金色楔形旗）｜红线=播放头（仅播放中可见）。\n· 章节剪辑模式的改动与关卡同存（不询问）。右坞=片段属性五标签。跨章流转（goto/skip/transition）=逻辑工作区节点图承担。",
	"chapter": "关卡工作区：中央=章节链块链（点选章块）/章节数据；右坞=章节属性（下拉/勾选/行编辑器）；底坞=时间轴。运动关键帧=时间轴金色菱形拖动。",
	"chara": "角色工作区：中央=位置（火力点配置图·拖拽写回）/数据表单/杂兵。位置页右坞=「角色 ▾／弹幕 ▾」切换钮（角色列表双击=切换当前调整的角色）+角色运动面板（单轨·素材库「角色运动」可拖入·▶ 播放=主画布运动预览·⤓ 落地本章=积分成关键帧写回章节 moves）+模特配置；数据表单页右坞=检查器。",
	"logic": "逻辑工作区：节点图——右键划过连线=切断；左键点线±5px=抓起重连；左键端口=引线。",
	"field": "场地工作区：场地画布（框线拖拽改范围）+规则表单+排布。",
}
var _chapter_preview_win: Window = null

func _open_chapter_preview() -> void:
	## 【m161→m164 A7 v2.2】章节运行预览副本（快照缓存+全信号接线+角色渲染）
	if _ch_rows.is_empty():
		_set_status("章节链为空——先生成/新建章节")
		return
	if _chapter_preview_win != null and is_instance_valid(_chapter_preview_win):
		_chapter_preview_win.queue_free()
	var ri: int = _chap_insp_pick.selected if _chap_insp_pick != null and _chap_insp_pick.item_count > 0 else 0
	var ch_anchor := 0
	if _tl_canvas != null:
		var g_anchor: int = _tl_canvas.playhead_frame if (_tl_canvas.playing and _tl_canvas.head_visible) else _tl_canvas.anchor_frame
		if ri >= 0 and ri < _tl_canvas._row_offsets.size():
			var off_d: Dictionary = _tl_canvas._row_offsets[ri]
			var x0_f: int = int(round(float(off_d.get("x0", 0.0)) / maxf(_tl_canvas.px_per_frame, 0.01)))
			var dur_f: int = int(off_d.get("dur", 600))
			if g_anchor >= x0_f and g_anchor < x0_f + dur_f:
				ch_anchor = g_anchor - x0_f
	var cp_cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/chapter_preview.gd")
	var cp: Node2D = cp_cls.new()
	cp.setup(_ch_rows, ri, _clip_lengths_map(), ch_anchor) ## 【m164 v2.2】章节局部锚点=裁剪与起播基准
	_chapter_preview_win = Window.new()
	_chapter_preview_win.title = "章节运行预览（A7 v2.2）——%s" % str(_ch_rows[ri].get("id", ""))
	_chapter_preview_win.size = Vector2i(430, 512)
	_chapter_preview_win.add_child(cp)
	_chapter_preview_win.close_requested.connect(func(): _chapter_preview_win.queue_free()) ## 【m168 窗口关闭信号铁则】X 按钮≠自动关窗
	add_child(_chapter_preview_win) ## 随编辑器释放（空转教训范式）
	_chapter_preview_win.popup_centered()
	_set_status("章节运行预览已开（锚点帧=%d）：快照缓存+全信号+角色剪影（Space 暂停 / Esc 关窗）" % ch_anchor)

func _gen_jike_test() -> void:
	_gen_sample_set()

## 【m169 作者令】从系统自带模板添加一套示例章节-片段-事件（顶栏「工具」——
## 长期验证设施：每轮随修改更新生成样式；给别的用户测系统稳定+方便新建）
## 一套=示例事件（官方 demo_aimed 引用）+示例片段（多 tick+终止符+场内对话占位）
## +示例章节（自机狙测试章+chars/moves/触发器完整展示——链路全特征）
func _gen_sample_set() -> void:
	var cd: ClipData = null
	for c in GameGlobals.editor_clips:
		if str(c.clip_name) == "clip_jike_test":
			cd = c
			break
	if cd == null:
		cd = ClipData.new()
		cd.clip_name = "clip_jike_test"
		GameGlobals.editor_clips.append(cd)
	cd.length_ticks = 120
	cd.end_tick = 120
	cd.ticks = {0: ["demo_aimed"]}
	cd.bump_snap()
	## 示例片段 2：多 tick 事件+早终止+对话链占位（展示片段全特征）
	var cd2: ClipData = null
	for c in GameGlobals.editor_clips:
		if str(c.clip_name) == "clip_sample_multi":
			cd2 = c
			break
	if cd2 == null:
		cd2 = ClipData.new()
		cd2.clip_name = "clip_sample_multi"
		GameGlobals.editor_clips.append(cd2)
	cd2.length_ticks = 40
	cd2.end_tick = 30
	cd2.group = "sample"
	cd2.dialog = "dialog_sample_intro"
	cd2.ticks = {0: ["demo_aimed"], 6: ["demo_aimed"], 12: ["demo_aimed"]}
	cd2.bump_snap()
	## 示例背景两张（【m171】背景换装点演示——缺则生成纯色图，免 toast 噪声）
	for bgn in [["bg_sample_a", Color("1a2438")], ["bg_sample_b", Color("381a20")]]:
		var bdir := THXKit.kpath("res://addons/thx_gamekit/data/bg")
		DirAccess.make_dir_recursive_absolute(bdir)
		var bpath := bdir + "/" + str(bgn[0]) + ".png"
		if not FileAccess.file_exists(bpath):
			var img := Image.create(160, 120, false, Image.FORMAT_RGB8)
			img.fill(bgn[1] as Color)
			for px in 8:
				img.set_pixel(px * 20, 60, Color(1, 1, 1, 1))
			img.save_png(bpath)
	var jid := "chapter_jike_test"
	## 右坞章选同步（预览 ri 取 _chap_insp_pick.selected——不同步=切片不含测试章=预览空转）
	var jidx := -1
	for i in _ch_rows.size():
		if str(_ch_rows[i].get("id", "")) == jid:
			jidx = i
			break
	if _chap_insp_pick != null and jidx >= 0:
		if _chap_insp_pick.item_count != _ch_rows.size():
			_chap_insp_pick.clear()
			for i in _ch_rows.size():
				_chap_insp_pick.add_item("%s（%s）" % [_ch_rows[i].get("name", ""), _ch_rows[i].get("id", "")])
		_chap_insp_pick.select(jidx)
		_chap_insp_changed(jidx)
	var jid2: String = jid
	for ch in _ch_rows:
		if str(ch.get("id", "")) == jid2:
			ch["entrance_clips"] = "clip_jike_test@30;clip_jike_test@150;clip_sample_multi@240"
			ch["chars"] = "boss_jike:0:600:200,90:stay"
			ch["chara_clips"] = "boss_jike:clip_sample_multi@60:80" ## 【m171】角色搭载（:80=截断长度——轨道树子轨展示）
			ch["moves"] = "boss_jike@90:130,110;boss_jike@180:270,110|200,60"
			ch["local_triggers"] = "starter:toast(自机狙测试章启动);threshold:chaptertime>=90=toast(90帧到位)"
			ch["background"] = "bg_sample_a@200;bg_sample_b@420" ## 【m171】背景换装点（轨道树背景轨展示）
			_set_status("示例套件已重置（章节-片段-事件一套·含角色搭载片段/背景换装点/多 tick 片段全特征）——「保存」后「▶ 章节运行预览」验证；时间轴双击角色行展开片段子轨")
			if _chain_cv != null:
				_chain_cv.set_rows(_ch_rows)
			if _tl_canvas != null:
				_tl_canvas.set_rows(_ch_rows)
			return
	_ch_rows.append({"id": jid, "name": "自机狙测试", "order": str(_ch_rows.size() + 1),
		"transition": "next", "entrance_clips": "clip_jike_test@30;clip_jike_test@150;clip_sample_multi@240",
		"chars": "boss_jike:0:600:200,90:stay",
		"chara_clips": "boss_jike:clip_sample_multi@60:80",
		"moves": "boss_jike@90:130,110;boss_jike@180:270,110|200,60",
		"local_triggers": "starter:toast(自机狙测试章启动);threshold:chaptertime>=90=toast(90帧到位)",
		"background": "bg_sample_a@200;bg_sample_b@420"})
	if _chain_cv != null:
		_chain_cv.set_rows(_ch_rows)
	_chain_cv.select(_ch_rows.size() - 1)
	_set_status("已从系统自带模板添加示例套件（章节-片段-事件·全特征）——「保存」后用「▶ 章节运行预览」验证全链路")

func _open_project_lib() -> void:
	## 【m159 A9②】工程资源库面板——PROJECTS_DIR/*.thxp + content/*.thxe（排除 public）
	var win := Window.new()
	win.title = "工程资源库（本地部署侧——打开哪个改哪个）"
	win.size = Vector2i(560, 480)
	win.close_requested.connect(func(): win.queue_free()) ## 【m168 窗口关闭信号铁则】
	_dialog_reparent(win)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	win.add_child(v)
	var cap := Label.new()
	cap.text = "双击条目=载入工程/发布包"
	v.add_child(cap)
	var lst := ItemList.new()
	lst.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(lst)
	var refresh := func():
		lst.clear()
		var da := DirAccess.open(THXKit.PROJECTS_DIR)
		if da != null:
			da.list_dir_begin()
			var f9 := da.get_next()
			while f9 != "":
				if f9.ends_with(".thxp"):
					lst.add_item("〔工程〕" + f9)
					lst.set_item_metadata(lst.item_count - 1, String(THXKit.PROJECTS_DIR).path_join(f9))
				f9 = da.get_next()
		var cr := ContentFS.content_root()
		var da2 := DirAccess.open(cr)
		if da2 != null:
			da2.list_dir_begin()
			var f10 := da2.get_next()
			while f10 != "":
				if f10.ends_with(".thxe") and f10.get_basename().to_lower() != "public":
					lst.add_item("〔发布〕" + f10)
					lst.set_item_metadata(lst.item_count - 1, cr.path_join(f10))
				f10 = da2.get_next()
	refresh.call()
	var rb := Button.new()
	rb.text = "刷新"
	rb.focus_mode = Control.FOCUS_NONE
	rb.pressed.connect(refresh)
	v.add_child(rb)
	lst.item_activated.connect(func(i: int):
		var p10: String = str(lst.get_item_metadata(i))
		if p10 != "" and FileAccess.file_exists(p10):
			_load_package(p10)
			if p10.ends_with(".thxp"):
				_project_path = p10
			_recent_write(p10)
			win.queue_free())
	add_child(win)
	win.popup_centered()

func _open_help_panel() -> void:
	## 【m158 A10】指引窗（可关闭——作者批复"双击'/'呼出可以关闭的介绍窗口"）
	if _help_panel != null and is_instance_valid(_help_panel):
		_help_panel.queue_free()
		_help_panel = null
		return
	_help_panel = PanelContainer.new()
	## 【m199 作者令】"介绍用在指引区"——界面字幕撤进来后文本变长：面板改**不透明底**
	## （此前透明=文字压在画布/工具条上难读）+正文入滚动框（高度封顶·不盖到切换条）
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = _shell_cls_v2.C_SHELL
	hsb.border_color = _shell_cls_v2.C_ACCENT2
	hsb.set_border_width_all(1)
	hsb.set_corner_radius_all(6)
	hsb.set_content_margin_all(12)
	_help_panel.add_theme_stylebox_override("panel", hsb)
	var box9 := VBoxContainer.new()
	box9.add_theme_constant_override("separation", 8)
	_help_panel.add_child(box9)
	var t9 := Label.new()
	var ws_names := {"chara": "角色", "danmaku": "弹幕", "clip": "关卡剪辑", "chapter": "关卡", "logic": "逻辑", "field": "场地"}
	t9.text = "指引 —— %s" % str(ws_names.get(_ws_current, _ws_current))
	t9.add_theme_font_size_override("font_size", 16)
	box9.add_child(t9)
	var hsc := ScrollContainer.new()
	hsc.custom_minimum_size = Vector2(560, minf(380.0, maxf(size.y - 300.0, 160.0)))
	hsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box9.add_child(hsc)
	var info := Label.new()
	info.text = str(_HELP_WS.get(_ws_current, "（该工作区说明待补）"))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hsc.add_child(info)
	var keys := Label.new()
	keys.text = "常用键：Ctrl+S 保存｜Ctrl+Shift+S 另存｜空格=播放/暂停（剪辑/关卡）｜双击/=本窗"
	keys.add_theme_font_size_override("font_size", 11)
	box9.add_child(keys)
	var cb9 := Button.new()
	cb9.text = "关闭"
	cb9.focus_mode = Control.FOCUS_NONE
	cb9.pressed.connect(func():
		if _help_panel != null and is_instance_valid(_help_panel):
			_help_panel.queue_free()
		_help_panel = null)
	box9.add_child(cb9)
	add_child(_help_panel)
	_help_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_help_panel.reset_size()

func _make_tool_mini(cat: int) -> Control:
	## 【m160】底坞迷你工具窗（原浮窗常驻化——分类+搜索+双击插入）
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	var cap := Label.new()
	cap.text = TOOL_CATS[cat] if cat >= 0 and cat < TOOL_CATS.size() else "?"
	cap.add_theme_font_size_override("font_size", 11)
	v.add_child(cap)
	var lst := ItemList.new()
	lst.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lst.custom_minimum_size = Vector2(170, 90)
	v.add_child(lst)
	var rebuild := func():
		lst.clear()
		for entry in _tool_entries(cat, ""):
			lst.add_item(entry)
	rebuild.call()
	lst.item_selected.connect(func(i: int): _tool_mini_activate(cat, i, lst)) ## 【m161①作者令：单击即分派】
	lst.item_activated.connect(func(i: int):
		if i >= 0 and i < lst.item_count:
			_tool_mini_activate(cat, i, lst))
	return v

func _tool_mini_activate(cat: int, i: int, lst: ItemList) -> void:
	## 【m161①】参数（变量引用/运行时返回变量）点击=复制参数本身进剪贴板；
	## 运算（算数/godot）点击=弹出该运算的输入工具窗口（原浮窗定位）
	var txt := lst.get_item_text(i)
	var pi3 := txt.find(" → ")
	var nm := txt.substr(0, pi3).strip_edges() if pi3 >= 0 else txt.strip_edges()
	if cat <= 1:
		DisplayServer.clipboard_set(nm) ## 只输入参数本身（去描述）
		_set_status("已复制参数：%s（粘贴进表达式框即可）" % nm)
	else:
		_show_tool_popup(false, _expr_insert_target, "") ## 弹运算工具窗
		_set_status("已打开运算工具窗口——定位 %s 组装参数" % nm)

func _tool_entries(cat: int, kw: String) -> Array:
	## 【m158 A4】工具目录条目（真实数据源：VAR_SYSTEMS/RUNTIME_VARS/OP_TOOLS）
	var out: Array = []
	match cat:
		0:
			for nm in VAR_SYSTEMS:
				if kw == "" or str(nm).contains(kw):
					out.append("%s → %s" % [str(nm), str(VAR_SYSTEMS[nm].get("params", ""))])
		1:
			for item in RUNTIME_VARS:
				if kw == "" or str(item["name"]).contains(kw):
					out.append("%s → %s" % [str(item["name"]), str(item["desc"])])
		_:
			for item in OP_TOOLS:
				if str(item["cat"]) != TOOL_CATS[cat]:
					continue
				if kw != "" and not str(item["name"]).contains(kw):
					continue
				var sig := ""
				for p9 in item["params"]:
					sig += ("," if sig != "" else "") + str(p9)
				out.append("%s(%s) → %s" % [str(item["name"]), sig, str(item["desc"])])
	return out

func _expr_insert(txt: String) -> void:
	## 插入到最近焦点表达式框（_expr_insert_target 机制）
	var target: LineEdit = _expr_insert_target
	if target == null or not is_instance_valid(target):
		_set_status("先点击目标表达式输入框，再双击条目插入")
		return
	target.text += txt
	target.emit_signal("text_submitted", target.text)
	_set_status("已插入：%s" % txt)

func _build_dm_dock_right() -> Control:
	## 【m155 A3③】右坞双标签〔色板（含事件颜色 AB 面）｜展示（材质/判定盒+操作条）〕
	var tab := TabContainer.new()
	tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pal := _build_palette_panel()
	pal.name = "色板"
	tab.add_child(pal)
	var pv := VBoxContainer.new()
	pv.name = "展示"
	pv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dm_preview_holder = ScrollContainer.new()
	_dm_preview_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dm_preview_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_child(_dm_preview_holder)
	_dm_preview_wrap = VBoxContainer.new()
	_dm_preview_holder.add_child(_dm_preview_wrap)
	var pvops := HBoxContainer.new()
	pvops.alignment = BoxContainer.ALIGNMENT_END
	pvops.add_theme_constant_override("separation", 4)
	pv.add_child(pvops)
	var fireb := Button.new()
	fireb.text = "▶ 发射"
	fireb.focus_mode = Control.FOCUS_NONE
	fireb.pressed.connect(_pv_fire)
	pvops.add_child(fireb)
	var clipb := Button.new()
	clipb.text = "▶▶ 片段连播"
	clipb.focus_mode = Control.FOCUS_NONE
	clipb.pressed.connect(_pv_clip_play)
	pvops.add_child(clipb)
	var clrb := Button.new()
	clrb.text = "⏹ 清预览"
	clrb.focus_mode = Control.FOCUS_NONE
	clrb.pressed.connect(_pv_clear)
	pvops.add_child(clrb)
	pvops.add_child(_shell_cls_v2.make_label("Z=按住循环发射", true, 10))
	tab.add_child(pv)
	tab.add_child(_build_dm_tool_tab()) ## 【m158 A4】工具标签（变量/运算目录常驻）
	return tab

func _build_dm_dock_bottom() -> Control:
	var brow := HBoxContainer.new()
	brow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	brow.add_theme_constant_override("separation", 10)
	## 【m155 A3⑤】事件列表面板舍弃（素材库"弹幕"类别承担选取——多出的面板可舍弃）
	## 事件新建/重命名/删除等入口→左坞素材库"弹幕"类别（双击跳转）+顶栏
	var evbox := VBoxContainer.new()
	evbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brow.add_child(evbox)
	evbox.add_child(_shell_cls_v2.make_label("事件选取走左坞素材库「弹幕」类别（双击跳转）——此处为参数与运算引入工具", true, 10))
	## 【m160 作者令】变量窗口与运算窗口（原两浮窗常驻化——替换一段字速查）
	var winrow := HBoxContainer.new()
	winrow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	winrow.add_theme_constant_override("separation", 8)
	evbox.add_child(winrow)
	winrow.add_child(_make_tool_mini(0)) ## 变量引用
	winrow.add_child(_make_tool_mini(1)) ## 运行时返回变量
	winrow.add_child(_make_tool_mini(2)) ## 算数方法
	winrow.add_child(_make_tool_mini(3)) ## godot 原生拓展运算
	## 符卡列表
	var spbox := VBoxContainer.new()
	spbox.custom_minimum_size = Vector2(220, 0)
	brow.add_child(spbox)
	spbox.add_child(_shell_cls_v2.make_label("符卡", true, 10))
	var spl := ItemList.new()
	spl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for sp in GameGlobals.editor_spells:
		spl.add_item(str(sp.name) if "name" in sp else str(sp))
	spl.item_activated.connect(func(i: int):
		if i < GameGlobals.editor_spells.size():
			_on_ws_selected("danmaku")
			_ws_pick("spell"))
	spbox.add_child(spl)
	## 表达式速查框（下坞右侧·批复2——真实编译校验）
	var exbox := VBoxContainer.new()
	exbox.custom_minimum_size = Vector2(240, 0)
	brow.add_child(exbox)
	exbox.add_child(_shell_cls_v2.make_label("表达式速查（下坞右侧·批复2）", true, 10))
	var exle := LineEdit.new()
	exle.placeholder_text = "输入表达式回车校验（如 sin(t)*80）"
	exbox.add_child(exle)
	var exl := Label.new()
	exl.text = "（等待输入）"
	exl.add_theme_font_size_override("font_size", 11)
	exbox.add_child(exl)
	exle.text_submitted.connect(func(t3: String): exl.text = _expr_check(t3))
	return brow

func _expr_check(text: String) -> String:
	## 轻校验：Godot Expression 解析——经 DanmakuExpr 同一套文档函数改写（rand()/pi/gettarget(x)…
	## 与弹幕表达式的回退路径同源）；变量表=EXPR_VARS 全表。【m210】此前直接解析原文：
	## rand() 这类引擎认识的写法在校验框里被误报为错
	var ex := Expression.new()
	var err := ex.parse(DanmakuExpr._translate(text.strip_edges().replace("^", "**")), DanmakuEventData.EXPR_VARS)
	if err == OK:
		return "✓ 语法成立（t=帧时刻；rand()=(0,1] 的随机数，每次求值现取）"
	return "✗ " + str(ex.get_error_text())

func _pv_stage() -> Variant:
	if _preview_window != null and is_instance_valid(_preview_window) and _preview_window.get_child_count() > 0:
		return _preview_window.get_child(0)
	return null

func _pv_fire() -> void:
	var st: Variant = _pv_stage()
	if st == null:
		_open_preview_window()
		st = _pv_stage()
	if st != null and st.has_method("fire_once"):
		st.fire_once()
		_set_status("已发射 %s（预览浮窗·Z 按住循环）" % events[selected_idx].event_name if selected_idx >= 0 and selected_idx < events.size() else "已发射（预览浮窗）")

func _pv_clip_play() -> void:
	var st: Variant = _pv_stage()
	if st == null:
		_open_preview_window()
		st = _pv_stage()
	if st == null:
		return
	## 播放头所在片段优先（剪辑联动）；无则首个工作集片段
	var cd: Variant = null
	if _tl_canvas != null:
		for ch in _ch_rows:
			for seg in str(ch.get("entrance_clips", "")).split(";", false):
				var at := seg.find("@")
				var nm := seg.substr(0, at) if at >= 0 else seg
				var tk := seg.substr(at + 1).to_int() if at >= 0 else 0
				if _tl_canvas.playhead_frame >= tk and _tl_canvas.playhead_frame < tk + int(_clip_lengths_map().get(nm, 100)):
					for c in GameGlobals.editor_clips:
						if str(c.clip_name) == nm:
							cd = c
					break
			if cd != null:
				break
	if cd == null and not GameGlobals.editor_clips.is_empty():
		cd = GameGlobals.editor_clips[0]
	if cd == null:
		_set_status("片段连播：工作集无片段")
		return
	st.set_clip(cd)
	st._play_clip(cd) ## 【m154】片段连播（内部逐 tick 发射链）
	_set_status("片段连播：%s（预览浮窗）" % cd.clip_name)

func _pv_clear() -> void:
	var st: Variant = _pv_stage()
	if st != null and selected_idx >= 0 and selected_idx < events.size():
		st.set_event(events[selected_idx])
		_set_status("预览已清屏")

## —— 素材栏（媒体库式：官方库 + 导入材质）——
func _refresh_assets() -> void:
	_assets.clear()
	var names: Array[String] = []
	## 【m129 B3 收口④】素材列举走 ContentFS（外置+mods+内置合并——玩家
	## 新加素材进列表——豆包改造点③）
	for f in ContentFS.list_dir("gameAssetBase/shooting/danmaku16pxs"):
		if f.ends_with(".png") or f.ends_with(".PNG"):
			names.append(f.get_basename())
	for k in GameGlobals.editor_textures:
		if not names.has(k):
			names.append(k)
	names.sort()
	for n in names:
		_assets.add_item(n)

func _on_asset_selected(i: int) -> void:
	## 【m138 空态反馈】素材库不再默默空白（【m172】标题只在纹理态刷新——他类目不被覆盖）
	if _asset_cap != null and _asset_mode == "纹理":
		_asset_cap.text = "材质（纹理）— %d 项%s" % [_assets.item_count, "（空——内容库缺或未导入）" if _assets.item_count == 0 else ""]
	_refresh_asset_users()

func _asset_apply_used_marks() -> void:
	## 【m155 A6】已引用素材标记（作者令斜体——ItemList 无斜体 API，近似=「 ✱」
	## 暗金前色+tooltip；纹理=事件材质/判定盒引用｜弹幕=片段/角色槽引用｜片段=章节出场/角色槽引用）
	if _assets == null:
		return
	var used_tex := {}
	var used_dm := {}
	var used_clip := {}
	for ev in events:
		used_tex[str(ev.texture)] = true ## 【对象 get 单参坑——属性直取】
		used_tex[str(ev.hitbox_name)] = true
		used_dm[str(ev.event_name)] = true
	for c in GameGlobals.editor_clips:
		for tk in c.ticks:
			for nm in c.ticks[tk]:
				used_dm[str(nm)] = true
		used_clip[str(c.clip_name)] = true
	for ch in _ch_rows:
		for seg in str(ch.get("entrance_clips", "")).split(";", false):
			used_clip[str(seg).split("@")[0].strip_edges()] = true
	for d in CharaDB.load_all():
		for sl in ["main_evs", "sub_evs", "rest_evs", "skill_evs", "spell_evs"]:
			for nm in String(d.get(sl, "")).split(";", false):
				used_clip[nm.strip_edges()] = true ## 角色槽挂片段
	var gold := Color("c8a032")
	for i in _assets.item_count:
		var txt := _assets.get_item_text(i)
		var used := false
		if _asset_mode == "纹理":
			used = used_tex.has(txt)
		elif _asset_mode == "弹幕":
			## 【m156 A6 修】弹幕类别 metadata=事件 idx（非名字）——旧判定键不匹配=永不奏效
			var mi := int(_assets.get_item_metadata(i)) if str(_assets.get_item_metadata(i)).is_valid_int() else -1
			if mi >= 0 and mi < events.size():
				used = used_dm.has(str(events[mi].event_name))
		elif _asset_mode == "片段":
			used = used_clip.has(str(_assets.get_item_metadata(i)))
		if used:
			if not txt.ends_with(" ✱"):
				_assets.set_item_text(i, txt + " ✱")
			_assets.set_item_custom_fg_color(i, gold)
			_assets.set_item_tooltip(i, "已被引用（✱）")

func _asset_payload(idx: int) -> Dictionary:
	## 【m151 #6】素材拖出数据（kind+name——落点按 kind 分派）
	if _assets == null or idx < 0 or idx >= _assets.item_count:
		return {}
	var txt := _assets.get_item_text(idx)
	match _asset_mode:
		"纹理":
			return {"kind": "tex", "name": txt}
		"弹幕":
			if idx < events.size():
				return {"kind": "dm", "name": events[idx].event_name}
		"片段":
			var nm := str(_assets.get_item_metadata(idx))
			if nm in ["", "null", "<null>"]:
				var fb := _assets.get_item_text(idx) ## 兜底：从条目文本解析（"▸ 名（ntick）"）
				var fb2 := fb.trim_prefix("▸ ").trim_prefix("▹ ")
				var pp := fb2.find("（")
				nm = fb2.substr(0, pp).strip_edges() if pp >= 0 else fb2
			if nm != "" and nm != "null":
				## 【m168】.thx 池条目（📥 前缀）=拖出 thx 代码态文件（落点=并入工作集）
				if _assets.get_item_text(idx).begins_with("📥") and _thx_pool.has(nm):
					return {"kind": "thx", "path": str(_thx_pool[nm])}
				return {"kind": "clip", "name": nm}
		"符卡":
			return {"kind": "spell", "name": txt}
		"角色":
			var cn := str(_assets.get_item_metadata(idx))
			if cn != "":
				return {"kind": "chara", "name": cn.split("  ")[0]}
		"角色运动":
			## 【m172】角色运动事件拖出（m190 分离定稿：payload=纯 motion 事件——
			## 落位置页运动轨=参考轨挂段；落剪辑时间轴角色行=moves phy 编排条目）
			var mp := str(_assets.get_item_metadata(idx))
			if mp != "" and mp != "null" and not mp.begins_with("track:"):
				return {"kind": "motion", "name": str(mp).get_file().get_basename()}
	return {}

func _on_asset_double(i: int) -> void:
	## 双击=详情浮窗（尺寸/规格）+ 引用反查刷新（批复#6）
	## 【m138 空态反馈】素材库不再默默空白（【m172】标题只在纹理态刷新）
	if _asset_cap != null and _asset_mode == "纹理":
		_asset_cap.text = "材质（纹理）— %d 项%s" % [_assets.item_count, "（空——内容库缺或未导入）" if _assets.item_count == 0 else ""]
	_refresh_asset_users()
	var tex := DanmakuTex.resolve(_assets.get_item_text(i))
	var sz := tex.get_size() if tex != null else Vector2.ZERO
	var users := _asset_users.item_count
	_set_status("材质 %s：%d×%d（粒子=2的次方、方向朝右；激光=单像素线）｜被 %d 处引用" % [
		_assets.get_item_text(i), sz.x, sz.y, users])

## 引用反查（m169 作者令升级：任一类别素材被引用→左坞底部显示引用者。
## 约束=超 5 条折叠+最多半个左坞高+滚轮查看（ItemList 内建滚动）——防遮挡素材查找）
func _refresh_asset_users() -> void:
	if _asset_users == null:
		return
	_asset_users.clear()
	var sel := _assets.get_selected_items()
	if sel.is_empty():
		return
	var txt := _assets.get_item_text(sel[0])
	var nm := str(_assets.get_item_metadata(sel[0]))
	if nm in ["", "null", "<null>"] or nm.begins_with("res:"):
		nm = txt.trim_prefix("▸ ").trim_prefix("▹ ").trim_prefix("📥 ")
	var pp := nm.find("（")
	if pp >= 0:
		nm = nm.substr(0, pp).strip_edges()
	var lines := _asset_ref_lines(_asset_mode, nm)
	if lines.size() > 5:
		for i in 5:
			_asset_users.add_item(str(lines[i]))
		_asset_users.add_item("…共 %d 处（超 5 折叠·全量见 设置→引用反查窗）" % lines.size())
	elif not lines.is_empty():
		for l in lines:
			_asset_users.add_item(str(l))
	else:
		_asset_users.add_item("（无引用）")
	var ph := 0.0
	if _asset_users.get_parent() is Control:
		ph = (_asset_users.get_parent() as Control).size.y
	_asset_users.custom_minimum_size = Vector2(0,
		clampf(minf(float(_asset_users.item_count) * 18.0 + 8.0, ph * 0.5), 64.0, 400.0)) ## 半坞限高+滚轮

func _asset_ref_lines(mode: String, nm: String) -> Array:
	## 各类别素材→引用者行集（纹理=事件材质/判定盒｜弹幕=片段 tick 引用｜
	## 片段=章节出场序列/角色搭载/角色槽｜符卡=角色符卡槽｜角色=章节出场/搭载｜
	## 运动=暂无消费点（运行面待接——响亮提示不静默））
	var out: Array = []
	var low := nm.to_lower()
	match mode:
		"纹理":
			var all: Array = []
			all.append_array(events)
			for pool in [GameGlobals.mod_events, GameGlobals.official_events]:
				for e in pool.values():
					all.append(e)
			var seen := {}
			for e in all:
				var ev: DanmakuEventData = e
				if str(ev.texture).to_lower() == low or str(ev.hitbox_name).to_lower() == low:
					var line := "事件 %s（%s）" % [ev.event_name, "判定盒" if str(ev.hitbox_name).to_lower() == low and str(ev.texture).to_lower() != low else "材质"]
					if not seen.has(line):
						seen[line] = true
						out.append(line)
		"弹幕":
			for c in GameGlobals.editor_clips:
				for tk in c.ticks:
					for n2 in c.ticks[tk]:
						if str(n2).strip_edges() == nm:
							out.append("片段 %s（tick %s）" % [c.clip_name, str(tk)])
			for k in THXKit.clips:
				var kc: ClipData = THXKit.clips[k]
				for tk2 in kc.ticks:
					for n3 in kc.ticks[tk2]:
						if str(n3).strip_edges() == nm:
							out.append("片段 %s（内核·tick %s）" % [str(k), str(tk2)])
		"片段":
			for ch in _ch_rows:
				for seg in str(ch.get("entrance_clips", "")).split(";", false):
					if seg.split("@")[0].strip_edges() == nm:
						out.append("章节 %s（出场@%s）" % [str(ch.get("id", "?")), seg.split("@")[1] if "@" in seg else "0"])
				for cc in ChapterData.parse_chara_clips(str(ch.get("chara_clips", ""))):
					if str(cc["clip"]) == nm:
						out.append("章节 %s（%s 搭载@%d）" % [str(ch.get("id", "?")), str(cc["chara"]), int(cc["tick"])])
			for d in CharaDB.load_all():
				for sl in ["main_evs", "sub_evs", "rest_evs", "skill_evs", "spell_evs"]:
					for n4 in String(d.get(sl, "")).split(";", false):
						if n4.strip_edges() == nm:
							out.append("角色 %s（%s 槽）" % [str(d.get("Name", "?")), sl])
		"符卡":
			for d2 in CharaDB.load_all():
				for sl2 in ["skill_evs", "spell_s_evs", "spell_evs"]:
					if str(d2.get(sl2, "")).strip_edges() == nm:
						out.append("角色 %s（%s 槽）" % [str(d2.get("Name", "?")), sl2])
		"角色":
			for ch2 in _ch_rows:
				for seg2 in str(ch2.get("chars", "")).split(";", false):
					if seg2.split(":")[0].strip_edges() == nm:
						out.append("章节 %s（出场条目）" % str(ch2.get("id", "?")))
				for cc2 in ChapterData.parse_chara_clips(str(ch2.get("chara_clips", ""))):
					if str(cc2["chara"]) == nm:
						out.append("章节 %s（搭载 %s@%d）" % [str(ch2.get("id", "?")), str(cc2["clip"]), int(cc2["tick"])])
		"角色运动":
			out.append("（运动 thx 暂无消费点——角色运行面待接）")
	return out

## 独立窗口模式检测（标题画面唤出时编辑器挂在 Window 下）
func _in_window_mode() -> bool:
	return get_parent() is Window

## 【m200 作者裁定】窗口偏好（默认均关=1152×648 默认窗）：启动最大化 / 记住上次窗口
## ——本机偏好，存 user://thx_gamekit/editor_prefs.json（不随工程与导出走）。
## 仅独立进程主窗口（parent=根 Window）套用；宿主内窗口子窗不套用。
## static var（非 const）=路径可重定向：探针在 Godot 写不了 user:// 的测试环境里指到工程内验证
static var editor_prefs_path := "user://thx_gamekit/editor_prefs.json"

func _load_editor_prefs() -> Dictionary:
	if not FileAccess.file_exists(editor_prefs_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(editor_prefs_path))
	return parsed if parsed is Dictionary else {}

func _set_editor_pref(key: String, val: Variant) -> void:
	var prefs := _load_editor_prefs()
	prefs[key] = val
	DirAccess.make_dir_recursive_absolute(editor_prefs_path.get_base_dir()) ## 首次运行 user://thx_gamekit 不存在
	var f := FileAccess.open(editor_prefs_path, FileAccess.WRITE)
	if f == null:
		push_warning("[editor_prefs] 写入失败：%s" % key)
		return
	f.store_string(JSON.stringify(prefs, "  "))
	f.close()

## 启动套用：记住上次（有存档）优先→否则按「启动最大化」；存档窗口须落在某块屏幕内
func _apply_window_prefs() -> void:
	if not _in_window_mode() or get_window() == null:
		return
	var w := get_window()
	if w != get_tree().root:
		return ## 仅独立进程主窗口
	var prefs := _load_editor_prefs()
	var has_size: bool = prefs.get("win_size") is Array and (prefs["win_size"] as Array).size() >= 2
	if bool(prefs.get("win_remember", false)) and has_size:
		if bool(prefs.get("win_max", false)):
			w.mode = Window.MODE_MAXIMIZED
		else:
			var a: Array = prefs["win_size"]
			var sz := Vector2i(maxi(int(a[0]), w.min_size.x), maxi(int(a[1]), w.min_size.y))
			if prefs.get("win_pos") is Array and (prefs["win_pos"] as Array).size() >= 2:
				var b: Array = prefs["win_pos"]
				var pos := Vector2i(int(b[0]), int(b[1]))
				for i in DisplayServer.get_screen_count():
					if DisplayServer.screen_get_usable_rect(i).intersects(Rect2i(pos, sz)):
						w.position = pos ## 屏幕外（拔了副屏等）=不套位置，留引擎默认
						break
			w.size = sz
	elif bool(prefs.get("win_start_max", false)):
		w.mode = Window.MODE_MAXIMIZED

var _win_prefs_gen := 0 ## 防抖代次（旧协程醒来即作废）

func _win_prefs_schedule_save() -> void:
	if not bool(_load_editor_prefs().get("win_remember", false)):
		return
	_win_prefs_gen += 1
	var gen := _win_prefs_gen
	await get_tree().create_timer(0.4).timeout
	if gen != _win_prefs_gen or not is_inside_tree():
		return
	_win_prefs_save_now()

func _win_prefs_save_now() -> void:
	if not _in_window_mode() or get_window() == null or get_window() != get_tree().root:
		return
	var prefs := _load_editor_prefs()
	if not bool(prefs.get("win_remember", false)):
		return
	var w := get_window()
	prefs["win_max"] = w.mode == Window.MODE_MAXIMIZED
	if not bool(prefs["win_max"]):
		prefs["win_size"] = [w.size.x, w.size.y]
		prefs["win_pos"] = [w.position.x, w.position.y]
	DirAccess.make_dir_recursive_absolute(editor_prefs_path.get_base_dir())
	var f := FileAccess.open(editor_prefs_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(prefs, "  "))
		f.close()

## 顶栏菜单
func _build_menubar() -> MenuBar:
	var mb := MenuBar.new()
	var file_menu := PopupMenu.new()
	file_menu.name = "文件"
	var items: Array
	## 【0.0.9·三格式存档（作者 20261111）】.thxp=工程（全量可编辑）/ .thx=成品
	## （mod：事件+材质）/ .thxe=游戏发布包（事件+时间轴+材质+角色杂兵表）
	var open_filter := "*.thxp ; THX工程,*.thx ; THX成品,*.thxe ; THX发布包"
	if _in_window_mode():
		## 窗口模式（独立进程=本进程主场景）：退出=关窗=get_tree().quit（标题进程仍在）
		## 【m69 作者裁定】部署态=thxp 存档语义是「另存」——按钮名随之
		var save_label := "另存项目(.thxp)" if _is_project_env() else "保存(.thxp 工程)"
		items = ["新建", "工程资源库", "打开(.thxp/.thx/.thxe)", "导入材质", save_label, "另存为(.thxp)", "导出拓展(.thx)", "导出发布包(.thxe)", "导出事件集(.thx 代码态)", "关闭编辑器窗口"]
	else:
		## 嵌入宿主进程（遗留路径）：退出=回宿主标题
		var save_label2 := "另存项目(.thxp)" if _is_project_env() else "保存(.thxp 工程)"
		items = ["新建", "工程资源库", "打开(.thxp/.thx/.thxe)", "导入材质", save_label2, "另存为(.thxp)", "导出拓展(.thx)", "导出发布包(.thxe)", "导出事件集(.thx 代码态)", "返回游戏标题"]
	if _is_project_env():
		## 【m129c 两键拆分（作者裁定）】保存官方数据=保存项目原位（写基线/
		## 发布环境写 content/）；导出官方数据(.thxe)=打包成游戏数据文件——
		## 整目录树解压在游戏导出 exe 同级被直接读取（引用态+压缩包态都可用）
		items.append("保存官方数据")
		items.append("导出官方数据(.thxe 到游戏同级)")
	else:
		## 【m166 模板模式（作者定稿）】直接环境官方数据=模板——保存=工程快照
		## my_templates.thxp；导出=项目名_templates.thxe（单文件·role=template）
		items.append("保存模板数据(my_templates.thxp)")
		items.append("导出模板(.thxe)")
	for i in items.size():
		file_menu.add_item(items[i], i)
	file_menu.id_pressed.connect(func(id): _on_menu_file(items[id]))
	mb.add_child(file_menu)
	## 【0.0.9·③ 特殊判定盒开关（作者：Kit 编辑面板内容）】设置菜单
	var settings_menu := PopupMenu.new()
	settings_menu.name = "设置"
	settings_menu.add_item("特殊判定盒（黑白位图判定）", 1)
	settings_menu.add_item("旋转-运动中心偏移显示", 2)
	settings_menu.add_item("导入标题背景（PNG）", 3)
	settings_menu.add_item("导入关卡背景（PNG）", 4)
	settings_menu.add_item("🖌 绘制判定盒（放大画布·左键画/右键擦）", 5)
	settings_menu.add_item("🔍 .thx 文件头查看 / 引用者反查", 6)
	mb.add_child(settings_menu)
	## 【m134→m135 作者终裁：场景/设置/探针=“项目”菜单→“项目设置…”项弹出的
	## **配置子窗口**三子分区（不再切换主编辑面——编辑器恒为主面）】
	var proj_menu := PopupMenu.new()
	proj_menu.name = "项目"
	proj_menu.add_item("项目设置…", 0)
	proj_menu.id_pressed.connect(_open_project_settings)
	mb.add_child(proj_menu)
	## 【m169 作者令】工具菜单：从系统自带模板添加一套示例章节-片段-事件——
	## 长期验证设施（每轮可随修改更新生成样式·给别的用户测稳定+方便新建）
	var tools_menu := PopupMenu.new()
	tools_menu.name = "工具"
	tools_menu.add_item("从系统自带模板添加一套示例章节-片段-事件", 0)
	tools_menu.id_pressed.connect(func(id: int):
		if id == 0:
			_gen_sample_set())
	mb.add_child(tools_menu)
	settings_menu.id_pressed.connect(func(id):
		if id == 1:
			Bullet.special_hitbox_enabled = not Bullet.special_hitbox_enabled
			_set_status("特殊判定盒：%s（仅带 hitbox 列黑白图的弹幕生效）" % ("开" if Bullet.special_hitbox_enabled else "关"))
		elif id == 2:
			_show_spin_overlay = not _show_spin_overlay
			_set_status("旋转-运动中心覆盖显示：%s" % ("开" if _show_spin_overlay else "关"))
		elif id == 3 or id == 4:
			## 【m114 作者】导入标题背景（3）/关卡背景（4）——系统资源浏览器选图
			var kind := "title" if id == 3 else "stage"
			var kind_name := "标题背景" if id == 3 else "关卡背景"
			var fd := FileDialog.new()
			fd.title = "导入%s（PNG）" % kind_name
			fd.access = FileDialog.ACCESS_FILESYSTEM
			fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			fd.use_native_dialog = true
			fd.filters = ["*.png ; PNG 图片", "*.jpg ; JPG 图片"]
			fd.file_selected.connect(func(fp: String):
				var err: String = THXKit.ui_import_bg(kind, fp)
				_set_status(("%s 已导入（应用随下次启动）" % kind_name) if err == "" else ("%s 导入失败：" % kind_name) + err)
				fd.queue_free())
			fd.canceled.connect(func(): fd.queue_free())
			_dialog_reparent(fd)
			fd.popup_centered(Vector2i(560, 420))
		elif id == 5:
			_open_hitbox_painter() ## 【m167 判定盒放大绘制子窗】
		elif id == 6:
			_open_ref_lookup()) ## 【m168 .thx 文件头查看+引用者反查合一工具窗——lambda+connect 尾挂闭合】
	var edit_menu := PopupMenu.new()
	edit_menu.name = "编辑"
	var edit_items := ["撤销", "重做", "项目信息", "查找"]
	for i in edit_items.size():
		edit_menu.add_item(edit_items[i], i)
	edit_menu.id_pressed.connect(_on_menu_edit.bind(edit_items))
	mb.add_child(edit_menu)
	var help_menu := PopupMenu.new()
	help_menu.name = "帮助"
	help_menu.add_item("游戏信息", 0)
	help_menu.add_item("Godot文档", 1)
	help_menu.id_pressed.connect(func(id):
		if id == 0:
			_set_status("THX075 东方无欲拾食纪 ~Starve Universia~ 弹幕编辑器 第①期")
		else:
			OS.shell_open("https://docs.godotengine.org/zh-cn/4.5/tutorials/scripting/evaluating_expressions.html"))
	mb.add_child(help_menu)
	return mb

## 编辑菜单回调（lambda内match的解析器歧义 → 命名函数）
func _on_menu_edit(_id: int, items: Array) -> void:
	match items[_id]:
		"撤销":
			_undo()
		"重做":
			_redo()
		"项目信息":
			_set_status("事件数 %d｜材质 %d" % [events.size(), GameGlobals.editor_textures.size()])
		"查找":
			_open_find()

## 工程环境检测（【m165→m166 作者裁定简化版】只查项目名，兜底撤除——作者令：
## 是 THXGameKit=直接环境（模板模式·false）；否=部署环境（项目模式·true）。
## ProjectSettings API 只读内存零 m125 风险；FileAccess 手解析 project.godot 禁用）
func _is_project_env() -> bool:
	return str(ProjectSettings.get_setting("application/config/name", "")).to_lower() != "thxgamekit"

func _template_project_name() -> String:
	return str(ProjectSettings.get_setting("application/config/name", "THXGameKit"))

## 模板数据保存（直接环境官方数据=模板——作者实现案第二节）：
## 保存=my_templates.thxp（全量工作集工程快照）
func _save_template_data() -> void:
	_collect_form()
	_save_package(String(THXKit.PROJECTS_DIR).path_join("my_templates.thxp"), "thxp")
	_set_status("已保存模板数据：my_templates.thxp（直接环境=模板模式——打开后另存即成常规工程）")

## 模板包导出：项目名_templates.thxe（单文件全量·role=template——不走模块归属分流）
func _export_template_thxe(out_path: String = "") -> void:
	_collect_form()
	_draft_stash()
	var payload: Dictionary = _assemble_package_payload("thxe")
	payload["manifest.json"] = JSON.stringify({"format": 2, "role": "template",
		"plugins": THXKit.scenario_cfg.get("plugin_enabled", {}),
		"module_owner": THXKit.scenario_cfg.get("module_owner", _MODULE_OWNER_DEFAULTS)}, "\t").to_utf8_buffer()
	var out: String = out_path if out_path != "" else String(THXKit.PROJECTS_DIR).path_join(_template_project_name() + "_templates.thxe")
	if _write_signed_zip(out, "thxe", payload):
		_set_status("已导出模板包（%d 项·role=template）：%s" % [payload.size() - 1, out])
	else:
		_set_status("模板包导出失败：%s" % out)

## =============================================================
## 【m167 .thx 代码态（作者批复 20261204/05：非压缩子文件——原文保存+
## 自描述类型头防"剪辑/片段混淆"；自包含引用链；并入防重名自动 _1 后缀）】
## 格式：首行 "THX1" + JSON 信封 {fmt, role, name, payload}——
##   role=clips    弹幕片段（payload.clips_csv=[行], events_csv={tag:csv 全文}）
##   role=timeline 剪辑/时间轴（payload.timelines_gd=[to_gd() 全文]）
##   role=events   独立事件集（payload.events_csv={tag:csv 全文}）
## =============================================================
const THX1_EVENT_REF_FIELDS := ["explode", "release"] ## 引用链采集字段（逗号分隔事件名列表——_fire_event_list 同源）

func _ev_collect_refs(ev0: DanmakuEventData, out_set: Dictionary) -> void:
	for f in THX1_EVENT_REF_FIELDS:
		var v := str(ev0.get(f)).strip_edges()
		if v == "" or v in ["（空）", "<null>", "null"]:
			continue
		for seg in v.split(",", false):
			var s := seg.strip_edges()
			if s != "":
				out_set[s] = true

func _thx_bfs_events(seed_names: Array) -> Dictionary:
	## 引用链闭合 BFS：返回 {事件名: DanmakuEventData}（缺失事件响亮拒绝由调用方报）
	## 解析序=官方池→内核池→当前工作集（af 探针/未保存事件并入导出）
	var collected := {}
	var queue: Array = []
	for n0 in seed_names:
		var nm := str(n0).strip_edges()
		if nm != "" and not collected.has(nm):
			collected[nm] = null ## 占位（含未命中）
			queue.append(nm)
	while not queue.is_empty():
		var nm2: String = queue.pop_front()
		var e0: DanmakuEventData = GameGlobals.get_event(nm2)
		if e0 == null:
			e0 = THXKit.get_event(nm2)
		if e0 == null:
			for e9 in events:
				if str(e9.event_name) == nm2:
					e0 = e9
					break
		if e0 == null:
			continue ## 缺失由调用方检查 collected[nm]==null 判
		collected[nm2] = e0
		var refs := {}
		_ev_collect_refs(e0, refs)
		for r in refs:
			if not collected.has(str(r)):
				collected[str(r)] = null
				queue.append(str(r))
	return collected

func _thx_events_csv(collected: Dictionary) -> Dictionary:
	## 按五分表分组 build_csv（role 载荷复用既有 parse 序）
	var by_tag: Dictionary = {}
	for nm in collected:
		var e1: Variant = collected[nm]
		if e1 is DanmakuEventData:
			var tg := str((e1 as DanmakuEventData).tag)
			if not by_tag.has(tg):
				by_tag[tg] = []
			(by_tag[tg] as Array).append(e1)
	var out := {}
	for tg2 in by_tag:
		var typed: Array[DanmakuEventData] = []
		for e2 in by_tag[tg2]:
			typed.append(e2)
		out[tg2] = DanmakuEventData.build_csv(typed)
	return out

func _export_thx_code(path: String, role: String, main_name: String, clip: ClipData = null, seed_events: Array = []) -> void:
	_collect_form()
	var payload := {}
	var missing: Array = []
	if role == "clips":
		## 自包含：片段 ticks 引用事件 BFS 一并入包（作者批复：默认自包含）
		var seed: Array = seed_events.duplicate()
		if clip != null:
			for ent in clip.flat_entries():
				var en := str(ent["name"]).strip_edges()
				if en != "" and not seed.has(en):
					seed.append(en)
		var got := _thx_bfs_events(seed)
		for k in got:
			if got[k] == null:
				missing.append(str(k))
		payload["clips_csv"] = [clip.to_csv_row()] if clip != null else []
		payload["events_csv"] = _thx_events_csv(got)
	elif role == "events":
		var got2 := _thx_bfs_events(seed_events)
		for k2 in got2:
			if got2[k2] == null:
				missing.append(str(k2))
		payload["events_csv"] = _thx_events_csv(got2)
	elif role == "motion":
		## 【m170 角色运动文件（新二"角色剪辑"定稿）】payload=MotionData 字段
		if _motion_export == null:
			_set_status("导出取消：无运动数据（角色运动轨编辑器随轨道树批）")
			return
		payload["motion"] = _motion_export.to_payload()
	elif role == "timeline":
		var tl_found: TimelineData = null
		for tl0 in GameGlobals.editor_timelines:
			if str(tl0.tl_name) == main_name:
				tl_found = tl0
				break
		if tl_found == null:
			_set_status("导出取消：剪辑 %s 不在工作集" % main_name)
			return
		payload["timelines_gd"] = [tl_found.to_gd()]
	else:
		_set_status("导出取消：未知 .thx 类型 %s（clips/timeline/events）" % role)
		return
	if not missing.is_empty():
		_set_status("❌ 引用链不闭合——缺失事件：%s（请先补齐或改用官方库事件）" % ", ".join(PackedStringArray(missing)))
		return
	var doc := {"fmt": "THX1", "role": role, "name": main_name, "payload": payload}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_set_status(".thx 写盘失败：%s" % path)
		return
	f.store_string("THX1\n" + JSON.stringify(doc, "\t"))
	f.close()
	## 【m168 作者建议】导出后自动打开资源管理器（方便覆盖保存/另存）
	OS.shell_open(ProjectSettings.globalize_path(path.get_base_dir()))
	_set_status("已导出 .thx（代码态·%s·%s·自包含引用链）：%s" % [role, main_name, path])

## .thx 固定导出/交换目录（作者令：所有 thx 保存在固定位置）
const THX_EXPORT_DIR := "thx_export"

var _thx_pool: Dictionary = {} ## 【m168】素材库 .thx 池条目（显示名→绝对路径）
var _motion_export = null ## 【m170】运动导出暂存（MotionData·load 式——类缓存免疫）

func _thx_export_dir() -> String:
	var d: String = String(THXKit.PROJECTS_DIR).path_join(THX_EXPORT_DIR)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
	return d

## 【m168 作者令】批量转换：工作集全部片段→独立 .thx 代码态（自包含）落 dir
## 返回写出数（探针/批量转换两用——THX75 官方片段与 GameKit 模板同法转换）
func _convert_clips_to_thx(dir: String) -> int:
	var n := 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	for c7 in GameGlobals.editor_clips:
		var p: String = ProjectSettings.globalize_path(dir).path_join("%s.thx" % str(c7.clip_name))
		_export_thx_code(p, "clips", str(c7.clip_name), c7, [])
		n += 1
	return n

func _unique_merge_name(base: String, taken: Dictionary) -> String:
	## 【作者批复③】并入防重名：撞名自动 _1、_2…（作者原话"_1 _0 等后缀"）
	if not taken.has(base):
		return base
	var i := 1
	while taken.has("%s_%d" % [base, i]):
		i += 1
	return "%s_%d" % [base, i]

func _import_thx_code(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	if not text.begins_with("THX1"):
		_set_status("不是 THX1 代码态 .thx：%s" % path)
		return
	var body := text.substr(5).strip_edges()
	var doc: Variant = JSON.parse_string(body)
	if not (doc is Dictionary) or str((doc as Dictionary).get("fmt", "")) != "THX1":
		_set_status(".thx 头解析失败：%s" % path)
		return
	var d: Dictionary = doc
	var role := str(d.get("role", ""))
	var pl: Dictionary = d.get("payload", {}) as Dictionary
	var renamed := 0
	var n_clips := 0
	var n_evs := 0
	var n_tls := 0
	var ev_rename: Dictionary = {} ## 事件重命名映射（片段/剪辑 ticks 引用同步重写——防断链）
	## ① 事件并入（防重名 _1 后缀+映射记录）
	var ev_csv: Dictionary = pl.get("events_csv", {}) as Dictionary
	var taken_ev := {}
	for e0 in events:
		taken_ev[str(e0.event_name)] = true
	for tg in ev_csv:
		var rows: Array = DanmakuEventData.parse_csv_text(str(ev_csv[tg])) ## build_csv 输出自带表头
		for row0 in rows:
			var e1: DanmakuEventData = row0
			var old_nm := str(e1.event_name)
			var new_nm := _unique_merge_name(old_nm, taken_ev)
			if new_nm != old_nm:
				ev_rename[old_nm] = new_nm
				renamed += 1
			e1.event_name = new_nm
			taken_ev[new_nm] = true
			events.append(e1)
			n_evs += 1
	## ② 片段并入（ticks 引用按映射重写）
	var clip_rows: Array = pl.get("clips_csv", []) as Array
	var taken_cl := {}
	for c0 in GameGlobals.editor_clips:
		taken_cl[str(c0.clip_name)] = true
	for row1 in clip_rows:
		var cd: ClipData = ClipData.parse_csv("clip_name,length,ticks,group,end_tick,dialogic\n" + str(row1))[0]
		var old_cl := str(cd.clip_name)
		var new_cl := _unique_merge_name(old_cl, taken_cl)
		if new_cl != old_cl:
			renamed += 1
		cd.clip_name = new_cl
		## ticks 引用重写（事件改名→防断链）
		for k in cd.ticks.keys():
			var arr: Array = cd.ticks[k]
			for i in arr.size():
				if ev_rename.has(str(arr[i])):
					arr[i] = ev_rename[str(arr[i])]
		taken_cl[new_cl] = true
		GameGlobals.editor_clips.append(cd)
		THXKit.clips[new_cl] = cd
		n_clips += 1
	## ③ 剪辑（时间轴）并入
	var tl_gd: Array = pl.get("timelines_gd", []) as Array
	var taken_tl := {}
	for t0 in GameGlobals.editor_timelines:
		taken_tl[str(t0.tl_name)] = true
	for g in tl_gd:
		var tl: TimelineData = TimelineData.parse_gd(str(g))
		var old_tl := str(tl.tl_name)
		var new_tl := _unique_merge_name(old_tl, taken_tl)
		if new_tl != old_tl:
			renamed += 1
		tl.tl_name = new_tl
		taken_tl[new_tl] = true
		GameGlobals.editor_timelines.append(tl)
		n_tls += 1
	## 【m170】motion 角色=落 chara/motion 池目录（运动文件独立于工作集）
	if pl.has("motion"):
		var md = (load(THXKit.kpath("res://addons/thx_gamekit/core/flow/motion_data.gd")) as GDScript).from_payload(pl.get("motion", {}) as Dictionary) ## 【m170】load 式
		var md_dir: String = ContentFS.content_root().path_join("gameAssetBase/chara/motion")
		DirAccess.make_dir_recursive_absolute(md_dir)
		var md_p := md_dir.path_join("%s.thx" % md.name)
		var mf := FileAccess.open(md_p, FileAccess.WRITE)
		if mf != null:
			mf.store_string(md.to_thx())
			mf.close()
		n_tls += 1
		_set_status("运动文件已落 chara/motion 池：%s" % md_p)
	_set_events(events) ## 工作集统一回挂（分表同步既有机制）
	var rep_tail := "｜防重名改名 %d（引用已同步重写）" % renamed if renamed > 0 else ""
	_set_status("已并入 .thx（%s）：片段 %d｜事件 %d｜剪辑 %d%s" % [role, n_clips, n_evs, n_tls, rep_tail])
	_refresh_list()
	if n_clips > 0:
		_refresh_clip_list()

## 判定盒绘制子窗（作者构思：放大数十倍·左键画/右键擦——弹幕材质不做绘制，
## 用户用专业绘图软件）
func _open_hitbox_painter() -> void:
	var win := Window.new()
	win.title = "判定盒绘制（白=判定区·左键画/右键擦）"
	win.size = Vector2i(560, 520)
	win.close_requested.connect(func(): win.queue_free()) ## 【m168 窗口关闭信号铁则——作者实测不能关根因】
	_dialog_reparent(win)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	win.add_child(v)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	v.add_child(name_row)
	name_row.add_child(_shell_cls_v2.make_label("判定盒名", false, 12))
	var nm := LineEdit.new()
	nm.text = "hitbox_custom"
	nm.custom_minimum_size = Vector2(180, 0)
	nm.tooltip_text = "保存后填入弹幕「判定盒」参数即可引用（hitbox_name 同材质机制）"
	name_row.add_child(nm)
	var painter_cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/hitbox_painter.gd")
	var painter: Control = painter_cls.new()
	painter.setup(32, "hitbox_custom", func(nm_: String, bytes: PackedByteArray, px: int):
		if bytes.is_empty():
			return
		if DanmakuTex.load_from_bytes(nm_, bytes):
			GameGlobals.editor_textures[nm_] = bytes
			_set_status("判定盒 %s 已存材质池（%d×%d）——弹幕「判定盒」参数填 %s 即引用" % [nm_, px, px, nm_])
		else:
			_set_status("判定盒保存失败（PNG 无效）"))
	nm.text_changed.connect(func(t: String): painter.box_name = t)
	v.add_child(painter.build_toolbar())
	v.add_child(painter)
	add_child(win)
	win.popup_centered()
	_set_status("判定盒绘制已开：左键=画白（判定区）右键=擦——保存后弹幕判定盒参数填名引用")

## 【m168 作者令】.thx 文件头查看 + 引用者反查（合一工具窗）
## 上半：扫固定目录/工程目录全部 .thx 的 THX1 头（role/name/载荷摘要——剪辑/片段
## 划分一眼分清）；下半：选资源→反查引用者（事件←片段/事件链；片段←章节；材质←事件）
func _open_ref_lookup() -> void:
	var win := Window.new()
	win.title = "🔍 .thx 头查看 / 引用者反查"
	win.size = Vector2i(620, 640)
	win.close_requested.connect(func(): win.queue_free()) ## 【m168 窗口关闭信号铁则】
	_dialog_reparent(win)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	win.add_child(v)
	## —— 上半：.thx 头扫描 ——
	v.add_child(_shell_cls_v2.make_label("〔.thx 文件头〕扫描固定导出目录/工程目录/内核模板目录", true, 12))
	var hdr_lst := ItemList.new()
	hdr_lst.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hdr_lst.custom_minimum_size = Vector2(0, 150)
	v.add_child(hdr_lst)
	## —— 下半：引用者反查 ——
	v.add_child(_shell_cls_v2.make_label("〔引用者反查〕已引用资源到底给谁用了（作者令）", true, 12))
	var kind_o := OptionButton.new()
	kind_o.add_item("弹幕事件 ← 片段 ticks/事件引用链")
	kind_o.add_item("弹幕片段 ← 章节 entrance_clips")
	kind_o.add_item("材质 ← 事件 texture/判定盒")
	v.add_child(kind_o)
	var res_o := OptionButton.new()
	v.add_child(res_o)
	var out_lst := ItemList.new()
	out_lst.size_flags_vertical = Control.SIZE_EXPAND_FILL
	out_lst.custom_minimum_size = Vector2(0, 150)
	v.add_child(out_lst)
	## 刷新函数：头扫描+资源名填充
	var refresh := func():
		hdr_lst.clear()
		var dirs: Array = [_thx_export_dir(), String(THXKit.PROJECTS_DIR),
			THXKit.kpath("res://addons/thx_gamekit/data/clips_thx"),
			ContentFS.content_root().path_join("gameAssetBase/clips_thx")]
		for d in dirs:
			var da := DirAccess.open(ProjectSettings.globalize_path(d))
			if da == null:
				continue
			da.list_dir_begin()
			var f := da.get_next()
			while f != "":
				if f.to_lower().ends_with(".thx"):
					var txt := FileAccess.get_file_as_string(ProjectSettings.globalize_path(d).path_join(f))
					var summ := "?"
					if txt.begins_with("THX1"):
						var doc: Variant = JSON.parse_string(txt.substr(5).strip_edges())
						if doc is Dictionary:
							var dd: Dictionary = doc
							var pl: Dictionary = dd.get("payload", {}) as Dictionary
							var nc: int = (pl.get("clips_csv", []) as Array).size()
							var ntl: int = (pl.get("timelines_gd", []) as Array).size()
							var nev: int = (pl.get("events_csv", {}) as Dictionary).size()
							summ = "%s｜%s｜片段%d 剪辑%d 事件组%d" % [str(dd.get("role", "?")), str(dd.get("name", "?")), nc, ntl, nev]
					else:
						summ = "非 THX1（旧 zip 态或外部文件）"
					hdr_lst.add_item("%s｜%s" % [f, summ])
				f = da.get_next()
		res_o.clear()
		var ki: int = kind_o.selected
		if ki == 0:
			for e5 in events:
				res_o.add_item(str(e5.event_name))
		elif ki == 1:
			for c5 in GameGlobals.editor_clips:
				res_o.add_item(str(c5.clip_name))
		else:
			for t5 in DanmakuTex.list_names():
				res_o.add_item(str(t5))
	refresh.call()
	kind_o.item_selected.connect(func(_i: int): refresh.call())
	## 反查执行
	var lookup := func():
		out_lst.clear()
		var nm := res_o.get_item_text(res_o.selected) if res_o.selected >= 0 else ""
		if nm == "":
			return
		var ki2: int = kind_o.selected
		if ki2 == 0:
			for c6 in GameGlobals.editor_clips:
				if c6.uses_event(nm):
					out_lst.add_item("片段：%s（tick %s）" % [c6.clip_name, ",".join(PackedStringArray(c6.ticks.keys().map(func(k): str(k))))])
			for e6 in events:
				if str(e6.event_name) == nm:
					continue
				if str(e6.explode).contains(nm) or str(e6.release).contains(nm):
					out_lst.add_item("事件引用链：%s（explode/release）" % e6.event_name)
			if out_lst.item_count == 0:
				out_lst.add_item("（无引用者——自由事件）")
		elif ki2 == 1:
			for ch in _ch_rows:
				var ec := str(ch.get("entrance_clips", ""))
				for seg in ec.split(";", false):
					if seg.strip_edges().begins_with(nm + "@") or seg.strip_edges() == nm:
						out_lst.add_item("章节：%s（%s）@ %s" % [str(ch.get("id")), str(ch.get("name")), seg.strip_edges()])
			if out_lst.item_count == 0:
				out_lst.add_item("（无章节挂载——自由片段）")
		else:
			for e7 in events:
				if str(e7.texture) == nm or str(e7.hitbox_name) == nm:
					out_lst.add_item("事件：%s（%s）" % [e7.event_name, "材质" if str(e7.texture) == nm else "判定盒"])
			if out_lst.item_count == 0:
				out_lst.add_item("（无事件使用——自由材质）")
	var lk_b := Button.new()
	lk_b.text = "🔍 反查引用者"
	lk_b.focus_mode = Control.FOCUS_NONE
	lk_b.pressed.connect(lookup)
	v.add_child(lk_b)
	add_child(win)
	win.popup_centered()
	_set_status("已开 .thx 头查看/引用者反查：上半=各目录 .thx 类型划分；下半=选资源反查引用者")

func _on_menu_file(item: String) -> void:
	_collect_form()
	match item:
		"新建":
			_set_events(DanmakuEventData.parse_csv_text(""))
			events.append(DanmakuEventData.new())
			_refresh_list()
			_select(0)
			_set_status("已新建")
		"工程资源库":
			_open_project_lib() ## 【m159 A9② 作者定稿：本地部署侧 thxp 资源库——打开哪个改哪个】
		"打开(.thxp/.thx/.thxe)":
			_pending_action = "load_thx"
			_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			_file_dialog.filters = PackedStringArray(["*.thxp ; THX工程", "*.thx ; THX成品", "*.thxe ; THX发布包"])
			_file_dialog.current_dir = ProjectSettings.globalize_path(THXKit.PROJECTS_DIR) ## 【appdata 默认】
			_file_dialog.popup_centered(Vector2i(900, 600))
		"导入材质":
			_pending_action = "import_tex"
			_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			_file_dialog.filters = PackedStringArray(["*.png ; PNG图片"])
			_file_dialog.popup_centered(Vector2i(900, 600))
		"保存(.thxp 工程)", "另存项目(.thxp)":
			_save_flow(false) ## 已有工程=覆盖保存零对话框；新工程=系统对话框（Ctrl+S 同）
			## 【m69 作者裁定】部署态（th75 等）下此按钮=「另存项目」——
			## 真正的覆盖保存=「导出为官方数据」（对本地部署项目直接修改）
		"另存为(.thxp)":
			_save_flow(true) ## 恒弹系统对话框（Ctrl+Shift+S 同）
		"导出拓展(.thx)":
			_pending_action = "save_thx"
			_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			_file_dialog.filters = PackedStringArray(["*.thx ; THX拓展包(mod/剧情/额外弹幕)"])
			_file_dialog.current_dir = ProjectSettings.globalize_path(THXKit.PROJECTS_DIR)
			_file_dialog.popup_centered(Vector2i(900, 600))
		"导出发布包(.thxe)":
			_pending_action = "save_thxe"
			_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			_file_dialog.filters = PackedStringArray(["*.thxe ; THX发布包(签名·不可修改)"])
			_file_dialog.current_dir = ProjectSettings.globalize_path(THXKit.PROJECTS_DIR)
			_file_dialog.popup_centered(Vector2i(900, 600))
		"导出事件集(.thx 代码态)":
			## 【m167 .thx 代码态（作者批复）】当前选中事件+BFS 引用链自包含
			if selected_idx < 0 or selected_idx >= events.size():
				_set_status("导出事件集：请先在列表选中一个事件")
				return
			var seed_ev: Array = [str(events[selected_idx].event_name)]
			var sd_thx := FileDialog.new()
			sd_thx.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			sd_thx.filters = PackedStringArray(["*.thx ; THX 子文件（代码态）"])
			sd_thx.current_dir = ProjectSettings.globalize_path(_thx_export_dir()) ## 【m168】固定位置
			sd_thx.file_selected.connect(func(p: String):
				_export_thx_code(p if p.ends_with(".thx") else p + ".thx", "events", str(events[selected_idx].event_name), null, seed_ev))
			add_child(sd_thx)
			sd_thx.popup_centered(Vector2i(900, 600))
		"保存官方数据":
			_on_export_official() ## 【m129c 改名——写基线原位/content/（双环境）】
		"保存模板数据(my_templates.thxp)":
			_save_template_data() ## 【m166 模板模式——作者实现案】
		"导出模板(.thxe)":
			_export_template_thxe() ## 【m166 模板模式——项目名_templates.thxe·role=template】
		"导出官方数据(.thxe 到游戏同级)":
			## 【m129c】thxe 直接落游戏 exe 同级（游戏 exe 启动时 ContentFS
			## 自动发现装载——引用态与压缩包态都可用）
			## 【m129d 全树】成员=ContentFS 相对路径整树（resolve 按相对路径
			## 命中）；对话框默认：发布=exe 同级，开发=项目根
			_pending_action = "save_thxe_tree"
			_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			_file_dialog.filters = PackedStringArray(["*.thxe ; THX游戏数据包（整树）"])
			if OS.has_feature("editor"):
				_file_dialog.current_dir = ContentFS.content_root()
			else:
				_file_dialog.current_dir = OS.get_executable_path().get_base_dir()
			_file_dialog.popup_centered(Vector2i(900, 600))
		"关闭编辑器窗口":
			if _in_window_mode():
				_confirm_exit("close")
			else:
				_set_status("当前不是窗口模式")
		"返回游戏标题":
			_confirm_exit("title")
		"退出游戏":
			_confirm_exit("quit")

## 【0.0.9·③ 材质/判定盒/旋转中心覆盖显示】通用参数页底部预览：
##   材质 128px + 判定盒图半透明红叠加 + 旋转-运动中心橙点
##   （spin_x/spin_y 或 hitbox 编辑变化时实时重绘——绑定在表单构建后）
## 【错位修复 20261112（作者）】预览改为表单下方**专属行列段落**（角色预览
##   同款：左材质卡+右覆盖画布并排，按钮列在旁）——旧版把预览 VBox 直接
##   add_child 进 ScrollContainer（第二个子节点与表单 grid 叠加，盖住字段字幕）
func _append_common_preview(page: Control, ev: DanmakuEventData) -> void:
	var wrap := page.get_child(0) ## _make_form_page 的 VBox（grid 之上容器）
	wrap.add_child(HSeparator.new())
	var box := VBoxContainer.new()
	wrap.add_child(box)
	var l := Label.new()
	l.text = "【展示】材质/判定盒/旋转中心（红=判定盒图判定区·白像素，橙点=旋转-运动中心）"
	l.add_theme_font_size_override("font_size", 11)
	box.add_child(l)
	## 一行三列：材质卡（含尺寸信息）｜覆盖画布｜显示开关列
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var prev_box := VBoxContainer.new()
	row.add_child(prev_box)
	var prev := TextureRect.new()
	prev.custom_minimum_size = Vector2(128, 128)
	prev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prev.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	prev.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	prev_box.add_child(prev)
	var tinfo := Label.new()
	tinfo.add_theme_font_size_override("font_size", 11)
	prev_box.add_child(tinfo)
	## 覆盖显示画布（判定盒红图+中心点，与材质并排同尺寸）
	var ov := Control.new()
	ov.custom_minimum_size = Vector2(128, 128)
	ov.set_script(load(THXKit.kpath("res://addons/thx_gamekit/editor/preview_overlay.gd")))
	row.add_child(ov)
	var refresh := func():
		var tex: Texture2D = DanmakuTex.resolve(ev.texture)
		## 【同显示 20261112】判定盒选"同显示"=用弹幕材质本身
		var htex: Texture2D = null
		if ev.hitbox_name == DanmakuEventData.HITBOX_SAME:
			htex = tex
		elif str(ev.hitbox_name).strip_edges() != "":
			htex = DanmakuTex.resolve(ev.hitbox_name)
		prev.texture = tex
		tinfo.text = "%s　%d×%d" % [ev.texture, tex.get_width() if tex != null else 0, tex.get_height() if tex != null else 0]
		## 【判定盒显示修复 20261112】旧版整图红罩叠加（黑背景也染红=分不清
		## 判定区）；现按位图判定同阈值（白=判定）生成 红/透明 覆盖图——所见即所判
		var himg: Image = null
		if htex != null and htex.get_image() != null:
			var src: Image = htex.get_image()
			if src.is_compressed():
				src = src.duplicate()
				src.decompress()
			himg = Image.create(src.get_width(), src.get_height(), false, Image.FORMAT_RGBA8)
			for yy in src.get_height():
				for xx in src.get_width():
					if src.get_pixel(xx, yy).r > 0.5:
						himg.set_pixel(xx, yy, Color(1.0, 0.25, 0.25, 0.6))
		## 【开关保持 20261112】不再 set_script 重挂（会重置 show_hitbox/show_spin
		## 与按钮态脱节）——脚本只在创建时挂一次，此后直接改属性
		ov.base_tex = tex
		ov.hitbox_img = himg
		ov.spin_center = Vector2(ev.spin_x, ev.spin_y)
		ov.queue_redraw()
	refresh.call()
	## 【m159 A4 作者令】画布旁两按钮→**下方横排**（右坞宽度不够——垂直改水平，
	## 不需要左右拖动窗口）
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 6)
	box.add_child(btns)
	var hb_b := Button.new()
	hb_b.text = "判定盒显示：开"
	hb_b.toggle_mode = true
	hb_b.button_pressed = true
	hb_b.pressed.connect(func():
		ov.show_hitbox = hb_b.button_pressed
		hb_b.text = "判定盒显示：%s" % ("开" if hb_b.button_pressed else "关")
		ov.queue_redraw())
	btns.add_child(hb_b)
	var sp_b := Button.new()
	sp_b.text = "旋转中心显示：开"
	sp_b.toggle_mode = true
	sp_b.button_pressed = true
	sp_b.pressed.connect(func():
		ov.show_spin = sp_b.button_pressed
		sp_b.text = "旋转中心显示：%s" % ("开" if sp_b.button_pressed else "关")
		ov.queue_redraw())
	btns.add_child(sp_b)
	## 【交互 20261112（作者规格）】中心拖动（恒 0.5 网格）+判定盒左绘右擦
	ov.spin_changed.connect(func(sx: float, sy: float):
		ev.spin_x = sx
		ev.spin_y = sy
		ev.spin_x_s = ""
		ev.spin_y_s = ""
		_set_status("旋转-运动中心已设为 (%.1f, %.1f)（0.5 像素网格）" % [sx, sy]))
	var ed_b := Button.new()
	ed_b.text = "编辑判定盒：关"
	ed_b.toggle_mode = true
	ed_b.disabled = not THXKit.allow_hitbox_edit ## 【宿主开关】THX 系列禁用
	ed_b.tooltip_text = "" if THXKit.allow_hitbox_edit else "本工程已禁用判定盒编辑（特殊判定盒=关）"
	var _ensure_edit_img := func() -> Image:
		## 可写位图：现有判定盒图（同显示=材质图）或材质同尺寸黑底
		var src: Image = null
		var et: Texture2D = null
		if ev.hitbox_name == DanmakuEventData.HITBOX_SAME:
			et = DanmakuTex.resolve(ev.texture)
		elif str(ev.hitbox_name).strip_edges() != "":
			et = DanmakuTex.resolve(ev.hitbox_name)
		if et != null and et.get_image() != null:
			src = et.get_image()
			if src.is_compressed():
				src = src.duplicate()
				src.decompress()
			src = src.duplicate() ## 避免写进共享资源
		var tex: Texture2D = DanmakuTex.resolve(ev.texture)
		if src == null and tex != null:
			src = Image.create(tex.get_width(), tex.get_height(), false, Image.FORMAT_RGBA8)
			src.fill(Color(0, 0, 0, 1))
		return src
	ed_b.pressed.connect(func():
		ov.edit_mode = ed_b.button_pressed
		ed_b.text = "编辑判定盒：%s" % ("开" if ed_b.button_pressed else "关")
		if ov.edit_mode:
			ov.edit_img = _ensure_edit_img.call()
			_set_status("判定盒编辑：左键画白（判定）/右键擦黑（无判定）——松开即存入材质库并绑定本事件")
		else:
			ov.edit_img = null
		ov.queue_redraw())
	btns.add_child(ed_b)
	## 绘制提交：PNG 存 editor_textures（随 .thxp texture/ 打包）+绑定 hitbox_name
	ov.hitbox_edited.connect(func(img: Image):
		if ev.event_name.strip_edges() == "":
			_set_status("判定盒保存失败：事件名为空，先命名事件")
			return
		var hn := "hitbox_%s" % ev.event_name
		var png := img.save_png_to_buffer()
		GameGlobals.editor_textures[hn] = png
		DanmakuTex.runtime_cache[hn] = ImageTexture.create_from_image(img)
		ev.hitbox_name = hn
		refresh.call()
		_set_status("判定盒已保存并绑定：%s（%d×%d）" % [hn, img.get_width(), img.get_height()]))
	ev.bind_preview_refresh(refresh)

## =============================================================
## 标签页表单：通用参数 / 弹幕表达(tag互斥) / 使用者
## =============================================================
func _select(i: int) -> void:
	if i < 0 or i >= events.size():
		return
	_snapshot() ## R3：切换选择前留底（撤销/重做可回到切换前状态）
	selected_idx = i
	_build_tabs(events[i])
	## 【m132 板03 预览对换】中央预览联动刷新（复用 _append_common_preview——
	## 每次选择清空重挂，零逻辑重复）
	if _dm_preview_holder != null:
		for c in _dm_preview_wrap.get_children():
			_dm_preview_wrap.remove_child(c)
		_append_common_preview(_dm_preview_holder, events[i])
	_refresh_event_users(events[i]) ## 【m133】使用者反查联动
	_palette_color_refresh() ## 【m155 A3②】色板颜色节随选中重挂

func _build_tabs(ev: DanmakuEventData) -> void:
	for c in _tabs.get_children():
		_tabs.remove_child(c) ## 【复发修复 20261020】queue_free 是帧末移除——
		c.queue_free() ## 同名新页当帧加入会被 Godot 改名 "@VBoxContainer@N"
	_widgets.clear()
	## Tab1 通用（含颜色HSL——设计图 BoardBasic2：三个标签）
	var common_page: Control = _make_form_page("通用参数", SCHEMA_COMMON + SCHEMA_COLOR, ev)
	## 【m155 A3①】通用参数页判定盒-材质展示删去（与展示页重复——作者令）
	_tabs.add_child(common_page)
	## Tab2 弹幕表达（互斥）
	var tag_schema: Array = SCHEMA_BY_TAG.get(ev.tag, [])
	## 【修复选框遮挡】弹幕表达页 = VBox[ 顶部tagrow(不滚动) + 表单ScrollContainer ]
	## 旧版把 tagrow 塞进 ScrollContainer 内，下拉框被滚动区裁剪遮挡
	var page_wrap := VBoxContainer.new()
	page_wrap.name = "弹幕表达"
	var tagrow := HBoxContainer.new()
	page_wrap.add_child(tagrow)
	var tl := Label.new()
	tl.text = "  行进类型："
	tagrow.add_child(tl)
	var tagpick := OptionButton.new()
	for t in DanmakuEventData.TAGS:
		tagpick.add_item(t)
	tagpick.select(DanmakuEventData.TAGS.find(ev.tag))
	## 【批复】切换运动方式先询问（不兼容参数将被清除；保存时按新类型归入对应 CSV）
	_tag_pick = tagpick
	tagpick.item_selected.connect(func(idx):
		_snapshot()
		_on_tag_switch(idx))

	var page2 := _make_form_page("弹幕表达", tag_schema, ev)
	page2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_wrap.add_child(page2)
	var add_row := HBoxContainer.new()
	page_wrap.add_child(add_row)
	var add_tag := Button.new()
	add_tag.text = "＋新增同类型弹幕"
	add_tag.pressed.connect(func():
		_collect_form()
		var ne := DanmakuEventData.new()
		ne.tag = ev.tag
		ne.event_name = "new_%s_%d" % [ev.tag, events.size() + 1]
		events.append(ne)
		_refresh_list()
		_select(events.size() - 1))
	add_row.add_child(add_tag)
	tagrow.add_child(tagpick)
	_tabs.add_child(page_wrap)
	## Tab3 使用者
	var page3 := ScrollContainer.new()
	page3.name = "使用者"
	var vbox3 := VBoxContainer.new()
	vbox3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page3.add_child(vbox3)
	var users: Array = _find_users(ev.event_name)
	if users.is_empty():
		var l := Label.new()
		l.text = "好康，是新弹幕吔！未被任何角色/火力槽/片段/符卡引用，去拿给少女们玩吧。"
		vbox3.add_child(l)
	else:
		## 【m93 反查目标索引（作者令：双击跳对应编辑界面——通用）】
		var ul := ItemList.new()
		ul.custom_minimum_size = Vector2(0, 40 + 26 * users.size())
		for u in users:
			ul.add_item(String(u["text"]))
		ul.item_activated.connect(func(idx: int):
			if idx < 0 or idx >= users.size():
				return
			var u0: Dictionary = users[idx]
			var kind9: String = String(u0["kind"])
			var nm9: String = String(u0["name"])
			if kind9 == "clip":
				_show_main_page("clip")
				var ci: int = GameGlobals.editor_clips.find(THXKit.resolve_clip(nm9))
				if ci >= 0:
					_clip_sel = ci
					_refresh_clip_list()
			elif kind9 == "spell":
				_show_main_page("spell")
				var si: int = GameGlobals.editor_spells.find(THXKit.resolve_spell(nm9))
				if si >= 0:
					_spell_sel = si
					_refresh_spell_list()
			elif kind9 == "chara":
				_show_main_page("chara"))
		vbox3.add_child(ul)
		var tip9 := Label.new()
		tip9.text = "（双击条目跳转对应编辑界面：片段页/符卡页/角色页）"
		tip9.add_theme_font_size_override("font_size", 12)
		vbox3.add_child(tip9)
	_tabs.add_child(page3)

func _make_form_page(tab_name: String, schema: Array, ev: DanmakuEventData) -> ScrollContainer:
	var page := ScrollContainer.new()
	## 【修复】TabContainer 标签取 name；未设名时显示 @ScrollContainer@N（作者报告）
	page.name = tab_name
	page.set_meta("tab_label", tab_name)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 4)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	## 【错位修复 20261112】ScrollContainer 包一层 VBox——表单 grid 之外可
	## 追加专属行列段落（材质/判定盒/旋转中心预览卡）。旧版把预览作为
	## ScrollContainer 第二子节点直接叠加，与表单 grid 重叠盖住字段字幕
	var wrap := VBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(wrap)
	wrap.add_child(grid)
	for row in schema:
		var key: String = row[0]
		var label := Label.new()
		label.text = row[1]
		label.tooltip_text = str(_PARAM_DOCS.get(row[0], _PARAM_DOCS.get(row[1], "")))
		if label.tooltip_text == "":
			label.tooltip_text = row[1] ## 兜底=标签自身（悬停仍有反馈）
		grid.add_child(label)
		var w: Control = _make_widget(row, ev)
		## 【m160 作者令】每个能填写/修改的参数文字框=悬停注释（参数名+策划案解释）
		w.tooltip_text = "%s\n%s" % [str(row[1]), str(_PARAM_DOCS.get(row[0], "（策划案解释待补）"))] ## 【m207】字面\n 转义单行化（跨行串对工作树行尾敏感——Z4 断言）
		## 表达式输入框旁挂"参/运"小按钮（BoardBasic2：工具紧邻输入框，
		## 变量用按钮点选代替键盘输入）
		if row[2] == "expr" or row[2] == "expr_num":
			var box := HBoxContainer.new()
			box.add_child(w)
			var vb := Button.new()
			vb.text = "参"
			vb.tooltip_text = "参数引入工具"
			vb.pressed.connect(_show_tool_popup.bind(true, w))
			box.add_child(vb)
			var ob := Button.new()
			ob.text = "运"
			ob.tooltip_text = "运算引入工具"
			ob.pressed.connect(_show_tool_popup.bind(false, w))
			box.add_child(ob)
			w = box
		_widgets[key] = w if not (row[2] == "expr" or row[2] == "expr_num") else w.get_child(0)
		grid.add_child(w)
	return page

func _find_users(event_name: String) -> Array:
	## 【重写 20261020】使用者=Characters 行 main_evs/sub_evs/rest_evs
	## 三列列表中含本事件名的角色（角色侧数据，不再扫事件 owner）
	var out: Array = []
	var all: Array = []
	all.append_array(CharaDB.load_all())
	## 【m93 片段引用识别（作者令：弹幕被片段继承→显示片段引用而非角色直引）
	## +条目带跳转元数据 {text, kind, name}——双击跳目标编辑界面（通用索引）】
	var clip_names := {}
	for cd0 in GameGlobals.editor_clips:
		clip_names[cd0.clip_name] = cd0
	for cn0 in THXKit.clips.keys():
		clip_names[String(cn0)] = THXKit.clips[cn0]
	for d in all:
		for slot in ["main", "sub", "rest"]:
			var col: String = {"main": "main_evs", "sub": "sub_evs", "rest": "rest_evs"}[slot]
			for nm in String(d.get(col, "")).split(";", false):
				var ref: String = nm.strip_edges()
				if clip_names.has(ref):
					## 引用=片段：该片段的 tick 是否含本事件
					var cd: ClipData = clip_names[ref]
					var used := false
					for k in cd.ticks:
						if Array(cd.ticks[k]).has(event_name):
							used = true
							break
					if used:
						out.append({"text": "片段 %s → %s %s 槽（双击跳转）" % [ref, d.get("NameZH", d.get("Name", "?")), slot],
							"kind": "clip", "name": ref})
				elif ref == event_name:
					out.append({"text": "%s → %s 槽（双击跳角色页）" % [d.get("NameZH", d.get("Name", "?")), slot],
						"kind": "chara", "name": String(d.get("Name", ""))})
	## 符卡流程引用（inverse/inversep/inheritdamage 的 ev:）
	for sp0 in GameGlobals.editor_spells:
		for group in [sp0.steps_start, sp0.steps_fin, sp0.steps_tick]:
			for st0 in group:
				if String(st0.get("params", "")).contains("ev:" + event_name) or String(st0.get("arg", "")) == event_name:
					out.append({"text": "符卡 %s（流程 %s）→ 符卡页（双击跳转）" % [sp0.spell_name, String(st0.get("op", "?"))],
						"kind": "spell", "name": sp0.spell_name})
	return out

## =============================================================
## 控件生成（含 # 拦截）
## =============================================================
## 【22b 20261102·修1】DanmakuEventData.get() 单参——null 显示 "<null>"
## （持续时间列等 0.0.7 出界销毁改造期引入的显示缺陷）——统一空串兜底
func _ev_get_or_empty(ev: DanmakuEventData, key: String) -> Variant:
	var v: Variant = ev.get(key)
	return v if v != null else ""

func _make_widget(row: Array, ev: DanmakuEventData) -> Control:
	var key: String = row[0]
	var t: String = row[2]
	match t:
		"str":
			return _line(str(_ev_get_or_empty(ev, key)), false)
		"expr":
			return _line(str(_ev_get_or_empty(ev, key)), true)
		"expr_num": ## 数值或表达式（hue/saturation）
			return _line(_num_or_expr(ev.get(key)), true)
		"num_expr": ## 数值+算式双字段（类型批复 20261019）：显示 _s 原文，否则数值
			var nv := str(_ev_get_or_empty(ev, key + "_s"))
			return _line(_num_or_expr(nv if nv != "" else ev.get(key)), true)
		"color_adv": ## 颜色 + 高级RGB拆解 + color_ab（作者批复 20261020）：
			## 开启高级→锁定 color 行（保留对照不可改）；再点隐藏四框但数据保留参与运算
			var cbox := VBoxContainer.new()
			var crow := HBoxContainer.new()
			cbox.add_child(crow)
			var clin := _line(str(ev.color), false)
			clin.set_meta("ckey", "color")
			clin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			crow.add_child(clin)
			var advb := Button.new()
			advb.text = "高级"
			crow.add_child(advb)
			var advbox := VBoxContainer.new()
			advbox.visible = false
			cbox.add_child(advbox)
			var adv_keys := [["color_r_s", "color.r(0~256整式)"], ["color_g_s", "color.g(0~256整式)"],
				["color_b_s", "color.b(0~256整式)"], ["color_ab_s", "color_ab(命题,A/B面切换,空=按高级开关)"]]
			for ck in adv_keys:
				var rrow := HBoxContainer.new()
				advbox.add_child(rrow)
				var rl := Label.new()
				rl.text = str(ck[1])
				rl.custom_minimum_size = Vector2(190, 0)
				rrow.add_child(rl)
				var rln := _line(str(ev.get(str(ck[0]))), true)
				rln.set_meta("ckey", str(ck[0]))
				rln.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				rrow.add_child(rln)
			## 高级开启：显示四框并锁定 color 行；关闭：全隐（数据保留）
			advb.toggle_mode = true
			advb.button_pressed = ev.color_ab_def
			advbox.visible = ev.color_ab_def
			clin.editable = not ev.color_ab_def
			advb.toggled.connect(func(on):
				advbox.visible = on
				clin.editable = not on)
			var clines: Array = [clin]
			for rr in advbox.get_children():
				clines.append(rr.get_child(1))
			cbox.set_meta("clines", clines)
			cbox.set_meta("advbtn", advb)
			return cbox
		"event_list": ## 事件数列（点向类 explode/release；逗号分隔存储）
			var box2 := VBoxContainer.new()
			var chips := HBoxContainer.new()
			box2.add_child(chips)
			var names: PackedStringArray = str(_ev_get_or_empty(ev, key)).split(",", false)
			for nm in names:
				var nm_s := str(nm).strip_edges()
				if nm_s.is_empty():
					continue
				var chip := Label.new()
				chip.text = "▸ " + nm_s
				chips.add_child(chip)
			box2.set_meta("chips", chips)
			var w2 := Control.new()
			w2.set_meta("key", key)
			w2.set_meta("vbox", box2)
			return box2
		"laser_param": ## 激光参数：数值或表达式（alarm_shader_alpha/laser_render_scale）
			var ls: String = str(_ev_get_or_empty(ev, key + "_s"))
			return _line(ls if ls != "" else str(_ev_get_or_empty(ev, key)), true)
		"int":
			var s := SpinBox.new()
			s.min_value = -1
			s.max_value = 100000
			s.value = float(ev.get(key))
			return s
		"float":
			var s := SpinBox.new()
			s.min_value = -10000
			s.max_value = 10000
			s.step = 0.01
			s.value = float(ev.get(key))
			return s
		"check":
			var c := CheckBox.new()
			c.button_pressed = bool(ev.get(key))
			return c
		"gate":
			var spec: bool = ev.get(key + "_specified")
			return _line(str(_ev_get_or_empty(ev, key)) if spec else "", false)
		"opt":
			var o := OptionButton.new()
			for opt in row[3]:
				o.add_item(str(opt) if opt != "" else "（空）")
			if key == "oob_mode":
				o.select(clampi(int(ev.get(key)), 0, 2)) ## 三选栏按索引
				return o
			var cur: String = str(_ev_get_or_empty(ev, key))
			for i in o.item_count:
				if o.get_item_text(i) == (cur if cur != "" else "（空）"):
					o.select(i)
			return o
		"opt_chars":
			## 归属由角色页绑定框管理（作者批复 2026-10-03）
			var o := OptionButton.new()
			var cur_owner: String = str(_ev_get_or_empty(ev, key))
			o.add_item(cur_owner if cur_owner != "" and cur_owner != "*" else "（由角色页绑定）")
			o.select(0)
			o.disabled = true
			return o
		"opt_tex":
			var o := OptionButton.new()
			## 【修复 20261112】材质清单改 DanmakuTex.list_names()——旧硬编码
			## gameAssetBase 目录在裸本体不存在=下拉永远空（判定盒显示故障根因）；
			## 现与 resolve 同源（内核默认+用户内容文件夹+导入材质）
			var names: Array[String] = DanmakuTex.list_names()
			for k in GameGlobals.editor_textures:
				if not names.has(k):
					names.append(k)
			names.sort()
			## 【同显示 20261112（作者）】判定盒行首项=同显示（判定形状=材质本身）
			if key == "hitbox":
				o.add_item(DanmakuEventData.HITBOX_SAME)
			for n in names:
				o.add_item(n)
			var cur_tex: String = str(_ev_get_or_empty(ev, key))
			var tfound := false
			for i in o.item_count:
				if o.get_item_text(i) == cur_tex:
					o.select(i)
					tfound = true
					break
			if not tfound:
				if key == "hitbox":
					o.select(0) ## 判定盒默认=同显示
				elif o.item_count > 0:
					o.select(0)
			## 【展示实时刷新 20261112】选择变化即重绘展示卡（refresh 钩已实做）
			o.item_selected.connect(func(_i):
				if ev.preview_refresh_cb.is_valid():
					ev.preview_refresh_cb.call())
			return o
	return Label.new()

## LineEdit 工厂：拦截 #（Godot 注释符，会损毁导出的 .gd 文件）
func _line(text: String, is_expr: bool) -> LineEdit:
	var e := LineEdit.new()
	e.text = text.replace("#", "")
	e.custom_minimum_size = Vector2(320, 0)
	e.text_changed.connect(func(s: String):
		if s.contains("#"):
			e.text = s.replace("#", "")
			e.caret_column = e.text.length()
			_set_status("禁止输入 # —— 它是Godot注释符，会损毁文件！"))
	if is_expr:
		e.focus_entered.connect(func(): _expr_insert_target = e)
	return e

func _num_or_expr(v) -> String:
	var s := str(v)
	return s

## =============================================================
## 表单⇄数据
## =============================================================
func _collect_form() -> void:
	if selected_idx < 0 or selected_idx >= events.size():
		return
	var ev := events[selected_idx]
	## 【根治 20261020】收集完表单后静默落盘五分表——编辑内容跨场景/跨重启存活
	for row in SCHEMA_COMMON + SCHEMA_COLOR + (SCHEMA_BY_TAG.get(ev.tag, []) as Array):
		var key: String = row[0]
		if not _widgets.has(key):
			continue
		var w: Control = _widgets[key]
		match row[2]:
			"str", "expr":
				ev.set(key, str((w as LineEdit).text).strip_edges())
			"color_adv":
				## 颜色 + 高级RGB + color_ab（作者批复 20261020）：逐行按 ckey 回写；
				## color_ab 默认值=保存时高级开启且三通道有数据（制谱器保存数据决定）
				for cl in w.get_meta("clines"):
					var ck2: String = cl.get_meta("ckey")
					ev.set(ck2, str(cl.text).strip_edges().replace("#", ""))
				var adv_on: bool = (w.get_meta("advbtn") as Button).button_pressed
				ev.color_ab_def = adv_on and (ev.color_r_s != "" or ev.color_g_s != "" or ev.color_b_s != "")
			"num_expr":
				## 【类型批复 20261019】数值+算式双字段：纯数字存数值、算式存 _s 原文
				var nt := str((w as LineEdit).text).strip_edges().replace("#", "")
				if nt.is_valid_float():
					ev.set(key, nt.to_float())
					ev.set(key + "_s", "")
				else:
					ev.set(key + "_s", nt)
			"expr_num":
				var txt := str((w as LineEdit).text).strip_edges()
				ev.set(key, txt.to_float() if txt.is_valid_float() else txt)
			"laser_param":
				var lt := str((w as LineEdit).text).strip_edges().replace("#", "")
				if lt.is_valid_float():
					ev.set(key, lt.to_float())
					ev.set(key + "_s", "")
				else:
					ev.set(key, 1.0 if key != "laser_render_scale" else 1.0)
					ev.set(key + "_s", lt)
			"event_list":
				pass ## 数列由 +/- 按钮直接改事件字段（保存时随 CSV 转义）
			"int":
				ev.set(key, int((w as SpinBox).value))
			"float":
				ev.set(key, (w as SpinBox).value)
			"check":
				ev.set(key, (w as CheckBox).button_pressed)
			"gate":
				## 【类型批复 20261019】rate/pattern 允许算式/命题——纯数字存数值，否则存原文
				var text := str((w as LineEdit).text).strip_edges()
				if key == "rate":
					ev.rate_specified = text != ""
					ev.rate_s = ""
					if text != "":
						if text.is_valid_float():
							ev.rate = text.to_float()
						else:
							ev.rate = 0.0
							ev.rate_s = text
				else:
					ev.pattern_specified = text != ""
					ev.pattern_s = ""
					if text != "":
						if text.is_valid_float():
							ev.pattern = text.to_float()
						else:
							ev.pattern = 0.0
							ev.pattern_s = text
			"opt":
				var o := w as OptionButton
				if o.selected < 0:
					continue
				var v := o.get_item_text(o.selected)
				if key == "oob_mode":
					ev.set(key, o.selected) ## 三选栏存索引
				else:
					ev.set(key, "" if v == "（空）" else v)
			"opt_chars":
				pass ## 归属由角色页绑定框管理
			"opt_tex":
				var o := w as OptionButton
				if o.selected >= 0:
					ev.set(key, o.get_item_text(o.selected))
	_invalidate_clips_for_event(ev.event_name) ## 【m164 A7】事件参数变动→关联片段快照失效

func _invalidate_clips_for_event(ev_name: String) -> void:
	if ev_name == "":
		return
	for c in GameGlobals.editor_clips:
		if c is ClipData and (c as ClipData).uses_event(ev_name):
			(c as ClipData).bump_snap()
	for k in THXKit.clips:
		var kc: Variant = THXKit.clips[k]
		if kc is ClipData and (kc as ClipData).uses_event(ev_name):
			(kc as ClipData).bump_snap()

## =============================================================
## 列表操作
## =============================================================
	GameGlobals.sync_official_events(events)
func _refresh_list() -> void:
	if _list == null:
		return ## 【m154 A3】_list 迁底坞（坞分支懒建）——未建时静默
	_list.clear()
	for ev in events:
		_list.add_item(ev.display_label())

## 【重命名（作者批复 20261020）】改事件名并同步所有引用：
## Characters.csv 五个列表列 / 时间轴 tick / 各事件的 inherit/release 列表；
## 随后 _set_events 自动落盘分表
func _rename_event() -> void:
	_collect_form()
	if selected_idx < 0 or selected_idx >= events.size():
		return
	var old_name: String = events[selected_idx].event_name
	var dlg := AcceptDialog.new()
	dlg.title = "重命名弹幕事件"
	dlg.dialog_text = "新事件名（引用会自动同步：角色列表/时间轴/事件列表字段）"
	var le := LineEdit.new()
	le.text = old_name
	dlg.add_child(le)
	_dialog_reparent(dlg)
	dlg.confirmed.connect(func():
		var nn := le.text.strip_edges().replace("#", "").replace(",", "")
		if nn == "" or nn == old_name or nn.contains(";"):
			_set_status("重命名取消：名字为空/重复/含非法字符")
			return
		for e9 in events:
			if e9.event_name == nn:
				_set_status("重命名取消：已存在同名事件")
				return
		events[selected_idx].event_name = nn
		## —— 引用同步：Characters.csv 五列 ——
		var cols := ["main_evs", "sub_evs", "rest_evs", "skill_evs", "spell_evs"]
		for d in CharaDB.load_all():
			var changed := false
			for c in cols:
				var lst: PackedStringArray = String(d.get(c, "")).split(";", false)
				for i2 in lst.size():
					if lst[i2].strip_edges() == old_name:
						lst[i2] = nn
						changed = true
				if changed:
					d[c] = ";".join(lst)
			if changed:
				CharaDB.save_row(String(d.get("Name", "")), d)
		## —— 引用同步：时间轴 tick ——
		for tl in GameGlobals.editor_timelines:
			var touched := false
			for tick in tl.ticks:
				var arr: PackedStringArray = tl.ticks[tick]
				for i3 in arr.size():
					if arr[i3].strip_edges() == old_name:
						arr[i3] = nn
						touched = true
				tl.ticks[tick] = arr
			if touched:
				GameGlobals.save_timeline_gd(tl)
		## —— 引用同步：事件列表字段（inherit/release 等）——
		for e10 in events:
			for f in ["inherit_s", "release", "clash_ddm_s"]:
				var lst2: PackedStringArray = String(e10.get(f)).split(";", false)
				var ch2 := false
				for i4 in lst2.size():
					if lst2[i4].strip_edges() == old_name:
						lst2[i4] = nn
						ch2 = true
				if ch2:
					e10.set(f, ";".join(lst2))
		_refresh_list()
		_set_status("已重命名 %s → %s（引用已同步）" % [old_name, nn]))
	dlg.popup_centered()

func _on_list_btn(t: String) -> void:
	_collect_form()
	match t:
		"重命名":
			_rename_event()
		"新增":
			_snapshot()
			events.append(DanmakuEventData.new())
			_refresh_list()
			_select(events.size() - 1)
		"复制":
			_snapshot()
			if selected_idx >= 0:
				var ev := DanmakuEventData.new()
				ev.from_csv_row(DanmakuEventData.split_csv_line(events[selected_idx].to_csv_row()))
				ev.event_name = events[selected_idx].event_name + "_copy"
				events.append(ev)
				_refresh_list()
				_select(events.size() - 1)
		"删除":
			_snapshot()
			if selected_idx >= 0:
				_deleted_names.append(events[selected_idx].event_name) ## 同步时排除（真删除）
				events.remove_at(selected_idx)
				selected_idx = -1
				_refresh_list()
				if not events.is_empty():
					_select(0)
		"检查":
			_check_feasibility()

## 可行性检查：全部事件全部表达式编译报告
func _check_feasibility() -> void:
	_collect_form()
	var total := 0
	var bad: Array[String] = []
	for ev in events:
		var errs := ev.compile()
		total += 1
		for e in errs:
			bad.append(e)
	if bad.is_empty():
		## 【m164 A7 作者定稿】验证参数填写通过时刷新工作集片段快照缓存
		var refreshed := 0
		var ev_fn := func(nm: String) -> DanmakuEventData:
			var e: DanmakuEventData = GameGlobals.get_event(nm)
			return e if e != null else THXKit.get_event(nm)
		for cd0 in GameGlobals.editor_clips:
			if cd0 is ClipData:
				(cd0 as ClipData).bump_snap()
				(cd0 as ClipData).ensure_snap(ev_fn)
				refreshed += 1
		_set_status("可行性检查通过：%d 个事件全部合法 ✓（已更新 %d 条片段快照缓存）" % [total, refreshed])
	else:
		_set_status("可行性检查发现 %d 处问题：\n%s" % [bad.size(), "\n".join(bad)])

## =============================================================
## 文件操作
## =============================================================
## 【保存流 20261114（作者指定）】保存：已有工程=覆盖保存（零对话框）；
## 新工程=系统资源管理器对话框（native FileDialog）。另存=恒弹对话框。
func _save_flow(force_dialog: bool) -> void:
	if _project_path != "" and not force_dialog:
		_save_package(_project_path, "thxp")
		_recent_write(_project_path)
		_set_status("已覆盖保存工程：%s" % _project_path)
	else:
		_pending_action = "save_thxp"
		_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_file_dialog.filters = PackedStringArray(["*.thxp ; THX工程"])
		_file_dialog.current_dir = ProjectSettings.globalize_path(THXKit.PROJECTS_DIR) ## 【appdata 默认】
		_file_dialog.popup_centered(Vector2i(900, 600))

## 对话框取消：退出保存流中断（清旗标=留在编辑器）
func _on_dialog_canceled() -> void:
	if _quit_after_save:
		_quit_after_save = false
		_pending_exit_mode = ""
		_set_status("已取消——留在编辑器（改动未保存，可再 Ctrl+S）")

func _on_file_selected(path: String) -> void:
	match _pending_action:
		"save_thx":
			_save_package(path, "thx")
		"save_thxp":
			_save_package(path, "thxp")
			if path.ends_with(".thxp"):
				_project_path = path ## 【工程路径记录 20261112】退出保存/再次保存用
			_recent_write(path) ## 【继续按钮目标 20261114】
			if _quit_after_save: ## 【退出保存流 20261114】对话框保存完成→现在才结束进程
				_quit_after_save = false
				var m := _pending_exit_mode
				_pending_exit_mode = ""
				_after_exit(m)
		"save_thxe":
			_save_package(path, "thxe")
		"save_thxe_tree":
			_save_official_thxe(path) ## 【m129d 全树】
		"load_thx":
			_load_package(path)
			if path.ends_with(".thxp"):
				_project_path = path ## 载入工程=成为当前工程
			_recent_write(path) ## 【继续按钮目标 20261114】
		"import_tex":
			_import_texture(path)

## =============================================================
## 【draft.csv 20261025d·作者方案】暂存于 gameAssetBase/draft.csv：
##   ①导出为官方数据/保存.thx 点击前 → 暂存当前工作集（修改前内容）
##   ②不保存退出（退出前询问）→ 按 draft 还原工作集并回写分表（丢弃其后改动）
##   ③无 draft（从未保存过）时不保存退出=不还原
## =============================================================
const DRAFT_PATH := "user://thx_gamekit/draft.csv" ## 【内核化】appdata（作者 20261111）

func _draft_stash() -> void:
	var f := FileAccess.open(DRAFT_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("[draft] 暂存失败（res:// 只读？）")
		return
	f.store_string(DanmakuEventData.build_csv(events))
	f.close()

func _draft_restore() -> bool:
	if not FileAccess.file_exists(DRAFT_PATH):
		return false
	var text := FileAccess.get_file_as_string(DRAFT_PATH)
	if text.strip_edges().is_empty():
		return false
	_set_events(DanmakuEventData.parse_csv_text(text)) ## _set_events 自动同步回分表=回滚
	_set_status("已按 draft.csv 还原（丢弃上次保存/导出后的改动）")
	return true

## 退出确认：保存并退出 / 不保存退出（按 draft 还原）/ 取消
## 【卡死修复 20261112（作者：无论是否保存都卡死）】ConfirmationDialog（内嵌
## OS 子窗口）换自绘面板——语义层探针无卡点（30-103ms 全通），卡死=内嵌窗口
## 交互层（本项目弹窗坑同族：从不显示/开屏误弹/gui_embed_subwindows）。
## 【直通退出 20261112（作者二次反馈：自绘面板仍卡死；退出应直接返回标题）】
## 确认面板交互层整体撤除——所有退出路径=**静默保存当前工程 .thxp
## （draft 机制保留）+ 直接返回标题画面**，零交互环节（卡死面=零）。
## 退出行为：
##   close   窗口模式=关编辑器窗口；非窗口=回标题
##   title   回标题画面
##   quit    回标题画面（裸本体"退出"语义=离开编辑器；进程退出=标题菜单"退出"）
## 【提问恢复 20261113（作者：返回标题前保存/不保存提问不能丢）】
## 自绘面板（编辑器树内，非 OS 窗口）三按钮：保存并退出/不保存退出/取消。
## 卡死排查分工：语义链（保存/还原/切换）已探针全通；上两轮卡死=交互层
## ——本轮补 真窗口自动化探针（Input 注入真实点击）定位交互层。
func _confirm_exit(mode: String) -> void:
	## 【m155 A8 后半（作者建议）】部署环境未打开项目文件=不询问——静默保存
	## 隶属于游戏数据的文件（官方数据：事件分表/片段/符卡）后直接执行退出动作
	if _is_project_env() and _project_path == "":
		_on_export_official()
		_after_exit(mode)
		return
	_close_exit_panel()
	_exit_panel = PanelContainer.new()
	var wrap := MarginContainer.new()
	for m in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		wrap.add_theme_constant_override(m, 14)
	_exit_panel.add_child(wrap)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	wrap.add_child(box)
	var t := Label.new()
	t.text = "退出编辑器"
	t.add_theme_font_size_override("font_size", 18)
	box.add_child(t)
	var info := Label.new()
	var proj := _project_path if _project_path != "" else "（新工程——保存并退出时弹出系统对话框选择保存位置）"
	info.text = "保存并退出 → 存入工程 %s%s\n不保存退出 → 按 draft.csv 还原上次保存点\n取消 → 留在编辑器" % [
		proj, "" if _is_project_env() else "\n（当前非游戏工程环境：不写回官方数据表）"]
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(380, 0)
	box.add_child(info)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	btns.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(btns)
	var save_b := Button.new()
	save_b.name = "ExitSave"
	## 【m69 作者裁定】部署态=thxp 存档语义是「另存」（真保存=官方数据覆写，
	## 退出保存链已含 _on_export_official）
	save_b.text = "另存并退出" if _is_project_env() else "保存并退出"
	save_b.pressed.connect(func():
		_close_exit_panel()
		_exit_save_quiet(mode))
	btns.add_child(save_b)
	var drop_b := Button.new()
	drop_b.name = "ExitDrop"
	drop_b.text = "不保存退出"
	drop_b.pressed.connect(func():
		if not _draft_restore():
			_set_status("无 draft.csv（从未保存/导出）——直接退出，改动随自动同步保留")
		_close_exit_panel()
		_after_exit(mode))
	btns.add_child(drop_b)
	var cancel_b := Button.new()
	cancel_b.name = "ExitCancel"
	cancel_b.text = "取消"
	cancel_b.pressed.connect(_close_exit_panel)
	btns.add_child(cancel_b)
	add_child(_exit_panel)
	## 居中（编辑器树内 Control 布局，非窗口 popup）
	_exit_panel.ready.connect(func():
		if _exit_panel != null and is_instance_valid(_exit_panel):
			var vp_sz := get_viewport_rect().size
			_exit_panel.position = ((vp_sz - _exit_panel.get_minimum_size()) * 0.5).floor())

## 退出保存（退出链唯一入口）：已有工程=覆盖保存→官方写回（工程环境）→结束；
## 新工程=系统对话框选位置（取消=留在编辑器）——保存完成后才由对话框回调退出
func _exit_save_quiet(mode: String) -> void:
	if events.is_empty():
		_after_exit(mode)
		return
	if _project_path != "":
		_save_package(_project_path, "thxp") ## 内含 draft 暂存+表单收集（单一职责，勿在此外重复）
		_recent_write(_project_path)
		if _is_project_env():
			_on_export_official() ## 官方数据写回=仅工程环境
		_after_exit(mode)
	else:
		_pending_exit_mode = mode
		_quit_after_save = true
		_save_flow(true)

func _close_exit_panel() -> void:
	if _exit_panel != null and is_instance_valid(_exit_panel):
		_exit_panel.queue_free()
	_exit_panel = null

func _after_exit(_mode: String) -> void:
	_win_prefs_save_now() ## 【m200】记住窗口（退出链唯一出口——窗口位置只在此时读）
	## 【独立进程终版 20261114·推翻旧实现——"退出后卡死"真凶修复】
	## 编辑器=独立 OS 进程（GameKit 标题菜单/th75 bat 启动=本进程主场景，
	## parent=根 Window→_in_window_mode()为真）→ 退出=get_tree().quit()：
	## 标题进程仍在运行，用户自然回到标题窗口。旧实现双病根（实锤）：
	##   ①"close"=root Window.queue_free()——窗口销毁但进程不死→无窗僵尸进程
	##     继续耗 GPU/CPU（作者"就算是新 Windows 窗口也退出后卡死"的真凶）
	##   ②"title"/"quit"=goto_scene(title)——卸载→挂载空帧窗=老空转病根，
	##   且编辑器进程内多出一个第二标题画面。
	## 嵌入宿主进程（遗留路径：th75 内嵌实例化，parent 非 Window）→ 回宿主标题。
	if _in_window_mode():
		var w := get_parent() as Window
		if w == get_tree().root:
			get_tree().quit() ## 独立进程主场景（parent=根 Window）：结束本进程（标题进程仍在）
		else:
			w.queue_free() ## 宿主进程子窗口（parent=次级 Window）：只关本窗，宿主进程不动
	else:
		GameGlobals.goto_scene("res://scenes/title_menu.tscn")

const _MODULE_OWNER_DEFAULTS := {
	"事件分表": 0, "片段": 0, "符卡": 0, "角色": 0, "场地规则": 0,
	"章节链": 1, "背景音乐": 1,
}

func _module_owner(mod_name: String) -> int:
	var mo: Dictionary = THXKit.scenario_cfg.get("module_owner", {})
	if mo.has(mod_name):
		return int(mo[mod_name])
	return int(_MODULE_OWNER_DEFAULTS.get(mod_name, 0))

func _file_module_owner(rel_path: String) -> int:
	## 【m164 A9 分流映射】按相对路径归类到七大模块 → 0=游戏数据(public.thxe) / 1=关卡数据(关卡.thxe)
	var p := rel_path.replace("\\", "/").to_lower()
	if p.ends_with("chapters.csv") or p.ends_with(".script.json") or p.contains("/scripts/"):
		return _module_owner("章节链")
	if p.contains("/music/") or p.ends_with(".ogg") or p.ends_with(".wav"):
		return _module_owner("背景音乐")
	if p.ends_with("danmaku_clip.csv"):
		return _module_owner("片段")
	if p.ends_with("spell.csv"):
		return _module_owner("符卡")
	if p.ends_with("characters.csv") or p.ends_with("privates.csv") or p.begins_with("players/"):
		return _module_owner("角色")
	if p.ends_with(".thxs") or p.contains("field_rules"):
		return _module_owner("场地规则")
	if p.contains("danmaku_event_") or p.begins_with("danmaku/"):
		return _module_owner("事件分表")
	return 0 ## 默认共用（贴图/基础配置）

func _build_chapters_csv_text() -> String:
	## 【流程 F1】保留盘上原有列（如 music_dur）与 scripts 列，避免导出丢列
	var cols: PackedStringArray = ChapterData.save_columns(THXKit.kpath("res://addons/thx_gamekit/data/chapters.csv"), _ch_rows)
	var lines: Array[String] = [",".join(cols)]
	for rd0 in _ch_rows:
		lines.append(ChapterData._csv_line(rd0 as Dictionary, cols))
	return "\n".join(lines) + "\n"

func _write_signed_zip(path: String, fmt: String, payload: Dictionary) -> bool:
	var manifest := "## THX PACKAGE MANIFEST v1\n## format: %s\n" % fmt
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for fname in payload.keys():
		var buf: PackedByteArray = payload[fname] if payload[fname] is PackedByteArray else str(payload[fname]).to_utf8_buffer()
		payload[fname] = buf
		var h := HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		h.update(buf)
		var hex := h.finish().hex_encode()
		manifest += "%s  %s\n" % [hex, fname]
		ctx.update(("%s  %s\n" % [hex, fname]).to_utf8_buffer())
	manifest += "## package: %s\n" % ctx.finish().hex_encode()
	var zp := ZIPPacker.new()
	if zp.open(path) != OK:
		return false
	zp.start_file("manifest.txt")
	zp.write_file(manifest.to_utf8_buffer())
	zp.close_file()
	for fname2 in payload:
		zp.start_file(str(fname2))
		zp.write_file(payload[fname2])
		zp.close_file()
	zp.close()
	return true

func _export_public_thxe_now() -> void:
	## 显式生成/更新共用数据包 content_root()/public.thxe（仅含归属=游戏数据的模块）
	_collect_form()
	var pub_path: String = ContentFS.content_root().path_join("public.thxe")
	var all_pl: Dictionary = _assemble_package_payload("thxe")
	var pub_pl: Dictionary = {}
	for k in all_pl:
		if _file_module_owner(str(k)) == 0:
			pub_pl[k] = all_pl[k]
	pub_pl["manifest.json"] = JSON.stringify({
		"format": 2, "role": "public",
		"plugins": THXKit.scenario_cfg.get("plugin_enabled", {}),
		"module_owner": THXKit.scenario_cfg.get("module_owner", _MODULE_OWNER_DEFAULTS),
	}, "\t").to_utf8_buffer()
	if _write_signed_zip(pub_path, "thxe", pub_pl):
		_set_status("已生成共用数据包 public.thxe（%d 项游戏数据）→ %s" % [pub_pl.size() - 1, pub_path])
	else:
		_set_status("生成 public.thxe 失败：%s" % pub_path)

func _assemble_package_payload(fmt: String) -> Dictionary:
	var payload: Dictionary = {} ## 文件名 → 字节
	for tag: String in GameGlobals.OFFICIAL_EVENT_CSVS:
		var rows: Array[DanmakuEventData] = []
		for ev in events:
			if ev.tag == tag:
				ev.sanitize_for_tag() ## 分表前清除其它运动方式的专属参数（批复 20261019）
				rows.append(ev)
		payload["danmaku_event_%s.csv" % tag] = DanmakuEventData.build_csv(rows).to_utf8_buffer()
	for ev in events:
		payload["danmaku/%s.gd" % ev.event_name] = _gen_event_gd(ev).to_utf8_buffer()
	for tl in GameGlobals.editor_timelines:
		payload["danmaku/%s.gd" % tl.tl_name] = tl.to_gd().to_utf8_buffer()
	for tex_name in GameGlobals.editor_textures:
		payload["texture/%s.png" % tex_name] = GameGlobals.editor_textures[tex_name]
	payload["danmaku/spell.csv"] = SpellData.save_csv(GameGlobals.editor_spells).to_utf8_buffer()
	payload["danmaku_clip.csv"] = ClipData.save_csv(GameGlobals.editor_clips).to_utf8_buffer()
	if not _ch_rows.is_empty():
		payload["chapters.csv"] = _build_chapters_csv_text().to_utf8_buffer()
	for sn_p in FlowScriptStore.list_names():
		var sp_rel := FlowScriptStore.path_of(sn_p)
		if ContentFS.exists(sp_rel):
			payload[sp_rel] = ContentFS.read_text(sp_rel).to_utf8_buffer()
	if THXKit.scenario_name != "":
		var scn_path := THXKit.SCENARIO_DIR.path_join(THXKit.scenario_name + ".thxs")
		if FileAccess.file_exists(scn_path):
			payload["scenarios/%s.thxs" % THXKit.scenario_name] = FileAccess.get_file_as_string(scn_path).to_utf8_buffer()
	if fmt != "thx":
		for pair in [["characters.csv", CharaDB.csv_path()], ["privates.csv", CharaDB.privates_path()]]:
			if FileAccess.file_exists(pair[1]):
				payload[pair[0]] = FileAccess.get_file_as_string(pair[1]).to_utf8_buffer()
	return payload

func _save_package(path: String, fmt: String) -> void:
	## =============================================================
	## 【0.0.9·三格式+完整性签名】【m164 A9 模块归属分流导出】
	##   .thxp 工程：全量可编辑（不拆包——工作集完整保存）
	##   .thx  拓展包：mod/剧情/额外弹幕（SHA-256 签名）
	##   .thxe 发布包：按 module_owner 分流——游戏数据(0)写入同级 public.thxe
	##         共用包（role=public），关卡数据(1)写入目标关卡包（role=level）
	## =============================================================
	## 【m158 A9①】public=共用数据保留名（源头拦截）
	if path.get_file().get_basename().to_lower() == "public":
		_set_status("拒存：public 为共用数据保留名（public.thxe）——请改用其他工程名")
		return
	_draft_stash() ## 【draft 20261025d】保存前暂存修改前内容
	_collect_form()
	var suffix := "." + fmt
	if not path.ends_with(suffix):
		path += suffix
	## 【m157 A8 类型过滤】int/float 非数值非表达式→清空留默认
	for evc in events:
		for row8b: Array in SCHEMA_COMMON + SCHEMA_COLOR + (SCHEMA_BY_TAG.get(evc.tag, []) as Array):
			if row8b[2] == "int" or row8b[2] == "float":
				var v8: String = str(_ev_get_or_empty(evc, row8b[0])).strip_edges()
				if v8 != "" and not v8.is_valid_int() and not v8.is_valid_float():
					if not v8.contains("("):
						evc.set(row8b[0], "") ## 非法类型屏蔽（清空=默认值）
	## 【m155 A8】保存时同时做可行性检查
	var compile_errs := 0
	var compile_first := ""
	for evc in events:
		var errs := evc.compile()
		if not errs.is_empty():
			compile_errs += 1
			if compile_first == "":
				compile_first = "%s: %s" % [evc.event_name, errs[0]]
	## ① 组装全量载荷
	var payload: Dictionary = _assemble_package_payload(fmt)
	## ② thxe 按 module_owner 分流：游戏数据(0)→同级 public.thxe；关卡数据(1)→目标关卡包
	if fmt == "thxe":
		var pub_pl: Dictionary = {}
		var lvl_pl: Dictionary = {}
		for fname0 in payload:
			if _file_module_owner(str(fname0)) == 0:
				pub_pl[fname0] = payload[fname0]
			else:
				lvl_pl[fname0] = payload[fname0]
		var meta_base := {
			"format": 2,
			"plugins": THXKit.scenario_cfg.get("plugin_enabled", {}),
			"module_owner": THXKit.scenario_cfg.get("module_owner", _MODULE_OWNER_DEFAULTS),
		}
		var lvl_meta := meta_base.duplicate()
		lvl_meta["role"] = "level"
		lvl_pl["manifest.json"] = JSON.stringify(lvl_meta, "\t").to_utf8_buffer()
		var pub_meta := meta_base.duplicate()
		pub_meta["role"] = "public"
		pub_pl["manifest.json"] = JSON.stringify(pub_meta, "\t").to_utf8_buffer()
		if not _write_signed_zip(path, fmt, lvl_pl):
			_set_status("保存关卡包失败：%s" % path)
			return
		var pub_out: String = path.get_base_dir().path_join("public.thxe")
		var pub_ok := _write_signed_zip(pub_out, fmt, pub_pl)
		_set_status("已按模块归属分流导出：关卡包(%d项)→%s｜共用包 public.thxe(%d项,%s)" % [
			lvl_pl.size() - 1, path.get_file(), pub_pl.size() - 1, "已同步" if pub_ok else "写入失败"])
	else:
		payload["manifest.json"] = JSON.stringify({
			"format": 2, "role": "project" if fmt == "thxp" else "mod",
			"plugins": THXKit.scenario_cfg.get("plugin_enabled", {}),
			"module_owner": THXKit.scenario_cfg.get("module_owner", _MODULE_OWNER_DEFAULTS),
		}, "\t").to_utf8_buffer()
		if not _write_signed_zip(path, fmt, payload):
			_set_status("保存失败：%s" % path)
			return
		var label := {"thxp": "工程", "thx": "拓展包", "thxe": "发布包"}.get(fmt, fmt)
		_set_status("已保存 .%s（%s·签名清单）：%s（%d事件 %d材质）" % [fmt, label, path, events.size(), GameGlobals.editor_textures.size()])
	if compile_errs > 0:
		_set_status("⚠ 可行性检查：%d 个事件表达式有错（首个=%s）——已保存但请修正" % [compile_errs, compile_first])
	else:
		_set_status("✓ 可行性检查：%d 事件全部编译通过" % events.size())

func _load_package(path: String, assume_ok: bool = false) -> bool:
	## 【m167】.thx 双态分流：THX1 代码态=并入工作集（作者批复）；PK zip=旧包态照旧
	## 【m149 #7】打开校验：包 manifest.json 声明的启用插件 vs 当前启用——
	## 不符=自绘警告面板（仍要打开/取消）；assume_ok=警告后放行
	## 【0.0.9·装载+完整性校验（作者 20261111）】
	##   .thxe：**必须**带有效 manifest（不可修改）；.thx：有清单则校验，
	##   无清单=旧包兼容装载（告警）；校验失败一律拒载（防恶意代码注入）
	if path.to_lower().ends_with(".thx") and FileAccess.file_exists(path):
		var hf := FileAccess.open(path, FileAccess.READ)
		if hf != null:
			var hb := hf.get_buffer(2)
			hf.close()
			if not (hb.size() >= 2 and hb[0] == 0x50 and hb[1] == 0x4B):
				_import_thx_code(path)
				return true
	var zr := ZIPReader.new()
	if zr.open(path) != OK:
		_set_status("读取失败：%s" % path)
		return false
	var files := zr.get_files()
	var has_manifest := files.has("manifest.txt")
	var manifest := ""
	var expect := {} ## 文件名 → 期望哈希
	if has_manifest:
		manifest = zr.read_file("manifest.txt").get_string_from_utf8()
		for line in manifest.split("\n"):
			var l := line.strip_edges()
			if l.begins_with("##") or l == "":
				continue
			var parts := l.split("  ", false)
			if parts.size() == 2:
				expect[parts[1]] = parts[0]
	if not has_manifest and path.ends_with(".thxe"):
		zr.close()
		_set_status("拒载：发布包缺少完整性清单（manifest.txt）——%s" % path)
		return false
	## 【m149 #7】插件需求比对（项目文件自报 manifest.json.plugins）
	if files.has("manifest.json") and not assume_ok:
		var need: Variant = JSON.parse_string(zr.read_file("manifest.json").get_string_from_utf8())
		if need is Dictionary:
			var req: Dictionary = (need as Dictionary).get("plugins", {})
			var missing: Array[String] = []
			var off_ids: Dictionary = THXKit.scenario_cfg.get("plugin_enabled", {})
			for pid in req.keys():
				if bool(req[pid]) and off_ids.get(str(pid), true) == false:
					missing.append(str(pid))
			if not missing.is_empty():
				zr.close()
				_warn_pkg_plugins(path, missing)
				return false
	## 逐文件复算（有清单时）
	if has_manifest:
		for f in files:
			if f == "manifest.txt" or f.ends_with("/"):
				continue ## manifest 自身+目录条目不参与校验
			var h := HashingContext.new()
			h.start(HashingContext.HASH_SHA256)
			h.update(zr.read_file(f))
			var got := h.finish().hex_encode()
			if not expect.has(f) or expect[f] != got:
				push_warning("[SIG调试] f=%s got=%s expect=%s 清单行数=%d" % [f, got, str(expect.get(f, "缺失")), expect.size()])
			if not expect.has(f) or expect[f] != got:
				zr.close()
				_set_status("拒载：完整性校验失败（%s 与签名清单不符）——文件可能被修改" % f)
				return false
	_set_events(DanmakuEventData.parse_csv_text(""))
	var imported := 0
	GameGlobals.editor_timelines = [] ## 打开新包 → 时间轴以包内容为准
	GameGlobals.editor_clips = [] ## 【m86】片段以包内容为准
	var chara_rows := 0
	var priv_rows := 0
	for f in files:
		if f.begins_with("danmaku_event") and f.ends_with(".csv"):
			events.append_array(DanmakuEventData.parse_csv_text(zr.read_file(f).get_string_from_utf8()))
		elif f == "danmaku_clip.csv":
			GameGlobals.editor_clips = ClipData.parse_csv(zr.read_file(f).get_string_from_utf8()) ## 【m86】
		elif f == "danmaku/spell.csv":
			GameGlobals.editor_spells = SpellData.parse_csv(zr.read_file(f).get_string_from_utf8()) ## 【m86 补缺口】包保存了 spell.csv 但装载从未恢复
		elif f.begins_with("texture/"):
			var tex_name := f.get_file().get_basename()
			if DanmakuTex.load_from_bytes(tex_name, zr.read_file(f)):
				GameGlobals.editor_textures[tex_name] = zr.read_file(f)
				imported += 1
		elif f.begins_with("danmaku/") and f.ends_with(".gd"):
			var text := zr.read_file(f).get_string_from_utf8()
			if TimelineData.is_timeline_gd(text):
				GameGlobals.editor_timelines.append(TimelineData.parse_gd(text))
		elif f == "characters.csv":
			chara_rows = CharaDB.import_csv_text(zr.read_file(f).get_string_from_utf8(), "chara")
		elif f == "privates.csv":
			priv_rows = CharaDB.import_csv_text(zr.read_file(f).get_string_from_utf8(), "privates")
	zr.close()
	for ev in events:
		ev.compile()
	_refresh_list()
	if not events.is_empty():
		_select(0)
	_set_status("已读取：%d事件 %d材质 角色+%d 杂兵+%d" % [events.size(), imported, chara_rows, priv_rows])
	return true

## =============================================================
## 【m153 #9/#10 两层重构（Penpot 板04 权威）】中央=顺序块链（章间连接可视化
## ——关卡级只放链编排+行为检测摘要）；右坞=章节属性专用控件（下拉/勾选/数字/
## 表达式框/chars 行编辑器——章节级内容交章节设置）。
## =============================================================
var _chain_cv = null
var _ci2_grid: GridContainer = null
var _ci2_chars: VBoxContainer = null
const _CH_ENUMS := {"transition": ["next", "continue"], "loop": ["", "flow", "trigged", "slug", "loop"]}

func _build_chain_page() -> Control:
	var v := VBoxContainer.new()
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var cc_cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/chain_canvas.gd")
	_chain_cv = cc_cls.new()
	_chain_cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chain_cv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chain_cv.custom_minimum_size = Vector2(0, 260)
	_chain_cv.set_rows(_ch_rows)
	_chain_cv.chapter_picked.connect(_chain_on_pick)
	sc.add_child(_chain_cv)
	if _fr_rows.is_empty():
		pass
	var atools := HBoxContainer.new()
	atools.add_theme_constant_override("separation", 4)
	v.add_child(atools)
	var pvb := Button.new()
	pvb.text = "▶ 章节运行预览"
	pvb.focus_mode = Control.FOCUS_NONE
	pvb.pressed.connect(_open_chapter_preview)
	atools.add_child(pvb)
	var jk := Button.new()
	jk.text = "⚙ 生成自机狙测试章"
	jk.focus_mode = Control.FOCUS_NONE
	jk.tooltip_text = "仿东方习惯的测试章节（后置——A7 预览 v2 修复后再启用验证）：clip_jike_test 挂 chapter_jike_test@30/150" ## 测试章按钮后置提示（作者令：移到后面——新 UI 未完善）
	jk.pressed.connect(_gen_jike_test)
	atools.add_child(jk)
	var cthx := Button.new()
	cthx.text = "💾 导出章节 .thx"
	cthx.focus_mode = Control.FOCUS_NONE
	cthx.tooltip_text = "章节链保存为 .thx 资源（thxp/thxe 下属文件——含 chapters.csv+所依赖片段/事件，SHA-256 签名）；他人的可直接被「打开」载入合并" ## 【m165 作者令：章节也保存为 .thx 资源】
	cthx.pressed.connect(func():
		_pending_action = "save_thx"
		_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_file_dialog.filters = PackedStringArray(["*.thx ; THX拓展包(章节链+弹幕各类)"])
		_file_dialog.current_dir = ProjectSettings.globalize_path(THXKit.PROJECTS_DIR)
		_file_dialog.popup_centered(Vector2i(900, 600)))
	atools.add_child(cthx)
	v.add_child(_shell_cls_v2.make_label("章块=章节（底色 next=青/continue=灰）｜goto/skip=块间标注（条件表达式）｜点选章块→右坞章节属性", true, 10))
	return v

func _chain_on_pick(ri: int) -> void:
	if _chap_insp_pick != null and ri >= 0 and ri < _chap_insp_pick.item_count:
		_chap_insp_pick.select(ri)
		_refresh_chap_fields()
	_refresh_ci2()
	## 【m198 作者令】关卡态单击选中章→底坞时间轴=该章单章视图（章节不横排摆放）
	if _tl_canvas != null and not bool(_tl_canvas.edit_mode) and _tl_canvas.has_method("set_view_ri"):
		_tl_canvas.set_view_ri(ri)

func _build_chapter_insp2() -> Control:
	## 【m153 #10 板04 右坞权威】章节属性专用控件版
	var v := VBoxContainer.new()
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	_chap_insp_pick = OptionButton.new()
	for i in _ch_rows.size():
		_chap_insp_pick.add_item("%s（%s）" % [_ch_rows[i].get("name", ""), _ch_rows[i].get("id", "")])
	_chap_insp_pick.item_selected.connect(_chap_insp_changed)
	v.add_child(_chap_insp_pick)
	if _chap_insp_pick.item_count > 0:
		_chap_insp_pick.select(0) ## 【m153】默认选中首章（旧版同款——否则 _refresh_ci2 ri=-1 空面板）
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var g := GridContainer.new()
	g.name = "CI2Fields"
	g.columns = 2
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 10)
	sc.add_child(g)
	_ci2_grid = g
	v.add_child(_shell_cls_v2.make_label("接续/循环=下拉｜道中boss=勾选｜goto/skip=条件表达式（章ID|条件）——章节页「保存」后落盘", true, 10))
	_refresh_ci2()
	return v

func _refresh_ci2() -> void:
	if _ci2_grid == null:
		return
	## 【m184 合并自愈】章检查器并入 clip 坍=坞首建可早于章数据到位（此时 pick 空
	## 无选中→永远"无章节"）——pick 条目与章集不同步时先重建并选中（_tl_sync_rows
	## 同款语义搬入——刷新自足，不依赖调用方先跑同步）
	if _chap_insp_pick != null and _chap_insp_pick.item_count != _ch_rows.size():
		_chap_insp_pick.clear()
		for i in _ch_rows.size():
			_chap_insp_pick.add_item("%s（%s）" % [_ch_rows[i].get("name", ""), _ch_rows[i].get("id", "")])
		_chap_insp_pick.select(_ch_rows.size() - 1)
	var ri: int = _chap_insp_pick.selected if _chap_insp_pick != null and _chap_insp_pick.item_count > 0 else -1
	for c in _ci2_grid.get_children():
		_ci2_grid.remove_child(c)
	if ri < 0 or ri >= _ch_rows.size():
		_ci2_grid.add_child(_shell_cls_v2.make_label("（无章节——块链＋新建章节后可选）", true, 11))
		return
	var row: Dictionary = _ch_rows[ri]
	## 只读 id
	_ci2_grid.add_child(_shell_cls_v2.make_label("ID", true, 11))
	_ci2_grid.add_child(_shell_cls_v2.make_label(str(row.get("id", "")), false, 11))
	## 名称
	_ci2_grid.add_child(_shell_cls_v2.make_label("名称", true, 11))
	_ci2_name_e = LineEdit.new()
	_ci2_name_e.text = str(row.get("name", ""))
	_ci2_name_e.text_submitted.connect(func(t: String): _ci2_save(ri, "name", t))
	_ci2_name_e.focus_exited.connect(func(): _ci2_save(ri, "name", _ci2_name_e.text))
	_ci2_grid.add_child(_ci2_name_e)
	## 枚举：transition/loop
	for col in ["transition", "loop"]:
		_ci2_grid.add_child(_shell_cls_v2.make_label({"transition": "接续 transition", "loop": "循环 loop"}[col], true, 11))
		var ob := OptionButton.new()
		for opt in _CH_ENUMS[col]:
			ob.add_item(opt if opt != "" else "（无）")
		var cur := str(row.get(col, "next" if col == "transition" else ""))
		var ci: int = _CH_ENUMS[col].find(cur)
		ob.select(ci if ci >= 0 else 0)
		ob.item_selected.connect(func(idx: int): _ci2_save(ri, col, _CH_ENUMS[col][idx]))
		_ci2_grid.add_child(ob)
	## order=数字
	_ci2_grid.add_child(_shell_cls_v2.make_label("流转序 order", true, 11))
	_ci2_order_s = SpinBox.new()
	_ci2_order_s.min_value = 0
	_ci2_order_s.max_value = 999
	_ci2_order_s.value = str(row.get("order", "1")).to_int() if str(row.get("order", "")).is_valid_int() else 1
	_ci2_order_s.value_changed.connect(func(val: float): _ci2_save(ri, "order", str(int(val))))
	_ci2_grid.add_child(_ci2_order_s)
	## midboss=勾选
	_ci2_grid.add_child(_shell_cls_v2.make_label("道中boss midboss", true, 11))
	var cb := CheckBox.new()
	cb.button_pressed = str(row.get("midboss", "")) != "" and str(row.get("midboss", "")) != "0"
	cb.toggled.connect(func(on: bool): _ci2_save(ri, "midboss", "1" if on else ""))
	_ci2_grid.add_child(cb)
	## enemypcs=数字
	_ci2_grid.add_child(_shell_cls_v2.make_label("出场数 enemypcs", true, 11))
	var ep := SpinBox.new()
	ep.min_value = 0
	ep.max_value = 99
	ep.value = str(row.get("enemypcs", "")).to_int() if str(row.get("enemypcs", "")).is_valid_int() else 0
	ep.value_changed.connect(func(val: float): _ci2_save(ri, "enemypcs", str(int(val)) if int(val) > 0 else ""))
	_ci2_grid.add_child(ep)
	## goto/skip=表达式框（保留文本——条件表达式）
	for col2 in [["goto", "跳转 goto"], ["skip", "跳过 skip"]]:
		_ci2_grid.add_child(_shell_cls_v2.make_label(col2[1], true, 11))
		var le := LineEdit.new()
		le.text = str(row.get(col2[0], ""))
		le.placeholder_text = "章ID|条件（如 章05|hit==0）"
		le.text_submitted.connect(func(t2: String): _ci2_save(ri, col2[0], t2))
		le.focus_exited.connect(func(): _ci2_save(ri, col2[0], le.text))
		_ci2_grid.add_child(le)
	## select/fix=文本（并列/混合定位器）
	for col3 in [["select", "抉择 select"], ["fix", "混合 fix"]]:
		_ci2_grid.add_child(_shell_cls_v2.make_label(col3[1], true, 11))
		var le2 := LineEdit.new()
		le2.text = str(row.get(col3[0], ""))
		le2.text_submitted.connect(func(t3: String): _ci2_save(ri, col3[0], t3))
		le2.focus_exited.connect(func(): _ci2_save(ri, col3[0], le2.text))
		_ci2_grid.add_child(le2)
	## 音乐/背景（专用选择器=余项待办——本轮文本+标签）
	for col4 in [["music_plan", "音乐方案（loop:120,240…）"], ["music_track", "音乐轨名"], ["music_start", "音乐起始"], ["background", "背景画面（.ogv/.png）"]]:
		_ci2_grid.add_child(_shell_cls_v2.make_label(col4[1], true, 11))
		var le3 := LineEdit.new()
		le3.text = str(row.get(col4[0], ""))
		le3.text_submitted.connect(func(t4: String): _ci2_save(ri, col4[0], t4))
		le3.focus_exited.connect(func(): _ci2_save(ri, col4[0], le3.text))
		_ci2_grid.add_child(le3)
	## chars=行编辑器（#10 核心——名:进:出:x,y:运动 分列）
	_ci2_grid.add_child(_shell_cls_v2.make_label("角色出场条目 chars", true, 11))
	var cwrap := VBoxContainer.new()
	cwrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ci2_chars = cwrap
	_ci2_grid.add_child(cwrap)
	_refresh_ci2_chars(ri)
	_ci2_grid.add_child(_shell_cls_v2.make_label("", false, 8))
	var addc := Button.new()
	addc.text = "＋ 出场条目"
	addc.focus_mode = Control.FOCUS_NONE
	addc.pressed.connect(_chars_add_row.bind(ri))
	_ci2_grid.add_child(addc)
	## 其余文本字段（boss_data/moves/触发器入口）
	for col5 in [["boss_data", "boss 数据"], ["moves", "运动关键帧（菱形手柄=余项待办）"]]:
		_ci2_grid.add_child(_shell_cls_v2.make_label(col5[1], true, 11))
		var le4 := LineEdit.new()
		le4.text = str(row.get(col5[0], ""))
		le4.text_submitted.connect(func(t5: String): _ci2_save(ri, col5[0], t5))
		le4.focus_exited.connect(func(): _ci2_save(ri, col5[0], le4.text))
		_ci2_grid.add_child(le4)
	_ci2_grid.add_child(_shell_cls_v2.make_label("触发器", true, 11))
	var tb := Button.new()
	tb.text = "打开触发器折叠编辑器（章节数据页）"
	tb.focus_mode = Control.FOCUS_NONE
	tb.pressed.connect(func(): _ws_pick("chapter"))
	_ci2_grid.add_child(tb)

func _refresh_ci2_chars(ri: int) -> void:
	if _ci2_chars == null or ri < 0 or ri >= _ch_rows.size():
		return
	for c in _ci2_chars.get_children():
		_ci2_chars.remove_child(c)
	var raw := str(_ch_rows[ri].get("chars", ""))
	var lines := raw.split(";", false)
	if lines.is_empty():
		var none := Label.new()
		none.text = "（无出场条目——＋新增）"
		none.add_theme_font_size_override("font_size", 10)
		_ci2_chars.add_child(none)
	for li in lines.size():
		var parts := lines[li].strip_edges().split(":")
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 3)
		_ci2_chars.add_child(hb)
		var nm := LineEdit.new()
		nm.text = parts[0] if parts.size() > 0 else ""
		nm.custom_minimum_size = Vector2(90, 0)
		nm.placeholder_text = "角色名"
		nm.text_submitted.connect(func(t: String): _chars_cell(ri, li, 0, t))
		nm.focus_exited.connect(func(): _chars_cell(ri, li, 0, nm.text))
		hb.add_child(nm)
		var ein := SpinBox.new()
		ein.min_value = 0
		ein.max_value = 99999
		ein.value = parts[1].to_float() if parts.size() > 1 and parts[1].is_valid_int() else 0
		ein.custom_minimum_size = Vector2(84, 0)
		ein.suffix = "进"
		ein.value_changed.connect(func(val: float): _chars_cell(ri, li, 1, str(int(val))))
		hb.add_child(ein)
		var eout := SpinBox.new()
		eout.min_value = 0
		eout.max_value = 99999
		eout.value = parts[2].to_float() if parts.size() > 2 and parts[2].is_valid_int() else 300
		eout.custom_minimum_size = Vector2(84, 0)
		eout.suffix = "出"
		eout.value_changed.connect(func(val: float): _chars_cell(ri, li, 2, str(int(val))))
		hb.add_child(eout)
		var xy := LineEdit.new()
		xy.text = parts[3] if parts.size() > 3 else ""
		xy.custom_minimum_size = Vector2(80, 0)
		xy.placeholder_text = "x,y"
		xy.text_submitted.connect(func(t: String): _chars_cell(ri, li, 3, t))
		xy.focus_exited.connect(func(): _chars_cell(ri, li, 3, xy.text))
		hb.add_child(xy)
		var mv := LineEdit.new()
		mv.text = parts[4] if parts.size() > 4 else ""
		mv.custom_minimum_size = Vector2(90, 0)
		mv.placeholder_text = "运动"
		mv.text_submitted.connect(func(t: String): _chars_cell(ri, li, 4, t))
		mv.focus_exited.connect(func(): _chars_cell(ri, li, 4, mv.text))
		hb.add_child(mv)
		var del := Button.new()
		del.text = "✕"
		del.focus_mode = Control.FOCUS_NONE
		del.pressed.connect(_chars_del_row.bind(ri, li))
		hb.add_child(del)

func _chars_cell(ri: int, li: int, cell: int, val: String) -> void:
	if ri < 0 or ri >= _ch_rows.size():
		return
	var lines := str(_ch_rows[ri].get("chars", "")).split(";", false)
	if li >= lines.size():
		return
	var parts := lines[li].strip_edges().split(":")
	while parts.size() < 5:
		parts.append("")
	parts[cell] = val
	lines[li] = ":".join(parts)
	_ch_rows[ri]["chars"] = ";".join(lines)
	_ci2_chain_touch(ri, "chars")

func _chars_add_row(ri: int) -> void:
	if ri < 0 or ri >= _ch_rows.size():
		return
	var raw := str(_ch_rows[ri].get("chars", ""))
	_ch_rows[ri]["chars"] = (raw + ";" if raw != "" else "") + "新角色:0:300:200,200:"
	_refresh_ci2_chars(ri)
	_ci2_chain_touch(ri, "chars")

func _chars_del_row(ri: int, li: int) -> void:
	if ri < 0 or ri >= _ch_rows.size():
		return
	var lines := str(_ch_rows[ri].get("chars", "")).split(";", false)
	if li >= lines.size():
		return
	var kept: PackedStringArray = []
	for i in lines.size():
		if i != li:
			kept.append(lines[i])
	_ch_rows[ri]["chars"] = ";".join(kept)
	_refresh_ci2_chars(ri)
	_ci2_chain_touch(ri, "chars")

func _ci2_save(ri: int, col: String, val: String) -> void:
	if ri < 0 or ri >= _ch_rows.size():
		return
	if str(_ch_rows[ri].get(col, "")) == val:
		return
	_ch_rows[ri][col] = val
	_ci2_chain_touch(ri, col)

func _ci2_chain_touch(ri: int, col: String) -> void:
	## 写副本后联动：块链刷新+状态栏（章节页「保存」落盘）
	if _chain_cv != null:
		_chain_cv.set_rows(_ch_rows)
		_chain_cv.select(ri)
	_set_status("已写章节副本 %s.%s——章节页「保存」后落盘" % [_ch_rows[ri].get("id", ri), col])

var _ci2_name_e: LineEdit = null
var _ci2_order_s: SpinBox = null

func _warn_pkg_plugins(path: String, missing: Array[String]) -> void:
	## 【m149 #7】插件不符警告（自绘树内面板——编辑器嵌窗坑同族规避）
	var panel := PanelContainer.new()
	panel.name = "PkgPluginWarn"
	var wrap := MarginContainer.new()
	for m in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		wrap.add_theme_constant_override(m, 14)
	panel.add_child(wrap)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	wrap.add_child(box)
	var t := Label.new()
	t.text = "插件不匹配"
	t.add_theme_font_size_override("font_size", 18)
	box.add_child(t)
	var info := Label.new()
	info.text = "项目 %s 依赖以下已关闭的插件：\n　%s\n继续打开将缺少对应内容域功能（角色排布等）。" % [
		path.get_file(), "\n　".join(missing)]
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(380, 0)
	box.add_child(info)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	btns.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(btns)
	var go_b := Button.new()
	go_b.text = "仍要打开"
	go_b.pressed.connect(_pkg_warn_go.bind(panel, path)) ## 【多语句 lambda 禁区——抽方法范式】
	btns.add_child(go_b)
	var no_b := Button.new()
	no_b.text = "取消"
	no_b.pressed.connect(_pkg_warn_no.bind(panel))
	btns.add_child(no_b)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.reset_size()

func _pkg_warn_go(panel: Control, path: String) -> void:
	panel.queue_free()
	_load_package(path, true)

func _pkg_warn_no(panel: Control) -> void:
	panel.queue_free()
	_set_status("已取消打开（插件不匹配）")

func _import_texture(path: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		_set_status("材质导入失败")
		return
	var tex_name := path.get_file().get_basename()
	if DanmakuTex.load_from_bytes(tex_name, bytes):
		GameGlobals.editor_textures[tex_name] = bytes
		_set_status("已导入材质 %s（粒子=2的次方；激光=单像素线条）" % tex_name)
		if selected_idx >= 0:
			_build_tabs(events[selected_idx])
	else:
		_set_status("不是有效PNG")

## 【CSV 五路拆分（作者批复 2026-10-03）】加载：五份分表优先，旧单文件兼容
func _load_official_csv() -> void:
	_set_events(DanmakuEventData.parse_csv_text(""))
	var loaded := false
	for path in GameGlobals.OFFICIAL_EVENT_CSVS.values():
		if not FileAccess.file_exists(path):
			continue
		loaded = true
		events.append_array(DanmakuEventData.parse_csv_text(FileAccess.get_file_as_string(path)))
	if not loaded and FileAccess.file_exists(GameGlobals.OFFICIAL_EVENT_CSV):
		_set_events(DanmakuEventData.parse_csv_text(FileAccess.get_file_as_string(GameGlobals.OFFICIAL_EVENT_CSV)))
	for ev in events:
		ev.compile()

## 导出官方数据：按运行方式写五份分表（每表只含本类；旧单文件不再写）
## 【m91 合并落盘助手】现有部署行打底+工作项覆盖同名→写回（片段/符卡共用；
	## 空/未访问工作集不再清空部署数据——m89 事故的通用解）
func _merge_deploy_flow(path: String, parse_fn: Callable, save_fn: Callable, work: Array, name_of: Callable) -> void:
	var merged := {}
	if FileAccess.file_exists(path):
		for it in parse_fn.call(FileAccess.get_file_as_string(path)):
			merged[name_of.call(it)] = it
	for it in work:
		merged[name_of.call(it)] = it
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(save_fn.call(merged.values()))
		f.close()

func _deploy_base_dir() -> String:
	if GameGlobals.OFFICIAL_EVENT_CSVS.is_empty():
		return ""
	return String(GameGlobals.OFFICIAL_EVENT_CSVS.values()[0]).get_base_dir()

func _on_export_official() -> void:
	if not ContentFS.official_write_allowed():
		_set_status("探针语境：不写回官方数据（ContentFS.probe_official_write_guard）")
		return ## 【m204 探针隔离】探针实例化的编辑器不导出官方表（要验证写回链的探针自行关守卫+沙箱）
	_draft_stash() ## 【draft 20261025d】导出前暂存修改前内容
	_collect_form()
	var written := 0
	for tag: String in GameGlobals.OFFICIAL_EVENT_CSVS:
		var rows: Array[DanmakuEventData] = []
		for ev in events:
			if ev.tag == tag:
				ev.sanitize_for_tag() ## 分表前清除其它运动方式的专属参数（批复 20261019）
				rows.append(ev)
		## 【m129c 两键拆分（作者裁定"保存官方数据=保存项目原位"）】写点走
		## ContentFS（双环境语义自动正确：开发=content_root()=项目根=基线
		## 原位；发布=exe 同级 content/）
		var wrel := String(GameGlobals.OFFICIAL_EVENT_CSVS[tag]).trim_prefix("res://")
		if not ContentFS.write_text(wrel, DanmakuEventData.build_csv(rows)):
			_set_status("导出失败：content/ 不可写（%s）" % ContentFS.content_root())
			return
		written += rows.size()
	## 【m86 片段】【m89 合并语义（作者实测 20261118：未进片段页导出=空工作集
	## 覆盖部署文件=13 片段被清空）】导出=现有部署行打底+工作集覆盖同名——
	## 未访问页面/空工作集不再清空部署数据。spell.csv 同法（工作集符卡落盘）。
	if not GameGlobals.OFFICIAL_EVENT_CSVS.is_empty():
		## 【m129c】base=content_root()/gameAssetBase（双环境：开发=项目根原位/
		## 发布=exe 同级 content/——_merge_deploy_flow FileAccess 吃绝对路径）
		var base: String = ContentFS.content_root().path_join("gameAssetBase")
		## —— 片段合并导出（m91 助手化）——
		_merge_deploy_flow(base.path_join("danmaku_clip.csv"),
			ClipData.parse_csv, ClipData.save_csv, GameGlobals.editor_clips,
			func(cd0): return cd0.clip_name)
		for cd2 in GameGlobals.editor_clips:
			THXKit.clips[cd2.clip_name] = cd2
		## —— 符卡合并导出（m91 助手化）——
		_merge_deploy_flow(base.path_join("spell.csv"),
			SpellData.parse_csv, SpellData.save_csv, GameGlobals.editor_spells,
			func(sp0): return sp0.spell_name)
		for sp2 in GameGlobals.editor_spells:
			THXKit.spell_cards[sp2.spell_name] = sp2
	var copied := 0
	for tex_name in GameGlobals.editor_textures:
		var src := _texture_cache_path(tex_name)
		## 【m129d】拷贝目标=content_root()（发布=content/ 外置——DanmakuTex
		## ContentFS 扫描同源；开发=项目根官方库原位=原语义）
		var dst: String = ContentFS.content_root().path_join("gameAssetBase/shooting/danmaku16pxs").path_join("%s.png" % tex_name)
		if FileAccess.file_exists(src) and DirAccess.copy_absolute(ProjectSettings.globalize_path(src), dst) == OK:
			copied += 1
	GameGlobals.reload_official()
	_set_status("已导出为官方数据：%d事件 + %d材质（运行时官方池已刷新）" % [events.size(), copied])
	## 【m69 作者实测】部署项目=tab 内核配置随导出落盘（此前只写 CSV——
	## 消弹域勾选等改动重启即丢）→ gameAssetBase/thx_kernel_cfg.json，
	## kit.gd 启动回读合并（编辑器 tab 与运行时共同生效）
	## 【m129 B3 收口③】内核配置写 content/（与官方数据同源——发布环境=外置可改）
	if ContentFS.write_json("gameAssetBase/thx_kernel_cfg.json", THXKit.scenario_cfg):
		_set_status("已导出为官方数据 + 内核配置 content/（%d 项）" % THXKit.scenario_cfg.size())
	else:
		_set_status("内核配置写 content/ 失败（不可写）")

## =============================================================
## 【m129d 全树 thxe（作者 m129c 裁定"导出=把官方数据全部打包成游戏数据
## 文件，整个目录树解压在游戏导出 exe 同级被 exe 读取"）】
## 成员=ContentFS 相对路径（gameAssetBase/...、Players/...、music/...）——
## ContentFS.resolve 的 thxe 层按相对路径命中。采集规则与 Tools/
## export_content.py 同源（后缀白名单+开发态目录排除）；引用态（content/
## 散装）与压缩包态（thxe）可并存，散装优先。
## =============================================================
const _THXE_TREE_INCLUDE := [
	["gameAssetBase", ["csv", "gd", "txt", "json", "png", "PNG", "bmp", "BMP", "ico", "cur", "wav", "ogg", "ogv", "mid"]],
	["Players", ["png", "PNG"]],
	["addons/thxgamekit/music", ["ogg", "wav", "OGG", "WAV"]],
	["mods", ["thx", "thxp", "thxe"]],
]

func _save_official_thxe(path: String) -> void:
	if path.get_file().get_basename().to_lower() == "public":
		_set_status("拒存：public 为共用数据保留名（public.thxe）——请选择其他关卡包名，共用包会自动同步生成")
		return
	var root: String = ContentFS.content_root()
	var exclude_dirs := {".godot": true, "aiTest": true, "调试数据": true, "__pycache__": true}
	var files: Array[String] = []
	for item in _THXE_TREE_INCLUDE:
		var sub: String = root.path_join(item[0])
		if DirAccess.dir_exists_absolute(sub):
			_walk_collect(sub, item[1], exclude_dirs, files)
	if files.is_empty():
		_set_status("导出取消：content 无可打包数据（%s）" % root)
		return
	files.sort()
	## 【m164 A9 分流】按模块归属将全树文件分流到 public.thxe（游戏数据）与关卡包（关卡数据）
	var pub_files: Array[String] = []
	var lvl_files: Array[String] = []
	for fp in files:
		var rel0: String = fp.substr(root.length()).replace("\\", "/").trim_prefix("/")
		if _file_module_owner(rel0) == 0:
			pub_files.append(fp)
		else:
			lvl_files.append(fp)
	var meta_common := {
		"format": 2,
		"plugins": THXKit.scenario_cfg.get("plugin_enabled", {}),
		"module_owner": THXKit.scenario_cfg.get("module_owner", _MODULE_OWNER_DEFAULTS),
	}
	var n_lvl := _pack_tree_thxe(path, root, lvl_files, "level", meta_common)
	var pub_path: String = path.get_base_dir().path_join("public.thxe")
	var n_pub := _pack_tree_thxe(pub_path, root, pub_files, "public", meta_common)
	if n_lvl < 0 or n_pub < 0:
		_set_status("thxe 导出失败（检查目录可写权限）：%s" % path)
		return
	_set_status("已按模块归属分流导出全树包：关卡包(%d件)→%s｜共用包 public.thxe(%d件)" % [n_lvl, path.get_file(), n_pub])

func _pack_tree_thxe(out_path: String, root: String, files: Array[String], role: String, meta_base: Dictionary) -> int:
	var zp := ZIPPacker.new()
	if zp.open(out_path, ZIPPacker.ZipAppend.APPEND_CREATE) != OK:
		return -1
	var n := 0
	for fp in files:
		var fb := FileAccess.open(fp, FileAccess.READ)
		if fb == null:
			continue
		var rel: String = fp.substr(root.length()).replace("\\", "/").trim_prefix("/")
		zp.start_file(rel)
		zp.write_file(fb.get_buffer(fb.get_length()))
		zp.close_file()
		fb.close()
		n += 1
	var meta := meta_base.duplicate()
	meta["role"] = role
	zp.start_file("manifest.json")
	zp.write_file(JSON.stringify(meta, "\t").to_utf8_buffer())
	zp.close_file()
	zp.start_file("manifest.txt")
	zp.write_file(("THX full-tree game data package (%s)\nfiles=%d\ncreated=%s\n" % [role, n, Time.get_datetime_string_from_system()]).to_utf8_buffer())
	zp.close_file()
	zp.close()
	return n

## 全树采集递归（_save_official_thxe 用——后缀白名单+开发态目录排除）
func _walk_collect(dir_path: String, exts: Array, exclude_dirs: Dictionary, out: Array[String]) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var f := da.get_next()
	while f != "":
		var full: String = dir_path.path_join(f)
		if da.current_is_dir():
			if not exclude_dirs.has(f) and not f.begins_with("."):
				_walk_collect(full, exts, exclude_dirs, out)
		else:
			for e in exts:
				if f.ends_with("." + e):
					out.append(full)
					break
		f = da.get_next()
	da.list_dir_end()

func _texture_cache_path(tex_name: String) -> String:
	var p := "user://editor_textures/%s.png" % tex_name
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://editor_textures"))
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f != null:
		f.store_buffer(GameGlobals.editor_textures[tex_name])
		f.close()
	return p

## 生成 danmaku/(事件名).gd 描述文件
func _gen_event_gd(ev: DanmakuEventData) -> String:
	var lines: Array[String] = []
	lines.append("## %s —— 弹幕编辑器自动生成（THX075）" % ev.event_name)
	lines.append("## 数值数据源：danmaku_event.csv 同名行；本文件为参数描述。")
	lines.append("extends RefCounted")
	var all_keys := ["event_name","owner","tag","texture","dmg","dmg_mode","range_frames",
		"repeat_time","repeat_freq","is_cannon","rate","pattern","x_offset","y_offset","speed","x","y",
		"rotate_range","rotate_div","rotate_rate","rotate_offset","rotate_sequence",
		"rotate_pingpong","rotate_delay",
		"func_expr","alarm","laser_n_step","targe","acc","turn_arg","speed_max","lost_max","lost_min",
		"lost_if","explode_condit","release_condit","explode","release","can_destroy"]
	for k in all_keys:
		var v = ev.get(k)
		if k in ["rate", "pattern"]:
			v = v if ev.get(k + "_specified") else "(未启用)"
		lines.append("# %s = %s" % [k, str(v)])
	return "\n".join(lines) + "\n"

## =============================================================
## 试炼场 / 工具浮窗
## =============================================================
func _on_preview() -> void:
	_collect_form()
	var errs_all: Array[String] = []
	for ev in events:
		errs_all.append_array(ev.compile())
	GameGlobals.editor_events = events
	GameGlobals.preview_event_name = events[selected_idx].event_name if selected_idx >= 0 and selected_idx < events.size() else "demo_aimed"
	GameGlobals.arena_mode = "preview"
	## 【0.0.9·预览】试炼场=**子窗口**（20261114 终版）：不切场景、不换主窗——
	## 窗口随编辑器进程走；"退出试炼场"=关窗回编辑器（trial_ground 侧路由）
	var tw := Window.new()
	tw.title = "试炼场 — THXGameKit"
	tw.size = Vector2i(560, 560)
	var tg := Node2D.new()
	## 【kpath 20261114】内核逻辑路径→实际挂载点（th75 宿主下裸路径=脚本加载失败）
	tg.set_script(load(THXKit.kpath("res://addons/thx_gamekit/editor/trial_ground.gd")))
	tw.add_child(tg)
	add_child(tw)
	tw.show()
	tw.close_requested.connect(func(): tw.queue_free())

## =============================================================
## 运算/参数引入工具浮窗（作者图示重做 2026-10-04）：
##   搜索栏下方一个**选栏**：变量引用 / 算数方法 / godot原生拓展运算
##   列表**单击** = 参数组件化构建（每个参数按类型给 输入框/选框，右侧提示参数名）
##   列表**双击** = 旧式整串插入（全角引号+注释，作者保留）
##   「变量引用」的参数是选框：gettarget(gettarget系变量下拉)、getchara(...)、getfield(...)
##   顶部另有 置顶 与 既有搜索；不再有"自引用勾选"（作者明示废除）
## =============================================================
const VAR_SYSTEMS := {
	"gettarget": {"desc": "目标角色参数（对发射点定值）",
		"params": ["x", "y", "d", "ap", "pp", "normal", "hpweapon", "hpbody", "hpmove"]},
	"getchara": {"desc": "发射者自身参数",
		"params": ["x", "y", "ap", "pp", "normal"]},
	"getfield": {"desc": "场地参数",
		"params": ["t", "phase"]},
}
## 【语义修订 20261015（弹幕编辑器-新）】弹幕在运行时返回的变量——
## 可在弹幕参数（运动表达式等）中引用；只读、不可手动设定。
## 原"弹幕自变量"表述有歧义，此处按新语义列出。
const RUNTIME_VARS := [
	{"name": "t", "desc": "时间：弹幕从开始到现在经过的帧数（只读）"},
	{"name": "t_r", "desc": "预警期时间比：t/alarm（瞬时类，只读）"},
	{"name": "rate_roll", "desc": "概率骰子结果：本次发射的概率骰（只读）"},
	{"name": "pattern_roll", "desc": "规律时序结果：规律累加值（只读）"},
	{"name": "rotate_id", "desc": "旋转副本标号：时序方式排序，首副本=0（只读）"},
	{"name": "r0", "desc": "出生随机数0（0~2π，只读）"},
	{"name": "r1", "desc": "出生随机数1（0~2π，只读）"},
	{"name": "n", "desc": "遍历换元（瞬时类 n(k) 采样，只读）"},
	{"name": "wpcs", "desc": "火力点侧面序号（从里到外，只读）"},
	{"name": "to_c", "desc": "快机系数：快机=1 否则=0（只读）"},
	{"name": "main_lr", "desc": "主机侧边系数：左-1/右1/中0（只读）"},
	{"name": "sub_lr", "desc": "僚机侧边系数：左-1/右1/中0（只读）"},
]
const OP_TOOLS := [
	{"name": "abs", "cat": "算数方法", "params": ["数值"], "desc": "绝对值"},
	{"name": "min", "cat": "算数方法", "params": ["数字1", "数字2"], "desc": "最小值（可连写）"},
	{"name": "max", "cat": "算数方法", "params": ["数字1", "数字2"], "desc": "最大值（可连写）"},
	{"name": "log", "cat": "算数方法", "params": ["底数", "真数"], "desc": "对数"},
	{"name": "sin", "cat": "算数方法", "params": ["弧度"], "desc": "正弦"},
	{"name": "cos", "cat": "算数方法", "params": ["弧度"], "desc": "余弦"},
	{"name": "atan2", "cat": "算数方法", "params": ["y", "x"], "desc": "反正切"},
	{"name": "sqrt", "cat": "算数方法", "params": ["数值"], "desc": "平方根"},
	{"name": "floor", "cat": "算数方法", "params": ["数值"], "desc": "去尾（[[x]]）"},
	{"name": "ceil", "cat": "算数方法", "params": ["数值"], "desc": "进位"},
	{"name": "ave", "cat": "算数方法", "params": ["数字1", "数字2", "数字3（若有）"], "desc": "平均值（翻译为 (a+b(+c))/n）"},
	{"name": "pow", "cat": "godot原生拓展运算", "params": ["底", "指数"], "desc": "次方"},
	{"name": "lerp", "cat": "godot原生拓展运算", "params": ["自", "到", "比例"], "desc": "线性插值"},
	{"name": "clampf", "cat": "godot原生拓展运算", "params": ["值", "最小", "最大"], "desc": "区间钳制"},
	{"name": "wrapf", "cat": "godot原生拓展运算", "params": ["值", "下界", "上界"], "desc": "区间回绕"},
	{"name": "posmod", "cat": "godot原生拓展运算", "params": ["被除", "除"], "desc": "正模"},
]
const TOOL_CATS := ["变量引用", "运行时返回变量", "算数方法", "godot原生拓展运算"]

func _show_tool_popup(is_vars: bool, target: LineEdit = null, domain: String = "") -> void:
	if target != null:
		_expr_insert_target = target
	if _tool_popup != null:
		_tool_popup.queue_free()
	_tool_popup = PopupPanel.new()
	_dialog_reparent(_tool_popup)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(560, 420)
	_tool_popup.add_child(box)
	## 分类选栏（搜索栏下方——作者图示）
	var cat_o := OptionButton.new()
	for c in TOOL_CATS:
		cat_o.add_item(c)
	cat_o.select(1 if not is_vars else 0)
	box.add_child(cat_o)
	## 组件化构建区（单击列表条目时填充）
	var search := LineEdit.new()
	search.placeholder_text = "搜索…"
	box.add_child(search)
	var build_row := HBoxContainer.new()
	box.add_child(build_row)
	var build_hint := Label.new()
	build_hint.text = "单击条目 → 此处组装参数组件；双击条目 → 旧式整串插入"
	box.add_child(build_hint)
	var list := ItemList.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(list)
	var build_box2 := HBoxContainer.new()
	box.add_child(build_box2)
	var insert_btn := Button.new()
	insert_btn.text = "插入"
	box.add_child(insert_btn)
	var pin_btn := Button.new()
	pin_btn.text = "置顶选中"
	box.add_child(pin_btn)
	var close := Button.new()
	close.text = "关闭"
	box.add_child(close)
	close.pressed.connect(func(): _tool_popup.queue_free()) ## 【N14】关闭即释放

	## 【修复 20261025e】GDScript lambda 按值捕获局部变量——current_build 重绑定
	## 只改自身副本，插入按钮 lambda 永远见创建时空值（"请先单击"恒现根因）→成员共享
	_tool_build.clear()
	_tool_widgets.clear()
	var current_build := _tool_build
	var widgets := _tool_widgets

	var refresh := func(q: String):
		list.clear()
		var cat: String = TOOL_CATS[cat_o.selected]
		var items: Array = []
		if cat == "变量引用":
			for sys_name in VAR_SYSTEMS:
				items.append({"name": sys_name, "desc": VAR_SYSTEMS[sys_name]["desc"]})
		elif cat == "运行时返回变量":
			for item in RUNTIME_VARS:
				items.append(item)
		else:
			for item in OP_TOOLS:
				if item["cat"] == cat:
					items.append(item)
		var pinned: Array = []
		var normal: Array = []
		for item in items:
			if _tool_pinned.has(item["name"]):
				pinned.append(item)
			else:
				normal.append(item)
		for item in pinned + normal:
			var nm: String = item["name"]
			if q.is_empty() or nm.contains(q) or String(item["desc"]).contains(q):
				var idx := list.add_item("%s%s —— %s" % ["★" if _tool_pinned.has(nm) else "", nm, item["desc"]])
				list.set_item_metadata(idx, item)

	## 单击：组件化构建（每个参数按类型给 输入框/选框）
	var on_selected := func(i: int):
		for c in build_row.get_children():
			c.queue_free()
		for c in build_box2.get_children():
			c.queue_free()
		widgets.clear()
		var item: Dictionary = list.get_item_metadata(i)
		var nm: String = item["name"]
		current_build.clear()
		current_build.merge(item)
		if cat_o.selected == 0: ## 变量引用：gettarget( [选框] )
			var lbl := Label.new()
			lbl.text = nm + "( "
			build_row.add_child(lbl)
			var o := OptionButton.new()
			for p2 in VAR_SYSTEMS[nm]["params"]:
				o.add_item(p2)
			o.select(0) ## 【修复 20261025f】默认选中首项——原无默认值，未手点时 get_selected_item 恒空
			build_row.add_child(o)
			var lbl2 := Label.new()
			lbl2.text = " )"
			build_row.add_child(lbl2)
			widgets.append({"kind": "opt", "ctrl": o})
			var hint := Label.new()
			hint.text = "—— " + VAR_SYSTEMS[nm]["desc"]
			build_box2.add_child(hint)
		elif cat_o.selected == 1: ## 运行时返回变量：只读，插入裸变量名
			var lbl := Label.new()
			lbl.text = nm
			build_row.add_child(lbl)
			var hint := Label.new()
			hint.text = "—— 弹幕运行时返回变量：可直接引用，不可手动设定"
			build_box2.add_child(hint)
		else: ## 算数：每个参数一个输入框，右侧提示参数名
			var lbl := Label.new()
			lbl.text = nm + "( "
			build_row.add_child(lbl)
			var params: Array = item.get("params", [])
			for pi in params.size():
				var e := LineEdit.new()
				e.placeholder_text = str(params[pi])
				e.custom_minimum_size = Vector2(110, 0)
				build_row.add_child(e)
				widgets.append({"kind": "input", "ctrl": e})
				if pi < params.size() - 1:
					var cma := Label.new()
					cma.text = " , "
					build_row.add_child(cma)
			var lbl2 := Label.new()
			lbl2.text = " )"
			build_row.add_child(lbl2)
			var hint := Label.new()
			hint.text = "—— " + ", ".join(params)
			build_box2.add_child(hint)

	var do_insert := func(built: String):
		if _expr_insert_target != null:
			_expr_insert_target.text += built
			_expr_insert_target.text_changed.emit(_expr_insert_target.text)
			_set_status("已插入：%s" % built)
		else:
			_set_status("请先点击一个表达式输入框（或其旁的 参/运 按钮）")

	## 插入按钮：组件化内容替换全角注释（空=保留全角注释）
	## 【修复 20261025f】插入从实际 UI 控件现读（遍历构建行内的 OptionButton/
	## LineEdit），不再依赖任何被 lambda 捕获的数组/字典——捕获类问题根治
	insert_btn.pressed.connect(func():
		if current_build.is_empty():
			_set_status("请先单击一个条目组装参数")
			return
		var nm: String = current_build["name"]
		if cat_o.selected == 0:
			var ob: OptionButton = null
			for c in build_row.get_children():
				if c is OptionButton:
					ob = c
					break
			## 【真根因 20261025i】get_selected_item() 是 Godot3 API——4.7 不存在，
			## 点击即 Nonexistent function 静默中止（插入从未生效的真因）；改 get_item_text(selected)
			var argt: String = ob.get_item_text(ob.selected) if ob != null and ob.selected >= 0 else ""
			if argt == "":
				argt = VAR_SYSTEMS[nm]["params"][0]
			do_insert.call("%s(%s)" % [nm, argt])
		elif cat_o.selected == 1:
			do_insert.call(nm) ## 运行时返回变量：裸名插入
		else:
			var params2: Array = current_build.get("params", [])
			var parts: Array[String] = []
			var li := 0
			for c in build_row.get_children():
				if c is LineEdit:
					var txt: String = c.text.strip_edges()
					var fb: String = str(params2[li]) if li < params2.size() else ""
					parts.append(txt if txt != "" else fb)
					li += 1
			do_insert.call("%s(%s)" % [nm, ",".join(parts)])
)

	## 双击：旧式整串插入（全角引号+注释）
	list.item_activated.connect(func(i: int):
		var item: Dictionary = list.get_item_metadata(i)
		var nm: String = item["name"]
		if cat_o.selected == 0:
			do_insert.call("%s(“%s”)" % [nm, "参数"])
		elif cat_o.selected == 1:
			do_insert.call(nm) ## 运行时返回变量：裸名插入
		else:
			var ps: Array = item.get("params", [])
			var qs: Array[String] = []
			for p3 in ps:
				qs.append("“%s”" % p3)
			do_insert.call("%s(%s)" % [nm, ",".join(qs)])
)
	list.item_selected.connect(on_selected)
	cat_o.item_selected.connect(func(_i): refresh.call(search.text))
	pin_btn.pressed.connect(func():
		for i in list.get_selected_items():
			var item: Dictionary = list.get_item_metadata(i)
			var nm: String = item["name"]
			if _tool_pinned.has(nm):
				_tool_pinned.erase(nm)
			else:
				_tool_pinned[nm] = true
		refresh.call(search.text))
	search.text_changed.connect(func(q): refresh.call(q))
	refresh.call("")
	_tool_popup.popup_centered(Vector2i(580, 460))

## 撤销/重做（①期简化：快照栈）
var _undo_stack: Array[String] = []
var _redo_stack: Array[String] = []
func _snapshot() -> void:
	_undo_stack.append(DanmakuEventData.build_csv(events))
	if _undo_stack.size() > 64:
		_undo_stack.pop_front()
	_redo_stack.clear()
func _undo() -> void:
	if _undo_stack.is_empty():
		_set_status("没有可撤销的操作")
		return
	_redo_stack.append(DanmakuEventData.build_csv(events))
	_set_events(DanmakuEventData.parse_csv_text(_undo_stack.pop_back()))
	_refresh_list()
	_set_status("已撤销")
func _redo() -> void:
	if _redo_stack.is_empty():
		_set_status("没有可重做的操作")
		return
	_undo_stack.append(DanmakuEventData.build_csv(events))
	_set_events(DanmakuEventData.parse_csv_text(_redo_stack.pop_back()))
	_refresh_list()
	_set_status("已重做")

var _tag_pick: OptionButton = null
var _pending_tag_idx := -1

## 切换运动方式：确认后清不兼容参数并按新类型重建表单（保存时自动归对应 CSV）
func _on_tag_switch(idx: int) -> void:
	if selected_idx < 0 or selected_idx >= events.size():
		return
	var new_tag: String = DanmakuEventData.TAGS[idx]
	var ev := events[selected_idx]
	if ev.tag == new_tag:
		return
	_pending_tag_idx = idx
	var dlg := ConfirmationDialog.new()
	dlg.dialog_text = "切换运动方式为 %s？
不兼容的类型专属参数将被清除（保存时该弹幕将归入 danmaku_event_%s.csv）。" % [
		new_tag, new_tag.to_lower()]
	dlg.ok_button_text = "切换"
	dlg.cancel_button_text = "取消"
	_dialog_reparent(dlg) ## 同步挂载+popup_centered（修复：弹窗从不显示→无法切换）
	dlg.confirmed.connect(func():
		_collect_form()
		var ev2 := events[selected_idx]
		ev2.tag = new_tag
		## 【修复 20261019】清除不兼容参数改用数据级 sanitize_for_tag（旧实现按
		## 表单 schema 遍历：漏掉 alarm_shader_alpha_s 等派生字段、误清共享 speed）
		ev2.sanitize_for_tag()
		_build_tabs(ev2)
		_set_status("已切换为 %s（保存/导出时归入对应 CSV 分表）" % new_tag))
	dlg.canceled.connect(func():
		if _tag_pick != null:
			_tag_pick.select(DanmakuEventData.TAGS.find(events[selected_idx].tag)))


## 查找（编辑菜单）：弹小窗输入关键字过滤事件列表；点击结果跳转选中
func _open_find() -> void:
	var dlg := AcceptDialog.new()
	dlg.title = "查找弹幕事件"
	var box := VBoxContainer.new()
	dlg.add_child(box)
	var le := LineEdit.new()
	le.placeholder_text = "事件名 / 类型 / 表达式内容…"
	box.add_child(le)
	var res := ItemList.new()
	res.custom_minimum_size = Vector2(420, 260)
	box.add_child(res)
	le.text_changed.connect(func(q: String):
		res.clear()
		for i in events.size():
			var e := events[i]
			var hay := "%s %s %s %s %s %s" % [e.event_name, e.tag, e.x, e.y, e.speed, e.func_expr]
			if q.is_empty() or hay.contains(q):
				res.add_item(e.display_label())
				res.set_item_metadata(res.item_count - 1, i))
	res.item_activated.connect(func(i):
		_select(int(res.get_item_metadata(i)))
		dlg.queue_free())
	dlg.ok_button_text = "关闭"
	_dialog_reparent(dlg, Vector2i(460, 380))
	le.grab_focus()

## 杂兵排布页：四系统预设公式浏览（完整自定义编辑=③期后续批）
func _build_formation_page() -> Control:
	## 【批复 20261024】排布公式可编辑：文本框可复制/修改，保存写入
	## user://formation_override.cfg（PrivateFormation 每次编译读取覆盖）；
	## 「恢复默认」清该预设覆盖
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t := Label.new()
	t.text = "杂兵排布预设（公式可编辑；保存后写入 formation_override；custom_a/b 释义见下）"
	t.add_theme_font_size_override("font_size", 16)
	box.add_child(t)
	var ovr := ThxFormationPresets.load_override()
	for preset_name in ThxFormationPresets.PRESETS:
		var pr: Dictionary = ThxFormationPresets.PRESETS[preset_name]
		var l := Label.new()
		l.text = "【%s】" % preset_name
		box.add_child(l)
		var fields := ["termin_point_x", "termin_point_y", "termin_range", "tpp"]
		var edits := {}
		for f in fields:
			var row := HBoxContainer.new()
			box.add_child(row)
			var fl := Label.new()
			fl.text = "  %s =" % f
			fl.custom_minimum_size = Vector2(150, 0)
			row.add_child(fl)
			var le := LineEdit.new()
			le.text = str(ovr.get("%s.%s" % [preset_name, f], pr.get(f, "")))
			le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			le.text_changed.connect(func(_tx): pass)
			row.add_child(le)
			edits[f] = le
		for k in pr.get("dict_zh", {}):
			var dl := Label.new()
			dl.text = "    %s = %s" % [k, pr["dict_zh"][k]]
			box.add_child(dl)
		var brow := HBoxContainer.new()
		box.add_child(brow)
		var sb := Button.new()
		sb.text = "保存本预设修改"
		var pname: String = preset_name
		sb.pressed.connect(func():
			var o := ThxFormationPresets.load_override()
			for f2 in fields:
				var v := str(edits[f2].text).strip_edges().replace("#", "")
				if v == "":
					o.erase("%s.%s" % [pname, f2])
				else:
					o["%s.%s" % [pname, f2]] = v
			ThxFormationPresets.save_override(o)
			_set_status("排布 %s 修改已保存（formation_override）" % pname))
		brow.add_child(sb)
		var rb := Button.new()
		rb.text = "恢复默认"
		rb.pressed.connect(func():
			var o := ThxFormationPresets.load_override()
			for f3 in fields:
				o.erase("%s.%s" % [pname, f3])
			ThxFormationPresets.save_override(o)
			for f4 in fields:
				edits[f4].text = str(pr.get(f4, ""))
			_set_status("排布 %s 已恢复默认" % pname))
		brow.add_child(rb)
	return box

## 弹窗统一挂载：不进编辑器 Control 子树（否则被 TabContainer 当子页签，
## 切运行方式后出现 "@ScrollContainer@数字" 占位标签——作者 2026-10-04 报告复发）
## 弹窗统一挂窗口根并弹出。
## 【20261004 修复：运动方式切换弹窗不出现】Window 默认隐藏——只 add_child
## 不 popup 就永远看不见（也就永远无法确认切换）。统一在此 add+popup：
## 编辑器在树内=同步（用户交互时父不忙）；构建期=全部延迟排队（FIFO 保序）。
func _dialog_reparent(dlg: Window, center_size: Vector2i = Vector2i(), do_popup := true) -> void:
	## 统一走延迟队列（同帧 FIFO：add 先于 popup）——
	## 同步 add 在 _ready 构建期会撞 "Parent busy"；交互期延迟也在同一帧内生效
	## 【空转烧帧终修 20261114（作者分析器：3600帧/0.12s 全零负载）】旧版
	## 主窗模式 get_window()=root → Window 挂到场景树根——编辑器被
	## change_scene 释放时残留 root **永生空转**（每帧重画无负载=分析器
	## 空转万帧特征）。一律挂编辑器自身（随场景释放；Window 挂 Control
	## 下=嵌入式子窗口，行为一致）
	add_child.call_deferred(dlg)
	if not do_popup:
		return ## 文件对话框等按需弹出的窗体只挂载
	if center_size != Vector2i():
		dlg.call_deferred("popup_centered", center_size)
	else:
		dlg.call_deferred("popup_centered")

func _set_status(t: String) -> void:
	if _status != null: ## 【m168】裸实例（探针/批量转换）无 UI 判空
		_status.text = t
		_status.tooltip_text = t ## 【m199】字幕单行省略——全文悬停可读
	else:
		print("[状态] " + t)

## =============================================================
## 角色页（设计 BoardBasic 四节；20261003 起支持**编辑并写回 Characters.csv**）
## 可编辑：元数据(判定/结界/魔弹/物弹/三语名) 表现(速度/冷却/乘数/poi)
##         性格(Char_*)；ID/Team 只读（队伍结构数据）。
## =============================================================
## 【m182 作者令】受击判定自定义（形状/规格倍乘）+初始 HP 入元数据组——
## Hit_Shape=circle/box·Hit_Scale=Determine 倍乘（box 语义=半边长）·HP0=三部位
## 逗号或单值（空=kind 默认——自定义对战表现不变）
const CHARA_EDIT_META := ["Determine", "Hit_Shape", "Hit_Scale", "HP0", "Defend", "Mag", "Phy", "NameZH", "NameJP", "NameEN"]
const CHARA_EDIT_PERF := ["Cruise", "Normal", "Main_Cd", "Sub_Cd", "Weapon_Muti",
	"main_y", "sub_x", "sub_y", "main_poi_x", "main_poi_y", "sub_poi_x", "sub_poi_y",
	"main_para_rat", "main_seco_rat", "sub_para_rat"]
const CHARA_EDIT_CHAR := ["Char_Raid", "Char_Allfire", "Char_Blitz", "Char_Cover",
	"Char_Elast", "Char_Delay", "Char_Feint"]

func _build_chara_page() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pick := OptionButton.new()
	var chars := CharaDB.load_all()
	for d in chars:
		pick.add_item("%s　%s" % [d["Name"], d["NameZH"]])
		pick.set_item_metadata(pick.item_count - 1, d["Name"])
	## 【0.0.9·新建角色（作者 20261111）】弹窗输入键名 → 以必填默认值建档
	var newrow := HBoxContainer.new()
	box.add_child(newrow)
	var newname := LineEdit.new()
	newname.placeholder_text = "新角色键名（如 MyChara）"
	newname.custom_minimum_size = Vector2(220, 0)
	newrow.add_child(newname)
	var newb := Button.new()
	newb.text = "新建角色"
	newb.pressed.connect(func():
		var nm: String = newname.text.strip_edges()
		if nm == "":
			_set_status("新建角色：请先输入键名")
			return
		if CharaDB.get_by_name(nm) != null and not CharaDB.get_by_name(nm).is_empty():
			_set_status("新建失败：%s 已存在" % nm)
			return
		if CharaDB.new_character(nm):
			_set_status("已新建角色 %s（必填列已填默认值）" % nm)
			var d := CharaDB.get_by_name(nm)
			pick.add_item("%s　%s" % [d["Name"], d["NameZH"]])
			pick.set_item_metadata(pick.item_count - 1, d["Name"])
			pick.select(pick.item_count - 1)
			pick.item_selected.emit(pick.item_count - 1)
		else:
			_set_status("新建失败：写盘错误"))
	newrow.add_child(newb)
	box.add_child(pick)
	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(detail)
	var render := func():
		for c in detail.get_children():
			c.queue_free()
		var cname: String = pick.get_item_metadata(pick.selected)
		var d := CharaDB.get_by_name(cname)
		if d.is_empty():
			return
		var edit_row: Dictionary = {} ## 工作副本（字符串）
		for k in d:
			edit_row[k] = str(d[k])
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 12)
		detail.add_child(grid)

		## 四节（设计 BoardBasic）——每节两列：标签+输入（GDScript 无内嵌函数，循环内联）
		var meta_l := Label.new()
		meta_l.text = "【角色元数据】 %s | ID=%s 队伍=%s（只读）" % [cname, edit_row.get("ID"), edit_row.get("Team")]
		detail.add_child(meta_l)
		for k in CHARA_EDIT_META:
			var l := Label.new()
			l.text = "元数据.%s" % k
			grid.add_child(l)
			var e := LineEdit.new()
			e.text = str(edit_row.get(k, ""))
			e.custom_minimum_size = Vector2(150, 0)
			e.text_changed.connect(func(t): edit_row[k] = t.replace("#", ""))
			grid.add_child(e)
		var perf_l := Label.new()
		perf_l.text = "【角色表现】快/慢机=像素每帧；冷却=0.1秒；poi 支持表达式(wpcs/to_c)；占比：首要进位/次要去尾"
		detail.add_child(perf_l)
		var poi_cols := ["main_y", "sub_x", "sub_y", "main_poi_x", "main_poi_y", "sub_poi_x", "sub_poi_y"]
		for k in CHARA_EDIT_PERF:
			var l2 := Label.new()
			l2.text = "表现.%s" % k
			grid.add_child(l2)
			var e2 := LineEdit.new()
			e2.text = str(edit_row.get(k, ""))
			e2.custom_minimum_size = Vector2(150, 0)
			e2.text_changed.connect(func(t): edit_row[k] = t.replace("#", ""))
			if k in poi_cols:
				## poi 系列支持 wpcs/to_c 表达式 → 参/运 按钮（域=poi，作者批复）
				var pbox := HBoxContainer.new()
				pbox.add_child(e2)
				var pv := Button.new()
				pv.text = "参"
				pv.pressed.connect(_show_tool_popup.bind(true, e2, "poi"))
				pbox.add_child(pv)
				var po := Button.new()
				po.text = "运"
				po.pressed.connect(_show_tool_popup.bind(false, e2, "poi"))
				pbox.add_child(po)
				grid.add_child(pbox)
			else:
				grid.add_child(e2)
		var char_l := Label.new()
		char_l.text = "【角色性格】战术卡偏好（非负；1内为宜）"
		detail.add_child(char_l)
		for k in CHARA_EDIT_CHAR:
			var l3 := Label.new()
			l3.text = "性格.%s" % k
			grid.add_child(l3)
			var e3 := LineEdit.new()
			e3.text = str(edit_row.get(k, ""))
			e3.custom_minimum_size = Vector2(150, 0)
			e3.text_changed.connect(func(t): edit_row[k] = t.replace("#", ""))
			grid.add_child(e3)
		## 【重写 20261020（作者批复）】角色弹幕配置=角色侧数据：
		## Characters.csv 的 main_evs/sub_evs/rest_evs（分号分隔事件名列表）。
		## "为弹幕分配角色"（事件 owner 标记）的旧逻辑已全部废除。
		var dl := Label.new()
		dl.text = "【角色弹幕配置（本角色各火力点挂载的弹幕列表；保存角色数据后生效）】"
		detail.add_child(dl)
		for slot in ["main", "sub", "rest"]:
			var col: String = {"main": "main_evs", "sub": "sub_evs", "rest": "rest_evs"}[slot]
			var evs_list: PackedStringArray = String(edit_row.get(col, "")).split(";", false)
			var sl := Label.new()
			sl.text = "  %s 槽（%d 项）" % [slot, evs_list.size()]
			detail.add_child(sl)
			for ev_name in evs_list:
				var nm0 := ev_name.strip_edges()
				if nm0 == "":
					continue
				var row := HBoxContainer.new()
				detail.add_child(row)
				var found_ev: DanmakuEventData = null
				var found_clip: ClipData = null
				for e5 in events:
					if e5.event_name == nm0:
						found_ev = e5
						break
				if found_ev == null: ## 【m86 片段化】绑定项可为片段名
					for cd9 in GameGlobals.editor_clips:
						if cd9.clip_name == nm0:
							found_clip = cd9
							break
					if found_clip == null:
						found_clip = THXKit.clips.get(nm0)
				var kind_tag := "[片段 %dtick]" % found_clip.length_ticks if found_clip != null \
					else ("[%s]" % found_ev.tag if found_ev != null else "[?]")
				var miss := "（未找到——名字拼错或未导入）" if (found_ev == null and found_clip == null) else ""
				var nm := Label.new()
				nm.text = "    ▸ %s %s%s" % [nm0, kind_tag, miss]
				nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(nm)
				var rm := Button.new()
				rm.text = "移除"
				rm.pressed.connect(func():
					var cur: PackedStringArray = String(edit_row.get(col, "")).split(";", false)
					cur.erase(nm0)
					edit_row[col] = ";".join(cur)
					if CharaDB.save_row(cname, edit_row): ## 【批复 20261020】变动即时落盘
						_set_status("已从 %s 槽移除 %s 并写入 Characters.csv" % [slot, nm0])
					else:
						_set_status("写盘失败：%s" % cname)
					_chara_render.call())
				row.add_child(rm)
			var add := HBoxContainer.new()
			detail.add_child(add)
			## 【m86 片段化】槽位挂载=片段优先（弹幕→片段→角色两步流），
			## 弹幕直引仍可选（旧数据兼容）；工作集在前、注册表去重随后
			var ev_o := OptionButton.new()
			var ws_names := PackedStringArray()
			for cd8 in GameGlobals.editor_clips:
				ws_names.append(cd8.clip_name)
				ev_o.add_item("片段 %s" % cd8.clip_name)
				ev_o.set_item_metadata(ev_o.item_count - 1, cd8.clip_name)
			for cn8 in THXKit.clips.keys():
				if not ws_names.has(String(cn8)):
					ev_o.add_item("片段 %s" % cn8)
					ev_o.set_item_metadata(ev_o.item_count - 1, cn8)
			for ev in events:
				ev_o.add_item("弹幕 %s" % ev.event_name)
				ev_o.set_item_metadata(ev_o.item_count - 1, ev.event_name)
			if ev_o.item_count > 0:
				ev_o.select(0)
			add.add_child(ev_o)
			var addb := Button.new()
			addb.text = "挂载到该槽"
			addb.pressed.connect(func():
				if ev_o.selected >= 0:
					var nm2: String = str(ev_o.get_item_metadata(ev_o.selected))
					var cur2: PackedStringArray = String(edit_row.get(col, "")).split(";", false)
					if nm2 != "" and not cur2.has(nm2):
						cur2.append(nm2)
						edit_row[col] = ";".join(cur2)
						if CharaDB.save_row(cname, edit_row): ## 【批复 20261020】变动即时落盘
							_set_status("已挂载 %s → %s 槽并写入 Characters.csv" % [nm2, slot])
						else:
							_set_status("写盘失败：%s" % cname)
						_chara_render.call())
			add.add_child(addb)
		## 【m89→m90 三档符卡分配（作者裁定：能力/符卡/主要符卡——类似火力点
		## 分三栏选取修改）】列映射 n=skill_evs / s=spell_s_evs / m=spell_evs；
		## 引用名解析：编辑器工作集（符卡页）→ spell.csv 注册表（含部署侧）
		for slot_cfg in [["n", "能力（n 档）", "skill_evs"], ["s", "符卡（s 档）", "spell_s_evs"], ["m", "主要符卡（X+C，m 档）", "spell_evs"]]:
			var sp_col: String = slot_cfg[2]
			var sp_l := Label.new()
			sp_l.text = "  %s（%s；按序轮放，%d 张）" % [slot_cfg[1], sp_col,
				String(edit_row.get(sp_col, "")).split(";", false).size()]
			detail.add_child(sp_l)
			for sp_name in String(edit_row.get(sp_col, "")).split(";", false):
				var spn := sp_name.strip_edges()
				if spn == "":
					continue
				var sp_row := HBoxContainer.new()
				detail.add_child(sp_row)
				var found_sp: bool = false
				for esp in GameGlobals.editor_spells:
					if esp.spell_name == spn:
						found_sp = true
						break
				if not found_sp:
					found_sp = THXKit.spell_cards.has(spn)
				var sp_nm := Label.new()
				sp_nm.text = "    ▸ %s%s" % [spn, "" if found_sp else "（未找到——符卡页新建或 spell.csv 导入）"]
				sp_nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				sp_row.add_child(sp_nm)
				var sp_rm := Button.new()
				sp_rm.text = "移除"
				sp_rm.pressed.connect(func():
					var cur3: PackedStringArray = String(edit_row.get(sp_col, "")).split(";", false)
					cur3.erase(spn)
					edit_row[sp_col] = ";".join(cur3)
					if CharaDB.save_row(cname, edit_row):
						_set_status("已移除 %s: %s 并写入 Characters.csv" % [sp_col, spn])
					else:
						_set_status("写盘失败：%s" % cname)
					_chara_render.call())
				sp_row.add_child(sp_rm)
			var sp_add := HBoxContainer.new()
			detail.add_child(sp_add)
			var sp_o := OptionButton.new()
			var sp_seen := PackedStringArray()
			for esp in GameGlobals.editor_spells:
				sp_seen.append(esp.spell_name)
				sp_o.add_item("符卡 %s" % esp.spell_name)
				sp_o.set_item_metadata(sp_o.item_count - 1, esp.spell_name)
			for scn in THXKit.spell_cards.keys():
				if not sp_seen.has(String(scn)):
					sp_o.add_item("符卡 %s" % scn)
					sp_o.set_item_metadata(sp_o.item_count - 1, scn)
			if sp_o.item_count > 0:
				sp_o.select(0)
			sp_add.add_child(sp_o)
			var sp_addb := Button.new()
			sp_addb.text = "分配给该角色"
			sp_addb.pressed.connect(func():
				if sp_o.selected >= 0:
					var snm: String = str(sp_o.get_item_metadata(sp_o.selected))
					var cur4: PackedStringArray = String(edit_row.get(sp_col, "")).split(";", false)
					if snm != "" and not cur4.has(snm):
						cur4.append(snm)
						edit_row[sp_col] = ";".join(cur4)
						## 【m91 分配即落盘】符卡写穿部署（工作集/注册表就地合并
						## 进部署 spell.csv——"新建→分配→对战生效"一步到位，
						## 作者 xlonia_verses 未落盘=释放无反应的根因闭环）
						var dep_sp: SpellData = null
						for dsp in GameGlobals.editor_spells:
							if dsp.spell_name == snm:
								dep_sp = dsp
								break
						if dep_sp == null:
							dep_sp = THXKit.spell_cards.get(snm)
						if dep_sp != null and _deploy_base_dir() != "":
							_merge_deploy_flow(_deploy_base_dir().path_join("spell.csv"),
								SpellData.parse_csv, SpellData.save_csv, [dep_sp],
								func(dsp2): return dsp2.spell_name)
							THXKit.spell_cards[snm] = dep_sp
						if CharaDB.save_row(cname, edit_row):
							_set_status("已分配符卡 %s → %s（%s）并写入 Characters.csv%s" % [snm, cname, sp_col,
								"+已落盘 spell.csv" if dep_sp != null else ""])
						else:
							_set_status("写盘失败：%s" % cname)
						_chara_render.call())
			sp_add.add_child(sp_addb)
		## 【0.0.9·角色贴图（作者 20261110 补欠账）】Players/Battle/Chars/<名>.PNG
		## 导入（复制入工程）/清除（改名 .bak 可恢复）/预览（图集显首帧+帧数信息）
		var tex_l := Label.new()
		tex_l.text = "【角色贴图】res://addons/thx_gamekit/data/textures/chars/<名>.PNG（横/竖条带图集自动切帧，循环播放）"
		detail.add_child(tex_l)
		var trow := HBoxContainer.new()
		detail.add_child(trow)
		var prev_box := VBoxContainer.new()
		trow.add_child(prev_box)
		var prev := TextureRect.new()
		prev.custom_minimum_size = Vector2(128, 128)
		prev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		prev.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		prev.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		prev_box.add_child(prev)
		var tinfo := Label.new()
		tinfo.add_theme_font_size_override("font_size", 11)
		prev_box.add_child(tinfo)
		var tbtns := VBoxContainer.new()
		trow.add_child(tbtns)
		var imp_dlg := FileDialog.new()
		imp_dlg.use_native_dialog = true
		imp_dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		imp_dlg.access = FileDialog.ACCESS_FILESYSTEM
		imp_dlg.filters = ["*.png ; PNG 贴图", "*.PNG ; PNG 贴图"]
		imp_dlg.title = "选择角色贴图 PNG（导入=复制进工程）"
		var _apply_tex := func():
			var ct: Dictionary = CharaTex.get_chara(cname, str(edit_row.get("NameZH", "")))
			if ct.is_empty():
				prev.texture = null
				tinfo.text = "未设置（对战内用前向刻线）"
			else:
				var tx: Texture2D = ct["tex"]
				if int(ct["frames"]) > 1:
					var at := AtlasTexture.new()
					at.atlas = tx
					at.region = CharaTex.frame_region(ct, 0)
					prev.texture = at
				else:
					prev.texture = tx
				tinfo.text = "%s　%d×%d（%d 帧）" % [tx.resource_path.get_file(),
					tx.get_width(), tx.get_height(), int(ct["frames"])]
		imp_dlg.file_selected.connect(func(fp: String):
			## 【kpath 20261114】内核默认贴图目录=逻辑路径（th75 宿主裸路径=在宿主仓库乱建目录）
			var kdir := THXKit.kpath("res://addons/thx_gamekit/data/textures/chars")
			var dst := ProjectSettings.globalize_path(kdir.path_join("%s.PNG" % cname))
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(kdir))
			var err := DirAccess.copy_absolute(fp, dst)
			if err == OK:
				CharaTex.invalidate(cname, str(edit_row.get("NameZH", "")))
				_set_status("贴图已导入：%s.PNG" % cname)
			else:
				_set_status("贴图导入失败 err=%d" % err)
			_apply_tex.call()
			_chara_render.call())
		tbtns.add_child(imp_dlg)
		var imp_b := Button.new()
		imp_b.text = "导入 PNG（复制到 Chars/<名>.PNG）"
		imp_b.pressed.connect(func(): imp_dlg.popup_centered(Vector2i(720, 480)))
		tbtns.add_child(imp_b)
		var clr_b := Button.new()
		clr_b.text = "清除贴图（改名 .bak 可恢复）"
		clr_b.pressed.connect(func():
			var dst := ProjectSettings.globalize_path(THXKit.kpath("res://addons/thx_gamekit/data/textures/chars").path_join("%s.PNG" % cname))
			if FileAccess.file_exists(dst):
				DirAccess.rename_absolute(dst, dst + ".bak")
				CharaTex.invalidate(cname, str(edit_row.get("NameZH", "")))
				_set_status("贴图已清除（.bak 保留）")
			else:
				_set_status("该角色本无贴图")
			_apply_tex.call()
			_chara_render.call())
		tbtns.add_child(clr_b)
		_apply_tex.call()
	## 保存行
		var row := HBoxContainer.new()
		detail.add_child(row)
		var save := Button.new()
		save.text = "保存角色数据到 Characters.csv"
		save.pressed.connect(func():
			if CharaDB.save_row(cname, edit_row):
				_set_status("已写回 %s（角色页即时重读生效）" % cname)
			else:
				_set_status("写回失败：%s" % cname))
		row.add_child(save)
	pick.item_selected.connect(func(_i): render.call())
	_chara_render = render ## 供绑定框闭包间接重渲染（lambda 无法自引用）
	if pick.item_count > 0:
		pick.select(0)
		render.call()
	return box


## —— 符卡页（m77：spell.csv 编辑——键名+三触发器伪节点图）——
var _spell_list: ItemList
var _spell_detail: VBoxContainer
var _spell_sel := -1

func _build_spell_page() -> Control:
	var split := HSplitContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(240, 0)
	split.add_child(left)
	_spell_list = ItemList.new()
	_spell_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_spell_list.item_selected.connect(func(i): _spell_sel = i; _refresh_spell_detail())
	left.add_child(_spell_list)
	var btns := HBoxContainer.new()
	left.add_child(btns)
	for t in ["新建", "删除", "预览释放", "编辑脚本"]:
		var b := Button.new()
		b.text = t
		b.tooltip_text = "在逻辑工作区节点图编辑本符卡挂载的脚本" if t == "编辑脚本" else ""
		b.pressed.connect(_on_spell_btn.bind(t))
		btns.add_child(b)
	_spell_detail = VBoxContainer.new()
	_spell_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(_spell_detail)
	_refresh_spell_list()
	return split

func _refresh_spell_list() -> void:
	if GameGlobals.editor_spells.is_empty():
		## 【m92 部署符卡入工作集种子（作者 20261118：classical/xlonia_verses
		## 重启后符卡页看不到没法编辑）】部署注册表先入（同 m87 片段页范式）
		if not THXKit.spell_cards.is_empty():
			GameGlobals.editor_spells = THXKit.spell_cards.values()
		else:
			var sp := SpellData.new()
			sp.spell_name = "spell_1"
			GameGlobals.editor_spells.append(sp)
	_spell_list.clear()
	for sp in GameGlobals.editor_spells:
		_spell_list.add_item("%s 脚本:%d 旧:%d/%d/%d" % [sp.spell_name, sp.scripts_list().size(),
			sp.steps_start.size(), sp.steps_fin.size(), sp.steps_tick.size()])
	if _spell_sel < 0 or _spell_sel >= GameGlobals.editor_spells.size():
		_spell_sel = 0
	_spell_list.select(_spell_sel)
	_refresh_spell_detail()

func _on_spell_btn(t: String) -> void:
	match t:
		"新建":
			var sp := SpellData.new()
			sp.spell_name = "spell_%d" % (GameGlobals.editor_spells.size() + 1)
			GameGlobals.editor_spells.append(sp)
			_spell_sel = GameGlobals.editor_spells.size() - 1
			_refresh_spell_list()
		"删除":
			if _spell_sel >= 0:
				GameGlobals.editor_spells.remove_at(_spell_sel)
				_spell_sel = -1
				_refresh_spell_list()
		"预览释放":
			## 【m87 符卡预览同步】Z 释放=steps_start（playclips 一次/loopclips 循环）
			if _spell_sel < 0 or _spell_sel >= GameGlobals.editor_spells.size():
				_set_status("符卡预览：请先在左侧选择一个符卡")
				return
			_open_preview_for_spell(GameGlobals.editor_spells[_spell_sel])
		"编辑脚本":
			## 【流程 F2】符卡挂载的脚本在逻辑工作区节点图编辑（原 m91 流程工具=往旧格式三列
			## 插步骤，已由节点菜单窗口（操作库+介绍）取代；旧列只读兼容+一键迁移）
			if _spell_sel < 0 or _spell_sel >= GameGlobals.editor_spells.size():
				_set_status("编辑脚本：请先在左侧选择一个符卡")
				return
			var sp3: SpellData = GameGlobals.editor_spells[_spell_sel]
			var ms3 := sp3.scripts_list()
			_on_ws_selected("logic")
			if ms3.is_empty():
				## 未挂载=备好符卡触发器草稿（保存命名后回符卡页「+挂载」）
				var tnd := FlowGraph.make_node("trig", FlowGraph.START_POS, "trig")
				FlowGraph.set_preset(tnd, "spellstart")
				_ng_script_name = ""
				_ng_loading = true
				_ng.set_nodes([tnd])
				_ng_loading = false
				_refresh_ng_scripts("")
				_ng_on_graph_changed()
				_set_status("符卡「%s」尚未挂载脚本——已备好「spellstart」触发器草稿：添加操作节点后点「💾保存」命名，再回符卡页「+挂载」" % sp3.spell_name)
			else:
				_ng_load_script(ms3[0])

func _refresh_spell_detail() -> void:
	for c in _spell_detail.get_children():
		c.queue_free()
	if _spell_sel < 0 or _spell_sel >= GameGlobals.editor_spells.size():
		return
	var sp: SpellData = GameGlobals.editor_spells[_spell_sel]
	var meta := HBoxContainer.new()
	_spell_detail.add_child(meta)
	var kl := Label.new()
	kl.text = "本地化键名"
	meta.add_child(kl)
	var nm := LineEdit.new()
	nm.text = sp.spell_name
	nm.custom_minimum_size = Vector2(220, 0)
	nm.text_changed.connect(func(t: String): sp.spell_name = t.strip_edges())
	meta.add_child(nm)
	var tip := Label.new()
	tip.text = "流程脚本（挂载）：在逻辑工作区节点图编辑，保存为 gameAssetBase/scripts/<脚本名>.script.json。\n符卡触发器预设：spellstart=释放时刻 / spellfin=符卡结束 / spelltick=每事件帧；弹幕表演走片段（playclips/loopclips）。随 spell.csv 保存。"
	tip.add_theme_font_size_override("font_size", 12)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_spell_detail.add_child(tip)
	## 【流程 F2·作者 20261216】挂载区（spell.csv 第五列——脚本=逻辑页节点图）
	var sp_cap: SpellData = sp
	_spell_detail.add_child(_build_mount_section("spell",
		func(): return sp_cap.scripts_list(),
		func(names):
			sp_cap.scripts = FlowScriptStore.join_list(names)
			return ""))
	## 【流程 F2·批复 9】旧格式三列=只读兼容展示（运行时照旧执行）+一键迁移为脚本
	var legacy_n: int = sp.steps_start.size() + sp.steps_fin.size() + sp.steps_tick.size()
	var legacy_cap: Label = _shell_cls_v2.make_label("旧格式步骤（只读兼容——运行时照旧执行；建议迁移为脚本）", false, 12)
	_spell_detail.add_child(legacy_cap)
	for pair in [["spellstart（符卡启动）", sp.steps_start], ["spellfin（符卡结束）", sp.steps_fin], ["spelltick（每事件帧）", sp.steps_tick]]:
		_spell_detail.add_child(_build_legacy_steps_view(str(pair[0]), pair[1]))
	if legacy_n > 0:
		var mig := Button.new()
		mig.text = "迁移旧格式为脚本"
		mig.focus_mode = Control.FOCUS_NONE
		mig.tooltip_text = "spellstart/spellfin/spelltick 三列各成一个脚本（<符卡名>_start/_fin/_tick：触发器节点=同名预设·操作节点=各步骤），\n挂到本符卡并清空旧列（防新旧双执行）"
		mig.pressed.connect(func():
			var r: Dictionary = _spell_migrate_legacy(sp_cap)
			_set_status(str(r.get("msg", ""))))
		_spell_detail.add_child(mig)

## 旧步骤数组只读展示（每步=操作节点文本 op(形参…)——FlowSignature.text_of）
func _build_legacy_steps_view(title: String, steps: Array) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	box.add_child(_shell_cls_v2.make_label("%s — %d 步" % [title, steps.size()], true, 11))
	if steps.is_empty():
		return box
	for st0 in steps:
		var st: Dictionary = st0
		var op := str(st.get("op", "?"))
		var txt := FlowSignature.text_of(op, FlowSignature.split_args(st))
		var l: Label = _shell_cls_v2.make_label("· " + txt, false, 11)
		l.clip_text = true
		l.tooltip_text = txt
		box.add_child(l)
	return box

## 旧格式三列 → 脚本（批复 9）：spellstart/spellfin/spelltick 各成一个脚本（<符卡名>_start/_fin/_tick），
## 挂到本符卡；已迁列清空（防新旧双执行）。返回 {ok, created, skipped, msg}
func _spell_migrate_legacy(sp: SpellData) -> Dictionary:
	var created: PackedStringArray = PackedStringArray()
	var skipped: PackedStringArray = PackedStringArray()
	var notes_all: PackedStringArray = PackedStringArray()
	var mounts := sp.scripts_list()
	var cols := [["spellstart", sp.steps_start, "_start"], ["spellfin", sp.steps_fin, "_fin"], ["spelltick", sp.steps_tick, "_tick"]]
	for c0 in cols:
		var steps: Array = c0[1]
		if steps.is_empty():
			continue
		var res := FlowScriptStore.nodes_from_steps(steps, str(c0[0]))
		var sname := _unique_script_name(_sanitize_script_base(sp.spell_name + str(c0[2])))
		var w := FlowScriptStore.write_graph(sname, res.get("nodes", []))
		if not bool(w.get("ok", false)):
			skipped.append("%s：%s" % [str(c0[0]), str(w.get("msg", "写入失败"))])
			continue
		for n0 in res.get("notes", []):
			notes_all.append(str(n0))
		if not mounts.has(sname):
			mounts.append(sname)
		created.append(sname)
		match str(c0[0]):
			"spellstart":
				sp.steps_start = []
			"spellfin":
				sp.steps_fin = []
			"spelltick":
				sp.steps_tick = []
	sp.scripts = FlowScriptStore.join_list(mounts)
	var msg := "已迁移 %d 列为脚本并挂载到符卡「%s」：%s" % [created.size(), sp.spell_name, "、".join(created)] if not created.is_empty() else "没有可迁移的旧格式步骤"
	if not notes_all.is_empty():
		msg += "｜提示：%s" % "；".join(notes_all)
	if not skipped.is_empty():
		msg += "｜未迁移：%s" % "；".join(skipped)
	if _spell_list != null:
		_refresh_spell_list()
	_refresh_ng_scripts()
	_ms_refresh_all()
	return {"ok": skipped.is_empty(), "created": created.size(), "skipped": skipped, "msg": msg}

## —— 片段页（m86：danmaku_clip.csv 编辑——弹幕→片段→角色两步流的中段）——
## 片段=可安放数个弹幕事件的时间轴（scheme 新二 710/142）；长度=最低长度
## （>=火力点 Cd 对齐节拍）。角色页槽位挂片段名；FireControl 按 tick 展开发射。
var _clip_list: ItemList = null
var _clip_sel := -1
var _clip_sel_tick := -1
var _clip_detail: VBoxContainer = null

func _build_clip_page() -> Control:
	var split := HSplitContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(240, 0)
	split.add_child(left)
	_clip_list = ItemList.new()
	_clip_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_clip_list.item_selected.connect(func(i):
		_clip_sel = i
		_clip_rsel = i ## 【m151 顺手修】撞名残留——页内点选不同步右坞 idx=详情不刷新
		_refresh_clip_detail())
	left.add_child(_clip_list)
	var btns := HBoxContainer.new()
	left.add_child(btns)
	for t in ["新建", "删除", "预览(按住Z循环)", "保存片段(danmaku_clip.csv)"]:
		var b := Button.new()
		b.text = t
		b.pressed.connect(_on_clip_btn.bind(t))
		btns.add_child(b)
	var dw_cls: GDScript = load((get_script() as GDScript).resource_path.get_base_dir() + "/ui_v2/drop_wrap.gd")
	_clip_detail = dw_cls.new()
	(_clip_detail as Control).accept_kind = "dm" ## 【m151 #6】弹幕事件拖入=加入片段序列
	(_clip_detail as Control).hint = "从素材库拖「弹幕」事件到此处=加入片段序列"
	(_clip_detail as Control).data_dropped.connect(_clip_drop_event)
	_clip_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clip_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(_clip_detail)
	_refresh_clip_list()
	return split

func _refresh_clip_list() -> void:
	if _clip_list == null:
		return ## 【m156】_clip_list 懒建防御（页签未切时静默——_refresh_list 同款）
	if GameGlobals.editor_clips.is_empty():
		## 【m87】部署片段先入工作集（已迁移片段在片段页可见可编辑——作者令）
		if not THXKit.clips.is_empty():
			GameGlobals.editor_clips = THXKit.clips.values()
		else:
			var cd := ClipData.new()
			cd.clip_name = "clip_1"
			GameGlobals.editor_clips.append(cd)
	_clip_list.clear()
	for cd in GameGlobals.editor_clips:
		## 【m87 资源管理】分组前缀（legacy=THX75 原有片段打包组——scheme 冷知识）
		var gp := ("[%s] " % cd.group) if cd.group != "" else "[未分组] "
		_clip_list.add_item("%s%s [%d tick %d事件]" % [gp, cd.clip_name, cd.length_ticks, cd.ticks.size()])
	if _clip_sel < 0 or _clip_sel >= GameGlobals.editor_clips.size():
		_clip_sel = 0
	_clip_rsel = _clip_sel ## 【m162①】工作集已有片段/删除后——rsel 不同步=详情判早退（"仍需新建才出现工作区"实锤）
	_clip_list.select(_clip_sel)
	_refresh_clip_detail()
	_tl_sync_lengths() ## 【m173】片段集任何变化（新建/删除/保存/导入）→时间轴块宽随动

func _tl_sync_lengths() -> void:
	## 【m173 作者实锤】终止符/片段集变更后同步时间轴块宽（此前只在片段拖动链路刷新
	## ——片段页改终止符后画布仍按旧长渲染）
	if _tl_canvas != null:
		_tl_canvas.clip_lengths = _clip_lengths_map()
		_tl_canvas.set_rows(_ch_rows)

func _on_clip_btn(t: String) -> void:
	match t:
		"新建":
			var cd := ClipData.new()
			cd.clip_name = "clip_%d" % (GameGlobals.editor_clips.size() + 1)
			GameGlobals.editor_clips.append(cd)
			_clip_sel = GameGlobals.editor_clips.size() - 1
			_clip_rsel = _clip_sel ## 【m156 A1 根因①】详情判 _clip_rsel——新建只设 _clip_sel=详情早退空白（"片段剪辑未出现"实锤）
			_refresh_clip_list()
		"删除":
			if _clip_sel >= 0:
				GameGlobals.editor_clips.remove_at(_clip_sel)
				_clip_sel = -1
				_clip_rsel = -1
				_refresh_clip_list()
		"保存片段(danmaku_clip.csv)":
			## 【m155 A1】片段独立落盘（部署态=官方数据可写；编辑器态=项目内同路径语义）
			## 【m204 探针隔离】探针语境不写（守卫见 ContentFS.probe_official_write_guard）
			var clip_body: String = ClipData.save_csv(GameGlobals.editor_clips)
			var ok2: bool = ContentFS.official_write_allowed() and ContentFS.write_text("gameAssetBase/danmaku_clip.csv", clip_body)
			_set_status("片段已保存 danmaku_clip.csv：%s" % ("成功" if ok2 else "失败（只读？）"))
		"预览(按住Z循环)":
			## 【m87 片段预览】按住 Z 循环释放（作者原话）；复用既有浮窗
			if _clip_sel < 0 or _clip_sel >= GameGlobals.editor_clips.size():
				_set_status("片段预览：请先在左侧选择一个片段")
				return
			_open_preview_for_clip(GameGlobals.editor_clips[_clip_sel])

func _clip_drop_event(payload: Dictionary) -> void:
	## 【m151 #6】弹幕事件拖入片段序列（末 tick+1 追加——位置后续帧格条内调）
	if _clip_sel < 0 or _clip_sel >= GameGlobals.editor_clips.size():
		_set_status("先在片段列表选中一个片段再拖入事件")
		return
	var cd: ClipData = GameGlobals.editor_clips[_clip_sel]
	var ev_nm := str(payload.get("name", ""))
	if ev_nm == "":
		return
	var next_tick := 0
	var ks: Array = cd.ticks.keys()
	ks.sort()
	if not ks.is_empty():
		next_tick = int(ks[ks.size() - 1]) + 1
	cd.add_event(next_tick, ev_nm)
	_refresh_clip_detail()
	_set_status("已拖事件 %s 入片段 %s@tick%d——片段页「保存」后随 danmaku_clip.csv 落盘" % [ev_nm, cd.clip_name, next_tick])

func _refresh_clip_detail() -> void:
	for c in _clip_detail.get_children():
		c.queue_free()
	if _clip_rsel < 0 or _clip_rsel >= GameGlobals.editor_clips.size():
		return
	var cd: ClipData = GameGlobals.editor_clips[_clip_sel]
	## 元数据行：名 + 最低长度
	var meta := HBoxContainer.new()
	_clip_detail.add_child(meta)
	var nm := LineEdit.new()
	nm.text = cd.clip_name
	nm.custom_minimum_size = Vector2(220, 0)
	nm.text_changed.connect(func(t: String): cd.clip_name = t.strip_edges().replace("#", ""))
	meta.add_child(nm)
	var len_s := SpinBox.new()
	len_s.min_value = 1
	len_s.max_value = 256 ## 【m87 作者裁定】上限 256（更长交给章节剪辑—— scheme 章节剪辑）
	len_s.value = cd.length_ticks
	len_s.prefix = "最低长度(0.1s) "
	len_s.value_changed.connect(func(v): cd.length_ticks = int(v))
	meta.add_child(len_s)
	var tip := Label.new()
	tip.text = "弹幕片段=可安放数个弹幕事件的时间轴（0.1s/tick）。流程：弹幕页做事件 → 此页组片段 → 角色页把片段挂到 main/sub/rest 槽。长度=火力点节拍对齐的最低长度（角色 Cd 类），上限 256——更长的编排交给章节剪辑。符卡内用 playclips/loopclips 流程播放片段（符卡页伪节点图）。随 danmaku_clip.csv 保存/导出。"
	tip.add_theme_font_size_override("font_size", 12)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_clip_detail.add_child(tip)
	## Flash 式 tick 帧格条（与时间轴页同范式）
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll.custom_minimum_size = Vector2(0, 84)
	_clip_detail.add_child(scroll)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 2)
	scroll.add_child(strip)
	var group := ButtonGroup.new()
	var total := 256 ## 【m157 帧模型（作者令）】一个片段预先 256 帧（顶天）全展示——终止符/逻辑符等特殊帧在满帧轴上安放
	for tick in total:
		var cell := Button.new()
		cell.toggle_mode = true
		cell.button_group = group
		cell.custom_minimum_size = Vector2(44, 64)
		var cnt: int = cd.ticks.get(tick, []).size()
		cell.text = ("%d\n·%d" % [tick % 10, cnt]) if cnt > 0 else str(tick % 10)
		cell.tooltip_text = "第 %d tick（%.1f秒）：%s" % [tick, tick / 10.0,
			"、".join(PackedStringArray(cd.ticks.get(tick, []))) if cnt > 0 else "（空）"]
		cell.button_pressed = (tick == _clip_sel_tick)
		if cd.end_tick > 0 and tick == cd.end_tick - 1:
			## 【m154 A1】终止符格红标（策划案：终止符=整个片段的结束）
			cell.text = "⏹
" + str(tick % 10)
			cell.add_theme_color_override("font_color", Color("b50321"))
			cell.tooltip_text = "⏹ 终止符（片段在此结束——时长 %dtick）" % cd.effective_length()
		cell.pressed.connect(func():
			_clip_sel_tick = tick
			_refresh_clip_detail())
		strip.add_child(cell)
	## 选中 tick 编辑器
	var edit := VBoxContainer.new()
	_clip_detail.add_child(edit)
	if _clip_sel_tick < 0:
		var tip2 := Label.new()
		tip2.text = "点击上方帧格选中一个 0.1秒 tick，然后安放弹幕事件（可多个）。"
		edit.add_child(tip2)
		return
	var sel_l := Label.new()
	sel_l.text = "第 %d tick（%.1f秒）安放：" % [_clip_sel_tick, _clip_sel_tick / 10.0]
	edit.add_child(sel_l)
	for ev_name in cd.ticks.get(_clip_sel_tick, []):
		var row := HBoxContainer.new()
		edit.add_child(row)
		var l := Label.new()
		l.text = "  ▸ " + str(ev_name)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var del := Button.new()
		del.text = "移除"
		del.pressed.connect(func():
			var arr: Array = cd.ticks.get(_clip_sel_tick, [])
			arr.erase(ev_name)
			cd.set_events(_clip_sel_tick, arr)
			_refresh_clip_detail())
		row.add_child(del)
	## 【m157 帧模型】特殊帧安放：选中帧→设为终止符（逻辑符=待作者口径入册）
	var sfb := Button.new()
	sfb.text = "⏹ 设选中帧(%d)为终止符" % _clip_sel_tick
	sfb.focus_mode = Control.FOCUS_NONE
	sfb.tooltip_text = "终止符=整个片段的结束（策划案——代替媒体规定时长）"
	sfb.pressed.connect(func():
		if _clip_sel_tick >= 0 and _clip_sel_tick < 256:
			cd.end_tick = _clip_sel_tick + 1
			cd.bump_snap() ## 【m164 A7】终止符改动→快照失效
			_refresh_clip_detail()
			_tl_sync_lengths() ## 【m173 作者实锤】终止符变了→时间轴块宽随动（clip_lengths 曾只在拖动链路刷）
			_set_status("终止符已设至 tick %d（片段时长 %dtick）" % [_clip_sel_tick, cd.effective_length()]))
	edit.add_child(sfb)
	## 【m167 .thx 代码态（作者批复）】片段导出子文件（自包含引用链）
	var xthx := Button.new()
	xthx.text = "📦 导出 .thx(自包含)"
	xthx.focus_mode = Control.FOCUS_NONE
	xthx.tooltip_text = "代码态 .thx（THX1 头+原文 JSON·非压缩）——片段+引用链事件自包含；他人「打开」即并入（撞名自动 _1 后缀）"
	xthx.pressed.connect(func():
		var sd := FileDialog.new()
		sd.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		sd.filters = PackedStringArray(["*.thx ; THX 子文件（代码态）"])
		sd.current_dir = ProjectSettings.globalize_path(_thx_export_dir()) ## 【m168 作者令】默认固定位置
		sd.file_selected.connect(func(p: String):
			_export_thx_code(p if p.ends_with(".thx") else p + ".thx", "clips", str(cd.clip_name), cd, []))
		add_child(sd)
		sd.popup_centered(Vector2i(900, 600)))
	edit.add_child(xthx)
	## 【m168 场内对话链（作者语义纠正：Dialogic=关卡外对话不做联动；本列=GameKit
	## 自有场内对话——东方原作式对话框，策划案草稿随 m168 专案）】
	var dg := HBoxContainer.new()
	dg.add_theme_constant_override("separation", 6)
	edit.add_child(dg)
	dg.add_child(_shell_cls_v2.make_label("场内对话链", true, 11))
	var dg_e := LineEdit.new()
	dg_e.text = str(cd.dialog)
	dg_e.placeholder_text = "场内对话链引用（占位——对话系统批实现）"
	dg_e.tooltip_text = "关卡场内对话（自机×对战目标、Z 推进——GameKit 自有对话框，非 Dialogic）；对话链条引用名，随对话系统批实现"
	dg_e.text_submitted.connect(func(t: String):
		cd.dialog = t.strip_edges()
		_set_status("片段 %s 场内对话链=%s（占位列已存——CSV 第 6 列随包）" % [cd.clip_name, cd.dialog if cd.dialog != "" else "（空）"]))
	dg.add_child(dg_e)
	var add := HBoxContainer.new()
	edit.add_child(add)
	var ev_o := OptionButton.new()
	for ev in events:
		ev_o.add_item(ev.event_name)
		ev_o.set_item_metadata(ev_o.item_count - 1, ev.event_name)
	add.add_child(ev_o)
	var addb := Button.new()
	addb.text = "安放到该 tick"
	addb.pressed.connect(func():
		if ev_o.selected >= 0:
			cd.add_event(_clip_sel_tick, String(ev_o.get_item_metadata(ev_o.selected)))
			_refresh_clip_detail())
	add.add_child(addb)
	var clear_b := Button.new()
	clear_b.text = "清空该 tick"
	clear_b.pressed.connect(func():
		cd.set_events(_clip_sel_tick, [])
		_refresh_clip_detail())
	add.add_child(clear_b)

## 【m87】片段/符卡预览开器（复用既有浮窗——覆盖模式）
func _open_preview_for_clip(cd: ClipData) -> void:
	if _preview_window != null and is_instance_valid(_preview_window):
		var st := _preview_window.get_child(0) if _preview_window.get_child_count() > 0 else null
		if st != null and st.has_method("set_clip"):
			st.set_clip(cd)
			_preview_window.title = "片段预览 — %s（按住Z循环  Esc=关闭）" % cd.clip_name
			_set_status("片段预览已覆盖为 %s，按住 Z 循环释放" % cd.clip_name)
			return
	_open_preview_window() ## 兜底：无浮窗时走事件开器（需选中事件）
	if _preview_window != null and is_instance_valid(_preview_window):
		var st2 = _preview_window.get_child(0) if _preview_window.get_child_count() > 0 else null
		if st2 != null and st2.has_method("set_clip"):
			st2.set_clip(cd)
			_preview_window.title = "片段预览 — %s（按住Z循环  Esc=关闭）" % cd.clip_name

func _open_preview_for_spell(sp: SpellData) -> void:
	if _preview_window != null and is_instance_valid(_preview_window):
		var st := _preview_window.get_child(0) if _preview_window.get_child_count() > 0 else null
		if st != null and st.has_method("set_spell"):
			st.set_spell(sp)
			_preview_window.title = "符卡预览 — %s（Z=释放  Esc=关闭）" % sp.spell_name
			_set_status("符卡预览已覆盖为 %s，按 Z 释放（playclips 一次/loopclips 循环）" % sp.spell_name)
			return
	_open_preview_window()
	if _preview_window != null and is_instance_valid(_preview_window):
		var st2 = _preview_window.get_child(0) if _preview_window.get_child_count() > 0 else null
		if st2 != null and st2.has_method("set_spell"):
			st2.set_spell(sp)
			_preview_window.title = "符卡预览 — %s（Z=释放  Esc=关闭）" % sp.spell_name


## =============================================================
## 弹幕显示浮窗（作者批复 2026-10-03 终版定义）：
##   独立浮窗（OS Window）里跑迷你舞台（与战场同款 HS 材质/轨道/激光渲染），
##   玩家在该浮窗内按 Z 让角色发射当前选中的单个弹幕事件，Esc 关闭浮窗。
## =============================================================
var _preview_window: Window = null
## 【0.0.9·③】编辑器设置状态
var _show_spin_overlay := true ## 旋转-运动中心覆盖显示（预览/试炼场共用）
var _chara_render := Callable() ## 角色页重渲染（绑定框增删后调用；解决 lambda 自引用）
var _priv_render := Callable() ## 杂兵页重渲染（lambda 自引用方案）

func _open_preview_window() -> void:
	_collect_form()
	var ev := events[selected_idx] if selected_idx >= 0 and selected_idx < events.size() else null
	if ev == null:
		_set_status("弹幕预览：请先在左侧选择一个弹幕事件")
		return
	var errs := ev.compile()
	if not errs.is_empty():
		_set_status("弹幕预览：表达式有错，先做可行性检查——%s" % errs[0])
		return
	## 【作者批复 2026-10-03】浮窗不存在时呼出；已存在时只覆盖被显示的弹幕
	## （旧实现 queue_free+重建 → 二次点击崩溃）
	if _preview_window != null and is_instance_valid(_preview_window):
		var st := _preview_window.get_child(0) if _preview_window.get_child_count() > 0 else null
		if st != null and st.has_method("set_event"):
			st.set_event(ev)
			_preview_window.title = "弹幕预览 — %s（Z=发射  Esc=关闭）" % ev.event_name
			_set_status("弹幕预览已覆盖为 %s，按 Z 发射" % ev.event_name)
			return
	_preview_window = Window.new()
	_preview_window.title = "弹幕预览 — %s（Z=发射  Esc=关闭）" % ev.event_name
	_preview_window.size = Vector2i(460, 560)
	var stage: Node2D = (load(THXKit.kpath("res://addons/thx_gamekit/editor/danmaku_preview_stage.gd")) as GDScript).new()
	stage.ev = ev
	_preview_window.add_child(stage)
	_preview_window.close_requested.connect(func(): _preview_window.queue_free())
	add_child(_preview_window) ## 【空转族修 20261114】随编辑器场景释放（不残留 root）
	_preview_window.show()
	_set_status("弹幕预览已打开：在预览窗内按 Z 发射 %s（可反复按，Esc 关闭）" % ev.event_name)
	## 【批复 2026-10-02】[Z] 的定义已改为"试炼场中让角色发射该弹幕"
	## （battle_arena 预览模式 KEY_Z），本浮窗只是参数速览，不再绑定 Z。
