@tool
class_name KitSnapAssetZoo
extends RefCounted

## Non-blocking asset scanner for modular kits (.tscn, .scn, .glb, .gltf, .obj).
## Lite supports 1 library root; Pro supports multiple roots + tags + favorites.

const SUPPORTED_EXTS: Array[String] = [".tscn", ".scn", ".glb", ".gltf", ".obj"]
const IGNORED_DIRS: Array[String] = [".godot", "addons", ".git", "tests"]

var is_pro: bool = false
var library_roots: PackedStringArray = PackedStringArray(["res://demo/assets"])
var entries: Array[Dictionary] = []
var favorites: Dictionary = {} # path -> true
var tags_map: Dictionary = {} # path -> PackedStringArray

var _dir_queue: Array[String] = []
var _seen_paths: Dictionary = {}
var scanning: bool = false


func configure_roots(roots: PackedStringArray, pro_mode: bool = true) -> void:
	is_pro = pro_mode
	if is_pro:
		library_roots = roots.duplicate()
	else:
		library_roots = PackedStringArray([roots[0]]) if roots.size() > 0 else PackedStringArray()


func begin_scan() -> void:
	entries.clear()
	_dir_queue.clear()
	_seen_paths.clear()
	for root in library_roots:
		var clean := root.trim_suffix("/")
		if clean != "":
			_dir_queue.append(clean)
	scanning = not _dir_queue.is_empty()


func scan_step(max_dirs: int = 4) -> bool:
	var processed := 0
	while scanning and processed < max_dirs and not _dir_queue.is_empty():
		var dir_path: String = _dir_queue.pop_front()
		processed += 1
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		dir.list_dir_begin()
		var item := dir.get_next()
		while item != "":
			if not item.begins_with("."):
				var full := dir_path + "/" + item
				if dir.current_is_dir():
					if not (item in IGNORED_DIRS):
						_dir_queue.append(full)
				else:
					var lower := item.to_lower()
					# Support Godot exported/remapped resources (.tscn.remap) gracefully
					var effective := lower
					var actual_path := full
					if lower.ends_with(".remap"):
						effective = lower.trim_suffix(".remap")
						actual_path = full.trim_suffix(".remap")
					for ext in SUPPORTED_EXTS:
						if effective.ends_with(ext) and not _seen_paths.has(actual_path):
							_seen_paths[actual_path] = true
							entries.append(_make_entry(actual_path, ext))
							break
			item = dir.get_next()
		dir.list_dir_end()
	if _dir_queue.is_empty():
		scanning = false
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return String(a["name"]) < String(b["name"])
		)
	return scanning


func scan_all_sync(max_iters: int = 512) -> Array[Dictionary]:
	begin_scan()
	var iters := 0
	while scanning and iters < max_iters:
		scan_step(16)
		iters += 1
	return entries


func set_favorite(path: String, fav: bool) -> void:
	if not is_pro:
		return
	if fav:
		favorites[path] = true
	else:
		favorites.erase(path)


func is_favorite(path: String) -> bool:
	return bool(favorites.get(path, false))


func filter_entries(query: String = "", only_favorites: bool = false, category: String = "") -> Array[Dictionary]:
	var q := query.strip_edges().to_lower()
	var cat := category.strip_edges().to_lower()
	var out: Array[Dictionary] = []
	for e in entries:
		var p: String = e["path"]
		if only_favorites and is_pro and not is_favorite(p):
			continue
		if cat != "" and cat != "all" and String(e["category"]).to_lower() != cat:
			continue
		if q != "" and not String(e["name"]).to_lower().contains(q) and not String(e["category"]).to_lower().contains(q):
			continue
		out.append(e)
	return out


func _make_entry(path: String, ext: String) -> Dictionary:
	var file_name := path.get_file().get_basename()
	var pretty := file_name.replace("_", " ").capitalize()
	var cat := _infer_category(file_name)
	return {
		"path": path,
		"name": pretty,
		"slug": file_name,
		"ext": ext,
		"category": cat,
		"folder": path.get_base_dir(),
	}


static func _infer_category(slug: String) -> String:
	var s := slug.to_lower()
	if s.contains("wall") or s.contains("pillar") or s.contains("arch") or s.contains("roof") or s.contains("pergola"):
		return "Structure"
	if s.contains("floor") or s.contains("stair") or s.contains("path"):
		return "Ground"
	if s.contains("fence") or s.contains("rail"):
		return "Spline"
	if s.contains("bush") or s.contains("tree") or s.contains("cypress") or s.contains("rock") or s.contains("grass"):
		return "Foliage"
	return "Props"
