class_name ChapterData
## =============================================================
## 【章节数据（0.2.0·内核 0.1.0 第一批——scheme 弹幕编辑器新二"关卡设置/
## 总剪辑/章节"节，作者 20261122 版）】
## 章节(chapter)=每个关卡的组成单元（绀珠传式计分/回档/音乐重复参与单元）；
## 总剪辑=整个关卡的时间轴，可分多个章节；弹幕片段(clip)=角色的弹幕组成单元。
##
## 本批=**稳态地基**（作者："在确切的短期目标内把稳重且基础的做好"）：
##   章节主表（CSV：顺序/转场/循环/跳转/音乐方案/入场片段序列/触发器文本）
##   ——角色出场条目/运动关键帧/动画剪辑/背景画面=数据字段占位（后续批消费）。
## 转场：continue（直接拼接无公共触发器）/ next（触发公共剪辑触发器）。
## 循环：flow 流动（时间到运行下一个）/ trigged 触发（外部唤起跳剩余）/
##       slug 迟滞（事件帧停但不出局）/ loop 循环（从头再来——后须触发转场）。
## 章节：goto 跳转 / skip 跳过 / select 抉择 / fix 并列混合（定位器=章节名，
##       起始=the_start，结束=the_fin）。
## 触发器（globe_/l_ 前缀）：starter/finner/ticker/threshold/feedback+
##       反馈事件（bullseye/hit/privatehit/spell/playerspell/leftless/miss/
##       danmaku/shoot/midboss/dochuhit/clear——注册才启用）。
## =============================================================

const NAMES_ORDER_FIELD := "order"

## 【m176 B1 时基契约（作者统一口径 20261209·已入用户记忆 43 条）】
## 内部时基=帧（60fps）；tick=事件帧=0.1 秒=TICK_FRAMES 帧——唯此一处常量，
## 任何换算点禁止魔法数 6/10 散落。章节级单元格时间值（entrance@/chara_clips@/
## background@/len）=帧（作者口径"默认帧率"）；片段内部事件 tick=0.1s（×本常量换算）。
const TICK_FRAMES := 6

static var _chapters: Array = []      ## 注册序（主表行：字符串字典）
static var _by_id: Dictionary = {}

static func clear() -> void:
	_chapters.clear()
	_by_id.clear()

## 注册/覆盖一条章节（id 相同=覆盖）
static func register(row: Dictionary) -> String:
	var id := String(row.get("id", "")).strip_edges()
	if id == "":
		id = "chapter_%d" % (_chapters.size() + 1)
	if _by_id.has(id):
		for i in _chapters.size():
			if String(_chapters[i].get("id", "")) == id:
				_chapters[i] = row
				_by_id[id] = row
				return id
	_chapters.append(row)
	_by_id[id] = row
	return id

static func get_chapter(id: String) -> Dictionary:
	return _by_id.get(id, {})

static func all() -> Array:
	return _chapters

static func count() -> int:
	return _chapters.size()

## 行 order 数值（缺省=0）
static func order_of(row: Dictionary) -> int:
	var os := str(row.get("order", ""))
	return int(float(os)) if os != "" else 0

## 按 order 字段排序的章节序列（总剪辑流转顺序；order 缺省=注册序；
## 同 order 并列块=注册序稳定邻接——m118 块扫描依赖，注册序作次键）
static func ordered() -> Array:
	return order_rows(_chapters)

## 【m179 B5 二期 E-01/K-12】order_rows=章序排序纯函数（order 升序·注册序次键）
## ——游戏 ordered() 与编辑器加载（_ch_rows_ordered_load）共用同一语义：
## 编辑器/预览/实机三面章序一致（审计 D1/E-01 根治）。
static func order_rows(rows: Array) -> Array:
	var out: Array = []
	for i in rows.size():
		var r: Dictionary = (rows[i] as Dictionary).duplicate()
		r["_reg_idx"] = i
		out.append(r)
	out.sort_custom(func(a, b):
		var oa := order_of(a)
		var ob := order_of(b)
		if oa != ob:
			return oa < ob
		return int(a.get("_reg_idx", 0)) < int(b.get("_reg_idx", 0)))
	for i in out.size():
		(out[i] as Dictionary).erase("_reg_idx")
	return out

## =============================================================
## CSV 存取（chapters.csv——编辑器章节页/宿主装载共用）
## 列：id,name,order,transition,loop,goto,skip,select,fix,
##     music_plan,music_track,music_start,
##     entrance_clips,local_triggers,globe_triggers,enemypcs,boss_data
## entrance_clips=分号片段名序列（入场编排——消费方按序 playclips）
## local/globe_triggers=分号分隔"类型:脚本文本"条目（**旧格式**——流程 F1 起编辑器只读，
##   迁移为脚本；非空仍被执行=老工程兼容）
## scripts=分号分隔脚本名（【流程 F1·20261214】本章节挂载的脚本——ChapterFlow.start_rows 读）
## =============================================================
const CSV_PATH_DEFAULT := "res://addons/thx_gamekit/data/chapters.csv"
const COLUMNS := ["id", "name", "order", "transition", "loop", "goto", "skip", "select", "fix",
	"music_plan", "music_track", "music_start", "entrance_clips", "chars", "chara_clips", "char_anims", "local_triggers",
	"globe_triggers", "enemypcs", "boss_data", "background", "moves", "midboss", "scripts"]

## 【m170 轨道树数据面（作者策划案"角色剪辑"定稿）】chara_clips=角色搭载片段列
## 格式：`角色名:片段名@tick[:长度];…`（同角色同 tick=列表序并发——实现案二.2
## 草案；轨道树展开显示为该角色片段子轨，可拖 tick 写回；长度=m171 一期"角色
## 片段可拖动长度"——缺省 -1=按片段自身 tick 数，>0=宿主按此截断停后续发射）
static func parse_chara_clips(cell: String) -> Array:
	var out: Array = []
	for seg in cell.split(";", false):
		var t := seg.strip_edges()
		if t == "":
			continue
		var ci := t.find(":")
		if ci < 0:
			continue
		var cn := t.substr(0, ci).strip_edges()
		var rest := t.substr(ci + 1).strip_edges()
		var ai := rest.find("@")
		var cl := rest.substr(0, ai).strip_edges() if ai >= 0 else rest
		var tail := rest.substr(ai + 1).strip_edges() if ai >= 0 else ""
		var tk := 0
		var ln := -1
		if tail != "":
			var tp := tail.split(":")
			tk = tp[0].strip_edges().to_int()
			if tp.size() >= 2 and tp[1].strip_edges().is_valid_int():
				ln = maxi(tp[1].strip_edges().to_int(), 1)
		if cn != "" and cl != "":
			out.append({"chara": cn, "clip": cl, "tick": maxi(tk, 0), "len": ln})
	return out

## 【m171 背景换装点】background 单元="名[@tick];…"——单目无 @=章首整章
## （原语义不变）；多目/带 @=章内到点换装（kernel bg_tick 上升沿发
## background_changed）
static func parse_bg_cell(cell: String) -> Array:
	var out: Array = []
	for seg in cell.split(";", false):
		var t := seg.strip_edges()
		if t == "":
			continue
		var ai := t.find("@")
		if ai >= 0:
			out.append({"name": t.substr(0, ai).strip_edges(), "tick": maxi(t.substr(ai + 1).strip_edges().to_int(), 0)})
		else:
			out.append({"name": t, "tick": 0})
	return out

static func load_csv(path: String = CSV_PATH_DEFAULT) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var header: PackedStringArray = []
	var n := 0
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() == 0:
			continue
		var first := row[0].strip_edges()
		if first.is_empty() or first.begins_with("#"):
			continue
		if header.is_empty():
			header = row
			continue
		var d := {}
		for i in header.size():
			d[header[i]] = row[i] if i < row.size() else ""
		register(d)
		n += 1
	f.close()
	return n

## 【流程 F1】存盘列集=代码列 ∪ 盘上表头里的其它列（原序保留——此前按代码列重写会把
## 盘上多出的列（如 music_dur）静默丢掉）∪ 行里出现的其它字段（"_"开头=运行态不存）。
static func save_columns(path: String = CSV_PATH_DEFAULT, rows: Array = []) -> PackedStringArray:
	var header := PackedStringArray()
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			header = f.get_csv_line()
			f.close()
	return save_columns_from(header, rows)

## 表头（可空）→ 存盘列集
static func save_columns_from(header: PackedStringArray, rows: Array = []) -> PackedStringArray:
	var cols := PackedStringArray()
	for c in COLUMNS:
		cols.append(c)
	for h in header:
		var hs := str(h).strip_edges()
		if hs != "" and not cols.has(hs):
			cols.append(hs)
	var extras := PackedStringArray()
	for r0 in rows:
		var r: Dictionary = r0
		for k in r:
			var ks := str(k)
			if ks.begins_with("_") or cols.has(ks) or extras.has(ks):
				continue
			extras.append(ks)
	extras.sort()
	cols.append_array(extras)
	return cols

## 一行 → CSV 文本（含逗号/引号的字段加引号）
static func _csv_line(row: Dictionary, cols: PackedStringArray) -> String:
	var line: Array = []
	for col in cols:
		var cs := str(row.get(col, ""))
		line.append(('"%s"' % cs.replace('"', '""')) if (cs.contains(",") or cs.contains('"')) else cs)
	return ",".join(line)

static func save_csv(path: String = CSV_PATH_DEFAULT) -> String:
	var cols := save_columns(path, _chapters) ## 先读盘上表头（必须在以写模式打开之前）
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "写盘失败：%d" % FileAccess.get_open_error()
	f.store_line(",".join(cols))
	for r in _chapters:
		f.store_line(_csv_line(r, cols))
	f.close()
	return ""

static func csv_rows(path: String = CSV_PATH_DEFAULT) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	var out: Array = []
	if f == null:
		return out
	var header: PackedStringArray = []
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() == 0:
			continue
		var first := row[0].strip_edges()
		if first.is_empty() or first.begins_with("#"):
			continue
		if header.is_empty():
			header = row
			continue
		var d := {}
		for i in header.size():
			d[header[i]] = row[i] if i < row.size() else ""
		out.append(d)
	f.close()
	return out

static func save_csv_rows(rows: Array, path: String = CSV_PATH_DEFAULT) -> String:
	var cols := save_columns(path, rows) ## 【流程 F1】保盘上其它列（如 music_dur）——先读表头再开写
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_line(",".join(cols))
	for rd in rows:
		f.store_line(_csv_line(rd, cols))
	f.close()
	return ""

## =============================================================
## 【触发器/角色条目解析（m117——宿主章节运行时消费）】
## 触发器单元格="类型:文本"分号多条：
##   starter/finner/ticker/feedback:事件=脚本 / threshold:条件=脚本
##   （threshold/feedback 两段式=scheme"上段触发条件/下段执行代码"）
## 角色条目单元格="名:进tick:出tick:x,y:运动"分号多条（运动=占位字段）
## =============================================================
static func parse_triggers(cell: String) -> Array:
	var out: Array = []
	for seg in cell.split(";", false):
		var t := seg.strip_edges()
		if t == "":
			continue
		var ci := t.find(":")
		if ci < 0:
			out.append({"type": "ticker", "text": t}) ## 无类型=逐帧文本兜底
			continue
		var ty := t.substr(0, ci).strip_edges().to_lower()
		var rest := t.substr(ci + 1).strip_edges()
		if ty == "threshold" or ty == "feedback":
			## 两段式：条件=脚本（feedback=事件=脚本）。分隔符=第一个"裸 ="——
			## 前邻 <,>,=,! 或后邻 = 的等号属于比较运算（m118 破案：
			## "chaptertime>>=2=toast" 中 >>= 的等号曾被误作分隔符，
			## 阈值条件被截断致永不触发——m117 E2 恒假探针假绿掩盖）
			var si := _bare_eq(rest)
			if si < 0:
				out.append({"type": ty, "cond": rest, "script": ""})
			else:
				out.append({"type": ty, "cond": rest.substr(0, si).strip_edges(),
					"script": rest.substr(si + 1).strip_edges()})
		else:
			out.append({"type": ty, "script": rest})
	return out

static func _bare_eq(text: String) -> int:
	for i in text.length():
		if text[i] != "=":
			continue
		if i > 0 and text[i - 1] in ["<", ">", "=", "!"]:
			continue
		if i + 1 < text.length() and text[i + 1] == "=":
			continue
		return i
	return -1

## 【m174 作者令·实例化】`名#2`=同名实例标（章内序——首现不带标，第二个 A=#2）。
## 搭载片段/运动按实例标归属（删实例=其片段随删——不再"易手"给另一同名）。
## base=实体名（宿主匹配），tag=带标全名（状态键/轨道行/归属键）。
static func split_chara_tag(raw: String) -> Dictionary:
	var t := raw.strip_edges()
	var ci := t.find("#")
	if ci < 0:
		return {"base": t, "tag": t}
	return {"base": t.substr(0, ci).strip_edges(), "tag": t}

static func parse_char_entries(cell: String) -> Array:
	var out: Array = []
	for seg in cell.split(";", false):
		var t := seg.strip_edges()
		if t == "":
			continue
		var parts := t.split(":")
		if parts.size() < 3:
			continue
		var tg := split_chara_tag(parts[0])
		var pos := Vector2(200, 200)
		if parts.size() >= 4:
			var xy := parts[3].split(",")
			if xy.size() == 2:
				pos = Vector2(float(xy[0]), float(xy[1]))
		out.append({"name": tg["tag"], "base": tg["base"], "enter": int(parts[1]) if parts.size() > 1 else 0,
			"exit": int(parts[2]) if parts.size() > 2 else -1, "pos": pos,
			"move": parts[4].strip_edges() if parts.size() > 4 else "stay",
			## 【m181 B6 D-05】第 6/7 可选位：timeout=超时强制离场（帧·空/-1=无——
			## exit=-1 也可超时）；looping=搭载片段循环重发（1=循环——"Boss 循环到被打败"）
			## 【m182 作者令】第 8 可选位：hp_mul=该实例 HP 倍乘（空=1——初始 HP×倍乘）
			"timeout": (int(parts[5]) if parts[5].strip_edges() != "" else -1) if parts.size() > 5 else -1,
			"looping": (1 if parts[6].strip_edges() == "1" else 0) if parts.size() > 6 else 0,
			"hp_mul": (parts[7].to_float() if parts[7].strip_edges().is_valid_float() else 1.0) if parts.size() > 7 else 1.0})
	return out

## 【m181 B6 D-04 数据面一期】char_anims=角色动画剪辑列（策划案"动画剪辑"定稿——
## 资源=精灵图集·允许一章多图集）。格式 `角色名:类型@tick:参数;…` 四类型：
##   play@tick:图集,起始帧,帧率[:长度帧]（动画片段——播至结束或下一动画/结束符）
##   loop@tick:图集,起始帧,帧率（动画循环——播至被击败或下一动画/结束符）
##   lock@tick:帧号（锁定=定格上一动画第几帧；同图集衔接=继承帧序号——策划案）
##   rate@tick:帧率（时间切换=新帧率续播上一动画；同图集衔接=继承帧序号）
## 消费=char_anim 信号（内核上升沿发·宿主/预览贴图面后续批接线）
static func parse_char_anims(cell: String) -> Array:
	var out: Array = []
	for seg in cell.split(";", false):
		var t := seg.strip_edges()
		if t == "":
			continue
		var c1 := t.find(":")
		if c1 <= 0:
			continue
		var nm := t.substr(0, c1).strip_edges()
		var rest := t.substr(c1 + 1)
		var at := rest.find("@")
		var c2 := rest.find(":")
		if at < 0 or c2 < at:
			continue
		var ty := rest.substr(0, at).strip_edges()
		var tk := maxi(int(rest.substr(at + 1, c2 - at - 1).strip_edges()), 0)
		var arg := rest.substr(c2 + 1).strip_edges()
		var d := {"chara": nm, "type": ty, "tick": tk, "arg": arg}
		match ty:
			"play":
				var ps := arg.split(",")
				if ps.size() >= 3:
					d["sheet"] = ps[0].strip_edges()
					d["frame0"] = int(ps[1]) if ps[1].is_valid_int() else 0
					d["fps"] = ps[2].to_float() if ps[2].is_valid_float() else 8.0
					d["len"] = (int(ps[3]) if ps[3].is_valid_int() else -1) if ps.size() > 3 else -1
			"loop":
				var ps2 := arg.split(",")
				if ps2.size() >= 3:
					d["sheet"] = ps2[0].strip_edges()
					d["frame0"] = int(ps2[1]) if ps2[1].is_valid_int() else 0
					d["fps"] = ps2[2].to_float() if ps2[2].is_valid_float() else 8.0
			"lock":
				d["frame_lock"] = int(arg) if arg.is_valid_int() else -1
			"rate":
				d["fps"] = arg.to_float() if arg.is_valid_float() else -1.0
		out.append(d)
	return out

## 【m174 作者令】入场片段单元=`名@tick[:长度];…`——长度=裁剪（事件帧锚定·
## ≤终止符自然长；>0=不完整播放——内核 flow_until/入场调度/预览按此截断）
static func parse_entrance(cell: String) -> Array:
	var out: Array = []
	for seg in cell.split(";", false):
		var t := seg.strip_edges()
		if t == "":
			continue
		var at := t.find("@")
		var nm := t.substr(0, at).strip_edges() if at >= 0 else t
		var tk := 0
		var ln := -1
		if at >= 0:
			var tail := t.substr(at + 1).strip_edges()
			var tp := tail.split(":")
			tk = tp[0].strip_edges().to_int()
			if tp.size() >= 2 and tp[1].strip_edges().is_valid_int():
				ln = maxi(tp[1].strip_edges().to_int(), 1)
		if nm != "":
			out.append({"name": nm, "tick": maxi(tk, 0), "len": ln})
	return out

## =============================================================
## 【m118 跳转/并列/运动解析助手】
## goto 单元="目标[|条件]"（目标=章节id 或 the_fin；条件=阈值表达式——
##   scheme"跳转(goto)：跳过/跳转章节或直接跳转至结束"）
## skip 单元=分号多条"章节id[|条件]"（scheme"跳过(skip)：在本关卡的
##   后续章节中跳过其中某个章节"）
## moves 单元=分号多条"名@tick:x,y[|cx,cy]"（运动关键帧——tick=章节局部
##   帧；cx,cy=进入该关键帧一段的贝塞尔弯曲点，缺省=直线；scheme
##   "运动关键帧：目标点、贝塞尔曲线弯曲点"；速度/停滞修饰=后续批）
## =============================================================
static func parse_goto_cell(cell: String) -> Dictionary:
	var t := cell.strip_edges()
	if t == "":
		return {}
	var pi := t.find("|")
	if pi < 0:
		return {"target": t, "cond": ""}
	return {"target": t.substr(0, pi).strip_edges(), "cond": t.substr(pi + 1).strip_edges()}

static func parse_skip_cell(cell: String) -> Array:
	var out: Array = []
	for seg in cell.split(";", false):
		var t := seg.strip_edges()
		if t == "":
			continue
		var pi := t.find("|")
		if pi < 0:
			out.append({"id": t, "cond": ""})
		else:
			out.append({"id": t.substr(0, pi).strip_edges(), "cond": t.substr(pi + 1).strip_edges()})
	return out

static func parse_moves(cell: String) -> Array:
	var out: Array = []
	for seg in cell.split(";", false):
		var t := seg.strip_edges()
		if t == "":
			continue
		var ai := t.find("@")
		var ci := t.find(":")
		if ai < 0 or ci < 0 or ci < ai:
			continue
		var nm := t.substr(0, ai).strip_edges()
		var tick := int(t.substr(ai + 1, ci - ai - 1).strip_edges())
		var rest := t.substr(ci + 1).strip_edges()
		var pos := Vector2.ZERO
		var ctrl := Vector2.ZERO
		var has_ctrl := false
		var bi := rest.find("|")
		var pos_part := rest.substr(0, bi) if bi >= 0 else rest
		var pp := pos_part.strip_edges()
		if pp.begins_with("phy(") and pp.ends_with(")"):
			## 函数形态（2c 作者 20261123 确认：同物理类弹幕术语）——
			## phy(x速度式,y速度式[,速度乘数式])，t=运动段内帧数，逐帧积分位移
			## 【m190】note=竖线后引用注解（m=运动名——引用面板反查）
			var pnote := rest.substr(bi + 1).strip_edges() if bi >= 0 else ""
			out.append({"name": nm, "tick": tick, "phy": pp.substr(4, pp.length() - 5),
				"pos": Vector2.ZERO, "ctrl": Vector2.ZERO, "has_ctrl": false, "note": pnote})
			continue
		var xy := pos_part.split(",")
		if xy.size() == 2:
			pos = Vector2(float(xy[0]), float(xy[1]))
		if bi >= 0:
			var cxy := rest.substr(bi + 1).strip_edges().split(",")
			if cxy.size() == 2:
				ctrl = Vector2(float(cxy[0]), float(cxy[1]))
				has_ctrl = true
		## 【m190 专项】note=竖线后非"cx,cy"段（引用注解如 m=运动名——内核忽略·
		## 编辑器引用面板反查用；phy 形态的竖线段同存 note）
		var note := ""
		if bi >= 0:
			var tail := rest.substr(bi + 1).strip_edges()
			var tx := tail.split(",")
			if not (tx.size() == 2 and tx[0].strip_edges().is_valid_float() and tx[1].strip_edges().is_valid_float()):
				note = tail
		var d := {"name": nm, "tick": tick, "pos": pos, "ctrl": ctrl, "has_ctrl": has_ctrl, "note": note}
		if has_ctrl:
			d["ctrl"] = ctrl
		out.append(d)
	return out
