class_name BuildInfo
extends RefCounted
## [4] Oyunun surumu ve build kimligi (ana menude gosterilir).
##
## Numaralandirma (2026-12-07):
## - SURUM: project.godot -> application/config/version, elle artirilir.
##   MAJOR.MINOR.PATCH; 1.0'a kadar MAJOR 0 kalir. MINOR: oyuncunun gorecegi
##   yeni ozellik / yol haritasi adimi. PATCH: yalnizca duzeltme ve denge.
## - BUILD: main uzerindeki commit sayisi (git rev-list --count HEAD). Her
##   commit'te kendiliginden artar, elle tutulmaz. Yaninda kisa commit kimligi.
##
## Build bilgisi git'ten gelir; disa aktarilmis oyunda git yoktur. Bu yuzden
## deploy ve tools/build_web.sh export ONCESI res://build_info.json yazar
## (git'e girmez, .gitignore). Dosya yoksa oyun gelistirme ortamindadir: o
## zaman bilgi dogrudan git'ten okunur.

const PATH := "res://build_info.json"

static var _cache: Dictionary = {}


## { "version", "build" (int, 0 = bilinmiyor), "commit", "date", "dev" (bool) }
static func info() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	var out := {
		"version": String(ProjectSettings.get_setting("application/config/version", "0.0.0")),
		"build": 0,
		"commit": "",
		"date": "",
		"dev": true,
	}
	if FileAccess.file_exists(PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			out["build"] = int(parsed.get("build", 0))
			out["commit"] = String(parsed.get("commit", ""))
			out["date"] = String(parsed.get("date", ""))
			out["dev"] = false
	elif OS.has_feature("editor"):
		# Editor/yerel calistirma: proje klasoru bir git deposudur.
		var root := ProjectSettings.globalize_path("res://")
		out["build"] = int(_git(root, ["rev-list", "--count", "HEAD"]))
		out["commit"] = _git(root, ["rev-parse", "--short", "HEAD"])
	_cache = out
	return out


## Ana menudeki satir: "Sürüm 0.1.0 · build 35 (81b7538)".
static func label() -> String:
	var i := info()
	var text := "Sürüm %s" % i["version"]
	if int(i["build"]) > 0:
		text += " · build %d" % int(i["build"])
	if String(i["commit"]) != "":
		text += " (%s)" % i["commit"]
	if i["dev"]:
		text += " · geliştirme"
	elif String(i["date"]) != "":
		text += " · %s" % i["date"]
	return text


static func _git(root: String, args: Array) -> String:
	var output: Array = []
	var code := OS.execute("git", PackedStringArray(["-C", root] + args), output)
	if code != 0 or output.is_empty():
		return ""
	return String(output[0]).strip_edges()
