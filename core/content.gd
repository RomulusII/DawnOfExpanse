class_name ContentDb
extends RefCounted
## [2] Icerik katmani: surec/kaynak tanimlarinin bellekteki temsili.
##
## Bu dosya VERI TASIR, dosya okumaz. JSON okuma isi meta/content_loader.gd'dedir;
## boylece core/ katmani dosya sistemine bagimsiz kalir (docs/02, §2).

class ResourceDef extends RefCounted:
	var id: String
	var display_name: String
	var unit: String          ## Gosterim birimi, orn. "kg"
	var scale: int = 1        ## Kac ic birim = 1 gosterim birimi

class ProcessDef extends RefCounted:
	var id: String
	var display_name: String
	var category: String = "process"

	## Bir cevrimde tuketilen / uretilen miktarlar: kaynak_id -> miktar.
	var inputs: Dictionary = {}
	var outputs: Dictionary = {}

	## Cevrim basina tuketilen enerji (tuketiciler icin).
	var energy_per_cycle: int = 0
	## Tick basina uretilen enerji (jenerator dugumleri icin).
	var energy_out_per_tick: int = 0

	var cycle_ticks: int = 1
	var build_ticks: int = 1

	## Kaynak basina tampon kapasitesi; tanimsizsa default_buffer kullanilir.
	var buffer_cap: Dictionary = {}
	var default_buffer: int = 0

	## Ayni anda kurulabilecek azami ornek sayisi (-1 = sinirsiz).
	var max_instances: int = -1

	func cap_for(resource_id: String) -> int:
		return buffer_cap.get(resource_id, default_buffer)

	func is_generator() -> bool:
		return energy_out_per_tick > 0

class Victory extends RefCounted:
	var resource: String = ""
	## Zafer icin gereken uretim hizi (birim / oyun-saati).
	var rate_per_hour: int = 0
	## Bu hizin kesintisiz surdurulmesi gereken tick sayisi.
	var sustain_ticks: int = 0

class Scenario extends RefCounted:
	var id: String
	var display_name: String
	var seed_value: int = 0
	## Ayni anda insa halinde olabilecek dugum sayisi (tersane kapasitesi).
	var max_concurrent_builds: int = 1
	var victory: Victory = Victory.new()

var resources: Dictionary = {}       ## id -> ResourceDef
var processes: Dictionary = {}       ## id -> ProcessDef
## Deterministik siralama icin: Dictionary uzerinde sirali gezinme yapilmaz (docs/02, §3.4).
var resource_order: Array[String] = []
var process_order: Array[String] = []
var scenario: Scenario = Scenario.new()

func get_process(id: String) -> ProcessDef:
	return processes.get(id, null)

func get_resource(id: String) -> ResourceDef:
	return resources.get(id, null)

## Yuklendikten sonra tutarlilik denetimi. Bos dizi = sorun yok.
func validate() -> Array[String]:
	var errors: Array[String] = []
	for pid in process_order:
		var p: ProcessDef = processes[pid]
		if p.cycle_ticks <= 0:
			errors.append("%s: cycle_ticks pozitif olmali" % pid)
		if p.build_ticks < 0:
			errors.append("%s: build_ticks negatif olamaz" % pid)
		for rid in p.inputs.keys():
			if not resources.has(rid):
				errors.append("%s: tanimsiz girdi kaynagi '%s'" % [pid, rid])
		for rid in p.outputs.keys():
			if not resources.has(rid):
				errors.append("%s: tanimsiz cikti kaynagi '%s'" % [pid, rid])
	if scenario.victory.resource != "" and not resources.has(scenario.victory.resource):
		errors.append("senaryo: tanimsiz zafer kaynagi '%s'" % scenario.victory.resource)
	return errors
