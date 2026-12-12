extends Control
## =============================================================
## timeline_canvas —— v2 剪辑工作区·总剪辑时间轴（m136→m171 轨道树一期）
## 【m171 作者实现案批复落地】固定五泳道→**动态轨道树**：
##   ├ 角色轨（chars 出场条目块+moves 关键帧菱形——双击行折叠/展开 ▸/▾；
##   │        拖块=出场/离场整体平移）
##   │  └ 片段子轨（chara_clips 角色搭载实例——仅展开出现；拖块=tick·
##   │           右缘拖=长度[:len 截断播放]）
##   ├ 附加轨（entrance_clips 无主片段装箱堆叠不重叠——自动出现/
##   │        无任何片段自动消失；块交互=原片段块全量：拖/Ctrl 复制/点选删除）
##   ├ 触发器轨（楔形旗——拖动=改写条目首个两位数字·时间轴位置）
##   ├ 音乐轨（金条·右缘拖柄=播放时长——m152 已有）
##   └ 背景轨（名@tick 换装块——拖动=tick；单目无 @=整章原样非拖）
## 左侧 96px=轨道树标签列（点击标签行亦可折叠展开）；折叠态=纯编辑器
## 视图态（不入 CSV）。素材片段拖到角色轨行=搭载（chara_clips）；
## 拖到附加轨/空白=无主入场片段（entrance_clips）。
## 数据=章节编辑副本 rows（danmaku_editor._ch_rows 同源）；解析为可视化
## 近似（精确编辑在章节页——本画布=编排总览+选中联动）。
## 无 class_name（编辑器 load 自定位挂接）。
## =============================================================
const C_CANVAS := Color("141419")
const C_BORDER := Color("33333d")
const C_TEXT_DIM := Color("9a9aa5")
const C_ACCENT := Color("b50321")      ## 播放头红
const C_TRIG := Color("c887ff")        ## 触发器紫（楔形旗）
const C_ACCENT2 := Color("eeb30b")     ## 音乐金/关键帧菱形
## 片段语义色（解答案§1）：角色=青底/弹幕=红底/音乐=金底/背景=青蓝底
const C_CHAR_BG := Color("1e2c3d")
const C_DM_BG := Color("3d1420")
const C_MUS_BG := Color("33291a")
const C_BG_BG := Color("1e2c3d")
const C_CCLIP_TXT := Color("e8b0b8")
const LABEL_W := 96.0  ## 轨道树标签列宽（m171——角色名/▸▾ 折叠标在此列）
const ROWS_TOP := 36.0 ## 章名带之下轨道树起点

signal chapter_picked(idx: int)
signal playhead_moved(frame: int)
signal clip_moved(chapter_idx: int, clip_name: String, old_tick: int, new_tick: int) ## 【m146 片段拖动=刚需：锚定起止时间】
signal clip_selected(chapter_idx: int, clip_name: String, tick: int) ## 【m147 点选】
signal clip_copied(chapter_idx: int, clip_name: String, tick: int) ## 【m147 Ctrl 拖=复制】
signal clip_dropped(ri: int, clip_name: String, tick_rel: int) ## 【m151 #6 素材片段拖入落轨】
signal music_dur_written(ri: int, dur: int) ## 【m152 音乐结尾拖动=改播放时长】
signal moves_moved(ri: int, mv_name: String, old_tick: int, new_tick: int) ## 【m154 #10 关键帧拖动】
signal anim_moved(ri: int, idx: int, old_tick: int, new_tick: int) ## 【m191 点41 动画关键帧拖动=char_anims tick 写回】
signal anim_selected(ri: int, idx: int, tick: int) ## 【m191 点41 动画关键帧点选】
signal chara_moved(ri: int, chara_name: String, seg_i: int, old_enter: int, old_exit: int, new_enter: int) ## 【m171 角色块拖动=出场/离场平移】
signal chara_selected(ri: int, chara_name: String, seg_i: int) ## 【m173 作者令】角色块点选（高亮+🗑 删出场条目）
signal cclip_moved(ri: int, chara: String, clip: String, old_tick: int, new_tick: int) ## 【m171 角色片段子轨拖 tick】
signal cclip_moved_cross(src_ri: int, dst_ri: int, chara: String, clip: String, src_tick: int, dst_tick: int) ## 【m172 作者令：拖动不局限章节——跨章=条目搬家】
signal cclip_selected(ri: int, chara: String, clip: String, tick: int) ## 【m172 作者令：点选高亮】
signal entrance_len_written(ri: int, clip_name: String, tick: int, len_ticks: int) ## 【m174 作者令】入场片段右缘拖裁（len≤终止符——不完整播放）
signal kf_selected(ri: int, mv_name: String, tick: int) ## 【m187 作者令】点选运动关键帧→右坞跳转运动数据界面
signal motion_dropped(ri: int, motion_name: String, tick: int, chara_name: String) ## 【m189→m193】运动事件拖入=moves phy 编排（chara_name=落点角色行——此前恒写首行）
signal cclip_len_written(ri: int, chara: String, clip: String, tick: int, len_ticks: int) ## 【m171 角色片段右缘拖长度】
signal trig_moved(ri: int, scope: String, idx: int, old_tick: int, new_tick: int) ## 【m171 触发器楔形旗拖 tick】
signal bg_moved(ri: int, idx: int, old_tick: int, new_tick: int) ## 【m171 背景换装点拖 tick】
signal chara_clip_dropped(ri: int, chara: String, clip: String, tick: int) ## 【m171 素材片段拖到角色轨=搭载】
signal chapter_added() ## 【m147 ＋轨道=新建章节】
signal thx_dropped(path: String) ## 【m168 作者令】.thx 子文件拖入=并入工作集（只要能用就能拖）
signal chara_dropped(ri: int, chara_name: String, tick: int) ## 【m169 作者纠正】角色拖入=chars 出场条目（角色进剪辑→再搭载片段）

var rows: Array = [] ## 章节编辑副本（同源 _ch_rows）
var px_per_frame := 0.35
var playhead_frame := 0
var anchor_frame := 0 ## 【m154 A2】锚点=播放起点（楔形旗——标签旗同语言）
## 【m199 作者令】此前默认常显=红线自始至终立在锚点旁（"每个章节编辑点击后莫名出现的那根
## 不知道意义为何的线条"）——改默认隐藏：只在播放时出现；setter 带重绘（暂停即消失——
## 此前直接赋值不触发重绘=红线残留到下一次鼠标经过）
var head_visible := false:
	set(v):
		if head_visible == v:
			return
		head_visible = v
		queue_redraw()
## 播放头=**纯播放推进指示器**（m155 A2）——仅播放中可见；暂停/停止移除（锚点不动）
var playing := false ## 【m155 A2】播放中镜像（编辑器同步——拖锚点不碰播放头用）
var sel_row := -1
var _lane_h := 26.0
var _head_drag := false
var _rt_anchor_drag := false ## 【m188】右键拖动锚点中
var _mus_drag := -1 ## 【m152】音乐结尾拖柄（章节 ri）
var _kf_drag := -1 ## 【m154 #10】运动关键帧菱形拖动（章节 ri；-1=无）
var _kf_drag_name := ""
var _kf_drag_old := -1
var _kf_drag_tick := -1
var _anim_drag := -1 ## 【m191 点41】动画关键帧拖动（章节 ri；-1=无）
var _anim_drag_idx := -1
var _anim_drag_old := 0
var _anim_drag_tick := 0
var _mus_hover := -1
var _clip_drag_off := 0.0
var snap_step := 1 ## 🧲吸附（10=对齐事件帧）
var _clip_drag_ctrl := false
var _clip_sel_ri := -1
var _clip_sel_name := ""
var _clip_sel_tick := -1
var clip_lengths := {} ## 片段名→ticks（编辑器注入——块宽与拖动锚定用）
var _clip_rects: Array = [] ## 每帧重建 [{ri,name,tick,rect}]（附加轨入场片段——交互全量保留）
var _clip_drag := -1
var _clip_drag_name := ""
var _row_offsets: Array = [] ## [{x0, x1, dur}]（每章横段——点击命中用）
## —— 【m171 轨道树】——
var _vrows: Array = [] ## 动态行 [{kind:"chara"/"cclip"/"extra"/"trig"/"music"/"bg", name, chara, clip, idx}]
var _expanded := {} ## 实例标名→展开态（编辑器视图态——不入 CSV；缺省=折叠）
var _row_order: Array = [] ## 【m174 作者令】角色实例行视图序（拖动上下换——视图态不入 CSV）
## —— 【m177 作者令·共用剪辑模式（B5 一期：不新开页——关卡级/章节级同一视图原位切换）】——
var edit_mode := false ## 章节剪辑模式（只显示 edit_ri 一章·满幅）
var edit_ri := -1
var view_ri := -1 ## 【m198 作者令】关卡态底坞=**预览选中章节的时间轴**（单章满幅·非编辑——
## 章节不在其上横排摆放；edit_mode 优先于 view_ri）

## 【m198】关卡态单击选中章→底坞单章视图（节点图 chapter_picked 联动）
func set_view_ri(ri: int) -> void:
	view_ri = clampi(ri, -1, maxi(rows.size() - 1, 0))
	_relayout()
	queue_redraw()

## 【m194 作者流程定稿】节点图左双击=进入章节剪辑（外部入口 API——满幅单章+信号）
func set_edit_mode(ri: int) -> void:
	edit_ri = clampi(ri, 0, maxi(rows.size() - 1, 0))
	edit_mode = true
	_relayout()
	queue_redraw()
	edit_mode_changed.emit(true, edit_ri)

## 【m194】退出章节剪辑（返回按钮/双击 Esc——信号→宿主回关卡态）
func exit_edit_mode() -> void:
	if not edit_mode:
		return
	edit_mode = false
	edit_ri = -1
	_relayout()
	queue_redraw()
	edit_mode_changed.emit(false, -1)
signal edit_mode_changed(editing: bool, ri: int)
var _ch_bars: Array = [] ## [{ri, seg_i, name, enter, exit, rect}]（角色出场块）
var _cc_rects: Array = [] ## [{ri, chara, clip, tick, len, rect}]（角色片段块）
var _anim_stamps: Array = [] ## 【m191 点41】[{ri, idx, chara, tick, rect}]（动画关键帧菱形）
var _trig_stamps: Array = [] ## [{ri, scope, idx, tick, x, drag}]（触发器旗）
var _bg_blocks: Array = [] ## [{ri, idx, tick, rect}]（背景换装块）
var _cc_drag := -1
var _cc_drag_chara := ""
var _cc_drag_clip := ""
var _cc_drag_tick := -1 ## 【m176 B2 T-09】拖动身份含 tick（同角色同片段多段不串）
var _cc_drag_off := 0.0
var _cc_drag_dst := -1 ## 【m172】跨章拖动目标章（拖动中实时——-1=未判定）
var _cc_sel_ri := -1 ## 【m172 作者令】角色片段点选态（持久高亮）
var _cc_sel_chara := ""
var _cc_sel_clip := ""
var _cc_sel_tick := -1
var _cc_len_drag := -1
var _cc_len_chara := ""
var _cc_len_clip := ""
var _cc_len_tick := 0
var _cc_len_old := -1
var _cc_len_new := -1
var _cc_len_nat := 16 ## 【m172 作者令】终止符=最大长度（右缘拖长不许超过片段自然长）
var _cc_len_x0 := 0.0
var _en_len_drag := -1 ## 【m174 作者令】入场片段右缘拖裁（len≤终止符——不完整播放）
var _en_len_name := ""
var _en_len_tick := 0
var _en_len_nat := 16
var _en_len_new := -1
var _en_len_x0 := 0.0
var _row_drag := -1 ## 【m174 作者令】角色实例行上下拖排序（标签列按住拖·视图态）
var _row_drag_y := -1.0
var _ch_drag := -1
var _ch_drag_seg := -1
var _ch_drag_name := ""
var _ch_drag_off := 0.0
var _ch_drag_old := 0
var _ch_drag_old_exit := 0
var _ch_drag_new := 0
var _ch_sel_ri := -1 ## 【m173 作者令】角色块点选态（高亮+🗑 删条目）
var _ch_sel_seg := -1
var _ch_sel_name := ""
var _tg_drag := -1
var _tg_drag_scope := ""
var _tg_drag_idx := -1
var _tg_drag_old := 0
var _tg_drag_tick := 0
var _bg_drag := -1
var _bg_drag_idx := -1
var _bg_drag_old := 0
var _bg_drag_tick := 0
var _drop_hover := Vector2.ZERO ## 【m157 拖放落点实时预览（作者"可视化冲突"正解）】
var _drop_active := false
var _drop_ri := -1

func set_rows(r: Array) -> void:
	rows = r
	_relayout()
	queue_redraw()

func set_zoom(ppf: float) -> void:
	px_per_frame = clampf(ppf, 0.08, 2.0)
	_relayout()
	queue_redraw()

func set_anchor_frame(f: int) -> void: ## 【m154 A2】Control.set_anchor(Side,...) 基类撞名——弃用
	anchor_frame = maxi(f, 0)
	queue_redraw()

func set_playhead(f: int) -> void:
	playhead_frame = maxi(f, 0)
	queue_redraw()

## —— 坐标换算（m171 标签列——帧↔x 全走这两个）——
func _fx(f: float) -> float:
	return LABEL_W + f * px_per_frame

func _frame_at_x(x: float) -> int:
	return maxi(int(round((x - LABEL_W) / px_per_frame)), 0)

## 【m176 B1 时基契约】磁吸=整 tick（事件帧网格）——像素→tick 换算内建取整；
## "0.1 秒=10 帧"旧口径作废（TICK_FRAMES=6 为准）；0.2.1 待办：片段自定义事件帧率

## 【m172 跨章拖动】x 所在章节横带（-1=不在任何章内）
func _chapter_at_x(x: float) -> int:
	for ro in _row_offsets:
		if x >= float(ro["x0"]) and x <= float(ro["x1"]):
			return int(ro["ri"])
	return -1

## —— 章节时长=内容驱动（m172 作者令：不定值上限——最后一个角色拖到哪终点在哪；
## 空章最小可视宽 240，轨道向右无限延伸）——
func _est_dur(row: Dictionary) -> int:
	var dur := 240
	var cs: String = str(row.get("chars", ""))
	for seg in cs.split(";", false):
		var pp := seg.split(":")
		if pp.size() < 3:
			continue
		var fin := pp[1].to_int()
		var fout := pp[2].to_int() if pp.size() > 2 else -1
		dur = maxi(dur, fout if fout >= 0 else fin + 240) ## 离场-1=不离场（名义驻留 240）
	var mv: String = str(row.get("moves", ""))
	for seg in mv.split(";", false):
		var at := seg.find("@")
		var co := seg.find(":", at + 1)
		if at >= 0 and co > at:
			var t := seg.substr(at + 1, co - at - 1).to_int()
			dur = maxi(dur, t + 120)
	## 【m176 B1 时基契约】章节级单元格时间值=帧；片段内部 tick×TICK_FRAMES
	for en in ChapterData.parse_entrance(str(row.get("entrance_clips", ""))):
		var nm2 := str(en["name"])
		var nat_f := int(clip_lengths.get(nm2, 16)) * ChapterData.TICK_FRAMES
		var len_f := nat_f if int(en.get("len", -1)) <= 0 else mini(nat_f, int(en["len"]))
		dur = maxi(dur, int(en["tick"]) + len_f + 30)
	for ct in _chaptertime_frames(str(row.get("local_triggers", "")) + ";" + str(row.get("globe_triggers", ""))):
		dur = maxi(dur, ct + 60)
	for cc in ChapterData.parse_chara_clips(str(row.get("chara_clips", ""))):
		var cl := int(cc.get("len", -1)) if int(cc.get("len", -1)) > 0 else int(clip_lengths.get(str(cc["clip"]), 16))
		dur = maxi(dur, int(cc["tick"]) + maxi(cl, 1) * ChapterData.TICK_FRAMES + 60)
	for bg in ChapterData.parse_bg_cell(str(row.get("background", ""))):
		dur = maxi(dur, int(bg["tick"]) + 60)
	return dur

## 【m176 B1】触发器时间提取=仅 chaptertime 条件数字（帧）——其余数字不再误当时间
func _chaptertime_frames(text: String) -> Array:
	var out: Array = []
	var re := RegEx.new()
	re.compile("chaptertime\\s*(?:>=|<=|>|<|==|=)\\s*(\\d+)")
	for m in re.search_all(text):
		out.append(m.get_string(1).to_int())
	return out

## —— 泳道 y 布局（顶=刻度带+章名带，ROWS_TOP 起轨道树）——
func _lane_y(i: int) -> float:
	return ROWS_TOP + i * (_lane_h + 4.0)

func _vrow_at_y(y: float) -> int:
	for i in _vrows.size():
		if y >= _lane_y(i) and y < _lane_y(i) + _lane_h:
			return i
	return -1

func _vrow_of_chara(cn: String) -> int:
	for i in _vrows.size():
		if str(_vrows[i].get("kind")) == "chara" and str(_vrows[i].get("name")) == cn:
			return i
	return -1

func _relayout() -> void:
	_row_offsets.clear()
	_clip_rects.clear()
	_ch_bars.clear()
	_cc_rects.clear()
	_trig_stamps.clear()
	_bg_blocks.clear()
	_rebuild_tracks()
	var x := LABEL_W ## 【m171】标签列右起——0 帧刻度/章块不与轨道树标签重叠
	## 【m198】显示章过滤：编辑模式=edit_ri；关卡态=view_ri（选中章单章视图——章不横排）
	var show_ri: int = (edit_ri if edit_mode else view_ri)
	for ri in rows.size():
		if show_ri >= 0 and ri != show_ri:
			continue ## 只显本章满幅（共用视图——不新开页）
		var row: Dictionary = rows[ri]
		var dur := _est_dur(row)
		var w := dur * px_per_frame
		_row_offsets.append({"ri": ri, "x0": x, "x1": x + w, "dur": dur})
		x += w + 8.0
	## 【m199 作者令】最小高=**行数驱动**（最内侧 UI 即下限——不定值）：此前 clamp(…,200,420)
	## =空缺（4 行只需 164 被撑到 200·拖不动）+末行被裁（行数变多最小高不跟随·几何取证
	## 「背景」轨越出画布底 12px）；封顶保护改由宿主 ScrollContainer 承担（_tl_fit_scroll）
	custom_minimum_size = Vector2(0, _lane_y(_vrows.size()) + 8.0)

## 【m199】基础轨高（常驻四轨：角色 1 轨+触发器+音乐+背景）——宿主滚动框的可拖缩下限：
## 少于它=基础轨显示不全；行数更多时坞按行数贴合、拖小后在坞内滚动
func base_floor_h() -> float:
	return ROWS_TOP + 4.0 * (_lane_h + 4.0) + 8.0

func _rebuild_tracks() -> void:
	## 轨道树行序（m174 作者令·实例化）：**每个 chars 条目=一个实例行**（`名#2` 同名
	## 实例标——首现不带标·插入序=ABCA 而非 AABC）；搭载片段按实例标归属。
	_vrows.clear()
	var chara_order: Array = []
	var chara_seen := {}
	for row in rows:
		for seg in str(row.get("chars", "")).split(";", false):
			var tg := ChapterData.split_chara_tag(seg.split(":")[0])
			var cn := str(tg["tag"])
			if cn != "" and not chara_seen.has(cn):
				chara_seen[cn] = true
				chara_order.append(cn)
	## 【m174 作者令】行上下拖排序=视图态（_row_order——新实例尾随）
	var ordered: Array = []
	for cn2 in _row_order:
		if chara_seen.has(str(cn2)):
			ordered.append(str(cn2))
	for cn3 in chara_order:
		if not ordered.has(cn3):
			ordered.append(cn3)
	_row_order = ordered
	for cn4 in _row_order:
		for li in _chara_lane_count(str(cn4)):
			_vrows.append({"kind": "chara", "name": str(cn4), "lane": li})
		if bool(_expanded.get(str(cn4), false)):
			var seen_c := {}
			for row2 in rows:
					for cc in ChapterData.parse_chara_clips(str(row2.get("chara_clips", ""))):
						if str(cc["chara"]) == str(cn4) and not seen_c.has(str(cc["clip"])):
							seen_c[str(cc["clip"])] = true
							_vrows.append({"kind": "cclip", "chara": str(cn4), "clip": str(cc["clip"])})
					## 【m191 点41 作者旧计划】动画轨=char_anims 类关键帧子轨（有条目才出现）
					var has_anim := false
					for row3 in rows:
						for ca in ChapterData.parse_char_anims(str(row3.get("char_anims", ""))):
							if str(ChapterData.split_chara_tag(str(ca["chara"]))["base"]) == str(ChapterData.split_chara_tag(cn4)["base"]):
								has_anim = true
								break
						if has_anim:
							break
					if has_anim:
						_vrows.append({"kind": "anim", "chara": str(cn4)})
	for i in _extra_needed():
		_vrows.append({"kind": "extra", "idx": i})
	_vrows.append({"kind": "trig"})
	_vrows.append({"kind": "music"})
	_vrows.append({"kind": "bg"})

## 【m173/m174】实例装箱（帧域区间——章内重叠实例分行；【m174】按实例标全名匹配）
func _pack_chara(row: Dictionary, cn: String) -> Array:
	var out: Array = []
	var rows_last: Array = []
	var dur := _est_dur(row)
	var seg_i := 0
	for seg in str(row.get("chars", "")).split(";", false):
		var parts := seg.split(":")
		if parts.size() >= 3 and str(parts[0]).strip_edges() == cn:
			var fin := parts[1].to_int()
			var xr := parts[2].to_int() if parts.size() > 2 else -1
			var fout := xr if xr >= 0 else dur ## 离场-1=画到章尾（装箱区间同宽）
			var placed := false
			for r in rows_last.size():
				if int(rows_last[r]) <= fin:
					rows_last[r] = fout
					out.append({"seg_i": seg_i, "enter": fin, "exit_raw": xr, "lane": r})
					placed = true
					break
			if not placed:
				rows_last.append(fout)
				out.append({"seg_i": seg_i, "enter": fin, "exit_raw": xr, "lane": rows_last.size() - 1})
		seg_i += 1
	return out

func _chara_lane_count(cn: String) -> int:
	var need := 1
	for row in rows:
		for p in _pack_chara(row, cn):
			need = maxi(need, int(p["lane"]) + 1)
	return need

## 入场片段装箱（附加轨行分配——cell 序稳定：行尾<=起点即复用该行；
## 【m174】len 裁剪=有效长（≤终止符自然长）
func _pack_entrances(row: Dictionary) -> Array:
	var out: Array = []
	var rows_last: Array = []
	for en in ChapterData.parse_entrance(str(row.get("entrance_clips", ""))):
		var nm := str(en["name"])
		var tk := int(en["tick"])
		var nat := maxi(int(clip_lengths.get(nm, 16)), 1)
		var ln := int(en.get("len", -1)) if int(en.get("len", -1)) > 0 else nat
		var tk_f := tk * ChapterData.TICK_FRAMES ## 【m176】片段 tick→帧
		var ln_f := ln * ChapterData.TICK_FRAMES
		var placed := false
		for r in rows_last.size():
			if int(rows_last[r]) <= tk_f:
				rows_last[r] = tk_f + ln_f
				out.append({"name": nm, "tick": tk, "tick_f": tk_f, "lane": r, "len": int(en.get("len", -1)), "eff_f": ln_f})
				placed = true
				break
		if not placed:
			rows_last.append(tk_f + ln_f)
			out.append({"name": nm, "tick": tk, "tick_f": tk_f, "lane": rows_last.size() - 1, "len": int(en.get("len", -1)), "eff_f": ln_f})
	return out

func _extra_needed() -> int:
	var need := 0
	for row in rows:
		for p in _pack_entrances(row):
			need = maxi(need, int(p["lane"]) + 1)
	return need

func _total_w() -> float:
	if _row_offsets.is_empty():
		return 800.0
	var last: Dictionary = _row_offsets[_row_offsets.size() - 1]
	return last["x1"] + 40.0

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_CANVAS)
	## 交互矩形每帧重建（防 hover 重绘期累积陈旧条目——命中/拖动均读本帧新表；
	## 【m176 B2 T-05】_clip_rects 一并清——旧矩形=拖第二段改第一段的根因之一）
	_ch_bars.clear()
	_cc_rects.clear()
	_trig_stamps.clear()
	_bg_blocks.clear()
	_clip_rects.clear()
	if rows.is_empty():
		draw_string(ThemeDB.fallback_font, Vector2(12, 30), "（无章节——在关卡工作区新建章节后回到此时间轴）", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_TEXT_DIM)
		return
	var w := _total_w()
	## 轨道树行底+标签（▸ 折叠/▾ 展开——双击行切换；片段子轨=↳）
	for i in _vrows.size():
		var vr: Dictionary = _vrows[i]
		var ly := _lane_y(i)
		var kind := str(vr.get("kind"))
		draw_rect(Rect2(0, ly, w, _lane_h), Color(1, 1, 1, 0.02))
		var lbl := ""
		var lc := C_TEXT_DIM
		match kind:
			"chara":
				lbl = ("▾ " if bool(_expanded.get(str(vr["name"]), false)) else "▸ ") + str(vr["name"])
				lc = Color("d8e8f8")
			"cclip":
				lbl = "  ↳ " + str(vr["clip"])
			"anim":
				lbl = "  ↳ 动画"
			"extra":
				lbl = "附加轨" if int(vr.get("idx", 0)) == 0 else "附加+%d" % int(vr.get("idx", 0))
			"trig":
				lbl = "触发器"
			"music":
				lbl = "音乐"
			"bg":
				lbl = "背景"
		draw_string(ThemeDB.fallback_font, Vector2(4, ly + _lane_h - 8), lbl, HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 8.0, 10, lc)
		draw_line(Vector2(LABEL_W - 2.0, ly), Vector2(LABEL_W - 2.0, ly + _lane_h), C_BORDER, 1.0)
	## 时间刻度（【m176 B1 时基契约】单位=帧·60fps——主刻度 60 帧=1 秒）
	## 【m199 作者令】竖线一律止于轨道末行（不再画到画布底——"时间轴往整个工作区的延伸"观感）
	var lanes_bot: float = _lane_y(_vrows.size()) - 4.0
	var total_frames := int((w - LABEL_W) / px_per_frame)
	var f := 0
	while f <= total_frames:
		var x := _fx(f)
		draw_line(Vector2(x, 14), Vector2(x, lanes_bot), C_BORDER, 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(x + 2, 11), str(f), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, C_TEXT_DIM)
		f += 60
	## 章块（章名带=ROWS_TOP 之上；【m177】按 offsets 自带 ri——编辑模式单章满幅）
	## 【m199 作者令】画布内手绘「⏴ 退出本章节的编辑」+说明字撤（与章名带重叠·被播放头
	## 线贯穿·仅 118×13 像素可点）——返回=底坞工具条真按钮「⏴ 返回关卡剪辑」/双击 Esc
	for ro in _row_offsets:
		var ri: int = int(ro["ri"])
		var x0: float = ro["x0"]
		var x1: float = ro["x1"]
		var row: Dictionary = rows[ri]
		var selc := C_ACCENT if ri == sel_row else C_BORDER
		draw_rect(Rect2(x0, 16, x1 - x0, _lane_y(_vrows.size()) - 16), Color(1, 1, 1, 0.03), false, 1.0)
		draw_line(Vector2(x1, 14), Vector2(x1, lanes_bot), selc, 2.0)
		draw_string(ThemeDB.fallback_font, Vector2(x0 + 4, 28), str(row.get("name", row.get("id", "?"))), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_ACCENT if ri == sel_row else C_TEXT_DIM)
		## —— 角色轨：出场块+moves 菱形（本角色的行）——
		if _row_drag >= 0:
			draw_rect(Rect2(0, _lane_y(_row_drag), w, _lane_h), Color(1, 1, 1, 0.06))
			draw_line(Vector2(0, _row_drag_y), Vector2(w, _row_drag_y), C_ACCENT2, 1.5) ## 排序落点线
		for vi in _vrows.size():
			var vr2: Dictionary = _vrows[vi]
			var ly2 := _lane_y(vi)
			var kind2 := str(vr2.get("kind"))
			if kind2 == "chara":
				_draw_chara_row(vr2, ri, x0, x1, ly2)
			elif kind2 == "cclip":
				_draw_cclip_row(vr2, ri, x0, x1, ly2)
			elif kind2 == "anim":
				_draw_anim_row(vr2, ri, x0, x1, ly2)
			elif kind2 == "extra":
				_draw_extra_row(vr2, ri, x0, x1, ly2)
			elif kind2 == "trig":
				_draw_trig_row(ri, x0, ly2)
			elif kind2 == "music":
				_draw_music_row(row, ri, x0, x1, ly2)
			elif kind2 == "bg":
				_draw_bg_row(row, ri, x0, x1, ly2)
	## 锚点（楔形旗——播放起点·A2 作者模型；竖线止于轨道末行）
	var ax := _fx(anchor_frame)
	draw_line(Vector2(ax, 16), Vector2(ax, lanes_bot), Color(C_ACCENT2, 0.4), 1.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(ax, 2), Vector2(ax + 16, 8), Vector2(ax, 14)]), C_ACCENT2)
	## 播放头（红竖线+倒三角+帧号——**仅播放中**：纯播放推进指示器·A2；竖线止于轨道末行）
	if head_visible:
		var hx := _fx(playhead_frame)
		draw_line(Vector2(hx, 16), Vector2(hx, lanes_bot), C_ACCENT, 1.5)
		draw_colored_polygon(PackedVector2Array([Vector2(hx - 6, 2), Vector2(hx + 6, 2), Vector2(hx, 12)]), C_ACCENT)
		draw_string(ThemeDB.fallback_font, Vector2(hx + 8, 11), str(playhead_frame), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, C_ACCENT)
	elif playhead_frame != anchor_frame:
		## 【m199】非播放态读帧标（滚轮 ±10 帧/拖动定位——帧号见底坞工具条「帧 N」）：
		## 标尺内小三角，不画贯穿竖线
		var sx := _fx(playhead_frame)
		draw_colored_polygon(PackedVector2Array([Vector2(sx - 5, 2), Vector2(sx + 5, 2), Vector2(sx, 10)]), Color("3bc5ff"))
	## 拖放落点预览（m157）
	if _drop_active:
		draw_rect(Rect2(_drop_hover - Vector2(14, 10), Vector2(28, 20)), Color(1, 1, 1, 0.14), false, 1.5)

## —— 角色轨（出场块：拖=平移；【m173】同名实例=装箱 lane 分行；点选高亮）——
func _draw_chara_row(vr: Dictionary, ri: int, x0: float, x1: float, ly: float) -> void:
	var row: Dictionary = rows[ri]
	var cn := str(vr["name"])
	var cn_base: String = str(ChapterData.split_chara_tag(cn)["base"]) ## 【m176 B2 T-13】moves 按 base（数据=实体名）
	var lane_want := int(vr.get("lane", 0))
	var dur_frames := int(float(x1 - x0) / px_per_frame)
	for p in _pack_chara(row, cn):
		var seg_i := int(p["seg_i"])
		if int(p["lane"]) != lane_want:
			continue
		var fin := int(p["enter"])
		var exit_raw := int(p["exit_raw"])
		var fout := exit_raw if exit_raw >= 0 else dur_frames
		if _ch_drag == ri and _ch_drag_seg == seg_i:
			fin = _ch_drag_new ## 拖动实时跟随
			if exit_raw >= 0:
				fout = exit_raw + (_ch_drag_new - _ch_drag_old)
		var bx0 := x0 + fin * px_per_frame
		var bw := maxf((fout - fin) * px_per_frame, 14.0)
		var bar := Rect2(bx0, ly + 3, bw, _lane_h - 6)
		_ch_bars.append({"ri": ri, "seg_i": seg_i, "name": cn, "enter": fin, "exit": exit_raw, "rect": bar})
		var sel := (_ch_sel_ri == ri and _ch_sel_seg == seg_i)
		draw_rect(bar, C_CHAR_BG)
		draw_rect(bar, C_ACCENT if sel else C_BORDER, false, 2.0 if sel else 1.0) ## 【m173 作者令】点选高亮
		## 【m180 B6 T-15】实例名已带 #n 标（A#2）——lane 层次号不再追加（"A#2 #2"双标根除）
		var lbl := cn
		if int(vr.get("lane", 0)) > 0 and not cn.contains("#"):
			lbl += " #%d" % (int(vr.get("lane", 0)) + 1)
		draw_string(ThemeDB.fallback_font, Vector2(bx0 + 3, ly + _lane_h - 8), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("e8e8e8") if not sel else Color.WHITE)
	for mv in _moves_of(str(row.get("moves", "")), cn_base):
		var mx: float = x0 + mv * px_per_frame
		var my := ly + _lane_h / 2.0
		## 【m198 作者令"多运动拖动实时渲染只显示单个"根修】hot **按 tick 匹配**——
		## 此前同角色全部菱形同 hot=全部跳到拖动位=重叠成"单个"
		var hot: bool = (_kf_drag >= 0 and _kf_drag_name == cn_base and _kf_drag == ri and mv == _kf_drag_old)
		var mtx := (x0 + _kf_drag_tick * px_per_frame) if (hot and _kf_drag_tick >= 0) else mx
		draw_colored_polygon(PackedVector2Array([
			Vector2(mtx, my - 6), Vector2(mtx + 6, my), Vector2(mtx, my + 6), Vector2(mtx - 6, my)]),
			Color("eeb30b") if hot else Color("eeb30b", 0.75))

## —— 【m191 点41】动画轨（char_anims 类关键帧：四类型菱形+缩写字标——拖动=tick 写回）——
## char_anims=章节级一列（单元格序=条目序）：过滤本 base 条目画菱形；
## 命中表记 (ri=章行, idx=格内序)——宿主写回按格重建同序条目。
func _draw_anim_row(vr: Dictionary, ri: int, x0: float, x1: float, ly: float) -> void:
	var cn := str(vr["chara"])
	var cn_base: String = str(ChapterData.split_chara_tag(cn)["base"])
	var cell := str(rows[ri].get("char_anims", ""))
	var ca_list := ChapterData.parse_char_anims(cell)
	for it_i in ca_list.size():
		var ca: Dictionary = ca_list[it_i]
		if str(ChapterData.split_chara_tag(str(ca["chara"]))["base"]) != cn_base:
			continue
		var tk := int(ca["tick"])
		var hot := (_anim_drag >= 0 and _anim_drag == ri and _anim_drag_idx == it_i)
		var tx := _anim_drag_tick if hot else tk
		var mx: float = x0 + tx * px_per_frame
		var my := ly + _lane_h / 2.0
		var col := Color("3bc5ff") ## play=蓝
		match str(ca.get("type")):
			"loop": col = Color("4ad06a")
			"lock": col = Color("b88ce8")
			"rate": col = Color("eeb30b")
		draw_colored_polygon(PackedVector2Array([
			Vector2(mx, my - 6), Vector2(mx + 6, my), Vector2(mx, my + 6), Vector2(mx - 6, my)]),
			col if hot else Color(col.r, col.g, col.b, 0.75))
		var abbr: String = {"play": "P", "loop": "L", "lock": "K", "rate": "R"}.get(str(ca.get("type")), "?")
		draw_string(ThemeDB.fallback_font, Vector2(mx + 8, my + 4), abbr, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col)
		_anim_stamps.append({"ri": ri, "idx": it_i, "chara": cn_base, "tick": tk, "rect": Rect2(mx - 7, my - 7, 14, 14)})

## 【m191 点41】动画菱形命中
func _hit_anim(p: Vector2) -> Dictionary:
	for a in _anim_stamps:
		if (a["rect"] as Rect2).has_point(p):
			return a
	return {}

## —— 片段子轨（chara_clips 该角色实例：拖块=tick·右缘拖=长度；左缘青条=所属角色）——
func _draw_cclip_row(vr: Dictionary, ri: int, x0: float, x1: float, ly: float) -> void:
	var cn := str(vr["chara"])
	var clipn := str(vr["clip"])
	_draw_event_ticks(ri, x0, ly) ## 【m173 作者令】弹幕片段轨事件帧刻度
	for cc in ChapterData.parse_chara_clips(str(rows[ri].get("chara_clips", ""))):
		if str(cc["chara"]) != cn or str(cc["clip"]) != clipn:
			continue
		var tk := int(cc["tick"])
		var nat := maxi(int(clip_lengths.get(clipn, 16)), 1)
		var ln := int(cc.get("len", -1)) if int(cc.get("len", -1)) > 0 else nat
		if _cc_len_drag == ri and _cc_len_chara == cn and _cc_len_clip == clipn and _cc_len_tick == tk and _cc_len_new > 0:
			ln = _cc_len_new ## 右缘拖动实时跟随
		## 【m186 错位根治】chara_clips@tick 与 :len 全链=帧（B1 契约）——此前 tk×6
		## 绘制 vs drop 写帧 vs 拖块÷6 三方互相矛盾=配置错位
		var bx := x0 + tk * px_per_frame
		var bw := maxf(ln * px_per_frame, 18.0)
		var crect := Rect2(bx, ly + 5, bw, _lane_h - 10)
		_cc_rects.append({"ri": ri, "chara": cn, "clip": clipn, "tick": tk, "len": int(cc.get("len", -1)), "rect": crect})
		var hot := (_cc_drag == ri and _cc_drag_chara == cn and _cc_drag_clip == clipn)
		var sel := (_cc_sel_ri == ri and _cc_sel_chara == cn and _cc_sel_clip == clipn and _cc_sel_tick == tk)
		draw_rect(crect, C_ACCENT if hot else C_DM_BG)
		draw_rect(crect, C_ACCENT if sel else C_BORDER, false, 2.0 if sel else 1.0) ## 【m172 作者令】点选持久高亮
		draw_rect(Rect2(bx, ly + 5, 3.0, _lane_h - 10), C_CHAR_BG) ## 左缘青条=所属角色
		var tail := ":%d" % ln if int(cc.get("len", -1)) > 0 or (_cc_len_drag == ri and _cc_len_new > 0) else ""
		draw_string(ThemeDB.fallback_font, Vector2(bx + 6, ly + _lane_h - 9), clipn + tail, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.WHITE if sel else C_CCLIP_TXT)
		## 右缘长度拖柄
		var hend := Vector2(crect.position.x + crect.size.x, ly + _lane_h / 2.0)
		draw_line(hend + Vector2(-1, -6), hend + Vector2(-1, 6),
			Color(C_CCLIP_TXT, 0.9) if (_cc_len_drag == ri and _cc_len_chara == cn and _cc_len_clip == clipn) else (Color(C_CCLIP_TXT, 0.75) if sel else Color(C_CCLIP_TXT, 0.45)), 2.0)

## —— 附加轨（装箱堆叠的入场片段——块交互与原片段块全量一致）——
func _draw_extra_row(vr: Dictionary, ri: int, x0: float, x1: float, ly: float) -> void:
	var lane_want := int(vr.get("idx", 0))
	_draw_event_ticks(ri, x0, ly) ## 【m173 作者令】弹幕片段轨事件帧刻度
	for p in _pack_entrances(rows[ri]):
		if int(p["lane"]) != lane_want:
			continue
		var nm := str(p["name"])
		var tk := int(p["tick"])
		var blen: float = float(p.get("eff_f", 0)) * px_per_frame
		if _en_len_drag == ri and _en_len_name == nm and _en_len_new > 0:
			blen = _en_len_new * ChapterData.TICK_FRAMES * px_per_frame ## 拖裁实时跟随（len=tick→帧）
		var bx := x0 + int(p["tick_f"]) * px_per_frame
		var crect := Rect2(bx, ly + 5, maxf(blen, 18.0), _lane_h - 10)
		_clip_rects.append({"ri": ri, "name": nm, "tick": tk, "rect": crect, "len": int(p.get("len", -1)), "eff_f": int(p.get("eff_f", 0))})
		var ccol := C_ACCENT if (_clip_drag == ri and _clip_drag_name == nm) else C_DM_BG
		draw_rect(crect, ccol)
		draw_rect(crect, C_ACCENT if (_clip_sel_ri == ri and _clip_sel_name == nm and _clip_sel_tick == tk) else C_BORDER, false, 2.0 if (_clip_sel_ri == ri and _clip_sel_name == nm and _clip_sel_tick == tk) else 1.0)
		var tail := ":%d" % int(p["len"]) if int(p.get("len", -1)) > 0 or (_en_len_drag == ri and _en_len_name == nm) else ""
		draw_string(ThemeDB.fallback_font, Vector2(bx + 2, ly + _lane_h - 8), nm + tail, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, C_CCLIP_TXT)
		## 【m174 作者令】右缘=裁剪拖柄（≤终止符自然长——不完整播放）
		var hend2 := Vector2(crect.position.x + crect.size.x, ly + _lane_h / 2.0)
		draw_line(hend2 + Vector2(-1, -6), hend2 + Vector2(-1, 6),
			Color(C_CCLIP_TXT, 0.9) if (_en_len_drag == ri and _en_len_name == nm) else Color(C_CCLIP_TXT, 0.45), 2.0)

## —— 触发器轨（楔形旗：可拖=条目含两位数字——拖动改写该数字）——
func _draw_trig_row(ri: int, x0: float, ly: float) -> void:
	var tcount := 0
	for pair in [["local", str(rows[ri].get("local_triggers", ""))], ["globe", str(rows[ri].get("globe_triggers", ""))]]:
		var idx := 0
		for seg in pair[1].split(";", false):
			var ct_nums := _chaptertime_frames(seg) ## 【m176】只认 chaptertime 条件数字（帧）
			var drag := not ct_nums.is_empty()
			var tk: int = int(ct_nums[0]) if drag else tcount * 120
			var tx := x0 + tk * px_per_frame
			if _tg_drag == ri and _tg_drag_scope == str(pair[0]) and _tg_drag_idx == idx:
				tx = x0 + _tg_drag_tick * px_per_frame
			_trig_stamps.append({"ri": ri, "scope": str(pair[0]), "idx": idx, "tick": tk, "x": tx, "drag": drag})
			_draw_pennant(Vector2(tx, ly + _lane_h - 4), drag)
			idx += 1
			tcount += 1

## —— 音乐轨（金条+♪名+AB 竖线+右缘时长拖柄——m152 语义不变）——
func _draw_music_row(row: Dictionary, ri: int, x0: float, x1: float, ly: float) -> void:
	var mtrack := str(row.get("music_track", ""))
	if mtrack == "":
		return
	var mdur_s := str(row.get("music_dur", ""))
	var mdur := -1
	if mdur_s != "" and mdur_s.is_valid_int():
		mdur = mdur_s.to_int()
	var mus_w := (x1 - x0) if mdur < 0 else maxf(mdur * px_per_frame, 12.0)
	var mrect := Rect2(x0, ly + 3, mus_w, _lane_h - 6)
	draw_rect(mrect, C_MUS_BG)
	draw_string(ThemeDB.fallback_font, Vector2(x0 + 3, ly + _lane_h - 8), "♪ " + mtrack, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, C_ACCENT2)
	var loop := str(row.get("music_loop", row.get("music_start", "")))
	for p in loop.split(","):
		var pv := p.to_float()
		if pv > 0:
			var lx := x0 + pv * px_per_frame
			draw_line(Vector2(lx, ly + 2), Vector2(lx, ly + _lane_h - 2), C_ACCENT2, 1.5)
	var hend := Vector2(mrect.position.x + mrect.size.x, ly + _lane_h / 2.0)
	draw_line(hend + Vector2(-1, -6), hend + Vector2(-1, 6),
		C_ACCENT2 if (_mus_drag == ri or _mus_hover == ri) else Color(C_ACCENT2, 0.55), 2.0)

## —— 背景轨（名@tick 换装块；单目无 @=整章原样）——
func _draw_bg_row(row: Dictionary, ri: int, x0: float, x1: float, ly: float) -> void:
	var entries := ChapterData.parse_bg_cell(str(row.get("background", "")))
	if entries.is_empty():
		return
	if entries.size() <= 1 and int(entries[0]["tick"]) <= 0:
		draw_rect(Rect2(x0, ly + 3, x1 - x0, _lane_h - 6), C_BG_BG)
		draw_string(ThemeDB.fallback_font, Vector2(x0 + 3, ly + _lane_h - 8), "▣ " + str(entries[0]["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("9dc8e8"))
		return
	for i in entries.size():
		var e: Dictionary = entries[i]
		var t0 := int(e["tick"])
		var t1 := int(entries[i + 1]["tick"]) if i + 1 < entries.size() else int(_row_offsets[ri]["dur"])
		var bx := x0 + t0 * px_per_frame
		var bw := maxf((t1 - t0) * px_per_frame, 14.0)
		var brect := Rect2(bx, ly + 3, bw, _lane_h - 6)
		_bg_blocks.append({"ri": ri, "idx": i, "tick": t0, "rect": brect})
		var hot := (_bg_drag == ri and _bg_drag_idx == i)
		draw_rect(brect, C_BG_BG if not hot else Color(C_BG_BG).lightened(0.25))
		draw_rect(brect, C_BORDER, false, 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(bx + 3, ly + _lane_h - 8), "▣ " + str(e["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("9dc8e8"))

## 【m173 作者令】弹幕片段轨事件帧小刻度（【m176】每 tick=6 帧一根——低缩放自动隐藏）
func _draw_event_ticks(ri: int, x0: float, ly: float) -> void:
	if px_per_frame * ChapterData.TICK_FRAMES < 3.0:
		return
	var dur := int(_row_offsets[ri]["dur"]) if ri < _row_offsets.size() else 0
	var tf := 0
	while tf <= dur:
		var x := x0 + tf * px_per_frame
		draw_line(Vector2(x, ly + 1), Vector2(x, ly + 5), Color(C_TRIG, 0.35), 1.0)
		tf += ChapterData.TICK_FRAMES

## 标签旗楔形图章（竖杆 10px+45°三角旗 7px+底横杠；drag=false=装饰位灰显）
func _draw_pennant(p: Vector2, drag: bool) -> void:
	var col := C_TRIG if drag else Color(C_TRIG, 0.4)
	draw_line(Vector2(p.x, p.y), Vector2(p.x, p.y - _lane_h + 6), col, 1.4)
	draw_line(Vector2(p.x, p.y), Vector2(p.x + 8, p.y), col, 1.2)
	draw_colored_polygon(PackedVector2Array([Vector2(p.x, p.y - _lane_h + 6), Vector2(p.x + 7, p.y - _lane_h + 9), Vector2(p.x, p.y - _lane_h + 12)]), col)

func _gui_input(event: InputEvent) -> void:
	## 【m162⑤】Ctrl+滚轮=缩放｜无 Ctrl 滚轮=播放头 ±10 帧滚读
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var wb0 := event as InputEventMouseButton
		if wb0.pressed:
			if Input.is_key_pressed(KEY_CTRL):
				set_zoom(px_per_frame * (1.15 if wb0.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15))
			else:
				set_playhead(maxi(playhead_frame + (-10 if wb0.button_index == MOUSE_BUTTON_WHEEL_UP else 10), 0))
				playhead_moved.emit(playhead_frame)
			accept_event() ## 【m199】本控件消费（return≠消费——否则冒泡到外层 ScrollContainer 同拍竖滚）
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			## 【m177 作者令·共用剪辑】双击章名带=进入该章剪辑模式（单章满幅）
			if mb.double_click and mb.position.y < ROWS_TOP:
				var ceri := _chapter_at_x(mb.position.x)
				if ceri >= 0:
					edit_mode = true
					edit_ri = ceri
					_relayout()
					queue_redraw()
					edit_mode_changed.emit(true, ceri)
				return
			## 【m199】画布内退出假按钮撤（返回=宿主工具条真按钮「⏴ 返回关卡剪辑」）
			## 【m171】双击角色轨行=折叠/展开（▸/▾——片段子轨随行出现/隐藏）
			if mb.double_click:
				var vi := _vrow_at_y(mb.position.y)
				if vi >= 0 and str(_vrows[vi].get("kind")) == "chara":
					var cn0 := str(_vrows[vi]["name"])
					_expanded[cn0] = not bool(_expanded.get(cn0, false))
					_relayout()
					queue_redraw()
					return
			## 【m152】音乐结尾拖柄命中（右缘 ±7px 且在音乐轨行内）
			var mh := _hit_mus_end(mb.position)
			if mh >= 0:
				_mus_drag = mh
				return
			## 【m154 #10】运动关键帧菱形命中（拖动改 tick）
			var kf := _hit_kf(mb.position)
			if not kf.is_empty():
				_kf_drag = int(kf["ri"])
				_kf_drag_name = str(kf["name"])
				_kf_drag_old = int(kf["tick"])
				_kf_drag_tick = _kf_drag_old
				kf_selected.emit(_kf_drag, _kf_drag_name, _kf_drag_tick) ## 【m187】选中→右坞跳运动数据
				return
			## 【m191 点41】动画关键帧菱形命中（拖动改 tick——金菱形同款交互）
			var an := _hit_anim(mb.position)
			if not an.is_empty():
				_anim_drag = int(an["ri"])
				_anim_drag_idx = int(an["idx"])
				_anim_drag_old = int(an["tick"])
				_anim_drag_tick = _anim_drag_old
				anim_selected.emit(_anim_drag, _anim_drag_idx, _anim_drag_tick)
				return
			## 【m171】触发器楔形旗命中（可拖旗=条目含时间数字）
			var tg := _hit_trig(mb.position)
			if not tg.is_empty():
				_tg_drag = int(tg["ri"])
				_tg_drag_scope = str(tg["scope"])
				_tg_drag_idx = int(tg["idx"])
				_tg_drag_old = int(tg["tick"])
				_tg_drag_tick = _tg_drag_old
				return
			## 【m171】背景换装块命中（拖动=tick）
			var bgb := _hit_bg(mb.position)
			if not bgb.is_empty():
				_bg_drag = int(bgb["ri"])
				_bg_drag_idx = int(bgb["idx"])
				_bg_drag_old = int(bgb["tick"])
				_bg_drag_tick = _bg_drag_old
				return
			## 【m174 作者令】标签列按住角色行=上下拖排序（视图态——不入 CSV）
			if mb.position.x < LABEL_W:
				var vri := _vrow_at_y(mb.position.y)
				if vri >= 0 and str(_vrows[vri].get("kind")) == "chara":
					_row_drag = vri
					_row_drag_y = mb.position.y
					return
			## 【m171】角色片段右缘长度拖柄（±6px——先于块体；上限=终止符自然长）
			var cl := _hit_cclen(mb.position)
			if not cl.is_empty():
				_cc_len_drag = int(cl["ri"])
				_cc_len_chara = str(cl["chara"])
				_cc_len_clip = str(cl["clip"])
				_cc_len_tick = int(cl["tick"])
				_cc_len_old = int(cl["len"])
				_cc_len_new = _cc_len_old
				_cc_len_nat = maxi(int(clip_lengths.get(_cc_len_clip, 16)) * ChapterData.TICK_FRAMES, 6) ## 【m186】终止符自然长=帧（tick×6）
				_cc_len_x0 = (cl["rect"] as Rect2).position.x
				return
			## 【m174 作者令】入场片段右缘拖裁（先于块体——len≤终止符·事件帧锚定）
			var en_l := _hit_enlen(mb.position)
			if not en_l.is_empty():
				_en_len_drag = int(en_l["ri"])
				_en_len_name = str(en_l["name"])
				_en_len_tick = int(en_l["tick"])
				_en_len_nat = maxi(int(clip_lengths.get(_en_len_name, 16)), 1)
				_en_len_new = int(en_l.get("eff", _en_len_nat))
				_en_len_x0 = (en_l["rect"] as Rect2).position.x
				return
			## 片段块命中（刚需：拖动=锚定起始 tick）
			for cr in _clip_rects:
				if (cr["rect"] as Rect2).has_point(mb.position):
					_clip_drag = cr["ri"]
					_clip_drag_name = str(cr["name"])
					_clip_drag_off = mb.position.x - (cr["rect"] as Rect2).position.x
					_clip_drag_ctrl = mb.ctrl_pressed
					return
			## 【m171】角色片段块体命中（拖=tick——实时写回同片段块；【m172】点选=持久高亮）
			for ccr in _cc_rects:
				if (ccr["rect"] as Rect2).has_point(mb.position):
					_cc_drag = ccr["ri"]
					_cc_drag_chara = str(ccr["chara"])
					_cc_drag_clip = str(ccr["clip"])
					_cc_drag_tick = int(ccr["tick"])
					_cc_drag_off = mb.position.x - (ccr["rect"] as Rect2).position.x
					_cc_drag_dst = -1
					_cc_sel_ri = _cc_drag
					_cc_sel_chara = _cc_drag_chara
					_cc_sel_clip = _cc_drag_clip
					_cc_sel_tick = int(ccr["tick"])
					cclip_selected.emit(_cc_drag, _cc_drag_chara, _cc_drag_clip, _cc_sel_tick)
					queue_redraw() ## 【m174 作者令】选中即刻高亮
					return
			## 【m171】角色出场块命中（拖=出场/离场平移；【m173 作者令】点选=高亮）
			for cb in _ch_bars:
				if (cb["rect"] as Rect2).has_point(mb.position):
					_ch_drag = int(cb["ri"])
					_ch_drag_seg = int(cb["seg_i"])
					_ch_drag_name = str(cb["name"])
					_ch_drag_off = mb.position.x - (cb["rect"] as Rect2).position.x
					_ch_drag_old = int(cb["enter"])
					_ch_drag_old_exit = int(cb["exit"])
					_ch_drag_new = _ch_drag_old
					_ch_sel_ri = _ch_drag
					_ch_sel_seg = _ch_drag_seg
					_ch_sel_name = _ch_drag_name
					chara_selected.emit(_ch_drag, _ch_drag_name, _ch_drag_seg)
					queue_redraw() ## 【m174 作者令】选中即刻高亮（等任何剪辑软件）
					return
			## 【m154 A2】播放坞（顶部带）点击=锚点+播放头齐动
			if mb.position.y <= 14.0 and absf(mb.position.x - _fx(playhead_frame)) <= 8.0:
				var nf3 := _frame_at_x(mb.position.x)
				set_anchor_frame(nf3)
				set_playhead(nf3)
				playhead_moved.emit(playhead_frame)
			## 【m155 A2 修正】播放头不受鼠标控制（纯播放推进指示器）——锚点继承
			## 原播放头全部鼠标交互（全高竖带拖拽=动锚点）
			elif absf(mb.position.x - _fx(anchor_frame)) <= 10.0:
				_head_drag = true ## 语义复用：拖拽中=动锚点
			else:
				## 章块命中→选中联动
				for ri in _row_offsets.size():
					var ro: Dictionary = _row_offsets[ri]
					if mb.position.x >= ro["x0"] and mb.position.x <= ro["x1"]:
						sel_row = ri
						chapter_picked.emit(ri)
						queue_redraw()
						break
		else:
			if _clip_drag >= 0:
				## 【m162⑥】实时写回已随 motion 发出——release 只处理 Ctrl 复制/点选
				var did := false
				for cr in _clip_rects:
					if cr["ri"] == _clip_drag and cr["name"] == _clip_drag_name:
						var tick_rel2 := int(round(((cr["rect"] as Rect2).position.x - _row_offsets[_clip_drag]["x0"]) / px_per_frame))
						if absf(float(tick_rel2) - float(cr["tick"])) < 0.51:
							_clip_sel_ri = _clip_drag
							_clip_sel_name = _clip_drag_name
							_clip_sel_tick = int(cr["tick"])
							clip_selected.emit(_clip_drag, _clip_drag_name, int(cr["tick"]))
							queue_redraw() ## 【m174 作者令】选中即刻高亮
							did = true
						break
				if _clip_drag_ctrl and not did:
					var x0c: float = _row_offsets[_clip_drag]["x0"] if _clip_drag < _row_offsets.size() else 0.0
					var copy_px := -1.0
					for cr7 in _clip_rects:
						if cr7["ri"] == _clip_drag and str(cr7["name"]) == _clip_drag_name:
							copy_px = (cr7["rect"] as Rect2).position.x ## 【m176 B2 T-07】用被拖块
							break
					if copy_px >= 0.0:
						clip_copied.emit(_clip_drag, _clip_drag_name, maxi(int(round((copy_px - x0c) / (px_per_frame * ChapterData.TICK_FRAMES))), 0))
				_clip_drag = -1
				_clip_drag_name = ""
			_head_drag = false
			if _kf_drag >= 0:
				var nf_tick := maxi(_kf_drag_tick, 0)
				if nf_tick != _kf_drag_old:
					moves_moved.emit(_kf_drag, _kf_drag_name, _kf_drag_old, nf_tick)
				_kf_drag = -1
				_kf_drag_name = ""
			if _anim_drag >= 0: ## 【m191 点41】动画菱形释放=tick 写回信号
				var an_t := maxi(_anim_drag_tick, 0)
				if an_t != _anim_drag_old:
					anim_moved.emit(_anim_drag, _anim_drag_idx, _anim_drag_old, an_t)
				_anim_drag = -1
				_anim_drag_idx = -1
			if _mus_drag >= 0:
				var row_m: Dictionary = rows[_mus_drag]
				var ro_m: Dictionary = _row_offsets[_mus_drag] if _mus_drag < _row_offsets.size() else {"x0": 0.0}
				var dur_m := maxi(int(round((mb.position.x - float(ro_m["x0"])) / px_per_frame)), 1)
				music_dur_written.emit(_mus_drag, dur_m)
				_mus_drag = -1
			if _cc_drag >= 0:
				## 【m172】跨章落定=条目搬家（同章=实时写回已随 motion 发出）
				if _cc_drag_dst >= 0 and _cc_drag_dst != _cc_drag:
					var xt: float = _row_offsets[_cc_drag_dst]["x0"] if _cc_drag_dst < _row_offsets.size() else 0.0
					var lastx: float = _cc_drag_off
					var tick_src := -1
					for ccr in _cc_rects:
						if ccr["ri"] == _cc_drag and str(ccr["chara"]) == _cc_drag_chara and str(ccr["clip"]) == _cc_drag_clip and int(ccr["tick"]) == _cc_drag_tick:
							lastx = (ccr["rect"] as Rect2).position.x
							tick_src = int(ccr["tick"])
							break
					var tick_dst := maxi(int(round((lastx - xt) / (px_per_frame * ChapterData.TICK_FRAMES))), 0)
					cclip_moved_cross.emit(_cc_drag, _cc_drag_dst, _cc_drag_chara, _cc_drag_clip, tick_src, tick_dst)
					_cc_sel_ri = _cc_drag_dst
					_cc_sel_tick = tick_dst
				_cc_drag = -1
				_cc_drag_chara = ""
				_cc_drag_clip = ""
				_cc_drag_tick = -1
				_cc_drag_dst = -1
			if _cc_len_drag >= 0:
				if _cc_len_new > 0 and _cc_len_new != _cc_len_old:
					cclip_len_written.emit(_cc_len_drag, _cc_len_chara, _cc_len_clip, _cc_len_tick, _cc_len_new)
				_cc_len_drag = -1
				_cc_len_chara = ""
				_cc_len_clip = ""
				_cc_len_new = -1
			if _en_len_drag >= 0:
				var old_en := -1
				var found_en := false
				for cr10 in _clip_rects:
					if cr10["ri"] == _en_len_drag and str(cr10["name"]) == _en_len_name and int(cr10["tick"]) == _en_len_tick:
						old_en = int(cr10.get("len", -1))
						found_en = true
						break
				if found_en and _en_len_new > 0 and _en_len_new != old_en:
					entrance_len_written.emit(_en_len_drag, _en_len_name, _en_len_tick, _en_len_new)
				_en_len_drag = -1
				_en_len_name = ""
				_en_len_new = -1
			if _row_drag >= 0:
				## 【m175 作者令】缓冲：必须**完全拖到另一角色行带内**才对换位置
				## （双击抖动 2~5px=落回自身行=无效归位）
				var nm_d := str(_vrows[_row_drag]["name"])
				var tgt := -1
				for vi10 in _vrows.size():
					if vi10 == _row_drag or str(_vrows[vi10].get("kind")) != "chara":
						continue
					if _row_drag_y >= _lane_y(vi10) and _row_drag_y < _lane_y(vi10) + _lane_h:
						tgt = vi10
						break
				if tgt >= 0:
					var nm_t := str(_vrows[tgt]["name"])
					_row_order.erase(nm_d)
					_row_order.insert(_row_order.find(nm_t), nm_d) ## 对换=插到目标行之前
				_row_drag = -1
				_row_drag_y = -1.0
				_relayout()
				queue_redraw()
				return
			if _ch_drag >= 0:
				if _ch_drag_new != _ch_drag_old:
					chara_moved.emit(_ch_drag, _ch_drag_name, _ch_drag_seg, _ch_drag_old, _ch_drag_old_exit, _ch_drag_new)
				_ch_drag = -1
				_ch_drag_seg = -1
				_ch_drag_name = ""
			if _tg_drag >= 0:
				if _tg_drag_tick != _tg_drag_old:
					trig_moved.emit(_tg_drag, _tg_drag_scope, _tg_drag_idx, _tg_drag_old, maxi(_tg_drag_tick, 0))
				_tg_drag = -1
				_tg_drag_scope = ""
				_tg_drag_idx = -1
			if _bg_drag >= 0:
				if _bg_drag_tick != _bg_drag_old:
					bg_moved.emit(_bg_drag, _bg_drag_idx, _bg_drag_old, maxi(_bg_drag_tick, 0))
				_bg_drag = -1
				_bg_drag_idx = -1
	elif event is InputEventMouseMotion and _clip_drag >= 0:
		## 【m162⑥ 作者令】拖动实时渲染+实时修改播放时间（不再松开才落定）
		## +5 像素网格吸附（作者令）
		var mm6 := event as InputEventMouseMotion
		var snapped_x: float = round((mm6.position.x - float(_clip_drag_off)) / 5.0) * 5.0
		var old_tick := -1
		for cr in _clip_rects:
			if cr["ri"] == _clip_drag and cr["name"] == _clip_drag_name:
				var r: Rect2 = cr["rect"]
				r.position.x = snapped_x
				cr["rect"] = r
				old_tick = int(cr["tick"])
				break
		var x0r: float = _row_offsets[_clip_drag]["x0"] if _clip_drag < _row_offsets.size() else 0.0
		var nt := maxi(int(round((snapped_x - x0r) / (px_per_frame * ChapterData.TICK_FRAMES))), 0) ## 【m176】像素→tick
		if nt != old_tick:
			clip_moved.emit(_clip_drag, _clip_drag_name, old_tick, nt) ## 实时写回（编辑器 set_rows 同帧重算）
	elif event is InputEventMouseMotion and _cc_drag >= 0:
		## 【m171】角色片段拖动实时写回（同片段块语义——5px 视觉吸附）
		## 【m172 作者令】tick 磁吸弹幕事件帧（=10 帧强制）｜拖动不局限章节：
		## 鼠标进入其它章横带=块目视跟随（不写回），release 按目标章发跨章搬家
		var mm7 := event as InputEventMouseMotion
		var snapped7: float = round((mm7.position.x - float(_cc_drag_off)) / 5.0) * 5.0
		var old7 := -1
		var dst7 := _chapter_at_x(snapped7)
		for ccr in _cc_rects:
			if ccr["ri"] == _cc_drag and str(ccr["chara"]) == _cc_drag_chara and str(ccr["clip"]) == _cc_drag_clip and int(ccr["tick"]) == _cc_drag_tick:
				var r7: Rect2 = ccr["rect"]
				r7.position.x = snapped7
				ccr["rect"] = r7
				old7 = int(ccr["tick"])
				break
		if dst7 >= 0 and dst7 != _cc_drag:
			_cc_drag_dst = dst7 ## 跨章拖动中——只跟随视觉，release 落定
			queue_redraw()
			return
		_cc_drag_dst = -1
		var x07: float = _row_offsets[_cc_drag]["x0"] if _cc_drag < _row_offsets.size() else 0.0
		var nt7 := maxi(int(round((snapped7 - x07) / px_per_frame)), 0) ## 【m186】像素→帧（chara_clips@tick=帧——此前÷6=写回小 6 倍内核提前发射）
		if nt7 != old7:
			cclip_moved.emit(_cc_drag, _cc_drag_chara, _cc_drag_clip, old7, nt7)
	elif event is InputEventMouseMotion and _cc_len_drag >= 0:
		## 【m171】角色片段右缘拖长度（实时跟随——release 落定；【m172】上限=终止符自然长·事件帧锚定）
		var mm8 := event as InputEventMouseMotion
		var px_len := maxi(int(round((mm8.position.x - _cc_len_x0) / px_per_frame)), 1)
		_cc_len_new = clampi(px_len, 1, _cc_len_nat) ## 【m186】len=帧（≤终止符自然长帧）
		queue_redraw()
	elif event is InputEventMouseMotion and _en_len_drag >= 0:
		## 【m174】入场片段右缘拖裁（事件帧锚定·上限=终止符自然长）
		var mm10 := event as InputEventMouseMotion
		_en_len_new = clampi(maxi(int(round((mm10.position.x - _en_len_x0) / (px_per_frame * ChapterData.TICK_FRAMES))), 0), 1, _en_len_nat) ## len=tick
		queue_redraw()
	elif event is InputEventMouseMotion and _row_drag >= 0:
		## 【m174 作者令】行排序拖动实时跟随
		_row_drag_y = (event as InputEventMouseMotion).position.y
		queue_redraw()
	elif event is InputEventMouseMotion and _ch_drag >= 0:
		## 【m171】角色出场块拖动实时跟随（release 落定——出场/离场同平移）
		var mm9 := event as InputEventMouseMotion
		_ch_drag_new = maxi(_frame_at_x(mm9.position.x - _ch_drag_off), 0)
		queue_redraw()
	elif event is InputEventMouseMotion and _tg_drag >= 0:
		## 【m171】触发器旗拖动实时跟随
		_tg_drag_tick = _frame_at_x((event as InputEventMouseMotion).position.x)
		queue_redraw()
	elif event is InputEventMouseMotion and _bg_drag >= 0:
		## 【m171】背景换装块拖动实时跟随
		_bg_drag_tick = _frame_at_x((event as InputEventMouseMotion).position.x)
		queue_redraw()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		## 【m188 作者令】右键=按住实时拖动锚点定位，放开右键落定（空降单击升级三段式）
		var rbm := event as InputEventMouseButton
		_rt_anchor_drag = rbm.pressed
		set_anchor_frame(_frame_at_x(rbm.position.x))
		if not playing:
			set_playhead(anchor_frame)
			playhead_moved.emit(playhead_frame)
	elif event is InputEventMouseMotion and _rt_anchor_drag:
		## 右键按住拖动=锚点实时跟随（播放头不受鼠标控制——m155 A2 语义保留）
		set_anchor_frame(_frame_at_x((event as InputEventMouseMotion).position.x))
		if not playing:
			set_playhead(anchor_frame)
			playhead_moved.emit(playhead_frame)
	elif event is InputEventMouseMotion and _kf_drag >= 0:
		var mmk := event as InputEventMouseMotion
		var rok: Dictionary = _row_offsets[_kf_drag] if _kf_drag < _row_offsets.size() else {"x0": 0.0}
		_kf_drag_tick = maxi(int(round((mmk.position.x - float(rok["x0"])) / px_per_frame)), 0)
		queue_redraw()
	elif event is InputEventMouseMotion and _anim_drag >= 0: ## 【m191 点41】动画菱形拖动实时跟随
		var mma := event as InputEventMouseMotion
		var roa: Dictionary = _row_offsets[_anim_drag] if _anim_drag < _row_offsets.size() else {"x0": 0.0}
		_anim_drag_tick = maxi(int(round((mma.position.x - float(roa["x0"])) / px_per_frame)), 0)
		queue_redraw()
	elif event is InputEventMouseMotion and _mus_drag >= 0:
		var mm2 := event as InputEventMouseMotion
		var row_h: Dictionary = rows[_mus_drag]
		var ro_h: Dictionary = _row_offsets[_mus_drag] if _mus_drag < _row_offsets.size() else {"x0": 0.0}
		row_h["music_dur"] = str(maxi(int(round((mm2.position.x - float(ro_h["x0"])) / px_per_frame)), 1))
		queue_redraw()
	elif event is InputEventMouseMotion and _head_drag:
		var nf := _frame_at_x((event as InputEventMouseMotion).position.x)
		## 【m179 B5 二期 T-11 P0】拖楔形旗=写锚点（此前只 set_playhead——锚点不动，
		## 只有右键/顶部带能改）；播放头非播放态视觉跟随锚点
		if nf != anchor_frame:
			set_anchor_frame(nf)
		if not playing and nf != playhead_frame:
			set_playhead(nf)
			playhead_moved.emit(playhead_frame)
	elif event is InputEventMouseMotion and _mus_drag < 0 and _kf_drag < 0:
		## 【m152】音乐拖柄 hover 高亮
		var hh := _hit_mus_end((event as InputEventMouseMotion).position)
		if hh != _mus_hover:
			_mus_hover = hh
			queue_redraw()

func _moves_of(cell: String, chara_name: String) -> Array:
	## 【m154 #10】本章节 moves 中属于指定角色的关键帧 tick 列表
	## 【m198】按 base 匹配（实例标条目"名#2@tick"同归属——此前恒等比较漏实例标行）
	var out: Array = []
	for seg in cell.split(";", false):
		var s2 := seg.strip_edges()
		var ai := s2.find("@")
		var ci := s2.find(":")
		if ai < 0 or ci < 0 or ci < ai:
			continue
		var sn := s2.substr(0, ai).strip_edges()
		if str(ChapterData.split_chara_tag(sn)["base"]) != chara_name:
			continue
		out.append(int(s2.substr(ai + 1, ci - ai - 1).strip_edges()))
	return out

func _hit_kf(p: Vector2) -> Dictionary:
	## 菱形命中（±7px）——返回 {ri, name, tick} 或空（m171=按角色行 y 命中）
	for ro5 in _row_offsets:
		var ri: int = int(ro5["ri"])
		var row: Dictionary = rows[ri]
		var ro: Dictionary = ro5
		for seg in str(row.get("chars", "")).split(";", false):
			var parts2 := seg.split(":")
			if parts2.is_empty():
				continue
			var tg_k: Dictionary = ChapterData.split_chara_tag(str(parts2[0]).strip_edges())
			var cn := str(tg_k["tag"])
			var vi := _vrow_of_chara(cn)
			if vi < 0:
				continue
			var ly0 := _lane_y(vi)
			if p.y < ly0 - 8 or p.y > ly0 + _lane_h + 8:
				continue
			for mv in _moves_of(str(row.get("moves", "")), str(tg_k["base"])):
				var mx: float = float(ro["x0"]) + mv * px_per_frame
				var my := ly0 + _lane_h / 2.0
				if absf(p.x - mx) <= 7.0 and absf(p.y - my) <= 9.0:
					return {"ri": ri, "name": cn, "tick": mv}
	return {}

func _hit_trig(p: Vector2) -> Dictionary:
	## 楔形旗命中（±7px 竖带·行内；只命中可拖旗=条目含时间数字）
	for st in _trig_stamps:
		if not bool(st["drag"]):
			continue
		var vi := _vrow_kind_idx("trig")
		if vi < 0:
			return {}
		var ly := _lane_y(vi)
		if absf(p.x - float(st["x"])) <= 7.0 and p.y >= ly and p.y <= ly + _lane_h:
			return st
	return {}

func _hit_bg(p: Vector2) -> Dictionary:
	for bb in _bg_blocks:
		if (bb["rect"] as Rect2).has_point(p):
			return bb
	return {}

func _hit_cclen(p: Vector2) -> Dictionary:
	## 角色片段右缘 ±6px（块体命中之前判——先长度后拖动）
	for ccr in _cc_rects:
		var r: Rect2 = ccr["rect"]
		var ex := r.position.x + r.size.x
		if absf(p.x - ex) <= 6.0 and p.y >= r.position.y - 2.0 and p.y <= r.position.y + r.size.y + 2.0:
			return ccr
	return {}

func _hit_enlen(p: Vector2) -> Dictionary:
	## 【m174】入场片段右缘 ±6px（裁剪拖柄——块体命中之前判）
	for cr in _clip_rects:
		var r: Rect2 = cr["rect"]
		var ex := r.position.x + r.size.x
		if absf(p.x - ex) <= 6.0 and p.y >= r.position.y - 2.0 and p.y <= r.position.y + r.size.y + 2.0:
			return cr
	return {}

func _vrow_kind_idx(kind: String) -> int:
	for i in _vrows.size():
		if str(_vrows[i].get("kind")) == kind:
			return i
	return -1

func _hit_mus_end(p: Vector2) -> int:
	## 音乐条右缘 ±7px 命中（返回章节 ri；无音乐轨=-1）
	var vi := _vrow_kind_idx("music")
	if vi < 0:
		return -1
	var ly := _lane_y(vi)
	if p.y < ly or p.y > ly + _lane_h:
		return -1
	for ro4 in _row_offsets:
		var i: int = int(ro4["ri"])
		var row: Dictionary = rows[i]
		if str(row.get("music_track", "")) == "":
			continue
		var ro: Dictionary = ro4
		var mdur_s := str(row.get("music_dur", ""))
		var mus_w: float = (float(ro["x1"]) - float(ro["x0"])) if not (mdur_s != "" and mdur_s.is_valid_int()) else maxf(mdur_s.to_int() * px_per_frame, 12.0)
		var ex := float(ro["x0"]) + mus_w
		if absf(p.x - ex) <= 7.0:
			return i
	return -1

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _drop_active:
		_drop_active = false
		queue_redraw() ## 【m157】拖出清除落点预览

func _can_drop_data(pos: Vector2, data: Variant) -> bool:
	## 【m151 #6】素材库片段素材落点（章节横带内）——【m157】记录悬停=落点实时预览
	## 【m168 作者令】.thx 子文件（📥）也可拖入=并入工作集（全时间轴可落）
	if data is Dictionary and str((data as Dictionary).get("kind", "")) == "thx":
		_drop_hover = pos
		_drop_active = true
		_drop_ri = -1
		queue_redraw()
		return true
	## 【m169 作者纠正】角色素材拖入=该章 chars 出场条目（角色本身作为剪辑内容进入剪辑）
	if data is Dictionary and str((data as Dictionary).get("kind", "")) == "chara":
		for ro9 in _row_offsets:
			if pos.x >= float(ro9["x0"]) and pos.x <= float(ro9["x1"]):
				return true
		return false
	## 【m189 作者令】角色运动事件（独立资产）拖入=角色行 moves phy 编排条目
	if data is Dictionary and str((data as Dictionary).get("kind", "")) == "motion":
		for ro8 in _row_offsets:
			if pos.x >= float(ro8["x0"]) and pos.x <= float(ro8["x1"]):
				return true
		return false
	if not (data is Dictionary) or str((data as Dictionary).get("kind", "")) != "clip":
		_drop_active = false
		queue_redraw()
		return false
	_drop_hover = pos
	_drop_active = true
	_drop_ri = -1
	for ro0 in _row_offsets:
		if pos.x >= float(ro0["x0"]) and pos.x <= float(ro0["x1"]):
			_drop_ri = int(ro0["ri"])
	queue_redraw()
	for ro in _row_offsets:
		if pos.x >= float(ro["x0"]) and pos.x <= float(ro["x1"]):
			return true
	return false

func _drop_data(pos: Vector2, data: Variant) -> void:
	_drop_active = false
	queue_redraw() ## 【m157】落定清除落点预览
	## 【m168】.thx 子文件拖入=并入工作集（并入=全局动作，不落轨）
	if data is Dictionary and str((data as Dictionary).get("kind", "")) == "thx":
		thx_dropped.emit(str((data as Dictionary).get("path", "")))
		return
	## 【m189 作者令】角色运动事件拖入角色行=该角色 moves phy 编排条目（单个事件
	## 拖拽加入剪辑——运动=编排事件/剪辑中相当于关键帧）；【m193】目标角色=落点行
	## （pos.y 定位——此前恒写首个角色行=拖给 B 却编到 A）
	if data is Dictionary and str((data as Dictionary).get("kind", "")) == "motion":
		var drop_cn := ""
		var vi_m := _vrow_at_y(pos.y)
		if vi_m >= 0 and str(_vrows[vi_m].get("kind")) == "chara":
			drop_cn = str(_vrows[vi_m]["name"])
		for ro7 in _row_offsets:
			if pos.x >= float(ro7["x0"]) and pos.x <= float(ro7["x1"]):
				var tick_m := maxi(int(round((pos.x - float(ro7["x0"])) / px_per_frame)), 0)
				motion_dropped.emit(int(ro7["ri"]), str((data as Dictionary).get("name", "")), tick_m, drop_cn)
				return
		return
	## 【m169 作者纠正】角色拖入=出场条目（默认出场=落点 tick、不离场、出场位=场地中心）
	if data is Dictionary and str((data as Dictionary).get("kind", "")) == "chara":
		for ro9 in _row_offsets:
			if pos.x >= float(ro9["x0"]) and pos.x <= float(ro9["x1"]):
				var t9 := int(round((pos.x - float(ro9["x0"])) / px_per_frame))
				chara_dropped.emit(int(ro9["ri"]), str((data as Dictionary).get("name", "")), maxi(t9, 0))
				return
		return
	for ro10 in _row_offsets:
		var ri: int = int(ro10["ri"])
		if pos.x >= float(ro10["x0"]) and pos.x <= float(ro10["x1"]):
			var tick_rel := maxi(int(round((pos.x - float(ro10["x0"])) / px_per_frame)), 0)
			## 【m171 作者实现案"角色承接弹幕片段"】片段落在角色轨/片段子轨行=搭载
			## （chara_clips）；落在附加轨/其余=无主入场片段（entrance_clips）
			var vi := _vrow_at_y(pos.y)
			if vi >= 0:
				var vk := str(_vrows[vi].get("kind"))
				if vk == "chara":
					chara_clip_dropped.emit(ri, str(_vrows[vi]["name"]), str((data as Dictionary).get("name", "")), tick_rel)
					return
				if vk == "cclip":
					chara_clip_dropped.emit(ri, str(_vrows[vi]["chara"]), str((data as Dictionary).get("name", "")), tick_rel)
					return
			clip_dropped.emit(ri, str((data as Dictionary).get("name", "")), tick_rel)
			return
	clip_dropped.emit(-1, str((data as Dictionary).get("name", "")), 0)
