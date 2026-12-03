extends Node2D
## =============================================================
## chapter_preview —— A7 章节运行预览副本（作者批复"专业化一个副本用于预览"）
## v1 骨架：ChapterFlow 真实驱动（start_rows+tick 并行跑——触发器/流转真实走）
## +章节 entrance_clips 调度（片段到点→danmaku_preview_stage 实弹播放）
## +400×400 场地框剪影（角色出场渲染 v2 待）。
## 用途：弹幕片段→章节 链路可运行性验证（作者测试口径）。
## 无 class_name（自定位挂接）。
## =============================================================
const C_CANVAS := Color("141419")
const C_BORDER := Color("33333d")

var rows: Array = [] ## 章节链（工作集 _ch_rows 同源）
var cur_ri := 0 ## 当前预览章 idx
var flow: Node = null ## ChapterFlow 实例
var stage: Node2D = null ## danmaku_preview_stage
var lt := 0 ## 章节局部帧（60fps tick）——唯一预览时基（F1 修正：flow 并行不参与调度）
var start_tick := 0 ## 【m163 v2】锚点（=编辑器播放头——调度裁剪基准）
var _sched: Array = [] ## 本章片段调度 [{name, tick, fired}]
var lengths: Dictionary = {} ## 片段名→时长
var info: Label = null

func setup(rows_: Array, ri: int, lengths_: Dictionary, start: int = 0) -> void:
	rows = rows_
	cur_ri = clampi(ri, 0, maxi(rows_.size() - 1, 0))
	lengths = lengths_
	start_tick = maxi(start, 0)

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = C_CANVAS
	bg.size = Vector2(400, 400)
	bg.position = Vector2(10, 40)
	add_child(bg)
	var border := ColorRect.new()
	border.color = C_BORDER
	border.size = Vector2(400, 2)
	border.position = Vector2(10, 38)
	add_child(border)
	var cap := Label.new()
	cap.text = "章节运行预览（A7 副本——弹幕链路实弹验证）"
	cap.position = Vector2(10, 6)
	add_child(cap)
	stage = (load("res://addons/thx_gamekit/editor/danmaku_preview_stage.gd") as GDScript).new()
	stage.position = Vector2(10, 40)
	add_child(stage)
	info = Label.new()
	info.position = Vector2(10, 446)
	info.add_theme_font_size_override("font_size", 11)
	add_child(info)
	_flow_start()
	_resched()

func _flow_start() -> void:
	## ChapterFlow 真实驱动（触发器/流转并行走——v1 不接宿主信号，v2 接）
	var cf_cls: GDScript = load("res://addons/thx_gamekit/core/flow/chapter_flow.gd")
	flow = cf_cls.new()
	add_child(flow)
	flow.start_rows(rows.duplicate(true))

func _resched() -> void:
	## 当前章 entrance_clips → 调度表
	_sched.clear()
	lt = 0
	if cur_ri < 0 or cur_ri >= rows.size():
		return
	var ch: Dictionary = rows[cur_ri]
	for seg in str(ch.get("entrance_clips", "")).split(";", false):
		var at := seg.find("@")
		var nm := seg.substr(0, at).strip_edges() if at >= 0 else seg.strip_edges()
		var tk := seg.substr(at + 1).to_int() if at >= 0 else 0
		_sched.append({"name": nm, "tick": tk, "fired": false})
	info.text = "章 %s｜lt=%d" % [str(ch.get("id", "?")), lt]

func _physics_process(_delta: float) -> void:
	if flow != null and flow.has_method("tick"):
		flow.tick()
	lt += 1
	## 片段调度（到点实弹播放一轮）——【m163 v2】锚点裁剪+防重入
	for s in _sched:
		if bool(s["fired"]):
			continue
		var eff: int = int(lengths.get(str(s["name"]), 100))
		var st9 := int(s["tick"])
		if st9 + eff <= start_tick:
			s["fired"] = true ## 【锚点裁剪】锚点前已完结片段——忽略（作者：多余弹幕渲染）
			continue
		if lt >= st9:
			if stage != null and bool(stage.get("_clip_playing")):
				continue ## 【F2 防重入】播放中推迟到空闲（fired 不置真）
			s["fired"] = true
			var cd: ClipData = null
			for c in GameGlobals.editor_clips:
				if str(c.clip_name) == str(s["name"]):
					cd = c
					break
			if cd != null and stage != null:
				stage.set_clip(cd)
				stage._play_clip(cd) ## 实弹播放一轮（片段逐 tick 发射链）
			else:
				if info != null:
					info.text = "⚠ 片段 %s 不在工作集（素材库双击加载后重试）" % str(s["name"])
	if lt >= 1200: ## 20 秒一轮回卷（演示循环）
		_resched()
	if info != null and lt % 30 == 0:
		var ch: Dictionary = rows[cur_ri] if cur_ri < rows.size() else {}
		info.text = "章 %s｜lt=%d｜flow=%s" % [str(ch.get("id", "?")), lt, "运行中" if flow != null else "未接"]
