class_name FlowGraph
extends RefCounted
## =============================================================
## 【流程系统 F1·作者批复 20261214（批复 8/10）】节点图 ↔ 脚本
## "penpot 草稿和实现案都有说的……现在直接在这上面改就是了""一脚本一文件（同意）"
## → **一张图=一个脚本**：逻辑工作区现有节点图原地改造（不多开界面），文件存图。
## 节点=纯字典（编辑器 node_graph.gd 持有同一份数组并负责绘制/交互；本类只管语义）：
##   {id, type: trig|func|prop|tsel|flow|blk, title, top_open, pos: Vector2,
##    out_dtype, gen_used, func_op?, blk_kind?,
##    params:[{name, kind: conn|value, value, from, from_port, dtype, gen_used, hint, dflt}]}
## 节点语义（v2·05 板05：触发器的信号→命题嵌套→目标选择器→流程）：
##   trig  触发器节点：params[0]=「预设」值槽；其后=该预设的形参槽（PresetTriggers）
##   func  操作节点：params[0]=「接续」连接槽（流程形）；其后=该操作的形参槽（FlowSignature）
##   prop  命题嵌套：左式/比较/右式 → 输出一条命题文本（三角）
##   tsel  目标选择器：选择器 → 输出选择器文本（日字=列表）
##   flow  流程块（旧）：接续直通（F1 占位——保留兼容既有文件）
##   blk   【流程 F3】代码块（if/for）：顶部开口的容器——块内操作节点=块体
## 连线两种：
##   接续链（流程形·圆）：节点右侧出口 → 下一个节点「接续」槽的 from（一对一）
##   数据线（按形状）：形参槽 from=提供者节点 → 取提供者输出值（"需外部提供→向左拉曲线"）
## 【流程 F3 20261217·代码块（作者批复"有分支或代码块（if/for）→顶部开口"）】
##   块体成员=块内的操作节点（或嵌套的块），靠链接定成员、不靠坐标：
##     块体首节点的「接续」槽 from=块 id 且 from_port="body"（if 的「则」/for 的循环体）
##     或 "else"（if 的「否则」）；其后成员按普通接续链相连（from_port 留空）。
##     块自己的右侧出口（from_port 留空）=块后接续。
##   顶部开口=安放口：把操作节点拖进块的开口/块体区域=收入块内（block_drop_target →
##   block_insert）；拖出块外=移出（block_extract）；block_layout 把成员排进嵌套框
##   （边距为实现取值；顶部开口=设计稿 24×8——见代码块几何节注）。
## =============================================================
const SLOT_EXEC := "接续"
const SLOT_PRESET := "预设"
const SLOT_LEFT := "左式"
const SLOT_CMP := "比较"
const SLOT_RIGHT := "右式"
const SLOT_SEL := "选择器"
const DEFAULT_PRESET := ""     ## 新触发器节点默认留空（留空=false·不触发——批复 1）
const STEP_X := 300.0
const START_POS := Vector2(40.0, 70.0)

## —— 代码块几何（节点图绘制/拖放判定/自动排版共用）——
## 顶部开口=Penpot「新UI构思 v2 批复版」页·板 v2·05 的流程节点：顶边正中 24×8 的口
## （底 #3a1420·边 #b50321）。块内嵌套框的边距（外 14 内 9）是实现取值——设计稿里的
## 「嵌套框外 14 内 9」是命题嵌套节点里嵌套口的字形（外框 14×14+内框 9×9），不是容器边距。
const NODE_W := 263.0           ## func/trig/prop/flow 节点宽
const BLK_W := 309.0            ## 14 + 9 + 263 + 9 + 14
const BLK_PAD_OUT := 14.0
const BLK_PAD_IN := 9.0
const BLK_HEAD := 30.0          ## 标题行
const BLK_ROW := 20.0           ## 槽行 / 区域标题行
const BLK_GAP := 12.0           ## 块内相邻节点间距
const BLK_EMPTY := 30.0         ## 空区域（提示文字）高度
const BLK_OPEN_W := 24.0        ## 顶部开口宽度（设计稿）
const BLK_OPEN_H := 8.0         ## 顶部开口深度（设计稿）
const PORT_BODY := FlowScript.BODY_THEN
const PORT_ELSE := FlowScript.BODY_ELSE
const BLOCK_PORTS := [FlowScript.BODY_THEN, FlowScript.BODY_ELSE]
const PORT_ZH := {FlowScript.BODY_THEN: "则", FlowScript.BODY_ELSE: "否则"}
const REGION_ZH_IF := {FlowScript.BODY_THEN: "则（条件成立）", FlowScript.BODY_ELSE: "否则"}
const REGION_ZH_FOR := {FlowScript.BODY_THEN: "循环体"}
const LOOP_VAR := "i"           ## 计次循环变量名
const LOOP_CAP := 256           ## 计次循环上限（防 0 帧/死循环——性能红线）

const TYPE_TITLE := {
	"trig": "触发器的信号", "prop": "命题嵌套",
	"tsel": "目标选择器", "flow": "流程",
}

static func _slot_dict(spec: Dictionary, keep: Dictionary) -> Dictionary:
	var pn := str(spec.get("name", "参数"))
	var dflt := str(spec.get("dflt", ""))
	return {"name": pn, "kind": "value", "value": str(keep.get(pn, dflt)), "from": "", "from_port": "",
		"dtype": FlowSignature.dtype_of(spec), "hint": str(spec.get("hint", "")), "dflt": dflt}

## 触发器节点参数槽：预设 + 该预设的形参（换预设时按形参名保留已填值）
static func trig_params(preset: String, keep: Dictionary = {}) -> Array:
	var ps: Array = [{"name": SLOT_PRESET, "kind": "value", "value": preset, "from": "", "from_port": "", "dtype": "str",
		"hint": "预设触发器（双击选择；留空=false 不触发）", "dflt": preset}]
	for spec in PresetTriggers.params_of(preset):
		ps.append(_slot_dict(spec, keep))
	return ps

## 操作节点参数槽：接续 + 该操作的形参
static func func_params(op: String, keep: Dictionary = {}) -> Array:
	var ps: Array = [{"name": SLOT_EXEC, "kind": "conn", "value": "", "from": "", "from_port": "", "dtype": "flow",
		"hint": "接续：上游节点右侧出口→本槽（触发器→操作→操作）", "dflt": ""}]
	for spec in FlowSignature.params_of(op):
		ps.append(_slot_dict(spec, keep))
	return ps

static func prop_params() -> Array:
	return [
		{"name": SLOT_LEFT, "kind": "value", "value": "", "from": "", "from_port": "", "dtype": "any", "hint": "左操作数/命题（可拉线）", "dflt": ""},
		{"name": SLOT_CMP, "kind": "value", "value": ">=", "from": "", "from_port": "", "dtype": "str", "hint": "比较：>= > <= < == !=；组合：&& ||", "dflt": ">="},
		{"name": SLOT_RIGHT, "kind": "value", "value": "", "from": "", "from_port": "", "dtype": "any", "hint": "右操作数/命题（可拉线）", "dflt": ""},
	]

static func tsel_params() -> Array:
	return [{"name": SLOT_SEL, "kind": "value", "value": "closest()", "from": "", "from_port": "", "dtype": "str",
		"hint": "self/player/enemy/enemies()/boss()/closest()/farthest()/iterate(命题)/getallenemy()/getenemy(命题)", "dflt": "closest()"}]

static func flow_params() -> Array:
	return [{"name": SLOT_EXEC, "kind": "conn", "value": "", "from": "", "from_port": "", "dtype": "flow",
		"hint": "接续（流程块=直通；分支/循环请用代码块 if/for）", "dflt": ""}]

## 代码块参数槽：接续 + 该块的头部位（if=条件 / for=遍历）
static func blk_params(kind: String, keep: Dictionary = {}) -> Array:
	var ps: Array = [{"name": SLOT_EXEC, "kind": "conn", "value": "", "from": "", "from_port": "", "dtype": "flow",
		"hint": "接续：上游节点右侧出口→本块（块前）", "dflt": ""}]
	for spec in FlowSignature.params_of(kind):
		ps.append(_slot_dict(spec, keep))
	return ps

## 新建节点（全套缺省槽；type=blk 时 kind=if/for）
static func make_node(type: String, pos: Vector2, id: String, kind := "if") -> Dictionary:
	var n := {"id": id, "type": type, "title": str(TYPE_TITLE.get(type, type)),
		"top_open": type == "flow", "pos": pos, "params": [], "out_dtype": "flow"}
	match type:
		"trig":
			n["params"] = trig_params(DEFAULT_PRESET)
		"func":
			n["func_op"] = ""
			n["params"] = func_params("")
		"prop":
			n["params"] = prop_params()
			n["out_dtype"] = "prop"
		"tsel":
			n["params"] = tsel_params()
			n["out_dtype"] = "list"
		"flow":
			n["params"] = flow_params()
		"blk":
			n["blk_kind"] = kind if kind == "for" else "if"
			n["params"] = blk_params(str(n["blk_kind"]))
			n["title"] = blk_title(str(n["blk_kind"]))
			n["top_open"] = true
	return n

static func make_block(pos: Vector2, id: String, kind := "if") -> Dictionary:
	return make_node("blk", pos, id, kind)

static func is_block_node(n: Dictionary) -> bool:
	return str(n.get("type", "")) == "blk"

static func block_kind_of(n: Dictionary) -> String:
	if not is_block_node(n):
		return ""
	return "for" if str(n.get("blk_kind", "if")) == "for" else "if"

static func blk_title(kind: String) -> String:
	return "循环（for）" if kind == "for" else "如果（if）"

## 换块类型（保留块前接续与块体链接；头部位按新类型重建）；
## if→for：原「否则」链松开（for 没有这个口——成员留在画布上）
static func set_block_kind(nodes: Array, n: Dictionary, kind: String) -> void:
	if not is_block_node(n):
		return
	var new_kind := "for" if kind == "for" else "if"
	if new_kind == "for" and block_kind_of(n) == "if":
		release_port(nodes, n, PORT_ELSE)
	var old := _p0(n)
	n["blk_kind"] = new_kind
	n["params"] = blk_params(new_kind)
	if not old.is_empty():
		var p0: Dictionary = n["params"][0]
		p0["from"] = str(old.get("from", ""))
		p0["from_port"] = str(old.get("from_port", ""))
	n["title"] = blk_title(new_kind)

## 块的区域表（if=body+else / for=body）
static func block_regions(blk: Dictionary) -> Array:
	return [PORT_BODY, PORT_ELSE] if block_kind_of(blk) == "if" else [PORT_BODY]

static func region_title(blk: Dictionary, port: String) -> String:
	if block_kind_of(blk) == "for":
		return str(REGION_ZH_FOR.get(port, port))
	return str(REGION_ZH_IF.get(port, port))

## —— 读写节点语义字段 ——
static func preset_of(n: Dictionary) -> String:
	var ps: Array = n.get("params", [])
	if str(n.get("type", "")) != "trig" or ps.is_empty():
		return ""
	return str((ps[0] as Dictionary).get("value", ""))

## 换预设：保留同名形参的已填值；标题随预设含义
static func set_preset(n: Dictionary, preset: String) -> void:
	var keep := {}
	for p in n.get("params", []):
		if str((p as Dictionary).get("name", "")) not in [SLOT_PRESET]:
			keep[str((p as Dictionary).get("name", ""))] = str((p as Dictionary).get("value", ""))
	n["params"] = trig_params(preset.strip_edges().to_lower(), keep)
	n["title"] = trig_title(preset)

static func trig_title(preset: String) -> String:
	if preset.strip_edges() == "":
		return "触发器的信号（留空·不触发）"
	return "触发器：" + preset

## 设操作：保留同名形参的已填值
static func set_op(n: Dictionary, op: String) -> void:
	var keep := {}
	for p in n.get("params", []):
		var pn := str((p as Dictionary).get("name", ""))
		if pn != SLOT_EXEC:
			keep[pn] = str((p as Dictionary).get("value", ""))
	n["func_op"] = op
	n["params"] = func_params(op.strip_edges().to_lower(), keep)
	n["title"] = op_title(op)

static func op_title(op: String) -> String:
	return "操作：" + (op if op.strip_edges() != "" else "（未选操作）")

## 提供者节点的输出值（数据线取值；非提供者=""）
static func out_value(n: Dictionary) -> String:
	match str(n.get("type", "")):
		"prop":
			var vals: Array = []
			for p in n.get("params", []):
				vals.append(str((p as Dictionary).get("value", "")).strip_edges())
			return "%s %s %s" % [vals[0], vals[1], vals[2]]
		"tsel":
			var ps: Array = n.get("params", [])
			return str((ps[0] as Dictionary).get("value", "")).strip_edges() if not ps.is_empty() else ""
	return ""

## 人读节点名（检查消息用——点名是哪个节点；_path/_chain_i 由 compile 写入）
static func label(n: Dictionary) -> String:
	var path := str(n.get("_path", ""))
	match str(n.get("type", "")):
		"trig":
			return "触发器节点「%s」" % (preset_of(n) if preset_of(n) != "" else "留空")
		"func":
			var chain_i := int(n.get("_chain_i", 0))
			var nm := "%s操作节点 %d「%s」" % [path, chain_i, str(n.get("func_op", ""))] if chain_i > 0 else "操作节点「%s」" % str(n.get("func_op", ""))
			return nm
		"blk":
			var bi := int(n.get("_chain_i", 0))
			return "%s代码块 %d「%s」" % [path, bi, FlowScript.block_zh(block_kind_of(n))] if bi > 0 else "代码块「%s」" % FlowScript.block_zh(block_kind_of(n))
		_:
			return "节点「%s」" % str(n.get("title", n.get("type", "")))

## =============================================================
## 链接基础：索引 / 首槽 / 后继 / 成员
## =============================================================
static func _index(nodes: Array) -> Dictionary:
	var by_id := {}
	for n0 in nodes:
		var n: Dictionary = n0
		by_id[str(n.get("id", ""))] = n
	return by_id

## 首槽（接续槽；无槽=空字典）
static func _p0(n: Dictionary) -> Dictionary:
	var ps: Array = n.get("params", [])
	return (ps[0] as Dictionary) if not ps.is_empty() else {}

static func slot_from(n: Dictionary) -> String:
	return str(_p0(n).get("from", ""))

static func slot_port(n: Dictionary) -> String:
	return str(_p0(n).get("from_port", ""))

## 某节点某出口的直接下游（from_port 匹配；port=""=主出口/块后）
static func successors(nodes: Array, src_id: String, port := "") -> Array:
	var out: Array = []
	for n0 in nodes:
		var p0 := _p0(n0)
		if str(p0.get("from", "")) == src_id and str(p0.get("from_port", "")) == port:
			out.append(n0)
	return out

## 块某区域的成员链（有序：首节点接续自块出口 port；其后按普通接续链）
static func block_members(nodes: Array, blk_id: String, port: String) -> Array:
	var out: Array = []
	var heads := successors(nodes, blk_id, port)
	if heads.is_empty():
		return out
	var cur: Dictionary = heads[0]
	var guard := nodes.size() + 1
	while not cur.is_empty() and guard > 0:
		guard -= 1
		out.append(cur)
		var nxt := successors(nodes, str(cur.get("id", "")), "")
		cur = (nxt[0] as Dictionary) if not nxt.is_empty() else {}
	return out

## 节点的块归属（空=不在任何块里）：{"blk": 块节点, "port": "body"/"else", "index": 链内序}
static func membership(nodes: Array, n: Dictionary) -> Dictionary:
	var by_id := _index(nodes)
	var guard := nodes.size() + 1
	var cur: Dictionary = n
	while not cur.is_empty() and guard > 0:
		guard -= 1
		var p0 := _p0(cur)
		var f := str(p0.get("from", ""))
		var fp := str(p0.get("from_port", ""))
		if f == "":
			return {}
		if fp != "":
			var src: Dictionary = by_id.get(f, {})
			if not src.is_empty() and is_block_node(src):
				var idx := 0
				for m in block_members(nodes, f, fp):
					if str(m.get("id", "")) == str(cur.get("id", "")):
						break
					idx += 1
				return {"blk": src, "port": fp, "index": idx}
			return {}
		cur = by_id.get(f, {} as Dictionary)
	return {}

## 把节点从它所在的链接中抽出（块体链或主链）：其下游接到它的上游（链不断）
static func extract_node(nodes: Array, n: Dictionary) -> void:
	var p0 := _p0(n)
	var f := str(p0.get("from", ""))
	var fp := str(p0.get("from_port", ""))
	if f == "":
		return
	var nid := str(n.get("id", ""))
	for m0 in successors(nodes, nid, ""):
		var mp := _p0(m0)
		mp["from"] = f
		mp["from_port"] = fp
	p0["from"] = ""
	p0["from_port"] = ""

## 把节点收进块的某区域（先抽出原位；index=链内插入位，越界钳制；返回实际插入位）
static func block_insert(nodes: Array, blk: Dictionary, n: Dictionary, port: String, index := -1) -> int:
	if not is_block_node(blk) or is_same(blk, n):
		return -1
	if is_block_node(n) and block_contains(nodes, n, blk):
		return -1 ## 不能把块放进自己的后代
	if not block_regions(blk).has(port):
		port = PORT_BODY
	extract_node(nodes, n)
	var chain := block_members(nodes, str(blk.get("id", "")), port)
	var idx := chain.size() if index < 0 else clampi(index, 0, chain.size())
	var p0 := _p0(n)
	if idx <= 0:
		p0["from"] = str(blk.get("id", ""))
		p0["from_port"] = port
		if not chain.is_empty():
			var h0 := _p0(chain[0])
			h0["from"] = str(n.get("id", ""))
			h0["from_port"] = ""
	else:
		var prev: Dictionary = chain[idx - 1]
		p0["from"] = str(prev.get("id", ""))
		p0["from_port"] = ""
		if idx < chain.size():
			var nx := _p0(chain[idx])
			nx["from"] = str(n.get("id", ""))
			nx["from_port"] = ""
	return idx

## 按纵坐标重排块某区域的成员链（块内拖动换序）
static func block_reorder(nodes: Array, blk: Dictionary, port: String) -> void:
	var chain := block_members(nodes, str(blk.get("id", "")), port)
	if chain.size() < 2:
		return
	var sorted := chain.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary): return (a["pos"] as Vector2).y < (b["pos"] as Vector2).y)
	var prev_id := str(blk.get("id", ""))
	var prev_port := port
	for m in sorted:
		var p0 := _p0(m)
		p0["from"] = prev_id
		p0["from_port"] = prev_port
		prev_id = str(m.get("id", ""))
		prev_port = ""

## n 是否在 blk 的块体内（任意深度）
static func block_contains(nodes: Array, blk: Dictionary, n: Dictionary) -> bool:
	for port in block_regions(blk):
		for m in block_members(nodes, str(blk.get("id", "")), port):
			if str(m.get("id", "")) == str(n.get("id", "")):
				return true
			if is_block_node(m) and block_contains(nodes, m, n):
				return true
	return false

## 松开块某区域的成员链（首节点接续清空；成员之间保持相连，留在画布上）
static func release_port(nodes: Array, blk: Dictionary, port: String) -> void:
	var chain := block_members(nodes, str(blk.get("id", "")), port)
	if not chain.is_empty():
		var h := _p0(chain[0])
		h["from"] = ""
		h["from_port"] = ""

## 松开块的全部成员（删块时用；块后下游的接续由调用方按常规清）
static func block_release(nodes: Array, blk: Dictionary) -> void:
	for port in block_regions(blk):
		release_port(nodes, blk, port)

## =============================================================
## 几何：节点尺寸 / 块区域矩形 / 自动排版 / 拖放落点
## =============================================================
## 节点宽（代码块=嵌套框内最宽成员 + 两侧「外 14 内 9」——嵌套块更宽，块随嵌套变宽；
## _depth 防坏链接成环）
static func node_w(n: Dictionary, nodes: Array = [], _depth := 0) -> float:
	if not is_block_node(n):
		return 226.0 if str(n.get("type", "")) == "tsel" else NODE_W
	if nodes.is_empty() or _depth > 16:
		return BLK_W
	var inner := NODE_W
	for port in block_regions(n):
		for m in block_members(nodes, str(n.get("id", "")), port):
			inner = maxf(inner, node_w(m, nodes, _depth + 1))
	return inner + (BLK_PAD_OUT + BLK_PAD_IN) * 2.0

## 普通节点高（标题行 30 + 槽行 20×n；旧 flow 块的顶部开口加 14——与 node_graph 一致）
static func plain_h(n: Dictionary) -> float:
	var ps: Array = n.get("params", [])
	return 30.0 + ps.size() * 20.0 + (14.0 if (bool(n.get("top_open", false)) and not is_block_node(n)) else 0.0)

## 节点高（代码块=按块内成员自适应；_depth 防坏链接成环）
static func node_h(n: Dictionary, nodes: Array = [], _depth := 0) -> float:
	if not is_block_node(n) or nodes.is_empty() or _depth > 16:
		return plain_h(n)
	var h := BLK_HEAD + BLK_ROW * (n.get("params", []) as Array).size()
	for port in block_regions(n):
		h += BLK_ROW
		var chain := block_members(nodes, str(n.get("id", "")), port)
		if chain.is_empty():
			h += BLK_EMPTY
			continue
		for m in chain:
			h += node_h(m, nodes, _depth + 1) + BLK_GAP
	return h + BLK_PAD_OUT

## 块的区域矩形：{"frame", "body", "else", "open"}（open=顶部开口；无 else 区域=零矩形）
static func block_rects(nodes: Array, blk: Dictionary) -> Dictionary:
	var pos: Vector2 = blk.get("pos", Vector2.ZERO)
	var w := node_w(blk, nodes)
	var h := node_h(blk, nodes)
	var y := pos.y + BLK_HEAD + BLK_ROW * (blk.get("params", []) as Array).size()
	var x0 := pos.x + BLK_PAD_OUT
	var iw := w - BLK_PAD_OUT * 2.0
	var out := {"frame": Rect2(pos, Vector2(w, h)), "body": Rect2(), "else": Rect2(),
		"open": Rect2(pos.x + w / 2.0 - BLK_OPEN_W / 2.0, pos.y - BLK_OPEN_H / 2.0, BLK_OPEN_W, BLK_OPEN_H * 2.0)}
	for port in block_regions(blk):
		var rh := BLK_ROW
		var chain := block_members(nodes, str(blk.get("id", "")), port)
		if chain.is_empty():
			rh += BLK_EMPTY
		else:
			for m in chain:
				rh += node_h(m, nodes) + BLK_GAP
		out[port] = Rect2(x0, y, iw, rh)
		y += rh
	return out

## 自动排版：把块内成员排进嵌套框（x=外 14+内 9；y 按链序）；嵌套块递归
static func block_layout(nodes: Array, blk: Dictionary, _depth := 0) -> void:
	if _depth > 16:
		return
	var pos: Vector2 = blk.get("pos", Vector2.ZERO)
	var x := pos.x + BLK_PAD_OUT + BLK_PAD_IN
	var y := pos.y + BLK_HEAD + BLK_ROW * (blk.get("params", []) as Array).size()
	for port in block_regions(blk):
		y += BLK_ROW
		var chain := block_members(nodes, str(blk.get("id", "")), port)
		if chain.is_empty():
			y += BLK_EMPTY
			continue
		for m in chain:
			m["pos"] = Vector2(x, y)
			if is_block_node(m):
				block_layout(nodes, m, _depth + 1)
			y += node_h(m, nodes) + BLK_GAP

## 整块平移（成员随动；嵌套递归）
static func block_shift(nodes: Array, blk: Dictionary, delta: Vector2, _depth := 0) -> void:
	if _depth > 16:
		return
	blk["pos"] = (blk.get("pos", Vector2.ZERO) as Vector2) + delta
	for port in block_regions(blk):
		for m in block_members(nodes, str(blk.get("id", "")), port):
			if is_block_node(m):
				block_shift(nodes, m, delta, _depth + 1)
			else:
				m["pos"] = (m.get("pos", Vector2.ZERO) as Vector2) + delta

## 节点是否在块体内（任意深度）
static func is_inside_block(nodes: Array, n: Dictionary) -> bool:
	return not membership(nodes, n).is_empty()

## 拖放落点：p 落在哪个块的区域里（最内层优先；排除正被拖的节点及其后代——祖先块仍是
## 合法落点：块内拖动=换序/换区域）→ {"blk", "port", "index"}（空=落在所有块外）。
## index=插入位：按链内成员的中线与 p 的纵坐标定（落在成员上半=插它前面、下半=插它
## 后面；不计被拖节点自己）；落在块的顶部开口=体首（「则」/循环体的 index 0——
## 最内层优先于外层块区域）。
static func block_drop_target(nodes: Array, p: Vector2, dragged_id: String) -> Dictionary:
	var best: Dictionary = {}
	var best_area := INF
	var dragged: Dictionary = {}
	for n0 in nodes:
		if str((n0 as Dictionary).get("id", "")) == dragged_id:
			dragged = n0
			break
	for n1 in nodes:
		var blk: Dictionary = n1
		if not is_block_node(blk) or str(blk.get("id", "")) == dragged_id:
			continue
		if not dragged.is_empty() and is_block_node(dragged) and block_contains(nodes, dragged, blk):
			continue ## 不能把自己的后代块当目标（block_insert 同样会拒——这里提前排除免误高亮）
		var rs := block_rects(nodes, blk)
		var via_open := (rs["open"] as Rect2).grow(6.0).has_point(p) ## 开口本体 24×8——命中带外扩到 36×28 免得难点
		var hit_port := PORT_BODY if via_open else ""
		if hit_port == "":
			for port in block_regions(blk):
				if (rs[port] as Rect2).has_point(p):
					hit_port = port
					break
		if hit_port == "":
			continue
		var r: Rect2 = rs[hit_port]
		var area := 0.0 if via_open else r.size.x * r.size.y ## 顶部开口=最优先
		if area >= best_area:
			continue
		best_area = area
		var idx := 0
		if not via_open:
			for m in block_members(nodes, str(blk.get("id", "")), hit_port):
				if str(m.get("id", "")) == dragged_id:
					continue
				if (m.get("pos", Vector2.ZERO) as Vector2).y + node_h(m, nodes) / 2.0 < p.y:
					idx += 1
		best = {"blk": blk, "port": hit_port, "index": idx}
	return best

## =============================================================
## 编译：图 → 脚本（触发器节点 + 接续链上的操作节点序列；代码块递归）
## 返回 {"script": FlowScript|null, "errors": 结构错（红·阻断存盘）, "warnings": 提醒（琥珀）}
## 节点运行态标记：_chain_i=所在操作列表内序号、_path=所在的块路径前缀（检查消息点名用）
## =============================================================
static func compile(nodes: Array, p_name := "") -> Dictionary:
	var errs: Array = []
	var warns: Array = []
	var by_id := _index(nodes)
	for n0 in nodes:
		(n0 as Dictionary).erase("_chain_i")
		(n0 as Dictionary).erase("_path")
	var trig: Dictionary = {}
	var trig_count := 0
	for n1 in nodes:
		if str((n1 as Dictionary).get("type", "")) == "trig":
			trig_count += 1
			if trig.is_empty():
				trig = n1
			else:
				errs.append("触发器节点只能有一个——%s 多余" % label(n1))
	if trig.is_empty():
		errs.append("没有触发器节点（脚本=触发器节点→操作节点）")
	## 接续链与外供数据线读取（params[0]「接续」→接续链；全部槽的 from→提供者已使用标记）
	var consumers := {} ## 上游 id + "#" + 出口 → [下游节点]
	var fed := {}       ## 被任何连线（接续或数据外供）引用的节点 id
	for n2 in nodes:
		var ps: Array = (n2 as Dictionary).get("params", [])
		for p_any in ps:
			var fa := str((p_any as Dictionary).get("from", ""))
			if fa != "":
				fed[fa] = true
		if ps.is_empty():
			continue
		var p0: Dictionary = ps[0]
		if str(p0.get("name", "")) != SLOT_EXEC or str(p0.get("from", "")) == "":
			continue
		var f := str(p0.get("from", ""))
		var fp := str(p0.get("from_port", ""))
		if not by_id.has(f):
			errs.append("%s的接续指向不存在的节点" % label(n2))
			continue
		if fp != "":
			if not is_block_node(by_id[f]):
				errs.append("%s的接续带了块出口「%s」，但上游不是代码块" % [label(n2), fp])
				fp = ""
			elif not block_regions(by_id[f]).has(fp):
				errs.append("%s接到了代码块的「%s」口，但%s块没有这个口" % [label(n2), str(PORT_ZH.get(fp, fp)), FlowScript.block_zh(block_kind_of(by_id[f]))])
				fp = ""
		var key := f + "#" + fp
		if not consumers.has(key):
			consumers[key] = []
		(consumers[key] as Array).append(n2)
	for src_key in consumers:
		var dn: Array = consumers[src_key]
		if dn.size() > 1:
			var names: Array = []
			for d in dn:
				names.append(label(d))
			var src_id := str(src_key).get_slice("#", 0)
			var src_name: String = label(by_id[src_id]) if by_id.has(src_id) else src_id
			var pk := str(src_key).get_slice("#", 1)
			if pk != "":
				src_name += "的「%s」口" % str(PORT_ZH.get(pk, pk))
			errs.append("%s的接续有 %d 个下游（%s）——接续只能一对一" % [src_name, names.size(), "、".join(PackedStringArray(names))])
	## 主链预走（只为主链成员集与分叉判定——成环错误统一由 _compile_chain 报，避免重复）
	var seen := {}       ## 递归编译的 visited（跨块成环也抓）
	var main_ids := {}   ## 主链（触发器起）节点 id
	if not trig.is_empty():
		var walked := {}
		walked[str(trig["id"])] = true
		var cur: Dictionary = trig
		while true:
			var nxt := _first_ok(consumers, str(cur["id"]), "")
			if nxt.is_empty() or walked.has(str(nxt["id"])):
				break
			walked[str(nxt["id"])] = true
			main_ids[str(nxt["id"])] = true
			cur = nxt
	## 主链上的分叉点：全部下游只报"接续只能一对一"一条（不级联"未接入"）
	var branch_ok := {}
	for src_key2 in consumers:
		var dn2: Array = consumers[src_key2]
		if dn2.size() < 2:
			continue
		var sid := str(src_key2).get_slice("#", 0)
		if main_ids.has(sid) or (not trig.is_empty() and sid == str(trig["id"])):
			for d2 in dn2:
				branch_ok[str((d2 as Dictionary)["id"])] = true
	## 递归编译链：返回操作列表（func=操作；blk=代码块；prop/tsel/flow=直通不计）
	var ops_out: Array = []
	if not trig.is_empty():
		ops_out = _compile_chain(trig, "", "", consumers, by_id, seen, errs, warns)
		for n3 in nodes:
			var nd: Dictionary = n3
			if is_same(nd, trig):
				continue
			var ty := str(nd.get("type", ""))
			if ty == "func" or ty == "blk":
				if ty == "func" and str(nd.get("func_op", "")).strip_edges() == "":
					errs.append("操作节点未选操作（节点 %s）" % str(nd.get("id", "")))
				if not seen.has(str(nd["id"])) and not branch_ok.has(str(nd["id"])):
					errs.append("%s未接入接续链（把它的「接续」槽连到上游节点的右侧出口%s）" % [label(nd),
						"或拖进代码块的顶部开口" if ty == "blk" else ""])
			elif not seen.has(str(nd["id"])) and not fed.has(str(nd["id"])):
				warns.append("%s未被使用" % label(nd))
	## 形参取值
	var t_params := {}
	if not trig.is_empty():
		var tps: Array = trig.get("params", [])
		for i in range(1, tps.size()):
			var tp: Dictionary = tps[i]
			t_params[str(tp.get("name", ""))] = _arg_value(tp, by_id, trig, warns)
	var script: FlowScript = null
	if not trig.is_empty():
		script = FlowScript.make(p_name if p_name != "" else "untitled_script", preset_of(trig), t_params, ops_out)
	return {"script": script, "errors": PackedStringArray(errs), "warnings": PackedStringArray(warns)}

## consumers 里某出口的首个下游（分叉取第一个——错误另报）
static func _first_ok(consumers: Dictionary, src_id: String, port: String) -> Dictionary:
	var lst: Array = consumers.get(src_id + "#" + port, [])
	return (lst[0] as Dictionary) if not lst.is_empty() else {}

## 从 start 的 port 出口沿链编译（path=块路径前缀；返回操作列表）
static func _compile_chain(start: Dictionary, port: String, path: String, consumers: Dictionary,
		by_id: Dictionary, seen: Dictionary, errs: Array, warns: Array) -> Array:
	var out: Array = []
	var guard := 4096
	var cur_id := str(start.get("id", ""))
	var cur_port := port
	while guard > 0:
		guard -= 1
		var nd := _first_ok(consumers, cur_id, cur_port)
		if nd.is_empty():
			break
		if seen.has(str(nd["id"])):
			errs.append("接续成环（%s）" % label(nd))
			break
		seen[str(nd["id"])] = true
		cur_port = ""
		cur_id = str(nd["id"])
		var ty := str(nd.get("type", ""))
		if ty == "func":
			var op := str(nd.get("func_op", "")).strip_edges().to_lower()
			var args: Array = []
			var fps: Array = nd.get("params", [])
			for i2 in range(1, fps.size()):
				args.append(_arg_value(fps[i2], by_id, nd, warns))
			nd["_chain_i"] = out.size() + 1
			nd["_path"] = path
			out.append({"op": op, "args": args})
		elif ty == "blk":
			var kind := block_kind_of(nd)
			var bargs: Array = []
			var bps: Array = nd.get("params", [])
			for i3 in range(1, bps.size()):
				bargs.append(_arg_value(bps[i3], by_id, nd, warns))
			var num := out.size() + 1
			nd["_chain_i"] = num
			nd["_path"] = path
			var zh := FlowScript.block_zh(kind)
			var body := _compile_chain(nd, PORT_BODY, "%s代码块 %d「%s」内 " % [path, num, zh], consumers, by_id, seen, errs, warns)
			var els: Array = []
			if kind == "if":
				els = _compile_chain(nd, PORT_ELSE, "%s代码块 %d「%s」否则 " % [path, num, zh], consumers, by_id, seen, errs, warns)
			out.append(FlowScript.make_block(kind, bargs, body, els))
	return out

## 形参槽取值：有数据线=提供者输出值；否则=槽内输入框的值
static func _arg_value(p: Dictionary, by_id: Dictionary, owner: Dictionary, warns) -> String:
	var f := str(p.get("from", ""))
	if f == "":
		return str(p.get("value", "")).strip_edges()
	if not by_id.has(f):
		warns.append("%s的参数「%s」连线指向不存在的节点" % [label(owner), str(p.get("name", ""))])
		return ""
	var v := out_value(by_id[f])
	if v == "":
		warns.append("%s的参数「%s」由「%s」提供，但它没有输出值" % [
			label(owner), str(p.get("name", "")), str((by_id[f] as Dictionary).get("title", f))])
	return v

## =============================================================
## 运行辅助（宿主/预览执行代码块时共用——流程 F3）
## =============================================================
static var _cond_cache: Dictionary = {} ## 条件表达式缓存：键=表达式␟变量名表 → DanmakuExpr|null（编译失败）
const COND_CACHE_MAX := 256

## 命题求值（留空=真；>>/<< 转义为 >/<——与 threshold 同口径）。vals=变量名→值；
## 编译结果按键缓存（逐帧触发器不重复编译）。变量表=调用方给的语境并集：
## 循环变量 i ＞ 实体语境（hp/hpper/allhp/x/y…）＞ 章节/关卡语境（chaptertime/graze…）。
static func eval_cond(expr: String, vals: Dictionary) -> bool:
	var c := expr.strip_edges()
	if c == "":
		return true
	var names := PackedStringArray(vals.keys())
	names.sort()
	var key := c + "\u241f" + "|".join(names)
	if not _cond_cache.has(key):
		if _cond_cache.size() >= COND_CACHE_MAX:
			_cond_cache.clear()
		var ex := DanmakuExpr.new()
		_cond_cache[key] = ex if ex.compile(c.replace(">>", ">").replace("<<", "<"), names) else null
	var ex2: DanmakuExpr = _cond_cache[key]
	if ex2 == null:
		return false
	return ex2.execute_dict(vals, 0.0) > 0.5

static func clear_cond_cache() -> void:
	_cond_cache.clear()

## 计次循环变量代入：形参文本**整格**写 i（可带首尾空白）=替换为当前序号；其余原样
## （i*10 这类表达式不展开——半替换会得出垃圾文本；块内**条件**里的 i 是表达式变量，
## 由 eval_cond 直接求值，不走这里）
static func subst_loop_var(args: Array, loop_i: int) -> Array:
	if loop_i < 0:
		return args.duplicate()
	var out: Array = []
	for a in args:
		out.append(str(loop_i) if str(a).strip_edges() == LOOP_VAR else a)
	return out

## =============================================================
## 反编译：脚本 → 节点（自动排版；迁移旧格式/无布局文件时用；代码块递归）
## =============================================================
static func nodes_from_script(script: FlowScript) -> Array:
	var out: Array = []
	var trig := make_node("trig", START_POS, "trig")
	set_preset(trig, script.trigger_preset)
	var tps: Array = trig["params"]
	for i in range(1, tps.size()):
		var pn := str((tps[i] as Dictionary).get("name", ""))
		if script.trigger_params.has(pn):
			(tps[i] as Dictionary)["value"] = str(script.trigger_params[pn])
	out.append(trig)
	_nodes_from_ops(script.ops, "trig", "", START_POS + Vector2(STEP_X, 0), out, 0)
	return out

## 操作列表 → 链上的节点（head_port=首节点接续自上游的出口；代码块的块体递归）
static func _nodes_from_ops(list: Array, up_id: String, head_port: String, first_pos: Vector2, out: Array, seq: int) -> int:
	var prev_id := up_id
	var prev_port := head_port
	var pos := first_pos
	for k in list.size():
		var st: Dictionary = list[k]
		if FlowScript.is_block(st):
			seq += 1
			var kind := FlowScript.block_kind(st)
			var bid := "blk%d" % seq ## seq=全程递增的节点序号（嵌套也唯一）
			var blk := make_block(pos, bid, kind)
			var bp0 := _p0(blk)
			bp0["from"] = prev_id
			bp0["from_port"] = prev_port
			var bps: Array = blk["params"]
			var bargs: Array = st.get("args", [])
			for bi in range(1, bps.size()):
				(bps[bi] as Dictionary)["value"] = str(bargs[bi - 1]) if bi - 1 < bargs.size() else ""
			out.append(blk)
			var inner := _nodes_from_ops(FlowScript.block_body(st, FlowScript.BODY_THEN), bid, PORT_BODY, pos, out, seq)
			seq = inner
			if kind == "if":
				inner = _nodes_from_ops(FlowScript.block_body(st, FlowScript.BODY_ELSE), bid, PORT_ELSE, pos, out, seq)
				seq = inner
			block_layout(out, blk)
			prev_id = bid
			prev_port = ""
			pos.x += node_w(blk, out) + (STEP_X - NODE_W)
			continue
		seq += 1
		var nid := "op%d" % seq
		var fn := make_node("func", pos, nid)
		set_op(fn, str(st.get("op", "")))
		var fps: Array = fn["params"]
		(fps[0] as Dictionary)["from"] = prev_id
		(fps[0] as Dictionary)["from_port"] = prev_port
		var args: Array = st.get("args", [])
		for i2 in range(1, fps.size()):
			(fps[i2] as Dictionary)["value"] = str(args[i2 - 1]) if i2 - 1 < args.size() else ""
		out.append(fn)
		prev_id = nid
		prev_port = ""
		pos.x += STEP_X
	return seq

## 图 ↔ 脚本往返不变性用：节点数组的语义摘要（不含位置/标题）
static func semantic_digest(nodes: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for n0 in nodes:
		var n: Dictionary = n0
		var parts: PackedStringArray = [str(n.get("type", "")), str(n.get("func_op", "")), str(n.get("blk_kind", "")), str(n.get("out_dtype", ""))]
		for p in n.get("params", []):
			parts.append("%s=%s<%s%s" % [str((p as Dictionary).get("name", "")),
				str((p as Dictionary).get("value", "")), str((p as Dictionary).get("from", "")),
				("@" + str((p as Dictionary).get("from_port", ""))) if str((p as Dictionary).get("from_port", "")) != "" else ""])
		out.append("|".join(parts))
	out.sort()
	return out
