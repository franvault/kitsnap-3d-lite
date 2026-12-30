@tool
class_name KitSnapPlacementEngine
extends RefCounted

## Core pure-GDScript placement math:
## - Metric Grid Snap (0.25 / 0.5 / 1.0 / 2.0 / 4.0 m)
## - Surface Normal Alignment (gimbal-lock safe)
## - Vertex Snap against nearby MeshInstance3D world vertices
## - Optional Random Yaw Step & Random Uniform Scale

static func snap_grid(pos: Vector3, grid_step: float, y_offset: float = 0.0, snap_y: bool = false) -> Vector3:
	var step := maxf(grid_step, 0.001)
	var out := Vector3(
		roundf(pos.x / step) * step,
		(roundf(pos.y / step) * step) if snap_y else pos.y,
		roundf(pos.z / step) * step
	)
	out.y += y_offset
	return out


static func align_to_normal(normal: Vector3, yaw_rad: float = 0.0) -> Basis:
	var up := normal.normalized()
	if up.length_squared() < 0.0001:
		up = Vector3.UP
	var ref_fwd := Vector3.FORWARD
	if absf(up.dot(ref_fwd)) > 0.995:
		ref_fwd = Vector3.RIGHT
	var right := up.cross(ref_fwd).normalized()
	var fwd := right.cross(up).normalized()
	var aligned := Basis(right, up, fwd).orthonormalized()
	if absf(yaw_rad) > 0.0001:
		aligned = aligned * Basis(Vector3.UP, yaw_rad)
	return aligned.orthonormalized()


static func find_vertex_snap(hit_pos: Vector3, candidates_world: PackedVector3Array, radius: float = 0.45) -> Dictionary:
	var best_dist_sq := radius * radius
	var best_pos := hit_pos
	var found := false
	for v in candidates_world:
		var d_sq := hit_pos.distance_squared_to(v)
		if d_sq <= best_dist_sq:
			best_dist_sq = d_sq
			best_pos = v
			found = true
	return {
		"snapped": found,
		"position": best_pos,
		"distance": sqrt(best_dist_sq) if found else -1.0,
	}


static func sample_mesh_vertices_world(mesh_instance: MeshInstance3D, max_samples: int = 512) -> PackedVector3Array:
	var out := PackedVector3Array()
	if mesh_instance == null or mesh_instance.mesh == null:
		return out
	var xf := mesh_instance.global_transform
	var mesh := mesh_instance.mesh
	var surf_count := mesh.get_surface_count()
	for s in surf_count:
		var arrays := mesh.surface_get_arrays(s)
		if arrays.size() <= Mesh.ARRAY_VERTEX:
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if verts.is_empty():
			continue
		var stride := maxi(1, int(ceil(float(verts.size()) / float(max_samples))))
		for i in range(0, verts.size(), stride):
			out.append(xf * verts[i])
			if out.size() >= max_samples:
				return out
	return out


static func apply_random_variation(base_basis: Basis, yaw_step_deg: float, scale_range: Vector2, rng: RandomNumberGenerator) -> Basis:
	var out := base_basis
	if yaw_step_deg > 0.001 and rng != null:
		var steps := maxi(1, int(round(360.0 / yaw_step_deg)))
		var picked := rng.randi_range(0, steps - 1)
		out = out * Basis(Vector3.UP, deg_to_rad(float(picked) * yaw_step_deg))
	if rng != null:
		var s_min := minf(scale_range.x, scale_range.y)
		var s_max := maxf(scale_range.x, scale_range.y)
		if absf(s_max - s_min) > 0.0001:
			var sc := rng.randf_range(s_min, s_max)
			out = out.scaled(Vector3.ONE * sc)
		elif absf(s_min - 1.0) > 0.0001:
			out = out.scaled(Vector3.ONE * s_min)
	return out


static func compute_placement_transform(
	hit_pos: Vector3,
	hit_normal: Vector3,
	settings: Dictionary,
	vertex_candidates: PackedVector3Array = PackedVector3Array()
) -> Transform3D:
	var pos := hit_pos
	var use_vertex: bool = bool(settings.get("vertex_snap", false))
	var use_grid: bool = bool(settings.get("grid_snap", true))
	var align_normal: bool = bool(settings.get("align_normal", false))
	var grid_step: float = float(settings.get("grid_step", 1.0))
	var y_offset: float = float(settings.get("y_offset", 0.0))
	var yaw_deg: float = float(settings.get("yaw_deg", 0.0))
	var snap_y: bool = bool(settings.get("snap_y", false))

	var snapped_vertex := false
	if use_vertex and not vertex_candidates.is_empty():
		var vres := find_vertex_snap(hit_pos, vertex_candidates, float(settings.get("vertex_radius", 0.45)))
		if bool(vres["snapped"]):
			pos = vres["position"]
			snapped_vertex = true

	if not snapped_vertex and use_grid:
		pos = snap_grid(pos, grid_step, y_offset, snap_y)
	else:
		pos.y += y_offset

	var basis := align_to_normal(hit_normal, deg_to_rad(yaw_deg)) if align_normal else Basis(Vector3.UP, deg_to_rad(yaw_deg))
	return Transform3D(basis, pos)
