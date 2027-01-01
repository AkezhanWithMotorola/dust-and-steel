@tool
extends EditorPlugin

var _export: AndroidExport

func _enter_tree() -> void:
	_export = AndroidExport.new()
	add_export_plugin(_export)

func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null

## dust_pay.aar is made by native/rustore_pay/build.sh for the game's number in the RuStore console. Until it is
## there, builds go without payments: the SDK cannot start without that number.
class AndroidExport extends EditorExportPlugin:
	func _get_name() -> String: return "RuStorePay"
	func _supports_platform(platform: EditorExportPlatform) -> bool: return platform is EditorExportPlatformAndroid
	func _there() -> bool: return FileAccess.file_exists("res://addons/rustore_pay/dust_pay.aar")
	func _get_android_libraries(_p: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["rustore_pay/dust_pay.aar"] if _there() else [])
	func _get_android_dependencies(_p: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["ru.rustore.sdk:pay:11.3.0"] if _there() else [])
	func _get_android_dependencies_maven_repos(_p: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["https://nexus-external.rustore.ru/repository/maven-rustore-exposed"] if _there() else [])
