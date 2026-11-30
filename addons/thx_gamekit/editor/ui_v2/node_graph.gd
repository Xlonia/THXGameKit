extends Control
## =============================================================
## node_graph —— v2 逻辑工作区·节点图（m144，解答案 §4.5 板05）
## 用途=可视化编程层面简便配置流程（**非剧情设计**——作者批复原句）。
## 视觉（作者理想示例+追批）：
##   节点=紫系圆角面板+标题行+**参数槽（空缺安放参数元件）**：
##     input 形参→节点内嵌输入框位；conn 形参→左侧端口小圆环（向左拉曲线）；
##   分支/代码块（if/for）→**顶部开口**；连接=左右端口小圆环拉出贝塞尔曲线。
##   节点尺寸参照：触发器信号 263×44 / 流程 263×86 / 嵌套框外 14 内 9。
## 交互：拖节点/端口拉线连接（松开命中左端口=建立）/点选（检查器联动）。
## 数据：nodes[{id,type,title,top_open,pos,params[{name,kind,value,from}]}]；
## serialize()/deserialize()=JSON（每章流程文件持久化由编辑器层管）。
## 无 class_name（编辑器 load 自定位挂接）。
## =============================================================
const C_PANEL := Color("22222a")
const C_CANVAS := Color("141419")
const C_BORDER := Color("33333d")
const C_TRIG := Color("c887ff")
const C_INFO := Color("3bc5ff")
const C_ACCENT := Color("b50321")
const C_ACCENT2 := Color("eeb30b")
const C_TEXT := Color("e8e8e8")
const C_TEXT_DIM := Color("9a9aa5")

signal selection_changed(node: Dictionary)

var nodes: Array = [] ## [{id,type,title,top_open,pos:Vector2,params:[{name,kind,value,from}]}]
var sel_id := ""
var _drag_node := "" ## 拖动中的节点 id
var _drag_off := Vector2.ZERO
var _link_from := "" ## 拉线中的源节点 id（右端口）
var _link_pos := Vector2.ZERO

const TYPE_COLOR := {
	"trig": Color("c887ff"), "prop": Color("3bc5ff"),
	"tsel": Color("3bff40"), "flow": Color("eeb30b"),
}
const TYPE_TITLE := {
	"trig": "触发器的信号", "prop": "命题嵌套",
	"tsel": "目标选择器", "flow": "流程",
}

func _node_w(n: Dictionary) -> float:
	return 226.0 if n["type"] == "tsel" else 263.0

func _node_h(n: Dictionary) -> float:
	var ps: Array = n.get("params", [])
	return 30.0 + ps.size() * 20.0 + (14.0 if n.get("top_open", false) else 0.0)

func _port_out(n: Dictionary) -> Vector2:
	return Vector2(n["pos"].x + _node_w(n), n["pos"].y + 22.0)

func _port_in(n: Dictionary, pi: int) -> Vector2:
	return Vector2(n["pos"].x, n["pos"].y + 22.0 + pi * 20.0)

func add_node(type: String, pos: Vector2) -> String:
	var id := "%s_%d" % [type, Time.get_ticks_msec() % 100000]
	var title: String = TYPE_TITLE.get(type, type)
	var params: Array = []
	match type:
		"trig":
			params = [{"name": "信号", "kind": "value", "value": "starter"}]
		"prop":
			params = [{"name": "命题", "kind": "value", "value": "chaptertime>=60"}]
		"tsel":
			params = [{"name": "选择器", "kind": "value", "value": "closest()"}]
		"flow":
			params = [{"name": "ops", "kind": "conn", "value": "", "from": ""}]
	var n := {"id": id, "type": type, "title": title, "top_open": type == "flow",
		"pos": pos, "params": params}
	nodes.append(n)
	sel_id = id
	queue_redraw()
	selection_changed.emit(get_node_by_id(id))
	return id

func get_node_by_id(id: String) -> Dictionary:
	for n in nodes:
		if n["id"] == id:
			return n
	return {}

func delete_selected() -> void:
	if sel_id == "":
		return
	for n in nodes:
		for p in n["params"]:
			if p.get("from", "") == sel_id:
				p["from"] = ""
	nodes = nodes.filter(func(x): return x["id"] != sel_id)
	sel_id = ""
	queue_redraw()

## —— 序列化（编辑器层落盘 flow JSON）——
func serialize() -> String:
	var clean := []
	for n in nodes:
		var c := {"id": n["id"], "type": n["type"], "title": n["title"],
			"top_open": n.get("top_open", false),
			"pos": [n["pos"].x, n["pos"].y], "params": []}
		for p in n["params"]:
			c["params"].append({"name": p["name"], "kind": p["kind"],
				"value": p.get("value", ""), "from": p.get("from", "")})
		clean.append(c)
	return JSON.stringify({"format": "thx_flow_v1", "nodes": clean}, "  ")

func deserialize(txt: String) -> bool:
	var d: Variant = JSON.parse_string(txt)
	if not (d is Dictionary) or not d.has("nodes"):
		return false
	nodes.clear()
	sel_id = ""
	for nd in d["nodes"]:
		var n := {"id": str(nd["id"]), "type": str(nd["type"]), "title": str(nd["title"]),
			"top_open": bool(nd.get("top_open", false)),
			"pos": Vector2(nd["pos"][0], nd["pos"][1]), "params": []}
		for p in nd.get("params", []):
			n["params"].append({"name": str(p["name"]), "kind": str(p["kind"]),
				"value": str(p.get("value", "")), "from": str(p.get("from", ""))})
		nodes.append(n)
	queue_redraw()
	return true

## —— 绘制 ——
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_CANVAS)
	var grid := Color(1, 1, 1, 0.03)
	var gx := 0.0
	while gx < size.x:
		draw_line(Vector2(gx, 0), Vector2(gx, size.y), grid, 1.0)
		gx += 32.0
	var gy := 0.0
	while gy < size.y:
		draw_line(Vector2(0, gy), Vector2(size.x, gy), grid, 1.0)
		gy += 32.0
	## 连线（先画=节点压线）
	for n in nodes:
		for pi in n["params"].size():
			var p: Dictionary = n["params"][pi]
			if p["kind"] == "conn" and str(p.get("from", "")) != "":
				var src := get_node_by_id(str(p["from"]))
				if src.is_empty():
					continue
				_draw_link(_port_out(src), _port_in(n, pi))
	if _link_from != "":
		var src2 := get_node_by_id(_link_from)
		if not src2.is_empty():
			_draw_link(_port_out(src2), _link_pos, true)
	## 节点
	for n in nodes:
		_draw_node(n)

func _draw_link(a: Vector2, b: Vector2, preview := false) -> void:
	var col := C_INFO if not preview else Color(C_INFO, 0.5)
	var midx := (a.x + b.x) / 2.0
	draw_polyline(PackedVector2Array([
		a, Vector2(midx, a.y), Vector2(midx, b.y), b]), col, 1.6, true)
	draw_circle(b, 4.0, col)

func _draw_node(n: Dictionary) -> void:
	var pos: Vector2 = n["pos"]
	var w := _node_w(n)
	var h := _node_h(n)
	var rect := Rect2(pos, Vector2(w, h))
	var sel: bool = n["id"] == sel_id
	var body := StyleBoxFlat.new()
	body.bg_color = C_PANEL
	body.border_color = C_ACCENT if sel else TYPE_COLOR.get(n["type"], C_BORDER)
	body.set_border_width_all(2 if sel else 1)
	body.set_corner_radius_all(6)
	draw_style_box(body, rect)
	## 顶部开口（分支/代码块——作者批复）
	if n.get("top_open", false):
		draw_rect(Rect2(pos.x + w / 2.0 - 30.0, pos.y - 1.0, 60.0, 3.0), C_CANVAS)
		draw_line(Vector2(pos.x + w / 2.0 - 30.0, pos.y + 1.0), Vector2(pos.x + w / 2.0 - 30.0, pos.y - 1.0), C_BORDER, 1.0)
		draw_line(Vector2(pos.x + w / 2.0 + 30.0, pos.y + 1.0), Vector2(pos.x + w / 2.0 + 30.0, pos.y - 1.0), C_BORDER, 1.0)
	## 标题行
	draw_string(ThemeDB.fallback_font, pos + Vector2(10, 18), str(n["title"]),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TYPE_COLOR.get(n["type"], C_TEXT))
	## 右端口（输出小圆环）
	var po := _port_out(n)
	draw_arc(po, 5.0, 0, TAU, 16, C_INFO, 1.6, true)
	draw_circle(po, 2.0, C_INFO)
	## 参数槽（空缺安放参数元件——input=内嵌框位；conn=左端口圆环）
	var ps: Array = n.get("params", [])
	for pi in ps.size():
		var p: Dictionary = ps[pi]
		var py := pos.y + 30.0 + pi * 20.0
		var inner := Rect2(pos.x + 12.0, py, w - 24.0, 16.0)
		var ib := StyleBoxFlat.new()
		ib.bg_color = Color(0, 0, 0, 0.35)
		ib.border_color = C_BORDER
		ib.set_border_width_all(1)
		ib.set_corner_radius_all(3)
		draw_style_box(ib, inner) ## 空缺（参数元件安放位）
		if p["kind"] == "conn":
			var pin := _port_in(n, pi)
			draw_arc(pin, 5.0, 0, TAU, 16, C_TRIG, 1.6, true)
			var src: String = str(p.get("from", ""))
			var txt := "%s ← %s" % [p["name"], src]
			draw_string(ThemeDB.fallback_font, inner.position + Vector2(4, 12), txt,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_TRIG if src != "" else C_TEXT_DIM)
		else:
			draw_string(ThemeDB.fallback_font, inner.position + Vector2(4, 12),
				"%s = %s" % [p["name"], str(p.get("value", ""))],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_TEXT)

## —— 交互 ——
func _hit_node(p: Vector2) -> Dictionary:
	for i in nodes.size():
		var n: Dictionary = nodes[nodes.size() - 1 - i] ## 顶层优先
		if Rect2(n["pos"], Vector2(_node_w(n), _node_h(n))).has_point(p):
			return n
	return {}

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			var hitn := _hit_node(mb.position)
			if hitn.is_empty():
				sel_id = ""
				queue_redraw()
				selection_changed.emit({})
				return
			sel_id = str(hitn["id"])
			_drag_node = sel_id
			_drag_off = mb.position - hitn["pos"]
			## 右端口按下=开始拉线
			if mb.position.distance_to(_port_out(hitn)) <= 8.0:
				_link_from = sel_id
				_link_pos = mb.position
				_drag_node = ""
			queue_redraw()
			selection_changed.emit(get_node_by_id(sel_id))
		else:
			if _link_from != "":
				## 松开：命中某节点左端口范围=连接
				for n in nodes:
					if n["id"] == _link_from:
						continue
					for pi in n["params"].size():
						var p: Dictionary = n["params"][pi]
						if p["kind"] == "conn" and mb.position.distance_to(_port_in(n, pi)) <= 10.0:
							p["from"] = _link_from
				_link_from = ""
			_drag_node = ""
			queue_redraw()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _link_from != "":
			_link_pos = mm.position
			queue_redraw()
		elif _drag_node != "":
			var n := get_node_by_id(_drag_node)
			if not n.is_empty():
				n["pos"] = mm.position - _drag_off
				queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _drag_node != "":
		_drag_node = ""
		queue_redraw()
