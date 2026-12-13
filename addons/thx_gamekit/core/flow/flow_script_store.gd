class_name FlowScriptStore
extends RefCounted
## =============================================================
## 【流程系统 F1·作者批复 20261214（批复 9/10）】脚本文件库与挂载表
## "一脚本一文件（同意）"→ gameAssetBase/scripts/<脚本名>.script.json
## 文件=**节点图**（thx_flow_v2：{format,name,nodes}）——图即文件（单一事实源）：
## 脚本（FlowScript）=图的编译产物（FlowGraph.compile），运行时装载时现编译
## （节点数个位数——零缓存负担）；旧格式触发器迁移=FlowGraph.nodes_from_script 自动排版。
## 读走 ContentFS 解析序（开发=项目根原位／发布=content 外置+thxe 覆盖）。
## 挂载表：
##   章节挂载=chapters.csv 的 scripts 列（分号分隔脚本名——ChapterFlow.start_rows 读）
##   关卡挂载=THXKit.scenario_cfg.level_scripts（场景级配置=关卡配置——内核 cfg 落盘）
## =============================================================
const DIR := "gameAssetBase/scripts"
const EXT := ".script.json"
const FORMAT := "thx_flow_v2"
const LEVEL_SCRIPTS_KEY := "level_scripts"
const CFG_REL := "gameAssetBase/thx_kernel_cfg.json"

static func path_of(p_name: String) -> String:
	return DIR + "/" + p_name.strip_edges() + EXT

## 脚本名合法性（=文件名：字母/数字/下划线/连字符/汉字；不含路径符与列表/流程标点）
static func name_error(p_name: String) -> String:
	var s := p_name.strip_edges()
	if s == "":
		return "脚本名不能为空"
	if s.length() > 64:
		return "脚本名过长（≤64 字符）"
	for ch in s:
		var c := ch.unicode_at(0)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) \
			or c == 95 or c == 45 or (c >= 0x4e00 and c <= 0x9fff)
		if not ok:
			return "脚本名含不可用字符「%s」（可用：字母/数字/下划线/连字符/汉字）" % ch
	return ""

static func list_names() -> PackedStringArray:
	var out := PackedStringArray()
	for f in ContentFS.list_dir(DIR):
		var fs := str(f)
		if fs.to_lower().ends_with(EXT):
			out.append(fs.substr(0, fs.length() - EXT.length()))
	return out

static func exists(p_name: String) -> bool:
	return ContentFS.exists(path_of(p_name.strip_edges()))

## 节点数组 ↔ 纯字典（落盘形态：Vector2 pos → [x,y]；运行态键 _chain_i 不存）
static func nodes_to_plain(nodes: Array) -> Array:
	var out: Array = []
	for n0 in nodes:
		var n: Dictionary = n0
		var c := {"id": str(n["id"]), "type": str(n["type"]), "title": str(n.get("title", "")),
			"top_open": bool(n.get("top_open", false)),
			"out_dtype": str(n.get("out_dtype", "flow")), "gen_used": bool(n.get("gen_used", false)),
			"pos": [(n["pos"] as Vector2).x, (n["pos"] as Vector2).y], "params": []}
		if str(n.get("func_op", "")) != "":
			c["func_op"] = str(n["func_op"])
		for p in n.get("params", []):
			c["params"].append({"name": str((p as Dictionary).get("name", "")), "kind": str((p as Dictionary).get("kind", "value")),
				"value": str((p as Dictionary).get("value", "")), "from": str((p as Dictionary).get("from", "")),
				"dtype": str((p as Dictionary).get("dtype", "flow")), "gen_used": bool((p as Dictionary).get("gen_used", false)),
				"hint": str((p as Dictionary).get("hint", "")), "dflt": str((p as Dictionary).get("dflt", ""))})
		out.append(c)
	return out

static func nodes_from_plain(arr: Variant) -> Array:
	var out: Array = []
	if not (arr is Array):
		return out
	for nd in arr:
		if not (nd is Dictionary) or not (nd as Dictionary).has("id") or not (nd as Dictionary).has("type"):
			continue
		var ndd: Dictionary = nd
		var pv: Variant = ndd.get("pos", [0, 0])
		var n := {"id": str(ndd["id"]), "type": str(ndd["type"]), "title": str(ndd.get("title", "")),
			"top_open": bool(ndd.get("top_open", false)),
			"out_dtype": str(ndd.get("out_dtype", "flow")), "gen_used": bool(ndd.get("gen_used", false)),
			"pos": Vector2(pv[0], pv[1]) if (pv is Array and (pv as Array).size() >= 2) else Vector2.ZERO,
			"params": []}
		if ndd.has("func_op"):
			n["func_op"] = str(ndd["func_op"])
		for p in ndd.get("params", []):
			if not (p is Dictionary):
				continue
			var pd: Dictionary = p
			n["params"].append({"name": str(pd.get("name", "")), "kind": str(pd.get("kind", "value")),
				"value": str(pd.get("value", "")), "from": str(pd.get("from", "")),
				"dtype": str(pd.get("dtype", "flow")), "gen_used": bool(pd.get("gen_used", false)),
				"hint": str(pd.get("hint", "")), "dflt": str(pd.get("dflt", ""))})
		out.append(n)
	return out

## 读图：{ok, name, nodes, script, errors, warnings, msg}
static func read_graph(p_name: String) -> Dictionary:
	var fail := func(msg: String) -> Dictionary:
		return {"ok": false, "name": p_name, "nodes": [], "script": null,
			"errors": PackedStringArray([msg]), "warnings": PackedStringArray(), "msg": msg}
	if name_error(p_name) != "":
		return fail.call(name_error(p_name))
	if not exists(p_name):
		return fail.call("脚本文件不存在：%s" % path_of(p_name))
	var v: Variant = JSON.parse_string(ContentFS.read_text(path_of(p_name)))
	if not (v is Dictionary) or not (v as Dictionary).has("nodes"):
		return fail.call("脚本文件不是节点图格式：%s" % path_of(p_name))
	var d: Dictionary = v
	var nodes := nodes_from_plain(d.get("nodes", []))
	var res: Dictionary = FlowGraph.compile(nodes, p_name.strip_edges())
	return {"ok": true, "name": str(d.get("name", p_name.strip_edges())), "nodes": nodes,
		"script": res.get("script"), "errors": res.get("errors", PackedStringArray()),
		"warnings": res.get("warnings", PackedStringArray()), "msg": ""}

## 写图（结构错=拒存——红字点名哪个节点）
static func write_graph(p_name: String, nodes: Array) -> Dictionary:
	var ne := name_error(p_name)
	if ne != "":
		return {"ok": false, "msg": ne}
	var cmp: Dictionary = FlowGraph.compile(nodes, p_name.strip_edges())
	var errs: PackedStringArray = cmp.get("errors", PackedStringArray())
	if not errs.is_empty():
		return {"ok": false, "msg": "；".join(errs), "errors": errs}
	var file := {"format": FORMAT, "name": p_name.strip_edges(), "nodes": nodes_to_plain(nodes)}
	if not ContentFS.write_text(path_of(p_name), JSON.stringify(file, "  ")):
		return {"ok": false, "msg": "写盘失败（content 不可写）：%s" % path_of(p_name)}
	return {"ok": true, "msg": "", "warnings": cmp.get("warnings", PackedStringArray())}

## 运行时装载：文件 → 编译 → FlowScript（缺文件/结构错=null）
static func load_script(p_name: String) -> FlowScript:
	var g := read_graph(p_name)
	if not bool(g.get("ok", false)):
		return null
	return g.get("script")

static func delete(p_name: String) -> bool:
	var abs_p := ContentFS.content_root().path_join(path_of(p_name.strip_edges()))
	return DirAccess.remove_absolute(abs_p) == OK

static func rename(old_name: String, new_name: String) -> String:
	## 返回空串=成功；否则=失败原因。改完需各自更新挂载处（章节 scripts 列/关卡挂载）
	if name_error(new_name) != "":
		return name_error(new_name)
	if exists(new_name):
		return "已有同名脚本：%s" % new_name
	var g := read_graph(old_name)
	if not bool(g.get("ok", false)):
		return "读不到原脚本：%s" % str(g.get("msg", ""))
	var w := write_graph(new_name, g.get("nodes", []))
	if not bool(w.get("ok", false)):
		return str(w.get("msg", "写入失败"))
	delete(old_name)
	return ""

## —— 挂载表（分号分隔脚本名单元格）——
static func parse_list(cell: String) -> PackedStringArray:
	var out := PackedStringArray()
	for seg in cell.split(";", false):
		var s := seg.strip_edges()
		if s != "" and not out.has(s):
			out.append(s)
	return out

static func join_list(names: PackedStringArray) -> String:
	return ";".join(names)

## 关卡挂载的脚本名（scenario_cfg.level_scripts）
static func level_scripts() -> PackedStringArray:
	return parse_list(";".join(PackedStringArray(THXKit.scenario_cfg.get(LEVEL_SCRIPTS_KEY, []))))

## 写关卡挂载并落盘内核 cfg（返回空串=成功）
static func set_level_scripts(names: PackedStringArray) -> String:
	THXKit.scenario_cfg[LEVEL_SCRIPTS_KEY] = Array(names)
	if not ContentFS.write_json(CFG_REL, THXKit.scenario_cfg):
		return "内核配置写盘失败：%s" % CFG_REL
	return ""

## 引用反查：哪些章节挂了这个脚本（章节 id 列表）
static func chapters_mounting(p_name: String, rows: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for r0 in rows:
		var r: Dictionary = r0
		if parse_list(str(r.get("scripts", ""))).has(p_name):
			out.append(str(r.get("id", "")))
	return out

static func level_mounting(p_name: String) -> bool:
	return level_scripts().has(p_name)

## 旧格式文本触发器的类型名 → 预设名（迁移用；批复 5/9）
## 旧单元格 local_triggers=独有→l_ 前缀；globe_triggers=全局→g_ 前缀；
## stage/settle 只在全局有；next 只在全局有（策划案"剪辑触发器(Next)"列在全局节）。
## 未登记类型=返回空串（迁移时保留原文不动）。
static func legacy_preset(ty: String, scope: String) -> String:
	var t := ty.strip_edges().to_lower()
	if t == "":
		return ""
	if not t in ["starter", "finner", "ticker", "threshold", "feedback", "next", "stage", "settle"]:
		return ""
	if scope == "globe":
		if t in ["stage", "settle"]:
			return t
		return "g_" + t
	if t in ["next", "stage", "settle"]:
		return "g_" + t if t == "next" else t ## 局部单元格里写关卡级类型=按关卡级迁移
	return "l_" + t
