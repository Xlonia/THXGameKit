extends Node2D
## =============================================================
## chapter_preview —— A7 章节运行预览副本（v2.2 完整闭环）
## 原理链：
##   1. ChapterFlow 真实驱动（从选定章 cur_ri 起步，全信号接线：
##      op_requested / entrance / char_entered / char_exited /
##      char_driven / background_changed / chapter_started / flow_finished）
##   2. ClipData 快照缓存（作者 1203 架构定稿）：
##      - 相对火力点位置序列（与角色运动解耦，改 moves 零重建）
##      - 随机变量冻结（确定性采样）
##      - 全过期时间裁剪（tick + expire_frame <= anchor 直接跳过）
##      - 锚点进行中片段查表瞬时还原（零历史累积卡顿）
##   3. 多片段并发播放（同轨消费 entrance_clips 与触发器 playclips，
##      彻底根除 set_clip 清场与 _clip_playing 重入死锁）
##   4. 角色出场剪影与 moves 运动轨迹渲染（chars/moves 实时可视化）
## 无 class_name（自定位挂接）。
## =============================================================
const C_CANVAS := Color("141419")
const C_BORDER := Color("3b3b4a")
const C_CHAR := Color(0.32, 0.86, 1.0, 0.92)
const C_CHAR_RING := Color(0.95, 0.55, 0.85, 0.85)
const C_TRAIL := Color(0.32, 0.86, 1.0, 0.35)
const C_DEFAULT_ORIGIN := Vector2(200.0, 120.0)
const STAGE_POS := Vector2(10.0, 36.0)
const STAGE_SIZE := 400.0
const MAX_SNAP_BULLETS := 2000 ## 预览总弹数红线（与 danmaku_preview_stage 一致）
const MAX_ACTIVE_SNAPS := 24 ## 并发快照实例上限（防高频脚本雪崩）

var rows: Array = [] ## 章节链（工作集 _ch_rows 同源）
var cur_ri := 0 ## 当前预览起始章 idx
var flow: Node = null ## ChapterFlow 实例
var stage: Node2D = null ## danmaku_preview_stage（内嵌复用 HS MultiMesh 管线）
var lt := 0 ## 章节局部帧（60fps）——唯一预览时基（F1：与 flow 同步 1:1）
var start_tick := 0 ## 锚点帧（=编辑器播放头——裁剪与起播基准）
var paused := false
var lengths: Dictionary = {} ## 片段名→时长（clip ticks）

var _sched: Array = [] ## 当前章入场片段调度 [{name, tick, clip, snap, expire_frame, fired, pruned}]
var _active_snaps: Array = [] ## 进行中的快照实例 [{name, start_frame, snap, expire_frame, origin, source}]
var _chars: Dictionary = {} ## 角色名 -> {pos: Vector2, active: bool, trail: PackedVector2Array}
var _op_log: Array = [] ## 消费到的脚本指令历史（供探针与诊断）
var _thr_fired: Dictionary = {} ## threshold 触发器上升沿锁存（章内防 chaptertime>=N 每帧雪崩）
var _last_toast := ""
var _toast_ttl := 0
var _bg_name := ""
var _active_ch_id := ""
var _pruned_count := 0
var _loop_len := 1200
var _initialized_flow := false
var _flow_done_flag := false
var _missing_clips: Array = []

var _cap_lbl: Label = null
var _info_lbl: Label = null
var _pause_btn: Button = null
var _overlay: Node2D = null

func setup(rows_: Array, ri: int, lengths_: Dictionary, start: int = 0) -> void:
	rows = rows_
	cur_ri = clampi(ri, 0, maxi(rows_.size() - 1, 0))
	lengths = lengths_
	start_tick = maxi(start, 0)

func _ready() -> void:
	_cap_lbl = Label.new()
	_cap_lbl.text = "章节运行预览（A7 v2.2——快照缓存·全信号·角色渲染）"
	_cap_lbl.position = Vector2(10, 6)
	_cap_lbl.add_theme_font_size_override("font_size", 12)
	add_child(_cap_lbl)

	## 1. 内嵌弹幕渲染舞台（必须走 THXKit.kpath 兼容 th75 子模块与 THXGameKit 本部）
	var stage_cls: GDScript = load(THXKit.kpath("res://addons/thx_gamekit/editor/danmaku_preview_stage.gd"))
	if stage_cls != null:
		stage = stage_cls.new()
		stage.embedded_mode = true
		stage.position = STAGE_POS
		stage.scale = Vector2.ONE
		add_child(stage)

	## 2. 前景叠层（场地框/角色剪影/运动轨迹/HUD toast）
	_overlay = _PreviewOverlay.new()
	_overlay.host = self
	_overlay.position = STAGE_POS
	_overlay.z_index = 10
	add_child(_overlay)

	## 3. 底部交互控制条
	var bar := HBoxContainer.new()
	bar.position = Vector2(10, 442)
	bar.add_theme_constant_override("separation", 6)
	add_child(bar)

	_pause_btn = Button.new()
	_pause_btn.text = "⏸ 暂停"
	_pause_btn.focus_mode = Control.FOCUS_NONE
	_pause_btn.pressed.connect(_toggle_pause)
	bar.add_child(_pause_btn)

	var anchor_btn := Button.new()
	anchor_btn.text = "⏮ 回锚点"
	anchor_btn.focus_mode = Control.FOCUS_NONE
	anchor_btn.pressed.connect(func(): restart_from(start_tick))
	bar.add_child(anchor_btn)

	var zero_btn := Button.new()
	zero_btn.text = "🔄 从0重播"
	zero_btn.focus_mode = Control.FOCUS_NONE
	zero_btn.pressed.connect(func(): restart_from(0))
	bar.add_child(zero_btn)

	var next_btn := Button.new()
	next_btn.text = "⏭ 触发转场"
	next_btn.tooltip_text = "调用 flow.trigged() 测试章节流转"
	next_btn.focus_mode = Control.FOCUS_NONE
	next_btn.pressed.connect(func():
		if flow != null and flow.has_method("trigged"):
			flow.trigged())
	bar.add_child(next_btn)

	## 4. 状态栏
	_info_lbl = Label.new()
	_info_lbl.position = Vector2(10, 476)
	_info_lbl.add_theme_font_size_override("font_size", 11)
	add_child(_info_lbl)

	restart_from(start_tick)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc: Key = (event as InputEventKey).keycode
		if kc == KEY_ESCAPE:
			var w := get_window()
			if w != null and w != get_tree().root:
				w.queue_free()
		elif kc == KEY_SPACE:
			_toggle_pause()

func _toggle_pause() -> void:
	paused = not paused
	if _pause_btn != null:
		_pause_btn.text = "▶ 继续" if paused else "⏸ 暂停"

## 重置并从指定锚点帧起播（支持锚点全过期裁剪+进行中弹幕查表瞬时还原）
func restart_from(anchor_f: int) -> void:
	start_tick = maxi(anchor_f, 0)
	_active_snaps.clear()
	_chars.clear()
	_op_log.clear()
	_thr_fired.clear()
	_unimpl_seen.clear()
	_missing_clips.clear()
	_last_toast = ""
	_toast_ttl = 0
	_bg_name = ""
	_flow_done_flag = false
	_initialized_flow = false
	if stage != null:
		stage.snap_bullets.clear()
		stage.bullets.clear()
	_flow_start()
	_load_chapter_schedule(_current_row(), start_tick)
	if start_tick > 0:
		_sync_flow_to_anchor(start_tick)
	_initialized_flow = true
	_render_snap_frame()
	_update_info()

func _current_row() -> Dictionary:
	if flow != null and not (flow.get("run") as Array).is_empty():
		return (flow.get("run") as Array)[0] as Dictionary
	if cur_ri >= 0 and cur_ri < rows.size():
		return rows[cur_ri] as Dictionary
	return {}

func _flow_start() -> void:
	if flow != null and is_instance_valid(flow):
		flow.queue_free()
		flow = null
	var cf_cls: GDScript = load(THXKit.kpath("res://addons/thx_gamekit/core/flow/chapter_flow.gd"))
	if cf_cls == null:
		return
	flow = cf_cls.new()
	flow.history_track = false ## 【m210】预览不动玩家的历史记录（不计数、不读写）
	add_child(flow)
	## 全量宿主信号接线（专案三.3）
	flow.op_requested.connect(_on_flow_op)
	flow.script_runner = Callable(self, "_on_flow_script") ## 【流程 F3】代码块=结构化执行
	flow.entrance.connect(_on_flow_entrance)
	flow.char_entered.connect(_on_char_enter)
	flow.char_exited.connect(_on_char_exit)
	flow.char_driven.connect(_on_char_drive)
	flow.background_changed.connect(_on_bg_changed)
	flow.chapter_started.connect(_on_ch_started)
	flow.chapter_ended.connect(_on_ch_ended)
	flow.flow_finished.connect(_on_flow_finished)
	## 从选定章 cur_ri 开始切片喂入 ChapterFlow（解决"与章节对接不对"根因）
	var sub_rows: Array = []
	if cur_ri >= 0 and cur_ri < rows.size():
		sub_rows = rows.slice(cur_ri)
	flow.start_rows(sub_rows.duplicate(true))

## 将 ChapterFlow 的帧时基与角色状态快速对齐至锚点（不重演历史弹幕，零卡顿）
func _sync_flow_to_anchor(anchor_f: int) -> void:
	if flow == null or anchor_f <= 0:
		return
	var run_arr: Array = flow.get("run") as Array
	if run_arr.is_empty():
		return
	flow.set("frames", anchor_f)
	for mem0 in run_arr:
		var mem: Dictionary = mem0 as Dictionary
		var ch_id := str(mem.get("id", ""))
		## 1. 先计算在 anchor_f 时刻已在场的角色（【m176 B2 P-06】三段键 章|tag|i+base——
		## 与内核 chars_state 同构，_ch_entered_any/_ch_base_entered_any 才可见）
		var ce_list: Array = ChapterData.parse_char_entries(str(mem.get("chars", "")))
		for ce_i in ce_list.size():
			var ce: Dictionary = ce_list[ce_i]
			var enter_t: int = int(ce["enter"])
			var exit_t: int = int(ce["exit"])
			var nm := str(ce["name"])
			if enter_t <= anchor_f and (exit_t < 0 or anchor_f < exit_t):
				var key := ch_id + "|" + nm + "|" + str(ce_i)
				var cstate: Dictionary = flow.get("chars_state") as Dictionary
				cstate[key] = {"entered": true, "base": str(ce["base"])}
				_on_char_enter(nm, ce["pos"] as Vector2, ce)
		## 2. 按当前 anchor_f 直接求值 moves 贝塞尔位置（或 phy 当前段）
		if flow.has_method("moves_tick"):
			flow.moves_tick(mem, anchor_f, ch_id)

func _resolve_event(ev_name: String) -> DanmakuEventData:
	## 【m192 根修】五级=工作集>THXKit.mod>THXKit.official>GameGlobals.mod>
	## GameGlobals.official——此前两级链漏工作集=作者新建事件片段预览 0 弹
	var e: DanmakuEventData = THXKit.resolve_event_by_name(ev_name)
	if e != null:
		return e
	return GameGlobals.get_event(ev_name)

func _resolve_clip(clip_name: String) -> ClipData:
	for c in GameGlobals.editor_clips:
		if str(c.clip_name) == clip_name:
			return c as ClipData
	return THXKit.resolve_clip(clip_name)

func _current_fire_origin() -> Vector2:
	## 角色出场则以首位活跃角色为火力点参考（角色移动只改发射点绝对偏移，快照零重建）
	for nm in _chars:
		var st: Dictionary = _chars[nm]
		if bool(st.get("active", false)):
			return st["pos"] as Vector2
	return C_DEFAULT_ORIGIN

func _chara_active(cn: String) -> bool:
	## 【m171】角色在场判定（搭载片段出场门——同内核 clips_tick）
	return _chars.has(cn) and bool((_chars[cn] as Dictionary).get("active", false))

func _chara_origin(cn: String) -> Vector2:
	## 【m171】搭载片段火力点=该角色当前位置（未出场=默认origin——发射循环节有出场门兜底）
	if _chara_active(cn):
		return (_chars[cn] as Dictionary)["pos"] as Vector2
	return _current_fire_origin()

## 装载当前章 entrance_clips → 调度表（附快照缓存 + 全过期裁剪 + 锚点进行中还原）
func _load_chapter_schedule(ch: Dictionary, anchor_f: int, merge := false) -> void:
	if not merge: ## 【m176 B3 P-02】fix 并列=追加不清（在飞弹幕亦保留——P-09）
		_sched.clear()
		_active_snaps.clear()
		_chars.clear()
	_missing_clips.clear()
	_pruned_count = 0
	lt = anchor_f
	_active_ch_id = str(ch.get("id", "?"))
	if _cap_lbl != null and not merge:
		_cap_lbl.text = "章节运行预览（A7 v2.2）—— %s（%s）" % [_active_ch_id, str(ch.get("name", ""))]
	var max_end := 1200
	var ev_resolver := Callable(self, "_resolve_event")
	for en in ChapterData.parse_entrance(str(ch.get("entrance_clips", ""))):
		var nm := str(en["name"])
		var tk: int = int(en["tick"])
		var cd: ClipData = _resolve_clip(nm)
		var snap_d: Dictionary = {}
		var exp_f := 0
		var exp_cap := 0
		if cd != null:
			snap_d = cd.ensure_snap(ev_resolver, 7200) ## 【m176 B1 D-01】快照上限放宽（2 分钟——长片段后半段缺失修复）
			exp_f = int(snap_d.get("expire_frame", 0))
			if int(en.get("len", -1)) > 0:
				exp_f = mini(exp_f, int(en["len"])) ## 【m176 B1 时基契约】len=帧
				exp_cap = exp_f
		else:
			if not _missing_clips.has(nm):
				_missing_clips.append(nm)
		max_end = maxi(max_end, tk + exp_f + 120)
		var entry := {
			"name": nm, "tick": tk, "clip": cd, "snap": snap_d,
			"expire_frame": exp_f, "fired": false, "pruned": false, "exp_cap": exp_cap,
		}
		## 【全过期时间裁剪（作者架构定稿）】锚点前所有弹幕已完全过期 → 忽略跳过
		if tk + exp_f <= anchor_f:
			entry["fired"] = true
			entry["pruned"] = true
			_pruned_count += 1
		elif tk <= anchor_f and cd != null and exp_f > 0:
			## 【锚点进行中瞬时还原】无须逐帧重算，直接按当前 rel_f 查快照表还原
			entry["fired"] = true
			_spawn_snap_instance(nm, tk, snap_d, exp_f, _current_fire_origin(), "entrance_seek")
		_sched.append(entry)
	## 【m171 角色搭载片段（策划案"角色承接弹幕片段"）】chara_clips 入调度——
	## 火力点=该角色当前位置；len>0=实例有效期截断 min(自然过期, len×6)（近似——
	## 场内已飞弹幕在宿主语义中不截断）；出场门在发射循环（未出场不出·出场补发）
	for cc in ChapterData.parse_chara_clips(str(ch.get("chara_clips", ""))):
		var cn2 := str(cc["chara"])
		var nm2 := str(cc["clip"])
		var tk2 := int(cc["tick"])
		var cd2: ClipData = _resolve_clip(nm2)
		var snap2: Dictionary = {}
		var exp2 := 0
		var exp_cap2 := 0
		if cd2 != null:
			snap2 = cd2.ensure_snap(ev_resolver, 7200) ## 【m176 B1】快照放宽
			exp2 = int(snap2.get("expire_frame", 0))
		elif not _missing_clips.has(nm2):
			_missing_clips.append(nm2)
		var len2 := int(cc.get("len", -1))
		if len2 > 0:
			exp2 = mini(exp2, len2) if exp2 > 0 else len2 ## 【m176】len=帧
			exp_cap2 = exp2
		max_end = maxi(max_end, tk2 + exp2 + 120)
		var entry2 := {
			"name": nm2, "tick": tk2, "clip": cd2, "snap": snap2,
			"expire_frame": exp2, "fired": false, "pruned": false, "chara": cn2, "exp_cap": exp_cap2,
		}
		if tk2 + exp2 <= anchor_f:
			entry2["fired"] = true
			entry2["pruned"] = true
			_pruned_count += 1
		elif tk2 <= anchor_f and cd2 != null and exp2 > 0:
			entry2["fired"] = true
			_spawn_snap_instance(nm2, tk2, snap2, exp2, _chara_origin(cn2), "chara_seek")
		_sched.append(entry2)
	## 【m176 P-01】loop_len 对齐内核 flow_until 估计（同算法=同一回卷拍；无 run 回落 max_end）
	var uf := -1
	if flow != null:
		var ra: Array = flow.get("run") as Array
		if not ra.is_empty():
			uf = int((ra[0] as Dictionary).get("_until_frame", -1)) - int((ra[0] as Dictionary).get("_start_frame", 0))
	_loop_len = uf if uf > 0 else max_end

func _spawn_snap_instance(nm: String, start_f: int, snap_d: Dictionary, exp_f: int, origin: Vector2, src_tag: String) -> void:
	if exp_f <= 0 or snap_d.is_empty():
		return
	while _active_snaps.size() >= MAX_ACTIVE_SNAPS:
		_active_snaps.pop_front()
	_active_snaps.append({
		"name": nm,
		"start_frame": start_f,
		"snap": snap_d,
		"expire_frame": exp_f,
		"origin": origin,
		"source": src_tag,
	})

## 从脚本操作或外部按片段名即刻触发快照播放（与 entrance_clips 同轨）
func trigger_play_clip(clip_name: String, origin: Vector2 = Vector2.INF, src_tag: String = "op_playclips") -> bool:
	var nm := clip_name.strip_edges()
	var cd := _resolve_clip(nm)
	if cd == null:
		if not _missing_clips.has(nm):
			_missing_clips.append(nm)
		return false
	var snap_d := cd.ensure_snap(Callable(self, "_resolve_event"))
	var exp_f: int = int(snap_d.get("expire_frame", 0))
	var orig: Vector2 = origin if origin != Vector2.INF else _current_fire_origin()
	_spawn_snap_instance(nm, lt, snap_d, exp_f, orig, src_tag)
	return true

func _physics_process(_delta: float) -> void:
	if paused:
		return
	if _toast_ttl > 0:
		_toast_ttl -= 1
	## F1 唯一时基：flow.tick 与 lt 严格 1:1 同频推进
	if flow != null and flow.has_method("tick"):
		flow.tick()
	lt += 1
	_pv_displays_tick() ## 【m207】display 解除条件（新二 L1153 第四参数）每帧现取

	## 到点发射（并发实例，彻底告别 set_clip 清场与重入卡死）
	for s0 in _sched:
		var s: Dictionary = s0 as Dictionary
		if bool(s["fired"]):
			continue
		var st_f: int = int(s["tick"])
		if lt >= st_f:
			var cn_f := str(s.get("chara", ""))
			if cn_f != "" and not _chara_active(cn_f):
				continue ## 【m171】未出场不搭载（出场门——出场后到点补发同内核）
			s["fired"] = true
			var cd: ClipData = s["clip"] as ClipData
			if cd != null:
				## 若参数刚被改过导致 snap_ver 递增，自动惰性重建
				var snap_d: Dictionary = cd.ensure_snap(Callable(self, "_resolve_event"), 7200) ## 【m176 B1 D-01】
				var exp_f: int = int(snap_d.get("expire_frame", 0))
				var cap3: int = int(s.get("exp_cap", 0))
				if cap3 > 0:
					exp_f = mini(exp_f, cap3) ## 【m176 P-03】正常发射同样尊重 len 裁剪（不再只 seek 路径截断）
				s["snap"] = snap_d
				s["expire_frame"] = exp_f
				_spawn_snap_instance(str(s["name"]), lt, snap_d, exp_f,
					_chara_origin(cn_f) if cn_f != "" else _current_fire_origin(),
					"chara_clip" if cn_f != "" else "entrance")

	## 渲染本帧所有活跃快照实例（并剔除已达全过期时间的实例）
	_render_snap_frame() ## 假设自机在 _PreviewOverlay._draw 内渲染（46 条）

	## F5 回卷演示：单章播放到达估算尾帧且已完结或仍在演示循环 → 回到锚点重演
	if lt >= _loop_len:
		restart_from(start_tick)
		return

	if lt % 15 == 0:
		_update_info()

func _render_snap_frame() -> void:
	var out: Array = []
	for i in range(_active_snaps.size() - 1, -1, -1):
		var inst: Dictionary = _active_snaps[i] as Dictionary
		var rel_f: int = lt - int(inst["start_frame"])
		var exp_f: int = int(inst["expire_frame"])
		if rel_f < 0:
			continue
		if rel_f >= exp_f:
			_active_snaps.remove_at(i)
			continue
		var snap_d: Dictionary = inst["snap"] as Dictionary
		var frames_map: Dictionary = snap_d.get("frames", {}) as Dictionary
		if not frames_map.has(rel_f):
			continue
		var origin: Vector2 = inst["origin"] as Vector2
		for item0 in (frames_map[rel_f] as Array):
			if out.size() >= MAX_SNAP_BULLETS:
				break
			var item: Dictionary = item0 as Dictionary
			if item.has("laser"):
				var src_pts: PackedVector2Array = item["laser"]
				var abs_pts := PackedVector2Array()
				for pt in src_pts:
					abs_pts.append(origin + pt)
				out.append({"laser": abs_pts, "lw": float(item.get("lw", 2.0)), "col": item["col"]})
			else:
				out.append({
					"pos": origin + (item["rel"] as Vector2),
					"rot": float(item["rot"]),
					"tex": item["tex"],
					"scale": float(item["scale"]),
					"col": item["col"],
				})
		if out.size() >= MAX_SNAP_BULLETS:
			break
	if stage != null:
		stage.snap_bullets = out
		if stage._mm_layer != null:
			stage._mm_layer.queue_redraw()
		stage.queue_redraw()
	if _overlay != null:
		_overlay.queue_redraw()

## =============================================================
## ChapterFlow 宿主信号消费（专案三.3 + 三.4）
## =============================================================
func _on_flow_op(script_or_op: String, arg_extra: String, where: String) -> void:
	var raw := script_or_op.strip_edges()
	if raw == "":
		return
	## 【流程 F1·批复 2】threshold 改由内核统一做上升沿（"只在到达阈值的那一次变化中触发"）
	## ——预览侧的"章内只发一次"锁存撤除（否则回落后再次到达被吞=与实机不同口径）；
	## 挂载脚本的操作节点同样经本入口执行（where=script:<脚本名>:<时机>）
	var op := ""
	var arg := ""
	if arg_extra != "":
		## 两参直发格式（如 chapter_flow 音乐提示：op="toast", arg="【章节音乐】..."）
		op = raw.to_lower()
		arg = arg_extra
	else:
		var lp := raw.find("(")
		if lp > 0 and raw.ends_with(")"):
			op = raw.substr(0, lp).strip_edges().to_lower()
			arg = raw.substr(lp + 1, raw.length() - lp - 2).strip_edges()
		else:
			op = raw.to_lower()
	_log_op(op, arg, where)
	match op:
		"toast":
			_show_toast(arg)
		"print":
			_show_toast("[print] " + arg)
		"playclips":
			if not trigger_play_clip(arg, Vector2.INF, "op:" + where):
				_show_toast("⚠ playclips 未找到片段：%s" % arg)
		"cancel":
			_active_snaps.clear()
			_show_toast("cancel：已清空进行中片段")
		"letenemy", "letchara":
			_exec_preview_let(arg, where)
		_:
			## 【流程 F1】未实装操作不再静默（预览字幕一次——逐帧触发器不刷屏；
			## 宿主实机同口径见 battle_arena._chapter_op）
			var uk := where + "|" + op
			if not _unimpl_seen.has(uk):
				_unimpl_seen[uk] = true
				var lv := OpLevels.level_of(op)
				var why := "词表未收录"
				if lv == PresetTriggers.LV_LEVEL:
					var ldoc := FlowSignature.doc_of(op) ## 【流程 F3】按操作说明表的实装状态提示
					why = str(ldoc.get("impl", "")) if str(ldoc.get("impl", "")) != "" else "关卡操作——执行分支尚未实装"
				elif lv == PresetTriggers.LV_CHARA:
					why = "角色操作需要角色主体——请用 letenemy/letchara{…} 包住"
				elif lv == PresetTriggers.LV_CHAPTER:
					why = "章节操作——执行分支尚未实装"
				_show_toast("⚠ %s 未执行：%s" % [op, why])

var _unimpl_seen: Dictionary = {} ## 未实装操作字幕去重（where|op）
var _pv_displays: Dictionary = {} ## 【m207】display 解除条件登记：位置键→{text, cond}（cond""=常驻）

## =============================================================
## 【流程 F3·代码块】结构化执行（ChapterFlow.script_runner）。预览没有角色实体：
## if=按章节/关卡语境求值；for(数字)=重复 N 次（循环变量 i）；for(角色选择器)=执行 1 次
## 并提示。叶子操作：内核承载的关卡操作（LevelState）直接执行；其余走 _on_flow_op。
## =============================================================
func _on_flow_script(sc: FlowScript, _fire: String, where: String, mem: Dictionary) -> void:
	_pv_mem = mem
	_pv_run_ops(sc.ops, flow._cond_vals(mem), -1, 0, where)

var _pv_mem: Dictionary = {} ## 当前脚本的内存语境（while 每圈重新取值用——执行是同步的）

func _pv_run_ops(ops: Array, vals: Dictionary, loop_i: int, depth: int, where: String) -> void:
	if depth > 16:
		return
	for st0 in ops:
		var st: Dictionary = st0
		if FlowScript.is_block(st):
			var kind := FlowScript.block_kind(st)
			var bargs: Array = st.get("args", [])
			var spec := str(bargs[0]).strip_edges() if not bargs.is_empty() else ""
			if kind == "if":
				var v2 := vals.duplicate()
				if loop_i >= 0:
					v2[FlowGraph.LOOP_VAR] = float(loop_i)
				var port := FlowScript.BODY_THEN if FlowGraph.eval_cond(spec, v2) else FlowScript.BODY_ELSE
				_pv_run_ops(FlowScript.block_body(st, port), vals, loop_i, depth + 1, where)
				continue
			if kind == "while":
				## 【m206】while：条件成立反复执行（每次重新判断；上限 FlowScript.WHILE_CAP）
				var wc := str(bargs[0]).strip_edges() if not bargs.is_empty() else ""
				var wn := 0
				var wv: Dictionary = _pv_live_vals(vals, loop_i)
				while wn < FlowScript.WHILE_CAP and FlowGraph.eval_cond(wc, wv):
					wn += 1
					_pv_run_ops(FlowScript.block_body(st, FlowScript.BODY_THEN), vals, loop_i, depth + 1, where)
					wv = _pv_live_vals(vals, loop_i) ## 每圈重新取值（语块里的关卡操作改了残机/行为检测）
				if wn >= FlowScript.WHILE_CAP:
					var wcap := where + "|while_cap|" + wc
					if not _unimpl_seen.has(wcap):
						_unimpl_seen[wcap] = true
						_show_toast("⚠ while(%s) 跑满 %d 次仍未结束——已强制停止（条件恒成立？）" % [wc, FlowScript.WHILE_CAP])
				continue
			if spec.is_valid_int():
				for li in clampi(spec.to_int(), 0, FlowGraph.LOOP_CAP):
					_pv_run_ops(FlowScript.block_body(st, FlowScript.BODY_THEN), vals, li, depth + 1, where)
			else:
				var uk := where + "|for|" + spec
				if not _unimpl_seen.has(uk):
					_unimpl_seen[uk] = true
					_show_toast("for(%s)：预览没有角色实体——循环体按 1 次执行（实机=对每个选中角色各执行一次）" % spec)
				_pv_run_ops(FlowScript.block_body(st, FlowScript.BODY_THEN), vals, loop_i, depth + 1, where)
			continue
		_pv_leaf(st, loop_i, where)

## while 每圈的条件输入：章节/关卡语境现取（宿主 _flow_cond 同口径——语块里的关卡操作会改它）＋循环变量 i
func _pv_live_vals(vals: Dictionary, loop_i: int) -> Dictionary:
	var v2: Dictionary = flow._cond_vals(_pv_mem) if flow != null and is_instance_valid(flow) else vals.duplicate()
	v2.merge(vals, false) ## 快照里有、语境表里没有的键保留
	if loop_i >= 0:
		v2[FlowGraph.LOOP_VAR] = float(loop_i)
	return v2

## 语境变量表 + 计次循环变量 i
func _pv_with_i(vals: Dictionary, loop_i: int) -> Dictionary:
	var v2 := vals.duplicate()
	v2[FlowGraph.LOOP_VAR] = float(loop_i)
	return v2

func _pv_leaf(st: Dictionary, loop_i: int, where: String) -> void:
	var op := str(st.get("op", ""))
	var args: Array = FlowGraph.subst_loop_var(st.get("args", []), loop_i)
	if LevelState.apply(op, args):
		if op == "graze":
			_show_toast("graze：记一次擦弹（行为检测 %d）" % BehaviorScore.read("graze"))
		else:
			_show_toast("%s（残机 %d／分数 %d）" % [FlowSignature.text_of(op, args), LevelState.lives, LevelState.score])
		return
	match op:
		"display":
			var dpos := str(args[0]) if args.size() > 0 else ""
			var dtext := str(args[1]) if args.size() > 1 else ""
			var dcond := str(args[3]).strip_edges() if args.size() > 3 else ""
			if dtext.strip_edges() == "":
				_pv_displays.erase(dpos)
			else:
				_pv_displays[dpos] = {"text": dtext, "cond": dcond}
			_show_toast("display[%s]：%s%s" % [dpos, dtext if dtext.strip_edges() != "" else "（清除）",
				"" if dcond == "" else "（解除条件：%s）" % dcond])
		"bomb":
			_show_toast("bomb(%s)：预览没有自机实体（实机=自机符卡 +%s）" % [str(args[0]) if not args.is_empty() else "", str(args[0]) if not args.is_empty() else "1"])
		"warning":
			pass ## 通用流程·手动警告节点：执行时不做任何事（检查面板的黄色警告才是它的产出）
		_:
			_on_flow_op(FlowSignature.text_of(op, args), "", where)

## 【m207】display 解除条件逐帧检查（与宿主 _level_labels_tick 同语义；语境=章节/关卡
## 条件现取，不带循环变量）。快速门：无登记=零成本。
func _pv_displays_tick() -> void:
	if _pv_displays.is_empty():
		return
	var vals: Dictionary = _pv_live_vals({}, -1)
	for k in _pv_displays.keys():
		var d: Dictionary = _pv_displays[k]
		var c := str(d.get("cond", ""))
		if c == "":
			continue
		if FlowGraph.eval_cond(c, vals):
			_pv_displays.erase(k)
			_show_toast("display[%s] 已解除（%s）" % [str(k), c])

func _exec_preview_let(arg: String, where: String) -> void:
	var bi := arg.find("{")
	if bi < 0 or not arg.ends_with("}"):
		return
	var sel := arg.substr(0, bi).strip_edges()
	var body := arg.substr(bi + 1, arg.length() - bi - 2)
	var orig := _current_fire_origin()
	if _chars.has(sel) and bool((_chars[sel] as Dictionary).get("active", false)):
		orig = (_chars[sel] as Dictionary)["pos"] as Vector2
	for seg in body.split(";", false):
		var s := seg.strip_edges()
		var pl := s.find("(")
		if pl <= 0 or not s.ends_with(")"):
			continue
		var sub_op := s.substr(0, pl).strip_edges().to_lower()
		var sub_arg := s.substr(pl + 1, s.length() - pl - 2).strip_edges()
		if sub_op == "playclips" or sub_op == "loopclips":
			trigger_play_clip(sub_arg, orig, "let:" + where)

func _log_op(op: String, arg: String, where: String) -> void:
	_op_log.append({"lt": lt, "op": op, "arg": arg, "where": where})
	if _op_log.size() > 64:
		_op_log.pop_front()

func _show_toast(msg: String) -> void:
	_last_toast = msg
	_toast_ttl = 180

func _on_flow_entrance(_mem: Dictionary) -> void:
	## 首次启动的调度已在 restart_from 中带 start_tick 完成；后续流转切章在 _on_ch_started 重调度
	pass

var _active_order := "" ## 【m176 B3】当前顺序块（fix 并列组=同 order——调度合并不互覆）
var _last_started_key := "" ## 同一成员再次 started=循环重进（重置语义）

func _on_ch_started(mem: Dictionary) -> void:
	## 【m176 B3 预览=消费者】修 P-02/P-08/P-09：
	## · fix 并列组（同 order 不同 id）=**合并调度**（此前逐成员重载=最后成员胜·前面弹幕消失）
	## · 同成员再次 started=循环重进=**重置**（从头再来）
	## · 重置不再清 _active_snaps（在飞弹幕保留——与宿主章末语义一致）
	if not _initialized_flow:
		return
	var nid := str(mem.get("id", "?"))
	var nord := str(mem.get("order", ""))
	var key := nord + "|" + nid
	var reset := false
	var merge := false
	if key == _last_started_key:
		reset = true ## 循环重进
	elif _active_order == "" or nord != _active_order:
		reset = true ## 新顺序块
	else:
		merge = true ## 同块异 id=fix 并列兄弟
	_last_started_key = key
	_active_order = nord
	if reset:
		_chars.clear()
		_thr_fired.clear()
	_load_chapter_schedule(mem, 0, merge)
	_show_toast(("并列并入章：%s" % nid) if merge else ("流转进入章：%s" % nid))

func _on_ch_ended(mem: Dictionary) -> void:
	_log_op("chapter_ended", str(mem.get("id", "")), "flow")

func _on_flow_finished() -> void:
	_flow_done_flag = true
	_show_toast("章节链完结（the_fin）——到尾自动回卷")

func _on_char_enter(ent_name: String, pos: Vector2, _entry: Dictionary) -> void:
	var p := pos.clamp(Vector2.ZERO, Vector2(STAGE_SIZE, STAGE_SIZE))
	_chars[ent_name] = {"pos": p, "active": true, "trail": PackedVector2Array([p])}

func _on_char_exit(ent_name: String) -> void:
	if _chars.has(ent_name):
		(_chars[ent_name] as Dictionary)["active"] = false

func _on_char_drive(ent_name: String, pos: Vector2) -> void:
	## 【m176 B2】char_driven 发 base——广播到同 base 全部实例（各自 trail）
	var base_d: Dictionary = ChapterData.split_chara_tag(ent_name)
	var matched := false
	for tag_k in _chars.keys():
		var tk_d: Dictionary = ChapterData.split_chara_tag(str(tag_k))
		if str(tk_d["base"]) == str(base_d["base"]):
			_drive_one(str(tag_k), pos)
			matched = true
	if not matched:
		_drive_one(ent_name, pos)

func _drive_one(ent_name: String, pos: Vector2) -> void:
	var p := pos.clamp(Vector2.ZERO, Vector2(STAGE_SIZE, STAGE_SIZE))
	if not _chars.has(ent_name):
		_chars[ent_name] = {"pos": p, "active": true, "trail": PackedVector2Array([p])}
	else:
		var st: Dictionary = _chars[ent_name] as Dictionary
		st["pos"] = p
		st["active"] = true
		var tr: PackedVector2Array = st["trail"]
		if tr.is_empty() or tr[tr.size() - 1].distance_squared_to(p) > 4.0:
			tr.append(p)
			if tr.size() > 48:
				tr.remove_at(0)
			st["trail"] = tr

func _on_bg_changed(path: String) -> void:
	_bg_name = path.get_file() if path != "" else ""

func _update_info() -> void:
	if _info_lbl == null:
		return
	var bcnt: int = stage.snap_bullets.size() if stage != null else 0
	var active_chars := 0
	for nm in _chars:
		if bool((_chars[nm] as Dictionary).get("active", false)):
			active_chars += 1
	var miss_txt := ""
	if not _missing_clips.is_empty():
		miss_txt = "｜⚠缺片段:%s" % ",".join(PackedStringArray(_missing_clips))
	_info_lbl.text = "章 %s｜lt=%d（锚=%d·裁=%d）｜弹=%d｜角色=%d｜流=%s%s" % [
		_active_ch_id, lt, start_tick, _pruned_count, bcnt, active_chars,
		"完结" if _flow_done_flag else ("运行中" if flow != null else "未接"), miss_txt]

## 辅助前景层：画边框、角色剪影/轨迹、背景标记、toast 浮条
class _PreviewOverlay extends Node2D:
	var host: Node2D = null

	func _draw() -> void:
		if host == null:
			return
		var sz := Vector2(STAGE_SIZE, STAGE_SIZE)
		draw_rect(Rect2(Vector2.ZERO, sz), C_BORDER, false, 2.0)
		var fnt: Font = ThemeDB.fallback_font
		## 默认火力点准星（无出场角色时提示默认发射源）
		var any_char := false
		for nm in host._chars:
			if bool((host._chars[nm] as Dictionary).get("active", false)):
				any_char = true
				break
		if not any_char:
			var o: Vector2 = C_DEFAULT_ORIGIN
			draw_arc(o, 7.0, 0.0, TAU, 20, Color(0.7, 0.75, 0.9, 0.45), 1.2)
			draw_line(o + Vector2(-10, 0), o + Vector2(10, 0), Color(0.7, 0.75, 0.9, 0.35), 1.0)
			draw_line(o + Vector2(0, -10), o + Vector2(0, 10), Color(0.7, 0.75, 0.9, 0.35), 1.0)
		## 【m176 作者令 46 条】假设自机参照（项目设置·assumed_player——预览补自机）
		var ap_nm: String = str(THXKit.scenario_cfg.get("assumed_player", "")).strip_edges()
		if ap_nm != "":
			var ap_p := Vector2(60, 200)
			draw_circle(ap_p, 6.0, Color(0.25, 0.55, 0.3, 0.7))
			draw_arc(ap_p, 9.0, 0.0, TAU, 24, Color(0.4, 0.85, 0.5, 0.8), 1.6)
			if fnt != null:
				draw_string(fnt, ap_p + Vector2(-24, -13), "自机:" + ap_nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.8, 1.0, 0.85, 0.9))
		## 角色运动轨迹与剪影
		for nm2 in host._chars:
			var st: Dictionary = host._chars[nm2] as Dictionary
			if not bool(st.get("active", false)):
				continue
			var tr: PackedVector2Array = st["trail"]
			if tr.size() >= 2:
				draw_polyline(tr, C_TRAIL, 1.5)
			var p: Vector2 = st["pos"] as Vector2
			draw_circle(p, 7.0, Color(0.18, 0.35, 0.55, 0.75))
			draw_arc(p, 9.0, 0.0, TAU, 24, C_CHAR, 1.8)
			draw_arc(p, 4.0, 0.0, TAU, 16, C_CHAR_RING, 1.5)
			if fnt != null:
				draw_string(fnt, p + Vector2(-20, -13), str(nm2), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.92, 0.96, 1.0, 0.95))
		## 背景名标注
		if host._bg_name != "" and fnt != null:
			draw_rect(Rect2(Vector2(6, 6), Vector2(160, 18)), Color(0.08, 0.08, 0.12, 0.72))
			draw_string(fnt, Vector2(10, 19), "BG: " + host._bg_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.75, 0.88, 1.0))
		## toast 浮条
		if host._toast_ttl > 0 and host._last_toast != "" and fnt != null:
			var alpha: float = minf(1.0, float(host._toast_ttl) / 30.0)
			draw_rect(Rect2(Vector2(8, STAGE_SIZE - 28), Vector2(STAGE_SIZE - 16, 22)), Color(0.06, 0.08, 0.14, 0.82 * alpha))
			draw_string(fnt, Vector2(14, STAGE_SIZE - 13), host._last_toast, HORIZONTAL_ALIGNMENT_LEFT, STAGE_SIZE - 28, 11, Color(1.0, 0.92, 0.65, alpha))
