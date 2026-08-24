class_name ContentDb
extends RefCounted
## [2] Icerik katmani: modul/kaynak tanimlarinin bellekteki temsili.
##
## Bu dosya VERI TASIR, dosya okumaz. JSON okuma isi meta/content_loader.gd'dedir;
## boylece core/ katmani dosya sistemine bagimsiz kalir (docs/02, §2).

class ResourceDef extends RefCounted:
	var id: String
	var display_name: String
	var unit: String          ## Gosterim birimi, orn. "kg"
	var scale: int = 1        ## Kac ic birim = 1 gosterim birimi

## Bir modulun icindeki donusum sureci (varsa).
class ProcessDef extends RefCounted:
	var inputs: Dictionary = {}      ## kaynak_id -> cevrim basina miktar
	var outputs: Dictionary = {}
	var cycle_ticks: int = 1
	var energy_per_cycle: int = 0    ## Wh
	var heat_per_tick: int = 0       ## calisirken uretilen atik isi

	func energy_per_tick() -> int:
		return Fixed.div_ceil(energy_per_cycle, cycle_ticks)

## Bir istasyon modulunun tanimi.
class ModuleDef extends RefCounted:
	var id: String
	var display_name: String
	var short_name: String           ## izgara hucresine sigan kisa ad
	var category: String = "core"
	var description: String = ""

	## Kac baglantisi olabilecegi. Yon TASIMAZ: gercek moduller donebilir, bu
	## yuzden portlari mutlak yonlere sabitlemek yanlis olurdu. Izgarada bir
	## hucrenin en fazla dort komsusu oldugu icin ust sinir dorttur.
	## 1 = uc modulu (bir kez takilir, dallanmaz), 4 = tam dagitim noktasi.
	var port_count: int = 1

	var build_ticks: int = 0
	var max_instances: int = -1      ## -1 = sinirsiz
	var is_root: bool = false        ## oyun bu modulle basliyor mu

	## Guc: surekli tuketim, gunes gorurken uretim, batarya.
	var power_use: int = 0           ## Wh / tick (kurulu ve acikken daima)
	var power_solar: int = 0         ## Wh / tick (yalnizca gunes gorurken)
	var battery_capacity: int = 0    ## Wh
	var battery_rate: int = 0        ## Wh / tick (sarj ve desarj tavani)

	## Isi: vakumda tek atim yolu isimadir.
	var heat_out: int = 0            ## kurulu ve acikken uretilen taban isi
	var heat_reject: int = 0         ## radyator kapasitesi

	## Depolama: istasyon genelindeki ortak stogun kapasitesine eklenir.
	var storage: Dictionary = {}     ## kaynak_id -> kapasite

	var build_slots: int = 0         ## tersane kapasitesine katkisi
	var drag_area: int = 0           ## atmosferik surukleme katkisi

	## Itici: irtifa dusunce yakit yakip yukselttir.
	var thrust_propellant: int = 0   ## tick basina harcanan itki yakiti
	var thrust_altitude: int = 0     ## tick basina kazandirilan metre

	var process: ProcessDef = null

	func is_generator() -> bool:
		return power_solar > 0

	func has_process() -> bool:
		return process != null

class Victory extends RefCounted:
	var resource: String = ""
	## Zafer icin gereken uretim hizi (birim / oyun-saati).
	var rate_per_hour: int = 0
	## Bu hizin kesintisiz surdurulmesi gereken tick sayisi.
	var sustain_ticks: int = 0
	## Zafer aninda istasyonun altinda olamayacagi irtifa (metre).
	var min_altitude: int = 0

class Scenario extends RefCounted:
	var id: String
	var display_name: String
	var station_name: String = ""
	var seed_value: int = 0
	var base_build_slots: int = 1    ## kontrol modulunun sagladigi taban kapasite
	var start_altitude: int = 0      ## metre
	var drag_factor: int = 0         ## surukleme = drag_factor * (taban + alan)
	var base_drag: int = 0
	var thrust_setpoint: int = 0     ## iticiler bu irtifanin altinda calisir
	var start_store: Dictionary = {} ## kaynak_id -> baslangic miktari
	var victory: Victory = Victory.new()

var resources: Dictionary = {}       ## id -> ResourceDef
var modules: Dictionary = {}         ## id -> ModuleDef
## Deterministik siralama icin: Dictionary uzerinde sirali gezinme yapilmaz.
var resource_order: Array[String] = []
var module_order: Array[String] = []
var scenario: Scenario = Scenario.new()


func get_module(id: String) -> ModuleDef:
	return modules.get(id, null)


func get_resource(id: String) -> ResourceDef:
	return resources.get(id, null)


func root_module_id() -> String:
	for mid in module_order:
		if modules[mid].is_root:
			return mid
	return ""


## Yuklendikten sonra tutarlilik denetimi. Bos dizi = sorun yok.
func validate() -> Array[String]:
	var errors: Array[String] = []
	var roots := 0
	for mid in module_order:
		var m: ModuleDef = modules[mid]
		if m.is_root:
			roots += 1
		if m.port_count < 1:
			errors.append("%s: en az bir port gerekir" % mid)
		if m.port_count > Fixed.DIRS.size():
			errors.append("%s: bir hucrenin dortten fazla komsusu olamaz" % mid)
		if m.build_ticks < 0:
			errors.append("%s: build_ticks negatif olamaz" % mid)
		for rid in m.storage.keys():
			if not resources.has(rid):
				errors.append("%s: tanimsiz depo kaynagi '%s'" % [mid, rid])
		if m.has_process():
			var p := m.process
			if p.cycle_ticks <= 0:
				errors.append("%s: cycle_ticks pozitif olmali" % mid)
			for rid in p.inputs.keys():
				if not resources.has(rid):
					errors.append("%s: tanimsiz girdi kaynagi '%s'" % [mid, rid])
			for rid in p.outputs.keys():
				if not resources.has(rid):
					errors.append("%s: tanimsiz cikti kaynagi '%s'" % [mid, rid])
	if roots != 1:
		errors.append("tam olarak bir kok modul gerekir, %d bulundu" % roots)
	if scenario.victory.resource != "" and not resources.has(scenario.victory.resource):
		errors.append("senaryo: tanimsiz zafer kaynagi '%s'" % scenario.victory.resource)
	for rid in scenario.start_store.keys():
		if not resources.has(rid):
			errors.append("senaryo: tanimsiz baslangic kaynagi '%s'" % rid)
	return errors


## Istasyon genelinde bir kaynagi depolayabilen modul var mi? Kapasitesi olmayan
## bir kaynak uretilemez; bu denetim sessiz kilitlenmenin onune gecer.
func has_storage_for(resource_id: String) -> bool:
	for mid in module_order:
		if modules[mid].storage.has(resource_id):
			return true
	return false
