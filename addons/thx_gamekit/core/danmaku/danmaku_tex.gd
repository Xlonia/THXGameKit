@tool
class_name DanmakuTex
extends RefCounted
## =============================================================
## 弹幕材质解析器 —— 事件参数 texture（材质名）→ Texture2D
## 材质名约定：不带扩展名的文件名（如 tama0、lasermidpx2）
## 解析优先级：
##   ① 编辑器/运行时从 .thx 的 texture/ 导入的材质（内存缓存，由编辑器注入）
##   ② 官方材质库 res://gameAssetBase/shooting/danmaku16pxs/（大小写不敏感扫描）
##   ③ 兜底程序化白圆（保证缺材质时游戏不崩、编辑器预览可见）
## 官方材质规范（照抄文档）：
##   尽量体现灰度、尺寸为 2 的次方数、弹幕（若有）方向朝右；
##   普通弹幕多为 16×16，特别弹幕 32×32 / 64×64，最大可至 128/256。
## =============================================================

## 运行时材质缓存：材质名 -> Texture2D（.thx 导入的优先放这里）
static var runtime_cache: Dictionary = {}

static var _official_index: Dictionary = {} ## 材质名(小写) -> res:// 绝对路径
static var _official_scanned := false
static var DATA_BASE := "" ## 【内核化】材质根目录本身（danmaku16pxs）；由 THXKit 推送（宿主可覆盖）
static var _warned_missing: Dictionary = {} ## 缺材质一次性告警（诊断"白圆弹幕"）
## 【m204 贴图幂等】已解析材质记忆：材质名(小写) → Texture2D。同一扫描代内同材质
## 恒返回同一实例——弹幕渲染分组/DDM 纹理槽/MultiMesh 缓存都以贴图对象为键
## （battle_arena draw_bullet_mm/_ddm_tex_slot），逐弹独立实例=分组退化+槽表灌满。
## runtime_cache（.thx 导入）仍最优先；invalidate_scan() 一并清。
static var _resolved: Dictionary = {}

static func resolve(name: String) -> Texture2D:
	var key := name.strip_edges()
	if runtime_cache.has(key):
		return runtime_cache[key]
	var k := key.to_lower()
	if _resolved.has(k):
		return _resolved[k]
	var tex: Texture2D = _fallback() if key.is_empty() else _resolve_uncached(key)
	_resolved[k] = tex
	return tex

## 不带记忆的解析（只由 resolve 调一次/材质/扫描代）
static func _resolve_uncached(key: String) -> Texture2D:
	_scan_official_once()
	if _official_index.has(key.to_lower()):
		## 【m129e】load_texture（content//thxe 全局路径导出环境可装载）
		var tex := ContentFS.load_texture(_official_index[key.to_lower()])
		if tex is Texture2D:
			return tex
	## 走到兜底=材质缺失：一次性告警（作者批复 2026-10-01：测试中弹幕显示为
	## 纯色圆，需确认是否真的用上了材质——缺材质时白圆兜底会盖住真相）
	if not _warned_missing.has(key):
		_warned_missing[key] = true
		push_warning("[DanmakuTex] 材质「%s」未找到（官方库/mod 均无）→ 使用白圆兜底" % key)
	return _fallback()

## 官方库一次性扫描（大小写不敏感索引；.PNG/.png 均收）
## 【m129d ContentFS 收口】pck v4 重映射语义下 res:// 原始表不含导入资源
## 本体（只剩 .import 侧车）——DirAccess 直扫在导出环境漏材质（11300021
## 实锤 tama0 未找到）。改走 ContentFS.list_dir（content/+thxe/mods/res://
## 合并+侧车剥壳补名）；resolve→load 走重映射，补名路径在导出环境可用。
static func _scan_official_once() -> void:
	if _official_scanned:
		return
	_official_scanned = true
	## 【扫描分层 20261112】内核默认 → 宿主 DATA_BASE → 硬编码兜底 →
	## 用户目录（最后=最优先）。后扫者覆盖同名。
	var main_loop := Engine.get_main_loop()
	var kit_node: Node = null
	if main_loop != null and main_loop.root.has_node("THXKit"):
		kit_node = main_loop.root.get_node("THXKit")
	var rels: Array = []
	if kit_node != null:
		var kd: String = (kit_node as Node).DATA_DIR
		if kd.begins_with("res://"):
			rels.append(kd.trim_prefix("res://").path_join("textures/danmaku16pxs")) ## 内核默认
	if DATA_BASE != "" and DATA_BASE.begins_with("res://"):
		rels.append(DATA_BASE.trim_prefix("res://")) ## 宿主（游戏本体数据覆盖内核）
	rels.append("gameAssetBase/shooting/danmaku16pxs") ## 硬编码兜底（th75 官方库）
	for rel in rels:
		for f in ContentFS.list_dir(rel):
			var lower := f.to_lower()
			if lower.ends_with(".png") or lower.ends_with(".bmp") or lower.ends_with(".cur") or lower.ends_with(".ico"):
				_official_index[f.get_basename().to_lower()] = ContentFS.rpath(rel.path_join(f))
	if kit_node != null:
		for scan_dir in (kit_node as Node).content_user_dirs("danmaku_tex"):
			var dir := DirAccess.open(scan_dir)
			if dir == null:
				continue
			dir.list_dir_begin()
			var f2 := dir.get_next()
			while f2 != "":
				if not f2.ends_with(".import"):
					var lower2 := f2.to_lower()
					if lower2.ends_with(".png") or lower2.ends_with(".bmp") or lower2.ends_with(".cur") or lower2.ends_with(".ico"):
						_official_index[f2.get_basename().to_lower()] = scan_dir.path_join(f2)
				f2 = dir.get_next()
			dir.list_dir_end()

## 【标题画面-选项 20261112】内容文件夹变更后重扫（下次 resolve 触发）
static func invalidate_scan() -> void:
	_official_scanned = false
	_official_index.clear()
	_resolved.clear() ## 【m204】已解析材质记忆随扫描代一并作废（内容文件夹变更后重取）

## 【编辑器 opt_tex 20261112】全部可用材质名（扫描索引+运行时缓存 dedupe）——
## 旧实现硬编码 gameAssetBase 目录：裸本体目录不存在=下拉永远空（判定盒
## 显示故障根因之一）；现走与 resolve 同源的扫描索引（含用户内容文件夹）
static func list_names() -> Array[String]:
	_scan_official_once()
	var out: Array[String] = []
	for k in _official_index:
		out.append(_official_index[k].get_file().get_basename())
	for k in runtime_cache:
		if not out.has(k):
			out.append(k)
	out.sort()
	return out

## 兜底材质：8×8 白圆（缺材质时不至于看不见弹幕）
static func _fallback() -> Texture2D:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	var c := img.get_size() / 2.0
	for y in 8:
		for x in 8:
			if Vector2(x, y).distance_to(c) <= 3.5:
				img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)

## 从字节流装载材质（.thx 的 texture/ 文件夹用），失败返回 null
static func load_from_bytes(name: String, bytes: PackedByteArray) -> bool:
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		return false
	runtime_cache[name] = ImageTexture.create_from_image(img)
	return true

## 材质原始尺寸的一半（弹幕判定半径估算用；无材质按 8px）
static func half_size(tex: Texture2D) -> float:
	if tex == null:
		return 4.0
	return maxf(tex.get_size().x, tex.get_size().y) / 2.0
