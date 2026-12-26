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
## 【m205 探针隔离】脚本目录重定向：探针置 "Tests/_tmp/<名>"（ContentFS 相对路径）——
## 探针写的临时脚本不进作者真实的 gameAssetBase/scripts；空=官方目录（作者正常使用）
static var dir_override := ""

static func dir() -> String:
	return dir_override if dir_override != "" else DIR

static func path_of(p_name: String) -> String:
	return dir() + "/" + p_name.strip_edges() + EXT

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
	for f in ContentFS.list_dir(dir()):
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
		if FlowGraph.is_block_node(n): ## 【流程 F3】代码块：块类型
			c["blk_kind"] = FlowGraph.block_kind_of(n)
			c["eif"] = FlowGraph.eif_count(n) ## 【m210】「否则如果」分支数
		for p in n.get("params", []):
			c["params"].append({"name": str((p as Dictionary).get("name", "")), "kind": str((p as Dictionary).get("kind", "value")),
				"value": str((p as Dictionary).get("value", "")), "from": str((p as Dictionary).get("from", "")),
				"from_port": str((p as Dictionary).get("from_port", "")),
				"dtype": str((p as Dictionary).get("dtype", "flow")), "gen_used": bool((p as Dictionary).get("gen_used", false)),
				"hint": str((p as Dictionary).get("hint", "")), "dflt": str((p as Dictionary).get("dflt", ""))})
			if (p as Dictionary).has("choices"): ## 【m209】choices（下拉目录·双列[键,中文名]）随图落盘——否则保存再载入下拉退化成文本框
				c["params"][-1]["choices"] = (p as Dictionary)["choices"]
			if str((p as Dictionary).get("wizard", "")) != "": ## 【m210】wizard（向导选取）随图落盘——否则保存再载入又变回超出屏幕的长下拉
				c["params"][-1]["wizard"] = str((p as Dictionary)["wizard"])
			if bool((p as Dictionary).get("opt", false)): ## opt（可留空）随图落盘——检查器「可留空」标注不失真
				c["params"][-1]["opt"] = true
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
		if str(n["type"]) == "blk": ## 【流程 F3】语句节点（旧文件无此类型——缺省 if；m206 起含 while）
			n["blk_kind"] = FlowGraph.norm_kind(str(ndd.get("blk_kind", "if")))
			n["eif"] = clampi(int(ndd.get("eif", 0)), 0, FlowGraph.EIF_MAX) ## 【m210】「否则如果」分支数恢复
			n["top_open"] = true
		for p in ndd.get("params", []):
			if not (p is Dictionary):
				continue
			var pd: Dictionary = p
			n["params"].append({"name": str(pd.get("name", "")), "kind": str(pd.get("kind", "value")),
				"value": str(pd.get("value", "")), "from": str(pd.get("from", "")),
				"from_port": str(pd.get("from_port", "")),
				"dtype": str(pd.get("dtype", "flow")), "gen_used": bool(pd.get("gen_used", false)),
				"hint": str(pd.get("hint", "")), "dflt": str(pd.get("dflt", ""))})
			if pd.has("choices"): ## 【m209】choices 恢复
				n["params"][-1]["choices"] = pd["choices"]
			if str(pd.get("wizard", "")) != "": ## 【m210】wizard/opt 恢复
				n["params"][-1]["wizard"] = str(pd["wizard"])
			if bool(pd.get("opt", false)):
				n["params"][-1]["opt"] = true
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

## =============================================================
## 【流程 F2·作者 20261216（实践案七：符卡/角色/章节/场地/关卡各加一处引用）】
## 角色/符卡/场地的挂载表与引用反查——章节=chapters.csv scripts 列、关卡=
## level_scripts（F1）；角色=characters.csv scripts 列（CharaDB 行字典）、符卡=
## spell.csv 第五列（SpellData.scripts）、场地=field_rules.csv 末列（FieldRules 规则）。
## 单元格一律分号分隔脚本名（parse_list/join_list）。
## =============================================================
## 哪些角色挂了这个脚本（角色键名 Name 列表）
static func charas_mounting(p_name: String) -> PackedStringArray:
	var out := PackedStringArray()
	for r0 in CharaDB.load_all():
		if parse_list(str((r0 as Dictionary).get("scripts", ""))).has(p_name):
			out.append(str((r0 as Dictionary).get("Name", "")))
	return out

## 哪些符卡挂了这个脚本（符卡键名列表；spells=SpellData 数组——编辑器工作集或内核注册表）
static func spells_mounting(p_name: String, spells: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for sp0 in spells:
		if sp0 is SpellData and (sp0 as SpellData).scripts_list().has(p_name):
			out.append((sp0 as SpellData).spell_name)
	return out

## 哪些场地规则挂了这个脚本（规则 id 列表——取 FieldRules 注册表）
static func field_mounting(p_name: String) -> PackedStringArray:
	var out := PackedStringArray()
	for r0 in FieldRules.rules_with_scripts():
		if parse_list(str((r0 as Dictionary).get("scripts", ""))).has(p_name):
			out.append(str((r0 as Dictionary).get("id", "")))
	return out

## 同上——取编辑工作副本（字符串行字典数组；编辑器进程可能从未装载注册表）
static func field_mounting_rows(p_name: String, rows: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for r0 in rows:
		if parse_list(str((r0 as Dictionary).get("scripts", ""))).has(p_name):
			out.append(str((r0 as Dictionary).get("id", "")))
	return out

## —— 宿主装载用：三类挂载表 → {属主键: PackedStringArray(脚本名)}（无挂载=空表）——
## 角色={角色键名: …}（characters.csv scripts 列）；符卡={符卡键名: …}（SpellData.scripts）；
## 场地={规则 id: …}（FieldRules 注册表）
static func chara_mounts() -> Dictionary:
	var out := {}
	for r0 in CharaDB.load_all():
		var lst := parse_list(str((r0 as Dictionary).get("scripts", "")))
		if not lst.is_empty():
			out[str((r0 as Dictionary).get("Name", ""))] = lst
	return out

static func spell_mounts(spells: Array) -> Dictionary:
	var out := {}
	for sp0 in spells:
		if sp0 is SpellData:
			var lst: PackedStringArray = (sp0 as SpellData).scripts_list()
			if not lst.is_empty():
				out[(sp0 as SpellData).spell_name] = lst
	return out

static func field_mounts() -> Dictionary:
	var out := {}
	for r0 in FieldRules.rules_with_scripts():
		out[str((r0 as Dictionary).get("id", ""))] = parse_list(str((r0 as Dictionary).get("scripts", "")))
	return out

## 改名后同步角色/符卡两处挂载引用（章节/关卡/场地由编辑器工作集同步后各自落盘）。
## 角色=直接写回 characters.csv；符卡=改传入的 SpellData 数组（随 spell.csv 保存落盘）。返回被改动的处数。
static func rename_refs(old_name: String, new_name: String, spells: Array) -> int:
	var n := 0
	for r0 in CharaDB.load_all():
		var r: Dictionary = r0
		var lst := parse_list(str(r.get("scripts", "")))
		if not lst.has(old_name):
			continue
		for i in lst.size():
			if lst[i] == old_name:
				lst[i] = new_name
		r["scripts"] = join_list(lst)
		if CharaDB.save_row(str(r.get("Name", "")), r):
			n += 1
	for sp0 in spells:
		if sp0 is SpellData and (sp0 as SpellData).scripts_list().has(old_name):
			var sl := (sp0 as SpellData).scripts_list()
			for i2 in sl.size():
				if sl[i2] == old_name:
					sl[i2] = new_name
			(sp0 as SpellData).scripts = join_list(sl)
			n += 1
	return n

## 删除脚本后自动卸载角色/符卡两处引用（同 rename_refs 的落盘口径）。返回被卸载的处数。
static func remove_refs(p_name: String, spells: Array) -> int:
	var n := 0
	for r0 in CharaDB.load_all():
		var r: Dictionary = r0
		var lst := parse_list(str(r.get("scripts", "")))
		if lst.has(p_name):
			r["scripts"] = join_list(_without(lst, p_name))
			if CharaDB.save_row(str(r.get("Name", "")), r):
				n += 1
	for sp0 in spells:
		if sp0 is SpellData and (sp0 as SpellData).scripts_list().has(p_name):
			(sp0 as SpellData).scripts = join_list(_without((sp0 as SpellData).scripts_list(), p_name))
			n += 1
	return n

static func _without(lst: PackedStringArray, p_name: String) -> PackedStringArray:
	var kept := PackedStringArray()
	for x in lst:
		if x != p_name:
			kept.append(x)
	return kept

## 行字典数组（编辑工作副本——场地规则行等，含 scripts 键）里的引用改名/卸载；返回被改行数
static func rename_refs_rows(rows: Array, old_name: String, new_name: String) -> int:
	var n := 0
	for r0 in rows:
		var r: Dictionary = r0
		var lst := parse_list(str(r.get("scripts", "")))
		if not lst.has(old_name):
			continue
		for i in lst.size():
			if lst[i] == old_name:
				lst[i] = new_name
		r["scripts"] = join_list(lst)
		n += 1
	return n

static func remove_refs_rows(rows: Array, p_name: String) -> int:
	var n := 0
	for r0 in rows:
		var r: Dictionary = r0
		if parse_list(str(r.get("scripts", ""))).has(p_name):
			r["scripts"] = join_list(_without(parse_list(str(r.get("scripts", ""))), p_name))
			n += 1
	return n

## =============================================================
## 旧格式 → 脚本节点（批复 9："同意迁移"）：返回可直接写盘的节点数组
## =============================================================
## 旧步骤数组 {op,arg,params}（符卡三列 spellstart/spellfin/spelltick）→ 节点数组
## （预设=fire_preset：spellstart/spellfin/spelltick）。旧 kv 形参（"序号=0"）取等号右值；
## 返回 {nodes, notes: PackedStringArray（迁不掉的步骤说明）}
static func nodes_from_steps(steps: Array, fire_preset: String) -> Dictionary:
	var ops: Array = []
	var notes := PackedStringArray()
	for st0 in steps:
		var st: Dictionary = st0
		var op := str(st.get("op", "")).strip_edges().to_lower()
		if op == "":
			continue
		if not FlowSignature.has_signature(op):
			notes.append("「%s」未登记形参——保留为单参数框" % op)
		var vals: Array = FlowSignature.split_args(st)
		var sig: Array = FlowSignature.params_of(op)
		var args: Array = []
		for i in sig.size():
			var v := str(vals[i]) if i < vals.size() else ""
			## 旧步骤第 0 形参由 arg 承载；arg 空而 params 有值（clean/svgresign 的旧模板）=取 params
			if v.strip_edges() == "" and i == 0:
				v = str(st.get("params", ""))
			if v.contains("=") and not v.contains("(") and not v.contains(")") and v.find("=") < 24:
				v = v.get_slice("=", 1) ## 旧 kv 形参（序号=0 / 范围=…）
			args.append(v.strip_edges().trim_prefix("\"").trim_suffix("\""))
		ops.append({"op": op, "args": args})
	return {"nodes": FlowGraph.nodes_from_script(FlowScript.make("migrated", fire_preset, {}, ops)), "notes": notes}

## 旧 CHARFLOW 来源文件重写（迁移后把仍留在该文件的流程写回；空=只剩文件头）——
## 路径以 res:// 或盘符开头=直接 FileAccess（本体 morerule.gd），否则=ContentFS（部署 progess.gd）。
## 返回空串=成功。
static func rewrite_char_flow_file(path: String, flows: Dictionary, src_map: Dictionary) -> String:
	var lines: Array[String] = ["## THX CHARFLOW v1"]
	for fn0 in flows:
		var fl: CharFlowData = flows[fn0]
		if fl == null or str(src_map.get(str(fn0), "")) != path:
			continue
		lines.append((fl as CharFlowData).to_gd().strip_edges())
	var text := "\n".join(lines) + "\n"
	if path.begins_with("res://") or path.substr(1, 2) == ":\\" or path.begins_with("/"):
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			return "写盘失败：%s（%d）" % [path, FileAccess.get_open_error()]
		f.store_string(text)
		f.close()
		return ""
	return "" if ContentFS.write_text(path, text) else "写盘失败：%s（content 不可写）" % path

## 旧 CHARFLOW（morerule.gd/progess.gd：@trigger + F 步骤）→ FlowScript。
## 触发器名=预设名（角色触发器词表同名）；dist/cond/sel → 预设形参；
## F 步骤 → 操作节点（弹幕族 sel 字典 → 弹幕选择器函数链；every=逐拍重复无脚本等价物→记 notes）。
## 未登记触发器/操作=返回空脚本 + notes（调用方保留原文）。
static func from_char_flow(fl: CharFlowData) -> Dictionary:
	var notes := PackedStringArray()
	var preset := PresetTriggers.norm(fl.trigger.strip_edges())
	if fl.trigger.strip_edges() == "":
		notes.append("流程「%s」没有触发器（手动/符卡流程）——留空=false 迁移后不触发" % fl.flow_name)
	elif not PresetTriggers.has(preset):
		return {"script": null, "notes": PackedStringArray(["触发器「%s」不在预设表——未迁移" % fl.trigger])}
	var t_params := {}
	if fl.t_dist > 0.0:
		t_params["距离数字"] = _num_str(fl.t_dist)
	if fl.t_cond != "":
		t_params["条件"] = fl.t_cond
	if fl.t_sel != "":
		var pn := "弹幕事件选择器" if preset == "deathrattle" else "弹幕选择器"
		t_params[pn] = fl.t_sel
	var ops: Array = []
	for st0 in fl.steps:
		var st: Dictionary = st0
		var op := str(st.get("op", "")).strip_edges().to_lower()
		if op == "":
			continue
		if int(st.get("every", 0)) > 0:
			notes.append("「%s」带 every:%d（逐拍重复）——脚本无等价物，迁为单次执行" % [op, int(st.get("every", 0))])
		var sel := _sel_dict_to_dsel(st.get("sel", {}) as Dictionary)
		var ev := str(st.get("ev", ""))
		var args: Array = []
		var pv := str(st.get("p", "")) ## 旧 F 行的实体操作参数串（p: 段——按形参序位取）
		var si := 0
		for spec0 in FlowSignature.params_of(op):
			var pn2 := str((spec0 as Dictionary).get("name", ""))
			match pn2:
				"事件", "弹幕事件":
					args.append(ev)
				"弹幕选择", "弹幕选择器":
					args.append(sel)
				"目标":
					args.append("")
				"片段":
					args.append(ev)
				"序号":
					args.append(str((st.get("sel", {}) as Dictionary).get("no", "0")))
				_:
					args.append(pv.get_slice(",", si).strip_edges() if pv != "" and si < pv.get_slice_count(",") else "")
			si += 1
		ops.append({"op": op, "args": args})
	var sc := FlowScript.make(fl.flow_name, preset, t_params, ops)
	return {"script": sc, "notes": notes}

## 数值→文本（整数值不带 .0——str(100.0)="100.0" 不合形参书写习惯）
static func _num_str(v: Variant) -> String:
	var f := float(v)
	return str(int(f)) if is_equal_approx(f, float(int(f))) else str(f)

## 旧 sel 字典（shape/r/x0/x1/y0/y1/t_max/max_n）→ 弹幕选择器函数链文本
static func _sel_dict_to_dsel(sel: Dictionary) -> String:
	if sel.is_empty():
		return "" ## 留空=全部弹幕个体
	var parts := PackedStringArray()
	var shape := str(sel.get("shape", "all"))
	match shape:
		"circle":
			parts.append("radius(%s)" % _num_str(sel.get("r", 120)))
		"band_x":
			parts.append("bandx(%s,%s)" % [_num_str(sel.get("x0", -100)), _num_str(sel.get("x1", 100))])
		"band_y":
			parts.append("bandy(%s,%s)" % [_num_str(sel.get("y0", -100)), _num_str(sel.get("y1", 100))])
		"all", "":
			parts.append("all()")
		_:
			return ""
	if float(sel.get("t_min", 0.0)) > 0.0:
		parts.append("older(%s)" % _num_str(sel.get("t_min")))
	if float(sel.get("t_max", 0.0)) > 0.0:
		parts.append("newer(%s)" % _num_str(sel.get("t_max")))
	if int(sel.get("max_n", 4096)) < 4096:
		parts.append("max(%d)" % int(sel.get("max_n")))
	return ".".join(parts)
