@tool
extends EditorPlugin

# Entry point of the small export helper. It registers android_web_export.gd,
# which injects the WebView plugin meta-data into the Android manifest.

var _export_plugin: EditorExportPlugin

func _enter_tree() -> void:
	_export_plugin = preload("res://android_web_export.gd").new()
	add_export_plugin(_export_plugin)

func _exit_tree() -> void:
	if _export_plugin != null:
		remove_export_plugin(_export_plugin)
		_export_plugin = null
