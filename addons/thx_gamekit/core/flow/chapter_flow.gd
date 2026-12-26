class_name ChapterFlow
extends Node
## =============================================================
## 【m120 章节流程内核化（作者 20261122 确认："章节流程到内核——本来就是
## THXGameKit 的"；scheme 新二 1394"chapter.gd 是章节流程"）】
## 自 th75 宿主 battle_arena 迁入（m116 地基→m117 触发器/条目→m118 全量）：
## 顺序块流转（skip/goto/select/fix/slug/trigged/loop）+ 触发器全类
## （starter/finner 章界+stage/settle/next 关卡级+globe 并集）+
## 角色条目（章节局部帧）+ 运动关键帧（二次贝塞尔）+ 音乐方案
## （continue/hard/soft/sfx/loop:A[,B]）。宿主只留薄消费（信号接线）。
## 宿主职责（信号）：脚本操作执行（toast/playclips/letenemy…）/入场片段/
## 角色实体位/背景画面换装/midboss·clear 语境（实体死亡在宿主）。
## 自有帧时基：tick() 每拍自增 frames（宿主在物理拍调用一次）。
## =============================================================

signal op_requested(op: String, arg: String, where: String)  ## 脚本操作（宿主执行）
signal entrance(mem: Dictionary)                              ## 章节入场（宿主播片段）
signal char_entered(ent_name: String, pos: Vector2, entry: Dictionary) ## 【m182】entry=chars 条目（hp_mul 等宿主消费）
signal char_exited(ent_name: String)
signal char_driven(ent_name: String, pos: Vector2)            ## 运动关键帧逐拍编排位
signal background_changed(path: String)                       ## 背景画面（""=恢复默认）
signal char_clip_due(ent_name: String, clip_name: String, tick: int, len_ticks: int) ## 【m171】角色搭载片段到点（宿主锚该角色播放；len>0=截断长度）
signal char_anim(tag: String, entry: Dictionary) ## 【m181 D-04】动画剪辑到点（play/loop/lock/rate——宿主/预览贴图面消费）
signal chapter_started(mem: Dictionary)
signal chapter_ended(mem: Dictionary)
signal flow_finished()                                        ## the_fin 完结

var rows: Array = []            ## ordered 全表
var scan_idx := -1              ## 上一顺序块末位（advance 从 idx+1 扫描）
var done := false               ## 完结门（the_fin 后不再重入）
var run: Array = []             ## 当前并行成员（行副本+运行态 _start/_until/_loops）
var skip_plans: Array = []      ## 全部 skip 单元（{id,cond}）
var trig_memo: Dictionary = {}  ## 触发器单元格文本 → 解析（并集扫描缓存）
var _thr_memo: Dictionary = {}  ## 阈值触发器输入快照（真 setter 语义——输入不变跳过求值）+上升沿态 was
var fb_seen: Dictionary = {}    ## 【兼容保留】旧版 feedback 事件累计（现=fb_prev 逐拍快照·见 _fb_begin_tick）
var _fb_prev: Dictionary = {}   ## feedback：上个事件帧各事件累计快照（策划案：新事件帧开始时检测刚结束的事件帧）
var _fb_rose: Dictionary = {}   ## feedback：本拍发生上升沿的事件集（全部消费者共用同一份判定）
var _fb_started := false        ## feedback 基线已建（首拍只建基线不触发——与旧版首见不触发一致）
var chars_state: Dictionary = {} ## 章节id+名 → {entered:bool}
var frames := 0                 ## 自有帧时基（tick 自增）
var tc_anchor := 0              ## 【m209】tc/tc_ 锚=本章 begin 帧（场地引用——策划案 getField()）
var history_track := true       ## 【m210】章节历史记录记账开关（编辑器预览置 false——不动玩家的历史记录）

## 【m209·场地引用】tc=本章已过帧；tc_=同时间的事件帧数（TICK_FRAMES 帧=1 事件帧）；
## t_field=决斗时间（=time_frames）。流程条件语境与弹幕 gctx 共用同一份。
func chapter_ctx() -> Dictionary:
	var t := frames - tc_anchor
	var out := {"time_frames": float(frames), "t_field": float(frames), "tc": float(t),
		"tc_": float(t) / float(ChapterData.TICK_FRAMES)}
	if not run.is_empty():
		out.merge(LevelState.history_view(str((run[0] as Dictionary).get("id", ""))), true) ## 【m210】historyc/historyt（章节数据——取首位成员章）
	return out

var music_search := ""          ## 宿主附加音乐搜索目录（如 th75/addons/thxgamekit/music/）

## =============================================================
## 【流程 F1·作者批复 20261214】挂载脚本运行时（脚本=触发器节点→操作节点）
## 预设触发器节点接到本类既有的触发时机（starter/finner/ticker/next/threshold/
## feedback/stage/settle——"预设=现有触发实现的三处特例"）；操作节点逐个发
## op_requested(文本, "", "script:<脚本名>:<时机>")→宿主/预览既有执行器。
##   章节挂载：rows 的 scripts 列（分号分隔脚本名）——只对本章节生效
##   关卡挂载：level_scripts（缺省取 THXKit.scenario_cfg.level_scripts）——对所有章节生效
## 等级规则在挂载处校验；运行期越界脚本不执行（提示一次）。留空的触发器节点=false 永不触发。
## =============================================================
var script_cache: Dictionary = {}      ## 脚本名 → FlowScript/null（缺文件/结构错）
var level_scripts: Array = []          ## 关卡挂载的脚本名
var level_scripts_auto := true         ## start_rows 时从 THXKit.scenario_cfg.level_scripts 取（探针可关自填）
var _sc_chapter: Dictionary = {}       ## 章节id → PackedStringArray（本章节挂载）
var _sc_warned: Dictionary = {}        ## 已提示过的脚本问题（缺文件/越界——只提示一次）
## 【流程 F3】结构化执行接口：宿主提供 script_runner(sc, fire, where, mem)——操作节点
## 序列含代码块（if/for）时须由宿主递归执行。未提供=沿用文本接口 op_requested（叶子
## 操作逐个发 op(…) 文本；代码块无法用文本表达——提示一次、不执行）。
var script_runner: Callable = Callable()

## —— 音乐（内核自有：AudioStreamPlayer 为引擎级，不涉宿主渲染）——
var _music_a: AudioStreamPlayer = null
var _music_b: AudioStreamPlayer = null
var _sfx_player: AudioStreamPlayer = null
var _music_track := ""
var _music_loop_range := PackedFloat32Array() ## [a,b]（b<0=到结束——仅 slug）
var _xfade_in: AudioStreamPlayer = null
var _xfade_out: AudioStreamPlayer = null
var _sfx_pending := {}

func _chapters_data_default_csv() -> String:
	return "res://addons/thx_gamekit/data/chapters.csv"

func start_from_csv(path: String) -> void:
	ChapterData.clear()
	ChapterData.load_csv(path)
	start_rows(ChapterData.ordered())

func start_rows(ordered_rows: Array) -> void:
	rows = ordered_rows
	run = []
	done = false
	scan_idx = -1
	chars_state.clear()
	fb_seen.clear()
	trig_memo.clear()
	_thr_memo.clear()
	_fb_prev.clear()
	_fb_rose.clear()
	_fb_started = false
	skip_plans = []
	_phy_state.clear()
	LevelState.history_visits_reset() ## 【m210】新一局：章节到访状态清零（玩家的历史记录本身不清）
	_scripts_load()
	for r in rows:
		for sk in ChapterData.parse_skip_cell(str(r.get("skip", ""))):
			skip_plans.append(sk)
	_music_nodes()
	if rows.is_empty():
		return
	globe_level("stage") ## 关卡起始触发器（scheme stage）
	advance()

## 每物理拍调用一次（自增时基+成员处理）
func tick() -> void:
	if rows.is_empty() or done:
		return
	frames += 1
	_fb_begin_tick() ## 反馈触发器：新拍开始=对"刚结束的那一拍"做上升沿判定（旧格式与脚本共用）
	_music_tick()
	_video_note() ## 占位：内核不持有视频（宿主 background_changed 自理）
	if not level_scripts.is_empty() and not run.is_empty():
		_sc_tick_level(run[0]) ## 关卡挂载脚本每拍判一次（不随并列成员数重复）
	for mem in run.duplicate():
		var lp := str(mem.get("loop", "flow"))
		var slug := lp == "slug"
		var frozen := slug and int(mem.get("_until_frame", -1)) >= 0 and frames >= int(mem["_until_frame"])
		if not frozen:
			triggers_tick(mem)
			chars_tick(mem)
		if slug:
			continue ## 迟滞：事件帧冻结后不自动流转，等待 trigged()
		## 【m180 B6 深修】整块 until 处理此前错位在 continue 之后=死代码——
		## loop 重进/flow 章末 end（finner/next/goto 转场）从未生效（探针 AO1 取证）
		if int(mem.get("_until_frame", -1)) >= 0 and frames >= int(mem["_until_frame"]):
			if lp == "loop":
				mem["_loops"] = int(mem.get("_loops", 0)) + 1
				mem["_start_frame"] = frames ## 【m180 B6 K-07】循环重进=章局部帧归零（此前 lt 继续累加——重进时角色立即入场/离场·循环演出错）
				begin(mem) ## 循环章节：从头再来（scheme）
				mem["_until_frame"] = flow_until(mem)
			else:
				end(mem) ## finner（+next 转场触发器+goto 跳转）
	if run.is_empty():
		advance()

func trigged() -> void:
	## trigged 转场：外部唤起——跳过剩余部分运行下一个（scheme 触发(trigged)/
	## 循环章节后必须使用触发转场）。boss 击破等外部事件后续批接线。
	for mem in run.duplicate():
		end(mem)
	if run.is_empty():
		advance()

## 关底语境：当前成员块=总剪辑最后一块（或成员 goto=the_fin——直达终局）
func is_final() -> bool:
	for mem in run:
		if str(mem.get("goto", "")).contains("the_fin"):
			return true
	if run.is_empty():
		return false
	var order0 := ChapterData.order_of(run[0])
	for r in rows:
		if ChapterData.order_of(r) > order0:
			return false
	return true

## =============================================================
## 顺序块流转
## =============================================================
func advance() -> void:
	while true:
		if scan_idx + 1 >= rows.size():
			run = []
			done = true ## 完结门：tick 不再重入（settle 只发一次）
			ContentFS.set_chapter_scope("") ## 【m129b】关卡层清（回常规解析序）
			background_changed.emit("")
			globe_level("settle") ## 关卡结算触发器（scheme settle）
			print("[章节] 总剪辑完结（the_fin）")
			flow_finished.emit()
			return
		scan_idx += 1
		var order0 := ChapterData.order_of(rows[scan_idx])
		var block: Array = [rows[scan_idx]]
		var j := scan_idx + 1
		while j < rows.size() and ChapterData.order_of(rows[j]) == order0:
			block.append(rows[j])
			j += 1
		scan_idx = j - 1 ## 块消费完毕的扫描位置（goto 改写后同样从下一块起）
		var live: Array = []
		for r in block:
			if not skip_hit(str(r.get("id", ""))):
				live.append(r)
		if live.is_empty():
			print("[章节] skip：顺序 %s 整块跳过" % str(order0))
			continue
		var members: Array = []
		var any_fix := false
		for r2 in live:
			if str(r2.get("fix", "")).strip_edges() != "":
				any_fix = true
		if any_fix:
			members = live ## 并列混合：同序章节一同进行（scheme fix）
		elif live.size() > 1:
			for r3 in live:
				var sc := str(r3.get("select", "")).strip_edges()
				if sc == "" or cond(sc, {"id": str(r3.get("id", ""))}): ## 【m210】语境=被选中的那一章（historyc/historyt 指它）
					members = [r3]
					break
			if members.is_empty():
				print("[章节] select 均不满足——跳过顺序 %s 全部章节" % str(order0))
				continue
		else:
			members = [live[0]]
		run = []
		for m0 in members:
			var mem: Dictionary = (m0 as Dictionary).duplicate()
			mem["_start_frame"] = frames
			mem["_loops"] = 0
			mem["_until_frame"] = flow_until(mem)
			run.append(mem)
		for mem2 in run:
			begin(mem2)
		chapter_music(run[0], false) ## 并列组音乐取首位成员
		var bgs := ChapterData.parse_bg_cell(str(run[0].get("background", "")))
		background_changed.emit(str(bgs[0]["name"]) if not bgs.is_empty() else "") ## 【m171】章首目（换装点归 bg_tick 上升沿）
		return

func skip_hit(id: String) -> bool:
	for sk in skip_plans:
		if str(sk.get("id", "")) == id:
			if str(sk.get("cond", "")) == "" or cond(str(sk["cond"]), {"id": id}): ## 【m210】语境=目标章节（historyc/historyt 指它）
				return true
	return false

func flow_until(mem: Dictionary) -> int:
	## flow=入场片段播完估算；trigged=外部唤起（无时限）；
	## slug=事件帧冻结点（until 后不再处理触发器/条目，等待 trigged）
	## 【m176 B1 时基契约】入场 @tick=len=帧；求和→**取大**（片段并行非串行）；
	## 下限 600 帧（10 秒）——与编辑器/预览同一算法（四处对照验收）
	if str(mem.get("loop", "flow")) == "trigged":
		return -1
	var max_end_frame := 0
	for en in ChapterData.parse_entrance(String(mem.get("entrance_clips", ""))):
		var nm := str(en["name"])
		var start_f := int(en["tick"])
		var cdx2: ClipData = THXKit.resolve_clip(nm)
		if cdx2 != null:
			var nat_f := cdx2.effective_length() * ChapterData.TICK_FRAMES
			for k in cdx2.ticks.keys():
				nat_f = maxi(nat_f, (int(k) + 1) * ChapterData.TICK_FRAMES)
			var run_len_f := nat_f if int(en.get("len", -1)) <= 0 else mini(nat_f, int(en["len"])) ## len=帧（裁剪）
			max_end_frame = maxi(max_end_frame, start_f + maxi(ChapterData.TICK_FRAMES, run_len_f) + 60)
	return frames + maxi(600, max_end_frame)

func begin(mem: Dictionary) -> void:
	tc_anchor = frames ## 【m209】章节时间 tc/tc_ 从本章开始计
	if int(mem.get("_loops", 0)) == 0:
		LevelState.history_visit_enter(str(mem.get("id", "")), history_track) ## 【m210】进入章节记一笔（循环重进=同一次到访，不重复计）
	print("[章节] 进入 %s（%s） starter 触发%s" % [str(mem.get("id")), str(mem.get("name")),
		"" if int(mem.get("_loops", 0)) == 0 else "（第 %d 次循环重进）" % int(mem["_loops"])])
	## 【m181 B6 K-09】先清本章旧状态再发 chapter_started（预览收到事件时旧状态已清
	## ——此前 emit 在清之前=预览拿到旧态后状态被抽走·调度不同步）
	for key in chars_state.keys():
		if str(key).begins_with(str(mem.get("id", "")) + "|"):
			chars_state.erase(key) ## 循环重进：条目状态清（从头再来——scheme）
	for key3 in _anim_state.keys():
		if str(key3).begins_with(str(mem.get("id", "")) + "|"):
			_anim_state.erase(key3) ## 动画剪辑上升沿态同步清（【m181 D-04】）
	for key2 in _phy_state.keys():
		if str(key2).begins_with(str(mem.get("id", "")) + "|"):
			_phy_state.erase(key2) ## phy 积分态同步清（段位重算）
	chapter_started.emit(mem)
	## 【m129b 关卡覆盖层（作者裁定"优先关卡——防残缺 exe"）】章启动=
	## ContentFS 关卡作用域 set（resolve 首查 chapter_<id>/ 覆盖源）
	## 【m181 B6 K-08】fix 并列组=全部成员章目录并集（此前逐成员覆盖=最后成员胜·
	## 并行章资源作用域互相覆盖）——resolve 逐 id 查（content_fs 多 id 语义）
	ContentFS.set_chapter_scope(_run_scope_ids())
	fire(mem, "starter")
	entrance.emit(mem) ## 入场片段（宿主播——锚=演出方领队）

func _run_scope_ids() -> String:
	## 【m181 B6 K-08】当前 run 全部成员章 id 并集（逗号分隔——单章=单 id 向后兼容）
	var ids: Array = []
	for m in run:
		var cid := str(m.get("id", ""))
		if cid != "" and not ids.has(cid):
			ids.append(cid)
	return ",".join(ids)

func end(mem: Dictionary) -> void:
	fire(mem, "finner")
	if str(mem.get("transition", "")) == "next":
		globe_level("next") ## 剪辑触发器（Next）——进入 next 转场时（scheme）
	## goto：章末条件跳转（目标=章节 id 或 the_fin；条件不满足=正常流转）
	var g := ChapterData.parse_goto_cell(str(mem.get("goto", "")))
	if str(g.get("target", "")) != "":
		if str(g.get("cond", "")) == "" or cond(str(g["cond"]), mem):
			var tgt := str(g["target"])
			if tgt == "the_fin":
				scan_idx = rows.size() - 1
				print("[章节] goto the_fin——直接跳转至结束")
			else:
				var found := false
				for i in rows.size():
					if str(rows[i].get("id", "")) == tgt:
						scan_idx = i - 1
						found = true
						break
				if found:
					print("[章节] goto → %s" % tgt)
				else:
					print("[章节] goto 目标未找到：%s（正常流转）" % tgt)
	## 【m210】章节结束=这次到访记为「通关」一次（goto 跳回本章=循环重打，不算通关）
	LevelState.history_visit_leave(str(mem.get("id", "")), str(g.get("target", "")) != str(mem.get("id", "")), history_track)
	chapter_ended.emit(mem)
	run.erase(mem)

func fire(mem: Dictionary, ty: String) -> void:
	## starter/finner：全局触发器（globe 前缀=scheme"所有章节"）+ 本章节 local
	for r in rows:
		for tr in trig_parsed(str(r.get("globe_triggers", ""))):
			if str(tr["type"]) == ty:
				op_requested.emit(str(tr["script"]), "", ty + ":globe")
	for tr2 in trig_parsed(str(mem.get("local_triggers", ""))):
		if str(tr2["type"]) == ty:
			op_requested.emit(str(tr2["script"]), "", ty + ":local")
	_sc_fire_chapter(mem, ty)     ## 挂载脚本：本章节（l_starter/l_finner）
	_sc_fire_level(ty, mem)       ## 挂载脚本：关卡（g_starter/g_finner——每个章节开始/结束时各触发一次）

func globe_level(ty: String) -> void:
	## 关卡级触发器：stage（总剪辑起始）/settle（完结）/next（next 转场时）
	for r in rows:
		for tr in trig_parsed(str(r.get("globe_triggers", ""))):
			if str(tr["type"]) == ty:
				op_requested.emit(str(tr["script"]), "", ty)
	_sc_fire_level(ty)            ## 挂载脚本：关卡（stage/settle/g_next）

## =============================================================
## 触发器逐拍（ticker/threshold/feedback——globe 并集+local）
## =============================================================
func trig_parsed(cell: String) -> Array:
	if not trig_memo.has(cell):
		trig_memo[cell] = ChapterData.parse_triggers(cell)
	return trig_memo[cell]

## 条件语境变量全集（阈值引用检测用）
func _cond_vars() -> PackedStringArray:
	return PackedStringArray(["time_frames", "chaptertime", "chapterloop", "graze", "hit",
		"miss", "spell", "danmaku", "shoot", "privatehit", "midboss", "dochuhit", "clear",
		"life", "extend", "bonus",
		"historyc", "historyt"]) ## 【流程 F3】life=当前残机（LevelState）；extend/bonus=行为检测累计；【m210】historyc/historyt=章节数据

## 条件输入快照（threshold 真 setter 语义共用——scheme"检测每个脚本涉及的
## 数据变化"；goto/skip/select 共用同一语境）
func _cond_vals(mem: Dictionary) -> Dictionary:
	var start_f := frames
	var loops := 0.0
	if not mem.is_empty():
		start_f = int(mem.get("_start_frame", frames))
		loops = float(mem.get("_loops", 0))
	var out := {
		"time_frames": float(frames),
		"chaptertime": float(frames - start_f),
		"chapterloop": loops,
		"graze": float(BehaviorScore.read("graze")),
		"hit": float(BehaviorScore.read("hit")),
		"miss": float(BehaviorScore.read("miss")),
		"spell": float(BehaviorScore.read("spell")),
		"danmaku": float(BehaviorScore.read("danmaku")),
		"shoot": float(BehaviorScore.read("shoot")),
		"privatehit": float(BehaviorScore.read("privatehit")),
		"midboss": float(BehaviorScore.read("midboss")),
		"dochuhit": 1.0 if BehaviorScore.level_flag("dochuhit") else 0.0, ## 关卡级认定标签（幂等——作者 20261123）
		"clear": float(BehaviorScore.read("clear")),
		"life": float(LevelState.lives),
		"extend": float(BehaviorScore.read("extend")),
		"bonus": float(BehaviorScore.read("bonus")),
	}
	## 【m210】historyc/historyt=这一章的（mem 的章；无 mem=当前首位成员章；都没有=0）
	var hid := str(mem.get("id", "")) if not mem.is_empty() else (str((run[0] as Dictionary).get("id", "")) if not run.is_empty() else "")
	out.merge(LevelState.history_view(hid), true)
	return out

## 条件求值（goto/skip/select 与 threshold 共用语境；>> → > 转义同 threshold；
## vals=预取快照可透传——threshold memo 复用同一份）
func cond(expr: String, mem: Dictionary, vals: Dictionary = {}) -> bool:
	var ex := DanmakuExpr.new()
	if not ex.compile(expr.replace(">>", ">").replace("<<", "<"), _cond_vars()):
		return false
	var v := vals if not vals.is_empty() else _cond_vals(mem)
	return ex.execute_dict(v, 0.0) > 0.5

func triggers_tick(mem: Dictionary) -> void:
	var cells: Array = []
	for r in rows:
		cells.append(str(r.get("globe_triggers", "")))
	cells.append(str(mem.get("local_triggers", "")))
	for tcell in cells:
		for tr in trig_parsed(tcell):
			match str(tr["type"]):
				"ticker":
					op_requested.emit(str(tr["script"]), "", "ticker")
				"threshold":
					## 【流程 F1·批复 2 20261214】"只在到达阈值的那一次变化中触发"——
					## 引用输入变化**且**条件由假变真（上升沿）才触发；条件持续为真不再触发，
					## 回落后再次到达再触发。预览与实机同口径（预览侧章内锁存已撤）。
					var tkey: String = tcell + "#" + str(tr["cond"]) + "#" + str(tr["script"])
					if _threshold_edge(tkey, str(tr["cond"]), mem):
						op_requested.emit(str(tr["script"]), "", "threshold")
				"feedback":
					if _feedback_rose(str(tr["cond"])):
						op_requested.emit(str(tr["script"]), "", "feedback:" + str(tr["cond"]))
	_sc_tick_chapter(mem) ## 挂载脚本：本章节（l_ticker/l_threshold/l_feedback）

## 阈值上升沿（旧格式文本触发器与挂载脚本共用同一实现——同一口径）
## 真 setter 语义（m122/scheme：检测每个脚本涉及的数据变化）：快照=条件**实际引用**的
## 变量；引用输入不变=跳过求值。输入变化时求值：由假变真=触发（首次求值视为从假起步）。
func _threshold_edge(tkey: String, expr: String, mem: Dictionary) -> bool:
	var texpr := expr.strip_edges()
	if texpr == "":
		return false
	if not _thr_memo.has(tkey):
		var ex0 := DanmakuExpr.new()
		var refs: Array = []
		if ex0.compile(texpr.replace(">>", ">").replace("<<", "<"), _cond_vars()):
			for vname in _cond_vars():
				if ex0.uses_variable(vname):
					refs.append(vname)
		_thr_memo[tkey] = {"refs": refs, "vals": {}, "was": false,
			"rand": DanmakuExpr.uses_random(DanmakuExpr._translate(texpr.replace(">>", ">").replace("<<", "<")))} ## 【m210】含随机数的条件=每拍重新掷
	var entry: Dictionary = _thr_memo[tkey]
	var cur := _cond_vals(mem)
	var newvals := {}
	for vname2 in (entry["refs"] as Array):
		newvals[vname2] = cur[vname2]
	var changed: bool = (entry["refs"] as Array).is_empty() or (entry["vals"] as Dictionary).is_empty() or bool(entry.get("rand", false))
	if not changed:
		for vname3 in newvals:
			if float(newvals[vname3]) != float((entry["vals"] as Dictionary).get(vname3, newvals[vname3])):
				changed = true
				break
	entry["vals"] = newvals
	if not changed:
		return false
	var now := cond(texpr, mem, cur)
	var was := bool(entry.get("was", false))
	entry["was"] = now
	return now and not was

## 反馈上升沿（每拍一次快照；全部消费者共用同一份判定——同事件多触发器不再互相吞沿）
func _fb_begin_tick() -> void:
	_fb_rose.clear()
	var cur := {}
	for ev in BehaviorScore.EVENTS:
		cur[ev] = BehaviorScore.display_score(ev)
	if not _fb_started:
		_fb_prev = cur
		_fb_started = true ## 首拍只建基线（挂载前已发生的次数不算"上个事件帧发生"）
		return
	for ev2 in cur:
		if int(cur[ev2]) > int(_fb_prev.get(ev2, 0)):
			_fb_rose[ev2] = true
	_fb_prev = cur

func _feedback_rose(ev: String) -> bool:
	return _fb_rose.has(ev)

## =============================================================
## 挂载脚本运行时（流程 F1）
## =============================================================
func _scripts_load() -> void:
	script_cache.clear()
	_sc_chapter.clear()
	_sc_warned.clear()
	if level_scripts_auto:
		level_scripts = []
		var lv: Variant = THXKit.scenario_cfg.get(FlowScriptStore.LEVEL_SCRIPTS_KEY, [])
		if lv is Array:
			for x in lv:
				var xs := str(x).strip_edges()
				if xs != "" and not level_scripts.has(xs):
					level_scripts.append(xs)
	for r in rows:
		var names := FlowScriptStore.parse_list(str(r.get("scripts", "")))
		if not names.is_empty():
			_sc_chapter[str(r.get("id", ""))] = names
	for nm in level_scripts:
		_script_get(nm)
	for cid in _sc_chapter:
		for nm2 in _sc_chapter[cid]:
			_script_get(nm2)

func _script_get(p_name: String) -> FlowScript:
	var key := p_name.strip_edges()
	if script_cache.has(key):
		return script_cache[key]
	var sc := FlowScriptStore.load_script(key)
	script_cache[key] = sc
	if sc == null and not _sc_warned.has("缺:" + key):
		_sc_warned["缺:" + key] = true
		print("[脚本] 脚本文件缺失或无法编译（已挂载但不执行）：%s" % FlowScriptStore.path_of(key))
	return sc

## 运行期越界校验（挂载处已拦；文件日后被改越界=不执行+提示一次）
func _sc_mount_ok(sc: FlowScript, mount: String, key: String) -> bool:
	if sc.mount_allowed(mount):
		return true
	if not _sc_warned.has("越:" + key):
		_sc_warned["越:" + key] = true
		var v := sc.level_violations(mount)
		print("[脚本] 越界未执行（脚本的触发者不能僭越实体）：%s" % (v[0] if not v.is_empty() else sc.script_name))
	return false

func _sc_emit_ops(sc: FlowScript, fire: String, mem: Dictionary = {}) -> void:
	var where := "script:%s:%s" % [sc.script_name, fire]
	if script_runner.is_valid():
		script_runner.call(sc, fire, where, mem)
		return
	for i in sc.ops.size():
		if FlowScript.is_block(sc.ops[i]):
			## 文本接口回退：代码块不执行——响亮提示一次（不静默）
			if not _sc_warned.has("块:" + where):
				_sc_warned["块:" + where] = true
				print("[脚本] 脚本「%s」含代码块（if/for）——本宿主未接入结构化执行（ChapterFlow.script_runner），代码块未执行" % sc.script_name)
			continue
		op_requested.emit(sc.op_text(i), "", where)

func _sc_fire_chapter(mem: Dictionary, fire: String) -> void:
	var cid := str(mem.get("id", ""))
	if not _sc_chapter.has(cid):
		return
	for nm in _sc_chapter[cid]:
		_sc_fire_one(str(nm), "chapter", fire, cid + "|" + str(nm), mem)

func _sc_fire_level(fire: String, mem: Dictionary = {}) -> void:
	for nm in level_scripts:
		_sc_fire_one(str(nm), "level", fire, "level|" + str(nm), mem)

func _sc_fire_one(p_name: String, mount: String, fire: String, key: String, mem: Dictionary = {}) -> void:
	var sc := _script_get(p_name)
	if sc == null or sc.trigger_fire() != fire:
		return
	if not _sc_mount_ok(sc, mount, key):
		return
	_sc_emit_ops(sc, fire, mem)

func _sc_tick_chapter(mem: Dictionary) -> void:
	var cid := str(mem.get("id", ""))
	if not _sc_chapter.has(cid):
		return
	for nm in _sc_chapter[cid]:
		_sc_tick_one(str(nm), "chapter", mem, cid + "|" + str(nm))

func _sc_tick_level(mem: Dictionary) -> void:
	for nm in level_scripts:
		_sc_tick_one(str(nm), "level", mem, "level|" + str(nm))

func _sc_tick_one(p_name: String, mount: String, mem: Dictionary, key: String) -> void:
	var sc := _script_get(p_name)
	if sc == null:
		return
	var fire := sc.trigger_fire()
	if not fire in ["ticker", "threshold", "feedback"]:
		return
	if not _sc_mount_ok(sc, mount, key):
		return
	match fire:
		"ticker":
			_sc_emit_ops(sc, fire, mem)
		"threshold":
			## 上升沿态按挂载实例分键（同脚本挂并列多章=各自到达各自触发）
			if _threshold_edge("script|" + key, str(sc.trigger_params.get("条件", "")), mem):
				_sc_emit_ops(sc, fire, mem)
		"feedback":
			var ev := str(sc.trigger_params.get("事件", "")).strip_edges()
			if ev != "" and _feedback_rose(ev):
				_sc_emit_ops(sc, fire, mem)

## =============================================================
## 角色条目（章节局部帧）+ 运动关键帧
## =============================================================
func chars_tick(mem: Dictionary) -> void:
	var ch_id := str(mem.get("id", ""))
	var lt := frames - int(mem.get("_start_frame", frames))
	var cs := ChapterData.parse_char_entries(str(mem.get("chars", "")))
	for i in cs.size():
		var ce: Dictionary = cs[i]
		var key: String = ch_id + "|" + str(ce["name"]) + "|" + str(i) ## 【m174 实例化】键=章|实例标|条目序（tag——同名#2 各自归属）
		var st: Dictionary = chars_state.get(key, {"entered": false, "base": str(ce["base"])})
		if not bool(st["entered"]) and lt >= int(ce["enter"]):
			char_entered.emit(str(ce["name"]), ce["pos"], ce) ## 【m176 B2】发实例标（宿主剥标·预览 tag 活态·【m182】附条目）
			st["entered"] = true
			st["base"] = str(ce["base"])
			st["timeout"] = int(ce.get("timeout", -1)) ## 【m181 D-05】超时离场（帧·-1=无）
			st["looping"] = int(ce.get("looping", 0)) ## 【m181 D-05】搭载片段循环（1=循环——Boss 循环到被打败）
			chars_state[key] = st
		elif bool(st["entered"]) and int(ce["exit"]) >= 0 and lt >= int(ce["exit"]):
			st["entered"] = false
			chars_state[key] = st
			if not _ch_base_entered_any(ch_id, str(ce["base"])):
				char_exited.emit(str(ce["name"])) ## 【m176 B2】发实例标（宿主剥标用 base；预览按 tag 活态）
		elif bool(st["entered"]) and int(st.get("timeout", -1)) > 0 and lt >= int(ce["enter"]) + int(st["timeout"]):
			## 【m181 B6 D-05】timeout=超时强制离场（exit=-1 也可超时——"出场到超时"）
			st["entered"] = false
			chars_state[key] = st
			if not _ch_base_entered_any(ch_id, str(ce["base"])):
				char_exited.emit(str(ce["name"]))
	moves_tick(mem, lt, ch_id)
	clips_tick(mem, lt, ch_id)
	anims_tick(mem, lt, ch_id)
	bg_tick(mem, lt, ch_id)

## 【m173】实例标级在场判定（搭载片段门——chara_clips 的 chara=带标全名）
func _ch_entered_any(ch_id: String, nm: String) -> bool:
	var pre := ch_id + "|" + nm + "|"
	for k2 in chars_state.keys():
		if str(k2).begins_with(pre) and bool((chars_state[k2] as Dictionary).get("entered", false)):
			return true
	return false

## 【m174】base 级在场判定（运动编排/离场去重——实体名级）
func _ch_base_entered_any(ch_id: String, base: String) -> bool:
	var pre := ch_id + "|"
	for k2 in chars_state.keys():
		if str(k2).begins_with(pre):
			var st2: Dictionary = chars_state[k2]
			if str(st2.get("base", "")) == base and bool(st2.get("entered", false)):
				return true
	return false

## 【m171 角色搭载片段】chara_clips="角色:片段@tick[:长度];…"——角色已出场门+
## 上升沿状态（同角色同 tick 同片段只发一次；循环重进=begin 清键重发）。
## 发射=char_clip_due 信号（宿主锚该角色起片段 run；len>0=按指定长度截断——
## 实现案四点草案 4：离场/到长停后续发射，弹幕不截断）
func clips_tick(mem: Dictionary, lt: int, ch_id: String) -> void:
	for cc in ChapterData.parse_chara_clips(str(mem.get("chara_clips", ""))):
		var key: String = ch_id + "|cc|" + str(cc["chara"]) + "|" + str(cc["clip"]) + "|" + str(cc["tick"])
		var st: Dictionary = chars_state.get(key, {"fired": false, "last_due": -1})
		if not _ch_entered_any(ch_id, str(cc["chara"])):
			continue ## 未出场不搭载（【m174】chara=实例标全名——精确到同名实例）
		## 【m181 B6 D-05】looping=该角色搭载片段循环重发（角色级字段——chars 条目
		## "Boss 循环到被打败"：片段播完一个周期再发·周期=自然长或 len 截断长）
		var est: Dictionary = _ch_state_of(ch_id, str(cc["chara"]))
		var looping := int(est.get("looping", 0)) == 1
		if bool(st["fired"]) and not looping:
			continue
		var due := int(cc["tick"])
		if looping and bool(st["fired"]):
			due = int(st.get("last_due", due)) + _cc_period_f(str(cc["clip"]), int(cc.get("len", -1)))
		if lt >= due:
			st["fired"] = true
			st["last_due"] = maxi(due, int(cc["tick"]))
			chars_state[key] = st
			char_clip_due.emit(str(cc["chara"]), str(cc["clip"]), int(cc["tick"]), int(cc.get("len", -1))) ## 【m176 B2】发实例标（宿主剥标 base 锚实体·预览按 tag 活态门）

## 【m181 D-05】实例标状态回查（timeout/looping 消费——chars_tick 入场时写入）
func _ch_state_of(ch_id: String, nm: String) -> Dictionary:
	var pre := ch_id + "|" + nm + "|"
	for k2 in chars_state.keys():
		if str(k2).begins_with(pre):
			return chars_state[k2]
	return {}

## 【m181 D-05】搭载片段循环周期=自然长（帧）；len 截断=按 len；解析失败=1 tick 兜底
func _cc_period_f(clip_name: String, len_frames: int) -> int:
	var cd: ClipData = THXKit.resolve_clip(clip_name)
	var nat := (cd.effective_length() * ChapterData.TICK_FRAMES) if cd != null else ChapterData.TICK_FRAMES
	if len_frames > 0:
		nat = mini(nat, len_frames)
	return maxi(nat, ChapterData.TICK_FRAMES)

## 【m181 D-04 数据面一期】char_anims 上升沿（同 clips 门——未出场不发）；
## 消费=char_anim 信号（宿主/预览贴图面后续批接线；触发器面已可用）
var _anim_state: Dictionary = {} ## ch_id|anim序 → {fired}

func anims_tick(mem: Dictionary, lt: int, ch_id: String) -> void:
	var ans := ChapterData.parse_char_anims(str(mem.get("char_anims", "")))
	for i in ans.size():
		var an: Dictionary = ans[i]
		var key := ch_id + "|anim|" + str(i)
		var st: Dictionary = _anim_state.get(key, {"fired": false})
		if bool(st["fired"]):
			continue
		if not _ch_entered_any(ch_id, str(an["chara"])):
			continue
		if lt >= int(an["tick"]):
			st["fired"] = true
			_anim_state[key] = st
			char_anim.emit(str(an["chara"]), an)

## 【m171 背景换装点】background 多目="名@tick;…"——章内到点换装（上升沿；
## tick<=0 目=章首——advance 已发过，此处不重发）
func bg_tick(mem: Dictionary, lt: int, ch_id: String) -> void:
	var entries := ChapterData.parse_bg_cell(str(mem.get("background", "")))
	if entries.size() <= 1:
		return
	for i in range(1, entries.size()):
		var e: Dictionary = entries[i]
		var key: String = ch_id + "|bg|" + str(i)
		var st: Dictionary = chars_state.get(key, {"fired": false})
		if bool(st["fired"]):
			continue
		var tk := int(e["tick"])
		## 【m180 B6 K-11】tick<=0 目=章首即换（此前跳过不重发——移到 tick0 的换装点永不生效）
		if tk <= 0 or lt >= tk:
			st["fired"] = true
			chars_state[key] = st
			background_changed.emit(str(e["name"]))

## 运动关键帧：moves="名@tick:x,y[|cx,cy];…"——段内二次贝塞尔（弯曲点=进入
## 该关键帧一段的弯曲点，缺省=直线）；首段前=出场位，末段后=末关键帧。
## 函数形态（2c 作者 20261123 确认：直接用物理类弹幕术语）：名@tick:phy(x速度
## 式,y速度式[,速度乘数式])——自该帧起逐帧积分位移（t=运动段内帧数，像素/帧
## 语义同物理弹幕 x/y/speed）；phy 段激活期间优先于贝塞尔关键帧。
var _phy_memo: Dictionary = {} ## phy 参数串 → [ex_x, ex_y, ex_spd]
var _phy_state: Dictionary = {} ## ch_id|名 → {tick, pos}
## 【m191 点46 作者问"能否朝自机做运动"】运动目标上下文：phy 表达式可用 tx/ty
## （目标位=宿主注入真自机位/预览注入假设自机位；默认=(60,200) 假设自机同款）。
## 弹幕表达式引擎同源（DanmakuExpr——gettarget 式目标引用在 phy 用 tx/ty 简式）。
var target_pos := Vector2(60.0, 200.0)

func _phy_exprs(key: String) -> Array:
	if not _phy_memo.has(key):
		var segs := EntityOps._split_top(key)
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

func moves_tick(mem: Dictionary, lt: int, ch_id: String) -> void:
	var kfs: Dictionary = {}
	var phys: Dictionary = {}
	for mv in ChapterData.parse_moves(str(mem.get("moves", ""))):
		if mv.has("phy"):
			if not phys.has(mv["name"]):
				phys[mv["name"]] = []
			(phys[mv["name"]] as Array).append(mv)
		else:
			if not kfs.has(mv["name"]):
				kfs[mv["name"]] = []
			(kfs[mv["name"]] as Array).append(mv)
	if kfs.is_empty() and phys.is_empty():
		return
	var enter_pos := {}
	for ce2 in ChapterData.parse_char_entries(str(mem.get("chars", ""))):
		enter_pos[str(ce2["base"])] = ce2["pos"] ## 【m174】编排按实体名（base）——实例标不进编排键
	## 【m195 作者令：运动不越过角色片段左右侧】有搭载片段的角色——运动只在
	## 首片段 tick~末片段 tick+len 内生效（len<=0=片段自然长×TICK_FRAMES）
	var clip_span := {}
	for cc2 in ChapterData.parse_chara_clips(str(mem.get("chara_clips", ""))):
		var cbase: String = str(ChapterData.split_chara_tag(str(cc2["chara"]))["base"])
		var ct: int = int(cc2["tick"])
		var cl: int = int(cc2.get("len", -1))
		if cl <= 0:
			var rcd: ClipData = THXKit.resolve_clip(str(cc2["clip"]))
			cl = (rcd.effective_length() * ChapterData.TICK_FRAMES) if rcd != null else 600
		if not clip_span.has(cbase):
			clip_span[cbase] = {"first": ct, "last": ct + maxi(cl, 1)}
		else:
			var sp0: Dictionary = clip_span[cbase]
			sp0["first"] = mini(int(sp0["first"]), ct)
			sp0["last"] = maxi(int(sp0["last"]), ct + maxi(cl, 1))
	## phy 函数形态（激活段=最新 tick<=lt 的条目；逐帧积分——优先于贝塞尔）
	for nm2 in phys:
		if not _ch_base_entered_any(ch_id, str(nm2)):
			continue ## 【m174】base 级门（编排=实体名）
		if clip_span.has(str(nm2)):
			var sp2: Dictionary = clip_span[str(nm2)]
			if lt < int(sp2["first"]) or lt >= int(sp2["last"]):
				continue ## 【m195 作者令】运动不越过角色片段左右侧（首片段前/末片段后冻结）
		var plist: Array = phys[nm2]
		plist.sort_custom(func(a, b): return int(a["tick"]) < int(b["tick"]))
		var active = null
		for pf in plist:
			if lt >= int(pf["tick"]):
				active = pf
		if active == null:
			continue
		var key := str(active["phy"])
		var exs: Array = _phy_exprs(key)
		var stkey := ch_id + "|" + str(nm2)
		var seg: Dictionary = _phy_state.get(stkey, {"tick": -1, "pos": Vector2.ZERO})
		if int(seg["tick"]) != int(active["tick"]):
			seg = {"tick": int(active["tick"]), "pos": enter_pos.get(nm2, Vector2.ZERO)}
		var t_seg := float(lt - int(active["tick"]))
		var ex_x = exs[0]
		var ex_y = exs[1]
		var ex_s = exs[2]
		## 【m191 点46】ctx 加 tx/ty（目标位——朝自机运动"朝目标方向单位向量×速度"
		## 可表达：x=(tx-起点x)/距离·spd 等；t 语义不变=段内帧）
		var tctx := {"t": t_seg, "tx": target_pos.x, "ty": target_pos.y}
		var vx: float = ex_x.execute_dict(tctx, 0.0) if ex_x != null else 0.0
		var vy: float = ex_y.execute_dict(tctx, 0.0) if ex_y != null else 0.0
		var spd: float = ex_s.execute_dict(tctx, 1.0) if ex_s != null else 1.0
		seg["pos"] = (seg["pos"] as Vector2) + Vector2(vx, vy) * spd
		_phy_state[stkey] = seg
		char_driven.emit(str(nm2), seg["pos"])
	for nm in kfs:
		if not _ch_base_entered_any(ch_id, str(nm)):
			continue ## 未出场不编排（【m174】base 级门）
		if clip_span.has(str(nm)):
			var spk: Dictionary = clip_span[str(nm)]
			if lt < int(spk["first"]) or lt >= int(spk["last"]):
				continue ## 【m195 作者令】运动不越过角色片段左右侧
		if phys.has(nm):
			continue ## phy 段激活的字符由积分驱动（优先于贝塞尔）
		var list: Array = kfs[nm]
		list.sort_custom(func(a, b): return int(a["tick"]) < int(b["tick"]))
		var p0: Vector2 = enter_pos.get(nm, Vector2.ZERO)
		var t0 := 0
		var target := p0
		for kf in list:
			var kt := int(kf["tick"])
			if lt < kt:
				var denom := kt - t0
				var u := 0.0 if denom <= 0 else clampf(float(lt - t0) / float(denom), 0.0, 1.0)
				var p1: Vector2 = kf["pos"]
				var ctrl: Vector2 = p0.lerp(p1, 0.5) if not bool(kf.get("has_ctrl", false)) else (kf["ctrl"] as Vector2)
				var q0 := p0.lerp(ctrl, u)
				var q1 := ctrl.lerp(p1, u)
				target = q0.lerp(q1, u) ## 二次贝塞尔（de Casteljau）
				break
			p0 = kf["pos"]
			t0 = kt
			target = p0
		char_driven.emit(str(nm), target)

## =============================================================
## 音乐方案（scheme 背景音乐节——内核自有播放器）
## =============================================================
func _music_nodes() -> void:
	if _music_a != null:
		return
	_music_a = AudioStreamPlayer.new()
	_music_b = AudioStreamPlayer.new()
	_sfx_player = AudioStreamPlayer.new()
	add_child(_music_a)
	add_child(_music_b)
	add_child(_sfx_player)

func music_resolve(track: String) -> AudioStream:
	var t := track.strip_edges()
	if t == "":
		return null
	## 【m129e】content/ 外置音乐优先（发布=content/addons/thxgamekit/music 与
	## 关卡覆盖层/thxe 包态；开发=项目根本身同文件——rpath 全局路径直读，
	## pck 原始表无裸 ogg 所以导出环境必须走这条）
	for rel_d in ["addons/thxgamekit/music", "addons/thx_gamekit/data/music"]:
		for ext2 in ["", ".ogg", ".wav", ".OGG", ".WAV"]:
			var rp := ContentFS.rpath(rel_d.path_join(t + ext2))
			if rp != "" and not rp.begins_with("res://") and FileAccess.file_exists(rp):
				var s2: AudioStream = AudioStreamWAV.load_from_file(rp) if rp.to_lower().ends_with(".wav") else AudioStreamOggVorbis.load_from_file(rp)
				if s2 != null:
					return s2
	var dirs := ["res://addons/thx_gamekit/data/music/"]
	if music_search != "":
		dirs.append(music_search)
	var cands := [t]
	for d in dirs:
		cands.append(d + t)
		for ext in [".ogg", ".wav", ".OGG", ".WAV"]:
			cands.append(d + t + ext)
	for p in cands:
		if ResourceLoader.exists(p):
			return load(p)
		if FileAccess.file_exists(p) and (p.to_lower().ends_with(".wav") or p.to_lower().ends_with(".ogg")):
			var s: AudioStream = AudioStreamWAV.load_from_file(p) if p.to_lower().ends_with(".wav") else AudioStreamOggVorbis.load_from_file(p)
			if s != null:
				return s
	return null

func music_play(track: String, start_s: float) -> void:
	var st := music_resolve(track)
	if st == null:
		if track != "":
			op_requested.emit("toast", "【章节音乐】轨未找到：%s（.ogg/.wav——data/music/ 或宿主 music 目录，按名或全路径）" % track, "music")
		return
	_music_loop_range = PackedFloat32Array()
	_music_a.stream = st
	_music_a.volume_db = 0.0
	_music_a.play(start_s)
	_music_track = track

func chapter_music(mem: Dictionary, _reentry := false) -> void:
	var plan := str(mem.get("music_plan", "")).strip_edges()
	var pl := plan.to_lower()
	var track := str(mem.get("music_track", "")).strip_edges()
	var start_s := float(str(mem.get("music_start", ""))) if str(mem.get("music_start", "")) != "" else 0.0
	if pl == "" or pl == "continue":
		## 不重复：同轨继续上一章播放进度（scheme）；换轨=从起始点起
		if track != "" and _music_track != track:
			music_play(track, start_s)
		return
	if pl.begins_with("loop"):
		music_play(track, start_s)
		var args := pl.substr(4).strip_edges().lstrip(":")
		var pts := args.split(",")
		if pts.size() >= 1 and pts[0].strip_edges().is_valid_float():
			var a := float(pts[0])
			var b := -1.0
			if pts.size() >= 2 and pts[1].strip_edges().is_valid_float():
				b = float(pts[1])
			if b < 0.0:
				if str(mem.get("loop", "")) != "slug":
					op_requested.emit("toast", "【章节音乐】内循环缺终点仅支持迟滞（slug）章节", "music")
				else:
					_music_loop_range = PackedFloat32Array([a, b])
			else:
				_music_loop_range = PackedFloat32Array([a, b])
		return
	if pl == "hard":
		music_play(track, start_s) ## 硬起始：直接从起始点开始
		return
	if pl == "soft":
		## 软起始：等功率转场（旧轨 cos 衰减/新轨 sin 起升，2 秒——scheme"前后若干秒"）
		var st2 := music_resolve(track)
		if st2 == null:
			if track != "":
				op_requested.emit("toast", "【章节音乐】轨未找到：%s（.ogg/.wav）" % track, "music")
			return
		var np := _music_b
		np.stream = st2
		np.volume_db = linear_to_db(0.0001)
		np.play(start_s)
		_music_track = track
		_music_loop_range = PackedFloat32Array()
		_xfade_in = np
		_xfade_out = _music_a
		var tw := create_tween()
		tw.tween_method(_xfade_step, 0.0, 1.0, 2.0)
		tw.tween_callback(_xfade_done)
		return
	if pl.begins_with("sfx"):
		sfx_fade_and_play(track, start_s, plan)
		return
	op_requested.emit("toast", "【章节音乐】未知方案：%s（continue/hard/soft/sfx/loop:A[,B]）" % plan, "music")

func _xfade_step(p: float) -> void:
	if _xfade_in != null:
		_xfade_in.volume_db = linear_to_db(maxf(sin(p * PI / 2.0), 0.0001))
	if _xfade_out != null:
		_xfade_out.volume_db = linear_to_db(maxf(cos(p * PI / 2.0), 0.0001))

func _xfade_done() -> void:
	if _xfade_out != null:
		_xfade_out.stop()
		_xfade_out.volume_db = 0.0
	if _xfade_in != null:
		_xfade_in.volume_db = 0.0
		var old_a := _music_a
		_music_a = _xfade_in
		_music_b = old_a
	_xfade_in = null
	_xfade_out = null

func sfx_fade_and_play(track: String, start_s: float, plan: String) -> void:
	## 音效起始（scheme）：旧轨 fade 秒内渐弱→静音→[音效]→delay 秒后从起始点播放
	var fade := 2.0
	var delay := 1.0
	var sfxp := ""
	var argstr := plan.substr(3).strip_edges().lstrip(":")
	for seg in argstr.split(";"):
		var s := seg.strip_edges()
		if s == "":
			continue
		var ci := s.find(":")
		if ci > 0:
			var k := s.substr(0, ci).to_lower()
			var v := s.substr(ci + 1).strip_edges()
			if k == "fade" and v.is_valid_float():
				fade = float(v)
			elif k == "delay" and v.is_valid_float():
				delay = float(v)
			elif k == "sfx":
				sfxp = v
		else:
			sfxp = s
	_sfx_pending = {"track": track, "start": start_s, "sfx": sfxp}
	var tw := create_tween()
	tw.tween_method(_sfx_fade_step, 0.0, 1.0, maxf(fade, 0.1))
	tw.tween_callback(_sfx_silence)
	tw.tween_interval(maxf(delay, 0.1))
	tw.tween_callback(_sfx_then_play)

func _sfx_fade_step(p: float) -> void:
	if _music_a != null and _music_a.playing:
		_music_a.volume_db = linear_to_db(maxf(cos(p * PI / 2.0), 0.0001))

func _sfx_silence() -> void:
	if _music_a != null:
		_music_a.stop()
		_music_a.volume_db = 0.0
	var sfxp := str(_sfx_pending.get("sfx", ""))
	if sfxp != "" and _sfx_player != null:
		var st := music_resolve(sfxp)
		if st != null:
			_sfx_player.stream = st
			_sfx_player.play()

func _sfx_then_play() -> void:
	if _sfx_player != null:
		_sfx_player.stop()
	music_play(str(_sfx_pending.get("track", "")), float(_sfx_pending.get("start", 0.0)))

func _music_tick() -> void:
	## 内循环区间守门：播到 B 回 A（B<0=到结束仅 slug 语义，无 B 界）
	if _music_loop_range.size() == 2 and _music_a != null and _music_a.playing:
		var b := _music_loop_range[1]
		if b >= 0.0 and _music_a.get_playback_position() >= b:
			_music_a.seek(_music_loop_range[0])

func _video_note() -> void:
	pass ## 视频背景归宿主渲染（background_changed 信号）——内核无视频面
