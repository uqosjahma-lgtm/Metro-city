@tool
extends EditorExportPlugin

# Godot 4.4 regenerates AndroidManifest.xml on every Android export, so the
# plugin registration cannot live in a static file. This hook writes the v2
# plugin meta-data into the <application> element at export time.

const PLUGIN_META := "<meta-data android:name=\"org.godotengine.plugin.v2.Web\" android:value=\"com.example.metrocity.Web\" />"

func _get_name() -> String:
	return "AndroidWebPlugin"

func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
	return PLUGIN_META
