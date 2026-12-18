class_name ContentFS
extends RefCounted
## =============================================================
## 【m129 B1 ContentFS 底座（作者批复 20261129"直接方式 2，治本最重要"）】
## 【归属=kit 内核（挂载点无关——作者批复"全局游戏机制可保存在 exe 内部"）】
## kit standalone 编辑器/th75 双环境通用——编辑器写 content/ 是 B3 核心需求。
## 结构开放统一读取层：机制留 exe+pck，内容全部外置 content/（玩家可改/
## 删=回基线/更新不冲）。解析序（三源一序——外置优先）：
##   ① content/      exe 同级（导出环境）或项目根（开发环境）——唯一可写源
##   ② res://mods    包目录（文件级：.thx=zip 整体由 kit.load_thx 处理）
##   ③ user://mods   用户包目录
##   ④ res://        内置基线（pck/仓库——回落命中）
## 性能红线：只收口内容装载（启动期一次性）；弹幕热路径零读盘。
## 【批复落点】全部资源库外置（music/ 也外置——"给别人自由的创作和学习
## 空间"）；全局游戏机制可保存在 exe 内部（godot 搭载 GameKit 导出内容
## 的机制部分）；.gd 不随包执行=解析器部署侧编写封装进 exe（注册制——
## 中层弹幕脚本接口形态，另立批）。
## =============================================================
const CONTENT_DIR := "content"       ## 外置根（exe 同级/项目根下）
const MOD_DIRS := ["res://mods", "user://mods"] ## 与 game_globals.MOD_DIRS 对齐

static var _content_root := ""       ## 惰性发现缓存（"" =未探测）

## 【m204 探针隔离】官方数据写回守卫：探针语境（主场景在 res://Tests/ 下——th75 与
## kit 两仓的探针都放这里）禁止编辑器工作集写回官方表。根因：editor_closure_probe
## 自 m167 起每跑一次，经编辑器「变更即落盘／退出树兜底落盘」漏 2 条测试事件进作者
## 真实的 danmaku_event_regular.csv（至 20261216 累积 231 条）；多个探针并行时还会
## 互相读到半写状态的表（smoke_test 假失败）。非探针语境恒可写=作者正常使用不受
## 影响；探针确需验证写回链路时置 false。
static var probe_official_write_guard := true

static func is_probe_context() -> bool:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var cs := (ml as SceneTree).current_scene
		if cs != null:
			return cs.scene_file_path.begins_with("res://Tests/")
	return false

## 官方表写回是否放行（编辑器工作集→官方表的各写点入口先查）
static func official_write_allowed() -> bool:
	return not (probe_official_write_guard and is_probe_context())

## —— 外置根发现：导出环境=exe 同级 content/；开发环境=项目根 content/ ——
## —— 双环境语义（作者裁定 20261129"保存官方数据=保存项目原位"）——
## 开发环境：外置层=项目根本身（基线原位可写——编辑器写 gameAssetBase/
## 即"保存官方数据"，与运行时读同源=零分裂）；
## 发布环境：外置层=exe 同级 content/（玩家可改/删=回基线）。
static func content_root() -> String:
	if _content_root != "":
		return _content_root
	var exe_dir := ""
	var ep := OS.get_executable_path()
	if ep != "":
		exe_dir = ep.get_base_dir()
	if not OS.has_feature("editor") and exe_dir != "":
		_content_root = exe_dir.path_join(CONTENT_DIR)
	else:
		## 开发环境=项目根本身（res:// 全局化——基线原位=可写外置层）
		var res_global := ProjectSettings.globalize_path("res://")
		_content_root = res_global if res_global != "" else exe_dir.path_join(CONTENT_DIR)
	DirAccess.make_dir_recursive_absolute(_content_root)
	return _content_root

## —— 解析序（作者裁定③ 20261129：关卡覆盖最高——同一 danmaku1 在关卡内
## 有不同表达文本时优先关卡；音乐/片段/剪辑/弹幕材质等一律优先关卡——
## 防残缺 exe）：
##   ⓪ chapter_<当前章>/ 关卡覆盖层（content/chapter_<id>/<rel>）
##   ① content/<rel>
##   ② res://mods/<rel>
##   ③ user://mods/<rel>
##   ④ res://<rel> 内置基线
static var _chapter_id := "" ## 当前章（ChapterFlow 章启动 set/flow 完结清）

static func set_chapter_scope(id: String) -> void:
	_chapter_id = id ## 【m181 K-08】fix 并列组=逗号分隔多 id（resolve 逐 id 查——作用域并集非覆盖）

static func chapter_scope() -> String:
	return _chapter_id

static func resolve(rel: String) -> String:
	var rel2 := rel.trim_prefix("res://").trim_prefix("/")
	## ⓪ 关卡覆盖层（【m181 K-08】多 id 逐个查——fix 并列组全部成员的章目录可用）
	if _chapter_id != "":
		for cid in _chapter_id.split(",", false):
			var cp := content_root().path_join("chapter_" + cid.strip_edges()).path_join(rel2)
			if FileAccess.file_exists(cp):
				return cp
	## ① content/（外置——唯一可写来源；开发环境=基线原位）
	var p := content_root().path_join(rel2)
	if FileAccess.file_exists(p):
		return p
		## ①b thxe 包态（作者裁定：导出 thxe 放游戏 exe 同级直接读取——引用态
		## （散装）与压缩包态（thxe）都可用；与 content/ 同存冲突时默认序=
		## 散装 content/ 优先（玩家改可覆盖发行包）——可调）
		## 【m158→m164 A9①】public.thxe 哨兵（只检一次；损坏或被关卡包 role=level 覆写即响亮报错）
		_ensure_public_sentinel()
		## 【m164 A9①】关卡包优先覆盖自己独有内容，未命中再回落 public.thxe 铺底共用
		for zp in _thxe_files():
			if str(zp.get("name", "")).to_lower() != "public.thxe" and _zip_has(zp, rel2):
				return _zip_member(zp, rel2)
		for zp in _thxe_files():
			if str(zp.get("name", "")).to_lower() == "public.thxe" and _zip_has(zp, rel2):
				return _zip_member(zp, rel2)
	## ② res://mods（包目录）
	if FileAccess.file_exists("res://mods/" + rel2):
		return "res://mods/" + rel2
	## ③ user://mods（用户包目录）
	if FileAccess.file_exists("user://mods/" + rel2):
		return "user://mods/" + rel2
	## ④ 内置基线（res://）
	if FileAccess.file_exists("res://" + rel2):
		return "res://" + rel2
	return ""

## 强回落路径：外置命中返回实际路径；未命中返回原 res:// 相对路径
## （运行时读点收口用——FileAccess/load 均可消费；探针环境缺文件仍走原语义）
## 【m129c】thxe 命中→解包成员到 user:// 缓存（load()/FileAccess 全兼容——
## thxe 包态对游戏完全透明）
static func rpath(rel: String) -> String:
	var p := resolve(rel)
	if p == "":
		return rel if rel.begins_with("res://") else "res://" + rel.trim_prefix("/")
	if p.begins_with("thxe://"):
		var cache := "user://content_cache/" + p.trim_prefix("thxe://")
		if not FileAccess.file_exists(cache):
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(cache.get_base_dir()))
			var f := FileAccess.open(cache, FileAccess.WRITE)
			if f != null:
				f.store_buffer(_read_thxe_member(p))
				f.close()
		return ProjectSettings.globalize_path(cache)
	return p

## —— thxe 包态（exe 同级 *.thxe——ZIPReader 惰性驻留）——
static var _thxe_cache: Array = [] ## [{path, zr, name}]（zr=ZIPReader 已开）
static var _public_checked := false

static func check_public_integrity(pub_path: String) -> String:
	## 校验 public.thxe 合法性（空串=通过；非空=告警消息——探针与启动哨兵共用）
	if not FileAccess.file_exists(pub_path):
		return ""
	var zr := ZIPReader.new()
	if zr.open(pub_path) != OK:
		return "共用数据包 public.thxe 损坏或不可读——请恢复该文件或将冲突关卡包改名（public 为保留名）"
	var err_msg := ""
	if zr.get_files().has("manifest.json"):
		var txt := zr.read_file("manifest.json").get_string_from_utf8()
		var v: Variant = JSON.parse_string(txt)
		if v is Dictionary and str((v as Dictionary).get("role", "")) == "level":
			err_msg = "共用数据包 public.thxe 被关卡包覆盖（role=level）——启动前必须将冲突文件改名并恢复 public.thxe"
	zr.close()
	return err_msg

static func _ensure_public_sentinel() -> void:
	if _public_checked:
		return
	_public_checked = true
	for zp in _thxe_files():
		if str(zp.get("name", "")).to_lower() == "public.thxe":
			var msg := check_public_integrity(str(zp.get("path", "")))
			if msg != "":
				push_error("[ContentFS] ⚠ " + msg)
			break

static func _thxe_files() -> Array:
	if not _thxe_cache.is_empty():
		return _thxe_cache
	var exe_dir := OS.get_executable_path().get_base_dir()
	var d := DirAccess.open(exe_dir)
	if d == null:
		return _thxe_cache
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		if f.to_lower().ends_with(".thxe"):
			var zr := ZIPReader.new()
			if zr.open(exe_dir.path_join(f)) == OK:
				_thxe_cache.append({"path": exe_dir.path_join(f), "zr": zr, "name": f})
		f = d.get_next()
	return _thxe_cache

static func _zip_has(zp: Dictionary, rel2: String) -> bool:
	var zr: ZIPReader = zp["zr"]
	var files := zr.get_files()
	return files.has(rel2) or files.has(rel2 + "/")

static func _zip_member(zp: Dictionary, rel2: String) -> String:
	return "thxe://" + zp["name"] + "/" + rel2 ## 虚拟路径标记（read_* 识别）

static func _read_thxe_member(vpath: String) -> PackedByteArray:
	var rest := vpath.trim_prefix("thxe://")
	var slash := rest.find("/")
	var name := rest.substr(0, slash)
	var member := rest.substr(slash + 1)
	for zp in _thxe_files():
		if zp["name"] == name:
			return (zp["zr"] as ZIPReader).read_file(member)
	return PackedByteArray()

static func exists(rel: String) -> bool:
	return resolve(rel) != ""

static func read_bytes(rel: String) -> PackedByteArray:
	var p := resolve(rel)
	if p == "":
		return PackedByteArray()
	if p.begins_with("thxe://"):
		return _read_thxe_member(p)
	return FileAccess.get_file_as_bytes(p)

static func read_text(rel: String) -> String:
	var p := resolve(rel)
	if p == "":
		return ""
	if p.begins_with("thxe://"):
		return _read_thxe_member(p).get_string_from_utf8()
	return FileAccess.get_file_as_string(p)

## —— 纹理装载：res://（pck 重映射/编辑器导入管线）先 load()；外置全局路径
## （content//thxe 缓存/user 目录的裸 png/bmp）导出模板无导入管线 load() 返回
## null → Image.load_from_file 兜底（rpath/thxe 缓存全局路径全兼容）【m129e】
## 【m204 贴图幂等】全局路径落在工程 res:// 树内（开发环境 content_root=项目根
## ——m129c 基线原位，内置文件全解析成磁盘绝对路径）且源文件已导入 → 还原成
## res:// 路径 load()：与导出环境同一条路（ResourceLoader 缓存=同文件同实例）。
## 旧实现在此逐次磁盘解码+新建 ImageTexture——每颗弹一张（DDM 纹理槽 254 个被
## 同一材质灌满后回落圆盘兜底／渲染分组逐弹一组／MultiMesh 缓存只增不减）。
static func load_texture(p: String) -> Texture2D:
	if p == "":
		return null
	var tex: Texture2D = null
	if p.begins_with("res://") or p.begins_with("user://"):
		tex = load(p)
	if tex != null:
		return tex
	var res_p := _abs_in_project_to_res(p)
	if res_p != "" and ResourceLoader.exists(res_p, "Texture2D"):
		tex = load(res_p)
		if tex != null:
			return tex
	var abs := p if p.is_absolute_path() else ProjectSettings.globalize_path(p)
	if abs != "" and FileAccess.file_exists(abs):
			var img := Image.load_from_file(abs)
			if img != null:
				tex = ImageTexture.create_from_image(img)
	return tex

## 全局路径 → 工程内对应的 res:// 路径（非绝对路径/不在 res:// 树内=空串）。
## 【m204 贴图幂等】盘符与大小写不敏感比较；相对段保留磁盘实际大小写。
static func _abs_in_project_to_res(p: String) -> String:
	if not p.is_absolute_path():
		return ""
	var root := ProjectSettings.globalize_path("res://")
	if root == "":
		return ""
	var a := p.replace("\\", "/")
	var r := root.replace("\\", "/")
	if not a.to_lower().begins_with(r.to_lower()):
		return ""
	return "res://" + a.substr(r.length())

## —— 字体装载（【m206】display 的「字体」形参——新二 L1159："字体是你的 thxp/thxe 绑定或
## 包含的字体，系统字体带前缀 os-，例如 os-simsun，注意版权问题"）——
##   "os-<字体族名>"=系统字体（OS.get_system_font_path——4.7.2 实测的 API 名；find_system_font 不存在）；其余=内容根下的字体：带扩展名按路径/名找
##   （无目录时再试 fonts/），不带扩展名依次试 <名>.ttf/.otf/.fnt（含 fonts/ 前缀）；
##   res:// 树内走 load()（导入资源=同文件同实例）；thxe/外置=读字节装进 FontFile。
##   结果按名缓存；找不到返回 null（调用方回退默认字体并提示）。
const FONT_EXTS := ["ttf", "otf", "ttc", "woff", "woff2", "fnt"]
static var _font_cache: Dictionary = {} ## 名 → Font（false=已找过、没有）

static func load_font(spec: String) -> Font:
	var key := spec.strip_edges()
	if key == "":
		return null
	if _font_cache.has(key):
		var got: Variant = _font_cache[key]
		return got if got is Font else null
	var f: Font = null
	if key.to_lower().begins_with("os-"):
		var fam := key.substr(3).strip_edges()
		var path := OS.get_system_font_path(fam) if fam != "" else ""
		if path != "":
			var ff := FontFile.new()
			if ff.load_dynamic_font(path) == OK:
				f = ff
	else:
		f = _load_pack_font(key)
	_font_cache[key] = f if f != null else false
	return f

static func _load_pack_font(name_or_path: String) -> Font:
	var cands: PackedStringArray = PackedStringArray()
	if name_or_path.to_lower().get_extension() in FONT_EXTS:
		cands.append(name_or_path)
		if not name_or_path.contains("/"):
			for d in ["fonts/", "font/"]:
				cands.append(d + name_or_path)
	for ext in ["ttf", "otf", "fnt"]:
		for pre in ["", "fonts/", "font/"]:
			cands.append(pre + name_or_path + "." + ext)
	for c in cands:
		if c == "" or not exists(c):
			continue
		var p := resolve(c)
		var res_p := _abs_in_project_to_res(p) if p.is_absolute_path() else (p if p.begins_with("res://") or p.begins_with("user://") else "")
		if res_p != "" and ResourceLoader.exists(res_p, "Font"):
			var rf: Variant = load(res_p)
			if rf is Font:
				return rf
		var bytes := read_bytes(c)
		if bytes.is_empty():
			continue
		var ff := FontFile.new()
		if c.get_extension().to_lower() == "fnt":
			var abs := rpath(c)
			if FileAccess.file_exists(abs) and ff.load_bitmap_font(abs) == OK:
				return ff
			continue
		ff.data = bytes
		return ff
	return null

## —— 写：只落 content/（可写目标唯一——玩家侧/编辑器侧同一出口）——
static func write(rel: String, data: PackedByteArray) -> bool:
	var p := content_root().path_join(rel.trim_prefix("res://").trim_prefix("/"))
	DirAccess.make_dir_recursive_absolute(p.get_base_dir())
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		push_warning("[ContentFS] 写失败：%s" % p)
		return false
	f.store_buffer(data)
	f.close()
	return true

static func write_text(rel: String, text: String) -> bool:
	return write(rel, text.to_utf8_buffer())

static func write_json(rel: String, data: Dictionary) -> bool:
	return write_text(rel, JSON.stringify(data, "  "))

## —— 目录列举：外置优先合并内置（玩家新加素材进列表——豆包改造点③）——
## 返回文件名列表（去重排序）；sub=true 时带相对子路径
## 【m129d】①b thxe 包态成员纳入列举（整树 thxe 的内容可列举——编辑器
## 下拉/材质扫描同源）；④ pck v4 重映射语义补正：导出 pck 原始表不含
## 导入资源本体（只剩 .import 侧车，load() 走重映射可用）——侧车剥壳补名
static func list_dir(rel: String, sub: bool = false) -> PackedStringArray:
	var rel2 := rel.trim_prefix("res://").trim_prefix("/")
	var out := {}
	## ① content/
	var d := DirAccess.open(content_root().path_join(rel2))
	if d != null:
		d.list_dir_begin()
		var f := d.get_next()
		while f != "":
			if not d.current_is_dir() and not f.begins_with("."):
				out[f] = true
			f = d.get_next()
	## ①b thxe 包态成员（前缀命中——直属文件，zip 目录项跳过）
	for zp in _thxe_files():
		var prefix := rel2 + "/"
		for m in (zp["zr"] as ZIPReader).get_files():
			if m.begins_with(prefix) and not m.ends_with("/"):
				var nm: String = m.substr(prefix.length())
				if not nm.contains("/"):
					out[nm] = true
	## ②③ mods 目录（文件级直列——zip 包不展开，.thx 由 kit 链处理）
	for md in MOD_DIRS:
		var d2 := DirAccess.open(md + "/" + rel2)
		if d2 != null:
			d2.list_dir_begin()
			var f2 := d2.get_next()
			while f2 != "":
				if not d2.current_is_dir() and not f2.begins_with("."):
					out[f2] = true
				f2 = d2.get_next()
	## ④ 内置（res:// 列举——导出 pck 内可列）
	var d3 := DirAccess.open("res://" + rel2)
	if d3 != null:
		d3.list_dir_begin()
		var f3 := d3.get_next()
		while f3 != "":
			if not d3.current_is_dir() and not f3.begins_with("."):
				out[f3] = true
			f3 = d3.get_next()
	## 【m129d】.import 侧车剥壳补名（pck 原始表只见侧车；真实文件存在的
	## 环境=同名去重零增量；resolve/load 走重映射消费补名路径）；侧车/.uid
	## 元数据本体不入结果（内容语义列表——编辑器下拉不出现元数据噪声）
	var extra := {}
	var rm := []
	for nm in out:
		if nm.ends_with(".import"):
			extra[nm.trim_suffix(".import")] = true
			rm.append(nm)
		elif nm.ends_with(".uid"):
			rm.append(nm)
	for r in rm:
		out.erase(r)
	out.merge(extra)
	var arr := out.keys()
	arr.sort()
	var packed := PackedStringArray()
	if sub:
		for a in arr:
			packed.append(rel2.path_join(a))
	else:
		for a in arr:
			packed.append(a)
	return packed

## —— 首启模板解压（作者裁定"自动解压模板与空文件夹，方便玩家导入"）——
## 部署侧统一导出产物 content_default.zip 放 exe 同级；首启检测 content/
## 为空（无 .keep 标记）且 zip 存在 → 解压为 content/（玩家改动零——只在
## 空态触发；此后玩家自由改）
static func ensure_template() -> void:
	var root := content_root()
	var keep := root.path_join(".keep")
	if FileAccess.file_exists(keep):
		return ## 已初始化（标记文件=部署侧导出产物常含）
	var exe_dir := OS.get_executable_path().get_base_dir()
	var tpl := exe_dir.path_join("content_default.zip")
	if not FileAccess.file_exists(tpl):
		return ## 无模板（开发环境/未打包）——静默
	var zr := ZIPReader.new()
	if zr.open(tpl) != OK:
		push_warning("[ContentFS] 模板 zip 打开失败：%s" % tpl)
		return
	var n := 0
	for fp in zr.get_files():
		if fp.ends_with("/"):
			DirAccess.make_dir_recursive_absolute(root.path_join(fp))
			continue
		var dst := root.path_join(fp)
		DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
		var f := FileAccess.open(dst, FileAccess.WRITE)
		if f != null:
			f.store_buffer(zr.read_file(fp))
			f.close()
			n += 1
	zr.close()
	var fk := FileAccess.open(keep, FileAccess.WRITE)
	if fk != null:
		fk.store_string("initialized")
		fk.close()
	print("[ContentFS] 模板解压完成：%d 文件 → %s" % [n, root])

## —— 外置可写性（编辑器 _is_project_env 新判据——豆包改造点②）——
## 语义变化：发布环境 content/ 可写=真（按钮不再隐藏）；开发环境恒真
static func content_writable() -> bool:
	var probe := content_root().path_join(".write_test")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f != null:
		f.close()
		DirAccess.remove_absolute(probe)
		return true
	return false
