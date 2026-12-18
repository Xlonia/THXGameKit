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

## =============================================================
## 【m206·display(位置，字符串，字体) 的「位置」——新二 L1149–1159（作者 20261219 更新）】
## 位置="(位置x,位置y,锚点)"：场地上的一个绝对的点（场地坐标：左上为原点，400×400）
## + 锚点 0~8——字幕框以该点为起点和对齐点（锚点=字幕框的哪个点落在场地点上）。
##   0 中央／1 正上方／2 右上角／3 正右侧／4 右下角／5 正下方／6 左下角／7 正左侧／8 左上角
##   （1、5 横排居中；3、7 竖排居中；2、3、4 靠右；4、5、6 靠下；6、7、8 靠左；8、1、2 靠上）
## =============================================================
const DISPLAY_FIELD := 400.0 ## 场地边长（宿主与预览的 400×400 场地一致）

## 锚点 → 该锚点在字幕框内的比例位置
const ANCHOR_FRAC := {
	0: Vector2(0.5, 0.5), 1: Vector2(0.5, 0.0), 2: Vector2(1.0, 0.0), 3: Vector2(1.0, 0.5),
	4: Vector2(1.0, 1.0), 5: Vector2(0.5, 1.0), 6: Vector2(0.0, 1.0), 7: Vector2(0.0, 0.5), 8: Vector2(0.0, 0.0),
}

## 锚点对应的横向对齐（多行文字在字幕框内：0=居中／1=靠右／-1=靠左）
static func anchor_align_h(anchor: int) -> int:
	match anchor:
		0, 1, 5:
			return 0
		2, 3, 4:
			return 1
	return -1

## 锚点对应的竖向对齐（0=居中／1=靠下／-1=靠上）
static func anchor_align_v(anchor: int) -> int:
	match anchor:
		0, 3, 7:
			return 0
		4, 5, 6:
			return 1
	return -1

## "位置"文本 → {"ok", "x", "y", "anchor", "key"}（场地坐标+锚点；key=同一位置覆盖的键）。
## 兼容 "x,y"（锚点=0）；括号与全角逗号随意。非法/留空=场地中央、锚点 0，ok=false（调用方提示一次）。
static func parse_display_pos(spec: String) -> Dictionary:
	var s := spec.strip_edges().trim_prefix("(").trim_prefix("（").trim_suffix(")").trim_suffix("）").strip_edges()
	var parts := s.replace("，", ",").split(",", false)
	var out := {"ok": false, "x": DISPLAY_FIELD / 2.0, "y": DISPLAY_FIELD / 2.0, "anchor": 0, "key": ""}
	if parts.size() >= 2 and parts[0].strip_edges().is_valid_float() and parts[1].strip_edges().is_valid_float():
		out["ok"] = true
		out["x"] = float(parts[0].strip_edges())
		out["y"] = float(parts[1].strip_edges())
		if parts.size() >= 3 and parts[2].strip_edges().is_valid_int():
			out["anchor"] = clampi(parts[2].strip_edges().to_int(), 0, 8)
	out["key"] = "%s,%s,%d" % [out["x"], out["y"], out["anchor"]]
	return out

## 字幕框左上角的位置（场地点的屏幕坐标 pt + 字幕框尺寸 sz + 锚点）
static func display_box_origin(pt: Vector2, sz: Vector2, anchor: int) -> Vector2:
	return pt - (ANCHOR_FRAC.get(anchor, ANCHOR_FRAC[0]) as Vector2) * sz
