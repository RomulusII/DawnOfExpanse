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


## Safak'a kurulu bir Gemi Limani koyar: gemiler yalniz limana yanasir
## (docs/11 G9). Bos bir hucre secer; yerlesim kurallarini atlar.
func give_port(sim: Sim) -> void:
	for c in [Vector2i(0, 2), Vector2i(-2, 0), Vector2i(0, -3), Vector2i(-3, 1), Vector2i(4, 2)]:
		if sim.module_at(c.x, c.y) == null:
			sim._spawn_built("ship_port", c.x, c.y)
			sim._recalc_station()
			return
	check(false, "test limani konamadi")


## Modulu insaatsiz KURULU yapar. Oyundaki gibi kilometre tasini da yazar:
## kilit sorgulari modul listesini taramaz, yalniz listeye bakar (docs/13).
func build_now(sim: Sim, m: Sim.StationModule) -> void:
	m.state = Sim.ModuleState.IDLE
	sim._mark_built(m.def_id)


## Kurulu durup kilometre tasi listesinde OLMAYAN modul tipleri. Bos olmali:
## modulu kurulu duruma geciren her yol listeyi o anda yazar.
func unmarked(sim: Sim) -> Array:
	var out: Array = []
	var w := sim.world()
	for st in w.all_stations():
		for m in st.modules:
			if m.is_built() and not w.ever_built.has(m.def_id) and not out.has(m.def_id):
				out.append(m.def_id)
	return out


## Bakimsiz icerik: is gucu dagilimini yuvarlak sayilarla deneyen testler icin.
func no_maint() -> ContentDb:
	var db := ContentLoader.new().load_all()
	for id in db.modules.keys():
		db.modules[id].maint_interval = 0
	return db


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
