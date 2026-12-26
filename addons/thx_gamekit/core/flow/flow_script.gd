class_name FlowScript
extends RefCounted
## =============================================================
## 【流程系统 F0·作者修正口径 20261213；F1·批复 20261214】脚本=挂载在实体上的
## 流程单元（数据形态+等级规则）
## 作者原话："各种实体，包括符卡、角色、章节等，都允许挂载脚本""为了节省代码空间，
## 我们可以共用脚本，尤其是一些通用的脚本""脚本的触发者不能僭越实体，等级为
## 角色(符卡)<章节<场地<关卡……这样，单个脚本就可以同时为不同种类的实体共用一个
## 触发器节点""大致流程的结构就是：触发器节点→操作节点两个部分，触发器节点的参数
## 决定检测什么，两三个、三四个操作即可完成流程。"
## 触发器节点留空（批复 1："这个我忘记考虑了，那还是改为 false 吧"）=**false**：
##   不检测任何东西、永不触发；等级按角色级计（不构成越界）。
## 章节例外（批复 3："对，只放行关卡操作，因为触发本身决定了其实体类型"）：
##   挂章节的脚本可含关卡级**操作**；关卡级触发器节点（g_*/stage/settle）不放行。
## 场地（批复 4："日后可能会有额外，但是现在暂时不放行"）：不放行关卡操作。
## 本类只管数据与规则，不含执行（执行=ChapterFlow/宿主执行器）：
##   触发器节点：trigger_preset=预设触发器名（PresetTriggers 表）+ trigger_params
##             =该预设的形参值；操作节点：{op, args}（形参表=FlowSignature）。
## 【流程 F3 20261217·代码块】作者批复（20261126）"有分支或代码块（if/for）→顶部开口"
## ——操作节点序列里可嵌代码块：
##   {op:"if",  args:[条件], body:[操作节点…], else:[操作节点…]}  条件成立执行 body，否则执行 else
##   {op:"for", args:[遍历], body:[操作节点…]}                    对遍历的每一项执行一次 body
##   {op:"while", args:[条件], body:[操作节点…]}                  【m206】条件成立反复执行 body（上限 256 次）
## 块可任意嵌套；块的等级=块内最高操作的等级（块自身=结构）；检查/序列化/文本预览均递归。
## 【m206 20261219·术语对齐】节点=一行代码/句式/数据；语块（代码块）=花括号括注的若干行——
## 所以 if/for/while 是**语句节点**（括号+语块起点/终点槽位），body/else 是它的语块。
## 检查消息里的"语句节点 N「如果」"与 FlowGraph.label 同一措辞（编辑器按 label 包含关系点红/琥珀框）。
## 实现注：递归用显式函数（GDScript lambda 按值捕获——不能靠 lambda 改外层局部变量）。
## =============================================================
var script_name := "untitled_script"
var trigger_preset := ""             ## 留空=false：不检测、永不触发
var trigger_params: Dictionary = {}  ## 形参名 → 值
var ops: Array = []                  ## [{op, args}]——按执行序；args 按 FlowSignature 形参表顺序；代码块见头注

const MOUNTS := ["chara", "spell", "chapter", "field", "level"]
const BODY_THEN := "body"   ## if 的「则」/ for·while 的循环体
const BODY_ELSE := "else"   ## if 的「否则」
const WHILE_CAP := 256      ## while 单次触发内的执行上限（防死循环——性能红线；宿主执行器同用）

static func make(p_name: String, preset: String, t_params: Dictionary, op_list: Array) -> FlowScript:
	var s := FlowScript.new()
	s.script_name = p_name
	s.trigger_preset = preset
	s.trigger_params = t_params.duplicate()
	s.ops = op_list.duplicate(true)
	return s

## —— 代码块（操作节点序列里的嵌套结构）——
static func is_block(st: Dictionary) -> bool:
	return str(st.get("op", "")).strip_edges().to_lower() in FlowSignature.BLOCK_OPS

static func block_kind(st: Dictionary) -> String:
	return str(st.get("op", "")).strip_edges().to_lower() if is_block(st) else ""

## 语句节点的中文名（检查消息用）
static func block_zh(kind: String) -> String:
	match kind:
		"for":
			return "循环"
		"while":
			return "当…时"
	return "如果"

## 手动警告节点（通用流程·新二 L1455）的检查面板文案——"调试窗口将会留有内容为
## '您在此处标注了一项值得注意的事情：（警告内容）'黄色警告"
const WARNING_TEXT := "您在此处标注了一项值得注意的事情："

## 代码块节点（深拷贝块体）
static func make_block(kind: String, args: Array, body: Array, else_body: Array = []) -> Dictionary:
	return {"op": kind.strip_edges().to_lower(), "args": args.duplicate(),
		"body": body.duplicate(true), "else": else_body.duplicate(true)}

## 块体（port=BODY_THEN/BODY_ELSE；非块/for 的 else=空数组）
static func block_body(st: Dictionary, port: String) -> Array:
	if not is_block(st):
		return []
	if port == BODY_ELSE and block_kind(st) != "if":
		return []
	var b: Variant = st.get(port, [])
	return b if b is Array else []

## 操作节点总数（含嵌套；代码块自身也计 1）
func op_count() -> int:
	return _count_of(ops)

static func _count_of(list: Array) -> int:
	var n := 0
	for st0 in list:
		if not (st0 is Dictionary):
			continue
		var st: Dictionary = st0
		if is_block(st):
			n += 1 + _count_of(block_body(st, BODY_THEN)) + _count_of(block_body(st, BODY_ELSE))
		else:
			n += 1
	return n

## 触发器节点是否留空（=false·永不触发）
func is_blank() -> bool:
	return trigger_preset.strip_edges() == ""

## 触发器节点等级：留空=角色级（不构成越界）；未登记预设按角色级放行（errors() 会点名）
func trigger_level() -> int:
	if is_blank():
		return PresetTriggers.LV_CHARA
	return maxi(PresetTriggers.level_of(trigger_preset), PresetTriggers.LV_CHARA)

## 触发时机键（留空/未登记=""）
func trigger_fire() -> String:
	if is_blank():
		return ""
	return PresetTriggers.fire_of(trigger_preset)

## 操作节点最高等级（含代码块内的操作；无操作/未登记操作=角色级）
func op_level_max() -> int:
	return _max_level_of(ops)

static func _max_level_of(list: Array) -> int:
	var mx := PresetTriggers.LV_CHARA
	for st0 in list:
		if not (st0 is Dictionary):
			continue
		var st: Dictionary = st0
		if is_block(st):
			mx = maxi(mx, maxi(_max_level_of(block_body(st, BODY_THEN)), _max_level_of(block_body(st, BODY_ELSE))))
		else:
			mx = maxi(mx, OpLevels.level_of(str(st.get("op", ""))))
	return mx

## 脚本等级=触发器节点与操作节点的最高等级（不含章节例外）
func level() -> int:
	return maxi(trigger_level(), op_level_max())

static func mount_level(mount: String) -> int:
	return int(PresetTriggers.MOUNT_LEVELS.get(mount, -1))

static func mount_zh(mount: String) -> String:
	return str(PresetTriggers.MOUNT_ZH.get(mount, mount))

## 等级规则（纯函数）：触发器节点不得高于挂载实体；操作节点不得高于挂载实体，
## 唯一例外=挂载在章节上时放行关卡级操作（策划案原文 L925"关卡操作也可以用在
## 章节操作中"——批复 3：只放行操作；批复 4：场地暂不放行）。
static func rule_allows(trig_lv: int, op_lv: int, mount_lv: int) -> bool:
	if trig_lv > mount_lv:
		return false
	if op_lv <= mount_lv:
		return true
	return mount_lv == PresetTriggers.LV_CHAPTER and op_lv == PresetTriggers.LV_LEVEL

## 可否挂载到某类实体（chara/spell/chapter/field/level）
func mount_allowed(mount: String) -> bool:
	var ml := mount_level(mount)
	if ml < 0:
		return false
	return rule_allows(trigger_level(), op_level_max(), ml)

## 越界明细（空=可挂载；编辑器红字用）——每条点名是哪个节点（含代码块内）、什么等级、挂在什么上
func level_violations(mount: String) -> PackedStringArray:
	var out: Array = []
	var ml := mount_level(mount)
	if ml < 0:
		out.append("未知挂载实体：%s（可选 %s）" % [mount, "/".join(MOUNTS)])
		return PackedStringArray(out)
	var mzh := mount_zh(mount)
	if trigger_level() > ml:
		out.append("触发器节点「%s」（%s级）高于挂载实体「%s」——脚本的触发者不能僭越实体" % [
			trigger_preset, PresetTriggers.LEVEL_NAMES[trigger_level()], mzh])
	_violations_of(ops, ml, mzh, "", out)
	return PackedStringArray(out)

static func _violations_of(list: Array, ml: int, mzh: String, prefix: String, out: Array) -> void:
	for i in list.size():
		var st: Dictionary = list[i]
		if is_block(st):
			## 代码块自身=结构——等级看块内操作
			var word := block_zh(block_kind(st))
			_violations_of(block_body(st, BODY_THEN), ml, mzh, "%s语句节点 %d「%s」内 " % [prefix, i + 1, word], out)
			_violations_of(block_body(st, BODY_ELSE), ml, mzh, "%s语句节点 %d「%s」否则 " % [prefix, i + 1, word], out)
			continue
		var opn := str(st.get("op", ""))
		var ol := OpLevels.level_of(opn)
		if ol < 0 or ol <= ml:
			continue
		if ml == PresetTriggers.LV_CHAPTER and ol == PresetTriggers.LV_LEVEL:
			continue ## 章节例外：可以执行关卡操作（策划案原文）
		out.append("%s操作节点 %d「%s」（%s级）高于挂载实体「%s」" % [prefix, i + 1, opn, PresetTriggers.LEVEL_NAMES[ol], mzh])

## 可挂载的实体种类
func allowed_mounts() -> Array:
	var out: Array = []
	for m in MOUNTS:
		if mount_allowed(m):
			out.append(m)
	return out

## 错误（预设未登记/必填形参未填/操作节点无名/代码块条件未填）——红字点名；不阻断存盘，挂载处提示
func errors() -> PackedStringArray:
	var out: Array = []
	if not is_blank():
		if not PresetTriggers.has(trigger_preset):
			out.append("触发器节点的预设未登记：%s（预设表见 PresetTriggers）" % trigger_preset)
		else:
			for spec in PresetTriggers.params_of(trigger_preset):
				if bool((spec as Dictionary).get("opt", false)):
					continue
				var pn := str((spec as Dictionary).get("name", ""))
				if str(trigger_params.get(pn, "")).strip_edges() == "":
					out.append("触发器节点「%s」的参数「%s」未填" % [trigger_preset, pn])
	_errors_of(ops, "", out)
	return PackedStringArray(out)

static func _errors_of(list: Array, prefix: String, out: Array) -> void:
	for i in list.size():
		var st: Dictionary = list[i]
		var word := "语句节点" if is_block(st) else "操作节点"
		var opn := str(st.get("op", ""))
		if opn.strip_edges() == "":
			out.append("%s%s %d 没有操作名" % [prefix, word, i + 1])
			continue
		if FlowSignature.has_signature(opn):
			var args: Array = st.get("args", [])
			for si in FlowSignature.params_of(opn).size():
				var sp: Dictionary = FlowSignature.params_of(opn)[si]
				if bool(sp.get("opt", false)):
					continue
				if str(args[si] if si < args.size() else "").strip_edges() == "":
					out.append("%s%s %d「%s」的参数「%s」未填" % [prefix, word, i + 1, block_zh(block_kind(st)) if is_block(st) else opn, str(sp.get("name", ""))])
		if is_block(st):
			_errors_of(block_body(st, BODY_THEN), "%s语句节点 %d「%s」内 " % [prefix, i + 1, block_zh(block_kind(st))], out)
			_errors_of(block_body(st, BODY_ELSE), "%s语句节点 %d「%s」否则 " % [prefix, i + 1, block_zh(block_kind(st))], out)

## 提醒（留空不触发/没有操作节点/操作未登记等级/语块内为空/括号留空/手动警告节点）——琥珀字；不阻断存盘
func warnings() -> PackedStringArray:
	var out: Array = []
	if is_blank():
		out.append("触发器节点留空——留空=false：脚本不会触发（挂载后也不执行）")
	if ops.is_empty():
		out.append("没有操作节点——触发后不执行任何操作")
	_warnings_of(ops, "", out)
	return PackedStringArray(out)

static func _warnings_of(list: Array, prefix: String, out: Array) -> void:
	for i in list.size():
		var st: Dictionary = list[i]
		if is_block(st):
			var kind := block_kind(st)
			var word := block_zh(kind)
			var bargs: Array = st.get("args", [])
			if block_body(st, BODY_THEN).is_empty():
				out.append("%s语句节点 %d「%s」的语块里没有操作节点——把节点接到它的「语块起点」圆环（或拖到顶部开口）" % [prefix, i + 1, word])
			## 括号（头部位）留空不算错——作者 20261219："留空视为 true 并标识代码警告(Warning)"
			if str(bargs[0] if not bargs.is_empty() else "").strip_edges() == "":
				var head_mean := ""
				match kind:
					"if":
						head_mean = "恒成立（「否则」语块里的操作节点不会执行）"
					"for":
						head_mean = "按 enemies() 对每个敌方角色执行一次"
					_:
						head_mean = "恒成立——每次触发都会执行满 %d 次后强制停止" % WHILE_CAP
				out.append("%s语句节点 %d「%s」的括号「%s」留空=%s" % [prefix, i + 1, word, "遍历" if kind == "for" else "条件", head_mean])
			_warnings_of(block_body(st, BODY_THEN), "%s语句节点 %d「%s」内 " % [prefix, i + 1, word], out)
			_warnings_of(block_body(st, BODY_ELSE), "%s语句节点 %d「%s」否则 " % [prefix, i + 1, word], out)
			continue
		var opn := str(st.get("op", ""))
		if opn.strip_edges() == "warning":
			## 通用流程·手动警告节点（#warning 式，新二 L1455）：节点存在=检查面板留一条黄色警告
			var wargs: Array = st.get("args", [])
			var wtxt := str(wargs[0]).strip_edges() if not wargs.is_empty() else ""
			out.append("%s操作节点 %d「warning」：%s%s" % [prefix, i + 1, WARNING_TEXT, wtxt if wtxt != "" else "（未填写内容）"])
		elif opn.strip_edges() != "" and not OpLevels.is_registered(opn):
			out.append("%s操作节点 %d「%s」未登记等级——按角色级放行（请在 OpLevels 登记）" % [prefix, i + 1, opn])

## 全部检查消息（错误在前、提醒在后）
func validate() -> PackedStringArray:
	var out := errors()
	out.append_array(warnings())
	return out

## 第 i 个操作节点 → 既有步骤形态 {op,arg,params}（FlowSignature.join_args：第 0 形参=arg）；代码块=空
func op_step(i: int) -> Dictionary:
	if i < 0 or i >= ops.size():
		return {}
	var st: Dictionary = ops[i]
	if is_block(st):
		return {}
	return FlowSignature.join_args(str(st.get("op", "")), st.get("args", []) as Array)

## 第 i 个操作节点 → 现有执行器消费的文本 op(形参…)（letenemy/letchara=op(选择器){操作}）；
## 代码块=可读伪文本 if(条件){…}else{…} / for(遍历){…}（仅供预览——执行走结构化形态）
func op_text(i: int) -> String:
	if i < 0 or i >= ops.size():
		return ""
	return ops_text_at(ops, i)

## 操作节点序列 → 可读伪文本（块体递归；用于编译预览/探针——不是执行形态）
static func ops_text_at(list: Array, i: int) -> String:
	var st: Dictionary = list[i]
	if is_block(st):
		return block_text(st)
	return FlowSignature.text_of(str(st.get("op", "")), st.get("args", []) as Array)

## 代码块 → 可读伪文本。【m210】否则语块里只有一个「如果」=连写 elseif（多分支一条链读下来）
static func block_text(st: Dictionary) -> String:
	var kind := block_kind(st)
	if kind != "if":
		return "%s(%s){%s}" % [kind, ",".join(PackedStringArray(st.get("args", []))), ops_text(block_body(st, BODY_THEN))]
	var parts := PackedStringArray()
	var cur: Dictionary = st
	var els: Array = []
	while true:
		var word := "if" if parts.is_empty() else "elseif"
		parts.append("%s(%s){%s}" % [word, ",".join(PackedStringArray(cur.get("args", []))), ops_text(block_body(cur, BODY_THEN))])
		els = block_body(cur, BODY_ELSE)
		if els.size() == 1 and is_block(els[0]) and block_kind(els[0]) == "if":
			cur = els[0]
			continue
		break
	if not els.is_empty():
		parts.append("else{%s}" % ops_text(els))
	return "".join(parts)

static func ops_text(list: Array) -> String:
	var parts := PackedStringArray()
	for i in list.size():
		parts.append(ops_text_at(list, i))
	return ";".join(parts)

## 字典形态（thx_script_v1——内存工作集/探针/宿主装载；代码块带 body/else）
func to_dict() -> Dictionary:
	return {"format": "thx_script_v1", "name": script_name,
		"trigger": {"preset": trigger_preset, "params": trigger_params.duplicate(true)},
		"ops": _ops_to_dict(ops)}

static func _ops_to_dict(list: Array) -> Array:
	var out: Array = []
	for st0 in list:
		if not (st0 is Dictionary):
			continue
		var sd: Dictionary = st0
		var args: Array = sd.get("args", [])
		if is_block(sd):
			out.append({"op": str(sd.get("op", "")), "args": args.duplicate(true),
				"body": _ops_to_dict(block_body(sd, BODY_THEN)),
				"else": _ops_to_dict(block_body(sd, BODY_ELSE))})
			continue
		out.append({"op": str(sd.get("op", "")), "args": args.duplicate(true)})
	return out

static func from_dict(d: Dictionary) -> FlowScript:
	var s := FlowScript.new()
	s.script_name = str(d.get("name", "untitled_script"))
	var tg: Variant = d.get("trigger", {})
	if tg is Dictionary:
		s.trigger_preset = str((tg as Dictionary).get("preset", ""))
		var tp: Variant = (tg as Dictionary).get("params", {})
		if tp is Dictionary:
			s.trigger_params = (tp as Dictionary).duplicate(true)
	s.ops = _ops_from_dict(d.get("ops", []))
	return s

static func _ops_from_dict(arr: Variant) -> Array:
	var out: Array = []
	if not (arr is Array):
		return out
	for st in arr:
		if not (st is Dictionary):
			continue
		var sd: Dictionary = st
		var args: Variant = sd.get("args", [])
		var node := {"op": str(sd.get("op", "")),
			"args": (args as Array).duplicate(true) if args is Array else []}
		if is_block(node):
			node["body"] = _ops_from_dict(sd.get("body", []))
			node["else"] = _ops_from_dict(sd.get("else", []))
		out.append(node)
	return out
