class_name FlowSignature
extends RefCounted
## =============================================================
## 【m94 流程=函数（作者 20261118：形参自动读取→输入框自动生成）】
## 每 op 声明形参表（名称/类型/默认/提示）——编辑器据此为流程步骤
## 自动生成对应输入框（原生 op 与开发者新增 op 同一机制=自动适配）；
## 存储格式不变（{op,arg,params}——arg=params 第 0 形参的历史承载，
## 读取时按形参表拆分）。
## 类型标注沿 C++/GDScript 类方法习惯：
##   entity=角色（【m207·作者裁定4】三层语法：命题变量 self/enemies/player=不带括号；
##   命题检测 closest()/iterate(命题)…=函数式；抽取方法=(数组).min()/.max()/.random()=0.2.1）
##   danmaku_sel=弹幕选择器（函数链式：radius(120).older(30)；all()=全场）
##   event=弹幕事件名            clip=片段名
##   int/float/string=标量
## 【流程 F1 20261214·作者批复 7/8】形参表补齐到策划案操作表全量（角色操作 22／
## 章节操作 5／实现新增 toast·print）——节点图的「操作节点」按本表自动分配输入框
## 与端口形状。形参可带 opt=true（留空有定义——不算未填）。
## text_of()=操作节点 → 现有执行器消费的文本形态 op(形参,形参…)：
## letenemy/letchara=op(角色选择器){角色操作}（策划案章节操作原文）。
## 【流程 F3 20261217】关卡操作 15 个按策划案形参登记（节点内出现对应输入框）；代码块
## if/for=块体嵌套的操作节点序列（FlowScript.ops 的 body/else）。实装状态见 OP_DOC.impl。
## 【m206 20261219】术语对齐（作者：节点=一行代码/句式/数据；语块=花括号括注的若干行）：
##   语句节点（if/for/while）=括号+语块起点/终点槽位；新增通用流程 warning（#warning 式手动
##   警告，新二 L1455）；display(位置，字符串，字体) 按新二 L1149–1159。
## =============================================================

## 形参声明：op -> [{name, type, hint, dflt[, opt]}]
const SIGNATURES := {
	## —— 角色操作：符卡的操作（新二 L1351–1355）——
	"svgresign": [
		{"name": "序号", "type": "int", "hint": "空=默认圆形", "dflt": "0"},
	],
	"playclips": [
		{"name": "片段", "type": "clip", "wizard": "dyn:clips", "hint": "片段名", "dflt": ""},
	],
	"loopclips": [
		{"name": "片段", "type": "clip", "wizard": "dyn:clips", "hint": "片段名（循环至符卡结束）", "dflt": ""},
	],
	## —— 角色操作：对弹幕的操作（新二 L1323–1339）——
	"clean": [
		{"name": "范围", "type": "string", "hint": "inspellrange=注册图形范围；留空=同左", "dflt": "inspellrange"},
	],
	"reflex": [
		{"name": "弹幕选择", "type": "danmaku_sel", "wizard": "dyn:events", "hint": "留空=全场敌对弹；radius(120)=圆内；链式 radius(120).older(30)", "dflt": "", "opt": true},
	],
	"inverse": [
		{"name": "事件", "type": "event", "wizard": "dyn:events", "hint": "替换目标事件名", "dflt": ""},
		{"name": "弹幕选择", "type": "danmaku_sel", "wizard": "dyn:events", "hint": "留空=全场敌对弹；radius(120).older(30)=链式", "dflt": "", "opt": true},
	],
	"inversep": [
		{"name": "事件", "type": "event", "wizard": "dyn:events", "hint": "重生事件名", "dflt": ""},
		{"name": "弹幕选择", "type": "danmaku_sel", "wizard": "dyn:events", "hint": "留空=全场敌对弹；radius(120)=圆内", "dflt": "", "opt": true},
	],
	"revolt": [
		{"name": "目标", "type": "entity", "wizard": "selector", "hint": "角色选择器：enemies=触发者的敌对一方（复数·裸名）；closest()/randomp(命题)/iterate(命题)=敌侧遍历；留空=敌侧随机", "dflt": "", "opt": true},
	],
	"inheritdamage": [
		{"name": "事件", "type": "event", "wizard": "dyn:events", "hint": "伤害来源事件名", "dflt": ""},
		{"name": "弹幕选择", "type": "danmaku_sel", "wizard": "dyn:events", "hint": "留空=全场敌对弹；radius(120)=圆内", "dflt": "", "opt": true},
	],
	"danmaku": [
		{"name": "事件", "type": "event", "wizard": "dyn:events", "hint": "释放的弹幕事件名", "dflt": ""},
		{"name": "目标", "type": "entity", "wizard": "selector", "hint": "角色选择器：enemies=触发者的敌对一方（复数·裸名）；closest()/iterate(命题)=敌侧遍历；留空=敌侧随机", "dflt": "", "opt": true},
	],
	"totarget": [
		{"name": "条件", "type": "string", "dtype": "prop", "hint": "目标须满足的条件（命题）——可由「命题嵌套」拉线", "dflt": ""},
		{"name": "角色", "type": "entity", "wizard": "selector", "hint": "候选角色选择器", "dflt": ""},
	],
	"setdanmaku": [
		{"name": "弹幕选择器", "type": "danmaku_sel", "wizard": "dyn:events", "hint": "被改写的弹幕（留空=全部）", "dflt": "", "opt": true},
		{"name": "弹幕事件", "type": "event", "wizard": "dyn:events", "hint": "改为的事件（目标不变）", "dflt": ""},
	],
	## —— 角色操作：实体操作（新二 L1291–1301）——
	## 选择器留空=self（策划案：留空但逗号要保留——text_of 原样保留空位）
	"damage": [
		{"name": "角色选择器", "type": "entity", "wizard": "selector", "hint": "留空=self（裸名，不带括号）；player=自机；enemies=触发者的敌对一方；closest()/iterate(命题)…=函数式", "dflt": "", "opt": true},
		{"name": "数值", "type": "float", "hint": "伤害值（数字；可由查询/运算/常量节点拉线）", "dflt": ""},
	],
	"setresource": [
		{"name": "角色选择器", "type": "entity", "wizard": "selector", "hint": "留空=self", "dflt": "", "opt": true},
		{"name": "资源名称", "type": "string", "hint": "pp=技力／spell=符卡", "dflt": "", "choices": ["pp", "spell"]},
		{"name": "数量", "type": "float", "hint": "设定值（数字；可由查询/运算/常量节点拉线）", "dflt": ""},
	],
	"setclip": [
		{"name": "弹幕片段名称", "type": "clip", "wizard": "dyn:clips", "hint": "片段名", "dflt": ""},
		{"name": "弹幕时间帧序号", "type": "int", "hint": "目标帧（tick）", "dflt": "0"},
	],
	"removeclip": [
		{"name": "弹幕片段名称", "type": "clip", "wizard": "dyn:clips", "hint": "片段名", "dflt": ""},
		{"name": "弹幕时间帧序号", "type": "int", "hint": "特定帧；留空=任意帧一次", "dflt": "", "opt": true},
	],
	"setdamage": [
		{"name": "角色选择器", "type": "entity", "wizard": "selector", "hint": "留空=self", "dflt": "", "opt": true},
		{"name": "数值", "type": "float", "hint": "伤害倍乘（数字；可由查询/运算/常量节点拉线）", "dflt": ""},
	],
	"setspell": [
		{"name": "符卡名称", "type": "string", "wizard": "dyn:spells", "hint": "符卡名", "dflt": ""},
		{"name": "序号", "type": "int", "hint": "1=能力 n/2=符卡 s/3=主要 m（留空=主要）", "dflt": "", "opt": true},
	],
	## —— 角色操作：修饰操作（新二 L1305–1315；解除条件=modifiremove(命题)）——
	"stop": [
		{"name": "角色选择器", "type": "entity", "wizard": "selector", "hint": "留空=self", "dflt": "", "opt": true},
		{"name": "方向轴", "type": "string", "hint": "x/y；留空=完全停滞", "dflt": "", "opt": true, "choices": ["x", "y", ""]},
		{"name": "解除条件", "type": "string", "dtype": "prop", "hint": "modifiremove(命题)；留空=整个关卡生效", "dflt": "", "opt": true},
	],
	## 【m207·新二 L1295–1297】战利品两操作（角色流程物品相关——作者 20261224"语义修改和流程新增"）
	"setloot": [
		{"name": "角色选择器", "type": "entity", "wizard": "selector", "hint": "留空=self", "dflt": "", "opt": true},
		{"name": "战利品表", "type": "string", "hint": "要修改的战利品表名", "dflt": ""},
		{"name": "资源名称", "type": "string", "hint": "表内资源", "dflt": ""},
		{"name": "数量", "type": "float", "hint": "新的数量", "dflt": "0"},
	],
	"droploot": [
		{"name": "角色选择器1", "type": "entity", "wizard": "selector", "hint": "掉落者；留空=self", "dflt": "", "opt": true},
		{"name": "战利品表名", "type": "string", "hint": "掉落她挂载的对应战利品表", "dflt": ""},
		{"name": "次数", "type": "int", "hint": "掉落次数", "dflt": "1"},
		{"name": "角色选择器2", "type": "entity", "wizard": "selector", "hint": "可拾取者；留空=自机", "dflt": "", "opt": true},
	],
	"itemget": [
		{"name": "角色选择器", "type": "entity", "wizard": "selector", "hint": "留空=self", "dflt": "", "opt": true},
		{"name": "范围", "type": "float", "hint": "磁吸半径（像素·数字；可由查询/运算/常量节点拉线）", "dflt": ""},
		{"name": "解除条件", "type": "string", "dtype": "prop", "hint": "modifiremove(命题)", "dflt": "", "opt": true},
	],
	"setspeed": [
		{"name": "角色选择器", "type": "entity", "wizard": "selector", "hint": "留空=self", "dflt": "", "opt": true},
		{"name": "方向轴", "type": "string", "hint": "x/y", "dflt": "", "opt": true, "choices": ["x", "y"]},
		{"name": "数字", "type": "float", "hint": "速度值（数字；可由查询/运算/常量节点拉线）", "dflt": ""},
		{"name": "解除条件", "type": "string", "dtype": "prop", "hint": "modifiremove(命题)", "dflt": "", "opt": true},
	],
	"banshoot": [
		{"name": "角色选择器", "type": "entity", "wizard": "selector", "hint": "留空=self", "dflt": "", "opt": true},
		{"name": "解除条件", "type": "string", "dtype": "prop", "hint": "modifiremove(命题)", "dflt": "", "opt": true},
	],
	## —— 章节操作（新二 L913–925）——
	"letenemy": [
		{"name": "角色选择器", "type": "entity", "wizard": "selector", "hint": "boss()/getenemy(命题)/closest()…（先前章节没被清除的角色）", "dflt": ""},
		{"name": "角色操作", "type": "string", "wizard": "dyn:ops", "hint": "操作;操作…（op(参数) 形）", "dflt": ""},
	],
	"letchara": [
		{"name": "角色选择器", "type": "entity", "wizard": "selector", "hint": "角色定位器", "dflt": ""},
		{"name": "角色操作", "type": "string", "wizard": "dyn:ops", "hint": "操作;操作…（op(参数) 形）", "dflt": ""},
	],
	"setdanmakurate": [
		{"name": "数字", "type": "float", "hint": "新的弹幕事件帧率（数字；可由查询/运算/常量节点拉线）", "dflt": ""},
	],
	## cancel：实装=简化版（留空=解除所有有解除条件的操作；带参形=登记待接）
	"cancel": [
		{"name": "角色选择器", "type": "entity", "wizard": "selector", "hint": "留空=全部", "dflt": "", "opt": true},
		{"name": "操作方法名", "type": "string", "wizard": "dyn:ops", "hint": "留空=全部有解除条件的操作", "dflt": "", "opt": true},
	],
	"behaviorreset": [],
	## —— 实现新增（m117 脚本最小操作集；策划案无——待作者写入策划案）——
	"toast": [
		{"name": "文本", "type": "string", "hint": "字幕提示文本", "dflt": ""},
	],
	"print": [
		{"name": "文本", "type": "string", "hint": "控制台输出文本", "dflt": ""},
	],
	## —— 通用流程（新二 L1453–1455：语句/参数/调试节点——各处可用，不特定于一个对象）——
	"warning": [
		{"name": "字符串", "type": "string", "hint": "警告内容（备忘）——节点存在，检查面板就留一条黄色警告；执行时不做任何事", "dflt": ""},
	],
	## —— 关卡操作（新二 L1129–1155）+ 关卡修饰操作（L1159–1161）——
	## 【流程 F3】按策划案形参登记（节点内出现对应输入框/端口形状）；实装状态见 OP_DOC.impl。
	"graze": [
		{"name": "距离", "type": "int", "hint": "擦弹距离（像素）——留空=宿主默认擦弹半径", "dflt": "", "opt": true},
	],
	"miss": [],
	"extend": [
		{"name": "数量", "type": "int", "hint": "增加的残机数", "dflt": "1"},
	],
	"bomb": [
		{"name": "数量", "type": "int", "hint": "增加的符卡数", "dflt": "1"},
	],
	"spell": [
		{"name": "序号", "type": "int", "hint": "强制释放的符卡序号（从 0 开始）；留空=0", "dflt": "", "opt": true},
	],
	"bonus": [
		{"name": "数", "type": "int", "hint": "额外奖励分数", "dflt": ""},
	],
	"ruleget": [
		{"name": "角色选择器", "type": "entity", "wizard": "selector", "hint": "boss()/player/enemies（self/player/enemies=裸名变量）/iterate(命题)…", "dflt": ""},
		{"name": "规则tag", "type": "string", "wizard": "dyn:rule_tags", "hint": "场地规则的 tag", "dflt": ""},
	],
	"ruleset": [
		{"name": "规则tag", "type": "string", "wizard": "dyn:rule_tags", "hint": "场地规则的 tag", "dflt": ""},
		{"name": "下属参数", "type": "string", "hint": "规则内声明的变量名", "dflt": ""},
		{"name": "目标值", "type": "string", "dtype": "any", "hint": "新值（至 rulereset 为止；数字或文本，可由节点拉线）", "dflt": ""},
	],
	"rulereset": [
		{"name": "规则tag", "type": "string", "wizard": "dyn:rule_tags", "hint": "场地规则的 tag", "dflt": ""},
		{"name": "下属参数", "type": "string", "hint": "留空=还原整个场地规则", "dflt": "", "opt": true},
	],
	## 【m207·新二 L1153】display(位置，字符串，字体，解除条件)：位置="(位置x,位置y,锚点)"
	## =场地上的一个绝对的点 + 锚点 0~8（字幕框以该锚点为起点与对齐点）；字体=包内字体或 os-系统字体；
	## 解除条件=命题（作者 20261224 在 display 描述后追加的参数），成立=清除该位置文字，留空=常驻
	"display": [
		{"name": "位置", "type": "string", "hint": "(位置x,位置y,锚点)：场地坐标 x,y（左上为原点，400×400）+ 锚点 0~8（0 中央／1 正上方／2 右上角／3 正右侧／4 右下角／5 正下方／6 左下角／7 正左侧／8 左上角）", "dflt": "(200,200,0)"},
		{"name": "字符串", "type": "string", "hint": "显示的文字；留空=清除该位置的文字", "dflt": ""},
		{"name": "字体", "type": "string", "hint": "thxp/thxe 内包含的字体（名或路径，如 ui / fonts/ui.ttf）；系统字体加前缀 os-（如 os-simsun，注意版权）；留空=默认字体", "dflt": "", "opt": true},
		{"name": "解除条件", "type": "string", "dtype": "prop", "hint": "命题（章节/关卡条件语境）；成立时清除该位置的文字；留空=常驻", "dflt": "", "opt": true},
	],
	"effect": [
		{"name": "图像资源", "type": "string", "hint": "图片名（“spell card”=符卡宣言背景）", "dflt": ""},
		{"name": "矢量动画", "type": "string", "hint": "矢量动画名（每帧=渲染中心）", "dflt": ""},
	],
	"image": [
		{"name": "图像资源", "type": "string", "hint": "图片名（如符卡宣言立绘）", "dflt": ""},
		{"name": "贝塞尔文件", "type": "string", "hint": "运动曲线文件", "dflt": ""},
		{"name": "起点在画布的位置", "type": "string", "hint": "x,y", "dflt": ""},
		{"name": "速度", "type": "int", "hint": "像素/帧", "dflt": "0"},
	],
	"dialog": [
		{"name": "对话文件", "type": "string", "hint": "场内对话链条（.thx role=dialog）", "dflt": ""},
		{"name": "主题", "type": "string", "hint": "对话主题", "dflt": ""},
	],
	## —— 关卡修饰操作（新二 L1159–1161；解除条件=命题，到成立为止）——
	"setpause": [
		{"name": "角色选择器", "type": "entity", "wizard": "selector", "hint": "不暂停的角色；留空=无豁免", "dflt": "", "opt": true},
		{"name": "弹幕选择器", "type": "danmaku_sel", "wizard": "dyn:events", "hint": "不暂停的弹幕；留空=无豁免", "dflt": "", "opt": true},
		{"name": "解除条件", "type": "string", "dtype": "prop", "hint": "命题；留空=持续到关卡结束", "dflt": "", "opt": true},
	],
	"settempo": [
		{"name": "数字", "type": "float", "hint": "速度倍率（1=原速）", "dflt": "1"},
		{"name": "角色选择器", "type": "entity", "wizard": "selector", "hint": "不变速的角色；留空=无豁免", "dflt": "", "opt": true},
		{"name": "弹幕选择器", "type": "danmaku_sel", "wizard": "dyn:events", "hint": "不变速的弹幕；留空=无豁免", "dflt": "", "opt": true},
		{"name": "解除条件", "type": "string", "dtype": "prop", "hint": "命题；留空=持续到关卡结束", "dflt": "", "opt": true},
	],
	## —— 语句节点（节点图流程控制；策划案无——作者批复"有分支或代码块（if/for）→顶部开口"）——
	## 【m206】术语对齐（作者 20261219）：语句节点=括号（头部位）+ 语块起点/终点槽位；语块=花括号
	## 括注的操作节点序列（FlowScript.ops 的 body/else 嵌套）；等级取语块内最高操作。while=作者点名补上。
	"if": [
		{"name": "条件", "type": "string", "dtype": "prop", "hint": "括号内：命题 hp<100 / chaptertime>=60（可由「命题嵌套」拉线）；成立=执行「则」语块，否则执行「否则」语块；留空=恒成立", "dflt": "", "opt": true},
	],
	"for": [
		{"name": "遍历", "type": "string", "wizard": "selector", "hint": "任何角色选择器：enemies/player/self=命题变量（裸名不带括号·enemies=触发者的敌对一方）；closest()/iterate(命题)/geniterate(命题,类型)=命题检测；数字=重复 N 次（循环变量 i）——对每个选中角色执行一次语块；留空=enemies", "dflt": "", "opt": true},
	],
	"while": [
		{"name": "条件", "type": "string", "dtype": "prop", "hint": "括号内：条件成立就反复执行语块（每次重新判断；单次触发内最多 256 次——性能红线）；留空=恒成立（执行满 256 次后强制停止）", "dflt": "", "opt": true},
	],
}

## 形参类型 → 节点端口形状（作者 1130 端口形状规范：数字=方/列表=日/字符串=W/命题=三角）
const TYPE_DTYPE := {
	"int": "num", "float": "num", "entity": "list", "danmaku_sel": "list",
	"string": "str", "event": "str", "clip": "str",
}

## =============================================================
## 【流程 F2·作者 20261216】操作说明表——节点菜单窗口"用额外窗口的空间介绍这个流程
## 是干什么的"。zh=策划案原意（出处=新二行号）；impl=实装状态（""=已实装，否则写明
## 差异/未实装原因——实装进度变化时同步改这里）；args=策划案形参串（未登记形参的
## 关卡操作用它在菜单里展示形参）。
## =============================================================
const OP_DOC := {
	## —— 角色操作：符卡的操作（新二 L1351–1355）——
	"svgresign": {"zh": "注册或更新一个矢量图形，存活至符卡持续时间结束，在符卡内标一个序号；图形留空=默认圆形。该图形可作为选择器（原符卡消弹机制的规范化形态）",
		"src": "新二 L1351", "impl": "简化实装：仅圆形，半径取宿主档位（能力 80/符卡 200/主要 500）"},
	"playclips": {"zh": "在该符卡上播放一次独立于章节的弹幕片段", "src": "新二 L1353", "impl": ""},
	"loopclips": {"zh": "在该符卡上循环播放一个独立于章节的弹幕片段（至符卡结束）", "src": "新二 L1355", "impl": ""},
	## —— 角色操作：实体操作（新二 L1291–1301）——
	"damage": {"zh": "对一个角色造成来自触发角色的伤害；目标是自机且未开启 HP 进位系统时，无论数值多少均改为扣除 1 残机", "src": "新二 L1291", "impl": ""},
	"setresource": {"zh": "为一个角色的资源或掉落资源设定一个特定值（角色所属资源应用于自机，掉落资源应用于敌机）", "src": "新二 L1293",
		"impl": "资源名已实装 pp／spell"},
	"setclip": {"zh": "为当前角色在目标帧添加新的弹幕片段", "src": "新二 L1295",
		"impl": "部分实装：已登记片段槽，发射消费点待接"},
	"removeclip": {"zh": "为当前角色移除某一帧的特定弹幕片段一次", "src": "新二 L1297",
		"impl": "部分实装：已登记片段槽，发射消费点待接"},
	"setdamage": {"zh": "倍乘角色伤害", "src": "新二 L1299", "impl": ""},
	"setspell": {"zh": "为当前角色覆盖新的符卡为序号位符卡", "src": "新二 L1301", "impl": ""},
	## —— 角色操作：修饰操作（新二 L1305–1315）——
	"stop": {"zh": "禁用一个角色的某个方向轴，直至到达解除条件；不填写方向轴则完全停滞这个角色", "src": "新二 L1309", "impl": ""},
	"setloot": {"zh": "为一个角色的战利品表修改其中资源的数量", "src": "新二 L1295",
		"impl": "未实装——待战利品表数据模型（游戏资源系统）落地（作者 20261224：物品相关流程新增）"},
	"droploot": {"zh": "使得角色选择器1的所有角色掉落若干次她挂载的对应战利品表的所有资源，并可被角色选择器2拾取（留空=自机）", "src": "新二 L1297",
		"impl": "未实装——待战利品表数据模型与拾取链（游戏资源系统）落地（作者 20261224：物品相关流程新增）"},
	"itemget": {"zh": "为一个角色设定磁吸效果，可以让半径范围内的道具自动吸附", "src": "新二 L1311", "impl": ""},
	"setspeed": {"zh": "为一个角色的方向的速度设置运动速度，也可使得到达某个目的点的运动中断，以及类似辉针城鬼人正邪给自机的反方向速度", "src": "新二 L1313", "impl": ""},
	"banshoot": {"zh": "令一个角色的弹幕事件被跳过，使其不再能发射弹幕（时符、角色符卡等）", "src": "新二 L1315", "impl": ""},
	## —— 角色操作：对弹幕的操作（新二 L1323–1339）——
	"danmaku": {"zh": "在该角色上释放一个弹幕事件，对其目标发射（事件含 gettarget 表达时目标必填）", "src": "新二 L1323", "impl": ""},
	"clean": {"zh": "清除对于该角色有伤害的所有特定弹幕（inspellrange=注册图形范围）", "src": "新二 L1325", "impl": ""},
	"reflex": {"zh": "将弹幕以相反方向反射过来，同接触场地边缘的弹幕反射", "src": "新二 L1327", "impl": ""},
	"inverse": {"zh": "将弹幕实体替换为特定弹幕实体", "src": "新二 L1329", "impl": ""},
	"inversep": {"zh": "将弹幕实体替换为特定弹幕事件起点", "src": "新二 L1331", "impl": ""},
	"totarget": {"zh": "将弹幕目标定位特定条件的满足者，并使得弹幕的 gettarget 参数指向该目标", "src": "新二 L1333",
		"impl": "未实装——运行期响亮提示"},
	"inheritdamage": {"zh": "使得所有角色继承某一个弹幕事件的伤害", "src": "新二 L1335", "impl": ""},
	"setdanmaku": {"zh": "使得所有满足条件的弹幕变为特定事件的弹幕，但目标不变", "src": "新二 L1337",
		"impl": "未实装——运行期响亮提示"},
	"revolt": {"zh": "将弹幕的当前发射者改为角色选择器 1 定位的角色，并使得目标瞄准角色选择器 2 的随机角色", "src": "新二 L1339",
		"impl": "简化实装：发射者=施法者，弹幕选择留空=全部敌对弹"},
	## —— 章节操作（新二 L913–925；behaviorReset 见 L1075）——
	"letenemy": {"zh": "为先前章节没有被清除的一个角色施加一个角色操作流程——主要给 boss 用（直接 letenemy(boss){spell“什么什么”} 给原先的 boss 放新的符卡）", "src": "新二 L915", "impl": ""},
	"letchara": {"zh": "为一个角色施加一个角色操作流程", "src": "新二 L917", "impl": ""},
	"setdanmakurate": {"zh": "为当前章节剩余事件里覆盖一个新的弹幕事件帧率", "src": "新二 L919",
		"impl": "未实装——运行期响亮提示"},
	"cancel": {"zh": "使得特定角色或特定操作的解除条件设定为 true，持续一个事件帧；可以留空即解除所有有解除条件的操作", "src": "新二 L921",
		"impl": "简化实装：留空=解除全部带解除条件的操作；按角色/操作名匹配待接"},
	"behaviorreset": {"zh": "行为检测重置（重新开始统计行为检测的数值）", "src": "新二 L1075",
		"impl": "未实装——运行期响亮提示"},
	## —— 实现新增（m117 脚本最小操作集；策划案暂无）——
	"toast": {"zh": "在战场/预览 HUD 显示一条提示字幕（调试用）——实现新增，策划案暂无", "src": "实现新增", "impl": ""},
	"print": {"zh": "向调试控制台输出一条日志（调试用）——实现新增，策划案暂无", "src": "实现新增", "impl": ""},
	"warning": {"zh": "手动设置警告，或者起到备忘作用：只要这个节点存在，检查面板就留一条黄色警告“您在此处标注了一项值得注意的事情：（警告内容）”；执行时不做任何事",
		"src": "新二 L1455 通用流程（作者 20261219：像 #warning；不做 #error——会给保存造成麻烦）", "impl": ""},
	## —— 关卡操作（新二 L1129–1155）+ 关卡修饰操作（L1159–1161）——【流程 F3】部分实装 ——
	"graze": {"zh": "触发一次假的擦弹效果", "src": "新二 L1129",
		"impl": "部分实装：记一次擦弹（行为检测 graze +1、宿主擦弹计数）；擦弹特效本身随宿主后续批"},
	"miss": {"zh": "强制走一次被弹流程", "src": "新二 L1131",
		"impl": "部分实装：残机 −1、行为检测 miss +1；决斗宿主不对自机走 take_hit（待作者核对）"},
	"extend": {"zh": "增加特定数量残机", "src": "新二 L1133",
		"impl": "部分实装：内核关卡状态 LevelState 残机 +N（宿主暂无残机显示）"},
	"bomb": {"zh": "增加特定数量符卡", "src": "新二 L1135", "impl": ""},
	"spell": {"zh": "强制释放符卡；若不止一个符卡则填写序号，序号从 0 开始", "src": "新二 L1137",
		"impl": "未实装——需接入符卡释放系统（随后批）"},
	"bonus": {"zh": "额外奖励分数", "src": "新二 L1139",
		"impl": "部分实装：内核关卡状态 LevelState 分数 +N（宿主暂无分数显示）"},
	"ruleget": {"zh": "为角色应用场地规则", "src": "新二 L1141",
		"impl": "未实装——依赖场地规则变量模型（随后批）"},
	"ruleset": {"zh": "为场地规则的某一个参数设定为一个新的值，直至被 rulereset", "src": "新二 L1143",
		"impl": "未实装——依赖场地规则变量模型（随后批）"},
	"rulereset": {"zh": "为场地规则的某一个参数还原；若不填写下属参数，则还原整个场地规则", "src": "新二 L1145（原文写“设定为一个新的值”=笔误，按“还原”）",
		"impl": "未实装——依赖场地规则变量模型（随后批）"},
	"display": {"zh": "文字显示，用于在场地内显示分数结算、倒计时等的操作；位置=场地上的一个绝对的点+锚点（0~8），字幕框以它为起点和对齐点；解除条件=命题，成立时清除该位置的文字（留空=常驻）",
		"src": "新二 L1149–1159（作者 20261219 更新）",
		"impl": "已实装：同一位置再次 display=覆盖、字符串留空=清除；字体支持包内字体与 os-系统字体。字幕框样式与显示时长待专门探讨"},
	"effect": {"zh": "以矢量动画每帧为渲染中心，显示图片效果；把图像改为“spell card”就是原作的符卡宣言背景", "src": "新二 L1151",
		"impl": "未实装——依赖矢量动画资产（随后批）"},
	"image": {"zh": "显示一个图像，以“速度”（像素/帧）沿贝塞尔文件的曲线运动；可用于显示原作符卡宣言立绘", "src": "新二 L1153",
		"impl": "未实装——依赖贝塞尔文件资产（随后批）"},
	"dialog": {"zh": "以一个主题，显示内嵌对话", "src": "新二 L1155",
		"impl": "未实装——场内对话系统（m168 策划案草稿）独立批次"},
	## —— 关卡修饰操作（新二 L1159–1161）——
	"setpause": {"zh": "暂停关卡所有的弹幕与角色，除了特定角色，直到解除条件满足", "src": "新二 L1159",
		"impl": "未实装——需改动弹幕热路径的全局暂停（随后批）"},
	"settempo": {"zh": "为关卡所有的弹幕与角色设定一个速度，除了特定角色，直到解除条件满足", "src": "新二 L1161",
		"impl": "未实装——需改动弹幕热路径的全局变速（随后批）"},
	## —— 语句节点（节点图流程控制；策划案无）——
	"if": {"zh": "语句节点：括号内是条件；成立执行「则」语块，否则执行「否则」语块（可空）。语块范围=「语块起点」到「语块终点」两个槽位之间的连线",
		"src": "作者批复 20261126（有分支或代码块（if/for）→顶部开口）·20261219（语块起点/终点槽位）", "impl": ""},
	"for": {"zh": "语句节点：对括号内「遍历」选中的每一个对象执行一次语块（“使得每个……，执行接下来的语句”）——任何角色选择器=逐个选中角色（语块内角色操作以该角色为主体）；数字=重复 N 次（循环变量 i）",
		"src": "作者批复 20261126·20261219（for 支持任何可用选择器的对象）", "impl": ""},
	"while": {"zh": "语句节点：括号内的条件成立时反复执行语块（每次重新判断）；单次触发内最多 256 次",
		"src": "作者 20261219（“别忘了括号和 while”）", "impl": ""},
}

## 操作说明（未登记=空字典）：{zh, src, impl, args?}
static func doc_of(op: String) -> Dictionary:
	return OP_DOC.get(op.strip_edges().to_lower(), {})

## 操作分组（角色级五族——策划案小节标题与登记序）
const _GROUPS_CHARA := [
	["符卡的操作", ["svgresign", "playclips", "loopclips"]],
	["角色实体操作", ["damage", "setresource", "setloot", "droploot", "setclip", "removeclip", "setdamage", "setspell"]],
	["角色修饰操作（有解除条件，到解除条件生效为止）", ["stop", "itemget", "setspeed", "banshoot"]],
	["角色对弹幕的操作", ["danmaku", "clean", "reflex", "inverse", "inversep", "totarget", "inheritdamage", "setdanmaku", "revolt"]],
	["实现新增（调试用）", ["toast", "print"]],
]
const _GROUPS_CHAPTER := [["章节操作", ["letenemy", "letchara", "setdanmakurate", "cancel", "behaviorreset"]]]
const _GROUPS_LEVEL := [
	["关卡操作", ["graze", "miss", "extend", "bomb", "spell", "bonus", "ruleget", "ruleset", "rulereset", "display", "effect", "image", "dialog"]],
	["关卡修饰操作", ["setpause", "settempo"]],
]
const _SPELL_FIRST := ["svgresign", "playclips", "loopclips", "danmaku", "clean"]
## 【流程 F3/m206】语句节点（括号＋语块起点/终点）：流程控制，任何范围的脚本都可用——排在
## 该范围的操作之后（不改变各范围首项）；语句自身=角色级，等级取语块内最高操作。
const BLOCK_OPS := ["if", "for", "while"]
const BLOCK_GROUP := ["语句节点（括号＋语块：如果 if / 循环 for / 当…时 while）", ["if", "for", "while"]]
## 【m206·新二 L1453】通用流程：语句/参数/调试节点，在各对象相应的位置都能用——各范围末尾都列
const GENERIC_OPS := ["warning"]
const GENERIC_GROUP := ["通用流程（各处可用的调试节点：warning＝#warning）", ["warning"]]

static func _groups_of_scope(scope: String) -> Array:
	match scope:
		"chara":
			return _GROUPS_CHARA
		"spell":
			var out: Array = []
			var front: Array = []
			var rest: Array = []
			for g in _GROUPS_CHARA:
				for op in g[1]:
					if str(op) in _SPELL_FIRST:
						front.append(op)
					else:
						rest.append(op)
			out.append(["符卡的操作", front])
			out.append(["角色操作（符卡共用角色数据）", rest])
			return out
		"chapter":
			return _GROUPS_CHAPTER
		"field":
			var f_all: Array = []
			for g2 in _GROUPS_CHARA:
				f_all.append_array(g2[1])
			return [["章节操作（场地可用·关卡操作暂不放行）", _GROUPS_CHAPTER[0][1]], ["角色操作（对规则范围内的处理对象生效）", f_all]]
		"level":
			return _GROUPS_LEVEL
	return []

## 该范围的操作分组：[[组标题, [操作名…]], …] + 末尾代码块分组。
## 范围=该方面的操作（作者：下拉选取范围→菜单只列相关方面的节点）；低等级操作在
## 任何脚本中都可用（脚本的触发者不能僭越实体）——切范围即可添加。
##   符卡与角色同级（"符卡本身共用角色数据，做角色操作的一些流程"·新二 L1347）
##   → 同列角色级操作，符卡的操作排前；场地=章节+角色操作（批复 4：暂不放行关卡操作）。
static func groups(scope: String) -> Array:
	var base: Array = _groups_of_scope(scope).duplicate() ## 浅拷贝——const 表不追加
	base.append(GENERIC_GROUP.duplicate())
	base.append(BLOCK_GROUP.duplicate())
	return base

## 该范围的操作名（不含代码块）——等级表对账等用
static func op_names(scope: String) -> Array:
	var out: Array = []
	for g in _groups_of_scope(scope):
		out.append_array(g[1])
	return out

## 操作所属的"方面"（范围下拉默认值用：选中节点→它属于哪个范围）
static func scope_of_op(op: String) -> String:
	match OpLevels.level_of(op):
		PresetTriggers.LV_CHAPTER:
			return "chapter"
		PresetTriggers.LV_FIELD:
			return "field"
		PresetTriggers.LV_LEVEL:
			return "level"
		_:
			return "spell" if (_GROUPS_CHARA[0][1] as Array).has(op.strip_edges().to_lower()) else "chara"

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
