@tool
extends EditorPlugin

## KitSnap 3D v1.0.0 — Pure GDScript Modular Kitbashing Studio for Godot 4.3-4.8.
## Uses ResourceLoader.exists() so Lite builds stay 100% clean with zero nagware.
## Features: Live 3D ghost preview, in-editor gizmos, debounced Path3D live rebuild.

const DOCK_SCENE := "res://addons/kitsnap_3d/ui/kitsnap_dock.tscn"
const PRO_SOCKETS := "res://addons/kitsnap_3d/core/socket_snapping.gd"
const PRO_SPLINE := "res://addons/kitsnap_3d/core/spline_placer.gd"
const PRO_CHUNKER := "res://addons/kitsnap_3d/core/multimesh_chunker.gd"
const PRO_BRUSH := "res://addons/kitsnap_3d/core/foliage_brush.gd"

var _dock_handle: Object = null
var _dock_control: Control = null
var _undo_helper := KitSnapUndoHelper.new()
var _thumb_queue: KitSnapThumbnailQueue = null
var _gizmo: KitSnapGizmoOverlay = null

var _ghost_node: Node3D = null
var _ghost_scene_path: String = ""
var _ghost_mat_normal: StandardMaterial3D = null
var _ghost_mat_snap: StandardMaterial3D = null
var _last_hover_hit: Dictionary = {"hit": false}
var _last_socket_snap: Dictionary = {"found": false}

var _socket_script: Script = null
var _spline_script: Script = null
var _chunker_script: Script = null
var _brush_instance: RefCounted = null

var _watched_path: Path3D = null
var _watched_curve: Curve3D = null
var _spline_debounce: float = -1.0

var _selected_scene_path: String = ""
var _settings: Dictionary = {}
var _manual_yaw_deg: float = 0.0
var _socket_cycle: int = 0
var _painting: bool = false


func _enter_tree() -> void:
	_undo_helper.setup_editor(get_undo_redo())

	if ResourceLoader.exists(PRO_SOCKETS):
		_socket_script = ResourceLoader.load(PRO_SOCKETS) as Script
	if ResourceLoader.exists(PRO_SPLINE):
		_spline_script = ResourceLoader.load(PRO_SPLINE) as Script
	if ResourceLoader.exists(PRO_CHUNKER):
		_chunker_script = ResourceLoader.load(PRO_CHUNKER) as Script
	if ResourceLoader.exists(PRO_BRUSH):
		var b_script := ResourceLoader.load(PRO_BRUSH) as Script
		if b_script != null:
			_brush_instance = b_script.new()

	_ghost_mat_normal = StandardMaterial3D.new()
	_ghost_mat_normal.albedo_color = Color(0.118, 0.361, 0.471, 0.48)
	_ghost_mat_normal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat_normal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat_normal.cull_mode = BaseMaterial3D.CULL_BACK

	_ghost_mat_snap = StandardMaterial3D.new()
	_ghost_mat_snap.albedo_color = Color(0.784, 0.294, 0.141, 0.56)
	_ghost_mat_snap.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat_snap.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat_snap.cull_mode = BaseMaterial3D.CULL_BACK

	var packed := ResourceLoader.load(DOCK_SCENE) as PackedScene
	if packed != null:
		_dock_control = packed.instantiate() as Control
		_dock_handle = KitSnapDockAdapter.attach_dock(self, _dock_control, "KitSnap 3D")
		_dock_control.connect(&"asset_selected", _on_asset_selected)
		_dock_control.connect(&"settings_changed", _on_settings_changed)
		_dock_control.connect(&"spline_rebuild_requested", _on_spline_rebuild)
		_dock_control.connect(&"spline_bake_requested", _on_spline_bake)
		_dock_control.connect(&"library_scan_requested", _on_library_scan)
		_settings = _dock_control.call(&"get_settings")

	_thumb_queue = KitSnapThumbnailQueue.new()
	_thumb_queue.set_editor_previewer(EditorInterface.get_resource_previewer())
	_thumb_queue.thumbnail_ready.connect(_on_thumb_ready)
	add_child(_thumb_queue)

	if _dock_control != null:
		for p in _dock_control.call(&"get_zoo_paths"):
			_thumb_queue.request_thumbnail(String(p))

	var sel := EditorInterface.get_selection()
	if sel != null:
		sel.selection_changed.connect(_on_editor_selection_changed)
	set_process(true)


func _exit_tree() -> void:
	_disconnect_watched_curve()
	var sel := EditorInterface.get_selection()
	if sel != null and sel.selection_changed.is_connected(_on_editor_selection_changed):
		sel.selection_changed.disconnect(_on_editor_selection_changed)
	_clear_preview_nodes()
	if _thumb_queue != null and is_instance_valid(_thumb_queue):
		_thumb_queue.dispose()
		_thumb_queue.queue_free()
		_thumb_queue = null
	KitSnapDockAdapter.detach_dock(self, _dock_handle, _dock_control)
	_dock_handle = null
	_dock_control = null


func _process(delta: float) -> void:
	if _spline_debounce > 0.0:
		_spline_debounce -= delta
		if _spline_debounce <= 0.0 and _watched_path != null and is_instance_valid(_watched_path) and _spline_script != null:
			if _watched_path.has_meta(&"kitsnap_spline_cfg"):
				var cfg: Dictionary = _watched_path.get_meta(&"kitsnap_spline_cfg")
				var root := EditorInterface.get_edited_scene_root()
				_spline_script.call(&"rebuild_spline", _watched_path, cfg, root, null)


func _on_editor_selection_changed() -> void:
	_disconnect_watched_curve()
	var sel := EditorInterface.get_selection()
	if sel == null or _spline_script == null:
		return
	for n in sel.get_selected_nodes():
		if n is Path3D:
			var p := n as Path3D
			if p.curve != null:
				_watched_path = p
				_watched_curve = p.curve
				_watched_curve.changed.connect(_on_watched_curve_changed)
			break


func _on_watched_curve_changed() -> void:
	if _watched_path != null and _watched_path.has_meta(&"kitsnap_spline_cfg"):
		_spline_debounce = 0.08


func _disconnect_watched_curve() -> void:
	if _watched_curve != null and is_instance_valid(_watched_curve) and _watched_curve.changed.is_connected(_on_watched_curve_changed):
		_watched_curve.changed.disconnect(_on_watched_curve_changed)
	_watched_curve = null
	_watched_path = null
	_spline_debounce = -1.0


func _handles(object: Object) -> bool:
	if object is Path3D or object is Node3D:
		return _selected_scene_path != "" or bool(_settings.get("foliage_active", false))
	return false


func _forward_3d_gui_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	if _selected_scene_path == "" or viewport_camera == null:
		_hide_preview()
		return EditorPlugin.AFTER_GUI_INPUT_PASS

	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_R:
			_manual_yaw_deg = fmod(_manual_yaw_deg + (45.0 if k.shift_pressed else 90.0), 360.0)
			if _dock_control != null:
				_dock_control.call(&"set_status", "Yaw: %d°" % int(_manual_yaw_deg))
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		elif k.keycode == KEY_TAB and _socket_script != null:
			_socket_cycle += 1
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		elif k.keycode == KEY_ESCAPE:
			_hide_preview()
			return EditorPlugin.AFTER_GUI_INPUT_STOP

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_update_editor_preview(viewport_camera, mm.position)
		if _painting and bool(_settings.get("foliage_active", false)):
			_dab_editor_foliage(viewport_camera, mm.position)
			return EditorPlugin.AFTER_GUI_INPUT_STOP

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if bool(_settings.get("foliage_active", false)) and _brush_instance != null and _chunker_script != null:
				if mb.pressed:
					_begin_editor_foliage(viewport_camera, mb.position)
					_painting = true
				else:
					_brush_instance.call(&"end_stroke", _undo_helper)
					_painting = false
				return EditorPlugin.AFTER_GUI_INPUT_STOP
			elif mb.pressed and not mb.alt_pressed:
				_place_selected_at_screen(viewport_camera, mb.position)
				return EditorPlugin.AFTER_GUI_INPUT_STOP

	return EditorPlugin.AFTER_GUI_INPUT_PASS


func _ensure_preview_nodes() -> Node3D:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or not (root is Node3D):
		return null
	if _gizmo == null or not is_instance_valid(_gizmo):
		_gizmo = KitSnapGizmoOverlay.new()
		root.add_child(_gizmo)
	elif _gizmo.get_parent() != root:
		if _gizmo.get_parent() != null:
			_gizmo.get_parent().remove_child(_gizmo)
		root.add_child(_gizmo)
	return root as Node3D


func _ensure_ghost_for(scene_path: String, scene_root: Node3D) -> void:
	if _ghost_scene_path == scene_path and _ghost_node != null and is_instance_valid(_ghost_node):
		if _ghost_node.get_parent() != scene_root:
			if _ghost_node.get_parent() != null:
				_ghost_node.get_parent().remove_child(_ghost_node)
			scene_root.add_child(_ghost_node)
		return
	if _ghost_node != null and is_instance_valid(_ghost_node):
		_ghost_node.queue_free()
		_ghost_node = null
	_ghost_scene_path = scene_path
	if scene_path == "" or not ResourceLoader.exists(scene_path):
		return
	var ps := ResourceLoader.load(scene_path) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate()
	if not (inst is Node3D):
		inst.queue_free()
		return
	_ghost_node = inst as Node3D
	_ghost_node.name = "_KitSnapEditorGhost"
	_strip_colliders_and_tint(_ghost_node, _ghost_mat_normal)
	scene_root.add_child(_ghost_node)


func _strip_colliders_and_tint(node: Node, mat: Material) -> void:
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_strip_colliders_and_tint(c, mat)


func _apply_ghost_mat(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for c in node.get_children():
		_apply_ghost_mat(c, mat)


func _hide_preview() -> void:
	if _ghost_node != null and is_instance_valid(_ghost_node):
		_ghost_node.visible = false
	if _gizmo != null and is_instance_valid(_gizmo):
		_gizmo.clear()


func _clear_preview_nodes() -> void:
	if _ghost_node != null and is_instance_valid(_ghost_node):
		_ghost_node.queue_free()
		_ghost_node = null
	if _gizmo != null and is_instance_valid(_gizmo):
		_gizmo.queue_free()
		_gizmo = null
	_ghost_scene_path = ""


func _update_editor_preview(camera: Camera3D, screen_pos: Vector2) -> void:
	var scene_root := _ensure_preview_nodes()
	if scene_root == null:
		return
	var hit := _raycast_3d(camera, screen_pos)
	_last_hover_hit = hit
	_last_socket_snap = {"found": false}

	_gizmo.begin_draw()
	if not bool(hit.get("hit", false)):
		_gizmo.end_draw()
		if _ghost_node != null:
			_ghost_node.visible = false
		return

	var hit_pos: Vector3 = hit["position"]
	var hit_normal: Vector3 = hit["normal"]

	if bool(_settings.get("foliage_active", false)):
		if _ghost_node != null:
			_ghost_node.visible = false
		var col := KitSnapGizmoOverlay.COLOR_TERRACOTTA if bool(_settings.get("foliage_erase", false)) else KitSnapGizmoOverlay.COLOR_BLUE
		_gizmo.draw_circle_ring(hit_pos + Vector3(0, 0.08, 0), hit_normal, float(_settings.get("foliage_radius", 3.0)), col, 36)
		_gizmo.end_draw()
		return

	var local_settings := _settings.duplicate()
	local_settings["yaw_deg"] = float(local_settings.get("yaw_deg", 0.0)) + _manual_yaw_deg
	var xf := KitSnapPlacementEngine.compute_placement_transform(hit_pos, hit_normal, local_settings)
	var snapped_socket := false

	if bool(_settings.get("ghost_preview", true)):
		_ensure_ghost_for(_selected_scene_path, scene_root)
		if _ghost_node != null and bool(local_settings.get("socket_snap", false)) and _socket_script != null:
			var src_socks: Array = _socket_script.call(&"collect_local_sockets", _ghost_node)
			var dst_socks: Array = _socket_script.call(&"collect_sockets_in_subtree", scene_root, _ghost_node)
			if not src_socks.is_empty() and not dst_socks.is_empty():
				var snap_res: Dictionary = _socket_script.call(
					&"find_best_socket_snap", hit_pos, src_socks, dst_socks, 2.0, deg_to_rad(_manual_yaw_deg), _socket_cycle
				)
				if bool(snap_res.get("found", false)):
					_last_socket_snap = snap_res
					xf = snap_res["transform"]
					snapped_socket = true
					_gizmo.draw_socket_marker(snap_res["dst_pos"], Vector3.UP, true)
					_gizmo.draw_line(hit_pos, snap_res["dst_pos"], KitSnapGizmoOverlay.COLOR_TERRACOTTA)
		if _ghost_node != null:
			_ghost_node.visible = true
			_ghost_node.global_transform = xf
			_apply_ghost_mat(_ghost_node, _ghost_mat_snap if snapped_socket else _ghost_mat_normal)

	if not snapped_socket and bool(local_settings.get("grid_snap", true)):
		_gizmo.draw_grid_patch(hit_pos, float(local_settings.get("grid_step", 1.0)), 3, KitSnapGizmoOverlay.COLOR_BLUE_SOFT)
		_gizmo.draw_circle_ring(xf.origin + Vector3(0, 0.05, 0), hit_normal, 0.35, KitSnapGizmoOverlay.COLOR_BLUE, 20)

	if _watched_path != null and _watched_path.curve != null:
		_gizmo.draw_curve(_watched_path.curve, _watched_path.global_transform, KitSnapGizmoOverlay.COLOR_BLUE, 48)
	_gizmo.end_draw()


func _raycast_3d(camera: Camera3D, screen_pos: Vector2) -> Dictionary:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or not (root is Node3D):
		return {"hit": false}
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var space := (root as Node3D).get_world_3d().direct_space_state
	if space == null:
		return {"hit": false}
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 250.0)
	var res := space.intersect_ray(query)
	if res.is_empty():
		var plane := Plane(Vector3.UP, 0.0)
		var ip = plane.intersects_ray(origin, dir)
		if ip == null:
			return {"hit": false}
		return {"hit": true, "position": ip, "normal": Vector3.UP}
	return {"hit": true, "position": res["position"], "normal": res["normal"]}


func _place_selected_at_screen(camera: Camera3D, screen_pos: Vector2) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or not (root is Node3D):
		return
	var hit := _raycast_3d(camera, screen_pos)
	if not bool(hit.get("hit", false)):
		return
	var packed := ResourceLoader.load(_selected_scene_path) as PackedScene
	if packed == null:
		return
	var inst := packed.instantiate()
	if not (inst is Node3D):
		inst.queue_free()
		return
	var n3 := inst as Node3D
	var local_settings := _settings.duplicate()
	local_settings["yaw_deg"] = float(local_settings.get("yaw_deg", 0.0)) + _manual_yaw_deg

	var xf := KitSnapPlacementEngine.compute_placement_transform(hit["position"], hit["normal"], local_settings)
	if bool(local_settings.get("socket_snap", false)) and _socket_script != null:
		var src_socks: Array = _socket_script.call(&"collect_local_sockets", n3)
		var dst_socks: Array = _socket_script.call(&"collect_sockets_in_subtree", root, _ghost_node)
		if not src_socks.is_empty() and not dst_socks.is_empty():
			var snap_res: Dictionary = _socket_script.call(
				&"find_best_socket_snap", hit["position"], src_socks, dst_socks, 2.0, deg_to_rad(_manual_yaw_deg), _socket_cycle
			)
			if bool(snap_res.get("found", false)):
				xf = snap_res["transform"]

	n3.transform = xf
	_undo_helper.place_instance(root, n3, root, "KitSnap Place %s" % _selected_scene_path.get_file().get_basename())
	if _dock_control != null:
		_dock_control.call(&"set_status", "Placed %s" % _selected_scene_path.get_file())


func _begin_editor_foliage(camera: Camera3D, screen_pos: Vector2) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or _selected_scene_path == "":
		return
	var mesh_pair := _extract_mesh_and_mat(_selected_scene_path)
	if mesh_pair["mesh"] == null:
		return
	var slug := _selected_scene_path.get_file().get_basename()
	var container: Node3D = _chunker_script.call(&"get_or_create_container", root, slug, float(_settings.get("chunk_size", 16.0)), root)
	_brush_instance.set(&"brush_radius", float(_settings.get("foliage_radius", 3.0)))
	_brush_instance.set(&"density", int(_settings.get("foliage_density", 4)))
	_brush_instance.set(&"max_slope_deg", float(_settings.get("foliage_slope", 38.0)))
	_brush_instance.set(&"min_spacing", float(_settings.get("foliage_spacing", 0.85)))
	_brush_instance.set(&"erase_mode", bool(_settings.get("foliage_erase", false)))
	_brush_instance.call(&"begin_stroke", container, mesh_pair["mesh"], mesh_pair["material"], root)
	_dab_editor_foliage(camera, screen_pos)


func _dab_editor_foliage(camera: Camera3D, screen_pos: Vector2) -> void:
	var hit := _raycast_3d(camera, screen_pos)
	if not bool(hit.get("hit", false)):
		return
	var sample_cb := func(pos_xz: Vector3) -> Dictionary:
		var root := EditorInterface.get_edited_scene_root()
		if root == null or not (root is Node3D):
			return {"hit": false}
		var space := (root as Node3D).get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(pos_xz + Vector3(0, 40.0, 0), pos_xz - Vector3(0, 40.0, 0))
		var r := space.intersect_ray(q)
		if r.is_empty():
			return {"hit": true, "position": Vector3(pos_xz.x, 0.0, pos_xz.z), "normal": Vector3.UP}
		return {"hit": true, "position": r["position"], "normal": r["normal"]}
	_brush_instance.call(&"paint_dab", hit["position"], sample_cb)


func _extract_mesh_and_mat(scene_path: String) -> Dictionary:
	var packed := ResourceLoader.load(scene_path) as PackedScene
	if packed == null:
		return {"mesh": null, "material": null}
	var inst := packed.instantiate()
	var found_mesh: Mesh = null
	var found_mat: Material = null
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			found_mesh = (cur as MeshInstance3D).mesh
			found_mat = (cur as MeshInstance3D).material_override
			break
		for c in cur.get_children():
			stack.append(c)
	inst.queue_free()
	return {"mesh": found_mesh, "material": found_mat}


func _on_asset_selected(path: String) -> void:
	_selected_scene_path = path
	_ghost_scene_path = ""


func _on_settings_changed(s: Dictionary) -> void:
	_settings = s


func _on_spline_rebuild(cfg: Dictionary) -> void:
	if _spline_script == null:
		return
	var sel := EditorInterface.get_selection().get_selected_nodes()
	for n in sel:
		if n is Path3D:
			var root := EditorInterface.get_edited_scene_root()
			_spline_script.call(&"rebuild_spline", n, cfg, root, _undo_helper)
			if _dock_control != null:
				_dock_control.call(&"set_status", "Spline rebuilt on %s" % n.name)
			return


func _on_spline_bake() -> void:
	if _spline_script == null:
		return
	for n in EditorInterface.get_selection().get_selected_nodes():
		if n is Path3D:
			var cnt: int = int(_spline_script.call(&"bake_native", n))
			if _dock_control != null:
				_dock_control.call(&"set_status", "Baked %d native items" % cnt)
			return


func _on_library_scan(root_paths: PackedStringArray) -> void:
	if _thumb_queue != null and _dock_control != null:
		_dock_control.call(&"refresh_zoo_multi", root_paths)
		for p in _dock_control.call(&"get_zoo_paths"):
			_thumb_queue.request_thumbnail(String(p))


func _on_thumb_ready(path: String, tex: Texture2D) -> void:
	if _dock_control != null:
		_dock_control.call(&"set_thumbnail", path, tex)
