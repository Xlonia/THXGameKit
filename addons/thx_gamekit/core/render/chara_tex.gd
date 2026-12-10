@tool
class_name CharaTex
extends RefCounted
## =============================================================
## 角色贴图装载（0.0.9·20261109）：res://addons/thx_gamekit/data/textures/chars/<名>.PNG
## 【作者要求（本轮三项留档之一）】
##   ①本版=精灵图集 PNG 支持+默认循环播放：
##     横条带（宽=短边整数倍）或竖条带按短边切帧；方形图=单帧。
##     播放≈8 帧/秒循环（实体相位错开）。完整动画帧表（各行各动作）
##     待作者图集完成后验证——"用户在此处要求精灵图集+循环播放，
##     其在后续版本有跟进时作为参考"（0.0.9）。
##   ②【后续版本参考（作者 20261109 要求）】弹幕编辑器的角色设置中
##     设置贴图并支持预览——本版先做目录约定装载，编辑器 UI 随后跟进。
## =============================================================
static var _cache: Dictionary = {}    ## key -> Dictionary(tex/frames/fw/fh/horiz) 或 {}=无
static var _dir_scanned := false
static var DATA_BASE := "" ## 【内核化】由 THXKit 推送（宿主可覆盖）
static var _stem_map: Dictionary = {} ## 小写文件名主干 -> 路径

static func _scan_dir() -> void:
	if _dir_scanned:
		return
	_dir_scanned = true
	## 【0.0.9·挂载点无关+用户文件夹】扫描分层 20261112：内核默认 →
	## 宿主 DATA_BASE → 用户目录（后扫者覆盖同名=用户最优先）。
	## 旧版宿主在前、content_scan_dirs（含内核默认）在后=内核自带文件
	## 覆盖宿主（晚汐贴图被内核同名占位图抢注→submodule 内 PNG 宿主
	## 导入库加载失败→反而缺图）
	var dirs: Array = []
	var main_loop := Engine.get_main_loop()
	var kit_node: Node = null
	if main_loop != null and main_loop.root.has_node("THXKit"):
		kit_node = main_loop.root.get_node("THXKit")
	if kit_node != null:
		dirs.append((kit_node as Node).DATA_DIR.path_join("textures/chars")) ## 内核默认
	if DATA_BASE != "":
		dirs.append(DATA_BASE) ## 宿主（游戏本体数据覆盖内核）
	if kit_node != null:
		dirs.append_array((kit_node as Node).content_user_dirs("chara_tex")) ## 用户最优先
	for scan_dir in dirs:
		## 【m129e】res:// 域走 ContentFS.list_dir（导出 pck 原始表只有 .import
		## 侧车，DirAccess.get_files 直扫漏全=角色贴图缺失根因）；OS 目录
		## （用户内容文件夹）保持直扫
		if scan_dir.begins_with("res://"):
			var rel: String = scan_dir.trim_prefix("res://")
			for f in ContentFS.list_dir(rel):
				if f.to_lower().ends_with(".png"):
					_stem_map[f.get_basename().to_lower()] = ContentFS.rpath(rel.path_join(f))
			continue
		var dir := DirAccess.open(scan_dir)
		if dir == null:
			continue
		for f in dir.get_files():
			if f.to_lower().ends_with(".png") and not f.ends_with(".import"):
				_stem_map[f.get_basename().to_lower()] = scan_dir.path_join(f)

## 【编辑器导入/清除路径】角色贴图目录本身
static func chars_dir() -> String:
	return DATA_BASE if DATA_BASE != "" else "res://addons/thx_gamekit/data/textures/chars"

## 名字→文件主干：全名 → 去尾部 A/B → 中文名
static func _resolve(name_key: String, name_zh: String) -> String:
	if _stem_map.is_empty():
		_scan_dir()
	if _stem_map.is_empty():
		return ""
	var cands := [name_key.to_lower()]
	if name_key.length() > 3 and (name_key.ends_with("A") or name_key.ends_with("B")):
		cands.append(name_key.substr(0, name_key.length() - 1).to_lower())
	cands.append(name_zh.to_lower())
	for c in cands:
		if _stem_map.has(c):
			return _stem_map[c]
	return ""

## 取角色贴图（含图集切帧信息；无文件返回空 Dictionary）
static func get_chara(name_key: String, name_zh: String = "") -> Dictionary:
	var key := name_key + "|" + name_zh
	if _cache.has(key):
		return _cache[key]
	var out := {}
	var path := _resolve(name_key, name_zh)
	if path != "":
		## 【m129e】load_texture（content//thxe/user 全局路径导出环境可装载）
		var tex: Texture2D = ContentFS.load_texture(path)
		if tex != null:
			var w := tex.get_width()
			var h := tex.get_height()
			var frames := 1
			var fw := w
			var fh := h
			var horiz := true
			if w > h and w % h == 0:      ## 横条带：帧=短边正方形
				frames = w / h
				fw = h
			elif h > w and h % w == 0:    ## 竖条带
				frames = h / w
				fh = w
				horiz = false
			out = {"tex": tex, "frames": frames, "fw": fw, "fh": fh, "horiz": horiz}
	_cache[key] = out
	return out

## 帧区域（frame_i：0..frames-1）
## 【编辑器贴图设定用】变更（导入/清除）后失效该角色缓存（下帧重读文件）
static func invalidate(name_key: String, name_zh: String = "") -> void:
	_cache.erase(name_key + "|" + name_zh)
	_cache.erase(name_key + "|" + name_key) ## name_zh 兜底同键

## 【m183 D-04 贴图消费面】多图集解析（动画剪辑 sheet 名→textures/chars/<名>.PNG
## 同目录约定——策划案"允许一个章节使用多个精灵图集做剪辑"）；空名/未命中=空
## Dictionary（渲染侧回落本体图集）
static func get_sheet(sheet_name: String) -> Dictionary:
	var nm := sheet_name.strip_edges()
	if nm == "":
		return {}
	return get_chara(nm, "")

## 【m183 D-04】动画剪辑帧计算（渲染循环消费——纯函数·探针可测）。
## ov=anim 覆写态（char_anim 信号写——arena _ch_char_anim）：
##   {}=默认循环（~8fps 相位错开）
##   lock：定格 lock_frame（-1=回落默认）
##   play：从 frame0 以 fps 前进·播至末帧定格（结束/结束符=下一动画中断）
##   loop/rate：wrapi 循环（rate 从 carry=上一态继承帧位续播新率）
static func anim_frame(ov: Dictionary, frames: int, now_f: int, id_salt: int) -> int:
	var n := maxi(frames, 1)
	var dflt := (now_f / 8 + id_salt % 64) % n
	if ov.is_empty():
		return dflt
	var ty := str(ov.get("type", "play"))
	if ty == "lock":
		var lk := int(ov.get("lock_frame", -1))
		return lk if (lk >= 0 and lk < n) else dflt
	var fps := float(ov.get("fps", -1.0))
	if fps <= 0.0:
		return dflt
	var el := now_f - int(ov.get("start_frame", now_f))
	var base := int(ov.get("carry", ov.get("frame0", 0)))
	var raw := base + int(float(el) * fps / 60.0)
	if ty == "play":
		return clampi(raw, 0, n - 1)
	return wrapi(raw, 0, n)

## 【标题画面-选项 20261112】内容文件夹变更后整体重扫（下次 get_chara 触发）
static func invalidate_all() -> void:
	_dir_scanned = false
	_stem_map.clear()
	_cache.clear()

static func frame_region(c: Dictionary, frame_i: int) -> Rect2:
	var n: int = c["frames"]
	var fi := wrapi(frame_i, 0, n)
	if c["horiz"]:
		return Rect2(fi * c["fw"], 0, c["fw"], c["fh"])
	return Rect2(0, fi * c["fw"], c["fw"], c["fh"])
