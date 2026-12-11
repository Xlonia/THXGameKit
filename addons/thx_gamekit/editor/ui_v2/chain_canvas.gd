extends Control
## =============================================================
## chain_canvas —— v2 关卡工作区·顺序块链画布（m153 #9/#10，Penpot 板04 权威落地）
## 关卡级=章间连接可视化：章块（序号+名+id）横排+箭头（next=青实箭/continue=灰）
## +连接标注（goto/skip=块间曲线上表达式标签/select=并列块/fix=混合标记）
## +loop 徽标（flow/trigged/slug/loop）+选中章强调。
## 底部=行为检测摘要条（globe_/l_ 触发器计数+反馈事件集——展示层）。
## 交互：点击章块=chapter_picked（右坞章节属性联动）。自适应缩放。
## 数据=章节编辑副本 _ch_rows 同源。无 class_name（自定位挂接）。
## =============================================================
const C_CANVAS := Color("141419")
const C_BORDER := Color("33333d")
const C_TEXT_DIM := Color("9a9aa5")
const C_TEXT := Color("e8e8e8")
const C_ACCENT := Color("b50321")
const C_NEXT := Color("3bc5ff")
const C_GOTO := Color("eeb30b")

const BLOCK_W := 168.0
const BLOCK_H := 92.0
const GAP := 54.0

signal chapter_picked(ri: int)
signal chapter_edit_req(ri: int) ## 【m194 作者流程定稿】左键双击章块=进入该章节的章节剪辑
signal chapter_preview_req(ri: int) ## 【m194】右键双击章块=直接预览该章（不进入剪辑）

var rows: Array = [] ## 章节编辑副本（同源 _ch_rows）
var sel_idx := -1
var _px := 1.0
var _origin := Vector2.ZERO
var _last_dbl_ms := 0 ## 【m194】双击节拍（Godot double_click 对左右键分别发——右双此处手工节拍）

func set_rows(r: Array) -> void:
	rows = r
	if sel_idx >= rows.size():
		sel_idx = -1
	queue_redraw()

func select(idx: int) -> void:
	sel_idx = idx
	queue_redraw()

func _ready() -> void:
	custom_minimum_size = Vector2(380, 240)
	clip_contents = true

func _relayout() -> void:
	var total_w := maxf(rows.size() * (BLOCK_W + GAP) + GAP, 200.0)
	var avail := size.x - 16.0
	_px = minf(avail / total_w, 1.0)
	_origin = Vector2(8.0, 14.0)

func _blk_rect(i: int) -> Rect2:
	var pos := _origin + Vector2(GAP + i * (BLOCK_W + GAP), 10.0) * _px
	return Rect2(pos, Vector2(BLOCK_W, BLOCK_H) * _px)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_CANVAS)
	_relayout()
	var f := ThemeDB.fallback_font
	## 章块+箭头+标注
	for i in rows.size():
		var r: Dictionary = rows[i]
		var rect := _blk_rect(i)
		var sel: bool = i == sel_idx
		var base := C_NEXT if str(r.get("transition", "next")) == "next" else Color("555560")
		draw_rect(rect, Color(base.r, base.g, base.b, 0.16 if not sel else 0.3))
		draw_rect(rect, C_ACCENT if sel else C_BORDER, false, 1.6 if sel else 1.0)
		draw_string(f, rect.position + Vector2(8, 18) * _px, "章%02d %s" % [i + 1, str(r.get("name", ""))],
			HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 12, 12 * _px, C_TEXT if not sel else C_ACCENT.lightened(0.4))
		draw_string(f, rect.position + Vector2(8, 36) * _px, str(r.get("id", "")),
			HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 12, 10 * _px, C_TEXT_DIM)
		## 徽标行：transition/loop
		var badges := ""
		var tr := str(r.get("transition", "next"))
		badges += ("▸next" if tr == "next" else "▷cont")
		var lp := str(r.get("loop", ""))
		if lp != "":
			badges += " ↻" + lp
		draw_string(f, rect.position + Vector2(8, rect.size.y - 10), badges,
			HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 12, 10 * _px, C_NEXT if tr == "next" else C_TEXT_DIM)
		## 连接箭头（到下一块）
		if i + 1 < rows.size():
			var nxt := _blk_rect(i + 1)
			var a := Vector2(rect.end.x, rect.position.y + rect.size.y / 2.0)
			var b := Vector2(nxt.position.x, nxt.position.y + nxt.size.y / 2.0)
			draw_line(a, b, base, 1.4)
			draw_colored_polygon(PackedVector2Array([b, b + Vector2(-8, -4), b + Vector2(-8, 4)]), base)
			## goto/skip 曲线上标注（跳转=黄/跳过=红——条件表达式保留文本）
			for kind in [["goto", C_GOTO], ["skip", C_ACCENT]]:
				var ex := str(r.get(kind[0], ""))
				if ex != "":
					var mid := (a + b) / 2.0
					draw_string(f, mid + Vector2(2, -6), "%s: %s" % [kind[0], ex],
						HORIZONTAL_ALIGNMENT_LEFT, 220.0, 9 * _px, kind[1])
		## select/fix 标注（块下方）
		var sl := str(r.get("select", ""))
		var fx := str(r.get("fix", ""))
		if sl != "" or fx != "":
			draw_string(f, rect.position + Vector2(0, rect.size.y + 12),
				("⇊select:%s " % sl if sl != "" else "") + ("⧉fix:%s" % fx if fx != "" else ""),
				HORIZONTAL_ALIGNMENT_LEFT, 260.0, 9 * _px, Color("c887ff"))
	## 行为检测摘要条（底部展示层）
	var yb := size.y - 22.0
	draw_line(Vector2(6, yb - 16), Vector2(size.x - 6, yb - 16), C_BORDER, 1.0)
	var ng := 0
	var nl := 0
	var evs := {}
	for r2 in rows:
		for seg in str(r2.get("globe_triggers", "")).split(";", false):
			ng += 1
		for seg in str(r2.get("local_triggers", "")).split(";", false):
			nl += 1
			for e in ["bullseye", "hit", "privatehit", "spell", "playerspell", "leftless", "miss", "danmaku", "shoot", "dochuhit", "clear"]:
				if seg.contains(e):
					evs[e] = true
	draw_string(f, Vector2(8, yb), "行为检测：全局触发器 %d｜章节触发器 %d｜反馈事件 %s" % [ng, nl,
		", ".join(PackedStringArray(evs.keys())) if not evs.is_empty() else "—"],
		HORIZONTAL_ALIGNMENT_LEFT, size.x - 14, 10, C_TEXT_DIM)
	if rows.is_empty():
		draw_string(f, Vector2(10, size.y / 2.0), "关卡链为空——左坞「＋新建章节」或素材库拖入",
			HORIZONTAL_ALIGNMENT_LEFT, size.x - 16, 11, C_TEXT_DIM)

func _hit(p: Vector2) -> int:
	for i in rows.size():
		if _blk_rect(i).has_point(p):
			return i
	return -1

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			var hi := _hit(mb.position)
			select(hi)
			if hi >= 0:
				chapter_picked.emit(hi)
				## 【m194 作者流程定稿】左键双击章块=进入该章节的章节剪辑
				if mb.double_click:
					chapter_edit_req.emit(hi)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		var mb2 := event as InputEventMouseButton
		if mb2.pressed:
			var hi2 := _hit(mb2.position)
			if hi2 >= 0:
				## 【m194】右键双击=直接预览该章（不进入剪辑）——手工双击节拍（0.45s 内两次）
				var now := Time.get_ticks_msec()
				if now - _last_dbl_ms < 450:
					_last_dbl_ms = 0
					select(hi2)
					chapter_preview_req.emit(hi2)
				else:
					_last_dbl_ms = now
