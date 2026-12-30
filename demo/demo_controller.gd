extends Node3D

## KitSnap 3D Interactive Courtyard Studio Demo (Desktop Forward+ & WebGL2 GLES3).
## Architectural maquette edition: textured PBR modules, real elevated terrace,
## organic faceted foliage chunks, live 3D ghost preview, and clean Lite fallback.

const ASSETS_DIR := "res://demo/assets/"
const TEX_MEADOW := "res://demo/assets/textures/meadow_grass.png"
const PRO_SOCKETS := "res://addons/kitsnap_3d/core/socket_snapping.gd"
const PRO_SPLINE := "res://addons/kitsnap_3d/core/spline_placer.gd"
const PRO_CHUNKER := "res://addons/kitsnap_3d/core/multimesh_chunker.gd"
const PRO_BRUSH := "res://addons/kitsnap_3d/core/foliage_brush.gd"

const COL_BG := Color(0.961, 0.945, 0.910, 0.96)       # #F5F1E8
const COL_PANEL := Color(0.996, 0.992, 0.980, 0.95)    # #FEFCF9
const COL_INK := Color(0.094, 0.102, 0.110, 1.0)       # #181A1C
const COL_MUTED := Color(0.322, 0.345, 0.376, 1.0)     # #525860
const COL_ACCENT := Color(0.784, 0.294, 0.141, 1.0)    # #C84B24
const COL_BLUE := Color(0.118, 0.361, 0.471, 1.0)      # #1E5C78
const COL_BORDER := Color(0.094, 0.102, 0.110, 0.14)

var _socket_script: Script = null
var _spline_script: Script = null
var _chunker_script: Script = null
var _brush: RefCounted = null
var _has_pro: bool = false

var _zoo := KitSnapAssetZoo.new()
var _undo := KitSnapUndoHelper.new()
var _thumb_queue: KitSnapThumbnailQueue = null
var _gizmo: KitSnapGizmoOverlay = null

var _world_root: Node3D = null
var _placed_root: Node3D = null
var _spline_path: Path3D = null
var _foliage_container: Node3D = null
var _cypress_container: Node3D = null
var _bush_mesh: Mesh = null
var _bush_mat: Material = null
var _cypress_mesh: Mesh = null
var _cypress_mat: Material = null
var _terrain_body: StaticBody3D = null

var _ghost_node: Node3D = null
var _ghost_asset_path: String = ""
var _ghost_mat_snap: StandardMaterial3D = null
var _ghost_mat_grid: StandardMaterial3D = null
var _showcase_ghost: bool = true
var _showcase_anchor := Vector3(5.0, 0.18, -3.8)
var _showcase_socket_pos := Vector3(4.0, 0.18, -3.8)

var _camera: Camera3D = null
var _cam_target := Vector3(0.4, 1.35, -0.6)
var _cam_yaw := deg_to_rad(32.0)
var _cam_pitch := deg_to_rad(25.0)
var _cam_dist := 18.8
var _cam_desired_target := Vector3(0.4, 1.35, -0.6)
var _cam_desired_yaw := deg_to_rad(32.0)
var _cam_desired_pitch := deg_to_rad(25.0)
var _cam_desired_dist := 18.8
var _orbiting: bool = false
var _painting: bool = false

var _mode: String = "sockets" # "grid" | "sockets" | "spline" | "foliage"
var _selected_asset: String = ASSETS_DIR + "wall_limestone_2m.tscn"
var _zoo_category: String = "All"
var _grid_step: float = 1.0
var _manual_yaw_deg: float = 0.0
var _show_gizmos: bool = true
var _show_chunk_bounds: bool = true
var _spline_spacing: float = 1.90
var _spline_follow: bool = true
var _brush_radius: float = 3.0
var _brush_max_slope: float = 38.0
var _brush_erase: bool = false
var _hover_hit: Dictionary = {"hit": false}
var _active_socket_snap: Dictionary = {"found": false}
var _user_hovering: bool = false

# HUD references
var _hud_layer: CanvasLayer = null
var _hud_root: Control = null
var _mode_buttons: Dictionary = {}
var _cat_buttons: Dictionary = {}
var _bounds_btn: Button = null
var _zoo_grid: GridContainer = null
var _thumb_buttons: Dictionary = {}
var _mode_controls_box: VBoxContainer = null
var _stats_label: Label = null
var _status_label: Label = null
var _js_bridge_cb = null
var _stats_timer: float = 0.0
var _pulse_time: float = 0.0


func _ready() -> void:
	_socket_script = ResourceLoader.load(PRO_SOCKETS) as Script if ResourceLoader.exists(PRO_SOCKETS) else null
	_spline_script = ResourceLoader.load(PRO_SPLINE) as Script if ResourceLoader.exists(PRO_SPLINE) else null
	_chunker_script = ResourceLoader.load(PRO_CHUNKER) as Script if ResourceLoader.exists(PRO_CHUNKER) else null
	if ResourceLoader.exists(PRO_BRUSH):
		var bs := ResourceLoader.load(PRO_BRUSH) as Script
		if bs != null:
			_brush = bs.new()
	_has_pro = _socket_script != null and _spline_script != null and _chunker_script != null and _brush != null

	_ghost_mat_snap = StandardMaterial3D.new()
	_ghost_mat_snap.albedo_color = Color(0.82, 0.30, 0.14, 0.56)
	_ghost_mat_snap.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat_snap.emission_enabled = true
	_ghost_mat_snap.emission = Color(0.85, 0.32, 0.14)
	_ghost_mat_snap.emission_energy_multiplier = 0.45
	_ghost_mat_snap.cull_mode = BaseMaterial3D.CULL_BACK

	_ghost_mat_grid = StandardMaterial3D.new()
	_ghost_mat_grid.albedo_color = Color(0.14, 0.42, 0.56, 0.50)
	_ghost_mat_grid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat_grid.emission_enabled = true
	_ghost_mat_grid.emission = Color(0.14, 0.42, 0.56)
	_ghost_mat_grid.emission_energy_multiplier = 0.30
	_ghost_mat_grid.cull_mode = BaseMaterial3D.CULL_BACK

	_undo.setup_runtime()
	_setup_environment()
	_setup_camera()
	_setup_world()
	_build_initial_diorama()

	_gizmo = KitSnapGizmoOverlay.new()
	add_child(_gizmo)

	_thumb_queue = KitSnapThumbnailQueue.new()
	_thumb_queue.thumbnail_ready.connect(_on_thumb_ready)
	add_child(_thumb_queue)

	_zoo.configure_roots(PackedStringArray([ASSETS_DIR]), _has_pro)
	_zoo.scan_all_sync()
	_build_hud()
	for e in _zoo.entries:
		_thumb_queue.request_thumbnail(String(e["path"]))

	_rebuild_ghost_for(_selected_asset)
	_set_mode("sockets" if _has_pro else "grid")
	_apply_camera_preset("hero", true)
	_register_js_bridge()
	_refresh_stats()


func _setup_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.45, 0.65, 0.83)
	sky_mat.sky_horizon_color = Color(0.84, 0.86, 0.86)
	sky_mat.ground_bottom_color = Color(0.72, 0.68, 0.61)
	sky_mat.ground_horizon_color = Color(0.84, 0.82, 0.77)
	sky_mat.sun_angle_max = 12.0
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.25
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.82
	env.ssao_enabled = false
	env.fog_enabled = false

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.rotation_degrees = Vector3(-40.0, 36.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 0.78
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.76
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 52.0
	add_child(sun)

	var bounce := DirectionalLight3D.new()
	bounce.name = "SkyFill"
	bounce.rotation_degrees = Vector3(-22.0, -142.0, 0.0)
	bounce.light_color = Color(0.70, 0.84, 0.98)
	bounce.light_energy = 0.16
	bounce.shadow_enabled = false
	add_child(bounce)


func _setup_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "DemoCamera"
	_camera.fov = 36.0
	_camera.near = 0.1
	_camera.far = 160.0
	add_child(_camera)


func _terrain_height(x: float, z: float) -> float:
	# Flat central courtyard + east terrace footprint, soft natural hillside behind & sides
	var dx := maxf(absf(x - 0.6) - 6.4, 0.0)
	var dz := maxf(absf(z) - 5.2, 0.0)
	var d := sqrt(dx * dx + dz * dz)
	var mask := clampf(d / 4.4, 0.0, 1.0)
	var smooth := mask * mask * (3.0 - 2.0 * mask)
	var hill := (sin(x * 0.28 + 0.5) * cos(z * 0.25 - 0.2) * 0.5 + 0.5) * 1.9
	var back_rise := clampf((-z - 5.2) / 7.2, 0.0, 1.0) * 1.85
	var rim := clampf((maxf(absf(x), absf(z)) - 9.0) / 5.0, 0.0, 1.0) * 0.95
	return smooth * (hill + back_rise + rim)


func _setup_world() -> void:
	_world_root = Node3D.new()
	_world_root.name = "WorldRoot"
	add_child(_world_root)

	# Textured 26x26m sculpted architectural maquette terrain
	var half := 13.0
	var subdiv := 44
	var step := (half * 2.0) / float(subdiv)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var heights := PackedFloat32Array()
	heights.resize((subdiv + 1) * (subdiv + 1))
	for iz in range(subdiv + 1):
		for ix in range(subdiv + 1):
			var wx := -half + float(ix) * step
			var wz := -half + float(iz) * step
			heights[iz * (subdiv + 1) + ix] = _terrain_height(wx, wz)

	var get_v := func(ix: int, iz: int) -> Vector3:
		return Vector3(-half + float(ix) * step, heights[iz * (subdiv + 1) + ix], -half + float(iz) * step)

	var get_col := func(p: Vector3) -> Color:
		var plaza := 1.0 - clampf((maxf(absf(p.x - 0.5) - 5.9, absf(p.z) - 4.9)) / 1.8, 0.0, 1.0)
		var grass_lo := Color(0.92, 0.94, 0.86)
		var grass_hi := Color(0.76, 0.82, 0.68)
		var gravel := Color(1.22, 1.12, 0.96)
		var h_t := clampf(p.y / 2.8, 0.0, 1.0)
		return grass_lo.lerp(grass_hi, h_t).lerp(gravel, plaza)

	for iz in range(subdiv):
		for ix in range(subdiv):
			var p00: Vector3 = get_v.call(ix, iz)
			var p10: Vector3 = get_v.call(ix + 1, iz)
			var p01: Vector3 = get_v.call(ix, iz + 1)
			var p11: Vector3 = get_v.call(ix + 1, iz + 1)
			var uv00 := Vector2(p00.x, p00.z) * 0.22
			var uv10 := Vector2(p10.x, p10.z) * 0.22
			var uv01 := Vector2(p01.x, p01.z) * 0.22
			var uv11 := Vector2(p11.x, p11.z) * 0.22
			st.set_color(get_col.call(p00)); st.set_uv(uv00); st.add_vertex(p00)
			st.set_color(get_col.call(p10)); st.set_uv(uv10); st.add_vertex(p10)
			st.set_color(get_col.call(p11)); st.set_uv(uv11); st.add_vertex(p11)
			st.set_color(get_col.call(p00)); st.set_uv(uv00); st.add_vertex(p00)
			st.set_color(get_col.call(p11)); st.set_uv(uv11); st.add_vertex(p11)
			st.set_color(get_col.call(p01)); st.set_uv(uv01); st.add_vertex(p01)
	st.generate_normals()
	var terrain_mesh := st.commit()

	var t_mat := StandardMaterial3D.new()
	t_mat.vertex_color_use_as_albedo = true
	t_mat.roughness = 0.92
	if ResourceLoader.exists(TEX_MEADOW):
		t_mat.albedo_texture = ResourceLoader.load(TEX_MEADOW) as Texture2D

	var t_mi := MeshInstance3D.new()
	t_mi.name = "TerrainMesh"
	t_mi.mesh = terrain_mesh
	t_mi.material_override = t_mat
	_world_root.add_child(t_mi)

	# Museum-style dark slate maquette plinth with subtle terracotta reveal line
	var plinth_mat := StandardMaterial3D.new()
	plinth_mat.albedo_color = Color(0.18, 0.20, 0.22)
	plinth_mat.roughness = 0.78
	var plinth := MeshInstance3D.new()
	var pbm := BoxMesh.new()
	pbm.size = Vector3(26.4, 1.3, 26.4)
	plinth.mesh = pbm
	plinth.position = Vector3(0, -0.68, 0)
	plinth.material_override = plinth_mat
	_world_root.add_child(plinth)

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.76, 0.30, 0.15)
	trim_mat.roughness = 0.55
	var trim := MeshInstance3D.new()
	var tbm := BoxMesh.new()
	tbm.size = Vector3(26.52, 0.08, 26.52)
	trim.mesh = tbm
	trim.position = Vector3(0, -0.06, 0)
	trim.material_override = trim_mat
	_world_root.add_child(trim)

	_terrain_body = StaticBody3D.new()
	_terrain_body.name = "TerrainCollider"
	var cs := CollisionShape3D.new()
	cs.shape = terrain_mesh.create_trimesh_shape()
	_terrain_body.add_child(cs)
	_world_root.add_child(_terrain_body)

	_placed_root = Node3D.new()
	_placed_root.name = "PlacedModules"
	_world_root.add_child(_placed_root)

	var bush_pair := _extract_mesh_pair(ASSETS_DIR + "bush_olive_cluster.tscn")
	_bush_mesh = bush_pair["mesh"]
	_bush_mat = bush_pair["material"]
	var cypress_pair := _extract_mesh_pair(ASSETS_DIR + "cypress_tree.tscn")
	_cypress_mesh = cypress_pair["mesh"]
	_cypress_mat = cypress_pair["material"]


func _extract_mesh_pair(path: String) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {"mesh": null, "material": null}
	var ps := ResourceLoader.load(path) as PackedScene
	if ps == null:
		return {"mesh": null, "material": null}
	var n := ps.instantiate()
	var m: Mesh = null
	var mat: Material = null
	for c in n.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			m = (c as MeshInstance3D).mesh
			mat = (c as MeshInstance3D).material_override
			break
	n.free()
	return {"mesh": m, "material": mat}


func _spawn_piece(file_name: String, pos: Vector3, yaw_deg: float = 0.0) -> Node3D:
	var path := ASSETS_DIR + file_name
	if not ResourceLoader.exists(path):
		return null
	var ps := ResourceLoader.load(path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return null
	inst.position = pos
	inst.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	_placed_root.add_child(inst)
	return inst


func _spawn_terrace_foundation(pos: Vector3, size: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "TerraceBase"
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.56, 0.50, 0.42)
	mat.roughness = 0.88
	var tex_path := ASSETS_DIR + "textures/limestone_dark.png"
	if ResourceLoader.exists(tex_path):
		mat.albedo_texture = ResourceLoader.load(tex_path) as Texture2D
		mat.albedo_color = Color(1.0, 0.98, 0.94)
	mi.material_override = mat
	_placed_root.add_child(mi)


func _clear_diorama() -> void:
	for c in _placed_root.get_children():
		_placed_root.remove_child(c)
		c.queue_free()
	if _spline_path != null and is_instance_valid(_spline_path):
		_world_root.remove_child(_spline_path)
		_spline_path.queue_free()
		_spline_path = null
	if _foliage_container != null and is_instance_valid(_foliage_container):
		_world_root.remove_child(_foliage_container)
		_foliage_container.queue_free()
		_foliage_container = null
	if _cypress_container != null and is_instance_valid(_cypress_container):
		_world_root.remove_child(_cypress_container)
		_cypress_container.queue_free()
		_cypress_container = null
	_undo.clear_history()


func _build_initial_diorama() -> void:
	_clear_diorama()

	# 1. Courtyard tiled plaza (4x3 grid of 2x2m modules + front stepping entry)
	for ix in [-3.0, -1.0, 1.0, 3.0]:
		for iz in [-3.0, -1.0, 1.0]:
			var use_path: bool = (absf(ix) == 1.0 and iz == 1.0)
			_spawn_piece("floor_path_2x2.tscn" if use_path else "floor_courtyard_2x2.tscn", Vector3(ix, 0.0, iz))
	_spawn_piece("floor_path_2x2.tscn", Vector3(-1.0, 0.0, 3.0))
	_spawn_piece("floor_path_2x2.tscn", Vector3(1.0, 0.0, 3.0))

	# 2. REAL Elevated East Terrace (connects cleanly to stair_terrace_2m — zero stairs to nowhere!)
	_spawn_terrace_foundation(Vector3(5.0, 0.50, -0.8), Vector3(2.02, 1.00, 4.02))
	_spawn_piece("floor_courtyard_2x2.tscn", Vector3(5.0, 1.0, 0.2))
	_spawn_piece("floor_courtyard_2x2.tscn", Vector3(5.0, 1.0, -1.8))
	# Stair rises north (+Z=3.2 bottom -> +Z=1.2 top landing flush on y=1.21 terrace!)
	_spawn_piece("stair_terrace_2m.tscn", Vector3(5.0, 0.0, 2.2), 0.0)
	_spawn_piece("lantern_post.tscn", Vector3(5.55, 1.21, -1.55), 0.0)
	_spawn_piece("pillar_corner_2m.tscn", Vector3(5.72, 1.21, 0.92), 0.0)

	# 3. L-shaped limestone colonnade with central archway & flush pillars
	_spawn_piece("wall_limestone_2m.tscn", Vector3(-3.0, 0.18, -3.8), 0.0)
	_spawn_piece("wall_arch_2m.tscn", Vector3(-1.0, 0.18, -3.8), 0.0)
	_spawn_piece("wall_limestone_2m.tscn", Vector3(1.0, 0.18, -3.8), 0.0)
	_spawn_piece("wall_limestone_2m.tscn", Vector3(3.0, 0.18, -3.8), 0.0)

	_spawn_piece("pillar_corner_2m.tscn", Vector3(-4.0, 0.18, -3.8), 0.0)
	_spawn_piece("pillar_corner_2m.tscn", Vector3(4.0, 0.18, -3.8), 0.0)
	_spawn_piece("pillar_corner_2m.tscn", Vector3(-4.0, 0.18, -1.8), 0.0)
	_spawn_piece("pillar_corner_2m.tscn", Vector3(-4.0, 0.18, 0.2), 0.0)
	_spawn_piece("wall_limestone_2m.tscn", Vector3(-4.0, 0.18, -2.8), 90.0)
	_spawn_piece("wall_arch_2m.tscn", Vector3(-4.0, 0.18, -0.8), 90.0)

	# 4. Symmetrical terracotta roofs & supported pergola beams (zero floating pieces)
	for rx in [-3.0, -1.0, 1.0, 3.0]:
		_spawn_piece("roof_terracotta_2x2.tscn", Vector3(rx, 2.86, -3.0), 0.0)
	_spawn_piece("pergola_beam_2m.tscn", Vector3(-3.0, 2.78, -0.8), 90.0)
	_spawn_piece("pillar_corner_2m.tscn", Vector3(-2.1, 0.18, -1.8), 0.0)
	_spawn_piece("pillar_corner_2m.tscn", Vector3(-2.1, 0.18, 0.2), 0.0)

	# 5. Courtyard ambient lanterns (all standing clearly on open tiles)
	_spawn_piece("lantern_post.tscn", Vector3(-2.2, 0.20, 2.2), 0.0)
	_spawn_piece("lantern_post.tscn", Vector3(2.2, 0.20, 2.2), 0.0)
	_spawn_piece("lantern_post.tscn", Vector3(0.4, 0.20, -2.1), 0.0)

	# 6. Live Path3D Spline Fence (PRO)
	if _spline_script != null:
		_spline_path = Path3D.new()
		_spline_path.name = "GardenFenceSpline"
		var curve := Curve3D.new()
		curve.bake_interval = 0.25
		curve.add_point(Vector3(-5.2, 0.12, 4.3), Vector3(-1.0, 0, -0.3), Vector3(1.8, 0, 0.9))
		curve.add_point(Vector3(-0.6, 0.12, 5.6), Vector3(-2.0, 0, -0.2), Vector3(2.2, 0, 0.15))
		curve.add_point(Vector3(4.6, 0.12, 5.4), Vector3(-1.9, 0, 0.45), Vector3(1.8, 0, -0.75))
		curve.add_point(Vector3(7.6, 0.18, 2.6), Vector3(-0.2, 0, 1.8), Vector3(0.4, 0, -1.5))
		_spline_path.curve = curve
		_world_root.add_child(_spline_path)
		_rebuild_spline_now(false)

	# 7. Pre-painted MultiMesh spatial chunks (PRO) — strictly inside 2 crisp hills (NW -1,-1 and NE 0,-1)
	if _chunker_script != null and _bush_mesh != null:
		_foliage_container = _chunker_script.call(&"get_or_create_container", _world_root, "OliveBushes", 8.0)
		var bush_xfs: Array[Transform3D] = []
		var bush_coords := [
			# NW hill (-1, -1)
			Vector2(-7.2, -5.8), Vector2(-6.0, -6.9), Vector2(-7.5, -7.2),
			Vector2(-5.9, -5.4), Vector2(-4.9, -7.0), Vector2(-6.6, -4.6),
			# NE hill (0, -1)
			Vector2(5.4, -5.8), Vector2(6.6, -6.7), Vector2(7.5, -5.4),
			Vector2(5.9, -7.2), Vector2(7.3, -7.0), Vector2(4.6, -6.4),
		]
		var rng := RandomNumberGenerator.new()
		rng.seed = 2026
		for p2 in bush_coords:
			var y := _terrain_height(p2.x, p2.y)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.90, 1.38))
			bush_xfs.append(Transform3D(b, Vector3(p2.x, y, p2.y)))
		_chunker_script.call(&"add_instances", _foliage_container, bush_xfs, _bush_mesh, _bush_mat)

		if _cypress_mesh != null:
			_cypress_container = _chunker_script.call(&"get_or_create_container", _world_root, "CypressTrees", 8.0)
			var c_xfs: Array[Transform3D] = []
			var c_coords := [
				Vector2(-6.9, -6.5), Vector2(-5.4, -7.4), Vector2(-7.6, -4.9),
				Vector2(6.1, -6.3), Vector2(7.3, -6.9), Vector2(7.5, -4.2),
			]
			for p2 in c_coords:
				var y := _terrain_height(p2.x, p2.y)
				var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.95, 1.28))
				c_xfs.append(Transform3D(b, Vector3(p2.x, y, p2.y)))
			_chunker_script.call(&"add_instances", _cypress_container, c_xfs, _cypress_mesh, _cypress_mat)


func _rebuild_ghost_for(scene_path: String) -> void:
	if _ghost_asset_path == scene_path and _ghost_node != null and is_instance_valid(_ghost_node):
		return
	if _ghost_node != null and is_instance_valid(_ghost_node):
		_ghost_node.queue_free()
		_ghost_node = null
	_ghost_asset_path = scene_path
	if scene_path == "" or not ResourceLoader.exists(scene_path):
		return
	var ps := ResourceLoader.load(scene_path) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return
	_ghost_node = inst
	_ghost_node.name = "KitSnapGhostPreview"
	_prep_ghost_subtree(_ghost_node, _ghost_mat_snap)
	add_child(_ghost_node)


func _prep_ghost_subtree(node: Node, mat: Material) -> void:
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	if node is StaticBody3D:
		(node as StaticBody3D).collision_layer = 0
		(node as StaticBody3D).collision_mask = 0
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_prep_ghost_subtree(c, mat)


func _set_ghost_mat(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for c in node.get_children():
		_set_ghost_mat(c, mat)


func _rebuild_spline_now(use_undo: bool = true) -> void:
	if _spline_script == null or _spline_path == null:
		return
	var cfg := {
		"scene_path": ASSETS_DIR + "fence_timber_2m.tscn",
		"mode": "spacing",
		"spacing": _spline_spacing,
		"follow_curve": _spline_follow,
		"keep_upright": true,
		"yaw_offset_deg": 90.0,
		"vertical_offset": 0.0,
		"random_seed": 42,
	}
	_spline_script.call(&"rebuild_spline", _spline_path, cfg, null, _undo if use_undo else null)
	_refresh_stats()


func _process(delta: float) -> void:
	_pulse_time += delta
	var t := 1.0 - exp(-9.0 * delta)
	_cam_target = _cam_target.lerp(_cam_desired_target, t)
	_cam_yaw = lerp(_cam_yaw, _cam_desired_yaw, t)
	_cam_pitch = lerp(_cam_pitch, _cam_desired_pitch, t)
	_cam_dist = lerp(_cam_dist, _cam_desired_dist, t)

	var dir := Vector3(
		sin(_cam_yaw) * cos(_cam_pitch),
		sin(_cam_pitch),
		cos(_cam_yaw) * cos(_cam_pitch)
	)
	_camera.look_at_from_position(_cam_target + dir * _cam_dist, _cam_target, Vector3.UP)

	_update_ghost_and_gizmos()

	_stats_timer += delta
	if _stats_timer >= 0.35:
		_stats_timer = 0.0
		_refresh_stats()


func _update_ghost_and_gizmos() -> void:
	_gizmo.begin_draw()

	# Hide ghost by default unless actively hovering or showcase ghost enabled in Sockets mode
	var show_ghost := false
	if _ghost_node != null:
		if _user_hovering and bool(_hover_hit.get("hit", false)) and (_mode == "grid" or _mode == "sockets"):
			show_ghost = true
			if _mode == "sockets" and bool(_active_socket_snap.get("found", false)):
				_ghost_node.global_transform = _active_socket_snap["transform"]
				_set_ghost_mat(_ghost_node, _ghost_mat_snap)
			else:
				_ghost_node.global_transform = KitSnapPlacementEngine.compute_placement_transform(
					_hover_hit["position"], _hover_hit["normal"],
					{"grid_snap": true, "grid_step": _grid_step, "yaw_deg": _manual_yaw_deg, "align_normal": false}
				)
				_set_ghost_mat(_ghost_node, _ghost_mat_grid)
		elif _showcase_ghost and _mode == "sockets" and _has_pro:
			_rebuild_ghost_for(ASSETS_DIR + "wall_limestone_2m.tscn")
			show_ghost = true
			var bob := sin(_pulse_time * 2.2) * 0.04
			_ghost_node.global_transform = Transform3D(Basis.IDENTITY, _showcase_anchor + Vector3(0.0, bob, 0.0))
			_set_ghost_mat(_ghost_node, _ghost_mat_snap)
		_ghost_node.visible = show_ghost

	if not _show_gizmos:
		if _show_chunk_bounds and _chunker_script != null:
			_draw_all_chunk_aabbs()
		_gizmo.end_draw()
		return

	if _mode == "grid":
		var center: Vector3 = _hover_hit["position"] if bool(_hover_hit.get("hit", false)) else Vector3(0.0, 0.20, 0.0)
		_gizmo.draw_grid_patch(center, _grid_step, 4, KitSnapGizmoOverlay.COLOR_BLUE_SOFT)
		if bool(_hover_hit.get("hit", false)):
			var snapped := KitSnapPlacementEngine.snap_grid(center, _grid_step, 0.04, false)
			_gizmo.draw_circle_ring(snapped, Vector3.UP, 0.48, KitSnapGizmoOverlay.COLOR_BLUE, 28)

	elif _mode == "sockets" and _socket_script != null:
		# Clean minimal sockets: highlight elevated structural/edge sockets (zero cluttered floor noise!)
		var dst_socks: Array = _socket_script.call(&"collect_sockets_in_subtree", _placed_root)
		var active_pos := _showcase_socket_pos if (_showcase_ghost and not _user_hovering) else Vector3.INF
		if _user_hovering and bool(_active_socket_snap.get("found", false)):
			active_pos = _active_socket_snap["dst_pos"]
		for s in dst_socks:
			var xf: Transform3D = s["global_transform"]
			var stype := String(s["type"])
			if stype == "floor" and xf.origin.y < 0.5:
				continue
			var is_act := active_pos != Vector3.INF and xf.origin.distance_to(active_pos) < 0.08
			var show_near := active_pos == Vector3.INF or xf.origin.distance_to(active_pos) < 4.5 or stype == "wall"
			if show_near:
				_gizmo.draw_socket_marker(xf.origin, -xf.basis.z, is_act)
		if active_pos != Vector3.INF and _ghost_node != null and _ghost_node.visible:
			_gizmo.draw_socket_marker(active_pos, Vector3.RIGHT, true)
			_gizmo.draw_line(active_pos, _ghost_node.global_position + Vector3(-1.0, 0.0, 0.0), KitSnapGizmoOverlay.COLOR_TERRACOTTA)
			# Subtle bounding wireframe around snapped ghost module
			var ga := AABB(_ghost_node.global_position + Vector3(-1.02, 0.0, -0.24), Vector3(2.04, 2.70, 0.48))
			_gizmo.draw_aabb(ga, KitSnapGizmoOverlay.COLOR_TERRACOTTA)

	elif _mode == "spline" and _spline_path != null:
		_gizmo.draw_curve(_spline_path.curve, _spline_path.global_transform, KitSnapGizmoOverlay.COLOR_BLUE, 56)
		for i in _spline_path.curve.point_count:
			var pt := _spline_path.global_transform * _spline_path.curve.get_point_position(i)
			_gizmo.draw_diamond(pt + Vector3(0, 0.14, 0), 0.24, KitSnapGizmoOverlay.COLOR_TERRACOTTA)

	elif _mode == "foliage":
		if bool(_hover_hit.get("hit", false)):
			var col := KitSnapGizmoOverlay.COLOR_TERRACOTTA if _brush_erase else KitSnapGizmoOverlay.COLOR_BLUE
			_gizmo.draw_circle_ring(_hover_hit["position"] + Vector3(0, 0.08, 0), _hover_hit["normal"], _brush_radius, col, 40)

	if _show_chunk_bounds and _chunker_script != null:
		_draw_all_chunk_aabbs()
	if _mode != "spline" and _spline_path != null:
		_gizmo.draw_curve(_spline_path.curve, _spline_path.global_transform, KitSnapGizmoOverlay.COLOR_BLUE_SOFT, 44)

	_gizmo.end_draw()


func _draw_all_chunk_aabbs() -> void:
	for cont in [_foliage_container, _cypress_container]:
		if cont == null:
			continue
		var aabbs: Array = _chunker_script.call(&"get_chunk_aabbs", cont)
		for a in aabbs:
			_gizmo.draw_aabb(a, KitSnapGizmoOverlay.COLOR_BLUE)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: _set_mode("grid")
			KEY_2:
				if _has_pro: _set_mode("sockets")
			KEY_3:
				if _has_pro: _set_mode("spline")
			KEY_4:
				if _has_pro: _set_mode("foliage")
			KEY_R:
				_manual_yaw_deg = fmod(_manual_yaw_deg + 90.0, 360.0)
				_set_status("Yaw: %d°" % int(_manual_yaw_deg))
			KEY_Z:
				if event.ctrl_pressed:
					_undo.undo(); _refresh_stats()
			KEY_Y:
				if event.ctrl_pressed:
					_undo.redo(); _refresh_stats()

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_desired_dist = clampf(_cam_desired_dist - 1.2, 6.5, 30.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_desired_dist = clampf(_cam_desired_dist + 1.2, 6.5, 30.0)
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_orbiting = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_user_hovering = true
				_update_hover(mb.position)
				if _mode == "foliage" and _brush != null and _foliage_container != null:
					_begin_demo_foliage()
					_painting = true
				elif _mode == "grid" or _mode == "sockets":
					_place_at_hover()
			else:
				if _painting and _brush != null:
					_brush.call(&"end_stroke", _undo)
					_painting = false
					_refresh_stats()

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _orbiting:
			_cam_desired_yaw -= mm.relative.x * 0.008
			_cam_desired_pitch = clampf(_cam_desired_pitch + mm.relative.y * 0.006, deg_to_rad(10.0), deg_to_rad(75.0))
		else:
			_user_hovering = true
			_update_hover(mm.position)
			if _painting and _mode == "foliage" and bool(_hover_hit.get("hit", false)):
				_dab_demo_foliage(_hover_hit["position"])


func _update_hover(screen_pos: Vector2) -> void:
	var origin := _camera.project_ray_origin(screen_pos)
	var dir := _camera.project_ray_normal(screen_pos)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 120.0)
	var r := space.intersect_ray(q)
	if r.is_empty():
		var ip = Plane(Vector3.UP, 0.0).intersects_ray(origin, dir)
		if ip == null:
			_hover_hit = {"hit": false}
		else:
			_hover_hit = {"hit": true, "position": ip, "normal": Vector3.UP}
	else:
		_hover_hit = {"hit": true, "position": r["position"], "normal": r["normal"]}

	_active_socket_snap = {"found": false}
	if _mode == "sockets" and _socket_script != null and bool(_hover_hit.get("hit", false)):
		var dst_socks: Array = _socket_script.call(&"collect_sockets_in_subtree", _placed_root)
		var ps := ResourceLoader.load(_selected_asset) as PackedScene
		if ps != null:
			var tmp := ps.instantiate() as Node3D
			if tmp != null:
				var src_socks: Array = _socket_script.call(&"collect_local_sockets", tmp)
				_active_socket_snap = _socket_script.call(
					&"find_best_socket_snap", _hover_hit["position"], src_socks, dst_socks, 2.2, deg_to_rad(_manual_yaw_deg), 0
				)
				tmp.free()


func _place_at_hover() -> void:
	if not bool(_hover_hit.get("hit", false)):
		return
	var ps := ResourceLoader.load(_selected_asset) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return
	if _mode == "sockets" and bool(_active_socket_snap.get("found", false)):
		inst.transform = _active_socket_snap["transform"]
		_set_status("Snapped via %s -> %s" % [_active_socket_snap["src_name"], _active_socket_snap["dst_name"]])
	else:
		inst.transform = KitSnapPlacementEngine.compute_placement_transform(
			_hover_hit["position"], _hover_hit["normal"],
			{"grid_snap": true, "grid_step": _grid_step, "yaw_deg": _manual_yaw_deg, "align_normal": false}
		)
		_set_status("Grid placed: %s" % _selected_asset.get_file())
	_undo.place_instance(_placed_root, inst, null, "Place Module")
	_refresh_stats()


func _begin_demo_foliage() -> void:
	_brush.set(&"brush_radius", _brush_radius)
	_brush.set(&"density", 4)
	_brush.set(&"min_spacing", 0.72)
	_brush.set(&"max_slope_deg", _brush_max_slope)
	_brush.set(&"erase_mode", _brush_erase)
	_brush.call(&"begin_stroke", _foliage_container, _bush_mesh, _bush_mat, null)
	if bool(_hover_hit.get("hit", false)):
		_dab_demo_foliage(_hover_hit["position"])


func _dab_demo_foliage(pos: Vector3) -> void:
	var sample_cb := func(pxz: Vector3) -> Dictionary:
		var y := _terrain_height(pxz.x, pxz.z)
		var eps := 0.25
		var hx := _terrain_height(pxz.x + eps, pxz.z) - _terrain_height(pxz.x - eps, pxz.z)
		var hz := _terrain_height(pxz.x, pxz.z + eps) - _terrain_height(pxz.x, pxz.z - eps)
		var n := Vector3(-hx, 2.0 * eps, -hz).normalized()
		return {"hit": true, "position": Vector3(pxz.x, y, pxz.z), "normal": n}
	_brush.call(&"paint_dab", pos, sample_cb)
	_refresh_stats()


func _set_mode(m: String) -> void:
	_mode = m
	for k in _mode_buttons.keys():
		(_mode_buttons[k] as Button).button_pressed = (k == m)
	_rebuild_mode_controls()
	_set_status("Mode: %s" % m.capitalize())


func _apply_camera_preset(preset: String, instant: bool = false) -> void:
	match preset:
		"hero_clean":
			_cam_desired_target = Vector3(0.6, 1.35, -0.7)
			_cam_desired_yaw = deg_to_rad(30.0)
			_cam_desired_pitch = deg_to_rad(23.0)
			_cam_desired_dist = 18.8
		"hero":
			_cam_desired_target = Vector3(2.4, 1.35, -0.7)
			_cam_desired_yaw = deg_to_rad(32.0)
			_cam_desired_pitch = deg_to_rad(25.0)
			_cam_desired_dist = 22.0
		"sockets":
			_cam_desired_target = Vector3(2.8, 1.45, -2.8)
			_cam_desired_yaw = deg_to_rad(26.0)
			_cam_desired_pitch = deg_to_rad(20.0)
			_cam_desired_dist = 11.4
		"spline":
			_cam_desired_target = Vector3(1.8, 0.70, 3.8)
			_cam_desired_yaw = deg_to_rad(20.0)
			_cam_desired_pitch = deg_to_rad(26.0)
			_cam_desired_dist = 13.8
		"foliage":
			_cam_desired_target = Vector3(2.2, 1.15, -5.0)
			_cam_desired_yaw = deg_to_rad(14.0)
			_cam_desired_pitch = deg_to_rad(26.0)
			_cam_desired_dist = 20.4
		"overview":
			_cam_desired_target = Vector3(2.2, 0.85, -0.3)
			_cam_desired_yaw = deg_to_rad(38.0)
			_cam_desired_pitch = deg_to_rad(42.0)
			_cam_desired_dist = 24.8
	if instant:
		_cam_target = _cam_desired_target
		_cam_yaw = _cam_desired_yaw
		_cam_pitch = _cam_desired_pitch
		_cam_dist = _cam_desired_dist


func _run_demo_action(action: String) -> void:
	match action:
		"place_socket":
			if _socket_script != null:
				_set_mode("sockets")
				_showcase_ghost = false
				var ps := ResourceLoader.load(ASSETS_DIR + "wall_limestone_2m.tscn") as PackedScene
				var inst := ps.instantiate() as Node3D
				inst.position = _showcase_anchor
				_undo.place_instance(_placed_root, inst, null, "Demo Socket Snap")
				_set_status("Magnetic socket snapped wall_limestone_2m")
				_refresh_stats()
		"rebuild_spline":
			if _spline_script != null:
				_spline_spacing = 1.45 if _spline_spacing > 1.7 else 2.15
				_rebuild_spline_now(true)
				_set_status("Spline rebuilt: spacing %.2fm" % _spline_spacing)
		"paint_foliage":
			if _brush != null and _foliage_container != null:
				_brush_erase = false
				_begin_demo_foliage()
				_dab_demo_foliage(Vector3(-5.8, 0.6, -5.6))
				_dab_demo_foliage(Vector3(6.2, 0.6, -5.2))
				_brush.call(&"end_stroke", _undo)
				_set_status("Painted foliage into spatial MultiMesh chunks")
				_refresh_stats()
		"undo":
			_undo.undo(); _refresh_stats()
		"redo":
			_undo.redo(); _refresh_stats()
		"reset":
			_showcase_ghost = true
			_user_hovering = false
			_build_initial_diorama()
			_apply_camera_preset("hero", false)
			_set_status("Courtyard Studio reset")
			_refresh_stats()


func _refresh_stats() -> void:
	var objs := _placed_root.get_child_count() if _placed_root != null else 0
	var chunks := 0
	var mm_inst := 0
	if _chunker_script != null:
		for cont in [_foliage_container, _cypress_container]:
			if cont == null:
				continue
			var st: Dictionary = _chunker_script.call(&"get_stats", cont)
			chunks += int(st["chunks"])
			mm_inst += int(st["instances"])
	var fps := int(Engine.get_frames_per_second())
	if _stats_label != null:
		_stats_label.text = "Objects: %d   MultiMesh: %d\nChunks: %d   FPS: %d" % [objs, mm_inst, chunks, fps]


func _get_stats_json() -> String:
	var objs := _placed_root.get_child_count() if _placed_root != null else 0
	var chunks := 0
	var mm_inst := 0
	if _chunker_script != null:
		for cont in [_foliage_container, _cypress_container]:
			if cont == null:
				continue
			var st: Dictionary = _chunker_script.call(&"get_stats", cont)
			chunks += int(st["chunks"])
			mm_inst += int(st["instances"])
	return JSON.stringify({
		"mode": _mode,
		"fps": int(Engine.get_frames_per_second()),
		"objects": objs,
		"instances": mm_inst,
		"chunks": chunks,
		"gizmos": _show_gizmos,
		"chunk_bounds": _show_chunk_bounds,
		"pro": _has_pro,
	})


func _register_js_bridge() -> void:
	if not OS.has_feature("web"):
		return
	var win := JavaScriptBridge.get_interface("window")
	if win == null:
		return
	_js_bridge_cb = JavaScriptBridge.create_callback(_on_js_cmd)
	win._ksDemoDispatch = _js_bridge_cb
	JavaScriptBridge.eval("window._ksLastStats = ''; window.ksDemoCmd = function(c,a,b,d){ window._ksDemoDispatch(c,a,b,d); return c === 'get_stats' ? window._ksLastStats : 'ok'; };")


func _on_js_cmd(args: Array) -> Variant:
	if args.is_empty():
		return ""
	var cmd := String(args[0])
	var arg1: Variant = args[1] if args.size() > 1 else null
	match cmd:
		"set_mode":
			_set_mode(String(arg1))
		"set_camera":
			_apply_camera_preset(String(arg1), true)
		"set_orbit":
			# set_orbit(yaw_deg, pitch_deg, dist)
			if args.size() >= 4:
				_cam_desired_yaw = deg_to_rad(float(args[1]))
				_cam_desired_pitch = deg_to_rad(float(args[2]))
				_cam_desired_dist = float(args[3])
				_cam_yaw = _cam_desired_yaw
				_cam_pitch = _cam_desired_pitch
				_cam_dist = _cam_desired_dist
		"toggle_gizmos":
			_show_gizmos = bool(arg1)
		"toggle_chunk_bounds":
			_show_chunk_bounds = bool(arg1)
			if _bounds_btn != null:
				_bounds_btn.button_pressed = _show_chunk_bounds
		"show_showcase_ghost":
			_showcase_ghost = bool(arg1)
			_user_hovering = false
		"set_hud":
			if _hud_root != null:
				_hud_root.visible = bool(arg1)
		"demo_action":
			_run_demo_action(String(arg1))
		"get_stats":
			var sj := _get_stats_json()
			if OS.has_feature("web"):
				JavaScriptBridge.eval("window._ksLastStats = JSON.stringify(%s);" % sj)
			return sj
	return "ok"


func _set_status(msg: String) -> void:
	if _status_label != null:
		_status_label.text = msg


# ---------- Editorial HUD (<= 1060px effective width at 1100x720, zero scrollbars) ----------

func _make_stylebox(bg: Color, border: Color, radius: int = 6, bw: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


func _style_checkbox(cb: CheckBox) -> void:
	for fc in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
		cb.add_theme_color_override(fc, COL_INK)
	cb.add_theme_font_size_override("font_size", 11)


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "HUDLayer"
	add_child(_hud_layer)

	_hud_root = Control.new()
	_hud_root.name = "HUDRoot"
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_hud_root)

	# Top editorial bar
	var top_panel := PanelContainer.new()
	top_panel.anchor_left = 0.0
	top_panel.anchor_right = 1.0
	top_panel.offset_left = 10.0
	top_panel.offset_top = 8.0
	top_panel.offset_right = -10.0
	top_panel.offset_bottom = 50.0
	top_panel.add_theme_stylebox_override("panel", _make_stylebox(COL_BG, COL_BORDER, 8, 1))
	_hud_root.add_child(top_panel)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	top_panel.add_child(top_row)

	var dot := ColorRect.new()
	dot.color = COL_ACCENT
	dot.custom_minimum_size = Vector2(8, 8)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(dot)

	var title := Label.new()
	title.text = "KitSnap 3D · Courtyard Studio"
	title.add_theme_color_override("font_color", COL_INK)
	title.add_theme_font_size_override("font_size", 14)
	top_row.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(spacer)

	var modes := [["grid", "1 Grid/Surface"]]
	if _has_pro:
		modes.append(["sockets", "2 Sockets"])
		modes.append(["spline", "3 Spline"])
		modes.append(["foliage", "4 Foliage"])

	for m in modes:
		var b := _make_pill_button(m[1], true)
		var key: String = m[0]
		b.pressed.connect(func() -> void: _set_mode(key))
		top_row.add_child(b)
		_mode_buttons[key] = b

	var undo_btn := _make_pill_button("Undo", false)
	undo_btn.pressed.connect(func() -> void: _run_demo_action("undo"))
	top_row.add_child(undo_btn)

	var redo_btn := _make_pill_button("Redo", false)
	redo_btn.pressed.connect(func() -> void: _run_demo_action("redo"))
	top_row.add_child(redo_btn)

	if _has_pro:
		_bounds_btn = _make_pill_button("Chunk Bounds", true)
		_bounds_btn.button_pressed = _show_chunk_bounds
		_bounds_btn.toggled.connect(func(v: bool) -> void: _show_chunk_bounds = v)
		top_row.add_child(_bounds_btn)

	var reset_btn := _make_pill_button("Reset", false)
	reset_btn.pressed.connect(func() -> void: _run_demo_action("reset"))
	top_row.add_child(reset_btn)

	# Right compact Asset Zoo & Controls sidebar (252px)
	var side_panel := PanelContainer.new()
	side_panel.anchor_left = 1.0
	side_panel.anchor_right = 1.0
	side_panel.anchor_top = 0.0
	side_panel.anchor_bottom = 1.0
	side_panel.offset_left = -262.0
	side_panel.offset_right = -10.0
	side_panel.offset_top = 58.0
	side_panel.offset_bottom = -10.0
	side_panel.add_theme_stylebox_override("panel", _make_stylebox(COL_PANEL, COL_BORDER, 8, 1))
	_hud_root.add_child(side_panel)

	var side_vbox := VBoxContainer.new()
	side_vbox.add_theme_constant_override("separation", 5)
	side_panel.add_child(side_vbox)

	var zoo_hdr := Label.new()
	zoo_hdr.text = "ASSET ZOO (%d MODULES)" % _zoo.entries.size()
	zoo_hdr.add_theme_color_override("font_color", COL_MUTED)
	zoo_hdr.add_theme_font_size_override("font_size", 11)
	side_vbox.add_child(zoo_hdr)

	var cat_row := HBoxContainer.new()
	cat_row.add_theme_constant_override("separation", 3)
	for cat_info in [["All", "All"], ["Structure", "Struct"], ["Ground", "Ground"], ["Foliage", "Nature"]]:
		var cb := _make_pill_button(cat_info[1], true)
		cb.add_theme_font_size_override("font_size", 10)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ckey: String = cat_info[0]
		cb.pressed.connect(func() -> void:
			_zoo_category = ckey
			_refresh_zoo_grid()
		)
		cat_row.add_child(cb)
		_cat_buttons[ckey] = cb
	side_vbox.add_child(cat_row)

	_zoo_grid = GridContainer.new()
	_zoo_grid.columns = 3
	_zoo_grid.add_theme_constant_override("h_separation", 4)
	_zoo_grid.add_theme_constant_override("v_separation", 4)
	side_vbox.add_child(_zoo_grid)
	_refresh_zoo_grid()

	side_vbox.add_child(HSeparator.new())

	_mode_controls_box = VBoxContainer.new()
	_mode_controls_box.add_theme_constant_override("separation", 5)
	_mode_controls_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_vbox.add_child(_mode_controls_box)

	side_vbox.add_child(HSeparator.new())

	_stats_label = Label.new()
	_stats_label.add_theme_color_override("font_color", COL_INK)
	_stats_label.add_theme_font_size_override("font_size", 11)
	side_vbox.add_child(_stats_label)

	_status_label = Label.new()
	_status_label.text = "RMB orbit · Wheel zoom · LMB act"
	_status_label.add_theme_color_override("font_color", COL_MUTED)
	_status_label.add_theme_font_size_override("font_size", 10)
	_status_label.clip_text = true
	side_vbox.add_child(_status_label)


func _refresh_zoo_grid() -> void:
	for k in _cat_buttons.keys():
		(_cat_buttons[k] as Button).button_pressed = (k == _zoo_category)
	for c in _zoo_grid.get_children():
		_zoo_grid.remove_child(c)
		c.queue_free()
	_thumb_buttons.clear()

	var cat := "" if _zoo_category == "All" else _zoo_category
	var entries := _zoo.filter_entries("", false, cat)
	for e in entries:
		var path: String = String(e["path"])
		var holder := VBoxContainer.new()
		holder.add_theme_constant_override("separation", 1)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(74, 50)
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.tooltip_text = String(e["name"])
		btn.toggle_mode = true
		btn.button_pressed = (path == _selected_asset)
		btn.add_theme_stylebox_override("normal", _make_stylebox(Color(0.95, 0.93, 0.89), COL_BORDER, 5, 1))
		btn.add_theme_stylebox_override("pressed", _make_stylebox(Color(0.98, 0.90, 0.86), COL_ACCENT, 5, 2))
		var tex := _thumb_queue.request_thumbnail(path) if _thumb_queue != null else null
		if tex != null:
			btn.icon = tex
		btn.pressed.connect(func() -> void: _select_zoo_asset(path))
		holder.add_child(btn)

		var lbl := Label.new()
		lbl.text = _short_name(String(e["slug"]))
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.clip_text = true
		lbl.add_theme_color_override("font_color", COL_MUTED)
		lbl.add_theme_font_size_override("font_size", 9)
		holder.add_child(lbl)

		_zoo_grid.add_child(holder)
		_thumb_buttons[path] = btn


static func _short_name(slug: String) -> String:
	return slug.replace("_2x2", "").replace("_2m", "").replace("_cluster", "").replace("_courtyard", "").replace("_limestone", "").replace("_terracotta", "").replace("_corner", "").replace("_terrace", "").replace("_beam", "").replace("_timber", "").replace("_olive", "").replace("_post", "").capitalize()


func _make_pill_button(text: String, toggle: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = toggle
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", COL_INK)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _make_stylebox(Color(1.0, 1.0, 1.0, 0.92), COL_BORDER, 5, 1))
	b.add_theme_stylebox_override("hover", _make_stylebox(Color(0.96, 0.94, 0.90), COL_BLUE, 5, 1))
	b.add_theme_stylebox_override("pressed", _make_stylebox(COL_INK, COL_INK, 5, 1))
	return b


func _select_zoo_asset(path: String) -> void:
	_selected_asset = path
	_rebuild_ghost_for(path)
	for p in _thumb_buttons.keys():
		(_thumb_buttons[p] as Button).button_pressed = (p == path)
	_set_status("Asset: %s" % path.get_file().get_basename())


func _on_thumb_ready(path: String, tex: Texture2D) -> void:
	if _thumb_buttons.has(path):
		var b: Button = _thumb_buttons[path]
		if is_instance_valid(b):
			b.icon = tex


func _rebuild_mode_controls() -> void:
	if _mode_controls_box == null:
		return
	for c in _mode_controls_box.get_children():
		_mode_controls_box.remove_child(c)
		c.queue_free()

	var hdr := Label.new()
	hdr.add_theme_color_override("font_color", COL_ACCENT if _mode == "sockets" else COL_BLUE)
	hdr.add_theme_font_size_override("font_size", 11)
	_mode_controls_box.add_child(hdr)

	if _mode == "grid":
		hdr.text = "GRID / SURFACE SNAP"
		var step_lbl := Label.new(); step_lbl.text = "Metric Step: %.2f m (R = rotate 90°)" % _grid_step
		step_lbl.add_theme_font_size_override("font_size", 11); step_lbl.add_theme_color_override("font_color", COL_INK)
		_mode_controls_box.add_child(step_lbl)
		var row := HBoxContainer.new()
		for s in [0.5, 1.0, 2.0]:
			var b := _make_pill_button("%.1fm" % s, false)
			var sv: float = s
			b.pressed.connect(func() -> void: _grid_step = sv; _rebuild_mode_controls())
			row.add_child(b)
		_mode_controls_box.add_child(row)

	elif _mode == "sockets":
		hdr.text = "MAGNETIC SOCKETS (Marker3D)"
		var info := Label.new()
		info.text = "Hover near terracotta sockets to preview ghost snap. Click LMB to lock."
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_theme_font_size_override("font_size", 11)
		info.add_theme_color_override("font_color", COL_MUTED)
		_mode_controls_box.add_child(info)
		var snap_btn := _make_pill_button("Snap Demo Wall Module", false)
		snap_btn.pressed.connect(func() -> void: _run_demo_action("place_socket"))
		_mode_controls_box.add_child(snap_btn)

	elif _mode == "spline":
		hdr.text = "PATH3D SPLINE PLACER"
		var sp_lbl := Label.new(); sp_lbl.text = "Fence Spacing: %.2f m" % _spline_spacing
		sp_lbl.add_theme_font_size_override("font_size", 11); sp_lbl.add_theme_color_override("font_color", COL_INK)
		_mode_controls_box.add_child(sp_lbl)
		var sl := HSlider.new(); sl.min_value = 1.2; sl.max_value = 3.2; sl.step = 0.1; sl.value = _spline_spacing
		sl.value_changed.connect(func(v: float) -> void:
			_spline_spacing = v
			sp_lbl.text = "Fence Spacing: %.2f m" % v
			_rebuild_spline_now(false)
		)
		_mode_controls_box.add_child(sl)
		var fol := CheckBox.new(); fol.text = "Follow Curve Tangent"; fol.button_pressed = _spline_follow
		_style_checkbox(fol)
		fol.toggled.connect(func(v: bool) -> void: _spline_follow = v; _rebuild_spline_now(false))
		_mode_controls_box.add_child(fol)
		var bake := _make_pill_button("Bake Native (Strip Meta)", false)
		bake.pressed.connect(func() -> void:
			if _spline_script != null:
				var cnt: int = int(_spline_script.call(&"bake_native", _spline_path))
				_set_status("Baked %d pure native nodes" % cnt)
		)
		_mode_controls_box.add_child(bake)

	elif _mode == "foliage":
		hdr.text = "MULTIMESH FOLIAGE CHUNKS"
		var rad_lbl := Label.new(); rad_lbl.text = "Brush Radius: %.1f m" % _brush_radius
		rad_lbl.add_theme_font_size_override("font_size", 11); rad_lbl.add_theme_color_override("font_color", COL_INK)
		_mode_controls_box.add_child(rad_lbl)
		var rsl := HSlider.new(); rsl.min_value = 1.0; rsl.max_value = 6.0; rsl.step = 0.25; rsl.value = _brush_radius
		rsl.value_changed.connect(func(v: float) -> void: _brush_radius = v; rad_lbl.text = "Brush Radius: %.1f m" % v)
		_mode_controls_box.add_child(rsl)
		var er := CheckBox.new(); er.text = "Erase Mode (auto-cull empty)"; er.button_pressed = _brush_erase
		_style_checkbox(er)
		er.toggled.connect(func(v: bool) -> void: _brush_erase = v)
		_mode_controls_box.add_child(er)
		var pbtn := _make_pill_button("Paint Sample Cluster", false)
		pbtn.pressed.connect(func() -> void: _run_demo_action("paint_foliage"))
		_mode_controls_box.add_child(pbtn)
