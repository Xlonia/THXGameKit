extends Control
## =============================================================
## field_canvas —— v2 场地工作区·规则范围画布（m146，解答案 §4.6/H1）
## 场地 400×400 逻辑坐标；规则=框线（tag 着色）+选中强调+特许内框（虚线）
## +smooth 渐变高亮（填充强度=smooth 值）+mutual/require 关系连线。
## 交互：点选规则；拖框体=整体平移；拖角柄=改边界（写回 box 字段）。
## 数据=场地页编辑副本 _fr_rows 同源；box 字段="x0,y0,x1,y1"（缺省段=条带）。
## 无 class_name（编辑器 load 自定位挂接）。
## =============================================================
const C_CANVAS := Color("141419")
const C_BORDER := Color("33333d")
const C_TEXT_DIM := Color("9a9aa5")
const C_ACCENT := Color("b50321")

signal rule_picked(idx: int)
signal box_written(idx: int, box: String) ## 拖拽写回（编辑器更新 _fr_rows）

var rows: Array = [] ## 规则编辑副本（同源 _fr_rows）
var sel_idx := -1
var px := 1.0 ## 场地→画布比例（自适应）
var _origin := Vector2.ZERO
var _drag_rule := -1
var _drag_corner := -1 ## -1 无 / 0-3=四角 / 4=框体平移
var _drag_from := Vector2.ZERO
var _drag_box0 := ""

func _ready() -> void:
	## 【m149 #2】min size 保底——无规则也必然显示空白画布（400×400 场地框+网格）
	custom_minimum_size = Vector2(430, 430)
	clip_contents = true

func set_rows(r: Array) -> void:
	rows = r
	if sel_idx >= rows.size():
		sel_idx = -1
	queue_redraw()

func select(idx: int) -> void:
	sel_idx = idx
	queue_redraw()

## —— box 字符串解析（缺省段=条带：x 空=0..400）——
func _box_rect(row: Dictionary) -> Rect2:
	var parts := str(row.get("box", "")).split(",")
	var v := [0.0, 0.0, 400.0, 400.0]
	for i in 4:
		if i < parts.size() and parts[i].strip_edges() != "":
			v[i] = parts[i].strip_edges().to_float()
	return Rect2(v[0], v[1], maxf(v[2] - v[0], 4.0), maxf(v[3] - v[1], 4.0))

func _tag_color(tag: String) -> Color:
	return Color.from_hsv(fmod(hash(tag) / 930.1, 1.0), 0.55, 0.85)

func _to_c(p: Vector2) -> Vector2:
	return _origin + p * px

func _to_field(p: Vector2) -> Vector2:
	return (p - _origin) / px

func _relayout() -> void:
	var s := minf(size.x, size.y) - 24.0
	px = s / 400.0
	_origin = (size - Vector2(s, s)) / 2.0

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_CANVAS)
	_relayout()
	## 场地边框+网格
	draw_rect(Rect2(_origin, Vector2(400, 400) * px), C_BORDER, false, 1.0)
	var g := 0.0
	while g <= 400.0:
		draw_line(_to_c(Vector2(g, 0)), _to_c(Vector2(g, 400)), Color(1, 1, 1, 0.04), 1.0)
		draw_line(_to_c(Vector2(0, g)), _to_c(Vector2(400, g)), Color(1, 1, 1, 0.04), 1.0)
		g += 50.0
	## 规则
	for i in rows.size():
		var r: Dictionary = rows[i]
		var rect := _box_rect(r)
		var col := C_ACCENT if i == sel_idx else _tag_color(str(r.get("tag", "")))
		var tl := _to_c(rect.position)
		var br := _to_c(rect.end)
		var crect := Rect2(tl, br - tl)
		## smooth 渐变高亮（填充强度∝smooth；无 smooth=纯框线）
		var sm := str(r.get("smooth", ""))
		if sm != "" and sm.is_valid_float() and sm.to_float() > 0.0:
			var a := clampf(sm.to_float() / 100.0, 0.05, 0.4)
			draw_rect(crect, Color(col.r, col.g, col.b, a))
		draw_rect(crect, col, false, 1.5 if i == sel_idx else 1.0)
		## 特许内框（虚线）
		var st := str(r.get("sattle", ""))
		if st != "":
			var sp := st.split(",")
			if sp.size() == 4:
				var srect := Rect2(Vector2(sp[0].to_float(), sp[1].to_float()),
					Vector2(sp[2].to_float() - sp[0].to_float(), sp[3].to_float() - sp[1].to_float()))
				var s0 := _to_c(srect.position)
				var s1 := _to_c(srect.end)
				for k in 6:
					var x := s0.x + (s1.x - s0.x) * k / 6.0
					draw_line(Vector2(x, s0.y), Vector2(x, s0.y + (s1.y - s0.y) * 0.4), Color(1, 1, 1, 0.25), 1.0)
		## 选中=角柄
		if i == sel_idx:
			for cn in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
				var hp := _to_c(rect.position + rect.size * cn)
				draw_rect(Rect2(hp - Vector2(4, 4), Vector2(8, 8)), col)
		draw_string(ThemeDB.fallback_font, tl + Vector2(3, 12), "%s %s" % [str(r.get("id", "")), str(r.get("tag", ""))],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col.lightened(0.3))
	## 关系连线（mutual=双线/require=点线——按 id 找规则中心）
	for i in rows.size():
		var r2: Dictionary = rows[i]
		var c0 := _to_c(_box_rect(r2).get_center())
		for kind in ["mutual", "require"]:
			for oid in str(r2.get(kind, "")).split(";", false):
				for j in rows.size():
					if j != i and str(rows[j].get("id", "")) == oid.strip_edges():
						var c1 := _to_c(_box_rect(rows[j]).get_center())
						if kind == "mutual":
							draw_line(c0, c1, Color(1, 0.5, 0.3, 0.7), 1.2)
							draw_line(c0 + Vector2(0, 3), c1 + Vector2(0, 3), Color(1, 0.5, 0.3, 0.7), 1.2)
						else:
							var steps := 8
							for k in steps:
								if k % 2 == 0:
									var a := c0.lerp(c1, k / float(steps))
									var b2 := c0.lerp(c1, (k + 1) / float(steps))
									draw_line(a, b2, Color(0.5, 1, 0.5, 0.7), 1.2)
	## 操作提示
	draw_string(ThemeDB.fallback_font, Vector2(6, size.y - 6),
		"点选规则｜拖框体=平移｜拖角柄=改边界（写回 box）——保存走规则表单页", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_TEXT_DIM)

func _hit_rule(p: Vector2) -> int:
	for i in rows.size():
		if _box_rect(rows[i]).has_point(_to_field(p)):
			return i
	return -1

func _hit_corner(p: Vector2) -> int:
	if sel_idx < 0 or sel_idx >= rows.size():
		return -1
	var rect := _box_rect(rows[sel_idx])
	for cn in 4:
		var cc := Vector2([rect.position.x, rect.end.x][cn % 2], [rect.position.y, rect.end.y][cn / 2])
		if _to_c(cc).distance_to(p) <= 8.0:
			return cn
	return -1

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			var cn := _hit_corner(mb.position)
			if cn >= 0:
				_drag_rule = sel_idx
				_drag_corner = cn
				_drag_from = mb.position
				_drag_box0 = str(rows[sel_idx].get("box", ""))
				return
			var hi := _hit_rule(mb.position)
			if hi >= 0:
				select(hi)
				rule_picked.emit(hi)
				_drag_rule = hi
				_drag_corner = 4
				_drag_from = mb.position
				_drag_box0 = str(rows[hi].get("box", ""))
			else:
				select(-1)
		else:
			_drag_rule = -1
			_drag_corner = -1
	elif event is InputEventMouseMotion and _drag_rule >= 0:
		var mm := event as InputEventMouseMotion ## 【m149 修】mb 为 if 分支局部——此处不可见（解析炸=画布从未建成）
		var row: Dictionary = rows[_drag_rule]
		## 【m160 作者令】Ctrl=复原为拖动开始前数值（_drag_box0 快照）
		if Input.is_key_pressed(KEY_CTRL):
			row["box"] = _drag_box0
			box_written.emit(_drag_rule, _drag_box0)
			queue_redraw()
			return
		var parts := _drag_box0.split(",")
		while parts.size() < 4:
			parts.append("")
		var damp2 := 0.2 if Input.is_key_pressed(KEY_SHIFT) else 1.0 ## 【m160】Shift=微调 1/5
		var dfield := (_to_field(mm.position) - _to_field(_drag_from)) * damp2
		if _drag_corner == 4:
			for axis in [0, 1]:
				if parts[axis * 2].strip_edges() != "":
					parts[axis * 2] = str(int(parts[axis * 2].to_float() + (dfield.x if axis == 0 else dfield.y)))
				if parts[axis * 2 + 1].strip_edges() != "":
					parts[axis * 2 + 1] = str(int(parts[axis * 2 + 1].to_float() + (dfield.x if axis == 0 else dfield.y)))
		else:
			var cx: int = [0, 2, 0, 2][_drag_corner]
			var cy: int = [0, 0, 2, 2][_drag_corner]
			parts[cx] = str(int(parts[cx].to_float() + dfield.x)) if parts[cx].strip_edges() != "" else parts[cx]
			parts[cy] = str(int(parts[cy].to_float() + dfield.y)) if parts[cy].strip_edges() != "" else parts[cy]
		var newbox := ",".join(parts)
		row["box"] = newbox
		box_written.emit(_drag_rule, newbox)
		queue_redraw()
