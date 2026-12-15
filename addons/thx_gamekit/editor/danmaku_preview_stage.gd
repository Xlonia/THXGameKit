extends Node2D
## =============================================================
## 弹幕显示浮窗舞台（作者批复 2026-10-03）：
##   "弹幕显示"= 一个独立浮窗，玩家在该浮窗内按 Z 让角色发射弹幕
##   （仅限单个弹幕事件）。直接作为 OS Window 的子节点（Window 即 Viewport，
##   输入/渲染原生可用，无需 SubViewport）。
## 舞台：400×400 逻辑画布按窗口缩放；角色在 (200,250)，敌人假想点在正上方
## （target_x/y 等变量在弹幕出现瞬间取定值——与战场同语义，弹幕直线飞出）。
## 渲染：与战场同一 HS 上色材质（MultiMesh）+ 我方法弹白色前向轨道。
## =============================================================

const LOGICAL := 400.0
## 【批复#7】浮窗内缩放：0.5~3.0 倍（鼠标滚轮调节），窗口本身可自由拖拽缩放
var zoom := 1.0

var ev: DanmakuEventData = null
var bullets: Array = []
var _pend: Array = [] ## 旋转重复延时副本 {at, ang, rid, frames}
## 【m87 片段/符卡预览（作者 20261118）】clip=按住 Z 循环释放；spell=Z 释放
## 符卡（steps_start 的 playclips 一次播放/loopclips 持续循环——scheme 1124-1126）
var clip: ClipData = null
var spell: SpellData = null
var _z_held := false
var _clip_pend: Array = [] ## 片段内延时条目 {frames, ev}
var _clip_playing := false
var _clip_cycle := 0
var _loop_clip: ClipData = null
var _loop_acc := 0
var char_pos := Vector2(200, 250)
var frame := 0
var _mm_cache: Dictionary = {}
var _mm_last_cnt: Dictionary = {}
var _mm_layer: Node2D
## 【m164 A7 v2.2】内嵌章节预览模式：不抢改位置/缩放，不抢吃按键，并支持叠加快照弹幕层
var embedded_mode := false
var snap_bullets: Array = [] ## [{pos:Vector2, rot:float, tex:Texture2D, scale:float, col:Color}] 或激光 {laser:PackedVector2Array, lw:float, col:Color}

func _ready() -> void:
	## 【修复 20261020】背景不再用 ColorRect 子节点——子节点绘制在父节点
	## _draw 之上，会把激光线/轨道全盖住（仅框外露出）；改 _draw 首笔画背景
	_mm_layer = Node2D.new()
	## 复用战场绘制桥（draw_kind="bulletmm" → 本舞台 draw_bullet_mm）
	_mm_layer.set_script(load(THXKit.kpath("res://addons/thx_gamekit/editor/arena_painters.gd")))
	_mm_layer.host = self
	_mm_layer.draw_kind = "bulletmm"
	var mat := ShaderMaterial.new()
	mat.shader = load(THXKit.kpath("res://addons/thx_gamekit/shaders/bullet_tint.gdshader"))
	_mm_layer.material = mat
	add_child(_mm_layer)
	if get_viewport() != null:
		get_viewport().size_changed.connect(_adapt)
	call_deferred("_adapt")

func _adapt() -> void:
	if embedded_mode:
		return
	## 【崩溃修复 20261003】再点浮窗按钮时旧窗体 queue_free 竞态会令
	## get_viewport() 为空——判空直接返回（新窗体的 _adapt 会接管适配）
	var vp := get_viewport()
	if vp == null:
		return
	var sz := vp.get_visible_rect().size
	var sc: float = minf(sz.x, sz.y) / LOGICAL * zoom ## 窗口自适应 × 用户缩放
	scale = Vector2(sc, sc)
	position = (sz - Vector2(LOGICAL, LOGICAL) * sc) * 0.5

## 滚轮=浮窗内缩放（0.5~3.0；批复#7）
func _unhandled_input(event: InputEvent) -> void:
	if embedded_mode:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = clampf(zoom + 0.1, 0.5, 3.0)
			_adapt()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = clampf(zoom - 0.1, 0.5, 3.0)
			_adapt()
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_Z:
				_z_held = true
				fire_once()
			KEY_ESCAPE:
				get_window().queue_free()
	elif event is InputEventKey and not event.pressed and event.keycode == KEY_Z:
		_z_held = false ## 【m87】按住循环检测需要释放沿

func set_event(e: DanmakuEventData) -> void:
	ev = e
	for b in bullets.duplicate():
		bullets.erase(b)
	queue_redraw()

## 【m87】片段预览：按住 Z 循环释放（一轮播完仍按住=再播）
func set_clip(c: ClipData) -> void:
	clip = c
	spell = null
	_loop_clip = null
	_clip_playing = false
	for b in bullets.duplicate():
		bullets.erase(b)
	queue_redraw()

## 【m87】符卡预览：Z 释放（steps_start 里 playclips 一次/loopclips 循环）
func set_spell(sp: SpellData) -> void:
	spell = sp
	clip = null
	for b in bullets.duplicate():
		bullets.erase(b)
	queue_redraw()

func _resolve_ev_any(n: String) -> DanmakuEventData:
	## 【m192 根修】五级=工作集>THXKit.mod>THXKit.official>GameGlobals.mod>
	## GameGlobals.official——工作集改参实时可见（预览忠实性）
	var e: DanmakuEventData = THXKit.resolve_event_by_name(n)
	if e != null:
		return e
	return GameGlobals.get_event(n)

func _clip_cycle_len(c: ClipData) -> int:
	var mx := c.length_ticks
	for k in c.ticks.keys():
		mx = maxi(mx, int(k) + 1)
	return maxi(6, mx * 6)

func _play_clip(c: ClipData) -> void:
	var at := char_pos + Vector2(0, -8)
	for ent in c.flat_entries():
		var e2 := _resolve_ev_any(String(ent["name"]))
		if e2 == null:
			continue
		if int(ent["tick"]) == 0:
			fire_once_at(at, e2)
		else:
			_clip_pend.append({"frames": int(ent["tick"]) * 6, "ev": e2})

func _run_spell_steps() -> void:
	if spell == null:
		return
	for st in spell.steps_start:
		var op := String(st.get("op", ""))
		if op == "playclips" or op == "loopclips":
			var cd: ClipData = THXKit.resolve_clip(String(st.get("arg", "")).strip_edges())
			if cd == null:
				continue
			if op == "playclips":
				_play_clip(cd)
			else:
				_loop_clip = cd
				_loop_acc = 0
				_play_clip(cd) ## 首轮立即起播
	## 【流程 F2】挂载脚本（spellstart 预设）的 playclips/loopclips 同样起播（预览只表演片段）
	for sn in spell.scripts_list():
		var sc := FlowScriptStore.load_script(sn)
		if sc == null or sc.trigger_fire() != "spellstart":
			continue
		for stn in sc.ops:
			var op2 := str((stn as Dictionary).get("op", ""))
			if op2 != "playclips" and op2 != "loopclips":
				continue
			var args: Array = (stn as Dictionary).get("args", [])
			var cd2: ClipData = THXKit.resolve_clip(str(args[0]).strip_edges() if args.size() > 0 else "")
			if cd2 == null:
				continue
			if op2 == "playclips":
				_play_clip(cd2)
			else:
				_loop_clip = cd2
				_loop_acc = 0
				_play_clip(cd2)

const MAX_PREVIEW_BULLETS := 2000 ## 【22b 20261030】预览弹上限（超出移除最旧；
## 预览=看形状非对局——战场 cap 6000 在预览会 6000×12µs≈72ms/帧=physics 81ms 卡顿源）

func _physics_process(_delta: float) -> void:
	frame += 1
	while bullets.size() > MAX_PREVIEW_BULLETS:
		bullets.pop_front()
	var dt := 1.0
	## 【m87】片段内延时条目
	for i in range(_clip_pend.size() - 1, -1, -1):
		var ce: Dictionary = _clip_pend[i]
		ce["frames"] = int(ce["frames"]) - 1
		if int(ce["frames"]) <= 0:
			fire_once_at(char_pos + Vector2(0, -8), ce["ev"])
			_clip_pend.remove_at(i)
	## 【m87】loopclips 持续循环（符卡预览）
	if _loop_clip != null:
		_loop_acc += 1
		if _loop_acc >= _clip_cycle_len(_loop_clip):
			_loop_acc = 0
			_play_clip(_loop_clip)
	## 【m87】片段预览按住 Z 循环（一轮播完仍按住=再播；松开=本轮播完即停）
	if clip != null and _z_held and not _clip_playing:
		_clip_playing = true
		_clip_cycle = 0
		_play_clip(clip)
	if _clip_playing:
		_clip_cycle += 1
		if _clip_cycle >= _clip_cycle_len(clip):
			if _z_held:
				_clip_cycle = 0
				_play_clip(clip)
			else:
				_clip_playing = false
	for i in range(_pend.size() - 1, -1, -1):
		var pr: Dictionary = _pend[i]
		pr["frames"] = int(pr["frames"]) - 1
		if int(pr["frames"]) <= 0:
			var pc := _spawn_copy(pr["at"], pr["ang"], pr["rid"], pr.get("pinned", Vector2.ZERO), float(pr.get("et", 0.0)))
			if pc != null:
				pc.repeat_enabled = false ## 【修复 20261025】延时副本不带节拍（防指数繁殖）
			_pend.remove_at(i)
	## 【修复 20261024】预览浮窗繁殖 repeat（作者批复：非旋转重复在此"失效"——
	## 原预览不繁殖）。载体携带节拍；子代禁用（与战场同语义：非旋转=单弹补发，
	## 旋转事件=整扇重放）
	for i in range(bullets.size() - 1, -1, -1):
		var b: Bullet = bullets[i]
		if not b.update(dt):
			bullets.remove_at(i)
			continue
		if b.repeat_tick():
			if b.ev.rotate_div.strip_edges() not in ["", "0"]:
				fire_once_at(b.repeat_origin(), b.ev) ## 整扇重放（不再携带节拍）
			else:
				var ch := _spawn_copy(b.repeat_origin(), 0.0, 0, Vector2.ZERO)
				ch.repeat_enabled = false
		if pos_out(b.pos):
			bullets.remove_at(i)
	_mm_layer.queue_redraw()
	queue_redraw()

func pos_out(p: Vector2) -> bool:
	return p.x < -80 or p.x > 480 or p.y < -80 or p.y > 480

func fire_once() -> void:
	if ev == null:
		return
	var sp0: Dictionary = ev.eval_spawn_params(_rot_eval_ctx())
	var at: Vector2 = char_pos + Vector2(0, -8) 		+ Vector2(float(sp0.get("xoff", 0.0)), float(sp0.get("yoff", 0.0)))
	fire_once_from(at)

func _rot_eval_ctx() -> Dictionary:
	var at := char_pos + Vector2(0, -8)
	var tp := bullet_nearest_enemy_pos(0, at)
	var c := {"field_t": float(frame), "field_phase": 1.0,
		"t": 0.0, "t_copy": 0.0, "t_r": 0.0,
		"rate_roll": 0.0, "pattern_roll": 0.0, "rotate_id": 0.0,
		"r0": 0.0, "r1": 0.0, "n": 0.0, "self_x": at.x, "self_y": at.y}
	if tp != at:
		c["target_x"] = tp.x - at.x
		c["target_y"] = tp.y - at.y
		c["d"] = tp.distance_to(at)
	return c

func _spawn_copy(at: Vector2, ang: float, rid: int, pinned: Vector2 = Vector2.ZERO, event_t := 0.0) -> Bullet:
	var b := Bullet.new()
	b.rot_angle = ang ## 必须先于 setup：冻结表达式在 setup 内引用 rotate_id
	b.rotate_id = rid
	b.pinned_dir = pinned
	b.t_event = event_t ## t=事件已存续（延时副本=步进延时）
	b.setup(ev, at, 0, null, self, 0, {"wpcs": 1, "to_c": 0, "main_lr": 0, "sub_lr": 0})
	bullets.append(b)
	return b

## repeat 整扇重放（事件可能非当前 ev——按传入事件展开）
## 【修复 20261024】重放的副本一律不再携带 repeat 节拍——否则扇生扇、
## 指数繁殖（作者实测"恐怖的循环"）；只有顶层 Z 发射的载体带节拍
func fire_once_at(at: Vector2, for_ev: DanmakuEventData) -> void:
	var held := ev
	ev = for_ev
	fire_once_from(at, false)
	ev = held

## fire_once 的可指定起点版（原 fire_once=从角色处 Z 发射）
## carrier=true：首发载体携带 repeat 节拍；重放/子代恒 false
func fire_once_from(at_base: Vector2, carrier := true) -> void:
	if ev == null:
		return
	var ctx := _rot_eval_ctx()
	var rp: Dictionary = ev.eval_rotate_params(ctx)
	var plan: Array = DanmakuEventData.rotate_release_plan(rp)
	if plan.is_empty():
		return
	var positions: PackedFloat32Array = DanmakuEventData.rotate_positions(rp)
	var delay_step: int = int(rp.get("delay", 0))
	var anchor_base := Vector2.ZERO
	for si in plan.size():
		for pair in plan[si]:
			var k: int = int(pair[0])
			var rid: int = int(pair[1])
			var ang: float = (positions[k] if k < positions.size() else 0.0) + float(rp.get("offset", 0.0))
			if delay_step <= 0 or si == 0:
				var b := _spawn_copy(at_base, ang, rid, anchor_base)
				if si == 0:
					if b != null and anchor_base == Vector2.ZERO:
						anchor_base = b.dir.rotated(-ang)
					if b != null and not carrier:
						b.repeat_enabled = false ## 重放副本不带节拍（防指数繁殖）
			else:
				_pend.append({"at": at_base, "ang": ang, "rid": rid, "frames": si * delay_step,
					"pinned": anchor_base, "et": float(si * delay_step)})

## —— Bullet 世界接口（极简桩：假想敌在角色正上方）——
func bullet_time_frames() -> float:
	return float(frame)

func bullet_phase() -> int:
	return 1

func bullet_nearest_enemy(_side: int, _from: Vector2) -> Object:
	return null

func bullet_nearest_enemy_pos(_side: int, _from: Vector2) -> Vector2:
	## 【批复 20261019】光标位置=被瞄准的假想敌（自机狙在预览中可用）
	var lp := get_local_mouse_position()
	return Vector2(clampf(lp.x, -80.0, 480.0), clampf(lp.y, -80.0, 480.0))

func bullet_hit_query(_cx: float, _cy: float, _r: float, _s: int, _e) -> Dictionary:
	return {}

func spawn_event_by_name(event_name: String, at: Vector2, side: int, depth: int) -> void:
	if depth > Bullet.MAX_DEPTH:
		return
	var chain: DanmakuEventData = _resolve_ev_any(event_name) ## 【m192】五级链统一
	if chain == null:
		return
	var b := Bullet.new()
	b.setup(chain, at, side, null, self, depth, {})

	bullets.append(b)

## —— 绘制（与战场同款：MultiMesh+HS材质 / 白色前向轨道 / 激光线）——
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(LOGICAL, LOGICAL)), Color(0.04, 0.05, 0.09))
	if not embedded_mode:
		_draw_rotate_fan()
		draw_circle(char_pos, 4.0, Color(0.4, 0.7, 1.0))
		draw_arc(char_pos, 6.0, 0, TAU, 16, Color.WHITE, 0.5)
	for b in bullets:
		var bl: Bullet = b
		if bl.hidden_now:
			continue
		if bl.ev.tag == DanmakuEventData.TAG_LASER:
			var c := bl.modulate_color()
			c.a = bl.current_alpha_01()
			var w := bl.laser_width() * 2.0
			if bl.t <= bl.alarm_now:
				w *= 0.3
			for i in bl.laser_samples.size() - 1:
				draw_line(bl.laser_samples[i], bl.laser_samples[i + 1], c, w)
	## 【m164 A7 v2.2】快照激光弹绘制
	for sb in snap_bullets:
		if (sb as Dictionary).has("laser"):
			var pts: PackedVector2Array = sb["laser"]
			var col2: Color = sb["col"]
			var lw2: float = float(sb.get("lw", 2.0))
			for li in pts.size() - 1:
				draw_line(pts[li], pts[li + 1], col2, lw2)
		## 【22b 20261030】轨道线并入 MultiMesh（每弹 draw_line ~30µs，
		## 预览密集时 prim 22000+=卡顿源；战场同修）

## 【旋转重复预览（弹幕编辑器-新 20261015）】旋转散布存在时显示半透明扇形
## 与分割点（副本角度偏差）。扇形默认朝右——它是"角度偏差"的投射，
## 不与弹幕实际方向重合（作者原文：想总是重合只会更麻烦）。
func _draw_rotate_fan() -> void:
	if ev == null:
		return
	var rp: Dictionary = ev.eval_rotate_params(_rot_eval_ctx())
	if int(rp.get("div", 0)) <= 0:
		return
	var rng := float(rp.get("range", 0.0))
	var off := float(rp.get("offset", 0.0))
	var base := char_pos + Vector2(0, -8)
	var r := 110.0
	var edge := Color(0.55, 0.85, 1.0, 0.4)
	if rng >= PI:
		draw_circle(base, r, Color(0.55, 0.85, 1.0, 0.08)) ## 全圆
		draw_arc(base, r, 0.0, TAU, 64, edge, 1.0)
	else:
		var a0 := -rng * 0.5 + off
		var pts := PackedVector2Array([base])
		for i in 25:
			var a := a0 + rng * float(i) / 24.0
			pts.append(base + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, Color(0.55, 0.85, 1.0, 0.12))
		draw_arc(base, r, a0, a0 + rng, 48, edge, 1.0)
	for p in DanmakuEventData.rotate_positions(rp): ## 分割点=副本角度偏差
		var a2 := p + off
		draw_line(base, base + Vector2(cos(a2), sin(a2)) * r, Color(1, 1, 1, 0.25), 1.0)

## MultiMesh 粒子弹幕绘制（arena_painters "bulletmm" 回调；与战场同款：
## 每材质1个draw call，增量停靠；HS 上色由本层材质完成）
func draw_bullet_mm(onto: CanvasItem) -> void:
	var by_tex: Dictionary = {}
	for b in bullets:
		var bl: Bullet = b
		if bl.hidden_now:
			continue
		if not by_tex.has(bl.tex):
			by_tex[bl.tex] = []
		by_tex[bl.tex].append({
			"pos": bl.pos,
			"rot": bl.draw_rotation(),
			"scale": bl.ev.danmaku_size_muti,
			"col": Color(bl.modulate_color().r, bl.modulate_color().g, bl.modulate_color().b, bl.current_alpha_01()),
		})
	## 【m164 A7 v2.2】合并快照回放弹幕（同款 HS 着色器 MultiMesh 零多余 draw call）
	for sb in snap_bullets:
		var sd: Dictionary = sb
		if sd.has("laser"):
			continue
		var stex: Texture2D = sd.get("tex", null)
		if stex == null:
			continue
		if not by_tex.has(stex):
			by_tex[stex] = []
		by_tex[stex].append(sd)
	## 清理本帧不再有实例的旧纹理槽（避免残留残影）
	for old_tex in _mm_last_cnt.keys():
		if not by_tex.has(old_tex) and int(_mm_last_cnt[old_tex]) > 0:
			var omm := _get_mm(old_tex)
			for oi in int(_mm_last_cnt[old_tex]):
				if oi < omm.instance_count:
					omm.set_instance_transform_2d(oi, Transform2D(0, Vector2(-9999, -9999)))
			_mm_last_cnt[old_tex] = 0
	for tex in by_tex:
		var list: Array = by_tex[tex]
		var mm := _get_mm(tex)
		var cnt := list.size()
		if cnt > mm.instance_count:
			mm.instance_count = cnt
		for i in cnt:
			var it: Dictionary = list[i]
			var sc: float = float(it["scale"])
			var xf := Transform2D(float(it["rot"]), it["pos"] as Vector2)
			xf = xf.scaled_local(Vector2(sc, sc))
			mm.set_instance_transform_2d(i, xf)
			mm.set_instance_color(i, it["col"] as Color)
		if cnt < int(_mm_last_cnt.get(tex, 0)):
			for i in range(cnt, int(_mm_last_cnt[tex])):
				mm.set_instance_transform_2d(i, Transform2D(0, Vector2(-9999, -9999)))
		_mm_last_cnt[tex] = cnt
		onto.draw_multimesh(mm, tex)

	## 【方案一 20261030d】预览轨道层已删——预览弹即编辑对象保持原色


var _mm_cache2: Dictionary = {}
func _get_mm(tex: Texture2D) -> MultiMesh:
	if _mm_cache2.has(tex):
		return _mm_cache2[tex]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.instance_count = 0
	mm.mesh = _quad_mesh(tex)
	_mm_cache2[tex] = mm
	return mm

func _quad_mesh(tex: Texture2D) -> Mesh:
	var sz: Vector2 = tex.get_size() if tex != null else Vector2(16, 16)
	var h := sz * 0.5
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([
		Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
