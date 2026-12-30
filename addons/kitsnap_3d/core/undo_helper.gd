@tool
class_name KitSnapUndoHelper
extends RefCounted

## Atomic UndoRedo wrapper that works seamlessly with both:
## - EditorUndoRedoManager (inside Godot EditorPlugin)
## - UndoRedo (inside runtime WebGL2 demo & headless unit tests)
## Zero runtime scripts are ever attached to placed nodes.

var _editor_undo: Object = null
var _runtime_undo: UndoRedo = null
var _action_open: bool = false


func setup_editor(editor_undo_manager: Object) -> void:
	_editor_undo = editor_undo_manager
	_runtime_undo = null


func setup_runtime(undo_redo: UndoRedo = null) -> void:
	_editor_undo = null
	_runtime_undo = undo_redo if undo_redo != null else UndoRedo.new()


func get_runtime_undo() -> UndoRedo:
	return _runtime_undo


func has_undo() -> bool:
	if _runtime_undo != null:
		return _runtime_undo.has_undo()
	return false


func has_redo() -> bool:
	if _runtime_undo != null:
		return _runtime_undo.has_redo()
	return false


func undo() -> bool:
	if _runtime_undo != null and _runtime_undo.has_undo():
		return _runtime_undo.undo()
	return false


func redo() -> bool:
	if _runtime_undo != null and _runtime_undo.has_redo():
		return _runtime_undo.redo()
	return false


func clear_history() -> void:
	if _runtime_undo != null:
		_runtime_undo.clear_history()


func create_action(action_name: String, merge_mode: int = UndoRedo.MERGE_DISABLE) -> void:
	if _editor_undo != null:
		_editor_undo.call(&"create_action", action_name, merge_mode)
		_action_open = true
	elif _runtime_undo != null:
		_runtime_undo.create_action(action_name, merge_mode)
		_action_open = true


func add_do_method(target: Object, method_name: StringName, args: Array = []) -> void:
	if not _action_open:
		return
	var callable := Callable(target, method_name)
	if not args.is_empty():
		callable = callable.bindv(args)
	if _editor_undo != null:
		_editor_undo.call(&"add_do_method", target, method_name) if args.is_empty() else _editor_undo.callv(&"add_do_method", [target, method_name] + args)
	elif _runtime_undo != null:
		_runtime_undo.add_do_method(callable)


func add_undo_method(target: Object, method_name: StringName, args: Array = []) -> void:
	if not _action_open:
		return
	var callable := Callable(target, method_name)
	if not args.is_empty():
		callable = callable.bindv(args)
	if _editor_undo != null:
		_editor_undo.call(&"add_undo_method", target, method_name) if args.is_empty() else _editor_undo.callv(&"add_undo_method", [target, method_name] + args)
	elif _runtime_undo != null:
		_runtime_undo.add_undo_method(callable)


func add_do_reference(obj: Object) -> void:
	if not _action_open or obj == null:
		return
	if _editor_undo != null:
		_editor_undo.call(&"add_do_reference", obj)
	elif _runtime_undo != null:
		_runtime_undo.add_do_reference(obj)


func add_undo_reference(obj: Object) -> void:
	if not _action_open or obj == null:
		return
	if _editor_undo != null:
		_editor_undo.call(&"add_undo_reference", obj)
	elif _runtime_undo != null:
		_runtime_undo.add_undo_reference(obj)


func commit_action(execute: bool = true) -> void:
	if not _action_open:
		return
	_action_open = false
	if _editor_undo != null:
		_editor_undo.call(&"commit_action", execute)
	elif _runtime_undo != null:
		_runtime_undo.commit_action(execute)


func place_instance(parent: Node, instance: Node3D, owner_root: Node, action_name: String = "KitSnap Place") -> void:
	if parent == null or instance == null:
		return
	if _editor_undo == null and _runtime_undo == null:
		_do_add_child(parent, instance, owner_root)
		return
	create_action(action_name)
	if _editor_undo != null:
		_editor_undo.call(&"add_do_method", self, &"_do_add_child", parent, instance, owner_root)
		_editor_undo.call(&"add_undo_method", self, &"_do_remove_child", parent, instance)
	else:
		_runtime_undo.add_do_method(_do_add_child.bind(parent, instance, owner_root))
		_runtime_undo.add_undo_method(_do_remove_child.bind(parent, instance))
	add_do_reference(instance)
	commit_action(true)


func remove_instance(parent: Node, instance: Node3D, owner_root: Node, action_name: String = "KitSnap Delete") -> void:
	if parent == null or instance == null:
		return
	if _editor_undo == null and _runtime_undo == null:
		_do_remove_child(parent, instance)
		return
	create_action(action_name)
	if _editor_undo != null:
		_editor_undo.call(&"add_do_method", self, &"_do_remove_child", parent, instance)
		_editor_undo.call(&"add_undo_method", self, &"_do_add_child", parent, instance, owner_root)
	else:
		_runtime_undo.add_do_method(_do_remove_child.bind(parent, instance))
		_runtime_undo.add_undo_method(_do_add_child.bind(parent, instance, owner_root))
	add_undo_reference(instance)
	commit_action(true)


func commit_callable_pair(action_name: String, do_callable: Callable, undo_callable: Callable, execute: bool = false) -> void:
	if _editor_undo == null and _runtime_undo == null:
		if execute and do_callable.is_valid():
			do_callable.call()
		return
	create_action(action_name)
	if _editor_undo != null:
		_editor_undo.call(&"add_do_method", self, &"_invoke_callable", do_callable)
		_editor_undo.call(&"add_undo_method", self, &"_invoke_callable", undo_callable)
	else:
		_runtime_undo.add_do_method(do_callable)
		_runtime_undo.add_undo_method(undo_callable)
	commit_action(execute)


func _invoke_callable(c: Callable) -> void:
	if c.is_valid():
		c.call()


func _do_add_child(parent: Node, instance: Node, owner_root: Node) -> void:
	if not is_instance_valid(parent) or not is_instance_valid(instance):
		return
	if instance.get_parent() != parent:
		if instance.get_parent() != null:
			instance.get_parent().remove_child(instance)
		parent.add_child(instance, true)
	if owner_root != null and is_instance_valid(owner_root) and owner_root.is_ancestor_of(instance):
		instance.owner = owner_root


func _do_remove_child(parent: Node, instance: Node) -> void:
	if not is_instance_valid(parent) or not is_instance_valid(instance):
		return
	if instance.get_parent() == parent:
		parent.remove_child(instance)
