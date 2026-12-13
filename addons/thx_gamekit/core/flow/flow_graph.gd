class_name FlowGraph
extends RefCounted
## =============================================================
## 【流程系统 F1·作者批复 20261214（批复 8/10）】节点图 ↔ 脚本
## "penpot 草稿和实现案都有说的……现在直接在这上面改就是了""一脚本一文件（同意）"
## → **一张图=一个脚本**：逻辑工作区现有节点图原地改造（不多开界面），文件存图。
## 节点=纯字典（编辑器 node_graph.gd 持有同一份数组并负责绘制/交互；本类只管语义）：
##   {id, type: trig|func|prop|tsel|flow, title, top_open, pos: Vector2,
##    out_dtype, gen_used, func_op?, params:[{name, kind: conn|value, value, from,
##    dtype, gen_used, hint, dflt}]}
## 节点语义（v2·05 板05：触发器的信号→命题嵌套→目标选择器→流程）：
##   trig  触发器节点：params[0]=「预设」值槽；其后=该预设的形参槽（PresetTriggers）
##   func  操作节点：params[0]=「接续」连接槽（流程形）；其后=该操作的形参槽（FlowSignature）
##   prop  命题嵌套：左式/比较/右式 → 输出一条命题文本（三角）
##   tsel  目标选择器：选择器 → 输出选择器文本（日字=列表）
##   flow  流程块：接续直通（分支/代码块 if/for 的顶部开口=随后批）
## 连线两种：
##   接续链（流程形·圆）：节点右侧出口 → 下一个节点「接续」槽的 from（一对一）
##   数据线（按形状）：形参槽 from=提供者节点 → 取提供者输出值（"需外部提供→向左拉曲线"）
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

const TYPE_TITLE := {
	"trig": "触发器的信号", "prop": "命题嵌套",
	"tsel": "目标选择器", "flow": "流程",
}

static func _slot_dict(spec: Dictionary, keep: Dictionary) -> Dictionary:
	var pn := str(spec.get("name", "参数"))
	var dflt := str(spec.get("dflt", ""))
	return {"name": pn, "kind": "value", "value": str(keep.get(pn, dflt)), "from": "",
		"dtype": FlowSignature.dtype_of(spec), "hint": str(spec.get("hint", "")), "dflt": dflt}

## 触发器节点参数槽：预设 + 该预设的形参（换预设时按形参名保留已填值）
static func trig_params(preset: String, keep: Dictionary = {}) -> Array:
	var ps: Array = [{"name": SLOT_PRESET, "kind": "value", "value": preset, "from": "", "dtype": "str",
		"hint": "预设触发器（双击选择；留空=false 不触发）", "dflt": preset}]
	for spec in PresetTriggers.params_of(preset):
		ps.append(_slot_dict(spec, keep))
	return ps

## 操作节点参数槽：接续 + 该操作的形参
static func func_params(op: String, keep: Dictionary = {}) -> Array:
	var ps: Array = [{"name": SLOT_EXEC, "kind": "conn", "value": "", "from": "", "dtype": "flow",
		"hint": "接续：上游节点右侧出口→本槽（触发器→操作→操作）", "dflt": ""}]
	for spec in FlowSignature.params_of(op):
		ps.append(_slot_dict(spec, keep))
	return ps

static func prop_params() -> Array:
	return [
		{"name": SLOT_LEFT, "kind": "value", "value": "", "from": "", "dtype": "any", "hint": "左操作数/命题（可拉线）", "dflt": ""},
		{"name": SLOT_CMP, "kind": "value", "value": ">=", "from": "", "dtype": "str", "hint": "比较：>= > <= < == !=；组合：&& ||", "dflt": ">="},
		{"name": SLOT_RIGHT, "kind": "value", "value": "", "from": "", "dtype": "any", "hint": "右操作数/命题（可拉线）", "dflt": ""},
	]

static func tsel_params() -> Array:
	return [{"name": SLOT_SEL, "kind": "value", "value": "closest()", "from": "", "dtype": "str",
		"hint": "self/player/enemy/enemies()/boss()/closest()/farthest()/iterate(命题)/getallenemy()/getenemy(命题)", "dflt": "closest()"}]

static func flow_params() -> Array:
	return [{"name": SLOT_EXEC, "kind": "conn", "value": "", "from": "", "dtype": "flow",
		"hint": "接续（流程块=直通；if/for 随后批）", "dflt": ""}]

## 新建节点（全套缺省槽）
static func make_node(type: String, pos: Vector2, id: String) -> Dictionary:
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
	return n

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

## 人读节点名（检查消息用——点名是哪个节点）
static func label(n: Dictionary) -> String:
	match str(n.get("type", "")):
		"trig":
			return "触发器节点「%s」" % (preset_of(n) if preset_of(n) != "" else "留空")
		"func":
			var chain_i := int(n.get("_chain_i", 0))
			var nm := "操作节点 %d「%s」" % [chain_i, str(n.get("func_op", ""))] if chain_i > 0 else "操作节点「%s」" % str(n.get("func_op", ""))
			return nm
		_:
			return "节点「%s」" % str(n.get("title", n.get("type", "")))

## =============================================================
## 编译：图 → 脚本（触发器节点 + 接续链上的操作节点序列）
## 返回 {"script": FlowScript|null, "errors": 结构错（红·阻断存盘）, "warnings": 提醒（琥珀）}
## =============================================================
static func compile(nodes: Array, p_name := "") -> Dictionary:
	var errs := PackedStringArray()
	var warns := PackedStringArray()
	var by_id := {}
	for n0 in nodes:
		var n: Dictionary = n0
		by_id[str(n["id"])] = n
		n.erase("_chain_i")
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
	var consumers := {} ## 上游 id → [下游节点]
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
		if not by_id.has(f):
			errs.append("%s的接续指向不存在的节点" % label(n2))
			continue
		if not consumers.has(f):
			consumers[f] = []
		(consumers[f] as Array).append(n2)
	for src_id in consumers:
		if (consumers[src_id] as Array).size() > 1:
			var names: Array = []
			for dn in consumers[src_id]:
				names.append(label(dn))
			errs.append("%s的接续有 %d 个下游（%s）——接续只能一对一" % [
				label(by_id[src_id]), names.size(), "、".join(PackedStringArray(names))])
	## 沿链接续链
	var chain: Array = []
	var chain_ids := {}
	if not trig.is_empty():
		var cur: Dictionary = trig
		var seen := {}
		while true:
			seen[str(cur["id"])] = true
			var nxt: Dictionary = {}
			if consumers.has(str(cur["id"])) and not (consumers[str(cur["id"])] as Array).is_empty():
				nxt = (consumers[str(cur["id"])] as Array)[0]
			if nxt.is_empty():
				break
			if seen.has(str(nxt["id"])):
				errs.append("接续成环（%s）" % label(nxt))
				break
			chain.append(nxt)
			chain_ids[str(nxt["id"])] = true
			cur = nxt
	## 操作节点必须入链；编号=链上序。分叉点的全部下游只报"接续只能一对一"一条
	## （不再级联一串"未接入"）；游离链/游离环的每个操作节点仍逐个点名。
	var branch_ok := {}
	for src_id in consumers:
		if (consumers[src_id] as Array).size() > 1 and (chain_ids.has(src_id) or is_same(by_id[src_id], trig)):
			for dn2 in consumers[src_id]:
				branch_ok[str((dn2 as Dictionary)["id"])] = true
	var oi := 0
	for cn in chain:
		if str((cn as Dictionary).get("type", "")) == "func":
			oi += 1
			(cn as Dictionary)["_chain_i"] = oi
	for n3 in nodes:
		var nd: Dictionary = n3
		if is_same(nd, trig):
			continue
		var ty := str(nd.get("type", ""))
		if ty == "func":
			if str(nd.get("func_op", "")).strip_edges() == "":
				errs.append("操作节点未选操作（节点 %s）" % str(nd.get("id", "")))
			if not chain_ids.has(str(nd["id"])) and not branch_ok.has(str(nd["id"])):
				errs.append("%s未接入接续链（把它的「接续」槽连到上游节点的右侧出口）" % label(nd))
		elif not chain_ids.has(str(nd["id"])) and not fed.has(str(nd["id"])):
			warns.append("%s未被使用" % label(nd))
	## 形参取值
	var t_params := {}
	if not trig.is_empty():
		var tps: Array = trig.get("params", [])
		for i in range(1, tps.size()):
			var tp: Dictionary = tps[i]
			t_params[str(tp.get("name", ""))] = _arg_value(tp, by_id, trig, warns)
	var ops_out: Array = []
	for cn2 in chain:
		if str((cn2 as Dictionary).get("type", "")) != "func":
			continue
		var op := str((cn2 as Dictionary).get("func_op", "")).strip_edges().to_lower()
		var args: Array = []
		var fps: Array = (cn2 as Dictionary).get("params", [])
		for i2 in range(1, fps.size()):
			args.append(_arg_value(fps[i2], by_id, cn2, warns))
		ops_out.append({"op": op, "args": args})
	var script: FlowScript = null
	if not trig.is_empty():
		script = FlowScript.make(p_name if p_name != "" else "untitled_script", preset_of(trig), t_params, ops_out)
	return {"script": script, "errors": errs, "warnings": warns}

## 形参槽取值：有数据线=提供者输出值；否则=槽内输入框的值
static func _arg_value(p: Dictionary, by_id: Dictionary, owner: Dictionary, warns: PackedStringArray) -> String:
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
## 反编译：脚本 → 节点（自动排版；迁移旧格式/无布局文件时用）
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
	var prev := "trig"
	for k in script.ops.size():
		var st: Dictionary = script.ops[k]
		var nid := "op%d" % (k + 1)
		var fn := make_node("func", START_POS + Vector2(STEP_X * (k + 1), 0), nid)
		set_op(fn, str(st.get("op", "")))
		var fps: Array = fn["params"]
		(fps[0] as Dictionary)["from"] = prev
		var args: Array = st.get("args", [])
		for i2 in range(1, fps.size()):
			(fps[i2] as Dictionary)["value"] = str(args[i2 - 1]) if i2 - 1 < args.size() else ""
		out.append(fn)
		prev = nid
	return out

## 图 ↔ 脚本往返不变性用：节点数组的语义摘要（不含位置/标题）
static func semantic_digest(nodes: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for n0 in nodes:
		var n: Dictionary = n0
		var parts: PackedStringArray = [str(n.get("type", "")), str(n.get("func_op", "")), str(n.get("out_dtype", ""))]
		for p in n.get("params", []):
			parts.append("%s=%s<%s" % [str((p as Dictionary).get("name", "")),
				str((p as Dictionary).get("value", "")), str((p as Dictionary).get("from", ""))])
		out.append("|".join(parts))
	out.sort()
	return out
