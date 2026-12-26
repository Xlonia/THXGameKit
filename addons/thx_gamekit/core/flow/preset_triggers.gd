class_name PresetTriggers
extends RefCounted
## =============================================================
## 【流程系统 F0·作者修正口径 20261213；F1·作者批复 20261214】预设触发器表
## 作者原话："策划案中的那些触发器，是我们目前要提供的预设的触发器，我们确实允许
## 用户自定义新的触发器，但这不是我们目前的主攻方向。"
## "触发器节点的参数决定检测什么"——触发器节点=选一个预设+按形参表填参数
## （声明驱动 UI，同 FlowSignature：形参 {name,type,hint,dflt[,opt,dtype]}）。
## 等级（作者口径：角色(符卡)<章节<场地<关卡）：角色触发器/符卡触发器=角色级；
## 章节/关卡触发器按策划案前缀分级（批复 5："如策划案描述的那样，所以 g_starter
## 等这类 g_ 开头的很多都是关卡触发"）——
##   全局触发器（前缀 globe 或 g，新二 L833–849）=挂关卡·对所有章节生效=关卡级；
##   独有触发器（前缀 local 或 l，新二 L853–865）=挂章节·只对本章节生效=章节级。
## 预设名=策划案名（g_starter/l_starter…；globe_/local_ 长前缀按别名解析）。
## 字段：level 等级｜zh 含义｜params 形参表｜ctx 触发时提供的语境量｜
##       fire 运行时触发时机键（ChapterFlow 的 starter/finner/ticker/next/
##       threshold/feedback/stage/settle；角色/符卡触发器=自身名）｜
##       host 运行域（chapter=章节/关卡挂载·ChapterFlow；chara=角色/符卡挂载）｜src 策划案行号。
## 出处=scheme/THX游戏内核-弹幕编辑器-新二.md 行号（截至 20261213 该文件触发器/
## 章节操作/场地操作三段在工作区未提交）。
## =============================================================
const LV_CHARA := 0
const LV_CHAPTER := 1
const LV_FIELD := 2
const LV_LEVEL := 3
const LEVEL_NAMES := ["角色", "章节", "场地", "关卡"]

## 可挂载脚本的实体 → 等级（作者口径"角色(符卡)"同级；批复 6：片段不算实体、关卡算）
const MOUNT_LEVELS := {"chara": LV_CHARA, "spell": LV_CHARA, "chapter": LV_CHAPTER,
	"field": LV_FIELD, "level": LV_LEVEL}
const MOUNT_ZH := {"chara": "角色", "spell": "符卡", "chapter": "章节", "field": "场地", "level": "关卡"}

## 角色触发器（新二 L1357–1389）——host=chara（角色/符卡挂载·运行时适配随后批）
const _CHARA_PRESETS := {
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
		{"name": "弹幕事件选择器", "type": "event", "wizard": "dyn:events", "hint": "被选中的弹幕", "dflt": "", "dtype": "str"}],
		"ctx": ["被选中的弹幕的参数", "发射者"], "src": "新二 L1377"},
	"dmapproach": {"level": LV_CHARA, "zh": "弹幕进入角色距离后", "params": [
		{"name": "距离数字", "type": "float", "hint": "像素", "dflt": "", "dtype": "num"},
		{"name": "弹幕选择器", "type": "danmaku_sel", "wizard": "dyn:events", "hint": "留空=全部弹幕个体", "dflt": "", "opt": true, "dtype": "list"}],
		"ctx": ["被选中的弹幕的参数", "发射者"], "src": "新二 L1381"},
	"dmif": {"level": LV_CHARA, "zh": "被弹时满足角色条件后", "params": [
		{"name": "条件", "type": "string", "hint": "角色命题：hp/hpper/allhp/x/y/damage", "dflt": "", "dtype": "prop"},
		{"name": "弹幕选择器", "type": "danmaku_sel", "wizard": "dyn:events", "hint": "留空=全部弹幕个体", "dflt": "", "opt": true, "dtype": "list"}],
		"ctx": ["被选中的弹幕的参数", "发射者", "条件参数返回结果"], "src": "新二 L1385"},
	"smif": {"level": LV_CHARA, "zh": "事件帧角色满足条件时", "params": [
		{"name": "条件", "type": "string", "hint": "角色命题：hp/hpper/allhp/x/y/damage（持续为真每事件帧执行）", "dflt": "", "dtype": "prop"},
		{"name": "弹幕选择器", "type": "danmaku_sel", "wizard": "dyn:events", "hint": "留空=全部弹幕个体", "dflt": "", "opt": true, "dtype": "list"}],
		"ctx": ["被选中的弹幕的参数", "发射者", "条件参数返回结果"], "src": "新二 L1387"},
	## —— 符卡触发器（新二 L1391–1397）/ 角色符卡触发器（新二 L1399–1407）——
	"spelltick": {"level": LV_CHARA, "zh": "符卡释放到解除的每一个事件帧", "params": [], "ctx": ["符卡"], "src": "新二 L1393"},
	"spellstart": {"level": LV_CHARA, "zh": "符卡释放的时刻", "params": [], "ctx": ["符卡"], "src": "新二 L1395"},
	"spellfin": {"level": LV_CHARA, "zh": "符卡失效的时刻", "params": [], "ctx": ["符卡"], "src": "新二 L1397"},
	"spelltickc": {"level": LV_CHARA, "zh": "指定序号符卡释放到解除的每一个事件帧", "params": [
		{"name": "序号", "type": "int", "hint": "从 0 开始；不填=任意一个符卡均算", "dflt": "", "opt": true, "dtype": "num"}], "ctx": ["符卡"], "src": "新二 L1401"},
	"spellstartc": {"level": LV_CHARA, "zh": "指定序号符卡释放的时刻", "params": [
		{"name": "序号", "type": "int", "hint": "从 0 开始；不填=任意一个符卡均算", "dflt": "", "opt": true, "dtype": "num"}], "ctx": ["符卡"], "src": "新二 L1403"},
	"spellfinc": {"level": LV_CHARA, "zh": "指定序号符卡失效的时刻", "params": [
		{"name": "序号", "type": "int", "hint": "从 0 开始；不填=任意一个符卡均算", "dflt": "", "opt": true, "dtype": "num"}], "ctx": ["符卡"], "src": "新二 L1405"},
}

## 章节触发器（新二 L831–899）——host=chapter（章节/关卡挂载·ChapterFlow 运行域）
const _CHAPTER_PRESETS := {
	## —— 全局触发器（关卡级：挂关卡·所有章节）——
	"stage": {"level": LV_LEVEL, "zh": "本关卡开始时（游戏起始触发器）", "params": [], "fire": "stage", "src": "新二 L837"},
	"settle": {"level": LV_LEVEL, "zh": "本关卡结束时（游戏结算触发器）", "params": [], "fire": "settle", "src": "新二 L839"},
	"g_starter": {"level": LV_LEVEL, "zh": "所有章节开始时（全局起始触发器）", "params": [], "fire": "starter", "src": "新二 L841"},
	"g_finner": {"level": LV_LEVEL, "zh": "所有章节结束时（全局结束触发器）", "params": [], "fire": "finner", "src": "新二 L843"},
	"g_ticker": {"level": LV_LEVEL, "zh": "所有章节的每个事件帧（全局逐帧）", "params": [], "fire": "ticker",
		"src": "新二 L845（描述与 finner 一字不差=笔误，按「逐帧」）"},
	"g_next": {"level": LV_LEVEL, "zh": "进入 next 转场时（剪辑触发器 Next）", "params": [], "fire": "next", "src": "新二 L847"},
	"g_threshold": {"level": LV_LEVEL, "zh": "所有章节期间某数值到达特定值时（只在到达的那一次变化触发）", "params": [
		{"name": "条件", "type": "string", "hint": "阈值表达式——变量见行为检测（graze/miss/spell/…/chaptertime/chapterloop）", "dflt": "", "dtype": "prop"}],
		"fire": "threshold", "src": "新二 L849"},
	"g_feedback": {"level": LV_LEVEL, "zh": "所有章节期间上个事件帧有某事件发生时（注册才启用）", "params": [
		{"name": "事件", "type": "string", "hint": "反馈触发器检测的事件（下拉选取）", "dflt": "", "dtype": "str", "choices": [["bullseye", "bullseye"], ["hit", "hit"], ["privatehit", "privatehit"], ["spell", "spell"], ["playerspell", "playerspell"], ["leftless", "leftless"], ["miss", "miss"], ["danmaku", "danmaku"], ["shoot", "shoot"], ["midboss", "midboss"], ["dochuhit", "dochuhit"], ["clear", "clear"]]}],
		"fire": "feedback", "src": "新二 L851"},
	## —— 独有触发器（章节级：挂章节·本章节）——
	"l_starter": {"level": LV_CHAPTER, "zh": "本章节开始时（独有起始触发器）", "params": [], "fire": "starter", "src": "新二 L857"},
	"l_finner": {"level": LV_CHAPTER, "zh": "本章节结束时（独有结束触发器）", "params": [], "fire": "finner", "src": "新二 L859"},
	"l_ticker": {"level": LV_CHAPTER, "zh": "本章节的每个事件帧（独有逐帧）", "params": [], "fire": "ticker",
		"src": "新二 L861（描述与 finner 一字不差=笔误，按「逐帧」）"},
	"l_threshold": {"level": LV_CHAPTER, "zh": "本章节期间某数值到达特定值时（只在到达的那一次变化触发）", "params": [
		{"name": "条件", "type": "string", "hint": "阈值表达式——变量见行为检测（graze/miss/spell/…/chaptertime/chapterloop）", "dflt": "", "dtype": "prop"}],
		"fire": "threshold", "src": "新二 L863（原文「所有章节期间」与独有节矛盾，按独有=本章节）"},
	"l_feedback": {"level": LV_CHAPTER, "zh": "本章节期间上个事件帧有某事件发生时（注册才启用）", "params": [
		{"name": "事件", "type": "string", "hint": "反馈触发器检测的事件（下拉选取）", "dflt": "", "dtype": "str", "choices": [["bullseye", "bullseye"], ["hit", "hit"], ["privatehit", "privatehit"], ["spell", "spell"], ["playerspell", "playerspell"], ["leftless", "leftless"], ["miss", "miss"], ["danmaku", "danmaku"], ["shoot", "shoot"], ["midboss", "midboss"], ["dochuhit", "dochuhit"], ["clear", "clear"]]}],
		"fire": "feedback", "src": "新二 L865"},
}

static var _table: Dictionary = {} ## 合表缓存（角色+章节——首次访问合并）

static func _presets() -> Dictionary:
	if _table.is_empty():
		_table = _CHARA_PRESETS.duplicate(true)
		for k in _CHAPTER_PRESETS:
			var d: Dictionary = (_CHAPTER_PRESETS[k] as Dictionary).duplicate(true)
			d["host"] = "chapter"
			_table[k] = d
		for k2 in _CHARA_PRESETS:
			(_table[k2] as Dictionary)["host"] = "chara"
			(_table[k2] as Dictionary)["fire"] = k2
	return _table

## 预设名规范化（小写；策划案长前缀别名 globe_→g_、local_→l_）
static func norm(name: String) -> String:
	var s := name.strip_edges().to_lower()
	if s.begins_with("globe_"):
		s = "g_" + s.substr(6)
	elif s.begins_with("local_"):
		s = "l_" + s.substr(6)
	return s

static func has(name: String) -> bool:
	return _presets().has(norm(name))

static func get_preset(name: String) -> Dictionary:
	return _presets().get(norm(name), {})

## 形参表（未登记=[]）
static func params_of(name: String) -> Array:
	return get_preset(name).get("params", [])

## 等级（未登记=-1）
static func level_of(name: String) -> int:
	return int(get_preset(name).get("level", -1))

static func zh_of(name: String) -> String:
	return str(get_preset(name).get("zh", norm(name)))

## 运行时触发时机键（未登记=""）
static func fire_of(name: String) -> String:
	return str(get_preset(name).get("fire", ""))

## 运行域（chapter=ChapterFlow 章节/关卡挂载；chara=角色/符卡挂载；未登记=""）
static func host_of(name: String) -> String:
	return str(get_preset(name).get("host", ""))

## 预设名清单（登记序）
static func names() -> Array:
	return _presets().keys()

static func names_of_level(lv: int) -> Array:
	var out: Array = []
	for k in _presets():
		if int((_presets()[k] as Dictionary).get("level", -1)) == lv:
			out.append(k)
	return out

## 某运行域的预设名清单（登记序）
static func names_of_host(host: String) -> Array:
	var out: Array = []
	for k in _presets():
		if str((_presets()[k] as Dictionary).get("host", "")) == host:
			out.append(k)
	return out

## =============================================================
## 【流程 F2·作者 20261216】作用范围（"用下拉菜单选取范围是角色/……/章节的作用
## 方向，然后点按钮弹出相关方面的节点的菜单窗口"）——菜单窗口按范围只列相关预设。
## 范围键与挂载实体键同一套（FlowScript.MOUNTS：chara/spell/chapter/field/level）。
## 分组依策划案标题：角色触发器/角色符卡触发器（L1357/L1399——源实体=角色，
## L1407"保存的文件夹也分别属于 spell 和 character"）/符卡触发器（L1391）/
## 独有触发器（L853）/全局触发器（L833）。
## 场地规则无专属触发器（策划案场地规则节未定义）——场地挂载按时机映射：
## 起始=处理对象进入规则范围／结束=离开／逐帧=在范围内每个事件帧（g_/l_ 在场地
## 上等效，菜单列 l_ 一组）；角色触发器对范围内的处理对象生效（宿主运行时）。
## =============================================================
const SCOPES := ["chara", "spell", "chapter", "field", "level"]
const SCOPE_ZH := {"chara": "角色", "spell": "符卡", "chapter": "章节", "field": "场地", "level": "关卡"}
## 源实体=符卡本身的三个预设（其余 chara 域预设的源实体=角色）
const _SPELL_HOST_PRESETS := ["spelltick", "spellstart", "spellfin"]
## 角色符卡触发器（挂角色·按序号响应本角色的符卡——L1399–1405）
const _CHARA_SPELL_PRESETS := ["spelltickc", "spellstartc", "spellfinc"]

static func scope_zh(scope: String) -> String:
	return str(SCOPE_ZH.get(scope, scope))

## 预设所属作用范围（未登记=""）
static func scope_of(name: String) -> String:
	var p := get_preset(name)
	if p.is_empty():
		return ""
	var nm := norm(name)
	if str(p.get("host", "")) == "chara":
		if nm in _SPELL_HOST_PRESETS:
			return "spell"
		return "chara"
	return "chapter" if int(p.get("level", LV_CHAPTER)) == LV_CHAPTER else "level"

## 某作用范围的预设分组：[[组标题, [预设名…]], …]（空=该范围无专属预设）
static func groups(scope: String) -> Array:
	var chara_core: Array = []
	for nm in _CHARA_PRESETS:
		if not str(nm) in _SPELL_HOST_PRESETS and not str(nm) in _CHARA_SPELL_PRESETS:
			chara_core.append(str(nm))
	match scope:
		"chara":
			return [["角色触发器（挂角色·本角色）", chara_core],
				["角色符卡触发器（挂角色·按序号响应本角色的符卡）", _CHARA_SPELL_PRESETS.duplicate()]]
		"spell":
			return [["符卡触发器（挂符卡·源实体=符卡本身）", _SPELL_HOST_PRESETS.duplicate()]]
		"chapter":
			return [["独有触发器（挂章节·只对本章节生效）", ["l_starter", "l_finner", "l_ticker", "l_threshold", "l_feedback"]]]
		"level":
			return [["全局触发器（挂关卡·对所有章节生效）", ["stage", "settle", "g_starter", "g_finner", "g_ticker", "g_next", "g_threshold", "g_feedback"]]]
		"field":
			return [["进入/离开/在范围内（起始/结束/逐帧——g_ 与 l_ 在场地上等效）", ["l_starter", "l_finner", "l_ticker"]],
				["角色触发器（对规则范围内的处理对象生效）", chara_core]]
	return []
