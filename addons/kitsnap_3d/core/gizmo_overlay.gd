@tool
class_name KitSnapGizmoOverlay
extends MeshInstance3D

## Crisp immediate-mode 3D gizmo overlay using KitSnap 3D editorial palette:
## - Terracotta #C84B24 for magnetic sockets & active connectors
## - Architectural Blue #1E5C78 for metric grid, spline path, brush ring, chunk AABBs

const COLOR_TERRACOTTA := Color(0.784, 0.275, 0.125, 1.0) # #C84620
const COLOR_TERRACOTTA_SOFT := Color(0.784, 0.275, 0.125, 0.72)
const COLOR_BLUE := Color(0.086, 0.314, 0.431, 0.98) # #16506E
const COLOR_BLUE_SOFT := Color(0.086, 0.314, 0.431, 0.62)
const COLOR_INK := Color(0.094, 0.102, 0.110, 0.80) # #181A1C

var _imm: ImmediateMesh
var _mat: StandardMaterial3D


func _init() -> void:
	name = "KitSnapGizmoOverlay"
	_imm = ImmediateMesh.new()
	mesh = _imm
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.vertex_color_use_as_albedo = true
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.no_depth_test = true
	_mat.render_priority = 4
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func begin_draw() -> void:
	_imm.clear_surfaces()
	_imm.surface_begin(Mesh.PRIMITIVE_LINES, _mat)


func end_draw() -> void:
	_imm.surface_end()


func clear() -> void:
	_imm.clear_surfaces()


func draw_line(a: Vector3, b: Vector3, color: Color) -> void:
	_imm.surface_set_color(color)
	_imm.surface_add_vertex(a)
	_imm.surface_set_color(color)
	_imm.surface_add_vertex(b)


func draw_aabb(aabb: AABB, color: Color) -> void:
	var p := aabb.position
	var s := aabb.size
	var c0 := p
	var c1 := p + Vector3(s.x, 0, 0)
	var c2 := p + Vector3(s.x, 0, s.z)
	var c3 := p + Vector3(0, 0, s.z)
	var c4 := p + Vector3(0, s.y, 0)
	var c5 := p + Vector3(s.x, s.y, 0)
	var c6 := p + Vector3(s.x, s.y, s.z)
	var c7 := p + Vector3(0, s.y, s.z)
	draw_line(c0, c1, color); draw_line(c1, c2, color); draw_line(c2, c3, color); draw_line(c3, c0, color)
	draw_line(c4, c5, color); draw_line(c5, c6, color); draw_line(c6, c7, color); draw_line(c7, c4, color)
	draw_line(c0, c4, color); draw_line(c1, c5, color); draw_line(c2, c6, color); draw_line(c3, c7, color)


func draw_diamond(center: Vector3, radius: float, color: Color) -> void:
	var top := center + Vector3(0, radius, 0)
	var bot := center + Vector3(0, -radius, 0)
	var n := center + Vector3(0, 0, -radius)
	var s := center + Vector3(0, 0, radius)
	var e := center + Vector3(radius, 0, 0)
	var w := center + Vector3(-radius, 0, 0)
	draw_line(top, n, color); draw_line(top, s, color); draw_line(top, e, color); draw_line(top, w, color)
	draw_line(bot, n, color); draw_line(bot, s, color); draw_line(bot, e, color); draw_line(bot, w, color)
	draw_line(n, e, color); draw_line(e, s, color); draw_line(s, w, color); draw_line(w, n, color)


func draw_socket_marker(pos: Vector3, fwd: Vector3, active: bool = false) -> void:
	var r := 0.22 if active else 0.14
	var col := COLOR_TERRACOTTA if active else COLOR_TERRACOTTA_SOFT
	draw_diamond(pos, r, col)
	if fwd.length_squared() > 0.001:
		draw_line(pos, pos + fwd.normalized() * (0.48 if active else 0.30), col)


func draw_circle_ring(center: Vector3, normal: Vector3, radius: float, color: Color, segments: int = 36) -> void:
	var basis := KitSnapPlacementEngine.align_to_normal(normal, 0.0)
	var prev := center + basis.x * radius
	for i in range(1, segments + 1):
		var ang := (float(i) / float(segments)) * TAU
		var pt := center + (basis.x * cos(ang) + basis.z * sin(ang)) * radius
		draw_line(prev, pt, color)
		prev = pt


func draw_grid_patch(center: Vector3, step: float, half_cells: int = 4, color: Color = COLOR_BLUE_SOFT) -> void:
	var snapped := KitSnapPlacementEngine.snap_grid(center, step, 0.025, false)
	var extent := float(half_cells) * step
	for i in range(-half_cells, half_cells + 1):
		var off := float(i) * step
		draw_line(snapped + Vector3(off, 0, -extent), snapped + Vector3(off, 0, extent), color)
		draw_line(snapped + Vector3(-extent, 0, off), snapped + Vector3(extent, 0, off), color)


func draw_curve(curve: Curve3D, world_xf: Transform3D, color: Color = COLOR_BLUE, steps: int = 48) -> void:
	if curve == null or curve.get_baked_length() <= 0.01:
		return
	var total := curve.get_baked_length()
	var prev := world_xf * curve.sample_baked(0.0) + Vector3(0, 0.08, 0)
	for i in range(1, steps + 1):
		var d := (float(i) / float(steps)) * total
		var pt := world_xf * curve.sample_baked(d) + Vector3(0, 0.08, 0)
		draw_line(prev, pt, color)
		prev = pt
