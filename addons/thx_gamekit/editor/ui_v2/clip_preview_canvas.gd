extends Control
## =============================================================
## clip_preview_canvas —— v2 剪辑工作区·章节演练画面（m149 #4/#5）
## 场地 400×400 框+网格（与场地画布同坐标语义）；片段条=entrance_clips
## "名@tick"解析（长度=clip_lengths，缺省 100tick）；播放头红竖线随底坞
## 时间轴联动；激活片段高亮+名称大字=播放时可见"在动"。
## 纯显示层（无交互——拖拽/步进在底坞时间轴）。无 class_name（自定位挂接）。
## =============================================================
const C_CANVAS := Color("141419")
const C_BORDER := Color("33333d")
const C_TEXT_DIM := Color("9a9aa5")
const C_TEXT := Color("e8e8e8")
const C_ACCENT := Color("b50321")
const C_CLIP := Color("3bc5ff")

var rows: Array = [] ## 章节编辑副本（同源 _ch_rows）
var lengths: Dictionary = {} ## 片段名 → tick 长度
var playhead := 0

func set_state(r: Array, ph: int, lens: Dictionary) -> void:
	rows = r
	playhead = ph
	lengths = lens
	queue_redraw()

## 全部片段条（跨章节摊平）：[{name, tick, len, ch}]
func _clips() -> Array:
	var out: Array = []
	for ch in rows:
		for seg in str(ch.get("entrance_clips", "")).split(";", false):
			var at := seg.find("@")
			var nm := seg.substr(0, at) if at >= 0 else seg
			var tk := seg.substr(at + 1).to_int() if at >= 0 else 0
			var ln: int = int(lengths.get(nm, 100))
			out.append({"name": nm, "tick": tk, "len": ln, "ch": str(ch.get("id", ""))})
	return out

func _active() -> Dictionary:
	for c in _clips():
		if playhead >= int(c["tick"]) and playhead < int(c["tick"]) + int(c["len"]):
			return c
	return {}

func _ready() -> void:
	custom_minimum_size = Vector2(420, 380)
	clip_contents = true

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_CANVAS)
	var s := minf(size.x, size.y) - 20.0
	var px := s / 400.0
	var org := Vector2(10, size.y - 10 - s)
	## 场地框+网格（对齐战场坐标）
	draw_rect(Rect2(org, Vector2(400, 400) * px), C_BORDER, false, 1.0)
	var g := 0.0
	while g <= 400.0:
		draw_line(org + Vector2(g * px, 0), org + Vector2(g * px, 400 * px), Color(1, 1, 1, 0.04), 1.0)
		draw_line(org + Vector2(0, g * px), org + Vector2(400 * px, g * px), Color(1, 1, 1, 0.04), 1.0)
		g += 50.0
	## 片段条（场地下沿横带=时间向）
	var clips := _clips()
	var band_y := org.y + 400.0 * px + 4.0
	if band_y + 26.0 > size.y:
		band_y = size.y - 26.0
	var max_tick := 10
	for c in clips:
		max_tick = maxi(max_tick, int(c["tick"]) + int(c["len"]))
	var bw := size.x - 20.0
	for c in clips:
		var x0 := 10.0 + bw * float(int(c["tick"])) / float(max_tick)
		var x1 := 10.0 + bw * float(int(c["tick"]) + int(c["len"])) / float(max_tick)
		var act: bool = playhead >= int(c["tick"]) and playhead < int(c["tick"]) + int(c["len"])
		var rect := Rect2(Vector2(x0, band_y), Vector2(maxf(x1 - x0, 3.0), 16.0))
		draw_rect(rect, Color(C_CLIP.r, C_CLIP.g, C_CLIP.b, 0.65 if act else 0.25))
		if act:
			draw_rect(rect, C_CLIP, false, 1.5)
		draw_string(ThemeDB.fallback_font, rect.position + Vector2(3, 12), str(c["name"]),
			HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 4, 10, C_TEXT if act else C_TEXT_DIM)
	## 播放头（横带竖线+当前 tick）
	var hx := 10.0 + bw * float(playhead) / float(max_tick)
	draw_line(Vector2(hx, band_y - 2), Vector2(hx, band_y + 18), C_ACCENT, 1.5)
	## 激活信息大字（章节/片段/tick）
	var act: Dictionary = _active()
	var chname := ""
	for ch in rows:
		if str(ch.get("id", "")) == str(act.get("ch", "")):
			chname = "%s（%s）" % [str(ch.get("name", "")), str(ch.get("id", ""))]
	var head := "tick %d　%s" % [playhead, ("▶ %s｜%s" % [str(act.get("name", "")), chname]) if not act.is_empty() else "（间隔——无激活片段）"]
	draw_string(ThemeDB.fallback_font, Vector2(10, 18), head, HORIZONTAL_ALIGNMENT_LEFT, size.x - 16, 13,
		C_TEXT if not act.is_empty() else C_TEXT_DIM)
	if clips.is_empty():
		draw_string(ThemeDB.fallback_font, Vector2(10, size.y / 2.0),
			"章节链暂无片段——底坞时间轴「＋新建章节」/素材库双击片段后在此演练", HORIZONTAL_ALIGNMENT_LEFT, size.x - 16, 11, C_TEXT_DIM)
