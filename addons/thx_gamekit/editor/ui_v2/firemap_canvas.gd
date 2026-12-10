extends Control
## =============================================================
## firemap_canvas —— v2 角色工作区·火力点配置图（m131，解答案 §4.1 板01）
## 画布：角色剪影（CharaTex 精灵首帧/无图占位圆）+结界圈（青虚线）+
## 判定点（白圈）+火力点（主机金/僚机青+标签）；拖拽火力点=写回排布
## （main_y / sub_x / sub_y 纯数值列——poi 表达式列不参与拖拽）。
## 无 class_name（编辑器 load 自定位挂接）。
## =============================================================
const C_INFO := Color("3bc5ff")
const C_ACCENT2 := Color("eeb30b")
const C_TEXT_DIM := Color("9a9aa5")

const DRAG_COLS := {"main": "main_y", "sub_l": "sub_x", "sub_r": "sub_x"}
var chara_name := "" ## 当前角色键名
var row: Dictionary = {} ## CharaDB 行副本（拖拽中改，松手落盘）
var _drag := "" ## "" / "main" / "sub_l" / "sub_r"
var _drag_off := Vector2.ZERO
var _drag_snap := {} ## 【m160】拖动开始前数值快照（Ctrl=复原为草稿值）
var zoom := 1.0 ## 【m172 作者令】滚轮缩放画布（不做整 UI 缩放——0.5~3.0）
## —— 【m175】运动预览帧（motion_panel 桥接——▶ 按运动轨在主画布播剪影）——
var motion_pos := Vector2.INF ## INF=无预览帧（不画运动剪影）
var motion_alpha := 1.0
var motion_playing := false
var on_saved: Callable = Callable() ## 落盘后回调（检查器刷新用）

func set_chara(nm: String) -> void:
	chara_name = nm
	row = CharaDB.get_by_name(nm).duplicate()
	queue_redraw()

func _f(v) -> float:
	return float(String(row.get(v, "0")).strip_edges()) if String(row.get(v, "0")).strip_edges().is_valid_float() else 0.0

## —— 逻辑 400×400 → 控件适配（zoom=滚轮画布缩放）——
func _sc() -> float:
	return minf(size.x, size.y) / 400.0 * zoom

func _pt() -> Vector2:
	return size / 2.0

func _main_pos() -> Vector2:
	return _pt() + Vector2(0, -_f("main_y") * _sc())

func _sub_pos(side: int) -> Vector2:
	var sx := _f("sub_x") * _sc()
	var sy := _f("sub_y") * _sc()
	return _pt() + Vector2(sx * side, -sy)

func _draw() -> void:
	var sc := _sc()
	## 网格背景（画布深底+逻辑 400 边框+【m175 作者令】预览区网格 5×5）
	draw_rect(Rect2(Vector2.ZERO, size), Color("141419"))
	var o := (size - Vector2(400, 400) * sc) / 2.0
	draw_rect(Rect2(o, Vector2(400, 400) * sc), C_INFO if motion_playing else Color(0, 0, 0, 0), false, 1.0)
	for gi in 5:
		var gcoord := float(gi) / 4.0
		var gx := o.x + 400.0 * sc * gcoord
		var gy := o.y + 400.0 * sc * gcoord
		draw_line(Vector2(gx, o.y), Vector2(gx, o.y + 400.0 * sc), Color(C_INFO, 0.18), 1.0)
		draw_line(Vector2(o.x, gy), Vector2(o.x + 400.0 * sc, gy), Color(C_INFO, 0.18), 1.0)
	## 【m176 作者令 46 条】假设自机参照（运动预览态——项目设置 assumed_player）
	var ap_nm2: String = str(THXKit.scenario_cfg.get("assumed_player", "")).strip_edges()
	if ap_nm2 != "" and not fp_mode:
		var app := o + Vector2(60, 200) * sc
		draw_circle(app, 5.0 * sc, Color(0.25, 0.55, 0.3, 0.75))
		draw_arc(app, 8.0 * sc, 0.0, TAU, 24, Color(0.4, 0.85, 0.5, 0.85), 1.4)
		draw_string(ThemeDB.fallback_font, app + Vector2(10, -8), "自机:" + ap_nm2, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.8, 1.0, 0.85, 0.9))
	## 【m175/m186】运动预览剪影（默认态常显——拖动剪影=摆继承起点）
	if not fp_mode and motion_pos != Vector2.INF:
		var mp2 := o + motion_pos * sc
		var ct2: Dictionary = CharaTex.get_chara(chara_name, String(row.get("NameZH", "")))
		if not ct2.is_empty() and ct2.get("tex") != null:
			var tex2: Texture2D = ct2["tex"]
			var fh2: float = ct2["fh"]
			var h2: float = minf(60.0, fh2 * sc)
			var w2: float = h2 * float(ct2["fw"]) / maxf(fh2, 1.0)
			draw_texture_rect_region(tex2, Rect2(mp2 - Vector2(w2, h2) / 2.0, Vector2(w2, h2)), CharaTex.frame_region(ct2, 0),
				Color(1, 1, 1, motion_alpha))
		else:
			draw_circle(mp2, 10.0 * sc, Color(0.55, 0.75, 0.9, motion_alpha))
		draw_circle(mp2, 2.5 * sc, Color("eeb30b"))
	## 【m186 作者令·反转】火力点模特（结界圈/判定点/角色贴图/火力点）=仅"火力点预览"勾选态
	## （默认=运动预览——剪影不与模特重叠）
	if not fp_mode:
		return
	## 结界圈（青虚线椭圆——示意半径随 Defend）
	var br := 40.0 + _f("Defend") * 6.0
	for i in 24:
		var a0 := TAU * i / 24.0
		if i % 2 == 0:
			draw_arc(_pt(), br * sc, a0, a0 + TAU / 24.0, 6, C_INFO, 1.2, true)
	## 判定点（白圈）
	draw_arc(_pt(), 5.0 * sc, 0, TAU, 24, Color.WHITE, 1.5, true)
	## 角色剪影（精灵首帧/占位圆）
	var ct: Dictionary = CharaTex.get_chara(chara_name, String(row.get("NameZH", "")))
	if not ct.is_empty() and ct.get("tex") != null:
		var tex: Texture2D = ct["tex"]
		var fw: float = ct["fw"]
		var fh: float = ct["fh"]
		var h: float = minf(120.0, fh * sc * 1.0)
		var w: float = h * fw / maxf(fh, 1.0)
		draw_texture_rect_region(tex, Rect2(_pt() - Vector2(w, h) / 2.0, Vector2(w, h)), CharaTex.frame_region(ct, 0))
	else:
		draw_circle(_pt(), 16.0 * sc, Color(0.55, 0.55, 0.62, 0.5))
	## 火力点（主机金/僚机青+标签）
	draw_circle(_main_pos(), 5.0, C_ACCENT2)
	draw_string(ThemeDB.fallback_font, _main_pos() + Vector2(8, -6), "主机（main_y=%s）" % String(row.get("main_y", "0")), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_ACCENT2)
	draw_circle(_sub_pos(-1), 4.0, C_INFO)
	draw_circle(_sub_pos(1), 4.0, C_INFO)
	draw_string(ThemeDB.fallback_font, _sub_pos(-1) + Vector2(-90, 14), "僚机 sub_x=%s sub_y=%s" % [String(row.get("sub_x", "0")), String(row.get("sub_y", "0"))], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_INFO)
	if _drag != "":
		draw_circle(_pt(), 2.0, Color.WHITE)

func _hit(p: Vector2) -> String:
	if p.distance_to(_main_pos()) <= 12.0:
		return "main"
	if p.distance_to(_sub_pos(-1)) <= 12.0:
		return "sub_l"
	if p.distance_to(_sub_pos(1)) <= 12.0:
		return "sub_r"
	return ""

func _gui_input(event: InputEvent) -> void:
	## 【m172 作者令】滚轮=画布缩放（0.5~3.0——不缩放整 UI）
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
		zoom = clampf(zoom * (1.12 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12), 0.5, 3.0)
		queue_redraw()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed and not fp_mode:
			## 【m186】运动预览态=拖动剪影摆位（on_silhouette_drag→motion_panel 重积分）
			if on_silhouette_drag.is_valid():
				on_silhouette_drag.call((mb.position - (size - Vector2(400, 400) * _sc()) / 2.0) / _sc())
			return
		if mb.pressed:
			_drag = _hit(mb.position)
			if _drag != "":
				_drag_off = mb.position - _main_pos() if _drag == "main" else mb.position - _sub_pos(-1 if _drag == "sub_l" else 1)
				## 【m160】快照（Ctrl 复原基准）
				_drag_snap = {"main_y": str(row.get("main_y", "")), "sub_x": str(row.get("sub_x", "")), "sub_y": str(row.get("sub_y", ""))}
		elif _drag != "":
			_save_row()
			_drag = ""
			queue_redraw()
	elif event is InputEventMouseMotion and _drag != "":
		var mm := event as InputEventMouseMotion
		## 【m160 作者令】Shift=微调（位移 1/5）｜Ctrl=复原为拖动开始前数值
		if Input.is_key_pressed(KEY_CTRL):
			row["main_y"] = str(_drag_snap.get("main_y", row["main_y"]))
			row["sub_x"] = str(_drag_snap.get("sub_x", row["sub_x"]))
			row["sub_y"] = str(_drag_snap.get("sub_y", row["sub_y"]))
			queue_redraw()
			return
		var damp := 0.2 if Input.is_key_pressed(KEY_SHIFT) else 1.0
		var local := (mm.position - _drag_off - _pt()) / _sc()
		if _drag == "main":
			var ny := -local.y
			var base := float(_drag_snap.get("main_y", "0"))
			row["main_y"] = str(int(round(base + (ny - base) * damp)))
		else:
			var bx := float(_drag_snap.get("sub_x", "0"))
			var by := float(_drag_snap.get("sub_y", "0"))
			row["sub_x"] = str(int(round(bx + (absf(local.x) - bx) * damp)))
			row["sub_y"] = str(int(round(by + (-local.y - by) * damp)))
		queue_redraw()

## 【m186 作者令·反转】火力点预览模式（false=默认运动预览——剪影态；true=模特+火力点编辑视图）
var fp_mode := false
var on_silhouette_drag: Callable = Callable() ## 剪影拖动（firemap→motion_panel._pv_drag_to）

func set_fp_mode(on: bool) -> void:
	fp_mode = on
	queue_redraw()

## 【m175】运动预览帧桥（motion_panel 每帧回调——pos=逻辑 400 坐标）
func set_motion_frame(pos: Vector2, alpha: float, playing: bool) -> void:
	motion_pos = pos
	motion_alpha = alpha
	if motion_playing != playing:
		motion_playing = playing
	queue_redraw()

func _save_row() -> void:
	if chara_name == "":
		return
	if CharaDB.save_row(chara_name, row):
		if on_saved.is_valid():
			on_saved.call()

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _drag != "":
		_save_row()
		_drag = ""
		queue_redraw()
