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

## —— 外置根发现：导出环境=exe 同级 content/；开发环境=项目根 content/ ——
static func content_root() -> String:
	if _content_root != "":
		return _content_root
	var exe_dir := ""
	var ep := OS.get_executable_path()
	if ep != "":
		exe_dir = ep.get_base_dir()
	## 导出环境判据：exe 同级放 content/（便携 zip 布局）；开发环境
	## （编辑器/工程内运行）=res:// 可写，项目根即 res://.. 的真实目录
	if not OS.has_feature("editor") and exe_dir != "":
		_content_root = exe_dir.path_join(CONTENT_DIR)
	else:
		var res_global := ProjectSettings.globalize_path("res://")
		_content_root = res_global.path_join(CONTENT_DIR) if res_global != "" else exe_dir.path_join(CONTENT_DIR)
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
	_chapter_id = id

static func chapter_scope() -> String:
	return _chapter_id

static func resolve(rel: String) -> String:
	var rel2 := rel.trim_prefix("res://").trim_prefix("/")
	## ⓪ 关卡覆盖层
	if _chapter_id != "":
		var cp := content_root().path_join("chapter_" + _chapter_id).path_join(rel2)
		if FileAccess.file_exists(cp):
			return cp
	## ① content/（外置——唯一可写来源）
	var p := content_root().path_join(rel2)
	if FileAccess.file_exists(p):
		return p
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
static func rpath(rel: String) -> String:
	var p := resolve(rel)
	if p != "":
		return p
	return rel if rel.begins_with("res://") else "res://" + rel.trim_prefix("/")

static func exists(rel: String) -> bool:
	return resolve(rel) != ""

static func read_bytes(rel: String) -> PackedByteArray:
	var p := resolve(rel)
	if p == "":
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(p)

static func read_text(rel: String) -> String:
	var p := resolve(rel)
	if p == "":
		return ""
	return FileAccess.get_file_as_string(p)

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
