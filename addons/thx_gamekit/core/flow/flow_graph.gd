class_name FlowGraph
extends RefCounted
## =============================================================
## 【流程系统 F1·作者批复 20261214（批复 8/10）】节点图 ↔ 脚本
## "penpot 草稿和实现案都有说的……现在直接在这上面改就是了""一脚本一文件（同意）"
## → **一张图=一个脚本**：逻辑工作区现有节点图原地改造（不多开界面），文件存图。
## 节点=纯字典（编辑器 node_graph.gd 持有同一份数组并负责绘制/交互；本类只管语义）：
##   {id, type: trig|func|prop|tsel|flow|blk|q|op|cst, title, top_open, pos: Vector2,
##    out_dtype, gen_used, func_op?, blk_kind?,
##    params:[{name, kind: conn|value, value, from, from_port, dtype, gen_used, hint, dflt}]}
## 节点语义（v2·05 板05：触发器的信号→命题嵌套→目标选择器→流程）：
##   trig  触发器节点：params[0]=「预设」值槽；其后=该预设的形参槽（PresetTriggers）
##   func  操作节点：params[0]=「接续」连接槽（流程形）；其后=该操作的形参槽（FlowSignature）
##   prop  命题嵌套：左式/比较/右式 → 输出一条命题文本（三角）
##   q/op/cst 【m208·作者 20261224】数据节点：查询（目录一行）/运算（左·符号·右）/常量
##   （楔形单行）——编译期递归展开成表达式文本，运行时照旧 DanmakuExpr 求值
##   （=「被已有的 THX75 代码统一」：求值引擎零新增）
##   tsel  目标选择器：选择器 → 输出选择器文本（日字=列表）
##   flow  流程块（旧）：接续直通（F1 占位——保留兼容既有文件）
##   blk   【流程 F3】代码块（if/for）：顶部开口的容器——块内操作节点=块体
## 连线两种：
##   接续链（流程形·圆）：节点右侧出口 → 下一个节点「接续」槽的 from（一对一）
##   数据线（按形状）：形参槽 from=提供者节点 → 取提供者输出值（"需外部提供→向左拉曲线"）
## 【流程 F3 20261217·代码块（作者批复"有分支或代码块（if/for）→顶部开口"）】
## 【m206 20261219·作者批复】术语对齐：语句节点（if/for/while）=括号+语块起点/终点槽位；
##   语块=花括号括注的若干操作节点。语块成员靠链接定、**不靠坐标**：
##     语块首节点的「接续」槽 from=语句节点 id 且 from_port="body"（if 的「则」/for·while 的循环体）
##     或 "else"（if 的「否则」）；其后成员按普通接续链相连（from_port 留空）。
##     链尾=语块终点（末位成员的右侧出口连到语句节点的「语块终点」圆环——由链推导，不另存）。
##     语句节点自己的右侧出口（from_port 留空）=语句后接续。
##   手动摆位（作者："建议手动摆"）：成员坐标只由用户改；block_rects 的外框=包住成员的视觉框
##   （不推不挤）；block_layout 只在反编译（没有布局文件）时给初值。
##   不自动接线（作者：删去之后自动分配连接"更糟糕且危险"）：detach_node/disconnect_all 只断
##   不接；插入类操作（insert_after/set_end/block_insert）只建用户这一次动作直接要求的线——
##   被插节点原位的下游断开、不补接。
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

## —— 语句节点几何（节点图绘制/拖放判定共用；m206 起不再自动排版）——
## 顶部开口=Penpot「新UI构思 v2 批复版」页·板 v2·05 的流程节点：顶边正中 24×8 的口
## （底 #3a1420·边 #b50321）。语块框与成员之间的边距（外 14 内 9）是实现取值——设计稿里的
## 「嵌套框外 14 内 9」是命题嵌套节点里嵌套口的字形（外框 14×14+内框 9×9），不是容器边距。
## 「语块起点」「语块终点」圆环（作者 20261219 提出的槽位）设计稿未画——红系实现取值。
const NODE_W := 263.0           ## func/trig/prop/flow 节点宽
const WEDGE_W := 176.0          ## 【m208】数据节点（q 查询/cst 常量）宽——向左的楔形清单节点

## 【m208·作者 20261224「对象查询、运算、组成命题……引入代码」】查询节点目录——键=宿主条件
## 语境里现成可求值的变量名（ChapterFlow._cond_vals＋_ct_ctx＋_flow_cond 的 ap/pp＋循环变量 i），
## zh=节点行显示名。策划案行为检测里的 bomb/bombp/skill/knockout 尚未进宿主 _cond_vals——
## 宿主补键后目录再扩（不猜）。directc 同（宿主运动方向语境未建）。
const QUERY_ITEMS := [
	["uid", "实体·触发者编号uid"], ["spell_sender", "实体·符卡发送者编号"],
	["x", "角色·位置x"], ["y", "角色·位置y"], ["hp", "角色·当前血量"], ["allhp", "角色·血条"],
	["hpper", "角色·剩余血量比"], ["ap", "角色·行动点"], ["pp", "角色·技力"],
	["graze", "行为·擦弹次数"], ["hit", "行为·被弹次数"], ["miss", "行为·被弹检测"], ["spell", "行为·释放符卡数"],
	["clear", "行为·通关次数"], ["life", "行为·残机数量"], ["extend", "行为·残机增加次数"], ["bonus", "行为·额外分数次数"],
	["tc", "场地·章节时间tc(帧)"], ["tc_", "场地·章节时间tc_(事件帧)"], ["t_field", "场地·决斗时间t_field"],
	["chaptertime", "章节·章节时间(帧)"], ["chapterloop", "章节·循环次数"], ["time_frames", "关卡·对战时间"],
	["i", "循环·循环变量i"],
]

static func query_zh(key: String) -> String:
	for it in QUERY_ITEMS:
		if str(it[0]) == key:
			return str(it[1])
	return key
const BLK_W := 309.0            ## 14 + 9 + 263 + 9 + 14
const BLK_PAD_OUT := 14.0
const BLK_PAD_IN := 9.0
const BLK_HEAD := 30.0          ## 标题行
const BLK_ROW := 20.0           ## 槽行 / 语块标题行
const BLK_GAP := 12.0           ## 反编译初值排版时块内相邻节点间距
const BLK_EMPTY := 30.0         ## 空语块（提示文字）高度
const BLK_OPEN_W := 24.0        ## 顶部开口宽度（设计稿）
const BLK_OPEN_H := 8.0         ## 顶部开口深度（设计稿）
const REGION_GAP := 8.0         ## 相邻语块框间距（视觉——实现取值）

## 【m208】运算节点符号目录（下拉——列式选取）
const OP_SYMS := ["+", "-", "*", "/", "^"]

## 【m209·作者 20261224「基本编程操作」】检索器/取参/列表运算/取位——目录（下拉双列=提交键,显示名）。
## 运行时记号解析见宿主 battle_arena._host_token_resolve；选择器解析=EntityOps.resolve_for_script。
const QURY_METHODS := [["first", "第一个"], ["rand", "随机"], ["nearest", "最近"], ["nth", "第N位"]]
const LIST_CHOICES := [["chara", "场内角色列表"], ["bullet", "场内弹幕列表"]]
const UBY_PARAMS := [["uid", "编号"], ["x", "位置x"], ["y", "位置y"], ["hp", "当前血量"], ["allhp", "血条"],
	["hpper", "剩余血量比"], ["ap", "行动点"], ["pp", "技力"]]
const RING_DX := 9.0            ## 起点/终点圆心到语块框左右边的距离
const RING_HIT := 9.0           ## 圆环命中半径（拖放/按下判定）
const PORT_BODY := FlowScript.BODY_THEN
const PORT_ELSE := FlowScript.BODY_ELSE
const BLOCK_PORTS := [FlowScript.BODY_THEN, FlowScript.BODY_ELSE]
const PORT_ZH := {FlowScript.BODY_THEN: "则", FlowScript.BODY_ELSE: "否则"}
const REGION_ZH_IF := {FlowScript.BODY_THEN: "则（条件成立）", FlowScript.BODY_ELSE: "否则"}
const REGION_ZH_FOR := {FlowScript.BODY_THEN: "循环体"}
const REGION_ZH_WHILE := {FlowScript.BODY_THEN: "循环体（条件成立时反复）"}
const LOOP_VAR := "i"           ## 计次循环变量名
const LOOP_CAP := 256           ## 计次循环/while 上限（防 0 帧/死循环——性能红线）

const TYPE_TITLE := {
	"trig": "触发器的信号", "prop": "命题嵌套",
	"tsel": "目标选择器", "flow": "流程",
	"q": "查询", "op": "运算", "cst": "常量",
	"qury": "检索器", "uby": "取参", "lget": "列表", "nth": "取位",
}

static func _slot_dict(spec: Dictionary, keep: Dictionary) -> Dictionary:
	var pn := str(spec.get("name", "参数"))
	var dflt := str(spec.get("dflt", ""))
	var sd := {"name": pn, "kind": "value", "value": str(keep.get(pn, dflt)), "from": "", "from_port": "",
		"dtype": FlowSignature.dtype_of(spec), "hint": str(spec.get("hint", "")), "dflt": dflt}
	if spec.has("choices"): ## 【m208】列式选取（下拉）元数据透传
		sd["choices"] = spec["choices"]
	return sd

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
		{"name": SLOT_CMP, "kind": "value", "value": ">=", "from": "", "from_port": "", "dtype": "str", "hint": "比较：>= > <= < == !=；组合：&& ||", "dflt": ">=",
			"choices": [">=", ">", "<=", "<", "==", "!=", "&&", "||"]},
		{"name": SLOT_RIGHT, "kind": "value", "value": "", "from": "", "from_port": "", "dtype": "any", "hint": "右操作数/命题（可拉线）", "dflt": ""},
	]

static func tsel_params() -> Array:
	return [{"name": SLOT_SEL, "kind": "value", "value": "closest()", "from": "", "from_port": "", "dtype": "str",
		"hint": "self/player/enemy/enemies()/boss()/closest()/farthest()/iterate(命题)/getallenemy()/getenemy(命题)", "dflt": "closest()"}]

static func flow_params() -> Array:
	return [{"name": SLOT_EXEC, "kind": "conn", "value": "", "from": "", "from_port": "", "dtype": "flow",
		"hint": "接续（流程块=直通；分支/循环请用代码块 if/for）", "dflt": ""}]

## 语句节点参数槽：接续 + 括号内的头部位（if/while=条件 / for=遍历）
static func blk_params(kind: String, keep: Dictionary = {}) -> Array:
	var ps: Array = [{"name": SLOT_EXEC, "kind": "conn", "value": "", "from": "", "from_port": "", "dtype": "flow",
		"hint": "接续：上游节点右侧出口→本语句节点（语句前）", "dflt": ""}]
	for spec in FlowSignature.params_of(kind):
		ps.append(_slot_dict(spec, keep))
	return ps

## 新建节点（全套缺省槽；type=blk 时 kind=if/for/while）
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
		"q":
			n["params"] = [{"name": "查询", "kind": "value", "value": QUERY_ITEMS[0][0], "from": "", "from_port": "",
				"dtype": "str", "hint": "查询目录（下拉·按所属分类）：实体（触发者/符卡发送者编号）/角色/行为检测/场地（tc、tc_、t_field）/章节/关卡/循环变量。uid、spell_sender 只在对应触发实体语境可求值", "dflt": QUERY_ITEMS[0][0],
				"choices": QUERY_ITEMS}]
			n["out_dtype"] = "num"
		"op":
			n["params"] = [
				{"name": "左操作数", "kind": "value", "value": "", "from": "", "from_port": "", "dtype": "any", "hint": "数字或表达式；可拉线", "dflt": ""},
				{"name": "运算符", "kind": "value", "value": "+", "from": "", "from_port": "", "dtype": "str",
					"hint": "加/减/乘/除/次方", "dflt": "+", "choices": OP_SYMS},
				{"name": "右操作数", "kind": "value", "value": "", "from": "", "from_port": "", "dtype": "any", "hint": "数字或表达式；可拉线", "dflt": ""},
			]
			n["out_dtype"] = "num"
		"cst":
			n["params"] = [{"name": "常量", "kind": "value", "value": "", "from": "", "from_port": "", "dtype": "any",
				"hint": "数字/文本/角色选择器（如 self、player、enemies——裸名不带括号）", "dflt": ""}]
			n["out_dtype"] = "any"
		"qury":
			n["params"] = [
				{"name": "选择器", "kind": "value", "value": "self", "from": "", "from_port": "", "dtype": "str",
					"hint": "任何角色选择器：self/player/enemies/closest()/iterate(命题)…——锁定场上某个体", "dflt": "self"},
				{"name": "方式", "kind": "value", "value": "first", "from": "", "from_port": "", "dtype": "str",
					"hint": "第一个/随机/最近/第N位", "dflt": "first", "choices": QURY_METHODS},
				{"name": "序号", "kind": "value", "value": "1", "from": "", "from_port": "", "dtype": "num",
					"hint": "方式=第N位时生效（第1位=1）", "dflt": "1"},
			]
			n["out_dtype"] = "num"
		"uby":
			n["params"] = [
				{"name": "编号", "kind": "value", "value": "", "from": "", "from_port": "", "dtype": "num",
					"hint": "实体编号（uid）——可由「检索器」/查询（触发者编号）拉线；相当于当年弹幕的 getChara()", "dflt": ""},
				{"name": "参数", "kind": "value", "value": "x", "from": "", "from_port": "", "dtype": "str",
					"hint": "该实体的参数目录（下拉）", "dflt": "x", "choices": UBY_PARAMS},
			]
			n["out_dtype"] = "num"
		"lget":
			n["params"] = [
				{"name": "左列表", "kind": "value", "value": "chara", "from": "", "from_port": "", "dtype": "list",
					"hint": "场内角色列表/场内弹幕列表（下拉，或由列表节点拉线）", "dflt": "chara", "choices": LIST_CHOICES},
				{"name": "操作", "kind": "value", "value": "+", "from": "", "from_port": "", "dtype": "str",
					"hint": "合并 / 交集 / 差集 / 拼接", "dflt": "+",
					"choices": [["+", "合并 +"], ["&", "交集 &"], ["-", "差集 -"], ["pair", "拼接 pair"]]},
				{"name": "右列表", "kind": "value", "value": "chara", "from": "", "from_port": "", "dtype": "list",
					"hint": "同左列表", "dflt": "chara", "choices": LIST_CHOICES},
			]
			n["out_dtype"] = "list"
		"nth":
			n["params"] = [
				{"name": "列表", "kind": "value", "value": "chara", "from": "", "from_port": "", "dtype": "list",
					"hint": "列表（下拉，或由列表节点拉线）——列表喂给数值参数前先用本节点取出单个", "dflt": "chara", "choices": LIST_CHOICES},
				{"name": "序号", "kind": "value", "value": "1", "from": "", "from_port": "", "dtype": "num",
					"hint": "第1位=1", "dflt": "1"},
			]
			n["out_dtype"] = "num"
		"flow":
			n["params"] = flow_params()
		"blk":
			n["blk_kind"] = norm_kind(kind)
			n["params"] = blk_params(str(n["blk_kind"]))
			n["title"] = blk_title(str(n["blk_kind"]))
			n["top_open"] = true
	return n

static func make_block(pos: Vector2, id: String, kind := "if") -> Dictionary:
	return make_node("blk", pos, id, kind)

static func is_block_node(n: Dictionary) -> bool:
	return str(n.get("type", "")) == "blk"

## 语句种类规范化（if/for/while；其余一律按 if——旧文件缺省）
static func norm_kind(kind: String) -> String:
	match kind.strip_edges().to_lower():
		"for":
			return "for"
		"while":
			return "while"
	return "if"

static func block_kind_of(n: Dictionary) -> String:
	if not is_block_node(n):
		return ""
	return norm_kind(str(n.get("blk_kind", "if")))

static func blk_title(kind: String) -> String:
	match norm_kind(kind):
		"for":
			return "循环（for）"
		"while":
			return "当…时（while）"
	return "如果（if）"

## 换语句种类（语句前接续保留；同名头部位的已填值保留——if⇄while 的「条件」）；
## if→for/while：没有「否则」语块——原「否则」首成员的接续清空（成员留在原处，只断不接）
static func set_block_kind(nodes: Array, n: Dictionary, kind: String) -> void:
	if not is_block_node(n):
		return
	var new_kind := norm_kind(kind)
	if new_kind == block_kind_of(n):
		return
	if new_kind != "if":
		release_port(nodes, n, PORT_ELSE)
	var keep := {}
	for p0 in n.get("params", []):
		var pd: Dictionary = p0
		keep[str(pd.get("name", ""))] = str(pd.get("value", ""))
	var old := _p0(n)
	n["blk_kind"] = new_kind
	n["params"] = blk_params(new_kind, keep)
	if not old.is_empty():
		var p0: Dictionary = n["params"][0]
		p0["from"] = str(old.get("from", ""))
		p0["from_port"] = str(old.get("from_port", ""))
	n["title"] = blk_title(new_kind)

## 语句节点的语块表（if=则+否则 / for·while=循环体）
static func block_regions(blk: Dictionary) -> Array:
	return [PORT_BODY, PORT_ELSE] if block_kind_of(blk) == "if" else [PORT_BODY]

static func region_title(blk: Dictionary, port: String) -> String:
	match block_kind_of(blk):
		"for":
			return str(REGION_ZH_FOR.get(port, port))
		"while":
			return str(REGION_ZH_WHILE.get(port, port))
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
## 【m208】数据节点的表达式展开（递归——值槽有外供线=取上游数据节点的表达式；无=槽内文本）。
## op/prop 一律加括号（防优先级错）；q=目录键；cst=原样文本。深度上限 24（成环由 seen 另报）。
static func slot_expr(p: Dictionary, by_id: Dictionary, errs: Array, depth: int) -> String:
	var f := str(p.get("from", ""))
	if f == "" or depth > 24:
		return str(p.get("value", "")).strip_edges()
	if not by_id.has(f):
		return str(p.get("value", "")).strip_edges()
	return expr_of(by_id[f], by_id, errs, depth + 1)

static func expr_of(n: Dictionary, by_id: Dictionary, errs: Array, depth: int) -> String:
	if depth > 24:
		errs.append("%s 的数据线嵌套过深（>24）" % label(n))
		return ""
	var ps: Array = n.get("params", [])
	match str(n.get("type", "")):
		"prop":
			var l := slot_expr(ps[0], by_id, errs, depth) if ps.size() > 0 else ""
			var c := str((ps[1] as Dictionary).get("value", ">=")).strip_edges() if ps.size() > 1 else ">="
			var r := slot_expr(ps[2], by_id, errs, depth) if ps.size() > 2 else ""
			return "(%s %s %s)" % [l, c, r]
		"op":
			var l2 := slot_expr(ps[0], by_id, errs, depth) if ps.size() > 0 else ""
			var sy := str((ps[1] as Dictionary).get("value", "+")).strip_edges() if ps.size() > 1 else "+"
			var r2 := slot_expr(ps[2], by_id, errs, depth) if ps.size() > 2 else ""
			return "(%s %s %s)" % [l2, sy, r2]
		"q":
			return str((ps[0] as Dictionary).get("value", "")).strip_edges() if not ps.is_empty() else ""
		"cst":
			return str((ps[0] as Dictionary).get("value", "")).strip_edges() if not ps.is_empty() else ""
		"tsel":
			return str((ps[0] as Dictionary).get("value", "")).strip_edges() if not ps.is_empty() else ""
		"qury":
			var q_sel := slot_expr(ps[0], by_id, errs, depth) if ps.size() > 0 else ""
			var q_m := str((ps[1] as Dictionary).get("value", "first")).strip_edges() if ps.size() > 1 else "first"
			var q_i := slot_expr(ps[2], by_id, errs, depth) if ps.size() > 2 else "1"
			return "@qury(%s,%s,%s)" % [q_sel, q_m, q_i]
		"uby":
			var u_id := slot_expr(ps[0], by_id, errs, depth) if ps.size() > 0 else "0"
			var u_p := str((ps[1] as Dictionary).get("value", "x")).strip_edges() if ps.size() > 1 else "x"
			return "@uby(%s,%s)" % [u_id, u_p]
		"lget":
			var l_a := slot_expr(ps[0], by_id, errs, depth) if ps.size() > 0 else ""
			var l_o := str((ps[1] as Dictionary).get("value", "+")).strip_edges() if ps.size() > 1 else "+"
			var l_b := slot_expr(ps[2], by_id, errs, depth) if ps.size() > 2 else ""
			return "@lget(%s,%s,%s)" % [l_a, l_o, l_b]
		"nth":
			var n_l := slot_expr(ps[0], by_id, errs, depth) if ps.size() > 0 else ""
			var n_i := slot_expr(ps[1], by_id, errs, depth) if ps.size() > 1 else "1"
			return "@nth(%s,%s)" % [n_l, n_i]
	return ""

static func out_value(n: Dictionary) -> String:
	return expr_of(n, {}, [], 0)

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
			return "%s语句节点 %d「%s」" % [path, bi, FlowScript.block_zh(block_kind_of(n))] if bi > 0 else "语句节点「%s」" % FlowScript.block_zh(block_kind_of(n))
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

## 节点的语块归属（空=不在任何语块里）：{"blk": 语句节点, "port": "body"/"else", "index": 链内序}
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

## 某语块的末位成员（=语块终点；空语块=空字典）
static func block_end(nodes: Array, blk_id: String, port: String) -> Dictionary:
	var chain := block_members(nodes, blk_id, port)
	return (chain[chain.size() - 1] as Dictionary) if not chain.is_empty() else {}

## n 是否在 blk 的语块里（任意深度）
static func block_contains(nodes: Array, blk: Dictionary, n: Dictionary) -> bool:
	for port in block_regions(blk):
		for m in block_members(nodes, str(blk.get("id", "")), port):
			if str(m.get("id", "")) == str(n.get("id", "")):
				return true
			if is_block_node(m) and block_contains(nodes, m, n):
				return true
	return false

## =============================================================
## 连接的建立与断开（m206·作者 20261219："删去之后自动为失去连线的节点分配连接"=不行）
##   断开类（detach_node/disconnect_all/release_port）：只断不接。
##   插入类（insert_after/set_end/block_insert）：只建"这一次插入动作"直接要求的线——
##   被插节点接在指定上游之后，上游原来的下游改接在它后面（那条线从它经过）；
##   被插节点**原位**的下游断开、不补接。
## =============================================================

## 把节点从它所在的接续链上摘下：自己的接续清空；它原来的下游一并断开（成为未接入的
## 节点，接到哪由用户决定）。值槽的数据线不动。
static func detach_node(nodes: Array, n: Dictionary) -> void:
	var p0 := _p0(n)
	var nid := str(n.get("id", ""))
	for m0 in successors(nodes, nid, ""):
		var mp := _p0(m0)
		mp["from"] = ""
		mp["from_port"] = ""
	p0["from"] = ""
	p0["from_port"] = ""

## 清掉指向 n 的全部连线（接续线与数据线；删节点前用——只断不接）
static func disconnect_all(nodes: Array, n: Dictionary) -> void:
	var nid := str(n.get("id", ""))
	for m0 in nodes:
		for p0 in (m0 as Dictionary).get("params", []):
			var p: Dictionary = p0
			if str(p.get("from", "")) == nid:
				p["from"] = ""
				p["from_port"] = ""

## 松开语句节点某个语块的成员链（首成员的接续清空；成员之间保持相连，留在原处）
static func release_port(nodes: Array, blk: Dictionary, port: String) -> void:
	var chain := block_members(nodes, str(blk.get("id", "")), port)
	if not chain.is_empty():
		var h := _p0(chain[0])
		h["from"] = ""
		h["from_port"] = ""

## 插入：把 n 接到 upstream 之后。upstream=普通节点时 port 留空（n 接在它的右侧出口
## 之后）；upstream=语句节点时 port="body"/"else"（n 成为该语块的首位）。upstream 原来的
## 下游改接在 n 之后；n 原位只断不接。返回 false=拒绝（把自己插进自己的语块）。
static func insert_after(nodes: Array, upstream: Dictionary, port: String, n: Dictionary) -> bool:
	var uid := str(upstream.get("id", ""))
	if uid == "" or uid == str(n.get("id", "")):
		return false
	if port != "" and (not is_block_node(upstream) or not block_regions(upstream).has(port)):
		return false
	if is_block_node(n) and block_contains(nodes, n, upstream):
		return false
	var nid := str(n.get("id", ""))
	var succ: Array = []
	for s0 in successors(nodes, uid, port):
		if str((s0 as Dictionary).get("id", "")) != nid:
			succ.append(s0)
	detach_node(nodes, n)
	var p0 := _p0(n)
	p0["from"] = uid
	p0["from_port"] = port
	for s1 in succ:
		var sp := _p0(s1)
		sp["from"] = nid
		sp["from_port"] = ""
	return true

## n 成为语句节点某语块的终点（末位成员）。n 已是本语块成员=它之后的成员断开（只断不接）；
## 不是成员=接到当前末位之后（空语块=成为首位）；n 原位只断不接。false=拒绝。
static func set_end(nodes: Array, blk: Dictionary, n: Dictionary, port: String) -> bool:
	if not is_block_node(blk) or is_same(blk, n) or not block_regions(blk).has(port):
		return false
	var nid := str(n.get("id", ""))
	var chain := block_members(nodes, str(blk.get("id", "")), port)
	for i in chain.size():
		if str((chain[i] as Dictionary).get("id", "")) == nid:
			if i < chain.size() - 1:
				var nx := _p0(chain[i + 1])
				nx["from"] = ""
				nx["from_port"] = ""
			return true
	if chain.is_empty():
		return insert_after(nodes, blk, port, n)
	return insert_after(nodes, chain[chain.size() - 1], "", n)

## 把节点插进语块某区域的链（index=链内插入位，越界钳制，-1/缺省=末尾；返回实际插入位，
## -1=拒绝）。兼容入口：内部按"插到链内第 index−1 位成员之后／首位"走 insert_after。
static func block_insert(nodes: Array, blk: Dictionary, n: Dictionary, port: String, index := -1) -> int:
	if not is_block_node(blk) or is_same(blk, n):
		return -1
	if is_block_node(n) and block_contains(nodes, n, blk):
		return -1
	if not block_regions(blk).has(port):
		port = PORT_BODY
	var chain := block_members(nodes, str(blk.get("id", "")), port)
	var idx := chain.size() if index < 0 else clampi(index, 0, chain.size())
	var ok := insert_after(nodes, blk, port, n) if idx <= 0 else insert_after(nodes, chain[idx - 1], "", n)
	return idx if ok else -1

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

## =============================================================
## 几何：节点尺寸 / 块区域矩形 / 自动排版 / 拖放落点
## =============================================================
## 节点矩形（普通节点=面板矩形；语句节点=外框——见 block_rects；_depth 防坏链接成环）
static func node_rect(n: Dictionary, nodes: Array = [], _depth := 0) -> Rect2:
	if not is_block_node(n):
		var ty := str(n.get("type", ""))
		var w := 226.0 if ty == "tsel" else (WEDGE_W if (ty == "q" or ty == "cst") else NODE_W)
		return Rect2(n.get("pos", Vector2.ZERO), Vector2(w, plain_h(n)))
	if nodes.is_empty() or _depth > 16:
		return Rect2(n.get("pos", Vector2.ZERO), Vector2(BLK_W, BLK_HEAD + BLK_ROW * ((n.get("params", []) as Array).size())))
	return block_rects(nodes, n, _depth)["frame"]

## 节点宽（语句节点=外框宽——随语块内成员的右缘伸展）
static func node_w(n: Dictionary, nodes: Array = [], _depth := 0) -> float:
	return node_rect(n, nodes, _depth).size.x

## 普通节点高（标题行 30 + 槽行 20×n；旧 flow 块的顶部开口加 14——与 node_graph 一致）
static func plain_h(n: Dictionary) -> float:
	var ps: Array = n.get("params", [])
	return 30.0 + ps.size() * 20.0 + (14.0 if (bool(n.get("top_open", false)) and not is_block_node(n)) else 0.0)

## 节点高（语句节点=外框高）
static func node_h(n: Dictionary, nodes: Array = [], _depth := 0) -> float:
	return node_rect(n, nodes, _depth).size.y

## 语句节点的矩形表——**手动摆位**（作者 20261219："建议手动摆"）：外框只是包住成员的
## 视觉框，不推不挤任何节点；成员画到哪儿，框就延展到哪儿（语块框四向包住自己的成员：
## 成员摆在默认行上方/左方时框向上/左延展，上方最多收到头部下沿）。
##   frame=外框；head=标题+槽位的头部（锚点=blk.pos）；open=顶部开口（设计稿 24×8）；
##   每个语块 port → {"frame": 语块框, "start": 「语块起点」圆心, "end": 「语块终点」圆心}
static func block_rects(nodes: Array, blk: Dictionary, _depth := 0) -> Dictionary:
	var pos: Vector2 = blk.get("pos", Vector2.ZERO)
	var hh := BLK_HEAD + BLK_ROW * ((blk.get("params", []) as Array).size())
	var head := Rect2(pos, Vector2(BLK_W, hh))
	var out := {"frame": head, "head": head,
		"open": Rect2(pos.x + BLK_W / 2.0 - BLK_OPEN_W / 2.0, pos.y - BLK_OPEN_H / 2.0, BLK_OPEN_W, BLK_OPEN_H * 2.0)}
	if _depth > 16:
		return out
	var fx0 := pos.x
	var fx1 := pos.x + BLK_W
	var y := pos.y + hh
	for port in block_regions(blk):
		var rx0 := pos.x + BLK_PAD_OUT
		var rx1 := pos.x + BLK_W - BLK_PAD_OUT
		var ry0 := y
		var ry1 := y + BLK_ROW + BLK_EMPTY
		for m0 in block_members(nodes, str(blk.get("id", "")), port):
			var mr := node_rect(m0, nodes, _depth + 1)
			rx0 = minf(rx0, mr.position.x - BLK_PAD_IN)
			rx1 = maxf(rx1, mr.end.x + BLK_PAD_IN)
			## 四向包住成员：上方最多收到头部下沿（不盖住标题与括号——成员压在头部上是用户自己的摆位）
			ry0 = minf(ry0, maxf(pos.y + hh, mr.position.y - BLK_PAD_IN))
			ry1 = maxf(ry1, mr.end.y + BLK_PAD_IN)
		out[port] = {"frame": Rect2(rx0, ry0, rx1 - rx0, ry1 - ry0),
			"start": Vector2(rx0 + RING_DX, ry0 + BLK_ROW / 2.0), "end": Vector2(rx1 - RING_DX, ry0 + BLK_ROW / 2.0)}
		fx0 = minf(fx0, rx0 - BLK_PAD_OUT)
		fx1 = maxf(fx1, rx1 + BLK_PAD_OUT)
		y = ry1 + REGION_GAP
	out["frame"] = Rect2(Vector2(fx0, pos.y), Vector2(fx1 - fx0, y - REGION_GAP + BLK_PAD_OUT - pos.y))
	return out

## 反编译初值排版——**只在脚本→节点且没有布局文件时用**（迁移旧格式/无布局文件；编辑器里
## 不自动排版：作者 20261219）。成员自上而下排在语块标题行下方；嵌套语句递归。
static func block_layout(nodes: Array, blk: Dictionary, _depth := 0) -> void:
	if _depth > 16:
		return
	var pos: Vector2 = blk.get("pos", Vector2.ZERO)
	var x := pos.x + BLK_PAD_OUT + BLK_PAD_IN
	var y := pos.y + BLK_HEAD + BLK_ROW * ((blk.get("params", []) as Array).size())
	for port in block_regions(blk):
		y += BLK_ROW + 6.0
		for m in block_members(nodes, str(blk.get("id", "")), port):
			m["pos"] = Vector2(x, y)
			if is_block_node(m):
				block_layout(nodes, m, _depth + 1)
			y += node_h(m, nodes) + BLK_GAP
		y += REGION_GAP

## 拖放落点（圆环类，m206）：p 命中哪个语句节点的顶部开口／「语块起点」／「语块终点」圆环 →
## {"kind": "open"|"start"|"end", "blk": 语句节点, "port": 语块}（空=没命中圆环）。
## 顶部开口=第一个语块（则／循环体）的起点。被拖的若是语句节点，它自己和它后代语块的圆环
## 不算（不能把语句节点放进自己的语块）。连线上的落点由编辑器按折线几何判定（insert_after）。
static func ring_drop_target(nodes: Array, p: Vector2, dragged_id: String) -> Dictionary:
	var dragged: Dictionary = {}
	for n0 in nodes:
		if str((n0 as Dictionary).get("id", "")) == dragged_id:
			dragged = n0
			break
	var best: Dictionary = {}
	var best_d := RING_HIT
	for n1 in nodes:
		var blk: Dictionary = n1
		if not is_block_node(blk) or str(blk.get("id", "")) == dragged_id:
			continue
		if not dragged.is_empty() and is_block_node(dragged) and block_contains(nodes, dragged, blk):
			continue
		var rs := block_rects(nodes, blk)
		var regs := block_regions(blk)
		var cands: Array = []
		if not regs.is_empty():
			cands.append(["open", (rs["open"] as Rect2).get_center(), regs[0]])
		for port in regs:
			var rr: Dictionary = rs[port]
			cands.append(["start", rr["start"] as Vector2, port])
			cands.append(["end", rr["end"] as Vector2, port])
		for c0 in cands:
			var c: Array = c0
			var d := p.distance_to(c[1] as Vector2)
			if d <= best_d:
				best_d = d
				best = {"kind": str(c[0]), "blk": blk, "port": str(c[2])}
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
				errs.append("%s的接续带了语块出口「%s」，但上游不是语句节点" % [label(n2), str(PORT_ZH.get(fp, fp))])
				fp = ""
			elif not block_regions(by_id[f]).has(fp):
				errs.append("%s接到了语句节点的「%s」口，但「%s」语句没有这个语块" % [label(n2), str(PORT_ZH.get(fp, fp)), FlowScript.block_zh(block_kind_of(by_id[f]))])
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
						"，或把它拖到某个语块的「起点」圆环／顶部开口" if ty == "blk" else ""])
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
			var body := _compile_chain(nd, PORT_BODY, "%s语句节点 %d「%s」内 " % [path, num, zh], consumers, by_id, seen, errs, warns)
			var els: Array = []
			if kind == "if":
				els = _compile_chain(nd, PORT_ELSE, "%s语句节点 %d「%s」否则 " % [path, num, zh], consumers, by_id, seen, errs, warns)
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
	var errs_tmp: Array = []
	var v := expr_of(by_id[f], by_id, errs_tmp, 0)
	for e2 in errs_tmp:
		warns.append(e2)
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
