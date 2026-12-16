class_name LevelState
extends RefCounted
## =============================================================
## 【流程 F3 20261217·关卡状态（数据面）】策划案"关卡流程"节的关卡级数值——
## 行为检测表（新二 L1077–1101）与关卡操作（L1129–1145）读写的量的内核承载：
##   life=残机数量、miss=残机减少次数、extend=残机增加次数、bonus=额外奖励分数、
##   score=玩家最终的分数变量（L1109，所有激活的 score_ 相加——结算算式随后续批）。
## 当前宿主（决斗模式 battle_arena）没有残机/分数概念——这些量先落在内核：关卡操作
## extend()/miss()/bonus() 写入，阈值条件可读（ChapterFlow 条件语境的 life/extend/
## bonus/miss）；宿主的残机/分数显示与结算画面随后续批接入。
## 关卡开始：宿主/预览调 reset()（起始残机=start_lives，宿主开局可设；默认 0）。
## =============================================================
static var start_lives := 0      ## 新关卡起始残机（宿主开局设定）
static var lives := 0             ## 当前残机（行为检测 life）
static var score := 0             ## 玩家最终分数（bonus 累加）

static func reset() -> void:
	lives = start_lives
	score = 0

## 关卡操作 extend(数量)：增加残机（行为检测 extend +1）
static func extend(n: int) -> int:
	lives = maxi(0, lives + maxi(0, n))
	BehaviorScore.add("extend", 1)
	return lives

## 关卡操作 miss()：残机 −1（行为检测 miss +1）——"被弹流程"的关卡数据面
static func miss() -> int:
	lives = maxi(0, lives - 1)
	BehaviorScore.add("miss", 1)
	return lives

## 关卡操作 bonus(数)：额外奖励分数（行为检测 bonus +1）
static func add_bonus(n: int) -> int:
	score += n
	BehaviorScore.add("bonus", 1)
	return score

## 形参文本 → 整数（非数字=缺省值）
static func arg_int(args: Array, i: int, dflt: int) -> int:
	if i < args.size() and str(args[i]).strip_edges().is_valid_float():
		return int(float(str(args[i]).strip_edges()))
	return dflt

## 关卡操作里由内核状态承载的部分（宿主与预览共用）：返回 true=已处理
## graze=行为检测 +1（宿主另计自己的擦弹计数）；miss/extend/bonus 见上。
static func apply(op: String, args: Array) -> bool:
	match op.strip_edges().to_lower():
		"graze":
			BehaviorScore.add("graze", 1)
			return true
		"miss":
			miss()
			return true
		"extend":
			extend(arg_int(args, 0, 1))
			return true
		"bonus":
			add_bonus(arg_int(args, 0, 0))
			return true
	return false
