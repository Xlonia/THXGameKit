class_name FlowSignature
extends RefCounted
## =============================================================
## 【m94 流程=函数（作者 20261118：形参自动读取→输入框自动生成）】
## 每 op 声明形参表（名称/类型/默认/提示）——编辑器据此为流程步骤
## 自动生成对应输入框（原生 op 与开发者新增 op 同一机制=自动适配）；
## 存储格式不变（{op,arg,params}——arg=params 第 0 形参的历史承载，
## 读取时按形参表拆分）。
## 类型标注沿 C++/GDScript 类方法习惯：
##   entity=角色（目标定位器——函数调用式：closest()/enemies()/iterate(命题)…）
##   danmaku_sel=弹幕选择器（函数链式：radius(120).older(30)；all()=全场）
##   event=弹幕事件名            clip=片段名
##   int/float/string=标量
## 【流程 F1 20261214·作者批复 7/8】形参表补齐到策划案操作表全量（角色操作 22／
## 章节操作 5／实现新增 toast·print）——节点图的「操作节点」按本表自动分配输入框
## 与端口形状。形参可带 opt=true（留空有定义——不算未填）。
## text_of()=操作节点 → 现有执行器消费的文本形态 op(形参,形参…)：
## letenemy/letchara=op(角色选择器){角色操作}（策划案章节操作原文）。
## 关卡操作 15 个未实装（宿主无执行分支）——暂不登记形参（节点内单「参数」框兜底）。
## =============================================================

## 形参声明：op -> [{name, type, hint, dflt[, opt]}]
const SIGNATURES := {
	## —— 角色操作：符卡的操作（新二 L1351–1355）——
	"svgresign": [
		{"name": "序号", "type": "int", "hint": "空=默认圆形", "dflt": "0"},
	],
	"playclips": [
		{"name": "片段", "type": "clip", "hint": "片段名", "dflt": ""},
	],
	"loopclips": [
		{"name": "片段", "type": "clip", "hint": "片段名（循环至符卡结束）", "dflt": ""},
	],
	## —— 角色操作：对弹幕的操作（新二 L1323–1339）——
	"clean": [
		{"name": "范围", "type": "string", "hint": "inspellrange=注册图形范围；留空=同左", "dflt": "inspellrange"},
	],
	"reflex": [
		{"name": "弹幕选择", "type": "danmaku_sel", "hint": "留空=全场敌对弹；radius(120)=圆内；链式 radius(120).older(30)", "dflt": "", "opt": true},
	],
	"inverse": [
		{"name": "事件", "type": "event", "hint": "替换目标事件名", "dflt": ""},
		{"name": "弹幕选择", "type": "danmaku_sel", "hint": "留空=全场敌对弹；radius(120).older(30)=链式", "dflt": "", "opt": true},
	],
	"inversep": [
		{"name": "事件", "type": "event", "hint": "重生事件名", "dflt": ""},
		{"name": "弹幕选择", "type": "danmaku_sel", "hint": "留空=全场敌对弹；radius(120)=圆内", "dflt": "", "opt": true},
	],
	"revolt": [
		{"name": "目标", "type": "entity", "hint": "角色定位器：closest()/enemies()/randomp(命题)/iterate(命题)=敌侧遍历；留空=敌侧随机", "dflt": "", "opt": true},
	],
	"inheritdamage": [
		{"name": "事件", "type": "event", "hint": "伤害来源事件名", "dflt": ""},
		{"name": "弹幕选择", "type": "danmaku_sel", "hint": "留空=全场敌对弹；radius(120)=圆内", "dflt": "", "opt": true},
	],
	"danmaku": [
		{"name": "事件", "type": "event", "hint": "释放的弹幕事件名", "dflt": ""},
		{"name": "目标", "type": "entity", "hint": "角色定位器：closest()/enemies()/iterate(命题)=敌侧遍历；留空=敌侧随机", "dflt": "", "opt": true},
	],
	"totarget": [
		{"name": "条件", "type": "string", "hint": "目标须满足的条件（命题）", "dflt": ""},
		{"name": "角色", "type": "entity", "hint": "候选角色选择器", "dflt": ""},
	],
	"setdanmaku": [
		{"name": "弹幕选择器", "type": "danmaku_sel", "hint": "被改写的弹幕（留空=全部）", "dflt": "", "opt": true},
		{"name": "弹幕事件", "type": "event", "hint": "改为的事件（目标不变）", "dflt": ""},
	],
	## —— 角色操作：实体操作（新二 L1291–1301）——
	## 选择器留空=self（策划案：留空但逗号要保留——text_of 原样保留空位）
	"damage": [
		{"name": "角色选择器", "type": "entity", "hint": "留空=self；player=自机；closest()/enemies()…", "dflt": "", "opt": true},
		{"name": "数值", "type": "string", "hint": "伤害值", "dflt": ""},
	],
	"setresource": [
		{"name": "角色选择器", "type": "entity", "hint": "留空=self", "dflt": "", "opt": true},
		{"name": "资源名称", "type": "string", "hint": "pp/spell", "dflt": ""},
		{"name": "数量", "type": "string", "hint": "设定值", "dflt": ""},
	],
	"setclip": [
		{"name": "弹幕片段名称", "type": "clip", "hint": "片段名", "dflt": ""},
		{"name": "弹幕时间帧序号", "type": "int", "hint": "目标帧（tick）", "dflt": "0"},
	],
	"removeclip": [
		{"name": "弹幕片段名称", "type": "clip", "hint": "片段名", "dflt": ""},
		{"name": "弹幕时间帧序号", "type": "int", "hint": "特定帧；留空=任意帧一次", "dflt": "", "opt": true},
	],
	"setdamage": [
		{"name": "角色选择器", "type": "entity", "hint": "留空=self", "dflt": "", "opt": true},
		{"name": "数值", "type": "string", "hint": "伤害倍乘", "dflt": ""},
	],
	"setspell": [
		{"name": "符卡名称", "type": "string", "hint": "符卡名", "dflt": ""},
		{"name": "序号", "type": "int", "hint": "1=能力 n/2=符卡 s/3=主要 m（留空=主要）", "dflt": "", "opt": true},
	],
	## —— 角色操作：修饰操作（新二 L1305–1315；解除条件=modifiremove(命题)）——
	"stop": [
		{"name": "角色选择器", "type": "entity", "hint": "留空=self", "dflt": "", "opt": true},
		{"name": "方向轴", "type": "string", "hint": "x/y；留空=完全停滞", "dflt": "", "opt": true},
		{"name": "解除条件", "type": "string", "hint": "modifiremove(命题)；留空=整个关卡生效", "dflt": "", "opt": true},
	],
	"itemget": [
		{"name": "角色选择器", "type": "entity", "hint": "留空=self", "dflt": "", "opt": true},
		{"name": "范围", "type": "string", "hint": "磁吸半径（像素）", "dflt": ""},
		{"name": "解除条件", "type": "string", "hint": "modifiremove(命题)", "dflt": "", "opt": true},
	],
	"setspeed": [
		{"name": "角色选择器", "type": "entity", "hint": "留空=self", "dflt": "", "opt": true},
		{"name": "方向轴", "type": "string", "hint": "x/y", "dflt": "", "opt": true},
		{"name": "数字", "type": "string", "hint": "速度值", "dflt": ""},
		{"name": "解除条件", "type": "string", "hint": "modifiremove(命题)", "dflt": "", "opt": true},
	],
	"banshoot": [
		{"name": "角色选择器", "type": "entity", "hint": "留空=self", "dflt": "", "opt": true},
		{"name": "解除条件", "type": "string", "hint": "modifiremove(命题)", "dflt": "", "opt": true},
	],
	## —— 章节操作（新二 L913–925）——
	"letenemy": [
		{"name": "角色选择器", "type": "entity", "hint": "boss()/getenemy(命题)/closest()…（先前章节没被清除的角色）", "dflt": ""},
		{"name": "角色操作", "type": "string", "hint": "操作;操作…（op(参数) 形）", "dflt": ""},
	],
	"letchara": [
		{"name": "角色选择器", "type": "entity", "hint": "角色定位器", "dflt": ""},
		{"name": "角色操作", "type": "string", "hint": "操作;操作…（op(参数) 形）", "dflt": ""},
	],
	"setdanmakurate": [
		{"name": "数字", "type": "string", "hint": "新的弹幕事件帧率", "dflt": ""},
	],
	## cancel：实装=简化版（留空=解除所有有解除条件的操作；带参形=登记待接）
	"cancel": [
		{"name": "角色选择器", "type": "entity", "hint": "留空=全部", "dflt": "", "opt": true},
		{"name": "操作方法名", "type": "string", "hint": "留空=全部有解除条件的操作", "dflt": "", "opt": true},
	],
	"behaviorreset": [],
	## —— 实现新增（m117 脚本最小操作集；策划案无——待作者写入策划案）——
	"toast": [
		{"name": "文本", "type": "string", "hint": "字幕提示文本", "dflt": ""},
	],
	"print": [
		{"name": "文本", "type": "string", "hint": "控制台输出文本", "dflt": ""},
	],
}

## 形参类型 → 节点端口形状（作者 1130 端口形状规范：数字=方/列表=日/字符串=W/命题=三角）
const TYPE_DTYPE := {
	"int": "num", "float": "num", "entity": "list", "danmaku_sel": "list",
	"string": "str", "event": "str", "clip": "str",
}

## 形参表读取（未知 op=单 string 形参兜底——开发者新 op 自动适配的保底形态）
static func params_of(op: String) -> Array:
	return SIGNATURES.get(op.strip_edges().to_lower(), [{"name": "参数", "type": "string", "hint": "", "dflt": ""}])

static func has_signature(op: String) -> bool:
	return SIGNATURES.has(op.strip_edges().to_lower())

## 形参的端口形状（形参带 dtype 以其为准，否则按类型映射）
static func dtype_of(spec: Dictionary) -> String:
	return str(spec.get("dtype", TYPE_DTYPE.get(str(spec.get("type", "string")), "str")))

## {op,arg,params} → 形参值数组（按形参表拆分：第 0 形参=arg 承载，其余=params 逗号段）
static func split_args(st: Dictionary) -> Array:
	var sig: Array = params_of(String(st.get("op", "")))
	var arg: String = String(st.get("arg", ""))
	var rest: String = String(st.get("params", ""))
	var out: Array = []
	for i in sig.size():
		if i == 0:
			out.append(arg)
		else:
			## 逗号拆段（引号内逗号不拆——命题可能含引号字符串）
			var segs := _split_quote(rest)
			out.append(segs[i - 1] if i - 1 < segs.size() else "")
	return out

## 形参值数组 → {op,arg,params}（写回）
static func join_args(op: String, vals: Array) -> Dictionary:
	var sig: Array = params_of(op)
	var arg: String = String(vals[0]) if vals.size() > 0 else ""
	var rest_segs: PackedStringArray = PackedStringArray()
	for i in range(1, sig.size()):
		rest_segs.append(String(vals[i]) if i < vals.size() else "")
	return {"op": op, "arg": arg, "params": ",".join(rest_segs)}

## 操作节点 → 现有执行器消费的文本形态：
##   常规 op(形参1,形参2…)——无形参/全部留空=op()（宿主只认 op(…) 形，裸 op 名落未实装分支）
##   letenemy/letchara=op(角色选择器){角色操作}（策划案章节操作原文）
static func text_of(op: String, vals: Array) -> String:
	var o := op.strip_edges().to_lower()
	var sig: Array = params_of(o)
	if o == "letenemy" or o == "letchara":
		var sel := String(vals[0]).strip_edges() if vals.size() > 0 else ""
		var body := String(vals[1]).strip_edges() if vals.size() > 1 else ""
		return "%s(%s){%s}" % [o, sel, body]
	var args: Array = []
	for i in sig.size():
		args.append(String(vals[i]) if i < vals.size() else "")
	var all_blank := true
	for a in args:
		if String(a).strip_edges() != "":
			all_blank = false
			break
	if all_blank:
		return o + "()" ## 无形参/全部留空=op()
	return "%s(%s)" % [o, ",".join(PackedStringArray(args))]

## 旧文本 op(…) → op 与形参数组（迁移旧格式触发器用；无括号=单 op 名；括号内为空=无形参）
static func parse_text(text: String) -> Dictionary:
	var t := text.strip_edges()
	var lp := t.find("(")
	if lp > 0:
		var o0 := t.substr(0, lp).strip_edges().to_lower()
		if (o0 == "letenemy" or o0 == "letchara") and t.contains("){") and t.ends_with("}"):
			var bi := t.find("){")
			return {"op": o0, "args": [t.substr(lp + 1, bi - lp - 1).strip_edges(),
				t.substr(bi + 2, t.length() - bi - 3).strip_edges()]}
	if lp > 0 and t.ends_with(")"):
		var o := t.substr(0, lp).strip_edges().to_lower()
		var inside := t.substr(lp + 1, t.length() - lp - 2)
		return {"op": o, "args": _split_quote(inside) if inside.strip_edges() != "" else []}
	return {"op": t.to_lower(), "args": []}

## 引号感知逗号拆分（RFC4180 算法）
static func _split_quote(s: String) -> Array:
	var out: Array = []
	var cur := ""
	var in_q := false
	for ch in s:
		if ch == "\"":
			in_q = not in_q
			cur += ch
		elif ch == "," and not in_q:
			out.append(cur)
			cur = ""
		else:
			cur += ch
	out.append(cur)
	return out
