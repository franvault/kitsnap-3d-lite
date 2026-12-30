@tool
class_name KitSnapThumbnailQueue
extends Node

## Regulated asynchronous thumbnail generator with LRU cache.
## - Editor mode: uses EditorInterface.get_resource_previewer() (max 2 requests/frame).
## - Runtime / WebGL2 demo fallback: single reusable SubViewport (128x128, UPDATE_ONCE, max 1/frame).

signal thumbnail_ready(path: String, texture: Texture2D)

const MAX_CACHE_ENTRIES: int = 128
const MAX_EDITOR_PER_FRAME: int = 2
const THUMB_SIZE: int = 128
const BG_COLOR := Color(0.875, 0.847, 0.792, 1.0) # #DFD8CA warm neutral studio

var use_editor_previewer: bool = false
var _editor_previewer: Object = null
var _queue: Array[String] = []
var _pending: Dictionary = {}
var _cache: Dictionary = {} # path -> Texture2D
var _lru: Array[String] = []

var _viewport: SubViewport = null
var _stage_root: Node3D = null
var _camera: Camera3D = null
var _active_path: String = ""
var _active_node: Node = null
var _wait_frames: int = 0


func _ready() -> void:
	set_process(true)


func request_thumbnail(path: String) -> Texture2D:
	if _cache.has(path):
		_touch_lru(path)
		return _cache[path] as Texture2D
	if not _pending.has(path) and not (path in _queue):
		_queue.append(path)
	return null


func clear_queue() -> void:
	_queue.clear()
	_pending.clear()


func dispose() -> void:
	clear_queue()
	if _active_node != null and is_instance_valid(_active_node):
		_active_node.queue_free()
		_active_node = null
	if _viewport != null and is_instance_valid(_viewport):
		_viewport.queue_free()
		_viewport = null


func _process(_delta: float) -> void:
	if use_editor_previewer and Engine.is_editor_hint():
		_pump_editor_previewer()
	else:
		_pump_subviewport()


func set_editor_previewer(previewer: Object) -> void:
	_editor_previewer = previewer
	use_editor_previewer = previewer != null


func _pump_editor_previewer() -> void:
	var sent := 0
	if _editor_previewer == null:
		use_editor_previewer = false
		return
	while sent < MAX_EDITOR_PER_FRAME and not _queue.is_empty():
		var path: String = _queue.pop_front()
		if _cache.has(path):
			continue
		_pending[path] = true
		_editor_previewer.call(&"queue_resource_preview", path, self, &"_on_editor_preview_ready", path)
		sent += 1


func _on_editor_preview_ready(path: String, preview: Texture2D, _small_preview: Texture2D, _userdata: Variant) -> void:
	_pending.erase(path)
	if preview != null:
		_store_cache(path, preview)
		thumbnail_ready.emit(path, preview)


func _ensure_viewport() -> void:
	if _viewport != null and is_instance_valid(_viewport):
		return
	_viewport = SubViewport.new()
	_viewport.name = "KitSnapThumbVP"
	_viewport.size = Vector2i(THUMB_SIZE, THUMB_SIZE)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.90, 0.88, 0.84, 1.0)
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.92

	var we := WorldEnvironment.new()
	we.environment = env
	_viewport.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 38.0, 0.0)
	sun.light_energy = 1.02
	sun.light_color = Color(1.0, 0.95, 0.86, 1.0)
	_viewport.add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20.0, -140.0, 0.0)
	fill.light_energy = 0.26
	fill.light_color = Color(0.76, 0.86, 0.96, 1.0)
	_viewport.add_child(fill)

	_stage_root = Node3D.new()
	_viewport.add_child(_stage_root)

	_camera = Camera3D.new()
	_camera.fov = 34.0
	_camera.near = 0.05
	_camera.far = 100.0
	_viewport.add_child(_camera)


func _pump_subviewport() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _active_path != "":
		_wait_frames -= 1
		if _wait_frames <= 0:
			var img := _viewport.get_texture().get_image()
			if img != null and img.get_width() > 0:
				var tex := ImageTexture.create_from_image(img)
				_store_cache(_active_path, tex)
				thumbnail_ready.emit(_active_path, tex)
			if _active_node != null and is_instance_valid(_active_node):
				_stage_root.remove_child(_active_node)
				_active_node.queue_free()
				_active_node = null
			_pending.erase(_active_path)
			_active_path = ""
		return

	if _queue.is_empty():
		return
	var next_path: String = _queue.pop_front()
	if _cache.has(next_path):
		return
	var res := ResourceLoader.load(next_path)
	if not (res is PackedScene):
		return
	_ensure_viewport()
	var inst := (res as PackedScene).instantiate()
	if not (inst is Node3D):
		inst.queue_free()
		return
	_active_node = inst
	_active_path = next_path
	_pending[next_path] = true
	_stage_root.add_child(inst)
	var aabb := _compute_combined_aabb(inst as Node3D)
	if aabb.size.length() < 0.01:
		aabb = AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.0, 1.0))
	var center := aabb.get_center()
	var radius := maxf(aabb.size.length() * 0.56, 0.45)
	var dist := radius / sin(deg_to_rad(_camera.fov * 0.48))
	var dir := Vector3(0.72, 0.52, 0.78).normalized()
	_camera.look_at_from_position(center + dir * dist, center, Vector3.UP)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_wait_frames = 2


func _store_cache(path: String, tex: Texture2D) -> void:
	_cache[path] = tex
	_touch_lru(path)
	while _lru.size() > MAX_CACHE_ENTRIES:
		var evict: String = _lru.pop_front()
		_cache.erase(evict)


func _touch_lru(path: String) -> void:
	var idx := _lru.find(path)
	if idx >= 0:
		_lru.remove_at(idx)
	_lru.append(path)


static func _compute_combined_aabb(root: Node3D) -> AABB:
	var has_aabb := false
	var combined := AABB()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var rel := _relative_transform(root, mi)
				var local_aabb := mi.mesh.get_aabb()
				var world_aabb := _transform_aabb(rel, local_aabb)
				if not has_aabb:
					combined = world_aabb
					has_aabb = true
				else:
					combined = combined.merge(world_aabb)
		for c in n.get_children():
			stack.append(c)
	return combined


static func _relative_transform(root: Node3D, node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _transform_aabb(xf: Transform3D, aabb: AABB) -> AABB:
	var out := AABB()
	var first := true
	for ix in 2:
		for iy in 2:
			for iz in 2:
				var p := aabb.position + Vector3(ix * aabb.size.x, iy * aabb.size.y, iz * aabb.size.z)
				var tp := xf * p
				if first:
					out = AABB(tp, Vector3.ZERO)
					first = false
				else:
					out = out.expand(tp)
	return out
