@tool
extends PanelContainer

## KitSnap 3D Editor Dock (pure GDScript, Pro/Lite separated via ResourceLoader.exists).
## Zero nagware: Pro tabs (Spline, Foliage), multi-folder picker, and favorites only appear when Pro scripts exist.

signal asset_selected(path: String)
signal settings_changed(settings: Dictionary)
signal spline_rebuild_requested(cfg: Dictionary)
signal spline_bake_requested()
signal foliage_mode_toggled(active: bool)
signal library_scan_requested(root_paths: PackedStringArray)

var _has_sockets: bool = false
var _has_spline: bool = false
var _has_foliage: bool = false

var _zoo := KitSnapAssetZoo.new()
var _library_roots: PackedStringArray = PackedStringArray(["res://"])
var _selected_path: String = ""

@onready var _tabs: TabContainer = $Margin/VBox/Tabs
@onready var _zoo_list: ItemList = $Margin/VBox/Tabs/Zoo/ZooList
@onready var _search_edit: LineEdit = $Margin/VBox/Tabs/Zoo/SearchRow/SearchEdit
@onready var _scan_btn: Button = $Margin/VBox/Tabs/Zoo/SearchRow/ScanBtn
@onready var _add_dir_btn: Button = $Margin/VBox/Tabs/Zoo/SearchRow/AddDirBtn
@onready var _category_filter: OptionButton = $Margin/VBox/Tabs/Zoo/FilterRow/CategoryFilter
@onready var _fav_only_btn: Button = $Margin/VBox/Tabs/Zoo/FilterRow/FavOnlyBtn
@onready var _star_btn: Button = $Margin/VBox/Tabs/Zoo/FilterRow/StarBtn
@onready var _grid_check: CheckBox = $Margin/VBox/Tabs/Snap/GridCheck
@onready var _grid_step: OptionButton = $Margin/VBox/Tabs/Snap/GridRow/GridStep
@onready var _normal_check: CheckBox = $Margin/VBox/Tabs/Snap/NormalCheck
@onready var _vertex_check: CheckBox = $Margin/VBox/Tabs/Snap/VertexCheck
@onready var _socket_check: CheckBox = $Margin/VBox/Tabs/Snap/SocketCheck
@onready var _ghost_check: CheckBox = $Margin/VBox/Tabs/Snap/GhostCheck
@onready var _yaw_spin: SpinBox = $Margin/VBox/Tabs/Snap/YawRow/YawSpin
@onready var _status_label: Label = $Margin/VBox/StatusLabel

var _dir_dialog: FileDialog = null

var _spline_tab: VBoxContainer = null
var _spline_spacing: SpinBox = null
var _spline_count: SpinBox = null
var _spline_mode: OptionButton = null
var _spline_follow: CheckBox = null
var _spline_upright: CheckBox = null

var _foliage_tab: VBoxContainer = null
var _foliage_active: CheckBox = null
var _foliage_erase: CheckBox = null
var _foliage_radius: SpinBox = null
var _foliage_density: SpinBox = null
var _foliage_slope: SpinBox = null
var _foliage_spacing: SpinBox = null
var _foliage_chunk_size: OptionButton = null


func _ready() -> void:
	_has_sockets = ResourceLoader.exists("res://addons/kitsnap_3d/core/socket_snapping.gd")
	_has_spline = ResourceLoader.exists("res://addons/kitsnap_3d/core/spline_placer.gd")
	_has_foliage = ResourceLoader.exists("res://addons/kitsnap_3d/core/foliage_brush.gd") and ResourceLoader.exists("res://addons/kitsnap_3d/core/multimesh_chunker.gd")

	_grid_step.clear()
	for s in ["0.25 m", "0.5 m", "1.0 m", "2.0 m", "4.0 m"]:
		_grid_step.add_item(s)
	_grid_step.selected = 2 # 1.0 m

	_category_filter.clear()
	for c in ["All", "Structure", "Ground", "Spline", "Foliage", "Props"]:
		_category_filter.add_item(c)
	_category_filter.selected = 0

	_socket_check.visible = _has_sockets
	_socket_check.button_pressed = _has_sockets
	_add_dir_btn.visible = _has_sockets
	_fav_only_btn.visible = _has_sockets
	_star_btn.visible = _has_sockets

	if _has_sockets:
		_dir_dialog = FileDialog.new()
		_dir_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
		_dir_dialog.access = FileDialog.ACCESS_RESOURCES
		_dir_dialog.title = "Add Modular Library Folder"
		_dir_dialog.dir_selected.connect(_on_library_dir_added)
		add_child(_dir_dialog)
		_add_dir_btn.pressed.connect(func() -> void: _dir_dialog.popup_centered_ratio(0.55))
		_fav_only_btn.toggled.connect(func(_b: bool) -> void: _populate_zoo_list())
		_star_btn.pressed.connect(_on_toggle_selected_favorite)

	_scan_btn.pressed.connect(func() -> void:
		refresh_zoo_multi(_library_roots)
		library_scan_requested.emit(_library_roots)
	)
	_search_edit.text_changed.connect(func(_t: String) -> void: _populate_zoo_list())
	_category_filter.item_selected.connect(func(_i: int) -> void: _populate_zoo_list())
	_zoo_list.item_selected.connect(_on_zoo_selected)

	for cb in [_grid_check, _normal_check, _vertex_check, _socket_check, _ghost_check]:
		cb.toggled.connect(func(_b: bool) -> void: settings_changed.emit(get_settings()))
	_grid_step.item_selected.connect(func(_i: int) -> void: settings_changed.emit(get_settings()))
	_yaw_spin.value_changed.connect(func(_v: float) -> void: settings_changed.emit(get_settings()))

	if _has_spline:
		_build_spline_tab()
	if _has_foliage:
		_build_foliage_tab()

	refresh_zoo("res://")
	_status_label.text = "KitSnap 3D · Ready (%d assets)" % _zoo.entries.size()


func _build_spline_tab() -> void:
	_spline_tab = VBoxContainer.new()
	_spline_tab.name = "Spline"
	_spline_tab.add_theme_constant_override("separation", 6)

	var mode_row := HBoxContainer.new()
	var mode_lbl := Label.new(); mode_lbl.text = "Mode"; mode_lbl.custom_minimum_size.x = 74
	_spline_mode = OptionButton.new(); _spline_mode.add_item("Spacing"); _spline_mode.add_item("Count"); _spline_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_row.add_child(mode_lbl); mode_row.add_child(_spline_mode); _spline_tab.add_child(mode_row)

	var sp_row := HBoxContainer.new()
	var sp_lbl := Label.new(); sp_lbl.text = "Spacing (m)"; sp_lbl.custom_minimum_size.x = 74
	_spline_spacing = SpinBox.new(); _spline_spacing.min_value = 0.25; _spline_spacing.max_value = 20.0; _spline_spacing.step = 0.25; _spline_spacing.value = 2.0; _spline_spacing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_row.add_child(sp_lbl); sp_row.add_child(_spline_spacing); _spline_tab.add_child(sp_row)

	var ct_row := HBoxContainer.new()
	var ct_lbl := Label.new(); ct_lbl.text = "Count"; ct_lbl.custom_minimum_size.x = 74
	_spline_count = SpinBox.new(); _spline_count.min_value = 1; _spline_count.max_value = 200; _spline_count.step = 1; _spline_count.value = 8; _spline_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ct_row.add_child(ct_lbl); ct_row.add_child(_spline_count); _spline_tab.add_child(ct_row)

	_spline_follow = CheckBox.new(); _spline_follow.text = "Follow Curve Tangent"; _spline_follow.button_pressed = true
	_spline_upright = CheckBox.new(); _spline_upright.text = "Keep Upright (+Y)"; _spline_upright.button_pressed = true
	_spline_tab.add_child(_spline_follow); _spline_tab.add_child(_spline_upright)

	var live_note := Label.new()
	live_note.text = "Live rebuild active when moving Path3D points (0.08s debounce)."
	live_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	live_note.add_theme_font_size_override("font_size", 11)
	_spline_tab.add_child(live_note)

	var rebuild_btn := Button.new(); rebuild_btn.text = "Rebuild Selected Path3D"
	rebuild_btn.pressed.connect(func() -> void: spline_rebuild_requested.emit(get_spline_config()))
	var bake_btn := Button.new(); bake_btn.text = "Bake Native (Strip Meta)"
	bake_btn.pressed.connect(func() -> void: spline_bake_requested.emit())
	_spline_tab.add_child(rebuild_btn); _spline_tab.add_child(bake_btn)

	_tabs.add_child(_spline_tab)


func _build_foliage_tab() -> void:
	_foliage_tab = VBoxContainer.new()
	_foliage_tab.name = "Foliage"
	_foliage_tab.add_theme_constant_override("separation", 6)

	_foliage_active = CheckBox.new(); _foliage_active.text = "Brush Active (Drag 3D)"
	_foliage_active.toggled.connect(func(b: bool) -> void:
		settings_changed.emit(get_settings())
		foliage_mode_toggled.emit(b)
	)
	_foliage_erase = CheckBox.new(); _foliage_erase.text = "Erase Mode"
	_foliage_erase.toggled.connect(func(_b: bool) -> void: settings_changed.emit(get_settings()))
	_foliage_tab.add_child(_foliage_active); _foliage_tab.add_child(_foliage_erase)

	var r_row := HBoxContainer.new()
	var r_lbl := Label.new(); r_lbl.text = "Radius (m)"; r_lbl.custom_minimum_size.x = 78
	_foliage_radius = SpinBox.new(); _foliage_radius.min_value = 0.5; _foliage_radius.max_value = 12.0; _foliage_radius.step = 0.25; _foliage_radius.value = 3.0; _foliage_radius.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_row.add_child(r_lbl); r_row.add_child(_foliage_radius); _foliage_tab.add_child(r_row)

	var d_row := HBoxContainer.new()
	var d_lbl := Label.new(); d_lbl.text = "Density"; d_lbl.custom_minimum_size.x = 78
	_foliage_density = SpinBox.new(); _foliage_density.min_value = 1; _foliage_density.max_value = 20; _foliage_density.step = 1; _foliage_density.value = 4; _foliage_density.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_row.add_child(d_lbl); d_row.add_child(_foliage_density); _foliage_tab.add_child(d_row)

	var s_row := HBoxContainer.new()
	var s_lbl := Label.new(); s_lbl.text = "Max Slope°"; s_lbl.custom_minimum_size.x = 78
	_foliage_slope = SpinBox.new(); _foliage_slope.min_value = 0; _foliage_slope.max_value = 85; _foliage_slope.step = 1; _foliage_slope.value = 38; _foliage_slope.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_row.add_child(s_lbl); s_row.add_child(_foliage_slope); _foliage_tab.add_child(s_row)

	var m_row := HBoxContainer.new()
	var m_lbl := Label.new(); m_lbl.text = "Min Space"; m_lbl.custom_minimum_size.x = 78
	_foliage_spacing = SpinBox.new(); _foliage_spacing.min_value = 0.3; _foliage_spacing.max_value = 5.0; _foliage_spacing.step = 0.1; _foliage_spacing.value = 0.85; _foliage_spacing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_row.add_child(m_lbl); m_row.add_child(_foliage_spacing); _foliage_tab.add_child(m_row)

	var c_row := HBoxContainer.new()
	var c_lbl := Label.new(); c_lbl.text = "Chunk Size"; c_lbl.custom_minimum_size.x = 78
	_foliage_chunk_size = OptionButton.new(); _foliage_chunk_size.add_item("8 m"); _foliage_chunk_size.add_item("16 m"); _foliage_chunk_size.add_item("32 m"); _foliage_chunk_size.selected = 1; _foliage_chunk_size.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c_row.add_child(c_lbl); c_row.add_child(_foliage_chunk_size); _foliage_tab.add_child(c_row)

	for sb in [_foliage_radius, _foliage_density, _foliage_slope, _foliage_spacing]:
		sb.value_changed.connect(func(_v: float) -> void: settings_changed.emit(get_settings()))
	_foliage_chunk_size.item_selected.connect(func(_i: int) -> void: settings_changed.emit(get_settings()))

	_tabs.add_child(_foliage_tab)


func _on_library_dir_added(dir_path: String) -> void:
	var clean := dir_path.trim_suffix("/")
	if clean == "" or _library_roots.has(clean):
		return
	_library_roots.append(clean)
	refresh_zoo_multi(_library_roots)
	library_scan_requested.emit(_library_roots)
	set_status("Added root: %s (%d total)" % [clean.get_file(), _zoo.entries.size()])


func _on_toggle_selected_favorite() -> void:
	if not _has_sockets or _selected_path == "":
		return
	var next_fav := not _zoo.is_favorite(_selected_path)
	_zoo.set_favorite(_selected_path, next_fav)
	_populate_zoo_list()
	set_status("%s %s" % ["Favorited" if next_fav else "Unfavorited", _selected_path.get_file()])


func refresh_zoo(root_path: String) -> void:
	_library_roots = PackedStringArray([root_path])
	refresh_zoo_multi(_library_roots)


func refresh_zoo_multi(roots: PackedStringArray) -> void:
	_zoo.configure_roots(roots, _has_sockets)
	_zoo.scan_all_sync()
	_populate_zoo_list()


func _populate_zoo_list() -> void:
	_zoo_list.clear()
	var cat := _category_filter.get_item_text(_category_filter.selected) if _category_filter.selected > 0 else ""
	var only_favs := _has_sockets and _fav_only_btn.button_pressed
	var filtered := _zoo.filter_entries(_search_edit.text, only_favs, cat)
	for e in filtered:
		var path: String = String(e["path"])
		var star := "★ " if (_has_sockets and _zoo.is_favorite(path)) else ""
		var idx := _zoo_list.add_item("%s%s  [%s]" % [star, String(e["name"]), String(e["category"])])
		_zoo_list.set_item_metadata(idx, path)


func _on_zoo_selected(idx: int) -> void:
	_selected_path = String(_zoo_list.get_item_metadata(idx))
	asset_selected.emit(_selected_path)
	set_status("Selected: %s" % _selected_path.get_file())


func set_thumbnail(path: String, tex: Texture2D) -> void:
	for i in _zoo_list.item_count:
		if String(_zoo_list.get_item_metadata(i)) == path:
			_zoo_list.set_item_icon(i, tex)
			break


func get_zoo_paths() -> Array[String]:
	var out: Array[String] = []
	for e in _zoo.entries:
		out.append(String(e["path"]))
	return out


func get_settings() -> Dictionary:
	var steps := [0.25, 0.5, 1.0, 2.0, 4.0]
	var chunks := [8.0, 16.0, 32.0]
	return {
		"grid_snap": _grid_check.button_pressed,
		"grid_step": steps[clampi(_grid_step.selected, 0, steps.size() - 1)],
		"align_normal": _normal_check.button_pressed,
		"vertex_snap": _vertex_check.button_pressed,
		"socket_snap": _has_sockets and _socket_check.button_pressed,
		"ghost_preview": _ghost_check.button_pressed if _ghost_check != null else true,
		"yaw_deg": _yaw_spin.value,
		"foliage_active": _has_foliage and _foliage_active != null and _foliage_active.button_pressed,
		"foliage_erase": _has_foliage and _foliage_erase != null and _foliage_erase.button_pressed,
		"foliage_radius": _foliage_radius.value if _foliage_radius != null else 3.0,
		"foliage_density": int(_foliage_density.value) if _foliage_density != null else 4,
		"foliage_slope": _foliage_slope.value if _foliage_slope != null else 38.0,
		"foliage_spacing": _foliage_spacing.value if _foliage_spacing != null else 0.85,
		"chunk_size": chunks[clampi(_foliage_chunk_size.selected, 0, chunks.size() - 1)] if _foliage_chunk_size != null else 16.0,
	}


func get_spline_config() -> Dictionary:
	return {
		"scene_path": _selected_path,
		"mode": "spacing" if (_spline_mode == null or _spline_mode.selected == 0) else "count",
		"spacing": _spline_spacing.value if _spline_spacing != null else 2.0,
		"count": int(_spline_count.value) if _spline_count != null else 8,
		"follow_curve": _spline_follow.button_pressed if _spline_follow != null else true,
		"keep_upright": _spline_upright.button_pressed if _spline_upright != null else true,
	}


func set_status(msg: String) -> void:
	if _status_label != null:
		_status_label.text = msg
