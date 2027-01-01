@tool
extends EditorPlugin

var _export: AndroidExport

func _enter_tree() -> void:
	_export = AndroidExport.new()
	add_export_plugin(_export)

func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null

## Only Gradle builds take these in: the plain "Android" preset stays without payments.
class AndroidExport extends EditorExportPlugin:
	func _get_name() -> String: return "OpenIAP"
	func _supports_platform(platform: EditorExportPlatform) -> bool: return platform is EditorExportPlatformAndroid
	func _get_android_libraries(_p: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["openiap/GodotIap.release.aar", "openiap/dust_pay.aar"])
	func _get_android_dependencies(_p: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["io.github.hyochan.openiap:openiap-google:5.0.0", "org.jetbrains.kotlinx:kotlinx-coroutines-android:1.11.0"])
