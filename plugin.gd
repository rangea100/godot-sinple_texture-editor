@tool
extends EditorPlugin

var editor_panel: Control

func _enter_tree() -> void:
	editor_panel = preload("res://addons/simple_texture_editor/pixel_editor.tscn").instantiate()
	editor_panel.set_editor_interface(get_editor_interface())
	EditorInterface.get_editor_main_screen().add_child(editor_panel)
	_make_visible(false)

func _exit_tree() -> void:
	if editor_panel:
		editor_panel.queue_free()

func _has_main_screen():
	return true


func _make_visible(visible):
	if editor_panel:
		editor_panel.visible = visible


func _get_plugin_name():
	return "シンプルテクスチャーエディター"


func _get_plugin_icon():
	# Must return some kind of Texture for the icon.
	return preload("res://addons/simple_texture_editor/icon.svg")
