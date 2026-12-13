class_name PresetTriggers
extends RefCounted
## =============================================================
## 【流程系统 F0·作者修正口径 20261213】预设触发器表
## 作者原话："策划案中的那些触发器，是我们目前要提供的预设的触发器，我们确实允许
## 用户自定义新的触发器，但这不是我们目前的主攻方向。"
## "触发器节点的参数决定检测什么"——触发器节点=选一个预设+按形参表填参数
## （声明驱动 UI，同 FlowSignature：形参 {name,type,hint,dflt}）。
## 等级（作者口径：角色(符卡)<章节<场地<关卡）：角色触发器/符卡触发器=角色级，
## 章节触发器=章节级，stage/settle=关卡级。策划案没有"场地触发器"（场地只有规则
## 范围的进入应用/超出解除）——场地级预设暂无。
## 预设名与现有运行时标识同名（ChapterData.parse_triggers 的类型名 / CharFlowData 的
## @trigger 名 / SpellData 三列名）——日后适配零改名。
## 出处=scheme/THX游戏内核-弹幕编辑器-新二.md 行号（截至 20261213 该文件触发器/
## 章节操作/场地操作三段在工作区未提交）。
## =============================================================
const LV_CHARA := 0
const LV_CHAPTER := 1
const LV_FIELD := 2
const LV_LEVEL := 3
const LEVEL_NAMES := ["角色", "章节", "场地", "关卡"]

## 可挂载脚本的实体 → 等级（作者口径"角色(符卡)"同级）
const MOUNT_LEVELS := {"chara": LV_CHARA, "spell": LV_CHARA, "chapter": LV_CHAPTER,
	"field": LV_FIELD, "level": LV_LEVEL}
const MOUNT_ZH := {"chara": "角色", "spell": "符卡", "chapter": "章节", "field": "场地", "level": "关卡"}

## 预设 → {level, zh, params[{name,type,hint,dflt}], ctx[该触发器提供的语境量], scope, src}
## scope（仅章节触发器有）：local=独有（本章节）/globe=全局（所有章节）/both=两者皆有/
## level=关卡级。现实现的 globe/local 之分=条目写在哪个单元格——脚本模型下的表达待作者裁定。
const PRESETS := {
	## —— 角色触发器（新二 L1357–1389）——
	"movetick": {"level": LV_CHARA, "zh": "角色移动时每个事件帧", "params": [], "ctx": ["角色"], "src": "新二 L1359"},
	"statictick": {"level": LV_CHARA, "zh": "角色静止时每个事件帧", "params": [], "ctx": ["角色"], "src": "新二 L1361"},
	"slowtick": {"level": LV_CHARA, "zh": "角色慢机时每个事件帧", "params": [], "ctx": ["角色"], "src": "新二 L1363"},
	"fasttick": {"level": LV_CHARA, "zh": "角色快机时每个事件帧", "params": [], "ctx": ["角色"], "src": "新二 L1365"},
	"movestart": {"level": LV_CHARA, "zh": "角色开始移动时", "params": [], "ctx": ["角色"], "src": "新二 L1367"},
	"staticstart": {"level": LV_CHARA, "zh": "角色开始静止时", "params": [], "ctx": ["角色"], "src": "新二 L1369"},
	"slowstart": {"level": LV_CHARA, "zh": "角色进入慢机时", "params": [], "ctx": ["角色"], "src": "新二 L1371"},
	"faststart": {"level": LV_CHARA, "zh": "角色进入快机时", "params": [], "ctx": ["角色"], "src": "新二 L1373"},
	"danmaku": {"level": LV_CHARA, "zh": "角色释放弹幕时", "params": [], "ctx": ["角色", "弹幕事件"], "src": "新二 L1375"},
	"deathrattle": {"level": LV_CHARA, "zh": "角色死亡后", "params": [
		{"name": "弹幕事件选择器", "type": "event", "hint": "被选中的弹幕", "dflt": ""}],
		"ctx": ["被选中的弹幕的参数", "发射者"], "src": "新二 L1377"},
	"dmapproach": {"level": LV_CHARA, "zh": "弹幕进入角色距离后", "params": [
		{"name": "距离数字", "type": "float", "hint": "像素", "dflt": ""},
		{"name": "弹幕选择器", "type": "danmaku_sel", "hint": "留空=全部弹幕个体", "dflt": ""}],
		"ctx": ["被选中的弹幕的参数", "发射者"], "src": "新二 L1381"},
	"dmif": {"level": LV_CHARA, "zh": "被弹时满足角色条件后", "params": [
		{"name": "条件", "type": "string", "hint": "角色命题：hp/hpper/allhp/x/y/damage", "dflt": ""},
		{"name": "弹幕选择器", "type": "danmaku_sel", "hint": "留空=全部弹幕个体", "dflt": ""}],
		"ctx": ["被选中的弹幕的参数", "发射者", "条件参数返回结果"], "src": "新二 L1385"},
	"smif": {"level": LV_CHARA, "zh": "事件帧角色满足条件时", "params": [
		{"name": "条件", "type": "string", "hint": "角色命题：hp/hpper/allhp/x/y/damage（持续为真每事件帧执行）", "dflt": ""},
		{"name": "弹幕选择器", "type": "danmaku_sel", "hint": "留空=全部弹幕个体", "dflt": ""}],
		"ctx": ["被选中的弹幕的参数", "发射者", "条件参数返回结果"], "src": "新二 L1387"},
	## —— 符卡触发器（新二 L1391–1397）/ 角色符卡触发器（新二 L1399–1407）——
	"spelltick": {"level": LV_CHARA, "zh": "符卡释放到解除的每一个事件帧", "params": [], "ctx": ["符卡"], "src": "新二 L1393"},
	"spellstart": {"level": LV_CHARA, "zh": "符卡释放的时刻", "params": [], "ctx": ["符卡"], "src": "新二 L1395"},
	"spellfin": {"level": LV_CHARA, "zh": "符卡失效的时刻", "params": [], "ctx": ["符卡"], "src": "新二 L1397"},
	"spelltickc": {"level": LV_CHARA, "zh": "指定序号符卡释放到解除的每一个事件帧", "params": [
		{"name": "序号", "type": "int", "hint": "从 0 开始；不填=任意一个符卡均算", "dflt": ""}], "ctx": ["符卡"], "src": "新二 L1401"},
	"spellstartc": {"level": LV_CHARA, "zh": "指定序号符卡释放的时刻", "params": [
		{"name": "序号", "type": "int", "hint": "从 0 开始；不填=任意一个符卡均算", "dflt": ""}], "ctx": ["符卡"], "src": "新二 L1403"},
	"spellfinc": {"level": LV_CHARA, "zh": "指定序号符卡失效的时刻", "params": [
		{"name": "序号", "type": "int", "hint": "从 0 开始；不填=任意一个符卡均算", "dflt": ""}], "ctx": ["符卡"], "src": "新二 L1405"},
	## —— 章节触发器（新二 L831–899）——
	"stage": {"level": LV_LEVEL, "zh": "本关卡开始时", "params": [], "scope": "level", "src": "新二 L837"},
	"settle": {"level": LV_LEVEL, "zh": "本关卡结束时", "params": [], "scope": "level", "src": "新二 L839"},
	"starter": {"level": LV_CHAPTER, "zh": "章节开始时", "params": [], "scope": "both", "src": "新二 L841/L857"},
	"finner": {"level": LV_CHAPTER, "zh": "章节结束时", "params": [], "scope": "both", "src": "新二 L843/L859"},
	"ticker": {"level": LV_CHAPTER, "zh": "章节的每个事件帧（逐帧）", "params": [], "scope": "both",
		"src": "新二 L845/L861（该两行描述与 finner 一字不差=笔误，按「逐帧」与现实现）"},
	"next": {"level": LV_CHAPTER, "zh": "进入 next 转场时（剪辑触发器）", "params": [], "scope": "globe", "src": "新二 L847"},
	"threshold": {"level": LV_CHAPTER, "zh": "数值到达特定值时（只在该数值变化时检测）", "params": [
		{"name": "条件", "type": "string", "hint": "阈值表达式——变量见行为检测（graze/miss/spell/…/chaptertime/chapterloop）", "dflt": ""}],
		"scope": "both", "src": "新二 L849/L863"},
	"feedback": {"level": LV_CHAPTER, "zh": "上个事件帧发生了某事件时（注册才启用）", "params": [
		{"name": "事件", "type": "string", "hint": "bullseye/hit/privatehit/spell/playerspell/leftless/miss/danmaku/shoot/dochuhit/clear", "dflt": ""}],
		"scope": "both", "src": "新二 L851/L865"},
}

static func has(name: String) -> bool:
	return PRESETS.has(name.strip_edges().to_lower())

static func get_preset(name: String) -> Dictionary:
	return PRESETS.get(name.strip_edges().to_lower(), {})

## 形参表（未登记=[]）
static func params_of(name: String) -> Array:
	return get_preset(name).get("params", [])

## 等级（未登记=-1）
static func level_of(name: String) -> int:
	return int(get_preset(name).get("level", -1))

static func zh_of(name: String) -> String:
	return str(get_preset(name).get("zh", name))

static func names() -> Array:
	return PRESETS.keys()

static func names_of_level(lv: int) -> Array:
	var out: Array = []
	for k in PRESETS:
		if int((PRESETS[k] as Dictionary).get("level", -1)) == lv:
			out.append(k)
	return out
