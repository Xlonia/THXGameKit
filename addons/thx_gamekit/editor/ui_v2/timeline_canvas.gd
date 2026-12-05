extends Control
## =============================================================
## timeline_canvas —— v2 剪辑工作区·总剪辑时间轴（m136，解答案 §4.2 板02）
## 章节链横排（每章一块）×泳道（角色/附属弹幕片段/音乐/背景/触发器）；
## 时间刻度事件帧=10（px_per_frame 缩放）；片段块语义色；**标签旗楔形**
## （触发器=竖杆+45°三角旗+底横杠，紫系）；播放头=红竖线+倒三角可拖。
## 数据=章节编辑副本 rows（danmaku_editor._ch_rows 同源）；解析为可视化
## 近似（精确编辑在章节页——本画布=编排总览+选中联动）。
## 无 class_name（编辑器 load 自定位挂接）。
## =============================================================
const C_CANVAS := Color("141419")
const C_BORDER := Color("33333d")
const C_TEXT_DIM := Color("9a9aa5")
const C_ACCENT := Color("b50321")      ## 播放头红
const C_TRIG := Color("c887ff")        ## 触发器紫（楔形旗）
const C_ACCENT2 := Color("eeb30b")     ## 音乐金/关键帧菱形
## 片段语义色（解答案§1）：角色=青底/弹幕=红底/音乐=金底/背景=青蓝底
const C_CHAR_BG := Color("1e2c3d")
const C_DM_BG := Color("3d1420")
const C_MUS_BG := Color("33291a")
const C_BG_BG := Color("1e2c3d")

signal chapter_picked(idx: int)
signal playhead_moved(frame: int)
signal clip_moved(chapter_idx: int, clip_name: String, old_tick: int, new_tick: int) ## 【m146 片段拖动=刚需：锚定起止时间】
signal clip_selected(chapter_idx: int, clip_name: String, tick: int) ## 【m147 点选】
signal clip_copied(chapter_idx: int, clip_name: String, tick: int) ## 【m147 Ctrl 拖=复制】
signal clip_dropped(ri: int, clip_name: String, tick_rel: int) ## 【m151 #6 素材片段拖入落轨】
signal music_dur_written(ri: int, dur: int) ## 【m152 音乐结尾拖动=改播放时长】
signal moves_moved(ri: int, mv_name: String, old_tick: int, new_tick: int) ## 【m154 #10 关键帧拖动】
var _drop_hover := Vector2.ZERO ## 【m157 拖放落点实时预览（作者"可视化冲突"正解）】
var _drop_active := false
var _drop_ri := -1
signal chapter_added() ## 【m147 ＋轨道=新建章节】
signal thx_dropped(path: String) ## 【m168 作者令】.thx 子文件拖入=并入工作集（只要能用就能拖）
signal chara_dropped(ri: int, chara_name: String, tick: int) ## 【m169 作者纠正】角色拖入=chars 出场条目（角色进剪辑→再搭载片段）

var rows: Array = [] ## 章节编辑副本（同源 _ch_rows）
var px_per_frame := 0.35
var playhead_frame := 0
var anchor_frame := 0 ## 【m154 A2】锚点=播放起点（楔形旗——标签旗同语言）
var head_visible := true ## 暂停=播放头移除（锚点不动）
var playing := false ## 【m155 A2】播放中镜像（编辑器同步——拖锚点不碰播放头用）
var sel_row := -1
var _lane_h := 26.0
var _head_drag := false
var _mus_drag := -1 ## 【m152】音乐结尾拖柄（章节 ri）
var _kf_drag := -1 ## 【m154 #10】运动关键帧菱形拖动（章节 ri；-1=无）
var _kf_drag_name := ""
var _kf_drag_old := -1
var _kf_drag_tick := -1
var _mus_hover := -1
var _clip_drag_off := 0.0
var snap_step := 1 ## 🧲吸附（10=对齐事件帧）
var _clip_drag_ctrl := false
var _clip_sel_ri := -1
var _clip_sel_name := ""
var _clip_sel_tick := -1
var clip_lengths := {} ## 片段名→ticks（编辑器注入——块宽与拖动锚定用）
var _clip_rects: Array = [] ## 每帧重建 [{ri,name,tick,rect}]
var _clip_drag := -1
var _clip_drag_name := ""
var _row_offsets: Array = [] ## [{x0, x1, dur}]（每章横段——点击命中用）

func set_rows(r: Array) -> void:
	rows = r
	_relayout()
	queue_redraw()

func set_zoom(ppf: float) -> void:
	px_per_frame = clampf(ppf, 0.08, 2.0)
	_relayout()
	queue_redraw()

func set_anchor_frame(f: int) -> void: ## 【m154 A2】Control.set_anchor(Side,...) 基类撞名——弃用
	anchor_frame = maxi(f, 0)
	queue_redraw()

func set_playhead(f: int) -> void:
	playhead_frame = maxi(f, 0)
	queue_redraw()

## —— 章节时长估计（moves 最大 tick/片段长/触发器 chaptertime/缺省 600）——
func _est_dur(row: Dictionary) -> int:
	var dur := 600
	var mv: String = str(row.get("moves", ""))
	for seg in mv.split(";", false):
		var at := seg.find("@")
		var co := seg.find(":", at + 1)
		if at >= 0 and co > at:
			var t := seg.substr(at + 1, co - at - 1).to_int()
			dur = maxi(dur, t + 120)
	var ec: String = str(row.get("entrance_clips", ""))
	for seg in ec.split(";", false):
		var at2 := seg.find("@")
		if at2 >= 0:
			dur = maxi(dur, seg.substr(at2 + 1).to_int() + 60)
	var lt: String = str(row.get("local_triggers", "")) + ";" + str(row.get("globe_triggers", ""))
	var re := RegEx.new()
	re.compile("\\d{2,}") ## 两位以上数字≈帧位（chaptertime 值）
	for seg in lt.split(";", false):
		for m in re.search_all(seg):
			dur = maxi(dur, m.get_string().to_int() + 60)
	return dur

func _relayout() -> void:
	_row_offsets.clear()
	_clip_rects.clear()
	var x := 26.0 ## 【m162④ 作者令】起点留空——0 帧刻度文字不再与章块重叠
	for row in rows:
		var dur := _est_dur(row)
		var w := dur * px_per_frame
		_row_offsets.append({"x0": x, "x1": x + w, "dur": dur})
		x += w + 8.0

func _total_w() -> float:
	if _row_offsets.is_empty():
		return 800.0
	var last: Dictionary = _row_offsets[_row_offsets.size() - 1]
	return last["x1"] + 40.0

## —— 泳道 y 布局（顶=刻度带）——
func _lane_y(i: int) -> float:
	return 20.0 + i * (_lane_h + 4.0)
const LANES := ["角色", "片段", "音乐", "背景", "触发器"] ## 【m152 纠偏恢复】m148 误删——作者原意 #8=恶性输入框堆叠而非音乐轨数据

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_CANVAS)
	if rows.is_empty():
		draw_string(ThemeDB.fallback_font, Vector2(12, 30), "（无章节——在关卡工作区新建章节后回到此时间轴）", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_TEXT_DIM)
		return
	var w := _total_w()
	## 泳道底+标签
	for i in LANES.size():
		var ly := _lane_y(i)
		draw_rect(Rect2(0, ly, w, _lane_h), Color(1, 1, 1, 0.02))
		draw_string(ThemeDB.fallback_font, Vector2(4, ly + _lane_h - 7), LANES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_TEXT_DIM)
	## 时间刻度（事件帧=10 → 主刻度每 100 帧）
	var total_frames := int(w / px_per_frame)
	var f := 0
	while f * px_per_frame < w:
		var x := f * px_per_frame
		draw_line(Vector2(x, 14), Vector2(x, _lane_y(LANES.size())), C_BORDER, 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(x + 2, 11), str(f), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, C_TEXT_DIM)
		f += 100
	## 章块
	for ri in rows.size():
		if ri >= _row_offsets.size():
			continue ## 【m163 防越界】rows/offsets 同步窗口期（外部直改 _ch_rows 未 set_rows）
		var ro: Dictionary = _row_offsets[ri]
		var x0: float = ro["x0"]
		var x1: float = ro["x1"]
		var row: Dictionary = rows[ri]
		var selc := C_ACCENT if ri == sel_row else C_BORDER
		draw_rect(Rect2(x0, 16, x1 - x0, _lane_y(LANES.size()) - 16), Color(1, 1, 1, 0.03), false, 1.0)
		draw_line(Vector2(x1, 14), Vector2(x1, _lane_y(LANES.size())), selc, 2.0)
		draw_string(ThemeDB.fallback_font, Vector2(x0 + 4, 26), str(row.get("name", row.get("id", "?"))), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_ACCENT if ri == sel_row else C_TEXT_DIM)
		## 角色轨条目（名:进:出）
		var ly0 := _lane_y(0)
		for seg in str(row.get("chars", "")).split(";", false):
			var parts := seg.split(":")
			if parts.size() >= 3:
				var fin := parts[1].to_int()
				var fout := parts[2].to_int() if parts.size() > 2 else fin + 300
				var bx0 := x0 + fin * px_per_frame
				var bw := maxf((fout - fin) * px_per_frame, 14.0)
				draw_rect(Rect2(bx0, ly0 + 3, bw, _lane_h - 6), C_CHAR_BG)
				draw_rect(Rect2(bx0, ly0 + 3, bw, _lane_h - 6), C_BORDER, false, 1.0)
				draw_string(ThemeDB.fallback_font, Vector2(bx0 + 3, ly0 + _lane_h - 8), parts[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("e8e8e8"))
		## 【m154 #10】运动关键帧菱形（moves——名匹配 chars 条目；独立遍历防作用域越界）
		for segk in str(row.get("chars", "")).split(";", false):
			var pk := segk.split(":")
			if pk.is_empty():
				continue
			for mv in _moves_of(str(row.get("moves", "")), str(pk[0])):
				var mx: float = x0 + mv * px_per_frame
				var my := ly0 + _lane_h / 2.0
				var hot: bool = (_kf_drag >= 0 and _kf_drag_name == str(pk[0]) and rows.find(row) == _kf_drag)
				var mtx := (x0 + _kf_drag_tick * px_per_frame) if (hot and _kf_drag_tick >= 0) else mx
				draw_colored_polygon(PackedVector2Array([
					Vector2(mtx, my - 6), Vector2(mtx + 6, my), Vector2(mtx, my + 6), Vector2(mtx - 6, my)]),
					Color("eeb30b") if hot else Color("eeb30b", 0.75))
		## 附属弹幕片段子条（entrance_clips——块宽=片段长；拖动=锚定起始 tick）
		var ly1 := _lane_y(1)
		for seg in str(row.get("entrance_clips", "")).split(";", false):
			var at := seg.find("@")
			var nm := seg.substr(0, at) if at >= 0 else seg
			var tk := seg.substr(at + 1).to_int() if at >= 0 else 0
			var blen: float = float(clip_lengths.get(nm, 16)) * px_per_frame
			var bx := x0 + tk * px_per_frame
			var crect := Rect2(bx, ly1 + 5, maxf(blen, 18.0), _lane_h - 10)
			_clip_rects.append({"ri": ri, "name": nm, "tick": tk, "rect": crect})
			var ccol := C_ACCENT if (_clip_drag == ri and _clip_drag_name == nm) else C_DM_BG
			draw_rect(crect, ccol)
			draw_rect(crect, C_BORDER, false, 1.0)
			draw_string(ThemeDB.fallback_font, Vector2(bx + 2, ly1 + _lane_h - 8), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("e8b0b8"))
		## 音乐轨（金条+♪名+AB 竖线）——【m152 纠偏恢复】结尾拖柄=改播放时长
		var ly2 := _lane_y(2)
		var mtrack := str(row.get("music_track", ""))
		if mtrack != "":
			var mdur_s := str(row.get("music_dur", ""))
			var mdur := -1
			if mdur_s != "" and mdur_s.is_valid_int():
				mdur = mdur_s.to_int()
			var mus_w := (x1 - x0) if mdur < 0 else maxf(mdur * px_per_frame, 12.0)
			var mrect := Rect2(x0, ly2 + 3, mus_w, _lane_h - 6)
			draw_rect(mrect, C_MUS_BG)
			draw_string(ThemeDB.fallback_font, Vector2(x0 + 3, ly2 + _lane_h - 8), "♪ " + mtrack, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, C_ACCENT2)
			var loop := str(row.get("music_loop", row.get("music_start", "")))
			for p in loop.split(","):
				var pv := p.to_float()
				if pv > 0:
					var lx := x0 + pv * px_per_frame
					draw_line(Vector2(lx, ly2 + 2), Vector2(lx, ly2 + _lane_h - 2), C_ACCENT2, 1.5)
			## 结尾拖柄（作者 1201：拖动结尾=调整播放时长）——hover/拖动中金色竖条
			var hend := Vector2(mrect.position.x + mrect.size.x, ly2 + _lane_h / 2.0)
			draw_line(hend + Vector2(-1, -6), hend + Vector2(-1, 6),
				C_ACCENT2 if (_mus_drag == ri or _mus_hover == ri) else Color(C_ACCENT2, 0.55), 2.0)
		## 背景轨（ogv/png 章内整条）
		var ly3 := _lane_y(3)
		var bg := str(row.get("background", ""))
		if bg != "":
			draw_rect(Rect2(x0, ly3 + 3, x1 - x0, _lane_h - 6), C_BG_BG)
			draw_string(ThemeDB.fallback_font, Vector2(x0 + 3, ly3 + _lane_h - 8), "▣ " + bg, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("9dc8e8"))
		## 触发器楔形图章（竖杆+45°三角旗+底横杠——紫系）
		var ly4 := _lane_y(4)
		var re := RegEx.new()
		re.compile("\\d{2,}")
		var tcount := 0
		for src in [str(row.get("local_triggers", "")), str(row.get("globe_triggers", ""))]:
			for seg in src.split(";", false):
				var nums := re.search_all(seg)
				var tk := nums[0].get_string().to_int() if nums.size() > 0 else tcount * 120
				var tx := x0 + tk * px_per_frame
				_draw_pennant(Vector2(tx, ly4 + _lane_h - 4))
				tcount += 1
	## 锚点（楔形旗——播放起点·A2 作者模型）
	var ax := anchor_frame * px_per_frame
	draw_line(Vector2(ax, 2), Vector2(ax, size.y), Color(C_ACCENT2, 0.4), 1.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(ax, 2), Vector2(ax + 16, 8), Vector2(ax, 14)]), C_ACCENT2)
	## 播放头（红竖线+倒三角——当前时刻；暂停=移除·A2）
	if head_visible:
		var hx := playhead_frame * px_per_frame
		draw_line(Vector2(hx, 4), Vector2(hx, size.y), C_ACCENT, 1.5)
		draw_colored_polygon(PackedVector2Array([Vector2(hx - 6, 4), Vector2(hx + 6, 4), Vector2(hx, 14)]), C_ACCENT)
		draw_string(ThemeDB.fallback_font, Vector2(hx + 8, 24), str(playhead_frame), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_ACCENT)

## 标签旗楔形图章（竖杆 10px+45°三角旗 7px+底横杠）
func _draw_pennant(p: Vector2) -> void:
	draw_line(Vector2(p.x, p.y), Vector2(p.x, p.y - _lane_h + 6), C_TRIG, 1.4)
	draw_line(Vector2(p.x, p.y), Vector2(p.x + 8, p.y), C_TRIG, 1.2)
	draw_colored_polygon(PackedVector2Array([Vector2(p.x, p.y - _lane_h + 6), Vector2(p.x + 7, p.y - _lane_h + 9), Vector2(p.x, p.y - _lane_h + 12)]), C_TRIG)

func _gui_input(event: InputEvent) -> void:
	## 【m162⑤】Ctrl+滚轮=缩放｜无 Ctrl 滚轮=播放头 ±10 帧滚读
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var wb0 := event as InputEventMouseButton
		if wb0.pressed:
			if Input.is_key_pressed(KEY_CTRL):
				set_zoom(px_per_frame * (1.15 if wb0.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15))
			else:
				set_playhead(maxi(playhead_frame + (-10 if wb0.button_index == MOUSE_BUTTON_WHEEL_UP else 10), 0))
				playhead_moved.emit(playhead_frame)
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			## 片段块命中（刚需：拖动=锚定起始 tick）
			for cr in _clip_rects:
				if (cr["rect"] as Rect2).has_point(mb.position):
					_clip_drag = cr["ri"]
					_clip_drag_name = str(cr["name"])
					_clip_drag_off = mb.position.x - (cr["rect"] as Rect2).position.x
					_clip_drag_ctrl = mb.ctrl_pressed
					return
			## 【m154 A2】播放坞（顶部带）点击=锚点+播放头齐动（作者："点击时间轴的播放坞时，
			## 同时移动锚点和播放头"）
			if mb.position.y <= 14.0 and absf(mb.position.x - playhead_frame * px_per_frame) <= 8.0:
				var nf3 := maxi(int(mb.position.x / px_per_frame), 0)
				set_anchor_frame(nf3)
				set_playhead(nf3)
				playhead_moved.emit(playhead_frame)
			## 【m154 #10】运动关键帧菱形命中（拖动改 tick）
			var kf := _hit_kf(mb.position)
			if not kf.is_empty():
				_kf_drag = int(kf["ri"])
				_kf_drag_name = str(kf["name"])
				_kf_drag_old = int(kf["tick"])
				_kf_drag_tick = _kf_drag_old
				return
			## 【m152】音乐结尾拖柄命中（右缘 ±7px 且在音乐轨 lane 内）
			var mh := _hit_mus_end(mb.position)
			if mh >= 0:
				_mus_drag = mh
				return
			## 【m155 A2 修正】播放头不受鼠标控制（纯播放推进指示器）——锚点继承
			## 原播放头全部鼠标交互（全高竖带拖拽=动锚点）
			elif absf(mb.position.x - anchor_frame * px_per_frame) <= 10.0:
				_head_drag = true ## 语义复用：拖拽中=动锚点
			else:
				## 章块命中→选中联动
				for ri in _row_offsets.size():
					var ro: Dictionary = _row_offsets[ri]
					if mb.position.x >= ro["x0"] and mb.position.x <= ro["x1"]:
						sel_row = ri
						chapter_picked.emit(ri)
						queue_redraw()
						break
		else:
			if _clip_drag >= 0:
				## 【m162⑥】实时写回已随 motion 发出——release 只处理 Ctrl 复制/点选
				var did := false
				for cr in _clip_rects:
					if cr["ri"] == _clip_drag and cr["name"] == _clip_drag_name:
						var tick_rel2 := int(round(((cr["rect"] as Rect2).position.x - _row_offsets[_clip_drag]["x0"]) / px_per_frame))
						if absf(float(tick_rel2) - float(cr["tick"])) < 0.51:
							_clip_sel_ri = _clip_drag
							_clip_sel_name = _clip_drag_name
							_clip_sel_tick = int(cr["tick"])
							clip_selected.emit(_clip_drag, _clip_drag_name, int(cr["tick"]))
							did = true
						break
				if _clip_drag_ctrl and not did:
					var x0c: float = _row_offsets[_clip_drag]["x0"] if _clip_drag < _row_offsets.size() else 0.0
					clip_copied.emit(_clip_drag, _clip_drag_name, maxi(int(round(((0.0) * 0 + (_clip_rects[0]["rect"] as Rect2).position.x - x0c) / px_per_frame)), 0)) if not _clip_rects.is_empty() else null
			_clip_drag = -1
			_clip_drag_name = ""
			_head_drag = false
			if _kf_drag >= 0:
				var nf_tick := maxi(_kf_drag_tick, 0)
				if nf_tick != _kf_drag_old:
					moves_moved.emit(_kf_drag, _kf_drag_name, _kf_drag_old, nf_tick)
				_kf_drag = -1
				_kf_drag_name = ""
			if _mus_drag >= 0:
				var row_m: Dictionary = rows[_mus_drag]
				var ro_m: Dictionary = _row_offsets[_mus_drag] if _mus_drag < _row_offsets.size() else {"x0": 0.0}
				var dur_m := maxi(int(round((mb.position.x - float(ro_m["x0"])) / px_per_frame)), 1)
				music_dur_written.emit(_mus_drag, dur_m)
				_mus_drag = -1
	elif event is InputEventMouseMotion and _clip_drag >= 0:
		## 【m162⑥ 作者令】拖动实时渲染+实时修改播放时间（不再松开才落定）
		## +5 像素网格吸附（作者令）
		var mm6 := event as InputEventMouseMotion
		var snapped_x: float = round((mm6.position.x - float(_clip_drag_off)) / 5.0) * 5.0
		var old_tick := -1
		for cr in _clip_rects:
			if cr["ri"] == _clip_drag and cr["name"] == _clip_drag_name:
				var r: Rect2 = cr["rect"]
				r.position.x = snapped_x
				cr["rect"] = r
				old_tick = int(cr["tick"])
				break
		var x0r: float = _row_offsets[_clip_drag]["x0"] if _clip_drag < _row_offsets.size() else 0.0
		var nt := maxi(int(round((snapped_x - x0r) / px_per_frame)), 0)
		if nt != old_tick:
			clip_moved.emit(_clip_drag, _clip_drag_name, old_tick, nt) ## 实时写回（编辑器 set_rows 同帧重算）
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT \
			and (event as InputEventMouseButton).pressed:
		## 【m155 A2 修正】右键=锚点空降（播放头不受鼠标控制）
		var rbm := event as InputEventMouseButton
		set_anchor_frame(maxi(int(rbm.position.x / px_per_frame), 0))
		if not playing:
			set_playhead(anchor_frame)
			playhead_moved.emit(playhead_frame)
	elif event is InputEventMouseMotion and _kf_drag >= 0:
		var mmk := event as InputEventMouseMotion
		var rok: Dictionary = _row_offsets[_kf_drag] if _kf_drag < _row_offsets.size() else {"x0": 0.0}
		_kf_drag_tick = maxi(int(round((mmk.position.x - float(rok["x0"])) / px_per_frame)), 0)
		queue_redraw()
	elif event is InputEventMouseMotion and _mus_drag >= 0:
		var mm2 := event as InputEventMouseMotion
		var row_h: Dictionary = rows[_mus_drag]
		var ro_h: Dictionary = _row_offsets[_mus_drag] if _mus_drag < _row_offsets.size() else {"x0": 0.0}
		row_h["music_dur"] = str(maxi(int(round((mm2.position.x - float(ro_h["x0"])) / px_per_frame)), 1))
		queue_redraw()
	elif event is InputEventMouseMotion and _head_drag:
		var nf := int((event as InputEventMouseMotion).position.x / px_per_frame)
		if nf != playhead_frame:
			set_playhead(nf)
			playhead_moved.emit(playhead_frame)

func _moves_of(cell: String, chara_name: String) -> Array:
	## 【m154 #10】本章节 moves 中属于指定角色的关键帧 tick 列表
	var out: Array = []
	for seg in cell.split(";", false):
		var s2 := seg.strip_edges()
		var ai := s2.find("@")
		var ci := s2.find(":")
		if ai < 0 or ci < 0 or ci < ai:
			continue
		if s2.substr(0, ai).strip_edges() != chara_name:
			continue
		out.append(int(s2.substr(ai + 1, ci - ai - 1).strip_edges()))
	return out

func _hit_kf(p: Vector2) -> Dictionary:
	## 菱形命中（±7px）——返回 {ri, name, tick} 或空
	for ri in rows.size():
		var row: Dictionary = rows[ri]
		if ri >= _row_offsets.size():
			continue
		var ro: Dictionary = _row_offsets[ri]
		var ly0 := _lane_y(0)
		if p.y < ly0 - 8 or p.y > ly0 + _lane_h + 8:
			continue
		for seg in str(row.get("chars", "")).split(";", false):
			var parts2 := seg.split(":")
			if parts2.is_empty():
				continue
			var cn := str(parts2[0])
			for mv in _moves_of(str(row.get("moves", "")), cn):
				var mx: float = float(ro["x0"]) + mv * px_per_frame
				var my := ly0 + _lane_h / 2.0
				if absf(p.x - mx) <= 7.0 and absf(p.y - my) <= 9.0:
					return {"ri": ri, "name": cn, "tick": mv}
	return {}

func _hit_mus_end(p: Vector2) -> int:
	## 音乐条右缘 ±7px 命中（返回章节 ri；无音乐轨=-1）
	for i in rows.size():
		var row: Dictionary = rows[i]
		if str(row.get("music_track", "")) == "" or i >= _row_offsets.size():
			continue
		var ro: Dictionary = _row_offsets[i]
		var mdur_s := str(row.get("music_dur", ""))
		var mus_w: float = (float(ro["x1"]) - float(ro["x0"])) if not (mdur_s != "" and mdur_s.is_valid_int()) else maxf(mdur_s.to_int() * px_per_frame, 12.0)
		var ex := float(ro["x0"]) + mus_w
		var ly := _lane_y(2)
		if absf(p.x - ex) <= 7.0 and p.y >= ly and p.y <= ly + _lane_h:
			return i
	return -1

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _drop_active:
		_drop_active = false
		queue_redraw() ## 【m157】拖出清除落点预览

func _can_drop_data(pos: Vector2, data: Variant) -> bool:
	## 【m151 #6】素材库片段素材落点（章节横带内）——【m157】记录悬停=落点实时预览
	## 【m168 作者令】.thx 子文件（📥）也可拖入=并入工作集（全时间轴可落）
	if data is Dictionary and str((data as Dictionary).get("kind", "")) == "thx":
		_drop_hover = pos
		_drop_active = true
		_drop_ri = -1
		queue_redraw()
		return true
	## 【m169 作者纠正】角色素材拖入=该章 chars 出场条目（角色本身作为剪辑内容进入剪辑）
	if data is Dictionary and str((data as Dictionary).get("kind", "")) == "chara":
		for ro9 in _row_offsets:
			if pos.x >= float(ro9["x0"]) and pos.x <= float(ro9["x1"]):
				return true
		return false
	if not (data is Dictionary) or str((data as Dictionary).get("kind", "")) != "clip":
		_drop_active = false
		queue_redraw()
		return false
	_drop_hover = pos
	_drop_active = true
	_drop_ri = -1
	for ri in _row_offsets.size():
		var ro0: Dictionary = _row_offsets[ri]
		if pos.x >= float(ro0["x0"]) and pos.x <= float(ro0["x1"]):
			_drop_ri = ri
	queue_redraw()
	for ro in _row_offsets:
		if pos.x >= float(ro["x0"]) and pos.x <= float(ro["x1"]):
			return true
	return false

func _drop_data(pos: Vector2, data: Variant) -> void:
	_drop_active = false
	queue_redraw() ## 【m157】落定清除落点预览
	## 【m168】.thx 子文件拖入=并入工作集（并入=全局动作，不落轨）
	if data is Dictionary and str((data as Dictionary).get("kind", "")) == "thx":
		thx_dropped.emit(str((data as Dictionary).get("path", "")))
		return
	## 【m169 作者纠正】角色拖入=出场条目（默认出场=落点 tick、不离场、出场位=场地中心）
	if data is Dictionary and str((data as Dictionary).get("kind", "")) == "chara":
		for ri9 in _row_offsets.size():
			var ro9: Dictionary = _row_offsets[ri9]
			if pos.x >= float(ro9["x0"]) and pos.x <= float(ro9["x1"]):
				var t9 := int(round((pos.x - float(ro9["x0"])) / px_per_frame))
				chara_dropped.emit(ri9, str((data as Dictionary).get("name", "")), maxi(t9, 0))
				return
		return
	for ri in _row_offsets.size():
		var ro: Dictionary = _row_offsets[ri]
		if pos.x >= float(ro["x0"]) and pos.x <= float(ro["x1"]):
			var tick_rel := int(round((pos.x - float(ro["x0"])) / px_per_frame))
			clip_dropped.emit(ri, str((data as Dictionary).get("name", "")), maxi(tick_rel, 0))
			return
	clip_dropped.emit(-1, str((data as Dictionary).get("name", "")), 0)
