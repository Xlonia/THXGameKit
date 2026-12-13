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
## =============================================================
var script_name := "untitled_script"
var trigger_preset := ""             ## 留空=false：不检测、永不触发
var trigger_params: Dictionary = {}  ## 形参名 → 值
var ops: Array = []                  ## [{op: String, args: Array}]——按执行序；args 按 FlowSignature 形参表顺序

const MOUNTS := ["chara", "spell", "chapter", "field", "level"]

static func make(p_name: String, preset: String, t_params: Dictionary, op_list: Array) -> FlowScript:
	var s := FlowScript.new()
	s.script_name = p_name
	s.trigger_preset = preset
	s.trigger_params = t_params.duplicate()
	s.ops = op_list.duplicate(true)
	return s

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

## 操作节点最高等级（无操作/未登记操作=角色级）
func op_level_max() -> int:
	var mx := PresetTriggers.LV_CHARA
	for st in ops:
		mx = maxi(mx, OpLevels.level_of(str((st as Dictionary).get("op", ""))))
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

## 越界明细（空=可挂载；编辑器红字用）——每条点名是哪个节点、什么等级、挂在什么上
func level_violations(mount: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var ml := mount_level(mount)
	if ml < 0:
		out.append("未知挂载实体：%s（可选 %s）" % [mount, "/".join(MOUNTS)])
		return out
	var mzh := mount_zh(mount)
	if trigger_level() > ml:
		out.append("触发器节点「%s」（%s级）高于挂载实体「%s」——脚本的触发者不能僭越实体" % [
			trigger_preset, PresetTriggers.LEVEL_NAMES[trigger_level()], mzh])
	for i in ops.size():
		var opn := str((ops[i] as Dictionary).get("op", ""))
		var ol := OpLevels.level_of(opn)
		if ol < 0 or ol <= ml:
			continue
		if ml == PresetTriggers.LV_CHAPTER and ol == PresetTriggers.LV_LEVEL:
			continue ## 章节例外：可以执行关卡操作（策划案原文）
		out.append("操作节点 %d「%s」（%s级）高于挂载实体「%s」" % [i + 1, opn, PresetTriggers.LEVEL_NAMES[ol], mzh])
	return out

## 可挂载的实体种类
func allowed_mounts() -> Array:
	var out: Array = []
	for m in MOUNTS:
		if mount_allowed(m):
			out.append(m)
	return out

## 错误（预设未登记/必填形参未填/操作节点无名）——红字点名；不阻断存盘，挂载处提示
func errors() -> PackedStringArray:
	var out: PackedStringArray = []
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
	for i in ops.size():
		var opn := str((ops[i] as Dictionary).get("op", ""))
		if opn.strip_edges() == "":
			out.append("操作节点 %d 没有操作名" % (i + 1))
			continue
		if not FlowSignature.has_signature(opn):
			continue ## 未登记形参的操作（关卡操作/插件新增）=单「参数」框，不校验
		var args: Array = (ops[i] as Dictionary).get("args", [])
		for si in FlowSignature.params_of(opn).size():
			var sp: Dictionary = FlowSignature.params_of(opn)[si]
			if bool(sp.get("opt", false)):
				continue
			if str(args[si] if si < args.size() else "").strip_edges() == "":
				out.append("操作节点 %d「%s」的参数「%s」未填" % [i + 1, opn, str(sp.get("name", ""))])
	return out

## 提醒（留空不触发/没有操作节点/操作未登记等级）——琥珀字；不阻断存盘
func warnings() -> PackedStringArray:
	var out: PackedStringArray = []
	if is_blank():
		out.append("触发器节点留空——留空=false：脚本不会触发（挂载后也不执行）")
	if ops.is_empty():
		out.append("没有操作节点——触发后不执行任何操作")
	for i in ops.size():
		var opn := str((ops[i] as Dictionary).get("op", ""))
		if opn.strip_edges() != "" and not OpLevels.is_registered(opn):
			out.append("操作节点 %d「%s」未登记等级——按角色级放行（请在 OpLevels 登记）" % [i + 1, opn])
	return out

## 全部检查消息（错误在前、提醒在后）
func validate() -> PackedStringArray:
	var out := errors()
	out.append_array(warnings())
	return out

## 第 i 个操作节点 → 既有步骤形态 {op,arg,params}（FlowSignature.join_args：第 0 形参=arg）
func op_step(i: int) -> Dictionary:
	if i < 0 or i >= ops.size():
		return {}
	var st: Dictionary = ops[i]
	return FlowSignature.join_args(str(st.get("op", "")), st.get("args", []) as Array)

## 第 i 个操作节点 → 现有执行器消费的文本 op(形参…)（letenemy/letchara=op(选择器){操作}）
func op_text(i: int) -> String:
	if i < 0 or i >= ops.size():
		return ""
	var st: Dictionary = ops[i]
	return FlowSignature.text_of(str(st.get("op", "")), st.get("args", []) as Array)

## 字典形态（thx_script_v1——内存工作集/探针/宿主装载）
func to_dict() -> Dictionary:
	var ops_out: Array = []
	for st in ops:
		var sd: Dictionary = st
		var args: Array = sd.get("args", [])
		ops_out.append({"op": str(sd.get("op", "")), "args": args.duplicate(true)})
	return {"format": "thx_script_v1", "name": script_name,
		"trigger": {"preset": trigger_preset, "params": trigger_params.duplicate(true)},
		"ops": ops_out}

static func from_dict(d: Dictionary) -> FlowScript:
	var s := FlowScript.new()
	s.script_name = str(d.get("name", "untitled_script"))
	var tg: Variant = d.get("trigger", {})
	if tg is Dictionary:
		s.trigger_preset = str((tg as Dictionary).get("preset", ""))
		var tp: Variant = (tg as Dictionary).get("params", {})
		if tp is Dictionary:
			s.trigger_params = (tp as Dictionary).duplicate(true)
	for st in d.get("ops", []):
		if st is Dictionary:
			var args: Variant = (st as Dictionary).get("args", [])
			s.ops.append({"op": str((st as Dictionary).get("op", "")),
				"args": (args as Array).duplicate(true) if args is Array else []})
	return s
