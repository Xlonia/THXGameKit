extends VBoxContainer
## =============================================================
## drop_wrap —— v2 通用拖放落点（m151 验收#6）
## accept_kind 匹配拖数据 {"kind": ...} 时接受；data_dropped 信号供编辑器
## 分派写入（dm→片段序列 add_event / clip→章节 entrance_clips@0）。
## 用途：片段详情（弹幕事件拖入）/章节检查器片段落点区。
## 无 class_name（编辑器自定位挂接）。
## =============================================================
signal data_dropped(payload: Dictionary)

var accept_kind := ""
var hint := "" ## 空态提示（draw 内右下角）

func _can_drop_data(_pos: Vector2, data: Variant) -> bool:
	return data is Dictionary and str((data as Dictionary).get("kind", "")) == accept_kind

func _drop_data(_pos: Vector2, data: Variant) -> void:
	if data is Dictionary:
		data_dropped.emit(data)

func _draw() -> void:
	if hint != "" and get_child_count() == 0:
		draw_string(ThemeDB.fallback_font, Vector2(6, size.y - 6), hint,
			HORIZONTAL_ALIGNMENT_LEFT, size.x - 10, 10, Color("9a9aa5"))
