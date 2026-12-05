class_name MotionData
extends RefCounted
## =============================================================
## 【m170 角色运动文件（作者策划案"角色剪辑·角色本身的运动"定稿）】
## 运动文件以 .thx 代码态保存（chara/motion 目录），文件头 role="motion"。
## 载荷字段（作者定稿原文）：
##   begin_x/begin_y 绝对起点（留空=继承上一片段坐标；orix/oriy=本片段开始时
##     角色位置数据——镜像复活等公式可用它）
##   vanish/appear 上动作渐隐时间/本片段渐显时间（模拟消失后新位置出现）
##   x/y 速度、speed 速度倍乘（支持弹幕参数与运算）
## 约束：每个角色同一时间只能有一个运动片段。
## =============================================================
var name := "motion_sample"
var begin_x := "" ## 空=继承上一片段坐标
var begin_y := ""
var vanish := ""
var appear := ""
var x := "" ## x 轴速度（弹幕参数与运算）
var y := ""
var speed := ""

func to_payload() -> Dictionary:
	var out := {"name": name}
	for pair in [["begin_x", begin_x], ["begin_y", begin_y], ["vanish", vanish],
			["appear", appear], ["x", x], ["y", y], ["speed", speed]]:
		if str(pair[1]) != "":
			out[pair[0]] = str(pair[1])
	return out

static func from_payload(pl: Dictionary) -> MotionData:
	var m := MotionData.new() ## 本文件内自引用恒可用（外部引用才需 load 式）
	m.name = str(pl.get("name", "motion_sample"))
	m.begin_x = str(pl.get("begin_x", ""))
	m.begin_y = str(pl.get("begin_y", ""))
	m.vanish = str(pl.get("vanish", ""))
	m.appear = str(pl.get("appear", ""))
	m.x = str(pl.get("x", ""))
	m.y = str(pl.get("y", ""))
	m.speed = str(pl.get("speed", ""))
	return m

## THX1 代码态序列化（首行 THX1 + JSON{fmt,role:motion,payload}——与非压缩子文件同构）
func to_thx() -> String:
	return "THX1\n" + JSON.stringify({"fmt": "THX1", "role": "motion", "name": name,
		"payload": to_payload()}, "\t")

static func parse_thx(text: String) -> MotionData:
	if not text.begins_with("THX1"):
		return null
	var doc: Variant = JSON.parse_string(text.substr(5).strip_edges())
	if not (doc is Dictionary):
		return null
	var d: Dictionary = doc
	if str(d.get("role", "")) != "motion":
		return null
	return from_payload(d.get("payload", {}) as Dictionary)
