@tool
class_name KitSnapDockAdapter
extends RefCounted

## Compatibility adapter for Godot 4.3-4.5 (add_control_to_dock)
## and Godot 4.6-4.8 (EditorDock instantiated dynamically via ClassDB).
## Never references EditorDock statically so Godot 4.3-4.5 parse cleanly.

const DOCK_SLOT_LEGACY := 4 # EditorPlugin.DOCK_SLOT_RIGHT_UL (avoid version-sensitive enum drift)

static func uses_modern_editor_dock(plugin: Node) -> bool:
	return ClassDB.class_exists(&"EditorDock") and plugin != null and plugin.has_method(&"add_dock")


static func attach_dock(plugin: Node, control: Control, title: String) -> Object:
	if plugin == null or control == null:
		return null
	control.name = title
	if uses_modern_editor_dock(plugin):
		var dock: Object = ClassDB.instantiate(&"EditorDock")
		if dock != null and dock is Control:
			var dock_ctrl := dock as Control
			dock_ctrl.name = title
			if dock.has_method(&"set_title"):
				dock.call(&"set_title", title)
			elif _has_property(dock, &"title"):
				dock.set(&"title", title)
			if _has_property(dock, &"default_slot"):
				# EditorDock.DOCK_SLOT_RIGHT_UL = 4 in Godot 4.6+
				dock.set(&"default_slot", DOCK_SLOT_LEGACY)
			if _has_property(dock, &"dock_shortcut"):
				pass
			control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			control.size_flags_vertical = Control.SIZE_EXPAND_FILL
			dock_ctrl.add_child(control)
			dock_ctrl.set_meta(&"kitsnap_is_modern_dock", true)
			plugin.call(&"add_dock", dock_ctrl)
			return dock_ctrl
	plugin.call(&"add_control_to_dock", DOCK_SLOT_LEGACY, control)
	control.set_meta(&"kitsnap_is_modern_dock", false)
	return control


static func detach_dock(plugin: Node, handle: Object, control: Control) -> void:
	if plugin != null and handle != null and is_instance_valid(handle):
		var is_modern: bool = bool(handle.get_meta(&"kitsnap_is_modern_dock", false)) if handle is Node else false
		if is_modern and plugin.has_method(&"remove_dock"):
			plugin.call(&"remove_dock", handle)
		elif handle is Control and plugin.has_method(&"remove_control_from_docks"):
			plugin.call(&"remove_control_from_docks", handle as Control)
	if handle != null and is_instance_valid(handle) and handle != control:
		if control != null and is_instance_valid(control) and control.get_parent() == handle:
			handle.remove_child(control)
		if handle is Node:
			(handle as Node).queue_free()
	if control != null and is_instance_valid(control):
		control.queue_free()


static func _has_property(obj: Object, prop_name: StringName) -> bool:
	for p in obj.get_property_list():
		if StringName(p.get("name", "")) == prop_name:
			return true
	return false
