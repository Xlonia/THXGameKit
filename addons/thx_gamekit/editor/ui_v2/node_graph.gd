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
## 【流程 F3 20261217·代码块】作者批复"有分支或代码块（if/for）→顶部开口"
##   外观对照 Penpot「新UI构思 v2 批复版」页·板 v2·05（m205/m206 两次实读：流程节点=红系：
##   底 #2e1218·标题 #ff6b81·说明文字 #ffb3c0·边 #b50321；顶部开口=顶边正中 24×8 的口，
##   底 #3a1420；节点左侧输入圆环；**设计稿没有画起点/终点槽位**——那两个圆环是实现取值）。
## 【m206 20261219·作者批复】
##   术语对齐：节点=一行代码/句式/数据；语块（代码块）=花括号括注的若干行。if/for/while 是
##   **语句节点**：括号（条件/遍历槽，显示成「( 条件 )」）＋每个语块一对「语块起点」「语块终点」圆环。
##   语块范围只由连线决定：起点圆环→首成员→…→末成员→终点圆环（末成员的出口线，由链推导）。
##   手动摆位（"建议手动摆"）：成员画在哪儿由用户定；语句外框/语块框=包住成员的视觉框（不推不挤）。
##   不自动接线（自动分配连接"更糟糕且危险"）：删节点/切线/移出只断不接；插入类动作只建
##   这一次动作要求的线。交互总表见专案 20261219_m206：
##     · 从「语块起点」圆环拉线到某节点的「接续」槽＝它成为该语块首位（原首位接在它后面）
##     · 从某节点右侧出口拉线到「语块终点」圆环＝它成为该语块末位（它之后的成员断开）
##     · 拖着节点放下：顶部开口/起点圆环＝接最前；终点圆环＝接最后；接续连线上＝插进那条线；
##       其它任何位置＝只是移动（不改任何线）
##     · 抓线重连/右键切断/删除：只断不接（终点线被切＝末位成员离开语块）
## =============================================================
const C_PANEL := Color("22222a")
const C_BLOCK_BG := Color("2e1218") ## 语句节点底色（Penpot 板05 流程节点：红系底）
const C_BLOCK_TITLE := Color("ff6b81") ## 语句节点标题/圆环色（板05「流程○○○○」标题）
const C_BLOCK_TEXT := Color("ffb3c0") ## 语句节点正文色（板05 说明文字）
const C_OPEN_BG := Color("3a1420")  ## 顶部开口（板05：24×8 的口，底 #3a1420）
const C_REGION_BORDER := Color("5a2430") ## 语块框边线（红系暗线——实现取值）
const C_CANVAS := Color("141419")
const C_BORDER := Color("33333d")
const C_TRIG := Color("c887ff")
const C_INFO := Color("3bc5ff")
const C_ACCENT := Color("b50321")
const C_ACCENT2 := Color("eeb30b")
const C_TEXT := Color("e8e8e8")
const C_TEXT_DIM := Color("9a9aa5")
const C_BAD := Color("ff4d4d")

signal selection_changed(node: Dictionary)
signal graph_changed  ## 【流程 F1】结构/参数改动（连接/断开/换预设/改值/增删节点）——编辑器层重编译+检查
## 【流程 F2·作者 20261216】触发器「预设」槽双击=请编辑器层弹节点菜单窗口（带介绍）；
## 无接手方（独立使用）时回退到本文件自带的扁平选框。
signal preset_pick_requested(node_id: String)
signal wizard_requested(node_id: String, pi: int, kind: String) ## 【m210】长目录的选取向导（查询/选择器/参数目录——编辑器层接手）

var nodes: Array = [] ## [{id,type,title,top_open,pos:Vector2,params[{name,kind,value,from}]}]
## 【m210·作者 20261226】多选：左键空地拖动=框选；Shift+左键=加入选择（已选中=取消）。
## sel_ids=选择集合（真源）；sel_id=主选择=集合最后一个（检查器显示它）——
## 兼容属性：外部写 sel_id="" 即清选、写 sel_id="x" 即单选（既有代码/探针零改动）。
var sel_ids: Array = []
var sel_id := "":
	get = _get_sel_id,
	set = _set_sel_id
var _box_active := false ## 框选进行中（按下点在空白）
var _box_drag := false   ## 框选已拖出（位移超阈值）——否则松开=单击空白=清选
var _box_from := Vector2.ZERO
var _box_to := Vector2.ZERO
var _box_add := false    ## Shift+框选=追加
var _drag_snap: Dictionary = {} ## 多选拖动：按下时各选中节点的原位置 {id: Vector2}
var _last_wizard: Dictionary = {} ## 最近一次向导请求 {"id","pi","kind"}（探针可读）
## 【m210·作者 20261226】连线样式（设置里可改）：钝角折线（直角拐点切 45°）＋交叉点隧道
## （后画的线在交叉处跳一个小拱——复杂节点图好读）
var link_bevel := true  ## 缺省开启（编辑器层按本机偏好覆盖——作者：直角折线阅读难受）
var link_tunnel := true ## 缺省开启（同上）
const PORT_HIT := 10.0   ## 端口命中半径——不小于接头字形外接半径（方/日/田/W 四角≈7.1+线宽）
const BEVEL_R := 14.0    ## 钝角折线的切角长度
const TUNNEL_R := 5.0    ## 交叉点隧道的拱半径
var _cross: Array = []   ## 隧道：每条连线（与 _wires() 同序）上的交叉点列表

## 连线样式入口（【m210】存取在编辑器层：本机偏好 editor_prefs.json——没进逻辑页也能在设置里改）
func set_link_prefs(bevel: bool, tunnel: bool) -> void:
	link_bevel = bevel
	link_tunnel = tunnel
	queue_redraw()
var error_ids: Dictionary = {} ## 【流程 F1】编译结构错涉及的节点 id（红框）
var warn_ids: Dictionary = {}  ## 提醒涉及的节点 id（琥珀框）
var _id_seq := 0
var _drag_node := "" ## 拖动中的节点 id
var _drag_off := Vector2.ZERO
var _drag_moved := false        ## 本次按下后是否真的拖动过（未动=点选，不当作落放）
var _drop_target: Dictionary = {}   ## 【m206】拖动中悬停的落点 {"kind": open|start|end|wire, …}（高亮）
var _drop_at := Vector2.ZERO         ## 最近一次鼠标位置（落点高亮用）
var _link_from := "" ## 拉线中的源节点 id（右端口）
var _link_port := "" ## 从语句节点的「语块起点」圆环拉线时的语块名（body/else；右端口=""）
var _link_pos := Vector2.ZERO
var _rewire := {} ## 【m150】抓线重连：{"to_id","pi","old_from","port"}（目标端固定拖源端）；【m206】pi=-1=语块终点线（port=语块）
var _rewire_pos := Vector2.ZERO
var _cut_active := false ## 【m150】右键切断手势进行中
var _cut_moved := false
var _cut_from := Vector2.ZERO
var _cut_last := Vector2.ZERO
var _param_edit: Dictionary = {} ## 【m165 A12 v2】节点内形参输入框 {"le", "id", "pi"}（空=未开）
var view_off := Vector2.ZERO ## 【m208·作者 20261224】画布平移（中键拖动）——世界→屏幕：screen=(world+view_off)×zoom
var view_zoom := 1.0         ## 【m208】画布缩放（空地滚轮；0.4~2.5）
var _pan_active := false     ## 中键拖动进行中
var _pan_from := Vector2.ZERO
var _pan_off0 := Vector2.ZERO
var _geo_excl := ""   ## 【m206】拖动中的几何缓存键（=被拖节点 id；见 _gn）
var _geo_cache: Array = []
var _preset_menu: PopupMenu = null ## 【流程 F1】触发器节点「预设」选框
var _preset_target := "" ## 选框目标节点 id

const TYPE_COLOR := {
	"trig": Color("c887ff"), "prop": Color("3bc5ff"),
	"tsel": Color("3bff40"), "flow": Color("eeb30b"),
	"func": Color("f05565"),
	"blk": Color("f05565"), ## 【流程 F3】语句节点=流程容器（作者理想示例"流程"=红）
	"q": Color("c887ff"), "cst": Color("e8e8e8"), "op": Color("eeb30b"), ## 【m210】数据节点配色
	"qury": Color("7dffb0"), "uby": Color("7dffb0"), "lget": Color("3bff40"), "nth": Color("7dffb0"),
}
## —— 端口形状（作者 1130 规范）：流程=圆/命题=三角/数字=方/列表=日/
## 字典=田/字符=C/字符串=W/泛型=X；不匹配不能连；X 连接后被目标形状
## 覆盖但保持红色 ——
const SHAPE_ANY := "any"
const PORT_COLORS := {
	"flow": Color("3bc5ff"), "prop": Color("c887ff"), "num": Color("eeb30b"),
	"list": Color("3bff40"), "dict": Color("3bff40"), "char": Color("e8e8e8"),
	"str": Color("e8e8e8"), "any": Color("ff4d4d"),
	"ent": Color("7dffb0"), ## 【m210】单实体（单数选择器/检索器/取位的输出——菱形）
}

## 【m159 A12 作者批复】函数节点：导入外部函数读取形参自动分配——输入形参=左输入口
## （节点内输入框组件=v2 待）；op 选自流程函数目录（FLOW_OPS）
const TYPE_TITLE := {
	"trig": "触发器的信号", "prop": "命题嵌套",
	"tsel": "目标选择器", "flow": "流程",
}

func _get_sel_id() -> String:
	return str(sel_ids[sel_ids.size() - 1]) if not sel_ids.is_empty() else ""

func _set_sel_id(v: String) -> void:
	if str(v) == "":
		sel_ids = []
	else:
		sel_ids = [str(v)]
	queue_redraw()
	selection_changed.emit(get_node_by_id(str(v)) if str(v) != "" else {})

## 【m210】多选集合变更后的统一通知（主选择=集合最后一个）
func _sel_notify() -> void:
	queue_redraw()
	selection_changed.emit(get_node_by_id(_get_sel_id()) if not sel_ids.is_empty() else {})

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

## 【m206】几何用的节点表：拖动中不含被拖节点——语块成员自己的位置不能改变它所在语块的
## 外框/圆环（否则成员一靠近，圆环就跟着跑、躲开鼠标）；不拖=全表
func _gn() -> Array:
	if _drag_node == "":
		return nodes
	if _geo_excl != _drag_node:
		_geo_cache = nodes.filter(func(x): return str((x as Dictionary).get("id", "")) != _drag_node)
		_geo_excl = _drag_node
	return _geo_cache

## 节点宽高/矩形：委托内核 FlowGraph（语句节点=外框——包住语块成员的视觉框，随成员延展）
func _node_w(n: Dictionary) -> float:
	return FlowGraph.node_w(n, _gn())

## 【m208】世界↔屏幕变换：绘制走矩阵（draw 坐标保持世界系零侵入），输入事件统一逆变换
func _sv(p: Vector2) -> Vector2:
	return (p + view_off) * view_zoom

func _wv(p: Vector2) -> Vector2:
	return p / view_zoom - view_off

func _node_h(n: Dictionary) -> float:
	return FlowGraph.node_h(n, _gn())

func _node_rect(n: Dictionary) -> Rect2:
	return FlowGraph.node_rect(n, _gn())

## 端口几何：【流程 F1】出入口对齐各自槽位行——出口=首个槽行中线（有槽节点），
## 入口=第 pi 个槽行中线（此前入口=22+20pi 恒比槽框高 16px，多槽节点的端口会压在
## 上一行框里；单槽时代无人察觉）。接续槽都在 pi=0 → 接续线为水平直线。
## 语句节点的右侧出口固定在头部右缘（不随外框右延跑远）。
func _port_out(n: Dictionary) -> Vector2:
	var w := FlowGraph.BLK_W if FlowGraph.is_block_node(n) else _node_w(n)
	return Vector2((n["pos"] as Vector2).x + w, _port_y(n, 0))

func _port_in(n: Dictionary, pi: int) -> Vector2:
	return Vector2((n["pos"] as Vector2).x, _port_y(n, pi))

func _port_y(n: Dictionary, pi: int) -> float:
	if FlowGraph.is_line_node(n): ## 【m210】单行节点：出入口都在行中线
		return (n["pos"] as Vector2).y + FlowGraph.LINE_H / 2.0
	if (n.get("params", []) as Array).is_empty():
		return (n["pos"] as Vector2).y + 22.0
	return (n["pos"] as Vector2).y + 38.0 + pi * 20.0

## 【m206】语块起点/语块终点圆心（语句节点某语块）——几何在内核 FlowGraph.block_rects
func _start_ring(n: Dictionary, port: String) -> Vector2:
	return (FlowGraph.block_rects(_gn(), n)[port] as Dictionary)["start"] as Vector2

func _end_ring(n: Dictionary, port: String) -> Vector2:
	return (FlowGraph.block_rects(_gn(), n)[port] as Dictionary)["end"] as Vector2

## 顶部开口（设计稿板05：顶边正中 24×8 的口）的矩形
func _open_rect(n: Dictionary) -> Rect2:
	var pos: Vector2 = n["pos"]
	var w := FlowGraph.BLK_W if FlowGraph.is_block_node(n) else _node_w(n)
	return Rect2(pos.x + w / 2.0 - FlowGraph.BLK_OPEN_W / 2.0, pos.y, FlowGraph.BLK_OPEN_W, FlowGraph.BLK_OPEN_H)

func _new_id(type: String) -> String:
	_id_seq += 1
	return "%s_%d_%d" % [type, Time.get_ticks_msec() % 100000, _id_seq]

## 加节点（缺省槽=FlowGraph.make_node：trig=预设+形参；func=接续+形参；prop/tsel/flow/blk
## 见内核；type=blk 时 kind=if/for/while）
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

## 【流程 F3/m206】换语句种类（如果⇄循环⇄当…时；语句前接续与语块链接保留——if→for/while 时
## 「否则」语块的首成员接续清空，成员留在原处）。不排版：成员坐标只由用户改。
func set_node_block_kind(id: String, kind: String) -> void:
	var n := get_node_by_id(id)
	if n.is_empty() or not FlowGraph.is_block_node(n):
		return
	FlowGraph.set_block_kind(nodes, n, kind)
	queue_redraw()
	selection_changed.emit(n)
	graph_changed.emit()

## 【m210】增减「否则如果」分支（只动末尾的分支；减掉的分支里成员留在原处、接续断开）。不排版。
func set_node_eif(id: String, cnt: int) -> void:
	var n := get_node_by_id(id)
	if n.is_empty() or not FlowGraph.is_block_node(n):
		return
	FlowGraph.set_eif_count(nodes, n, cnt)
	queue_redraw()
	selection_changed.emit(n)
	graph_changed.emit()

## 接续/外供来源的人读名（槽内文字与检查器共用）：语块起点=「如果·则」；其余=来源节点标题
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
		return "%s·%s" % [FlowScript.block_zh(FlowGraph.block_kind_of(src)), FlowGraph.port_zh(src, port)]
	return str(src.get("title", f))

## —— 连线表与折线几何 ——
func _link_pts(a: Vector2, b: Vector2) -> PackedVector2Array:
	var midx := (a.x + b.x) / 2.0
	return PackedVector2Array([a, Vector2(midx, a.y), Vector2(midx, b.y), b])

## 【m210·作者 20261226】钝角折线：每个直角拐点切成 45° 斜线（切角长≤BEVEL_R 且不超过相邻
## 两段剩余长度之半——短段自动收窄）；link_bevel=false 时原样返回（直角折线）
func _style_pts(pts: PackedVector2Array) -> PackedVector2Array:
	if not link_bevel or pts.size() < 3:
		return pts
	var out := PackedVector2Array([pts[0]])
	for i in range(1, pts.size() - 1):
		var v := pts[i]
		var din: Vector2 = v - out[out.size() - 1]
		var dout: Vector2 = pts[i + 1] - v
		var li := din.length()
		var lo := dout.length()
		if li < 0.01 or lo < 0.01:
			continue
		var r := minf(BEVEL_R, minf(li, lo) * 0.5)
		out.append(v - din / li * r)
		out.append(v + dout / lo * r)
	out.append(pts[pts.size() - 1])
	return out

## 【m210】交叉点隧道：全部连线两两求交（不共线序；交点离任一线段端点<6px 的不算——同出口
## 分叉/共用端点），记在**线序在后**的那条线上（后画的线跳拱）。返回与连线表同序的交点表。
func _compute_crossings(ws: Array) -> Array:
	var out: Array = []
	for i0 in ws.size():
		out.append([])
	var segs: Array = []
	for i1 in ws.size():
		var pts := _style_pts(_link_geo(ws[i1]))
		for s1 in pts.size() - 1:
			segs.append({"i": i1, "a": pts[s1], "b": pts[s1 + 1]})
	if segs.size() > 600:
		return out
	for x in segs.size():
		var s2: Dictionary = segs[x]
		for y in range(x + 1, segs.size()):
			var s3: Dictionary = segs[y]
			if int(s2["i"]) == int(s3["i"]):
				continue
			var a2: Vector2 = s2["a"]
			var b2: Vector2 = s2["b"]
			var a3: Vector2 = s3["a"]
			var b3: Vector2 = s3["b"]
			## 包围盒快速排除
			if maxf(a2.x, b2.x) < minf(a3.x, b3.x) - 1.0 or maxf(a3.x, b3.x) < minf(a2.x, b2.x) - 1.0 \
					or maxf(a2.y, b2.y) < minf(a3.y, b3.y) - 1.0 or maxf(a3.y, b3.y) < minf(a2.y, b2.y) - 1.0:
				continue
			var hit = Geometry2D.segment_intersects_segment(a2, b2, a3, b3)
			if hit == null:
				continue
			var hp: Vector2 = hit
			if hp.distance_to(a2) < 6.0 or hp.distance_to(b2) < 6.0 or hp.distance_to(a3) < 6.0 or hp.distance_to(b3) < 6.0:
				continue
			(out[int(s3["i"])] as Array).append(hp)
	return out

## 画一条折线；xs=该线上的交叉点（隧道开启时每个交叉点两侧各留 TUNNEL_R 并跳一个小拱）
func _draw_run(pts: PackedVector2Array, col: Color, width: float, xs: Array) -> void:
	if xs.is_empty():
		draw_polyline(pts, col, width, true)
		return
	for si in pts.size() - 1:
		var a := pts[si]
		var b := pts[si + 1]
		var ln := a.distance_to(b)
		if ln < 0.01:
			continue
		var dir := (b - a) / ln
		var ts: Array = []
		for p0 in xs:
			var pp: Vector2 = p0
			var tt := (pp - a).dot(dir)
			if tt > TUNNEL_R and tt < ln - TUNNEL_R and absf((pp - a).cross(dir)) < 0.5:
				ts.append(tt)
		if ts.is_empty():
			draw_line(a, b, col, width, true)
			continue
		ts.sort()
		var cur := 0.0
		for t0 in ts:
			var tt2: float = t0
			draw_line(a + dir * cur, a + dir * (tt2 - TUNNEL_R), col, width, true)
			var a0 := dir.angle()
			draw_arc(a + dir * tt2, TUNNEL_R, a0 + PI, a0 + TAU, 10, col, width, true)
			cur = tt2 + TUNNEL_R
		draw_line(a + dir * cur, b, col, width, true)

## 【m206】全部连线：接续线/数据线={src, port, dst, pi, region:""}；
## 语块终点线={src=末位成员, port:"", dst=语句节点, pi:-1, region=语块}
func _wires() -> Array:
	var out: Array = []
	var gn := _gn()
	for n0 in gn:
		var n: Dictionary = n0
		var ps: Array = n.get("params", [])
		for pi in ps.size():
			var p: Dictionary = ps[pi]
			var f := str(p.get("from", ""))
			if f == "":
				continue
			var src := get_node_by_id(f)
			if not src.is_empty():
				out.append({"src": src, "port": str(p.get("from_port", "")), "dst": n, "pi": pi, "region": ""})
		if FlowGraph.is_block_node(n):
			for port0 in FlowGraph.block_regions(n):
				var tail := FlowGraph.block_end(gn, str(n["id"]), str(port0))
				if not tail.is_empty():
					out.append({"src": tail, "port": "", "dst": n, "pi": -1, "region": str(port0)})
	return out

## 连线折点：终点线=末成员右出口→横向到终点圆环正下/上方→进圆环；语块起点→首成员=沿起点
## 纵坐标下行/上行再横向进入；其余=既有八字折线（成员位置由用户摆，不再有回形专用走线）
func _link_geo(w: Dictionary) -> PackedVector2Array:
	var src: Dictionary = w["src"]
	var dst: Dictionary = w["dst"]
	var pi := int(w.get("pi", 0))
	var port := str(w.get("port", ""))
	if pi < 0:
		var e := _end_ring(dst, str(w.get("region", "")))
		var a := _port_out(src)
		return PackedVector2Array([a, Vector2(e.x, a.y), e])
	if port != "":
		var a0 := _start_ring(src, port)
		var b0 := _port_in(dst, pi)
		return PackedVector2Array([a0, Vector2(a0.x, b0.y), b0])
	return _link_pts(_port_out(src), _port_in(dst, pi))

func _seg_dist(p: Vector2, s0: Vector2, s1: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, s0, s1))

## p ±5px 内最近的连线（作者令：防点不到）；exclude_id=不算与它相连的线（拖动落点判定用）
func _wire_at(p: Vector2, exclude_id := "") -> Dictionary:
	var best := {}
	var best_d := 5.0
	for w0 in _wires():
		var w: Dictionary = w0
		if exclude_id != "" and (str((w["src"] as Dictionary).get("id", "")) == exclude_id or str((w["dst"] as Dictionary).get("id", "")) == exclude_id):
			continue
		var pts := _link_geo(w)
		for si in pts.size() - 1:
			var d := _seg_dist(p, pts[si], pts[si + 1])
			if d <= best_d:
				best_d = d
				best = w
	return best

## 【m150 兼容形态】p ±5px 内的连线 → {"to_id", "pi", "old_from", "port"}（目标端/来源端 id）
func _line_at(p: Vector2) -> Dictionary:
	var w := _wire_at(p)
	if w.is_empty():
		return {}
	return {"to_id": str((w["dst"] as Dictionary)["id"]), "pi": int(w["pi"]),
		"old_from": str((w["src"] as Dictionary)["id"]), "port": str(w.get("port", ""))}

## 【m206】p 命中的「语块终点」圆环 → {"blk", "port"}（空=没命中）
func _end_ring_at(p: Vector2) -> Dictionary:
	var best := {}
	var best_d := FlowGraph.RING_HIT
	for n0 in nodes:
		var blk: Dictionary = n0
		if not FlowGraph.is_block_node(blk):
			continue
		for port0 in FlowGraph.block_regions(blk):
			var d := p.distance_to(_end_ring(blk, str(port0)))
			if d <= best_d:
				best_d = d
				best = {"blk": blk, "port": str(port0)}
	return best

## 断开 to_id 第 pi 槽的来线；【m206】pi<0=断开语句节点 region 语块的终点线（末位成员离开语块）
func unlink(to_id: String, pi: int, region := "") -> void:
	var n := get_node_by_id(to_id)
	if n.is_empty():
		return
	if pi < 0:
		var tail := FlowGraph.block_end(nodes, to_id, region)
		if not tail.is_empty():
			FlowGraph.detach_node(nodes, tail)
	elif pi < (n["params"] as Array).size():
		n["params"][pi]["from"] = ""
		n["params"][pi]["from_port"] = ""
	queue_redraw()
	graph_changed.emit()

## 右键切断手势的一个手势段：与之相交的连线全部断开（只断不接——终点线被切=末位成员离开语块）
func _cut_segment(p0: Vector2, p1: Vector2) -> void:
	var cut := false
	for w0 in _wires():
		var w: Dictionary = w0
		var pts := _link_geo(w)
		for si in pts.size() - 1:
			if Geometry2D.segment_intersects_segment(p0, p1, pts[si], pts[si + 1]) != null:
				var dst: Dictionary = w["dst"]
				if int(w["pi"]) < 0:
					FlowGraph.detach_node(nodes, w["src"])
				else:
					var prm: Dictionary = dst["params"][int(w["pi"])]
					prm["from"] = ""
					prm["from_port"] = ""
				cut = true
				break
	if cut:
		graph_changed.emit()
	queue_redraw()

## 【m210·作者 20261226】"连接口的交互区太小，光标进入图形却点不到"——根因：出口判定要先过
## _hit_node，而出口字形中心在节点矩形右缘上（半边在矩形外，右边界不含）→点字形外侧一半=没命中。
## 改为直接按端口几何找最近端口（不管点在不在节点矩形里），半径 PORT_HIT≥字形外接半径。
## p 命中的输出口 → 节点（空=没命中）
func _port_out_at(p: Vector2) -> Dictionary:
	var best := {}
	var best_d := PORT_HIT
	for n0 in nodes:
		var n: Dictionary = n0
		var d := p.distance_to(_port_out(n))
		if d <= best_d:
			best_d = d
			best = n
	return best

## p 命中的输入口 → {"n": 节点, "pi": 槽序}（空=没命中）
func _port_in_at(p: Vector2) -> Dictionary:
	var best := {}
	var best_d := PORT_HIT
	for n0 in nodes:
		var n: Dictionary = n0
		var ps: Array = n.get("params", [])
		for pi in ps.size():
			var pd: Dictionary = ps[pi]
			if str(pd.get("kind", "")) != "conn" and str(pd.get("kind", "")) != "value":
				continue
			var d := p.distance_to(_port_in(n, pi))
			if d <= best_d:
				best_d = d
				best = {"n": n, "pi": pi}
	return best

## 形状兼容：委托内核 FlowGraph.shape_ok（同名/泛型/单实体↔数字/单实体→列表）——
## X 侧连接后改为目标形状并标红
func _shape_ok(a: String, b: String) -> bool:
	return FlowGraph.shape_ok(a, b)

## 连接：from_id 的出口 → to_id 第 pi 槽。port=语块起点（body/else）时=该节点成为这个语块的首位
## （原首位接在它后面——插入类动作，见头注）；其余来源=清掉旧标记（语句右侧出口=语句后接续）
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
	var sd: String = FlowGraph.out_shape(src, FlowGraph._index(nodes)) ## 【m210】输出形状按节点种类/输入推断（单数选择器=单实体）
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
		## 接自语块起点=成为该语块的首位（它原先在别处=先摘下，原位只断不接）；放进自己的语块=拒绝
		if FlowGraph.block_insert(nodes, src, dst, port, 0) < 0:
			queue_redraw()
			return false
	else:
		p["from"] = from_id
		p["from_port"] = ""
	queue_redraw()
	graph_changed.emit()
	return true

## 【m206】把 src_id 的右侧出口接到语句节点的「语块终点」圆环＝它成为该语块末位
func connect_end(src_id: String, blk_id: String, port: String) -> bool:
	var src := get_node_by_id(src_id)
	var blk := get_node_by_id(blk_id)
	if src.is_empty() or blk.is_empty() or not FlowGraph.set_end(nodes, blk, src, port):
		queue_redraw()
		return false
	queue_redraw()
	graph_changed.emit()
	return true

## 【m206】把节点插到一条接续连线上（上游→它→原下游）；w={src, port}（_wire_at/ring 之外的落点）
func insert_on_wire(node_id: String, w: Dictionary) -> bool:
	var n := get_node_by_id(node_id)
	if n.is_empty() or w.is_empty() or not w.has("src"):
		return false
	if not FlowGraph.insert_after(nodes, w["src"], str(w.get("port", "")), n):
		queue_redraw()
		return false
	queue_redraw()
	graph_changed.emit()
	return true

## 删除选中节点——【m206】只断不接：指向它的接续线/数据线全部清空，下游保持断开（作者：
## 删去之后自动分配连接"更糟糕且危险"）；删的是语句节点=各语块首成员与语句后接续一并断开，
## 成员留在画布上原处
func delete_selected() -> void:
	if sel_ids.is_empty():
		return
	var del_ids := sel_ids.duplicate()
	for id0 in del_ids: ## 【m210】多选删除：逐个只断不接（规矩不变）
		var n := get_node_by_id(str(id0))
		if not n.is_empty():
			FlowGraph.disconnect_all(nodes, n)
	nodes = nodes.filter(func(x): return not del_ids.has(str(x["id"])))
	sel_id = ""
	_drag_node = ""
	_drop_target = {}
	_drag_snap = {}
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
	_drop_target = {}
	queue_redraw()
	graph_changed.emit()
	return true

func set_nodes(new_nodes: Array) -> void:
	nodes = new_nodes.duplicate(false)
	sel_ids = [] ## 直接清集合（不走 sel_id 的 setter——本函数原本不发选择信号）
	_drag_node = ""
	_box_active = false
	_box_drag = false
	_drag_snap = {}
	_drop_target = {}
	queue_redraw()
	graph_changed.emit()

## —— 绘制 ——
## 内容范围 → 最小尺寸（外层 ScrollContainer 据此出滚动条——链/语句节点超出可视区仍可到达；
## 未超出=保持可视区大小，不出无意义的滚动条）
func _update_content_size() -> void:
	_update_content_size_world()


func _update_content_size_world() -> void:
	var mx := 380.0
	var my := 280.0
	for n in nodes:
		var r := _node_rect(n)
		mx = maxf(mx, r.end.x + 60.0)
		my = maxf(my, r.end.y + 60.0)
	var cs := (Vector2(mx, my) + view_off) * view_zoom + Vector2(80, 80) ## 【m208】视图变换后所需屏幕尺寸
	if view_zoom < 1.0:
		cs = cs.max(size)
	if not custom_minimum_size.is_equal_approx(cs):
		custom_minimum_size = cs

func _draw() -> void:
	_update_content_size()
	draw_rect(Rect2(Vector2.ZERO, size), C_CANVAS)
	var xf := Transform2D()
	xf.x = Vector2(view_zoom, 0)
	xf.y = Vector2(0, view_zoom)
	xf.origin = _sv(Vector2.ZERO)
	draw_set_transform_matrix(xf) ## 【m208】此后全部 draw_* 用世界坐标（pan/zoom 一次变换）
	var grid := Color(1, 1, 1, 0.03)
	var w_tl := _wv(Vector2.ZERO)
	var w_br := _wv(size)
	var step := 32.0
	var gx := floorf(w_tl.x / step) * step
	while gx < w_br.x:
		draw_line(Vector2(gx, w_tl.y), Vector2(gx, w_br.y), grid, 1.0)
		gx += step
	var gy := floorf(w_tl.y / step) * step
	while gy < w_br.y:
		draw_line(Vector2(w_tl.x, gy), Vector2(w_br.x, gy), grid, 1.0)
		gy += step
	## 【流程 F3】节点绘制序：语句节点先画（外层先于内层——按外框面积降序）→ 连线在其上
	## → 普通节点最后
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
	## 连线——接续线（流程形）与数据线都画；语块终点线=红系（读成右花括号的封口）
	## 【m210】折线样式（直角/钝角）与交叉点隧道见 _style_pts/_compute_crossings
	var ws := _wires()
	_cross = _compute_crossings(ws) if link_tunnel else []
	for wi in ws.size():
		var w: Dictionary = ws[wi]
		var pts := _style_pts(_link_geo(w))
		var xs: Array = _cross[wi] if wi < _cross.size() else []
		if int(w["pi"]) < 0:
			_draw_run(pts, C_BLOCK_TITLE, 1.6, xs)
			draw_circle(pts[pts.size() - 1], 4.0, C_BLOCK_TITLE)
		else:
			_draw_run(pts, C_INFO, 1.6, xs)
			draw_circle(pts[pts.size() - 1], 4.0, C_INFO)
	if _link_from != "":
		var src2 := get_node_by_id(_link_from)
		if not src2.is_empty():
			var a0 := _start_ring(src2, _link_port) if _link_port != "" else _port_out(src2)
			_draw_poly(_style_pts(_link_pts(a0, _link_pos)), true)
	if _rewire.size() > 0:
		var tgt := get_node_by_id(str(_rewire["to_id"]))
		if not tgt.is_empty():
			if int(_rewire["pi"]) < 0:
				var e0 := _end_ring(tgt, str(_rewire.get("port", "")))
				_draw_poly(PackedVector2Array([_rewire_pos, Vector2(e0.x, _rewire_pos.y), e0]), true)
			else:
				_draw_poly(_link_pts(_rewire_pos, _port_in(tgt, int(_rewire["pi"]))), true) ## 抓线重连预览
	for n2 in nodes:
		if not FlowGraph.is_block_node(n2):
			_draw_node(n2)
	_draw_drop_hint()
	if _box_active and _box_drag: ## 【m210】框选矩形（半透明填充+边线）
		var br := Rect2(_box_from, _box_to - _box_from).abs()
		draw_rect(br, Color(C_ACCENT, 0.10), true)
		draw_rect(br, C_ACCENT, false, 1.2)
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
		"ent": ## 【m210】单实体=菱形（一个具体个体；可与数字互通、可当单元素列表）
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, 0), c + Vector2(0, s), c + Vector2(-s, 0)]), col)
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

## 顶部开口：设计稿板05=顶边正中 24×8 的「口」（底 #3a1420·红边，压在节点顶边上——作者批复
## "有分支或代码块（if/for）→顶部开口"）；hot=拖动中的节点正悬在它上（安放口高亮=琥珀）
func _draw_open(rc: Rect2, hot: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_ACCENT2 if hot else C_OPEN_BG
	sb.border_color = C_ACCENT2 if hot else C_ACCENT
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	draw_style_box(sb, rc.grow(1.0)) ## 外扩 1px=盖住节点自身的顶边线，读成开在边上的口

## 【m206】语块起点/终点圆环（流程形圆环·红系；hot=拖动落点=琥珀）
func _draw_ring(c: Vector2, hot: bool) -> void:
	if hot:
		draw_circle(c, 7.0, Color(C_ACCENT2, 0.35))
	draw_arc(c, 5.0, 0, TAU, 16, C_ACCENT2 if hot else C_BLOCK_TITLE, 2.0, true)

func _draw_node(n: Dictionary) -> void:
	var pos: Vector2 = n["pos"]
	var w := _node_w(n)
	var h := _node_h(n)
	var rect := Rect2(pos, Vector2(w, h))
	var sel: bool = sel_ids.has(str(n["id"]))
	var bcol := C_ACCENT if sel else (C_BAD if error_ids.has(str(n["id"])) else (C_ACCENT2 if warn_ids.has(str(n["id"])) else TYPE_COLOR.get(n["type"], C_BORDER)))
	if FlowGraph.is_line_node(n):
		## 【m208·作者 20261224】向左的楔形；【m210·作者 20261226】做成一行：
		## 标题在左（楔尖=楔头）、选取控件在右、右缘=输出口——方便把它们排在一起
		var k := 12.0
		var poly := PackedVector2Array([rect.position, rect.position + Vector2(rect.size.x, 0),
			rect.position + rect.size, rect.position + Vector2(k, rect.size.y), rect.position + Vector2(0, rect.size.y * 0.5)])
		draw_colored_polygon(poly, C_PANEL)
		var outline := PackedVector2Array([rect.position, rect.position + Vector2(rect.size.x, 0),
			rect.position + rect.size, rect.position + Vector2(k, rect.size.y), rect.position + Vector2(0, rect.size.y * 0.5), rect.position])
		draw_polyline(outline, bcol, 2.0 if sel else 1.0, true)
	else:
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
	## 顶部开口（旧 flow 块——分支/循环请用语句节点）
	if n.get("top_open", false):
		_draw_open(_open_rect(n), false)
	## 标题行（右侧=节点等级小标）；【m208】q/cst 楔形节点标题带当前值（查询中文名/常量文本）
	var ttl := str(n["title"])
	if FlowGraph.is_line_node(n):
		## 【m210】单行节点：标题=种类名（当前值显示在右侧选取控件里——见 _draw_slots）
		ttl = "查询" if str(n["type"]) == "q" else "常量"
		draw_string(ThemeDB.fallback_font, pos + Vector2(18, 17), ttl,
			HORIZONTAL_ALIGNMENT_LEFT, w - FlowGraph.LINE_CTRL_W - FlowGraph.LINE_CTRL_R - 20.0, 11, TYPE_COLOR.get(n["type"], C_TEXT))
		_draw_shape(_port_out(n), FlowGraph.out_shape(n, FlowGraph._index(nodes)), bool(n.get("gen_used", false)))
		_draw_slots(n, w)
		return
	draw_string(ThemeDB.fallback_font, pos + Vector2(26, 18), ttl,
		HORIZONTAL_ALIGNMENT_LEFT, w - 96.0, 12, TYPE_COLOR.get(n["type"], C_TEXT))
	var tag := _level_tag(n)
	if tag != "":
		draw_string(ThemeDB.fallback_font, pos + Vector2(w - 62.0, 18), tag,
			HORIZONTAL_ALIGNMENT_RIGHT, 54.0, 10, C_TEXT_DIM)
	## 右端口（输出形状字形——作者 1130 规范；【m210】按种类/输入推断——单数选择器=单实体菱形）
	var gen := bool(n.get("gen_used", false))
	_draw_shape(_port_out(n), FlowGraph.out_shape(n, FlowGraph._index(nodes)), gen)
	_draw_slots(n, w)

## 【流程 F3/m206】语句节点：外框（包住语块成员的视觉框）+顶部开口+标题行+接续/括号槽+
## 每个语块一个框（标题行左端=「语块起点」圆环，右端=「语块终点」圆环）。成员由用户自己摆。
func _draw_block(n: Dictionary) -> void:
	var rs: Dictionary = FlowGraph.block_rects(_gn(), n)
	var frame: Rect2 = rs["frame"]
	var pos: Vector2 = n["pos"]
	var w := FlowGraph.BLK_W
	var nid := str(n["id"])
	var sel: bool = sel_ids.has(nid)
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
	var hot: Dictionary = {}
	if _drag_node != "" and _drop_target.has("blk") and str((_drop_target["blk"] as Dictionary).get("id", "")) == nid:
		hot = _drop_target
	_draw_open(_open_rect(n), str(hot.get("kind", "")) == "open") ## 安放口：拖动中的节点悬在它上=高亮
	## 标题行（右侧=语块内最高操作等级小标）
	draw_string(ThemeDB.fallback_font, pos + Vector2(10, 18), str(n["title"]),
		HORIZONTAL_ALIGNMENT_LEFT, w - 96.0, 12, C_BLOCK_TITLE)
	var tag := _level_tag(n)
	if tag != "":
		draw_string(ThemeDB.fallback_font, pos + Vector2(w - 92.0, 18), tag,
			HORIZONTAL_ALIGNMENT_RIGHT, 84.0, 10, C_TEXT_DIM)
	## 右端口=语句后接续（头部右缘）
	_draw_shape(_port_out(n), str(n.get("out_dtype", "flow")), bool(n.get("gen_used", false)))
	for port0 in FlowGraph.block_regions(n):
		var port := str(port0)
		var r: Rect2 = (rs[port] as Dictionary)["frame"]
		var hk := str(hot.get("kind", "")) if str(hot.get("port", "")) == port else ""
		var rb := StyleBoxFlat.new()
		rb.bg_color = Color(0, 0, 0, 0.22) ## 语块=语句底色上压暗一层
		rb.border_color = C_ACCENT2 if hk != "" else C_REGION_BORDER
		rb.set_border_width_all(2 if hk != "" else 1)
		rb.set_corner_radius_all(4)
		draw_style_box(rb, r)
		draw_string(ThemeDB.fallback_font, Vector2(r.position.x + 20.0, r.position.y + 14.0),
			"语块·" + FlowGraph.region_title(n, port), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 70.0, 10, C_BLOCK_TEXT)
		_draw_ring(_start_ring(n, port), hk == "start")
		_draw_ring(_end_ring(n, port), hk == "end")
		draw_string(ThemeDB.fallback_font, Vector2(r.end.x - 42.0, r.position.y + 14.0),
			"终点", HORIZONTAL_ALIGNMENT_RIGHT, 28.0, 10, C_BLOCK_TEXT)
		if FlowGraph.block_members(nodes, nid, port).is_empty():
			draw_string(ThemeDB.fallback_font, Vector2(r.position.x + 12.0, r.position.y + FlowGraph.BLK_ROW + 20.0),
				"（空语块）节点拖到「起点」/顶部开口＝接最前，拖到「终点」＝接最后，拖到连线上＝插进那条线",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(C_TEXT_DIM, 0.8))
	_draw_slots(n, w)

## 参数槽（空缺安放参数元件——conn=左端口圆环+接续来源；value=形状字形+名称+内嵌框）。
## 【m206】语句节点的头部位=括号：槽名画成「( 条件 )」
func _draw_slots(n: Dictionary, w: float) -> void:
	var pos: Vector2 = n["pos"]
	var ps: Array = n.get("params", [])
	var is_blk := FlowGraph.is_block_node(n)
	var wedge := str(n.get("type", "")) == "q" or str(n.get("type", "")) == "cst" ## 【m208】楔形单行节点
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
		if wedge:
			## 【m210·作者 20261226】单行节点：右侧一个选取控件（查询=目录·常量=文本）；
			## 左侧不画输入口（数据源节点）；接了外供线=控件里显示来源
			var cr := _param_slot_rect(n, pi)
			var vb0 := StyleBoxFlat.new()
			vb0.bg_color = Color(0, 0, 0, 0.5)
			vb0.border_color = C_BORDER
			vb0.set_border_width_all(1)
			vb0.set_corner_radius_all(2)
			draw_style_box(vb0, cr)
			var src9: String = src_text(n, pi)
			var vt9 := ""
			if src9 != "":
				vt9 = "← %s" % src9
			elif str(n["type"]) == "q":
				vt9 = FlowGraph.query_zh(str(p.get("value", "")))
			else:
				vt9 = str(p.get("value", ""))
				if vt9.strip_edges() == "":
					vt9 = "（空）"
			draw_string(ThemeDB.fallback_font, cr.position + Vector2(4, 12), vt9,
				HORIZONTAL_ALIGNMENT_LEFT, cr.size.x - 16.0, 10, C_TRIG if src9 != "" else (C_TEXT if vt9 != "（空）" else C_TEXT_DIM))
			draw_string(ThemeDB.fallback_font, Vector2(cr.end.x - 12.0, cr.position.y + 12.0),
				"…" if str(n["type"]) == "cst" else "▾", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_TEXT_DIM)
			continue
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
				var label := ("(" + str(p["name"]) + ")") if (is_blk and pi > 0) else str(p["name"])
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
				## 输入框提示角标（右侧三点——可编辑暗示；预设/下拉/向导=下拉箭头）
				var pickable := is_preset or not chs_of(p).is_empty() or str(p.get("wizard", "")) != ""
				draw_string(ThemeDB.fallback_font, Vector2(inner.end.x - 16.0, inner.end.y - 4.0),
					"▾" if pickable else "…", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_TEXT_DIM)

## 【m206】拖动落点提示：落在连线上=那条线加粗琥珀（圆环/顶部开口的高亮在 _draw_block 里）
func _draw_drop_hint() -> void:
	if _drag_node == "" or _drop_target.is_empty():
		return
	if str(_drop_target.get("kind", "")) == "wire":
		draw_polyline(_link_geo(_drop_target), C_ACCENT2, 3.5, true)
		draw_circle(_drop_at, 5.0, C_ACCENT2)

## 节点等级小标（触发器=预设等级；操作=操作等级；语句节点=语块内最高操作等级；其余空）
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
	## 普通节点优先（后加的先命中）；语句节点=最内层优先（点到框内=选成员或内层语句）
	for i in nodes.size():
		var n: Dictionary = nodes[nodes.size() - 1 - i]
		if not FlowGraph.is_block_node(n) and _node_rect(n).has_point(p):
			return n
	var best := {}
	var best_area := INF
	for n0 in nodes:
		var n: Dictionary = n0
		if not FlowGraph.is_block_node(n):
			continue
		var rc := _node_rect(n)
		if rc.has_point(p):
			var a := rc.size.x * rc.size.y
			if a < best_area:
				best_area = a
				best = n
	return best

## 【m206】拖动落点（按下点 p、被拖节点 _drag_node）：圆环（顶部开口/起点/终点）优先，其次接续
## 连线 ±5px（数据线不算——只有接续线能插节点）；与被拖节点相连的线不算
const CANVAS_GRID := 40.0 ## 【m207·作者 20261224】画布取值=40px 网格（游戏场地取值档位沿用）——自由落点吸附

func _drop_target_at(p: Vector2) -> Dictionary:
	var ring := FlowGraph.ring_drop_target(_gn(), p, _drag_node)
	if not ring.is_empty():
		return ring
	var w := _wire_at(p, _drag_node)
	if w.is_empty():
		return {}
	var pi := int(w["pi"])
	if pi >= 0 and str(((w["dst"] as Dictionary)["params"] as Array)[pi].get("name", "")) != FlowGraph.SLOT_EXEC:
		return {}
	w["kind"] = "wire"
	return w

func _start_drag(hitn: Dictionary, p: Vector2) -> void:
	## 【m210】按下的节点已在多选集合里=保持集合并整体拖动；不在=改为只选它
	if not sel_ids.has(str(hitn["id"])):
		sel_id = str(hitn["id"])
	_drag_node = str(hitn["id"])
	_geo_excl = ""
	_drag_off = p - (hitn["pos"] as Vector2)
	_drag_moved = false
	_drop_at = p
	_drop_target = {}
	_drag_snap = {}
	for id0 in sel_ids: ## 记下各选中节点按下时的位置（整体按同一位移平移）
		var m := get_node_by_id(str(id0))
		if not m.is_empty():
			_drag_snap[str(id0)] = m["pos"]
	queue_redraw()
	selection_changed.emit(get_node_by_id(_drag_node))

## 【m210】多选拖动的一帧位移：以被拖节点为准；选中的语句节点整块平移（其语块成员随块走、
## 不再单独位移——避免双重移动），其余选中节点直接平移
func _drag_selected_to(p: Vector2) -> void:
	var n := get_node_by_id(_drag_node)
	if n.is_empty():
		return
	_move_selection((p - _drag_off) - (_drag_snap.get(_drag_node, n["pos"]) as Vector2))
	_drop_at = p

## 【m210】选中的节点整体平移 delta：每个节点的位置都从按下时的快照起算（多次移动事件不累积）；
## 选中的语句节点整块平移（相对位移=目标位−当前位），其语块成员随块走、不再单独位移
func _move_selection(delta: Vector2) -> void:
	var blks_sel: Array = []
	for id0 in sel_ids:
		var b0 := get_node_by_id(str(id0))
		if not b0.is_empty() and FlowGraph.is_block_node(b0):
			blks_sel.append(b0)
	for id1 in sel_ids:
		var m := get_node_by_id(str(id1))
		if m.is_empty():
			continue
		var owned := false
		for b1 in blks_sel:
			if b1 != m and FlowGraph.block_contains(nodes, b1, m):
				owned = true ## 成员（含嵌套的语句节点）随外层语句节点一起走——不再单独位移
				break
		if owned:
			continue
		var base: Vector2 = _drag_snap.get(str(id1), m["pos"])
		if FlowGraph.is_block_node(m):
			FlowGraph.block_shift(nodes, m, (base + delta) - (m["pos"] as Vector2))
		else:
			m["pos"] = base + delta

## 【流程 F3/m206】拖动落定：落点在顶部开口/起点圆环=接到该语块最前；终点圆环=接到最后；
## 接续连线上=插进那条线；其它位置=只是移动（不改任何线）。只点未拖=不当作落放
func _drop_node(p: Vector2) -> void:
	if _drag_node == "" or not _drag_moved:
		return
	var n := get_node_by_id(_drag_node)
	if n.is_empty():
		return
	var tgt := _drop_target_at(p)
	if tgt.is_empty():
		## 【m207·作者 20261224】空白落点=只是移动，坐标按 40px 网格取值（游戏场地取值档位
		## 沿用）；接进语块/连线的语义落点保持精确坐标不吸附。整块平移保持成员相对位
		var np: Vector2 = (p - _drag_off).snapped(Vector2(CANVAS_GRID, CANVAS_GRID))
		## 【m210】多选整体拖动：以被拖节点的吸附落点为准，其余选中节点按同一总位移落定（保持相对位置）
		_move_selection(np - (_drag_snap.get(_drag_node, n["pos"]) as Vector2))
		queue_redraw()
		return
	var kind := str(tgt.get("kind", ""))
	if kind == "open" or kind == "start":
		FlowGraph.block_insert(nodes, tgt["blk"], n, str(tgt.get("port", "")), 0)
	elif kind == "end":
		FlowGraph.set_end(nodes, tgt["blk"], n, str(tgt.get("port", "")))
	elif kind == "wire":
		FlowGraph.insert_after(nodes, tgt["src"], str(tgt.get("port", "")), n)
	else:
		return
	graph_changed.emit()

func _gui_input(event: InputEvent) -> void:
	## 【m208】鼠标事件统一从屏幕局部坐标逆变换到世界坐标（下游逻辑零改动）；
	## 中键拖动=平移画布；空地滚轮=缩放画布（作者 20261224）
	var raw_scr: Vector2 = (event as InputEventMouse).position if (event is InputEventMouse) else Vector2.ZERO ## 【m208】原始屏幕坐标（pan 用；逆变换前取）
	if event is InputEventMouseButton:
		var mb0 := event as InputEventMouseButton
		if (mb0.button_index == MOUSE_BUTTON_WHEEL_UP or mb0.button_index == MOUSE_BUTTON_WHEEL_DOWN) and mb0.pressed \
				and _drag_node == "" and _link_from == "" and _rewire.size() == 0 and not _pan_active:
			var wpt := _wv(mb0.position)
			var nz := clampf(view_zoom + (0.1 if mb0.button_index == MOUSE_BUTTON_WHEEL_UP else -0.1), 0.4, 2.5)
			if not is_equal_approx(nz, view_zoom):
				view_off = mb0.position - wpt * nz ## 缩放围绕鼠标点：鼠标下的世界点变换后仍在鼠标处
				view_zoom = nz
				_update_content_size()
				queue_redraw()
			accept_event()
			return
		mb0.position = _wv(mb0.position)
		if mb0.button_index == MOUSE_BUTTON_MIDDLE:
			if mb0.pressed:
				_commit_param_editor() ## 【m209】点外=保存并关闭（原=放弃关闭）
				_pan_active = true
				_pan_from = raw_scr ## 屏幕坐标（view_off 是屏幕空间量——pan 速率与 zoom 无关）
				_pan_off0 = view_off
			else:
				_pan_active = false
			accept_event()
			queue_redraw()
			return
		if _pan_active and not mb0.pressed:
			_pan_active = false
			return
		## 【m209·作者 20261224】点到行内编辑元件外=保存并关闭（Esc=放弃——控件自身键处理；
		## 根因：Godot 点空白不会触发 focus_exited，行内框点开后就关不掉）
		if mb0.pressed and not _param_edit.is_empty():
			_commit_param_editor()
	elif event is InputEventMouseMotion:
		var mm0 := event as InputEventMouseMotion
		if _pan_active:
			view_off = _pan_off0 + (raw_scr - _pan_from) ## 屏幕差直接加 view_off
			_update_content_size()
			queue_redraw()
			accept_event()
			return
		mm0.position = _wv(mm0.position)
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			## 【m206】圆环优先：语块起点=从它拉线；语块终点（语块已有成员）=抓住终点线重连
			var ring: Dictionary = FlowGraph.ring_drop_target(nodes, mb.position, "")
			if not ring.is_empty():
				var rb: Dictionary = ring["blk"]
				sel_id = str(rb["id"])
				if str(ring["kind"]) == "start":
					_link_from = sel_id
					_link_port = str(ring["port"])
					_link_pos = mb.position
					_drag_node = ""
					queue_redraw()
					selection_changed.emit(get_node_by_id(sel_id))
					return
				if str(ring["kind"]) == "end":
					var tail := FlowGraph.block_end(nodes, sel_id, str(ring["port"]))
					if not tail.is_empty():
						_rewire = {"to_id": sel_id, "pi": -1, "old_from": str(tail["id"]), "port": str(ring["port"])}
						_rewire_pos = mb.position
						_drag_node = ""
						queue_redraw()
						selection_changed.emit(get_node_by_id(sel_id))
						return
				if str(ring["kind"]) == "open":
					_start_drag(rb, mb.position)
					return
			_box_active = false ## 【m210】新按下=作废悬空的框选（只按未松的半截手势不留状态）
			## 【m210·作者 20261226】"连接口的交互区太小，明明光标已经进入你画的那个图形，但是依然
			## 很难点到"——端口按几何直接命中（半径 PORT_HIT≥字形外接半径≈8），且不再要求先落在
			## 节点矩形里：出口字形中心在节点右缘上，点字形外侧一半原先落空。
			## 次序（m150/m206/m209 既有优先级保留）：圆环→本节点端口→（光标下无节点/是语句节点框时）
			## 任何端口→普通节点身子（拖动·Shift=多选）→抓线→语句节点框（拖动·Shift=多选）→
			## 空白=框选起点。下层普通节点的端口不抢上层节点的身子；语句节点框让位给成员端口与框内的线
			var hitn := _hit_node(mb.position)
			var hfree: bool = hitn.is_empty() or FlowGraph.is_block_node(hitn)
			var po := _port_out_at(mb.position)
			if not po.is_empty() and (hfree or str(po["id"]) == str(hitn["id"])):
				sel_id = str(po["id"])
				_link_from = sel_id
				_link_port = ""
				_link_pos = mb.position
				_drag_node = ""
				queue_redraw()
				return
			## 【m209·作者】参数槽反向拉线：按住槽位拖出=以它为目标抓线（松在源节点右出口=连接；
			## 松在空白=取消，不动原线）；【m210】原点松手=单击（行内编辑/向导）
			## （命题嵌套左右式"不能引出连接线"的实锤修复）
			var pin := _port_in_at(mb.position)
			if not pin.is_empty() and (hfree or str((pin["n"] as Dictionary)["id"]) == str(hitn["id"])):
				var pn: Dictionary = pin["n"]
				if mb.shift_pressed:
					_select_toggle(str(pn["id"])) ## Shift+点端口=只改选择
					return
				sel_id = str(pn["id"])
				_rewire = {"to_id": str(pn["id"]), "pi": int(pin["pi"]),
					"old_from": str(((pn["params"] as Array)[int(pin["pi"])] as Dictionary).get("from", "")), "port": ""}
				_rewire_pos = mb.position
				_drag_node = ""
				queue_redraw()
				return
			if not hitn.is_empty() and not hfree:
				## 普通节点的身子优先于压在它上面的连线（点节点=拖动／Shift=多选；不会误抓线）
				if mb.shift_pressed:
					_select_toggle(str(hitn["id"])) ## 【m210·作者】Shift+左键=复数选取；点的已在选择里=取消选中
					return
				_start_drag(hitn, mb.position)
				return
			## 【m150】已有线 ±5px 命中=抓线重连（目标端固定拖源端）——语句节点框里的线照抓
			var lw := _wire_at(mb.position)
			if not lw.is_empty():
				_rewire = {"to_id": str((lw["dst"] as Dictionary)["id"]), "pi": int(lw["pi"]),
					"old_from": str((lw["src"] as Dictionary)["id"]), "port": str(lw.get("port", ""))}
				_rewire_pos = mb.position
				queue_redraw()
				return
			## 【m209·作者 20261224】双击呼出式编辑框已删——参数一律单击行内直填/选取
			## （作者实锤"双击出现放大的输入框且关不掉"＝两个入口并存且点外不关；现在只剩
			## 行内一路：单击=打开，点元件外=保存并关闭，Esc=放弃并关闭，两者均关闭元件）
			if not hitn.is_empty():
				if mb.shift_pressed:
					_select_toggle(str(hitn["id"]))
					return
				_start_drag(hitn, mb.position)
				return
			## 【m210·作者】空白按下=框选起点：拖出=框选节点；原点松开=单击空白=清选；
			## Shift=追加到现有选择（不先清选——否则 Shift+框选会丢掉已选的）
			_box_active = true
			_box_drag = false
			_box_from = mb.position
			_box_to = mb.position
			_box_add = mb.shift_pressed
			return
		else:
			## 【m210】框选落定：拖出过=选中框内节点（语句节点按其头部判）；否则=单击空白=清选
			if _box_active:
				_box_active = false
				if _box_drag:
					_box_finish()
				elif not _box_add:
					sel_id = ""
				_box_drag = false
				queue_redraw()
				return
			if _link_from != "":
				## 松开：命中某输入端口=连接（形状校验内含于 try_connect；【m210】按端口几何直接命中）
				## 【流程 F1】conn 槽（接续）与 value 槽（外供）都可作落点
				var done := false
				var pin2 := _port_in_at(mb.position)
				if not pin2.is_empty() and str((pin2["n"] as Dictionary)["id"]) != _link_from:
					done = try_connect(_link_from, str((pin2["n"] as Dictionary)["id"]), int(pin2["pi"]), _link_port)
				if not done and _link_port == "":
					## 【m206】落在「语块终点」圆环上=它成为该语块末位
					var er := _end_ring_at(mb.position)
					if not er.is_empty():
						connect_end(_link_from, str((er["blk"] as Dictionary)["id"]), str(er["port"]))
				_link_from = ""
				_link_port = ""
			elif _rewire.size() > 0:
				if int(_rewire["pi"]) < 0:
					## 【m206】终点线重连：落到某节点右侧出口=它成为末位；落在空白=末位成员离开语块
					var done3 := false
					var po3 := _port_out_at(mb.position)
					if not po3.is_empty() and str(po3["id"]) != str(_rewire["to_id"]):
						var blk3 := get_node_by_id(str(_rewire["to_id"]))
						if not blk3.is_empty() and FlowGraph.set_end(nodes, blk3, po3, str(_rewire["port"])):
							done3 = true
					if not done3:
						var tail3 := get_node_by_id(str(_rewire["old_from"]))
						if not tail3.is_empty():
							FlowGraph.detach_node(nodes, tail3)
					graph_changed.emit()
				else:
					## 【m150】重连落定：命中右端口=新源（try_connect 形状校验）；命中空白=断开
					## （作者令：重连/断开两种落定）——只改这一条线，别处不接
					var done2 := false
					var po2 := _port_out_at(mb.position)
					if not po2.is_empty() and str(po2["id"]) != str(_rewire["to_id"]):
						done2 = try_connect(str(po2["id"]), str(_rewire["to_id"]), int(_rewire["pi"]), str(_rewire.get("port", "")))
					if not done2 and str(_rewire.get("old_from", "")) != "":
						unlink(str(_rewire["to_id"]), int(_rewire["pi"]))
					## 【m209】反向拉线（原无线）松在空白=取消，不误删
					elif not done2 and str(_rewire.get("old_from", "")) == "" \
							and mb.position.distance_to(_rewire_pos) <= 10.0:
						## 按下参数槽后原点松手=单击（位移未超 10px）→打开行内编辑——
						## （按下已被反向拉线分支接管，单击开编辑在此补路，否则行内编辑永不到达）
						var hn9 := get_node_by_id(str(_rewire["to_id"]))
						if not hn9.is_empty():
							_open_param_editor(hn9, int(_rewire["pi"]))
				_rewire = {}
			else:
				_drop_node(mb.position)
				if not _drag_moved: ## 【m208·作者 20261224】单击 value 形参槽=行内直接编辑（像普通输入框那样填写·去双击）；预设槽=选框；choices=下拉；接了外供线的槽不打开
					var hn := get_node_by_id(_drag_node)
					if not hn.is_empty():
						var ps9: Array = hn.get("params", [])
						for pi9 in ps9.size():
							var p9: Dictionary = ps9[pi9]
							if str(p9.get("kind", "")) != "conn" and str(p9.get("from", "")) == "" and _param_slot_rect(hn, pi9).has_point(mb.position):
								_open_param_editor(hn, pi9)
								break
			_drag_node = ""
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
			var lw2 := _wire_at(rb.position)
			if not lw2.is_empty():
				unlink(str((lw2["dst"] as Dictionary)["id"]), int(lw2["pi"]), str(lw2.get("region", "")))
		else:
			_cut_active = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _box_active: ## 【m210】框选拖动（位移超 4px 才算拖出——否则松开=单击空白）
			_box_to = mm.position
			if not _box_drag and _box_to.distance_to(_box_from) > 4.0:
				_box_drag = true
			queue_redraw()
		elif _link_from != "":
			_link_pos = mm.position
			queue_redraw()
		elif _rewire.size() > 0:
			_rewire_pos = mm.position
			queue_redraw()
		elif _drag_node != "":
			if not get_node_by_id(_drag_node).is_empty():
				_drag_moved = true
				_drag_selected_to(mm.position) ## 【m210】选中的节点整体平移（语句节点整块走）
				_drop_target = _drop_target_at(_drop_at)
				queue_redraw()
		elif _cut_active:
			_cut_segment(_cut_last, mm.position) ## 手势段段相交检测
			_cut_last = mm.position
			if _cut_last.distance_to(_cut_from) > 6.0:
				_cut_moved = true

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _drag_node != "":
		_drop_node(_drop_at) ## 拖出画布=按最后位置落定（不留半路）
		_drag_node = ""
		_drop_target = {}
		queue_redraw()

## 【m165 A12 v2】节点内形参输入框：双击 value 槽=LineEdit 覆盖槽位，
## 提交（回车/失焦）写回参数值并清除外供线（输入框优先）；Esc=取消。
## 槽的"选取控件"矩形（行内编辑控件与绘制共用）：单行节点=行右侧的控件位；其余=整行内框
func _param_slot_rect(n: Dictionary, pi: int) -> Rect2:
	var w := _node_w(n)
	if FlowGraph.is_line_node(n):
		var np: Vector2 = n["pos"]
		return Rect2(np.x + w - FlowGraph.LINE_CTRL_W - FlowGraph.LINE_CTRL_R, np.y + 4.0, FlowGraph.LINE_CTRL_W, FlowGraph.LINE_H - 8.0)
	return Rect2((n["pos"] as Vector2).x + 12.0, (n["pos"] as Vector2).y + 30.0 + pi * 20.0, w - 24.0, 16.0)

## 行内编辑控件在槽矩形内的落位（普通槽=名称之后的值框；单行节点=整个控件位）
func _edit_rect(n: Dictionary, sr: Rect2) -> Rect2:
	if FlowGraph.is_line_node(n):
		return Rect2(sr.position, sr.size)
	return Rect2(sr.position + Vector2(82.0, 1.0), Vector2(sr.size.x - 92.0, sr.size.y - 2.0))

func chs_of(p: Dictionary) -> Array:
	return p.get("choices", []) if typeof(p.get("choices", [])) == TYPE_ARRAY else []

## 【m210】向导回写：长目录的选定值写回槽（手改清线——与行内输入同规矩）
func apply_param_pick(node_id: String, pi: int, value: String) -> void:
	var n := get_node_by_id(node_id)
	if n.is_empty() or pi >= (n["params"] as Array).size():
		return
	var p: Dictionary = n["params"][pi]
	p["value"] = value
	p["from"] = ""
	p["from_port"] = ""
	queue_redraw()
	graph_changed.emit()

## 【m210】选择器向导回写：选择器节点=种类/条件/类型分写三槽；其它节点的「角色选择器」槽=整段文本
func apply_selector_pick(node_id: String, pi: int, key: String, cond: String, extra: String) -> void:
	var n := get_node_by_id(node_id)
	if n.is_empty() or pi >= (n["params"] as Array).size():
		return
	var ps: Array = n["params"]
	if str(n.get("type", "")) == "tsel":
		(ps[0] as Dictionary)["value"] = key
		(ps[0] as Dictionary)["from"] = ""
		if ps.size() > 1:
			(ps[1] as Dictionary)["value"] = cond
		if ps.size() > 2:
			(ps[2] as Dictionary)["value"] = extra
	else:
		(ps[pi] as Dictionary)["value"] = FlowGraph.selector_text(key, cond, extra)
		(ps[pi] as Dictionary)["from"] = ""
		(ps[pi] as Dictionary)["from_port"] = ""
	queue_redraw()
	graph_changed.emit()

func _open_param_editor(n: Dictionary, pi: int) -> void:
	if pi >= (n["params"] as Array).size():
		return
	var p: Dictionary = n["params"][pi]
	if str(n["type"]) == "trig" and str(p["name"]) == FlowGraph.SLOT_PRESET:
		_open_preset_menu(n)
		return
	var wz := str(p.get("wizard", ""))
	if wz != "" and wizard_requested.get_connections().size() > 0:
		## 【m210·作者 20261226】"下拉选框把太多的选项都放在了一起，有时甚至超出屏幕"——
		## 长目录（查询/选择器/参数目录）交给编辑器层的向导窗口（分类+介绍+搜索）
		_close_param_editor(true)
		_last_wizard = {"id": str(n["id"]), "pi": pi, "kind": wz}
		wizard_requested.emit(str(n["id"]), pi, wz)
		return
	_close_param_editor(true)
	var chs: Array = chs_of(p)
	if not chs.is_empty():
		## 【m208·作者 20261224】列式比较/列表选取=下拉选框（板05「输入形参在节点内提供选框」）
		var ob := OptionButton.new()
		var cur := str(p.get("value", ""))
		var sel_i := -1
		for ci in chs.size():
			var it0: Array = chs[ci] if typeof(chs[ci]) == TYPE_ARRAY else [str(chs[ci]), str(chs[ci])]
			var ck := str(it0[0]) ## 【m209】choices 支持双列：显示中文名、提交键（单列照旧）
			var cz := str(it0[1]) if it0.size() > 1 else ck
			ob.add_item(cz)
			ob.set_item_metadata(ci, ck)
			if ck == cur:
				sel_i = ci
		ob.selected = sel_i
		var sr3 := _edit_rect(n, _param_slot_rect(n, pi))
		ob.position = _sv(sr3.position)
		ob.size = Vector2(sr3.size.x * view_zoom, sr3.size.y * view_zoom)
		ob.add_theme_font_size_override("font_size", 10)
		add_child(ob)
		_param_edit = {"le": ob, "id": str(n["id"]), "pi": pi}
		ob.item_selected.connect(func(_i: int): _commit_param_editor())
		ob.show_popup()
		queue_redraw()
		return
	var le := LineEdit.new()
	le.text = str(p.get("value", ""))
	var sr := _edit_rect(n, _param_slot_rect(n, pi))
	le.position = _sv(sr.position) ## 【m208】控件=屏幕坐标（世界点过视图变换）
	le.size = Vector2(sr.size.x * view_zoom, sr.size.y * view_zoom)
	le.add_theme_font_size_override("font_size", 10)
	le.tooltip_text = str(p.get("hint", ""))
	add_child(le)
	_param_edit = {"le": le, "id": str(n["id"]), "pi": pi}
	## 【m209】闭包校验"自己还是活动编辑器"——旧框排队释放期间仍持有焦点，
	## 新框 grab_focus 抢焦点触发旧框 focus_exited→过期闭包会把新编辑器当场提交关掉
	## （BD1a/BD2e 实锤；MR 无旧框不复现）
	le.text_submitted.connect(func(_t: String):
		if _param_edit.get("le", null) == le:
			_commit_param_editor())
	le.focus_exited.connect(func():
		if _param_edit.get("le", null) == le:
			_commit_param_editor())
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

## 【m208】行内控件的当前值（LineEdit=text；OptionButton=选中项 metadata）
func _ctl_text(ctl: Control) -> String:
	var le := ctl as LineEdit
	if le != null:
		return le.text
	var ob := ctl as OptionButton
	if ob != null and ob.selected >= 0:
		return str(ob.get_item_metadata(ob.selected))
	return ""

func _commit_param_editor() -> void:
	if _param_edit.is_empty():
		return
	var le: Control = _param_edit["le"]
	var n := get_node_by_id(str(_param_edit["id"]))
	if not n.is_empty():
		var ps: Array = n["params"]
		var pi: int = int(_param_edit["pi"])
		if pi < ps.size():
			var p: Dictionary = ps[pi]
			p["value"] = _ctl_text(le) ## 【m209·实锤】OptionButton 提交选中项的键（此前 le.text=显示中文名——下拉选"角色位置x"存进去的就是中文名，表达式求值必败=作者"键入正常参数不成功"根因）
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
	var le: Control = _param_edit["le"]
	_param_edit = {} ## 先清状态防 focus_exited 递归
	if apply:
		_commit_param_editor()
	else:
		le.queue_free()
		queue_redraw()

## 【m210·作者 20261226】Shift+左键：未选=加入选择；已选=取消选中
func _select_toggle(id: String) -> void:
	if sel_ids.has(id):
		sel_ids.erase(id)
	else:
		sel_ids.append(id)
	_sel_notify()

## 【m210】框选落定：选中与框相交的节点（语句节点按其头部判——外框包着成员，整框相交太容易误选）
func _box_finish() -> void:
	var br := Rect2(_box_from, _box_to - _box_from).abs()
	var hit_ids: Array = []
	for n0 in nodes:
		var n: Dictionary = n0
		var rc: Rect2 = (FlowGraph.block_rects(nodes, n)["head"] as Rect2) if FlowGraph.is_block_node(n) else _node_rect(n)
		if br.intersects(rc):
			hit_ids.append(str(n["id"]))
	if _box_add:
		for id0 in hit_ids:
			if not sel_ids.has(id0):
				sel_ids.append(id0)
	else:
		sel_ids = hit_ids
	_sel_notify()
