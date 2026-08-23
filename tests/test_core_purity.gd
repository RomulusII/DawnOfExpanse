extends TestCase
## ZORUNLU TEST 1 (docs/02, §5): core/ katmani motora bagimli olmamalidir.
##
## Bu kural elle korunamayacak kadar kritiktir: bir tek FileAccess veya float
## sizmasi tum determinizm garantisini sessizce yok eder.

const CORE_DIR := "res://core/"

## Cekirdekte gorulmesi yasak desenler.
const FORBIDDEN := [
	["\\bfloat\\b", "kayan nokta tipi"],
	["\\breal\\b", "kayan nokta tipi"],
	["\\bFileAccess\\b", "dosya IO"],
	["\\bDirAccess\\b", "dosya IO"],
	["\\bResourceLoader\\b", "kaynak yukleme"],
	["\\bJSON\\b", "serilestirme"],
	["\\bpreload\\b", "varlik yukleme"],
	["\\brandf\\b", "motor RNG"],
	["\\brandi\\b", "motor RNG"],
	["\\brandomize\\b", "motor RNG"],
	["\\bTime\\.", "gercek zaman"],
	["\\bOS\\.", "isletim sistemi"],
	["\\bEngine\\.", "motor durumu"],
	["\\bInput\\.", "girdi"],
	["extends\\s+Node", "sahne agaci"],
	["extends\\s+Resource", "motor kaynagi"],
	["\\bdelta\\b", "gercek zaman farki"],
]


func expected_stages() -> Array[String]:
	return ["saflik"]


func run() -> void:
	var files := _core_files()
	gte(files.size(), 4, "core/ altinda beklenen dosyalar bulunamadi")

	for path in files:
		# Yorumlar taramadan cikarilir: bir kurali ACIKLAYAN yorum o kurali ihlal
		# etmis sayilmamali (orn. "delta-v gecikmesi", "kayan nokta yasaktir").
		var text := _strip_comments(FileAccess.get_file_as_string(path))
		for rule in FORBIDDEN:
			var re := RegEx.new()
			re.compile(rule[0])
			var hit := re.search(text)
			check(hit == null, "%s: yasak kullanim (%s) -> '%s'" % [
				path.get_file(), rule[1], "" if hit == null else hit.get_string()])

	stage_done("saflik")


func _strip_comments(text: String) -> String:
	var out: Array[String] = []
	for line in text.split("\n"):
		var idx := line.find("#")
		out.append(line if idx < 0 else line.substr(0, idx))
	return "\n".join(out)


func _core_files() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(CORE_DIR)
	if dir == null:
		return out
	for name in dir.get_files():
		# Disa aktarilmis projede .gd dosyalari .gdc olarak gorunebilir.
		if name.ends_with(".gd"):
			out.append(CORE_DIR + name)
	out.sort()
	return out
