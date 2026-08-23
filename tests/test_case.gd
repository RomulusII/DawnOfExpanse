class_name TestCase
extends RefCounted
## Bagimsiz, adres-siz kucuk test tabani.
##
## Bilerek harici bir eklenti (GUT vb.) kullanilmiyor: proje ilk gunden
## sifir bagimlilikla `godot --headless` altinda kosabilmeli.
##
## ASAMA (stage) mekanigi: GDScript calisma-zamani hatasi yalnizca icinde
## olustugu fonksiyonu yarida keser, cagirana hata bildirmez. Bu yuzden cokmus
## bir test sessizce "gecti" gorunebilir. Her test bolumu bittiginde
## stage_done() cagirir; kosucu beklenen asamalarin hepsinin gerceklestigini
## dogrular.

var assertions: int = 0
var failures: Array[String] = []
var stages: Array[String] = []


## Alt siniflar bunu doldurur.
func run() -> void:
	pass


## Bu paketin tamamlamasi ZORUNLU asamalar.
func expected_stages() -> Array[String]:
	return []


func stage_done(stage: String) -> void:
	stages.append(stage)


## Beklenip de gerceklesmemis asamalar.
func missing_stages() -> Array[String]:
	var missing: Array[String] = []
	for s in expected_stages():
		if not stages.has(s):
			missing.append(s)
	return missing


func suite_name() -> String:
	return get_script().resource_path.get_file().get_basename()


func check(condition: bool, message: String) -> void:
	assertions += 1
	if not condition:
		failures.append(message)


func eq(actual: Variant, expected: Variant, message: String) -> void:
	assertions += 1
	if actual != expected:
		failures.append("%s\n           beklenen: %s\n           gelen   : %s" % [
			message, str(expected), str(actual)])


func lte(actual: int, limit: int, message: String) -> void:
	assertions += 1
	if actual > limit:
		failures.append("%s (%d > %d)" % [message, actual, limit])


func gte(actual: int, limit: int, message: String) -> void:
	assertions += 1
	if actual < limit:
		failures.append("%s (%d < %d)" % [message, actual, limit])
