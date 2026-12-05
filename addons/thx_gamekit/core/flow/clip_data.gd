class_name ClipData
extends RefCounted
## =============================================================
## 【m85 弹幕片段（作者裁定 20261117，scheme 新二 710/142）】
## 片段=可安放数个弹幕事件的时间轴（0.1s/tick）。火力点配置从"弹幕本身"
## 改为"单个仅含单个弹幕的片段"——迁移期全部为单事件 tick0 片段；
## 片段长度来自火力点延迟（角色 CSV 的 Cd 类=消望插件数据）作**最低长度**。
## 以后角色弹幕修改流程：弹幕配置给片段 → 将片段配置给角色。
## 存储：danmaku_clip.csv 三列（clip_name,length,ticks——ticks 格为 JSON
## {"0":["demo_aimed"]}，RFC4180 引号双写转义，与 spell.csv 同法）。
## =============================================================

var clip_name := "untitled_clip"
var length_ticks := 1 ## 片段长度（tick；上限 256——作者 20261118：更长交给章节剪辑）
var ticks := {}       ## int tick -> Array[String 事件名]（升序求值）
## 【m87 资源管理（scheme #资源管理/冷知识）】分组标签（legacy=THX75 原有片段
## 打包组；空=未分组）。完整"多 csv 文件+目录树"资源分组=资源管理大功能
## （后续版本），本字段先行占位——列表按此分组显示、CSV 第 4 列持久化
var group := ""
## 【m167→m168 语义纠正（作者裁定：Dialogic=关卡之外的对话（NPC 对话等）——
## 不做插件内支持/联动；本字段=THXGameKit 自有的**关卡场内对话链**引用——
## 东方原作式对话框：自机×对战目标角色、Z 推进——策划案草稿见
## aiTest/0.2.0/问题专案/20261205_m168_场内对话系统策划案草稿.md】
## dialog=场内对话链条引用（占位——运行时消费随对话系统批；CSV 第 6 列）
var dialog := ""
## 【m154 A1 终止符（作者批复+策划案"终止符：整个片段的结束，要不然它的长度
## 将会顶天25.6秒"）】终止符=片段必有的标识——代替媒体规定片段时长；
## -1=未设（回退 length_ticks 最低长度语义）
var end_tick := -1
## 【m163→m164 快照缓存（作者架构定稿 v2.2）】弹幕表现快照——首次预览/参数验证时构建；
## frames=相对火力点位置序列（与角色运动解耦——角色运动修改零重建）；
## expire_frame=全过期/处决时间（锚点后已完结片段直接裁剪跳过）；
## 随机变量冻结（确定性 seed 采样）；snap_ver 变化=失效重建。
var snap := {} ## {ver: int, expire_frame: int, clip_len_frames: int, frames: Dictionary, bullet_peak: int}
var snap_ver := 0

const SNAP_ORIGIN := Vector2(200.0, 120.0)
const SNAP_TARGET := Vector2(200.0, 300.0)
const SNAP_MAX_PER_FRAME := 512

func bump_snap() -> void:
	## 参数改动失效钩子（ticks/终止符/长度/关联事件编译验证变化处调用）
	snap_ver += 1
	snap = {}

func is_snap_valid() -> bool:
	return not snap.is_empty() and int(snap.get("ver", -1)) == snap_ver

func snap_expire_frame() -> int:
	if is_snap_valid():
		return int(snap.get("expire_frame", effective_length() * 6))
	return effective_length() * 6

func uses_event(ev_name: String) -> bool:
	for k in ticks:
		var arr: Array = ticks[k]
		if arr.has(ev_name):
			return true
	return false

## 构建或复用本片段的相对火力点快照缓存（冻结随机变量，逐帧采样真实 Bullet 轨迹）
func ensure_snap(resolver: Callable = Callable(), max_frames: int = 900) -> Dictionary:
	if is_snap_valid():
		return snap
	var resolve_fn: Callable = resolver
	if not resolve_fn.is_valid():
		resolve_fn = func(n: String) -> DanmakuEventData:
			return THXKit.get_event(n)
	var entries: Array = flat_entries()
	var clip_len_f: int = effective_length() * 6
	if entries.is_empty():
		snap = {"ver": snap_ver, "expire_frame": 0, "clip_len_frames": clip_len_f, "frames": {}, "bullet_peak": 0}
		return snap
	## 冻结随机变量：以 clip_name + snap_ver 推导确定性种子
	seed(hash(clip_name) ^ (snap_ver * 2654435761))
	var world := _SnapSimWorld.new()
	world.resolver = resolve_fn
	world.target_pos = SNAP_TARGET
	var by_frame: Dictionary = {}
	var max_entry_f := 0
	for ent in entries:
		var ef: int = int(ent["tick"]) * 6
		if ef > max_entry_f:
			max_entry_f = ef
		if not by_frame.has(ef):
			by_frame[ef] = []
		(by_frame[ef] as Array).append(String(ent["name"]))
	var pend: Array = [] ## 旋转延时队列 [{at, ang, rid, frames, pinned, et, ev}]
	var frames_out: Dictionary = {}
	var last_active_f := -1
	var peak_cnt := 0
	for f in max_frames:
		world.frame = f
		## 1. 到点触发本帧的片段事件
		if by_frame.has(f):
			for ev_nm in (by_frame[f] as Array):
				var ev0: DanmakuEventData = resolve_fn.call(String(ev_nm))
				if ev0 != null:
					_snap_fire_event(world, pend, ev0, SNAP_ORIGIN, true)
		## 2. 消费旋转延时队列
		for pi in range(pend.size() - 1, -1, -1):
			var pr: Dictionary = pend[pi]
			pr["frames"] = int(pr["frames"]) - 1
			if int(pr["frames"]) <= 0:
				var pev: DanmakuEventData = pr["ev"]
				var pb := _snap_spawn_copy(world, pev, pr["at"], float(pr["ang"]), int(pr["rid"]), pr["pinned"], float(pr["et"]))
				if pb != null:
					pb.repeat_enabled = false
				pend.remove_at(pi)
		## 3. 推进存活弹幕 + 处理 repeat + 出界剔除
		var blist: Array = world.bullets
		for bi in range(blist.size() - 1, -1, -1):
			var b: Bullet = blist[bi]
			if not b.update(1.0):
				blist.remove_at(bi)
				continue
			if b.repeat_tick():
				if b.ev.rotate_div.strip_edges() not in ["", "0"]:
					_snap_fire_event(world, pend, b.ev, b.repeat_origin(), false)
				else:
					var rc := _snap_spawn_copy(world, b.ev, b.repeat_origin(), 0.0, 0, Vector2.ZERO, 0.0)
					if rc != null:
						rc.repeat_enabled = false
			if b.pos.x < -80.0 or b.pos.x > 480.0 or b.pos.y < -80.0 or b.pos.y > 480.0:
				blist.remove_at(bi)
		## 4. 采样本帧相对火力点状态
		if not blist.is_empty():
			var snap_f: Array = []
			var cap: int = mini(blist.size(), SNAP_MAX_PER_FRAME)
			for si in cap:
				var sb: Bullet = blist[si]
				if sb.hidden_now:
					continue
				var mc: Color = sb.modulate_color()
				var col := Color(mc.r, mc.g, mc.b, sb.current_alpha_01())
				if sb.ev.tag == DanmakuEventData.TAG_LASER:
					var rel_pts := PackedVector2Array()
					for lp in sb.laser_samples:
						rel_pts.append(lp - SNAP_ORIGIN)
					var lw: float = sb.laser_width() * 2.0
					if sb.t <= sb.alarm_now:
						lw *= 0.3
					snap_f.append({"laser": rel_pts, "lw": lw, "col": col})
				else:
					snap_f.append({
						"rel": sb.pos - SNAP_ORIGIN,
						"rot": sb.draw_rotation(),
						"tex": sb.tex,
						"scale": sb.ev.danmaku_size_muti,
						"col": col,
					})
			if not snap_f.is_empty():
				frames_out[f] = snap_f
				last_active_f = f
				if snap_f.size() > peak_cnt:
					peak_cnt = snap_f.size()
		## 5. 所有事件已发完且无延时无活弹 → 精确截断（确定全过期时间）
		if f >= max_entry_f and pend.is_empty() and blist.is_empty():
			break
	randomize()
	var exp_f: int = (last_active_f + 1) if last_active_f >= 0 else 0
	snap = {
		"ver": snap_ver,
		"expire_frame": exp_f,
		"clip_len_frames": clip_len_f,
		"frames": frames_out,
		"bullet_peak": peak_cnt,
	}
	return snap

static func _snap_eval_ctx(world: _SnapSimWorld, at: Vector2) -> Dictionary:
	var tp: Vector2 = world.target_pos
	var c := {
		"field_t": float(world.frame), "field_phase": 1.0,
		"t": 0.0, "t_copy": 0.0, "t_r": 0.0,
		"rate_roll": 0.0, "pattern_roll": 0.0, "rotate_id": 0.0,
		"r0": 0.0, "r1": 0.0, "n": 0.0, "self_x": at.x, "self_y": at.y,
	}
	if tp != at:
		c["target_x"] = tp.x - at.x
		c["target_y"] = tp.y - at.y
		c["d"] = tp.distance_to(at)
	return c

static func _snap_spawn_copy(world: _SnapSimWorld, ev: DanmakuEventData, at: Vector2, ang: float, rid: int, pinned: Vector2, event_t: float) -> Bullet:
	if ev == null or world.bullets.size() >= SNAP_MAX_PER_FRAME:
		return null
	var b := Bullet.new()
	b.rot_angle = ang
	b.rotate_id = rid
	b.pinned_dir = pinned
	b.t_event = event_t
	b.setup(ev, at, 0, null, world, 0, {"wpcs": 1, "to_c": 0, "main_lr": 0, "sub_lr": 0})
	world.bullets.append(b)
	return b

static func _snap_fire_event(world: _SnapSimWorld, pend: Array, ev: DanmakuEventData, base_at: Vector2, carrier: bool) -> void:
	if ev == null:
		return
	var ctx0 := _snap_eval_ctx(world, base_at)
	var sp0: Dictionary = ev.eval_spawn_params(ctx0)
	var at_base: Vector2 = base_at + Vector2(float(sp0.get("xoff", 0.0)), float(sp0.get("yoff", 0.0)))
	var rp: Dictionary = ev.eval_rotate_params(ctx0)
	var plan: Array = DanmakuEventData.rotate_release_plan(rp)
	if plan.is_empty():
		return
	var positions: PackedFloat32Array = DanmakuEventData.rotate_positions(rp)
	var delay_step: int = int(rp.get("delay", 0))
	var anchor_base := Vector2.ZERO
	for si in plan.size():
		for pair in (plan[si] as Array):
			var k: int = int(pair[0])
			var rid: int = int(pair[1])
			var ang: float = (positions[k] if k < positions.size() else 0.0) + float(rp.get("offset", 0.0))
			if delay_step <= 0 or si == 0:
				var b := _snap_spawn_copy(world, ev, at_base, ang, rid, anchor_base, 0.0)
				if si == 0 and b != null:
					if anchor_base == Vector2.ZERO:
						anchor_base = b.dir.rotated(-ang)
					if not carrier:
						b.repeat_enabled = false
			else:
				pend.append({
					"ev": ev, "at": at_base, "ang": ang, "rid": rid,
					"frames": si * delay_step, "pinned": anchor_base, "et": float(si * delay_step),
				})

class _SnapSimWorld extends RefCounted:
	var frame := 0
	var bullets: Array = []
	var resolver: Callable = Callable()
	var target_pos := Vector2(200.0, 300.0)

	func bullet_time_frames() -> float:
		return float(frame)

	func bullet_phase() -> int:
		return 1

	func bullet_nearest_enemy(_side: int, _from: Vector2) -> Object:
		return null

	func bullet_nearest_enemy_pos(_side: int, _from: Vector2) -> Vector2:
		return target_pos

	func bullet_hit_query(_cx: float, _cy: float, _r: float, _s: int, _e) -> Dictionary:
		return {}

	func spawn_event_by_name(event_name: String, at: Vector2, side: int, depth: int) -> void:
		if depth > Bullet.MAX_DEPTH or bullets.size() >= ClipData.SNAP_MAX_PER_FRAME:
			return
		if not resolver.is_valid():
			return
		var chain: DanmakuEventData = resolver.call(event_name)
		if chain == null:
			return
		var b := Bullet.new()
		b.setup(chain, at, side, null, self, depth, {})
		bullets.append(b)

func effective_length() -> int:
	## 权威时长源：终止符优先（时间轴块宽/预演/帧格条统一走此）
	return end_tick if end_tick > 0 else length_ticks

## 按 tick 升序展开为 [{tick:int, name:String}]
## （length_ticks=**最低长度**——只约束火力点节拍对齐，不截断事件）
func flat_entries() -> Array:
	var out: Array = []
	var ks: Array = ticks.keys()
	ks.sort()
	for k in ks:
		for nm in ticks[k]:
			out.append({"tick": int(k), "name": String(nm)})
	return out

## —— 编辑器助手（与 TimelineData add_event/set_events 同构）——
func events_at(tick: int) -> Array:
	return ticks.get(tick, [])

func add_event(tick: int, ev_name: String) -> void:
	bump_snap() ## 【m163】快照失效
	var arr: Array = ticks.get(tick, [])
	if not arr.has(ev_name):
		arr.append(ev_name)
	ticks[tick] = arr

func set_events(tick: int, names: Array) -> void:
	bump_snap() ## 【m163】快照失效
	if names.is_empty():
		ticks.erase(tick)
	else:
		ticks[tick] = names

static func _cell_json(ticks: Dictionary) -> String:
	var out := {}
	for k in ticks:
		out[str(int(k))] = ticks[k]
	return JSON.stringify(out)

static func _parse_cell(cell: String) -> Dictionary:
	var c := cell.strip_edges()
	if c == "":
		return {}
	var v: Variant = JSON.parse_string(c)
	if v is Dictionary:
		var out := {}
		for k in v:
			out[int(k)] = v[k]
		return out
	return {}

## danmaku_clip.csv 解析（header=clip_name,length,ticks[,group]——3 列旧文件兼容）
static func parse_csv(text: String) -> Array:
	var out: Array = []
	for raw in text.split("\n", false):
		var line: String = raw.strip_edges().trim_suffix("\r")
		if line == "" or line.begins_with("clip_name,"):
			continue
		var cells := DanmakuEventData.split_csv_line(line)
		if cells.size() < 3:
			continue
		var cd := ClipData.new()
		cd.clip_name = cells[0]
		cd.length_ticks = clampi(int(cells[1].to_float()), 1, 256) ## 【m87】上限 256
		cd.ticks = _parse_cell(cells[2])
		if cells.size() >= 4:
			cd.group = cells[3].strip_edges()
		if cells.size() > 4 and cells[4].strip_edges() != "" and cells[4].strip_edges().is_valid_int():
			cd.end_tick = clampi(cells[4].strip_edges().to_int(), 1, 256) ## 【m154 A1】第 5 列终止符（4 列旧文件兼容）
		if cells.size() >= 6:
			cd.dialog = cells[5].strip_edges() ## 【m168】第 6 列场内对话链（dialog 引用）
		out.append(cd)
	return out

func to_csv_row() -> String:
	## 六列：名/长度/ticks(JSON)/分组/终止符/场内对话链——JSON 格含逗号需引号包裹（RFC4180 双写）
	var j := _cell_json(ticks)
	var dg := dialog.replace('"', '""')
	if dg != "" and (dg.contains(",") or dg.contains('"')):
		dg = '"%s"' % dg
	return "%s,%d,\"%s\",%s,%d,%s" % [clip_name, length_ticks, j.replace("\"", "\"\""), group, end_tick, dg]

## danmaku_clip.csv 全文（表头+逐行）——编辑器包保存/导出官方数据用
static func save_csv(clips: Array) -> String:
	var lines: Array[String] = ["clip_name,length,ticks,group,end_tick,dialog"] ## 【m154 A1】5 列→【m168】6 列（场内对话链）
	for c in clips:
		lines.append((c as ClipData).to_csv_row())
	return "\n".join(lines) + "\n"
