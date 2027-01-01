@tool
extends EditorPlugin

var _export: AndroidExport

func _enter_tree() -> void:
	_export = AndroidExport.new()
	add_export_plugin(_export)

func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null

## Only Gradle builds take these in: the plain "Android" preset stays without ads.
class AndroidExport extends EditorExportPlugin:
	func _get_name() -> String: return "YandexAds"
	func _supports_platform(platform: EditorExportPlatform) -> bool: return platform is EditorExportPlatformAndroid
	func _get_android_libraries(_p: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["yandex_ads/dust_ads.aar"])
	func _get_android_dependencies(_p: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["com.yandex.android:mobileads:8.6.0", "com.unity3d.ads-mediation:mediation-sdk:9.8.0"])
