class_name FlowScript
extends RefCounted
## =============================================================
## 【流程系统 F0·作者修正口径 20261213】脚本=挂载在实体上的流程单元（数据形态+等级规则）
## 作者原话："各种实体，包括符卡、角色、章节等，都允许挂载脚本""为了节省代码空间，
## 我们可以共用脚本，尤其是一些通用的脚本""脚本的触发者不能僭越实体，等级为
## 角色(符卡)<章节<场地<关卡……这样，单个脚本就可以同时为不同种类的实体共用一个
## 触发器节点""大致流程的结构就是：触发器节点→操作节点两个部分，触发器节点的参数
## 决定检测什么，两三个、三四个操作即可完成流程，如果'触发器节点'部分留空，则补充为
## true 即必定触发。"
## 本类只管数据与规则，不含执行（运行时随流程 F1——待实践案 v1 批注后动）：
##   触发器节点：trigger_preset=预设触发器名（PresetTriggers 表；留空=true 必定触发）
##             + trigger_params=该预设的形参值；操作节点：{op, args}（形参表=FlowSignature）。
## 等级规则（作者口径）：触发器节点与每个操作节点都不得高于挂载实体；例外=挂载在
##   章节上时放行关卡级操作（策划案原文 L925"关卡操作也可以用在章节操作中"）。
##   例外只针对操作、不针对触发器节点（章节上挂关卡级触发器 stage/settle 是否放行=
##   待作者裁定）。留空的触发器节点=不检测任何东西=角色级（最低·任何实体都可挂）。
## =============================================================
var script_name := "untitled_script"
var trigger_preset := ""             ## 空=留空（true·必定触发）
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

## 触发器节点是否留空（=true·必定触发）
func is_always() -> bool:
	return trigger_preset.strip_edges() == ""

## 触发器节点等级：留空=角色级；未登记预设按角色级放行（validate() 会提示）
func trigger_level() -> int:
	if is_always():
		return PresetTriggers.LV_CHARA
	return maxi(PresetTriggers.level_of(trigger_preset), PresetTriggers.LV_CHARA)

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
## 唯一例外=挂载在章节上时放行关卡级操作。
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

## 静态检查（未登记的预设/操作、未填的必填形参）——不阻断，响亮提示用
func validate() -> PackedStringArray:
	var out: PackedStringArray = []
	if not is_always():
		if not PresetTriggers.has(trigger_preset):
			out.append("触发器节点的预设未登记：%s（预设表见 PresetTriggers）" % trigger_preset)
		else:
			for spec in PresetTriggers.params_of(trigger_preset):
				var pn := str((spec as Dictionary).get("name", ""))
				var pv := str(trigger_params.get(pn, ""))
				if pv.strip_edges() == "":
					out.append("触发器节点「%s」的参数「%s」未填" % [trigger_preset, pn])
	for i in ops.size():
		var opn := str((ops[i] as Dictionary).get("op", ""))
		if opn.strip_edges() == "":
			out.append("操作节点 %d 没有操作名" % (i + 1))
		elif not OpLevels.is_registered(opn):
			out.append("操作节点 %d「%s」未登记等级——按角色级放行（请在 OpLevels 登记）" % [i + 1, opn])
	return out

## 第 i 个操作节点 → 既有步骤形态 {op,arg,params}（FlowSignature.join_args：第 0 形参=arg）
func op_step(i: int) -> Dictionary:
	if i < 0 or i >= ops.size():
		return {}
	var st: Dictionary = ops[i]
	return FlowSignature.join_args(str(st.get("op", "")), st.get("args", []) as Array)

## 文本互转（字典形态——落盘格式随实践案 v1 批注定；本形态先供探针与内存工作集）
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
