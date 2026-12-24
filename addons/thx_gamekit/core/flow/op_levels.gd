class_name OpLevels
extends RefCounted
## =============================================================
## 【流程系统 F0·作者修正口径 20261213】操作等级表
## 作者原话："脚本的触发者不能僭越实体，等级为角色(符卡)<章节<场地<关卡，例如角色
## 触发器、流程不能执行关卡操作，但章节除外，可以执行关卡操作。"
## 等级取自策划案三节操作所在的小节（scheme/THX游戏内核-弹幕编辑器-新二.md）：
##   角色操作（L1285–1355）=角色级；章节操作（L913–925）=章节级；
##   关卡操作（L1127–1161）=关卡级。
## 场地操作无独立操作表（L1055"场地操作支持关卡操作、角色操作和章节操作"=复用三族）。
## toast/print=实现新增（m117，策划案无）——暂按角色级（最低·各处可用）；作者批复 7
##   （20261214）："有哪些新的，我接下来就把它写进策划案"——写入后按策划案所在小节改级。
## 未登记的操作（插件新增等）=level_of 返回 -1，调用方按角色级放行并响亮提示。
## 等级数值与 PresetTriggers 同一套（角色 0/章节 1/场地 2/关卡 3）。
## =============================================================
const LEVELS := {
	## —— 角色操作：实体操作（新二 L1291–1301）——
	"damage": PresetTriggers.LV_CHARA, "setresource": PresetTriggers.LV_CHARA,
	"setloot": PresetTriggers.LV_CHARA, "droploot": PresetTriggers.LV_CHARA, ## 【m207】战利品两操作（新二 L1295–1297）
	"setclip": PresetTriggers.LV_CHARA, "removeclip": PresetTriggers.LV_CHARA,
	"setdamage": PresetTriggers.LV_CHARA, "setspell": PresetTriggers.LV_CHARA,
	## —— 角色操作：修饰操作（新二 L1305–1315）——
	"stop": PresetTriggers.LV_CHARA, "itemget": PresetTriggers.LV_CHARA,
	"setspeed": PresetTriggers.LV_CHARA, "banshoot": PresetTriggers.LV_CHARA,
	## —— 角色操作：对弹幕的操作（新二 L1323–1339）——
	"danmaku": PresetTriggers.LV_CHARA, "clean": PresetTriggers.LV_CHARA,
	"reflex": PresetTriggers.LV_CHARA, "inverse": PresetTriggers.LV_CHARA,
	"inversep": PresetTriggers.LV_CHARA, "totarget": PresetTriggers.LV_CHARA,
	"inheritdamage": PresetTriggers.LV_CHARA, "setdanmaku": PresetTriggers.LV_CHARA,
	"revolt": PresetTriggers.LV_CHARA,
	## —— 角色操作：符卡的操作（新二 L1351–1355）——
	"svgresign": PresetTriggers.LV_CHARA, "playclips": PresetTriggers.LV_CHARA,
	"loopclips": PresetTriggers.LV_CHARA,
	## —— 实现新增（m117 脚本最小操作集；策划案无）+ 通用流程（m206·新二 L1455 warning）——
	"toast": PresetTriggers.LV_CHARA, "print": PresetTriggers.LV_CHARA,
	"warning": PresetTriggers.LV_CHARA,
	## —— 章节操作（新二 L913–925；behaviorReset 见 L1075）——
	"letenemy": PresetTriggers.LV_CHAPTER, "letchara": PresetTriggers.LV_CHAPTER,
	"setdanmakurate": PresetTriggers.LV_CHAPTER, "cancel": PresetTriggers.LV_CHAPTER,
	"behaviorreset": PresetTriggers.LV_CHAPTER,
	## —— 关卡操作（新二 L1129–1155）+ 关卡修饰操作（新二 L1159–1161）——
	"graze": PresetTriggers.LV_LEVEL, "miss": PresetTriggers.LV_LEVEL,
	"extend": PresetTriggers.LV_LEVEL, "bomb": PresetTriggers.LV_LEVEL,
	"spell": PresetTriggers.LV_LEVEL, "bonus": PresetTriggers.LV_LEVEL,
	"ruleget": PresetTriggers.LV_LEVEL, "ruleset": PresetTriggers.LV_LEVEL,
	"rulereset": PresetTriggers.LV_LEVEL, "display": PresetTriggers.LV_LEVEL,
	"effect": PresetTriggers.LV_LEVEL, "image": PresetTriggers.LV_LEVEL,
	"dialog": PresetTriggers.LV_LEVEL, "setpause": PresetTriggers.LV_LEVEL,
	"settempo": PresetTriggers.LV_LEVEL,
	## —— 语句节点（节点图流程控制；策划案无——流程 F3）——语句自身=结构，等级取语块内
	## 最高操作（FlowScript.op_level_max 递归）；登记=角色级，免"未登记等级"提醒 ——
	"if": PresetTriggers.LV_CHARA, "for": PresetTriggers.LV_CHARA, "while": PresetTriggers.LV_CHARA,
}

static func is_registered(op: String) -> bool:
	return LEVELS.has(op.strip_edges().to_lower())

## 操作等级（未登记=-1）
static func level_of(op: String) -> int:
	return int(LEVELS.get(op.strip_edges().to_lower(), -1))

static func names() -> Array:
	return LEVELS.keys()

static func names_of_level(lv: int) -> Array:
	var out: Array = []
	for k in LEVELS:
		if int(LEVELS[k]) == lv:
			out.append(k)
	return out
