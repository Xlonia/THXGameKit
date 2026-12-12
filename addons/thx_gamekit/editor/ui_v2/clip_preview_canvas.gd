extends Control
## =============================================================
## clip_preview_canvas —— v2 剪辑工作区·章节演练画面（m149→m195 预览显示专项）
## 场地 400×400 框+网格（与战场同坐标）；片段条=entrance_clips"名@tick"解析；
## 播放头红竖线随底坞时间轴联动（playhead_moved→_cp_refresh→set_state）。
## 【m191 特定帧预览】（A7 快照架构·作者 1203 定稿）+【m195 作者令"专项查找预览
## 显示本身·流畅显示每角色轨迹+弹幕·任意帧流畅（缓存）"】分层重构：
##   Control._draw=底色；子节点三层：
##   ①_bg_sprite（Sprite2D）=背景图（帧 f 生效者——纹理缓存）
##   ②_stage=danmaku_preview_stage（embedded_mode·MultiMesh 弹幕管线——战场同款
##     流畅路径，取代逐弹 draw_texture_rect 直绘的批碎卡顿；position=org/scale=px）
##   ③overlay（Node2D）=场地框/网格/角色剪影+判定圈/假设自机/片段条/播放头/文案
##   帧状态重建（每帧 set_state→_rebuild_frame）：角色=在场门（enter/exit/timeout
##   +【m195 chara_clips 覆盖门：运动不越过角色片段左右侧——有搭载片段的角色运动
##   只在首片段 tick~末片段 tick+len 内生效】）+moves 积分（phy 自入场起·连续增量/
##   跳变全量）；弹幕=ensure_snap 查表（相对火力点·全过期裁剪）。
## 纯显示层（无交互——拖拽/步进在底坞时间轴）。无 class_name（自定位挂接）。
## =============================================================
const C_CANVAS := Color("141419")
const C_BORDER := Color("33333d")
const C_TEXT_DIM := Color("9a9aa5")
const C_TEXT := Color("e8e8e8")
const C_ACCENT := Color("b50321")
const C_CLIP := Color("3bc5ff")
const C_CHAR := Color(0.32, 0.86, 1.0, 0.92)
const C_CHAR_RING := Color(0.95, 0.55, 0.85, 0.85)
const C_TRAIL := Color(0.32, 0.86, 1.0, 0.35)
const C_DEFAULT_ORIGIN := Vector2(200.0, 120.0)
const MAX_DRAW_BULLETS := 1200 ## 帧弹上限（MultiMesh 管线——chapter_preview 同款红线族）
const SNAP_MAX_FRAMES := 7200 ## 快照采样上限（【m176 B1 D-01】2 分钟——长片段后半段缺失修复）

var rows: Array = [] ## 章节编辑副本（同源 _ch_rows）
var lengths: Dictionary = {} ## 片段名 → tick 长度
var playhead := 0
var edit_row := -1 ## 【m193 作者实测"拖了角色/运动/片段还是没轨迹"根修】>=0=锁定编辑章
## （时间轴双击进章=章节剪辑模式只显本章·播放头=章内帧——画布此前不知道编辑对象，
## _chapter_at 全链自动选章=选到别的章→作者拖进编辑章的数据全不在重建里→圈静止/无弹幕）

## —— 【m195】分层渲染节点 ——
var _bg_sprite: Sprite2D = null ## 背景图层（z 底——帧 f 生效背景）
var _stage: Node2D = null ## danmaku_preview_stage（MultiMesh 弹幕——战场同款管线）
var _overlay: Node2D = null ## 前景层（框/角色/片段条/播放头/文案）
var _org := Vector2(10, 10) ## 场地原点（布局算得——stage/bg/overlay 共用）
var _px := 0.9 ## 场地像素比
## —— 【m198 作者令】预览投射=**1:1 像素基准+缩放**（不再整体拉伸压缩）：
## fit_mode=true（默认）=自适应屏幕高度；1:1（px=1.0）场地 400px 超视口=外层
## ScrollContainer 滚动条；滚轮=画布缩放（角色界面预览同款 ×1.12·0.5~3）
var zoom := 1.0
var fit_mode := true
var _fit_vp_h := 400.0 ## 适配基准（宿主传 ScrollContainer 视口高）

func set_fit_viewport(h: float) -> void:
	_fit_vp_h = maxf(h, 120.0)
	if fit_mode:
		_sync_layout()
		queue_redraw()

func zoom_in() -> void:
	fit_mode = false
	zoom = clampf(zoom * 1.12, 0.5, 3.0)
	_sync_layout()
	queue_redraw()

func zoom_out() -> void:
	fit_mode = false
	zoom = clampf(zoom / 1.12, 0.5, 3.0)
	_sync_layout()
	queue_redraw()

func zoom_100() -> void:
	## 【m198 作者令】1:1 每像素对应（基准规格——玩家可点此按钮使用）
	fit_mode = false
	zoom = 1.0
	_sync_layout()
	queue_redraw()

func zoom_fit() -> void:
	## 默认规格=自适应屏幕高度（进入编辑器默认）
	fit_mode = true
	_sync_layout()
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	## 【m198】滚轮=画布缩放（角色界面预览同款——视口移动=外层滚动条）
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom = clampf(zoom * (1.12 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12), 0.5, 3.0)
		fit_mode = false
		_sync_layout()
		queue_redraw()
		accept_event()

## —— 帧状态重建缓存（m191）——
var _last_f := -1 ## 上次重建帧（连续+1=增量 phy 步进；跳变=全量重积）
var _phy_memo: Dictionary = {} ## phy 表达式编译缓存（key→[ex_x, ex_y, ex_s]）
var _phy_pos: Dictionary = {} ## base→{tick, pos} phy 积分状态（增量步进基础）
var _snap_memo: Dictionary = {} ## 片段名→snap_d（ensure_snap ver 失效自重建）
var _bg_memo: Dictionary = {} ## 背景名→Texture2D
var _db_memo: Dictionary = {} ## 角色名→CharaDB 行（判定圈数据）
var _frame_bullets: Array = [] ## 帧 f 弹幕绝对位（场地 0..400 坐标——探针断言+stage 消费）
var _frame_chars: Array = [] ## 帧 f 在场角色 [{name,pos,row}]
var _frame_bg: Texture2D = null ## 帧 f 生效背景
var _frame_ch: Dictionary = {} ## 帧 f 覆盖章（信息大字用）

func set_state(r: Array, ph: int, lens: Dictionary, edit_ri: int = -1) -> void:
	rows = r
	playhead = ph
	lengths = lens
	edit_row = edit_ri ## 【m193】编辑章锁定（-1=全链自动选章）
	_rebuild_frame(ph)
	queue_redraw()

## —— 全部片段条（跨章节摊平）：[{name, tick_f, len_f, ch}]；【m193】锁定编辑章=只取本章
## （编辑模式播放头=章内帧——全链带会错亮异章片段）；【m197 单位对账】横带统一**帧**
## （此前块=tick 播放头=帧——6 倍错位；入场裁剪 len（帧）同步反映）
func _clips() -> Array:
	var out: Array = []
	for ci in rows.size():
		var ch: Dictionary = rows[ci]
		if edit_row >= 0 and ci != edit_row:
			continue
		for seg in str(ch.get("entrance_clips", "")).split(";", false):
			var at := seg.find("@")
			var nm := seg.substr(0, at) if at >= 0 else seg
			var tk := seg.substr(at + 1).to_int() if at >= 0 else 0
			var ln := -1
			if at >= 0:
				var tp := seg.substr(at + 1).strip_edges().split(":")
				if tp.size() >= 2 and tp[1].strip_edges().is_valid_int():
					ln = maxi(tp[1].strip_edges().to_int(), 1) ## 【m197】入场裁剪 len=帧（同 chapter_preview 口径）
			var nat: int = int(lengths.get(nm, 100)) * ChapterData.TICK_FRAMES
			var ln_f: int = (ln * ChapterData.TICK_FRAMES if ln > 0 else nat)
			out.append({"name": nm, "tick_f": tk * ChapterData.TICK_FRAMES, "len_f": ln_f, "ch": str(ch.get("id", ""))})
	return out

func _active() -> Dictionary:
	for c in _clips():
		if playhead >= int(c["tick_f"]) and playhead < int(c["tick_f"]) + int(c["len_f"]):
			return c
	return {}

func _ready() -> void:
	custom_minimum_size = Vector2(300, 240) ## 【m197】降下限（小窗不溢出底坞——EXPAND 自适应吃满中央区）
	clip_contents = true
	## 【m195 预览显示专项】分层装配（渲染序=树序：背景→弹幕→前景）
	_bg_sprite = Sprite2D.new()
	_bg_sprite.centered = false
	_bg_sprite.modulate = Color(1, 1, 1, 0.85)
	add_child(_bg_sprite)
	var stage_cls: GDScript = load(THXKit.kpath("res://addons/thx_gamekit/editor/danmaku_preview_stage.gd"))
	if stage_cls != null:
		_stage = stage_cls.new()
		_stage.embedded_mode = true ## 外控 position/scale（_sync_layout）
		add_child(_stage)
	_overlay = _PreviewOverlay.new()
	_overlay.host = self
	_overlay.z_index = 10
	add_child(_overlay)
	resized.connect(_sync_layout)
	call_deferred("_sync_layout")

## 布局同步（org/px→背景与弹幕舞台变换；场地 400×400→px 缩放）
func _sync_layout() -> void:
	## 【m198 作者令】投射基准：fit=自适应屏幕高度（默认规格）/手动=zoom（1:1=每
	## 像素对应——场地超视口=外层 ScrollContainer 滚动条，**不整体拉伸压缩**）；
	## 原点=左上定锚（滚动语义——不再垂直居中）；内容尺寸驱动 min（外层滚动）
	_px = ((maxf(_fit_vp_h - 64.0, 120.0) / 400.0) if fit_mode else zoom)
	_org = Vector2(12, 12)
	custom_minimum_size = Vector2(400.0 * _px + 24.0, 400.0 * _px + 64.0) ## 场地+片段条带
	if _bg_sprite != null:
		_bg_sprite.position = _org
		if _frame_bg != null:
			var k := 400.0 / maxf(float(_frame_bg.get_height()), 1.0)
			_bg_sprite.scale = Vector2(k, 1.0) * _px
	if _stage != null:
		_stage.position = _org
		_stage.scale = Vector2(_px, _px)

## =============================================================
## 帧状态重建（A7 锚点语义）
## =============================================================
## 帧覆盖章：激活片段所属章；无激活=已开始（片段帧区间含 f）最近章；全无=首章
## 【m197 单位对账】tick→帧（×TICK_FRAMES）——此前 tick 直接当帧比=6 倍错位
func _chapter_at(f: int) -> Dictionary:
	var best: Dictionary = {}
	var best_tk := -1
	var first: Dictionary = {}
	for ch in rows:
		if first.is_empty():
			first = ch
		var started := false
		for seg in str(ch.get("entrance_clips", "")).split(";", false):
			var at := seg.find("@")
			var tk := (seg.substr(at + 1).to_int() if at >= 0 else 0) * ChapterData.TICK_FRAMES
			var nm := seg.substr(0, at) if at >= 0 else seg
			if tk <= f and f < tk + int(lengths.get(nm, 100)) * ChapterData.TICK_FRAMES:
				started = true
				break
		if started:
			var ck := rows.find(ch)
			if ck > best_tk:
				best_tk = ck
				best = ch
	if best.is_empty():
		## 无激活片段——取已开始（片段 tick<=f）的最近章，全无=首章
		for ch in rows:
			for seg in str(ch.get("entrance_clips", "")).split(";", false):
				var at2 := seg.find("@")
				var tk2 := (seg.substr(at2 + 1).to_int() if at2 >= 0 else 0) * ChapterData.TICK_FRAMES
				if tk2 <= f and rows.find(ch) >= best_tk:
					best_tk = rows.find(ch)
					best = ch
					break
	return best if not best.is_empty() else first

## phy 表达式编译（chapter_flow._phy_exprs 同语义同源——DanmakuExpr·x;y;speed·
## 上下文 t=段内帧+tx/ty=运动目标【m191 点46】——预览取假设自机 (60,200) 同款默认）
func _phy_exprs(key: String) -> Array:
	if not _phy_memo.has(key):
		var segs := EntityOps._split_top(key) ## 同 chapter_flow（嵌套括号安全拆分）
		var exs: Array = []
		for i in 3:
			var ex := DanmakuExpr.new()
			var src: String = segs[i].strip_edges() if i < segs.size() else ""
			if src == "":
				src = "1" if i == 2 else "0"
			if not ex.compile(src.replace(">>", ">").replace("<<", "<"), PackedStringArray(["t", "tx", "ty"])):
				ex = null
			exs.append(ex)
		_phy_memo[key] = exs
	return _phy_memo[key]

## 角色帧位置：moves 编排积分到 f（kfs 二次贝塞尔纯求值 / phy 步进积分）
## active_from=运动有效起始帧（【m194 作者令】不越过出场时刻——phy 累积从 max(段tick,入场) 起·
## 与内核流式语义一致：入场前 skip 不积分=出场起步进）
func _motion_pos(moves_cell: String, base: String, f: int, enter_pos: Vector2, active_from: int = -1) -> Variant:
	var kfs: Array = []
	var phys: Array = []
	for mv in ChapterData.parse_moves(moves_cell):
		if str(mv.get("name", "")) != base:
			continue
		if mv.has("phy"):
			phys.append(mv)
		else:
			kfs.append(mv)
	if kfs.is_empty() and phys.is_empty():
		return null
	## phy 函数形态（激活段=最新 tick<=f 的条目；连续播放增量续积·跳变/段切换全量重积）
	if not phys.is_empty():
		phys.sort_custom(func(a, b): return int(a["tick"]) < int(b["tick"]))
		var active: Dictionary = {}
		for pf in phys:
			if f >= int(pf["tick"]):
				active = pf
		if active.is_empty():
			return enter_pos
		var t0: int = int(active["tick"])
		if active_from > t0:
			t0 = active_from ## 入场前段时不计（运动自入场起积——内核同语义）
		var exs: Array = _phy_exprs(str(active["phy"]))
		var ex_x = exs[0] ## DanmakuExpr=RefCounted 非Expression（类型标注会炸——免标注）
		var ex_y = exs[1]
		var ex_s = exs[2]
		var seg: Dictionary = _phy_pos.get(base, {})
		## 连续续积条件：同段且上次积分帧严格落后于 f（f==t_f+1）
		var cont := (not seg.is_empty()) and int(seg.get("tick", -1)) == t0 \
			and f == int(seg.get("t_f", -1)) + 1
		var pos: Vector2 = (seg["pos"] as Vector2) if cont else enter_pos
		var t_from: int = (int(seg["t_f"]) - t0) if cont else 0 ## 上次已积至 t_f-t0-1——续积自该步起
		while t_from < f - t0:
			var tctx := {"t": float(t_from), "tx": C_DEFAULT_ORIGIN.x, "ty": C_DEFAULT_ORIGIN.y} ## 【m191 点46】预览目标=默认火力点（假设自机参照域）
			var vx: float = ex_x.execute_dict(tctx, 0.0) if ex_x != null else 0.0
			var vy: float = ex_y.execute_dict(tctx, 0.0) if ex_y != null else 0.0
			var spd: float = ex_s.execute_dict(tctx, 1.0) if ex_s != null else 1.0
			pos += Vector2(vx, vy) * spd
			t_from += 1
		_phy_pos[base] = {"tick": t0, "pos": pos, "t_f": f}
		return pos
	## kfs 贝塞尔（de Casteljau——纯求值无状态）
	if not kfs.is_empty():
		kfs.sort_custom(func(a, b): return int(a["tick"]) < int(b["tick"]))
		var p0 := enter_pos
		var t0k := 0
		var target := p0
		for kf in kfs:
			var kt := int(kf["tick"])
			if f < kt:
				var denom := kt - t0k
				var u := 0.0 if denom <= 0 else clampf(float(f - t0k) / float(denom), 0.0, 1.0)
				var p1: Vector2 = kf["pos"]
				var ctrl: Vector2 = p0.lerp(p1, 0.5) if not bool(kf.get("has_ctrl", false)) else (kf["ctrl"] as Vector2)
				var q0 := p0.lerp(ctrl, u)
				var q1 := ctrl.lerp(p1, u)
				target = q0.lerp(q1, u)
				break
			p0 = kf["pos"]
			t0k = kt
			target = p0
		return target
	return null

func _chara_row(nm: String) -> Dictionary:
	if _db_memo.is_empty():
		for d in CharaDB.load_all():
			_db_memo[str(d.get("Name", ""))] = d
	return _db_memo.get(nm, {})

## 事件解析（【m192 根修】五级=工作集>THXKit.mod>THXKit.official>GameGlobals.mod>
## GameGlobals.official——此前两级链漏工作集=新建事件片段快照静默 0 弹=剪辑预览
## "一直不行"根因；GameGlobals 与 THXKit 为独立池域（编辑器域 mod/官方在此））
func _resolve_event(ev_name: String) -> DanmakuEventData:
	var e: DanmakuEventData = THXKit.resolve_event_by_name(ev_name)
	if e != null:
		return e
	return GameGlobals.get_event(ev_name)

func _resolve_clip(clip_name: String) -> ClipData:
	for c in GameGlobals.editor_clips:
		if str(c.clip_name) == clip_name:
			return c as ClipData
	return THXKit.resolve_clip(clip_name)

func _snap_of(nm: String) -> Dictionary:
	var cd: ClipData = _resolve_clip(nm)
	if cd == null:
		return {}
	var d: Dictionary = cd.ensure_snap(Callable(self, "_resolve_event"), SNAP_MAX_FRAMES)
	return d

## 背景纹理（battle_arena._ch_bg_load 同语义多路径——ContentFS 优先）
func _bg_tex(name_txt: String) -> Texture2D:
	var t := name_txt.strip_edges()
	if t == "":
		return null
	if _bg_memo.has(t):
		return _bg_memo[t]
	var tex: Texture2D = null
	for rel2 in [t, "gameAssetBase/bg/" + t, "addons/thx_gamekit/data/bg/" + t,
			"gameAssetBase/bg/" + t + ".png", "gameAssetBase/bg/" + t + ".bmp",
			"addons/thx_gamekit/data/bg/" + t + ".png"]:
		var rp := ContentFS.rpath(rel2)
		if rp != "" and not rp.begins_with("res://"):
			tex = ContentFS.load_texture(rp)
			if tex != null:
				break
	if tex == null:
		for p in [t, THXKit.kpath("res://addons/thx_gamekit/data/bg/") + t]:
			if ResourceLoader.exists(p):
				tex = load(p)
				break
	if tex == null:
		for ext in [".png", ".bmp"]:
			var p2: String = THXKit.kpath("res://addons/thx_gamekit/data/bg/") + t + ext
			if ResourceLoader.exists(p2):
				tex = load(p2)
				break
	_bg_memo[t] = tex
	return tex

## 帧状态重建主体：背景+角色+弹幕（A7 锚点查表）
func _rebuild_frame(f: int) -> void:
	_frame_bullets.clear()
	_frame_chars.clear()
	_frame_bg = null
	_frame_ch = {}
	if rows.is_empty():
		_phy_pos.clear()
		_last_f = f
		return
	var jump := not (f == _last_f + 1 or f == _last_f)
	if jump:
		_phy_pos.clear() ## 跳变=积分状态全量重置（出场位重积）
	## 章选择：锁定编辑章（时间轴双击进章=章节剪辑模式·播放头=章内帧——直接用该章）
	## 否则全链自动选章（关卡剪辑跨章视图）
	var ch: Dictionary = (rows[edit_row] if edit_row >= 0 and edit_row < rows.size() else _chapter_at(f))
	_frame_ch = ch
	_last_f = f
	if ch.is_empty():
		return
	## ①背景：background 单元"名[@tick]"→帧 f 生效者（最新 tick<=f）
	var bg_nm := ""
	for bg in ChapterData.parse_bg_cell(str(ch.get("background", ""))):
		if int(bg["tick"]) <= f:
			bg_nm = str(bg["name"])
	if bg_nm != "":
		_frame_bg = _bg_tex(bg_nm)
	## ②角色：出入场门（enter<=f<离场）+moves 积分——【m194】运动不越过出场区间
	## （timeout 同门 D-05）；【m195 作者令】**运动不越过角色片段左右侧**——有搭载
	## 片段的角色运动只在首片段 tick~末片段 tick+len 内生效（与内核 moves_tick 同门）
	var moves_cell := str(ch.get("moves", ""))
	var clip_span := {}
	for cc2 in ChapterData.parse_chara_clips(str(ch.get("chara_clips", ""))):
		var cbase: String = str(ChapterData.split_chara_tag(str(cc2["chara"]))["base"])
		var ct: int = int(cc2["tick"])
		var cl: int = int(cc2.get("len", -1))
		if cl <= 0:
			cl = int(lengths.get(str(cc2["clip"]), 100)) * ChapterData.TICK_FRAMES
		if not clip_span.has(cbase):
			clip_span[cbase] = {"first": ct, "last": ct + maxi(cl, 1)}
		else:
			var sp0: Dictionary = clip_span[cbase]
			sp0["first"] = mini(int(sp0["first"]), ct)
			sp0["last"] = maxi(int(sp0["last"]), ct + maxi(cl, 1))
	for ce in ChapterData.parse_char_entries(str(ch.get("chars", ""))):
		var nm := str(ce["name"])
		var out_f := int(ce["exit"])
		var tout := int(ce.get("timeout", -1))
		if tout > 0:
			var tf := int(ce["enter"]) + tout
			out_f = (mini(out_f, tf) if out_f >= 0 else tf)
		var base_nm := str(ce.get("base", nm))
		if clip_span.has(base_nm):
			var sp2: Dictionary = clip_span[base_nm]
			if f < int(sp2["first"]) or f >= int(sp2["last"]):
				continue ## 运动不越过角色片段左右侧（片段区间外角色不显示=运动冻结）
		if int(ce["enter"]) <= f and (out_f < 0 or f < out_f):
			var ep: Vector2 = ce["pos"]
			var pv: Variant = _motion_pos(moves_cell, nm, f, ep, int(ce["enter"]))
			_frame_chars.append({"name": nm, "pos": (pv if pv != null else ep), "row": _chara_row(base_nm)})
	## ③弹幕：entrance+chara 片段调度→快照查表（tick<=f 且 f<tick+expire——全过期裁剪）
	## 【m197 作者令"弹幕凭空在错误位置"根修】origin=**发射帧冻结**语义（与宿主/
	## chapter_preview 实例化一致）——快照=相对发射点坐标序列，发射点=**发射帧那刻
	## 的角色位**（回溯求值），不随当前帧角色移动而变（此前用当帧位=弹幕群整体随
	## 角色平移="卡壳/错误位置"实感）
	var chara_pos := {}
	for fc in _frame_chars:
		chara_pos[str(fc["name"])] = fc["pos"]
	## 发射帧位表：base → 该角色在帧 t 的位置（回溯求值——moves 确定性积分）
	var chara_pos_at := {}
	for ce3 in ChapterData.parse_char_entries(str(ch.get("chars", ""))):
		var nm3 := str(ce3["name"])
		chara_pos_at[nm3] = func(t: int) -> Vector2:
			var pv3: Variant = _motion_pos(moves_cell, nm3, t, ce3["pos"], int(ce3["enter"]))
			return (pv3 if pv3 != null else ce3["pos"])
	for en in ChapterData.parse_entrance(str(ch.get("entrance_clips", ""))):
		## entrance（章级调度）origin=发射帧首位在场角色位（回溯）·无=默认
		var eo: Vector2 = C_DEFAULT_ORIGIN
		for ce4 in ChapterData.parse_char_entries(str(ch.get("chars", ""))):
			var t4: int = int(en["tick"])
			if int(ce4["enter"]) <= t4 and (int(ce4["exit"]) < 0 or t4 < int(ce4["exit"])):
				eo = chara_pos_at[str(ce4["name"])].call(t4)
				break
		_collect_snap_bullets(str(en["name"]), int(en["tick"]), f, eo, int(en.get("len", -1)))
	for cc in ChapterData.parse_chara_clips(str(ch.get("chara_clips", ""))):
		## chara_clips origin=**发射帧（tick）该角色位**（冻结——不再用当帧位）
		var co: Vector2 = C_DEFAULT_ORIGIN
		if chara_pos_at.has(str(cc["chara"])):
			co = chara_pos_at[str(cc["chara"])].call(int(cc["tick"]))
		_collect_snap_bullets(str(cc["clip"]), int(cc["tick"]), f, co, int(cc.get("len", -1)))
	## 【m195 预览显示专项】分层消费：背景 sprite+弹幕 MultiMesh 舞台+前景重绘
	## （stage 本地逻辑坐标=400×400·position=org/scale=px 由 _sync_layout——
	##  snap_bullets 直接给场地 0..400 坐标，弹幕绘制走战场同款 MultiMesh 管线）
	if _bg_sprite != null:
		_bg_sprite.texture = _frame_bg
		if _frame_bg != null:
			var kbg := 400.0 / maxf(float(_frame_bg.get_height()), 1.0)
			_bg_sprite.scale = Vector2(kbg, 1.0) * _px
	if _stage != null:
		_stage.snap_bullets = _frame_bullets.duplicate(false)
		if _stage.get("_mm_layer") != null:
			_stage._mm_layer.queue_redraw()
		_stage.queue_redraw()
	if _overlay != null:
		_overlay.queue_redraw()

## 单条片段调度→快照 frames_map[f-tick] 绝对位收集（A7 时间裁剪：tick+expire<=f 跳过）
func _collect_snap_bullets(nm: String, tick: int, f: int, origin: Vector2, len_cap: int) -> void:
	if tick > f:
		return
	var snap_d: Dictionary = _snap_of(nm)
	if snap_d.is_empty():
		return
	var exp_f: int = int(snap_d.get("expire_frame", 0))
	if len_cap > 0:
		exp_f = mini(exp_f, len_cap)
	if exp_f <= 0 or tick + exp_f <= f:
		return ## 全过期时间裁剪（作者 1203 定稿）
	var rel_f: int = f - tick
	if rel_f < 0 or rel_f >= exp_f:
		return
	var frames_map: Dictionary = snap_d.get("frames", {}) as Dictionary
	if not frames_map.has(rel_f):
		return
	for item0 in (frames_map[rel_f] as Array):
		if _frame_bullets.size() >= MAX_DRAW_BULLETS:
			return
		var item: Dictionary = item0 as Dictionary
		if item.has("laser"):
			var abs_pts := PackedVector2Array()
			for pt in (item["laser"] as PackedVector2Array):
				abs_pts.append(origin + pt)
			_frame_bullets.append({"laser": abs_pts, "lw": float(item.get("lw", 2.0)), "col": item["col"]})
		else:
			_frame_bullets.append({
				"pos": origin + (item["rel"] as Vector2),
				"rot": float(item["rot"]),
				"tex": item["tex"],
				"scale": float(item["scale"]),
				"col": item["col"],
			})

func _draw() -> void:
	## 【m195】Control 自身只画底色——前景全在 overlay（子节点层），弹幕走 MultiMesh 舞台
	draw_rect(Rect2(Vector2.ZERO, size), C_CANVAS)

## =============================================================
## 【m195 预览显示专项】前景叠层（场地框/网格/角色剪影+判定圈/假设自机/
## 片段条/播放头/信息大字/空态文案）——host=画布（org/px/帧重建数据）
## =============================================================
class _PreviewOverlay extends Node2D:
	var host: Control = null

	func _draw() -> void:
		if host == null:
			return
		var org: Vector2 = host._org
		var px: float = host._px
		var f: int = int(host.playhead)
		draw_rect(Rect2(org, Vector2(400, 400) * px), host.C_BORDER, false, 1.0)
		var g := 0.0
		while g <= 400.0:
			draw_line(org + Vector2(g * px, 0), org + Vector2(g * px, 400 * px), Color(1, 1, 1, 0.04), 1.0)
			draw_line(org + Vector2(0, g * px), org + Vector2(400 * px, g * px), Color(1, 1, 1, 0.04), 1.0)
			g += 50.0
		var fnt: Font = ThemeDB.fallback_font
		## 假设自机参照（46 条项目设置 assumed_player）
		var ap_nm: String = str(THXKit.scenario_cfg.get("assumed_player", "")).strip_edges()
		if ap_nm != "" and fnt != null:
			var ap_p := org + Vector2(60, 200) * px
			draw_circle(ap_p, 6.0 * px, Color(0.25, 0.55, 0.3, 0.7))
			draw_arc(ap_p, 9.0 * px, 0.0, TAU, 24, Color(0.4, 0.85, 0.5, 0.8), 1.6)
			draw_string(fnt, ap_p + Vector2(-24, -13), "自机:" + ap_nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.8, 1.0, 0.85, 0.9))
		## 角色配置：在场角色——【m197 作者令】**角色贴图显示**（CharaTex 同 firemap
		## 绘制——贴图居中+判定圈叠加；无贴图回落剪影圈）
		for fc0 in (host._frame_chars as Array):
			var fc: Dictionary = fc0
			var p: Vector2 = org + (fc["pos"] as Vector2) * px
			var row: Dictionary = fc["row"]
			var jr: float = float(row.get("Determine", 3)) * (float(row.get("Hit_Scale", 1)) if float(row.get("Hit_Scale", 1)) > 0.0 else 1.0) * px
			var shape := str(row.get("Hit_Shape", "circle")).strip_edges()
			if shape == "box":
				draw_rect(Rect2(p - Vector2(jr, jr), Vector2(jr, jr) * 2.0), Color(host.C_CHAR_RING.r, host.C_CHAR_RING.g, host.C_CHAR_RING.b, 0.18), true, 1.0)
				draw_rect(Rect2(p - Vector2(jr, jr), Vector2(jr, jr) * 2.0), host.C_CHAR_RING, false, 1.2)
			else:
				draw_circle(p, jr, Color(host.C_CHAR_RING.r, host.C_CHAR_RING.g, host.C_CHAR_RING.b, 0.16))
				draw_arc(p, jr, 0.0, TAU, 24, host.C_CHAR_RING, 1.2)
			var ct: Dictionary = CharaTex.get_chara(str(row.get("Name", "")), str(row.get("NameZH", "")))
			if not ct.is_empty() and ct.get("tex") != null:
				var tex: Texture2D = ct["tex"]
				var reg: Rect2 = CharaTex.frame_region(ct, 0)
				var w: float = float(ct["fw"]) * px
				var h: float = float(ct["fh"]) * px
				draw_texture_rect_region(tex, Rect2(p - Vector2(w, h) / 2.0, Vector2(w, h)), reg)
			else:
				draw_circle(p, 7.0 * px, Color(0.18, 0.35, 0.55, 0.75))
				draw_arc(p, 9.0 * px, 0.0, TAU, 24, host.C_CHAR, 1.8)
			if fnt != null:
				draw_string(fnt, p + Vector2(-20, -13), str(fc["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.92, 0.96, 1.0, 0.95))
		## 片段条（场地下沿横带——【m197】帧单位统一：块/播放头/激活判定全帧）
		var clips: Array = host._clips()
		var band_y := org.y + 400.0 * px + 4.0
		if band_y + 26.0 > host.size.y:
			band_y = host.size.y - 26.0
		var max_f := 10
		for c in clips:
			max_f = maxi(max_f, int(c["tick_f"]) + int(c["len_f"]))
		var bw: float = host.size.x - 20.0
		for c in clips:
			var x0 := 10.0 + bw * float(int(c["tick_f"])) / float(max_f)
			var x1 := 10.0 + bw * float(int(c["tick_f"]) + int(c["len_f"])) / float(max_f)
			var act: bool = f >= int(c["tick_f"]) and f < int(c["tick_f"]) + int(c["len_f"])
			var rect := Rect2(Vector2(x0, band_y), Vector2(maxf(x1 - x0, 3.0), 16.0))
			draw_rect(rect, Color(host.C_CLIP.r, host.C_CLIP.g, host.C_CLIP.b, 0.65 if act else 0.25))
			if act:
				draw_rect(rect, host.C_CLIP, false, 1.5)
			if fnt != null:
				draw_string(fnt, rect.position + Vector2(3, 12), str(c["name"]),
					HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 4, 10, host.C_TEXT if act else host.C_TEXT_DIM)
		## 播放头（横带竖线——帧）
		var hx := 10.0 + bw * float(f) / float(max_f)
		draw_line(Vector2(hx, band_y - 2), Vector2(hx, band_y + 18), host.C_ACCENT, 1.5)
		## 激活信息大字
		var act2: Dictionary = host._active()
		var chname := ""
		for ch3 in host.rows:
			if str(ch3.get("id", "")) == str(act2.get("ch", "")):
				chname = "%s（%s）" % [str(ch3.get("name", "")), str(ch3.get("id", ""))]
		if fnt != null:
			var head := "tick %d　%s" % [f, ("▶ %s｜%s" % [str(act2.get("name", "")), chname]) if not act2.is_empty() else "（间隔——无激活片段）"]
			draw_string(fnt, Vector2(10, 18), head, HORIZONTAL_ALIGNMENT_LEFT, host.size.x - 16, 13,
				host.C_TEXT if not act2.is_empty() else host.C_TEXT_DIM)
		## 空态提示（整章全空才出现——【m194】有角色不再误导"暂无片段"）
		var ch_empty := true
		var src_ch: Dictionary = (host.rows[host.edit_row] if host.edit_row >= 0 and host.edit_row < host.rows.size() else host._chapter_at(f))
		if not src_ch.is_empty():
			ch_empty = str(src_ch.get("chars", "")).strip_edges() == "" \
				and str(src_ch.get("entrance_clips", "")).strip_edges() == "" \
				and str(src_ch.get("chara_clips", "")).strip_edges() == "" \
				and str(src_ch.get("moves", "")).strip_edges() == ""
		if clips.is_empty() and (host._frame_chars as Array).is_empty() and ch_empty and fnt != null:
			draw_string(fnt, Vector2(10, host.size.y / 2.0),
				"本章暂无内容——在下方时间轴拖入角色/片段（素材库双击片段亦可）", HORIZONTAL_ALIGNMENT_LEFT, host.size.x - 16, 11, host.C_TEXT_DIM)
