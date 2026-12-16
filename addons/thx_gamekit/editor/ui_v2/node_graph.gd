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
## 【流程 F1·作者批复 20261214（批复 8）】"penpot 草稿和实现案都有说的……现在直接
## 在这上面改就是了"——原地改造为**一张图=一个脚本**（不多开界面）：
##   · 操作节点（func）补「接续」连接槽——触发器→操作→操作 画得成链（流程形·圆）
##   · 触发器节点（trig）读预设表：首槽「预设」双击=选框；其后=该预设的形参槽
##   · 值槽也可作落线端（"需外部提供→向左拉曲线"：命题嵌套→条件、目标选择器→选择器形参）
##   · 节点语义/编译=内核 FlowGraph（本文件只管绘制与交互）；任何改动发 graph_changed
## =============================================================
## 【流程 F3 20261217·代码块（if/for）】作者批复"有分支或代码块（if/for）→顶部开口"
##   外观对照 Penpot「新UI构思 v2 批复版」页·板 v2·05（流程节点=红系：底 #2e1218·标题
##   #ff6b81；顶部开口=顶边正中 24×8 的口，底 #3a1420——m205 实测读数）。
##   blk 节点=顶部开口的容器：标题行+「接续」槽+头部位（条件/遍历）+嵌套框内的区域
##   （则/否则/循环体；块宽随嵌套递增；边距为实现取值；几何全在内核 FlowGraph）。
##   安放：把节点拖到块的**顶部开口**或区域=收进块体（block_drop_target→block_insert→
##   block_layout 自动排进嵌套框）；块内拖动=换序/换区域（祖先块=合法落点）；拖出所有
##   块外=移出（链不断）；拖动块本身=整块平移（成员随动）。
##   区口（区域标题行左端小圆环）可拉线到某节点的「接续」槽=它成为该区域成员链的首节点；
##   块右侧出口=块后接续。命中：普通节点优先、块最内层优先。
##   绘制：块（外→内）→连线→普通节点；块内成员链走回形线（出右口→下行到节点间
##   的间隙→横穿→沿左侧通道下行→进左口）。删除=拼链（下游接上游；块体成员留在画布上）。
## =============================================================
const C_PANEL := Color("22222a")
const C_BLOCK_BG := Color("2e1218") ## 代码块底色（Penpot 板05 流程节点：红系底）
const C_BLOCK_TITLE := Color("ff6b81") ## 代码块标题色（板05「流程○○○○」标题）
const C_OPEN_BG := Color("3a1420")  ## 顶部开口（板05：24×8 的口，底 #3a1420）
const C_REGION_BORDER := Color("5a2430") ## 块区域（嵌套框）边线（红系暗线——实现取值）
const C_CANVAS := Color("141419")
const C_BORDER := Color("33333d")
const C_TRIG := Color("c887ff")
const C_INFO := Color("3bc5ff")
const C_ACCENT := Color("b50321")
const C_ACCENT2 := Color("eeb30b")
const C_TEXT := Color("e8e8e8")
const C_TEXT_DIM := Color("9a9aa5")
const C_BAD := Color("ff4d4d")
const CHAN_R := 11.5 ## 块内成员右侧回线通道（成员右缘→块框 23px 的中线）
const CHAN_L := 4.5  ## 块内左侧进线通道（区域框左缘内 4.5px）

signal selection_changed(node: Dictionary)
signal graph_changed  ## 【流程 F1】结构/参数改动（连接/断开/换预设/改值/增删节点）——编辑器层重编译+检查
## 【流程 F2·作者 20261216】触发器「预设」槽双击=请编辑器层弹节点菜单窗口（带介绍）；
## 无接手方（独立使用）时回退到本文件自带的扁平选框。
signal preset_pick_requested(node_id: String)

var nodes: Array = [] ## [{id,type,title,top_open,pos:Vector2,params:[{name,kind,value,from}]}]
var sel_id := ""
var error_ids: Dictionary = {} ## 【流程 F1】编译结构错涉及的节点 id（红框）
var warn_ids: Dictionary = {}  ## 提醒涉及的节点 id（琥珀框）
var _id_seq := 0
var _drag_node := "" ## 拖动中的节点 id
var _drag_off := Vector2.ZERO
var _drag_moved := false        ## 【流程 F3】本次按下后是否真的拖动过（未动=点选，不当作落放）
var _drag_from_blk: Dictionary = {} ## 【流程 F3】按下时节点的块归属（membership；空=不在块里）
var _drop_target: Dictionary = {}   ## 【流程 F3】拖动中悬停的落点 {"blk","port","index"}（高亮）
var _drop_at := Vector2.ZERO         ## 最近一次鼠标位置（落定时的落点判定用）
var _link_from := "" ## 拉线中的源节点 id（右端口）
var _link_port := "" ## 【流程 F3】从块的区口拉线时的出口名（body/else；右端口=""）
var _link_pos := Vector2.ZERO
var _rewire := {} ## 【m150】抓线重连：{"to_id","pi","old_from","port"}（目标端固定拖源端）
var _rewire_pos := Vector2.ZERO
var _cut_active := false ## 【m150】右键切断手势进行中
var _cut_moved := false
var _cut_from := Vector2.ZERO
var _cut_last := Vector2.ZERO
var _param_edit: Dictionary = {} ## 【m165 A12 v2】节点内形参输入框 {"le", "id", "pi"}（空=未开）
var _preset_menu: PopupMenu = null ## 【流程 F1】触发器节点「预设」选框
var _preset_target := "" ## 选框目标节点 id

const TYPE_COLOR := {
	"trig": Color("c887ff"), "prop": Color("3bc5ff"),
	"tsel": Color("3bff40"), "flow": Color("eeb30b"),
	"func": Color("f05565"),
	"blk": Color("f05565"), ## 【流程 F3】代码块=流程容器（作者理想示例"流程"=红）
}
## —— 端口形状（作者 1130 规范）：流程=圆/命题=三角/数字=方/列表=日/
## 字典=田/字符=C/字符串=W/泛型=X；不匹配不能连；X 连接后被目标形状
## 覆盖但保持红色 ——
const SHAPE_ANY := "any"
const PORT_COLORS := {
	"flow": Color("3bc5ff"), "prop": Color("c887ff"), "num": Color("eeb30b"),
	"list": Color("3bff40"), "dict": Color("3bff40"), "char": Color("e8e8e8"),
	"str": Color("e8e8e8"), "any": Color("ff4d4d"),
}

## 【m159 A12 作者批复】函数节点：导入外部函数读取形参自动分配——输入形参=左输入口
## （节点内输入框组件=v2 待）；op 选自流程函数目录（FLOW_OPS）
const TYPE_TITLE := {
	"trig": "触发器的信号", "prop": "命题嵌套",
	"tsel": "目标选择器", "flow": "流程",
}

func _ready() -> void:
	## 【m149 #11 连带】min size 保底——节点图自身有真实尺寸（此前=0 高仅靠
	## 溢出绘制可见，鼠标判定区只有工具条一条高=节点拖拽失效真根因）
	custom_minimum_size = Vector2(380, 280)
	clip_contents = true
	## 【流程 F1】预设选框（PopupMenu——按 章节/关卡/角色/符卡 分组；角色/符卡预设的
	## 运行时适配随后批，照列但标明）
	_preset_menu = PopupMenu.new()
	_preset_menu.add_theme_font_size_override("font_size", 11)
	_preset_menu.id_pressed.connect(_on_preset_picked)
	add_child(_preset_menu)

## 节点宽高：【流程 F3】委托内核 FlowGraph（代码块=按块内成员自适应——嵌套块更宽）
func _node_w(n: Dictionary) -> float:
	return FlowGraph.node_w(n, nodes)

func _node_h(n: Dictionary) -> float:
	return FlowGraph.node_h(n, nodes)

func _node_rect(n: Dictionary) -> Rect2:
	return Rect2(n["pos"], Vector2(_node_w(n), _node_h(n)))

## 端口几何：【流程 F1】出入口对齐各自槽位行——出口=首个槽行中线（有槽节点），
## 入口=第 pi 个槽行中线（此前入口=22+20pi 恒比槽框高 16px，多槽节点的端口会压在
## 上一行框里；单槽时代无人察觉）。接续槽都在 pi=0 → 接续线为水平直线。
func _port_out(n: Dictionary) -> Vector2:
	return Vector2(n["pos"].x + _node_w(n), _port_y(n, 0))

func _port_in(n: Dictionary, pi: int) -> Vector2:
	return Vector2(n["pos"].x, _port_y(n, pi))

func _port_y(n: Dictionary, pi: int) -> float:
	if (n.get("params", []) as Array).is_empty():
		return n["pos"].y + 22.0
	return n["pos"].y + 38.0 + pi * 20.0

## 【流程 F3】块的区口（区域标题行左端小圆环——该区域成员链首的接续来源）
func _port_body_out(n: Dictionary, port: String) -> Vector2:
	if not FlowGraph.block_regions(n).has(port):
		return _port_out(n)
	var r: Rect2 = FlowGraph.block_rects(nodes, n)[port]
	return Vector2(r.position.x + CHAN_L, r.position.y + 10.0)

## 【流程 F3】顶部开口（设计稿板05：顶边正中 24×8 的口）的矩形
func _open_rect(n: Dictionary) -> Rect2:
	var w := _node_w(n)
	return Rect2((n["pos"] as Vector2).x + w / 2.0 - FlowGraph.BLK_OPEN_W / 2.0, (n["pos"] as Vector2).y, FlowGraph.BLK_OPEN_W, FlowGraph.BLK_OPEN_H)

func _new_id(type: String) -> String:
	_id_seq += 1
	return "%s_%d_%d" % [type, Time.get_ticks_msec() % 100000, _id_seq]

## 加节点（缺省槽=FlowGraph.make_node：trig=预设+形参；func=接续+形参；prop/tsel/flow/blk
## 见内核；type=blk 时 kind=if/for）
func add_node(type: String, pos: Vector2, kind := "if") -> String:
	var id := _new_id(type)
	var n := FlowGraph.make_node(type, pos, id, kind)
	nodes.append(n)
	sel_id = id
	queue_redraw()
	selection_changed.emit(get_node_by_id(id))
	graph_changed.emit()
	return id

func get_node_by_id(id: String) -> Dictionary:
	for n in nodes:
		if n["id"] == id:
			return n
	return {}

## —— 【流程 F1】节点语义写口（都经内核 FlowGraph——保持单一语义源）——
func set_node_preset(id: String, preset: String) -> void:
	var n := get_node_by_id(id)
	if n.is_empty() or str(n["type"]) != "trig":
		return
	FlowGraph.set_preset(n, preset)
	queue_redraw()
	selection_changed.emit(n)
	graph_changed.emit()

func set_node_op(id: String, op: String) -> void:
	var n := get_node_by_id(id)
	if n.is_empty() or str(n["type"]) != "func":
		return
	FlowGraph.set_op(n, op)
	queue_redraw()
	selection_changed.emit(n)
	graph_changed.emit()

## 【流程 F3】换代码块类型（如果⇄循环；块体链接保留——if→for 时「否则」链松开留在画布上）
func set_node_block_kind(id: String, kind: String) -> void:
	var n := get_node_by_id(id)
	if n.is_empty() or not FlowGraph.is_block_node(n):
		return
	FlowGraph.set_block_kind(nodes, n, kind)
	FlowGraph.block_layout(nodes, n)
	queue_redraw()
	selection_changed.emit(n)
	graph_changed.emit()

## 接续/外供来源的人读名（槽内文字与检查器共用）：块区口=「如果·则」；其余=来源节点标题
func src_text(n: Dictionary, pi: int) -> String:
	var ps: Array = n.get("params", [])
	if pi >= ps.size():
		return ""
	var p: Dictionary = ps[pi]
	var f := str(p.get("from", ""))
	if f == "":
		return ""
	var src := get_node_by_id(f)
	if src.is_empty():
		return f
	var port := str(p.get("from_port", ""))
	if port != "" and FlowGraph.is_block_node(src):
		return "%s·%s" % [FlowScript.block_zh(FlowGraph.block_kind_of(src)), str(FlowGraph.PORT_ZH.get(port, port))]
	return str(src.get("title", f))

## —— 【m150】连线三操作辅助（切断手势/抓线重连）——
func _link_pts(a: Vector2, b: Vector2) -> PackedVector2Array:
	var midx := (a.x + b.x) / 2.0
	return PackedVector2Array([a, Vector2(midx, a.y), Vector2(midx, b.y), b])

## 连线折点（源=src 的 port 出口〔""=右端口〕→ 目标第 pi 槽）：
##   块区口→成员链首：沿区域框左侧通道下行再横向进入；
##   成员（在块里）且来源不在它右侧：回形走线（出右口→右侧通道下行到两节点之间的
##   间隙→横穿→左侧通道下行→进左口）；其余=既有八字折线。
func _link_geo(src: Dictionary, port: String, dst: Dictionary, pi: int) -> PackedVector2Array:
	var a := _port_body_out(src, port) if port != "" else _port_out(src)
	var b := _port_in(dst, pi)
	if port != "":
		return PackedVector2Array([a, Vector2(a.x, b.y), b])
	if not FlowGraph.membership(nodes, dst).is_empty() and b.x <= a.x:
		var xr := a.x + CHAN_R
		var xl := b.x - (FlowGraph.BLK_PAD_IN - CHAN_L)
		var yg := ((src["pos"] as Vector2).y + _node_h(src) + (dst["pos"] as Vector2).y) / 2.0
		yg = maxf(yg, a.y + 4.0)
		return PackedVector2Array([a, Vector2(xr, a.y), Vector2(xr, yg), Vector2(xl, yg), Vector2(xl, b.y), b])
	return _link_pts(a, b)

func _seg_dist(p: Vector2, s0: Vector2, s1: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, s0, s1))

func _line_at(p: Vector2) -> Dictionary:
	## p ±5px 内的连线（作者令：防点不到）——线=有 from 的槽的来源→本槽折线
	for n in nodes:
		for pi in n["params"].size():
			var prm: Dictionary = n["params"][pi]
			if str(prm.get("from", "")) == "":
				continue
			var src := get_node_by_id(str(prm["from"]))
			if src.is_empty():
				continue
			var pts := _link_geo(src, str(prm.get("from_port", "")), n, pi)
			for si in pts.size() - 1:
				if _seg_dist(p, pts[si], pts[si + 1]) <= 5.0:
					return {"to_id": str(n["id"]), "pi": pi, "old_from": str(prm["from"]), "port": str(prm.get("from_port", ""))}
	return {}

func unlink(to_id: String, pi: int) -> void:
	var n := get_node_by_id(to_id)
	if n.is_empty() or pi >= n["params"].size():
		return
	n["params"][pi]["from"] = ""
	n["params"][pi]["from_port"] = ""
	queue_redraw()
	graph_changed.emit()

func _cut_segment(p0: Vector2, p1: Vector2) -> void:
	## 右键手势：与手势段 [p0,p1] 相交的连线全部切断
	var cut := false
	for n in nodes:
		for pi in n["params"].size():
			var prm: Dictionary = n["params"][pi]
			if str(prm.get("from", "")) == "":
				continue
			var src := get_node_by_id(str(prm["from"]))
			if src.is_empty():
				continue
			var pts := _link_geo(src, str(prm.get("from_port", "")), n, pi)
			for si in pts.size() - 1:
				if Geometry2D.segment_intersects_segment(p0, p1, pts[si], pts[si + 1]) != null:
					prm["from"] = ""
					prm["from_port"] = ""
					cut = true
					break
	if cut:
		graph_changed.emit()
	queue_redraw()

## 形状兼容：同名可连；任一为 any(X) 可连——X 侧连接后改为目标形状并标红
func _shape_ok(a: String, b: String) -> bool:
	return a == b or a == SHAPE_ANY or b == SHAPE_ANY

## 连接：from_id 的出口 → to_id 第 pi 槽。【流程 F3】port=块区口（body/else）时写入
## from_port（仅「接续」槽接自代码块有效）；其余来源=清掉旧标记（块右侧出口=块后接续）
func try_connect(from_id: String, to_id: String, pi: int, port := "") -> bool:
	var src := get_node_by_id(from_id)
	var dst := get_node_by_id(to_id)
	if src.is_empty() or dst.is_empty() or pi >= dst["params"].size() or from_id == to_id:
		return false
	var p: Dictionary = dst["params"][pi]
	## 【m165 A12 v2】value 形参槽也可接外供线（输入框与连线双形态——手改文本即清线）
	if p["kind"] != "conn" and p["kind"] != "value":
		return false
	var fp := ""
	if port != "" and str(p.get("name", "")) == FlowGraph.SLOT_EXEC and FlowGraph.is_block_node(src) and FlowGraph.block_regions(src).has(port):
		fp = port
	var sd: String = str(src.get("out_dtype", "flow"))
	var dd: String = str(p.get("dtype", "flow"))
	if not _shape_ok(sd, dd):
		queue_redraw()
		return false ## 不支持/不搭配的数据类型不能连接
	if dd == SHAPE_ANY and sd != SHAPE_ANY:
		p["dtype"] = sd ## X 被目标形状覆盖
		p["gen_used"] = true ## 但保持红色
	elif sd == SHAPE_ANY and dd != SHAPE_ANY:
		src["out_dtype"] = dd
		src["gen_used"] = true
	if fp != "":
		## 【流程 F3】接自块区口=成为该区域成员链的首节点（原链首接到它后面；它原先在
		## 别处=先抽出——block_insert 内含）；块是自己的后代=拒绝
		if FlowGraph.block_insert(nodes, src, dst, port, 0) < 0:
			queue_redraw()
			return false
	else:
		p["from"] = from_id
		p["from_port"] = ""
	queue_redraw()
	graph_changed.emit()
	return true

## 删除选中节点。【流程 F3】拼链：下游接到它的上游（链不断）；删代码块=块体成员
## 留在画布上（成员之间保持相连）；仍引用它的数据线断开
func delete_selected() -> void:
	if sel_id == "":
		return
	var n := get_node_by_id(sel_id)
	if not n.is_empty() and FlowGraph.is_block_node(n):
		FlowGraph.block_release(nodes, n)
	if not n.is_empty():
		FlowGraph.extract_node(nodes, n)
	for m in nodes:
		for p in m["params"]:
			if str(p.get("from", "")) == sel_id:
				p["from"] = ""
				p["from_port"] = ""
	nodes = nodes.filter(func(x): return x["id"] != sel_id)
	sel_id = ""
	_drag_node = ""
	_drag_from_blk = {}
	_drop_target = {}
	queue_redraw()
	selection_changed.emit({})
	graph_changed.emit()

## —— 序列化（图即文件——FlowScriptStore.nodes_to_plain/from_plain 同一形态）——
func serialize() -> String:
	return JSON.stringify({"format": FlowScriptStore.FORMAT, "nodes": FlowScriptStore.nodes_to_plain(nodes)}, "  ")

func deserialize(txt: String) -> bool:
	var d: Variant = JSON.parse_string(txt)
	if not (d is Dictionary) or not d.has("nodes"):
		return false
	nodes = FlowScriptStore.nodes_from_plain(d["nodes"])
	sel_id = ""
	_drag_node = ""
	_drag_from_blk = {}
	_drop_target = {}
	queue_redraw()
	graph_changed.emit()
	return true

func set_nodes(new_nodes: Array) -> void:
	nodes = new_nodes.duplicate(false)
	sel_id = ""
	_drag_node = ""
	_drag_from_blk = {}
	_drop_target = {}
	queue_redraw()
	graph_changed.emit()

## —— 绘制 ——
## 【流程 F3】内容范围 → 最小尺寸（外层 ScrollContainer 据此出滚动条——链/代码块超出可视区
## 仍可到达；未超出=保持可视区大小，不出无意义的滚动条）
func _update_content_size() -> void:
	var mx := 380.0
	var my := 280.0
	for n in nodes:
		var r := _node_rect(n)
		mx = maxf(mx, r.end.x + 60.0)
		my = maxf(my, r.end.y + 60.0)
	var cs := Vector2(mx, my)
	if not custom_minimum_size.is_equal_approx(cs):
		custom_minimum_size = cs

func _draw() -> void:
	_update_content_size()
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
	## 【流程 F3】节点绘制序：代码块先画（外层块先于内层块——按面积降序）→ 连线在其上
	## （块内成员链的回形线要压在块面板上、又被成员节点压住）→ 普通节点最后
	var blks: Array = []
	for n0 in nodes:
		if FlowGraph.is_block_node(n0):
			blks.append(n0)
	blks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := _node_rect(a)
		var rb := _node_rect(b)
		return ra.size.x * ra.size.y > rb.size.x * rb.size.y)
	for nb in blks:
		_draw_block(nb)
	## 连线——接续线（流程形）与数据线都画
	for n in nodes:
		for pi in n["params"].size():
			var p: Dictionary = n["params"][pi]
			if str(p.get("from", "")) != "":
				var src := get_node_by_id(str(p["from"]))
				if src.is_empty():
					continue
				_draw_poly(_link_geo(src, str(p.get("from_port", "")), n, pi))
	if _link_from != "":
		var src2 := get_node_by_id(_link_from)
		if not src2.is_empty():
			var a0 := _port_body_out(src2, _link_port) if _link_port != "" else _port_out(src2)
			_draw_poly(_link_pts(a0, _link_pos), true)
	if _rewire.size() > 0:
		var tgt := get_node_by_id(str(_rewire["to_id"]))
		if not tgt.is_empty():
			_draw_poly(_link_pts(_rewire_pos, _port_in(tgt, int(_rewire["pi"]))), true) ## 抓线重连预览
	for n2 in nodes:
		if not FlowGraph.is_block_node(n2):
			_draw_node(n2)
	_draw_drop_hint()
	if _cut_active:
		draw_line(_cut_from, _cut_last, C_ACCENT, 1.2) ## 切断手势轨迹

## 端口形状字形（10px——圆/三角/方/日/田/C/W/X）
func _draw_shape(c: Vector2, dtype: String, red := false) -> void:
	var col := Color(1.0, 0.3, 0.3) if red else Color(PORT_COLORS.get(dtype, C_INFO))
	var s := 5.0
	match dtype:
		"flow":
			draw_arc(c, s, 0, TAU, 16, col, 1.6, true)
		"prop":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, s), c + Vector2(-s, s)]), col)
		"num":
			draw_rect(Rect2(c - Vector2(s, s), Vector2(s * 2, s * 2)), col, false, 1.5)
		"list": ## 日字格
			draw_rect(Rect2(c - Vector2(s, s), Vector2(s * 2, s * 2)), col, false, 1.4)
			draw_line(c + Vector2(-s, 0), c + Vector2(s, 0), col, 1.4)
		"dict": ## 田字格
			draw_rect(Rect2(c - Vector2(s, s), Vector2(s * 2, s * 2)), col, false, 1.4)
			draw_line(c + Vector2(-s, 0), c + Vector2(s, 0), col, 1.2)
			draw_line(c + Vector2(0, -s), c + Vector2(0, s), col, 1.2)
		"char": ## C 字
			draw_arc(c, s, -2.2, 2.2, 12, col, 1.6, true)
		"str": ## W 字
			draw_polyline(PackedVector2Array([c + Vector2(-s, -s), c + Vector2(-s / 2, s),
				c, -s * 0.6 * Vector2.ONE * -1 + c - Vector2(0, s * 0.6) - Vector2(0, s * 0.4), c + Vector2(s / 2, s), c + Vector2(s, -s)]), col, 1.5, true)
		_: ## any=X 字
			draw_line(c - Vector2(s, s), c + Vector2(s, s), col, 1.6)
			draw_line(c + Vector2(s, -s), c - Vector2(s, s), col, 1.6)

func _draw_link(a: Vector2, b: Vector2, preview := false) -> void:
	_draw_poly(_link_pts(a, b), preview)

func _draw_poly(pts: PackedVector2Array, preview := false) -> void:
	var col := C_INFO if not preview else Color(C_INFO, 0.5)
	draw_polyline(pts, col, 1.6, true)
	draw_circle(pts[pts.size() - 1], 4.0, col)

## 【流程 F3】顶部开口：设计稿板05=顶边正中 24×8 的「口」（底 #3a1420·红边，压在节点
## 顶边上——作者批复"有分支或代码块（if/for）→顶部开口"）；hot=拖动中的节点正悬在它
## 上方（安放口高亮=琥珀）
func _draw_open(rc: Rect2, hot: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_ACCENT2 if hot else C_OPEN_BG
	sb.border_color = C_ACCENT2 if hot else C_ACCENT
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	draw_style_box(sb, rc.grow(1.0)) ## 外扩 1px=盖住节点自身的顶边线，读成开在边上的口

func _draw_node(n: Dictionary) -> void:
	var pos: Vector2 = n["pos"]
	var w := _node_w(n)
	var h := _node_h(n)
	var rect := Rect2(pos, Vector2(w, h))
	var sel: bool = n["id"] == sel_id
	var body := StyleBoxFlat.new()
	body.bg_color = C_PANEL
	## 边框：选中=红；编译结构错=亮红；提醒=琥珀；常规=类型色
	if sel:
		body.border_color = C_ACCENT
	elif error_ids.has(str(n["id"])):
		body.border_color = C_BAD
	elif warn_ids.has(str(n["id"])):
		body.border_color = C_ACCENT2
	else:
		body.border_color = TYPE_COLOR.get(n["type"], C_BORDER)
	body.set_border_width_all(2 if sel else 1)
	body.set_corner_radius_all(6)
	draw_style_box(body, rect)
	## 顶部开口（旧 flow 块——分支/循环请用代码块）
	if n.get("top_open", false):
		_draw_open(_open_rect(n), false)
	## 标题行（右侧=节点等级小标）
	draw_string(ThemeDB.fallback_font, pos + Vector2(10, 18), str(n["title"]),
		HORIZONTAL_ALIGNMENT_LEFT, w - 70.0, 12, TYPE_COLOR.get(n["type"], C_TEXT))
	var tag := _level_tag(n)
	if tag != "":
		draw_string(ThemeDB.fallback_font, pos + Vector2(w - 62.0, 18), tag,
			HORIZONTAL_ALIGNMENT_RIGHT, 54.0, 10, C_TEXT_DIM)
	## 右端口（输出形状字形——作者 1130 规范）
	var gen := bool(n.get("gen_used", false))
	_draw_shape(_port_out(n), str(n.get("out_dtype", "flow")), gen)
	_draw_slots(n, w)

## 【流程 F3】代码块：面板+顶部开口+标题行+接续/头部位+嵌套框内的区域（则/否则/循环体）
func _draw_block(n: Dictionary) -> void:
	var rs: Dictionary = FlowGraph.block_rects(nodes, n)
	var frame: Rect2 = rs["frame"]
	var pos := frame.position
	var w := frame.size.x
	var nid := str(n["id"])
	var sel: bool = nid == sel_id
	var body := StyleBoxFlat.new()
	body.bg_color = C_BLOCK_BG
	if sel:
		body.border_color = C_ACCENT
	elif error_ids.has(nid):
		body.border_color = C_BAD
	elif warn_ids.has(nid):
		body.border_color = C_ACCENT2
	else:
		body.border_color = TYPE_COLOR.get("blk", C_BORDER)
	body.set_border_width_all(2 if sel else 1)
	body.set_corner_radius_all(6)
	draw_style_box(body, frame)
	var hot_blk := not _drop_target.is_empty() and str((_drop_target["blk"] as Dictionary).get("id", "")) == nid
	_draw_open(_open_rect(n), hot_blk) ## 安放口：拖动中的节点悬在本块上=高亮
	## 标题行（右侧=块内最高操作等级小标）
	draw_string(ThemeDB.fallback_font, pos + Vector2(10, 18), str(n["title"]),
		HORIZONTAL_ALIGNMENT_LEFT, w - 96.0, 12, C_BLOCK_TITLE)
	var tag := _level_tag(n)
	if tag != "":
		draw_string(ThemeDB.fallback_font, pos + Vector2(w - 92.0, 18), tag,
			HORIZONTAL_ALIGNMENT_RIGHT, 84.0, 10, C_TEXT_DIM)
	## 右端口=块后接续
	_draw_shape(_port_out(n), str(n.get("out_dtype", "flow")), bool(n.get("gen_used", false)))
	## 区域（嵌套框）：标题行+区口；空区域=安放提示；悬停落点=琥珀高亮
	for port in FlowGraph.block_regions(n):
		var r: Rect2 = rs[port]
		var inner := Rect2(r.position.x, r.position.y + FlowGraph.BLK_ROW, r.size.x, r.size.y - FlowGraph.BLK_ROW)
		var hot: bool = hot_blk and str(_drop_target.get("port", "")) == str(port)
		var rb := StyleBoxFlat.new()
		rb.bg_color = Color(0, 0, 0, 0.22) ## 区域=块底色上压暗一层
		rb.border_color = C_ACCENT2 if hot else C_REGION_BORDER
		rb.set_border_width_all(2 if hot else 1)
		rb.set_corner_radius_all(4)
		draw_style_box(rb, inner)
		_draw_shape(_port_body_out(n, port), "flow")
		draw_string(ThemeDB.fallback_font, Vector2(r.position.x + 14.0, r.position.y + 14.0),
			"◂ " + FlowGraph.region_title(n, port), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_ACCENT2 if hot else C_TEXT_DIM)
		if FlowGraph.block_members(nodes, nid, port).is_empty():
			draw_string(ThemeDB.fallback_font, Vector2(inner.position.x + 10.0, inner.position.y + 19.0),
				"（空）把操作节点拖到块的顶部开口或这里＝放进块体", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(C_TEXT_DIM, 0.8))
	_draw_slots(n, w)

## 参数槽（空缺安放参数元件——conn=左端口圆环+接续来源；value=形状字形+名称+内嵌框）
func _draw_slots(n: Dictionary, w: float) -> void:
	var pos: Vector2 = n["pos"]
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
		var pin := _port_in(n, pi)
		if p["kind"] == "conn":
			draw_style_box(ib, inner) ## 空缺（参数元件安放位）
			_draw_shape(pin, str(p.get("dtype", "flow")), bool(p.get("gen_used", false)))
			var src: String = src_text(n, pi)
			var txt := "%s ← %s" % [p["name"], src]
			draw_string(ThemeDB.fallback_font, inner.position + Vector2(4, 12), txt,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_TRIG if src != "" else C_TEXT_DIM)
		else:
			draw_style_box(ib, inner)
			_draw_shape(pin, str(p.get("dtype", "str")), bool(p.get("gen_used", false)))
			## 【m165 A12 v2】value 槽=节点内输入框位（双击编辑）——接了外供线时显示线来源
			var src2: String = src_text(n, pi)
			if src2 != "":
				draw_string(ThemeDB.fallback_font, inner.position + Vector2(4, 12),
					"%s ← %s" % [p["name"], src2],
					HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_TRIG)
			else:
				var label := str(p["name"])
				draw_string(ThemeDB.fallback_font, inner.position + Vector2(4, 12), label,
					HORIZONTAL_ALIGNMENT_LEFT, 78.0, 10, C_TEXT_DIM)
				var box := Rect2(inner.position.x + 82.0, py + 1.0, inner.size.x - 92.0, 14.0)
				var vb := StyleBoxFlat.new()
				vb.bg_color = Color(0, 0, 0, 0.5)
				vb.border_color = C_BORDER
				vb.set_border_width_all(1)
				vb.set_corner_radius_all(2)
				draw_style_box(vb, box)
				var is_preset := str(n["type"]) == "trig" and str(p["name"]) == FlowGraph.SLOT_PRESET
				var vt := str(p.get("value", ""))
				if is_preset and vt == "":
					vt = "（留空·不触发）▾"
				draw_string(ThemeDB.fallback_font, box.position + Vector2(4, 11), vt,
					HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 8.0, 10, C_TEXT if vt != "" else C_TEXT_DIM)
				## 输入框提示角标（右侧三点——可编辑暗示；预设=下拉箭头）
				draw_string(ThemeDB.fallback_font, Vector2(inner.end.x - 16.0, inner.end.y - 4.0),
					"▾" if is_preset else "…", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_TEXT_DIM)

## 【流程 F3】拖动落点提示：目标区域琥珀框+插入位横线
func _draw_drop_hint() -> void:
	if _drag_node == "" or _drop_target.is_empty():
		return
	var tblk: Dictionary = _drop_target.get("blk", {})
	var port := str(_drop_target.get("port", ""))
	if tblk.is_empty() or not FlowGraph.block_regions(tblk).has(port):
		return
	var r: Rect2 = FlowGraph.block_rects(nodes, tblk)[port]
	var inner := Rect2(r.position.x + 1.0, r.position.y + FlowGraph.BLK_ROW + 1.0, r.size.x - 2.0, r.size.y - FlowGraph.BLK_ROW - 2.0)
	var chain := FlowGraph.block_members(nodes, str(tblk.get("id", "")), port)
	var idx := int(_drop_target.get("index", 0))
	var iy := inner.position.y + 2.0
	if idx < chain.size():
		iy = ((chain[idx].get("pos", Vector2.ZERO)) as Vector2).y - FlowGraph.BLK_GAP / 2.0
	elif not chain.is_empty():
		var last: Dictionary = chain[chain.size() - 1]
		iy = ((last.get("pos", Vector2.ZERO)) as Vector2).y + _node_h(last) + FlowGraph.BLK_GAP / 2.0
	iy = clampf(iy, inner.position.y, inner.end.y)
	draw_line(Vector2(inner.position.x + 8.0, iy), Vector2(inner.end.x - 8.0, iy), C_ACCENT2, 2.0)
	draw_circle(Vector2(inner.position.x + 8.0, iy), 3.0, C_ACCENT2)

## 节点等级小标（触发器=预设等级；操作=操作等级；代码块=块内最高操作等级；其余空）
func _level_tag(n: Dictionary) -> String:
	var lv := -1
	match str(n["type"]):
		"trig":
			var pr := FlowGraph.preset_of(n)
			lv = PresetTriggers.LV_CHARA if pr.strip_edges() == "" else PresetTriggers.level_of(pr)
		"func":
			lv = OpLevels.level_of(str(n.get("func_op", "")))
		"blk":
			lv = _block_max_level(n)
	if lv < 0 or lv >= PresetTriggers.LEVEL_NAMES.size():
		return ""
	return PresetTriggers.LEVEL_NAMES[lv] + "级"

func _block_max_level(blk: Dictionary) -> int:
	var mx := -1
	for port in FlowGraph.block_regions(blk):
		for m in FlowGraph.block_members(nodes, str(blk["id"]), port):
			var l2 := _block_max_level(m) if FlowGraph.is_block_node(m) else OpLevels.level_of(str(m.get("func_op", "")))
			mx = maxi(mx, l2)
	return mx

## —— 交互 ——
func _hit_node(p: Vector2) -> Dictionary:
	## 普通节点优先（后加的先命中）；代码块=最内层优先（点到块体内=选成员或内层块）
	var best := {}
	var best_area := INF
	for i in nodes.size():
		var n: Dictionary = nodes[nodes.size() - 1 - i]
		if not _node_rect(n).has_point(p):
			continue
		if not FlowGraph.is_block_node(n):
			return n
		var rc := _node_rect(n)
		var a := rc.size.x * rc.size.y
		if a < best_area:
			best_area = a
			best = n
	return best

## 【流程 F3】p ±8px 内的块区口 → {"blk", "port"}
func _hit_body_port(p: Vector2) -> Dictionary:
	for n in nodes:
		if not FlowGraph.is_block_node(n):
			continue
		for port in FlowGraph.block_regions(n):
			if p.distance_to(_port_body_out(n, port)) <= 8.0:
				return {"blk": n, "port": port}
	return {}

## 【m165 A12 v2】节点内形参输入框：双击 value 槽=LineEdit 覆盖槽位，
## 提交（回车/失焦）写回参数值并清除外供线（输入框优先）；Esc=取消。
func _param_slot_rect(n: Dictionary, pi: int) -> Rect2:
	var w := _node_w(n)
	return Rect2(n["pos"].x + 12.0, n["pos"].y + 30.0 + pi * 20.0, w - 24.0, 16.0)

func _open_param_editor(n: Dictionary, pi: int) -> void:
	if pi >= (n["params"] as Array).size():
		return
	var p: Dictionary = n["params"][pi]
	if str(n["type"]) == "trig" and str(p["name"]) == FlowGraph.SLOT_PRESET:
		_open_preset_menu(n)
		return
	_close_param_editor(true)
	var le := LineEdit.new()
	le.text = str(p.get("value", ""))
	var sr := _param_slot_rect(n, pi)
	le.position = sr.position + Vector2(82.0, 1.0)
	le.size = Vector2(sr.size.x - 92.0, 14.0)
	le.add_theme_font_size_override("font_size", 10)
	le.tooltip_text = str(p.get("hint", ""))
	add_child(le)
	_param_edit = {"le": le, "id": str(n["id"]), "pi": pi}
	le.text_submitted.connect(func(_t: String): _commit_param_editor())
	le.focus_exited.connect(func(): _commit_param_editor())
	le.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventKey and (ev as InputEventKey).pressed and (ev as InputEventKey).keycode == KEY_ESCAPE:
			_close_param_editor(false))
	le.grab_focus()
	le.select_all()
	queue_redraw()

## 【流程 F1】触发器节点「预设」选框（节点内选框——板05"输入形参在节点内提供选框"）
var _preset_ids: Array = [] ## 选单项 id → 预设名（"" = 留空）

func _open_preset_menu(n: Dictionary) -> void:
	_preset_target = str(n["id"])
	## 【流程 F2】编辑器层接手=节点菜单窗口（按作用范围分组+介绍——作者 20261216）
	if preset_pick_requested.get_connections().size() > 0:
		preset_pick_requested.emit(_preset_target)
		return
	_preset_menu.clear()
	_preset_ids = [""]
	_preset_menu.add_item("（留空）——留空=false，不触发", 0)
	var groups := [
		["章节（挂章节·本章节）", "chapter", PresetTriggers.LV_CHAPTER],
		["关卡（挂关卡·所有章节）", "chapter", PresetTriggers.LV_LEVEL],
		["角色/符卡（挂角色·符卡——运行时随后批）", "chara", PresetTriggers.LV_CHARA],
	]
	for g in groups:
		_preset_menu.add_separator(str(g[0]))
		for nm0 in PresetTriggers.names():
			var nm := str(nm0)
			if PresetTriggers.host_of(nm) != str(g[1]) or PresetTriggers.level_of(nm) != int(g[2]):
				continue
			_preset_menu.add_item("%s　%s" % [nm, PresetTriggers.zh_of(nm)], _preset_ids.size())
			_preset_ids.append(nm)
	var mp := get_global_mouse_position()
	_preset_menu.position = Vector2i(mp + Vector2(8, 8))
	_preset_menu.reset_size()
	_preset_menu.popup()

func _on_preset_picked(id: int) -> void:
	if _preset_target == "" or id < 0 or id >= _preset_ids.size():
		return
	set_node_preset(_preset_target, str(_preset_ids[id]))
	_preset_target = ""

## 【流程 F2】编辑器层的菜单窗口选定预设后的写回（接手 preset_pick_requested 的编辑器调用）
func apply_preset_pick(node_id: String, preset: String) -> void:
	set_node_preset(node_id, preset)
	_preset_target = ""

func _commit_param_editor() -> void:
	if _param_edit.is_empty():
		return
	var le: LineEdit = _param_edit["le"]
	var n := get_node_by_id(str(_param_edit["id"]))
	if not n.is_empty():
		var ps: Array = n["params"]
		var pi: int = int(_param_edit["pi"])
		if pi < ps.size():
			var p: Dictionary = ps[pi]
			p["value"] = le.text
			if str(p.get("from", "")) != "":
				p["from"] = "" ## 手改清除外供线（输入框优先——双形态取一）
				p["from_port"] = ""
	queue_redraw()
	le.queue_free()
	_param_edit = {}
	if not n.is_empty():
		graph_changed.emit()

func _close_param_editor(apply: bool) -> void:
	if _param_edit.is_empty():
		return
	var le: LineEdit = _param_edit["le"]
	_param_edit = {} ## 先清状态防 focus_exited 递归
	if apply:
		_commit_param_editor()
	else:
		le.queue_free()
		queue_redraw()

## 【流程 F3】拖动落定：落点在某块区域/顶部开口=收进该块（含块内换序、换区域、嵌套）；
## 落在所有块外且原本在块里=移出（链不断——下游接到它的上游）；只点未拖=不当作落放
func _drop_node() -> void:
	if _drag_node == "" or not _drag_moved:
		return
	var n := get_node_by_id(_drag_node)
	if n.is_empty():
		return
	var tgt := FlowGraph.block_drop_target(nodes, _drop_at, _drag_node)
	if not tgt.is_empty():
		var tblk: Dictionary = tgt.get("blk", {})
		if not tblk.is_empty() and FlowGraph.block_insert(nodes, tblk, n, str(tgt.get("port", "")), int(tgt.get("index", 0))) >= 0:
			FlowGraph.block_layout(nodes, tblk)
			graph_changed.emit()
			return
	if not _drag_from_blk.is_empty():
		FlowGraph.extract_node(nodes, n)
		graph_changed.emit()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			var hitn := _hit_node(mb.position)
			## 【流程 F3】块区口按下=从该区域拉线（接到某节点的「接续」槽=它成为该区域成员链首）
			var mk := _hit_body_port(mb.position)
			if not mk.is_empty():
				sel_id = str((mk["blk"] as Dictionary)["id"])
				_link_from = sel_id
				_link_port = str(mk["port"])
				_link_pos = mb.position
				_drag_node = ""
				queue_redraw()
				selection_changed.emit(get_node_by_id(sel_id))
				return
			## 右端口按下=开始拉线（优先）
			if not hitn.is_empty() and mb.position.distance_to(_port_out(hitn)) <= 8.0:
				sel_id = str(hitn["id"])
				_link_from = sel_id
				_link_port = ""
				_link_pos = mb.position
				_drag_node = ""
				queue_redraw()
				selection_changed.emit(get_node_by_id(sel_id))
				return
			## 【m150】已有线 ±5px 命中=抓线重连（目标端固定拖源端）
			var lw := _line_at(mb.position)
			if not lw.is_empty():
				_rewire = lw
				_rewire_pos = mb.position
				queue_redraw()
				return
			## 【m165 A12 v2】双击 value 形参槽=节点内输入框（【流程 F1】预设槽=选框）
			if mb.double_click and not hitn.is_empty():
				var ps0: Array = hitn.get("params", [])
				for pi0 in ps0.size():
					var p0: Dictionary = ps0[pi0]
					if p0["kind"] != "conn" and _param_slot_rect(hitn, pi0).has_point(mb.position):
						_open_param_editor(hitn, pi0)
						return
			if hitn.is_empty():
				sel_id = ""
				queue_redraw()
				selection_changed.emit({})
				return
			sel_id = str(hitn["id"])
			_drag_node = sel_id
			_drag_off = mb.position - hitn["pos"]
			_drag_moved = false
			_drag_from_blk = FlowGraph.membership(nodes, hitn)
			_drop_target = {}
			queue_redraw()
			selection_changed.emit(get_node_by_id(sel_id))
		else:
			if _link_from != "":
				## 松开：命中某节点左端口范围=连接（形状校验内含于 try_connect）
				## 【流程 F1】conn 槽（接续）与 value 槽（外供）都可作落点
				var done := false
				for n in nodes:
					if n["id"] == _link_from or done:
						continue
					for pi in n["params"].size():
						var p: Dictionary = n["params"][pi]
						if (p["kind"] == "conn" or p["kind"] == "value") and mb.position.distance_to(_port_in(n, pi)) <= 10.0:
							done = try_connect(_link_from, str(n["id"]), pi, _link_port)
							break
				_link_from = ""
				_link_port = ""
			elif _rewire.size() > 0:
				## 【m150】重连落定：命中右端口=新源（try_connect 形状校验——失败自动
				## 保留原线）；命中空白=断开（作者令：重连/断开两种落定）
				var done2 := false
				for n2 in nodes:
					if str(n2["id"]) == str(_rewire["to_id"]):
						continue
					if mb.position.distance_to(_port_out(n2)) <= 8.0:
						if try_connect(str(n2["id"]), str(_rewire["to_id"]), int(_rewire["pi"]), str(_rewire.get("port", ""))):
							done2 = true
						break
				if not done2:
					unlink(str(_rewire["to_id"]), int(_rewire["pi"]))
				_rewire = {}
			else:
				_drop_node()
			_drag_node = ""
			_drag_from_blk = {}
			_drop_target = {}
			queue_redraw()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		## 【m150 作者令】右键绘制切断连线手势；直接点击线 ±5px 也断
		var rb := event as InputEventMouseButton
		if rb.pressed:
			_cut_active = true
			_cut_moved = false
			_cut_from = rb.position
			_cut_last = rb.position
			var lw2 := _line_at(rb.position)
			if not lw2.is_empty():
				unlink(str(lw2["to_id"]), int(lw2["pi"]))
		else:
			_cut_active = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _link_from != "":
			_link_pos = mm.position
			queue_redraw()
		elif _rewire.size() > 0:
			_rewire_pos = mm.position
			queue_redraw()
		elif _drag_node != "":
			var n := get_node_by_id(_drag_node)
			if not n.is_empty():
				_drop_at = mm.position
				_drag_moved = true
				if FlowGraph.is_block_node(n):
					FlowGraph.block_shift(nodes, n, (mm.position - _drag_off) - (n["pos"] as Vector2)) ## 整块平移
				else:
					n["pos"] = mm.position - _drag_off
				_drop_target = FlowGraph.block_drop_target(nodes, _drop_at, _drag_node)
				queue_redraw()
		elif _cut_active:
			_cut_segment(_cut_last, mm.position) ## 手势段段相交检测
			_cut_last = mm.position
			if _cut_last.distance_to(_cut_from) > 6.0:
				_cut_moved = true

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _drag_node != "":
		_drop_node() ## 【流程 F3】拖出画布=按最后位置落定（块内成员回位/移出，不留半路）
		_drag_node = ""
		_drag_from_blk = {}
		_drop_target = {}
		queue_redraw()
