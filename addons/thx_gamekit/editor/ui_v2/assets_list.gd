extends ItemList
## =============================================================
## assets_list —— v2 左坞素材库列表（m151 验收#6 拖出源）
## get_drag_data 按编辑器注入的 payload_cb 供给拖数据：
##   {"kind": "tex|dm|clip|spell|chara", "name": String}
## 落点=timeline_canvas（clip→entrance_clips@tick）/drop_wrap（dm→片段序列、
## clip→章节检查器）。payload_cb 为空或返回空字典=不可拖。
## 无 class_name（编辑器自定位挂接）。
## =============================================================
var payload_cb: Callable = Callable() ## idx → Dictionary（编辑器注入 _asset_payload）

func _get_drag_data(at_position: Vector2) -> Variant:
	var idx := get_item_at_position(at_position)
	if idx < 0 or payload_cb.is_null():
		return null
	var pv: Variant = payload_cb.call(idx)
	if not (pv is Dictionary) or (pv as Dictionary).is_empty():
		return null
	var prev := Label.new()
	prev.text = "⟫ %s" % str((pv as Dictionary).get("name", ""))
	set_drag_preview(prev)
	return pv
