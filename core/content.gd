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
	## Bir birimin kapladigi kargo hacmi (roket tasima kapasitesi icin).
	var payload: int = 0

## Bir modulun icindeki donusum sureci (varsa).
class ProcessDef extends RefCounted:
	var inputs: Dictionary = {}      ## kaynak_id -> cevrim basina miktar
	var outputs: Dictionary = {}
	var cycle_ticks: int = 1
	var energy_per_cycle: int = 0    ## Wh
	var heat_per_tick: int = 0       ## calisirken uretilen atik isi
	## Cevrim tamamlaninca kasaya giren kredi. Yorungede uretileni yerinde
	## satmanin karsiligi: kaynak stoktan cikar, para stoga girmez.
	var credits_per_cycle: int = 0

	func energy_per_tick() -> int:
		return Fixed.div_ceil(energy_per_cycle, cycle_ticks)

## Bir istasyon modulunun tanimi.
class ModuleDef extends RefCounted:
	var id: String
	var display_name: String
	var short_name: String           ## izgara hucresine sigan kisa ad
	var category: String = "core"
	var description: String = ""

	## Yerlesim sinifi (docs/08): hangi modulun hangisinin yanina konabilecegini
	## belirler. Gecerli degerler PLACEMENT_CLASSES icindedir.
	var placement_class: String = ""

	## Basincli (icinde atmosfer olan) modul mu? Sinifindan turetilir: yalnizca
	## "basincli" sinifi basinclidir. Iki basincli modul yan yana gelince
	## aralarina basincli tunel acilir; digerleri kafes (truss) ile baglanir.
	var pressurized: bool = false

	## En az bir yani hep bos kalmali mi? Dok (arac yanasir), itici ve O2
	## tahliyesi (disari puskurtur). Bu modulun son bos yanina modul konamaz.
	var needs_free_side: bool = false

	## Insaat bolgesi (docs/08 §7): kizak tek komsuyla usse takilir; komsunun
	## TERS yonunde zone_width (tek sayi, kizaga ortali) x zone_length hucrelik
	## alan ayrilir. Bolgeye hicbir us modulu konamaz, bolgeler cakisamaz.
	## 0 = bolgesi yok.
	var zone_width: int = 0
	var zone_length: int = 0

	func has_zone() -> bool:
		return zone_length > 0

	var build_ticks: int = 0
	var max_instances: int = -1      ## -1 = sinirsiz
	var is_root: bool = false        ## oyun bu modulle basliyor mu
	var starts_built: bool = false   ## oyun basinda kurulu gelir mi

	## Insa faturasi: yapi_tasi_id -> adet. Modullerin bedava olmasi ekonominin
	## en zayif yeriydi; konsept dokumunun "Dunya'ya bagimliliktan kurtulma" yayi
	## ancak moduller malzeme yediginde bir anlam tasir.
	var cost: Dictionary = {}

	## Kac siparisi ayni anda karsilayabilir (docking modulu icin 1).
	var berths: int = 0
	## Calisirken bir iskele isgal eder. Satis bedava degildir: tanker
	## yanasirken gelen kargo bekler — gelir, lojistigin kitligiyla odenir.
	var needs_berth: bool = false
	## Kurulabilmesi icin istasyonda BULUNMASI gereken modul (bos = kosulsuz).
	## Romorkor bir arac, modul degil: tezgahta imal edilir. Tezgaha bitisik
	## olmasi gerekmez — tezgahin var olmasi yeter, arac sonra yanasir.
	var requires_module: String = ""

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
	## Kuru kutle (mili-kg). Istasyonun kutlesi kurulu modullerin toplamidir:
	## surukleme agir istasyonu daha az yavaslatir, itici de agir istasyonu
	## daha az yukseltir. Irtifayi korumanin yakit bedeli bu yuzden kutleye
	## degil surukleme alanina baglidir; kutle tek seferlik manevralarda ve
	## dusus hizinda (hata payi) hissedilir.
	var mass: int = 0

	## Itici: irtifa dusunce yakit yakip yukselttir.
	var thrust_propellant: int = 0   ## tick basina harcanan itki yakiti
	var thrust_altitude: int = 0     ## tick basina kazandirilan metre

	var process: ProcessDef = null

	func is_generator() -> bool:
		return power_solar > 0

	func has_process() -> bool:
		return process != null

## Bir tedarikci: Dunya, ileride Ay (konsept dokumu §8'deki NPC piyasa aktoru).
class SupplierDef extends RefCounted:
	var id: String
	var display_name: String
	## Mesafe zamana cevrilir: siparis bu kadar tick sonra doka iner.
	var transit_ticks: int = 0
	## Sevkiyat basina sabit kargo ucreti — parti halinde siparisi odullendirir.
	var cargo_fee: int = 0
	## Bir sevkiyatin tasiyabilecegi azami kargo hacmi. Buyuk tedarik tek
	## seferde gelmez — parti bolmek bu yuzden bir karardir, kayip degil.
	var max_payload: int = 0
	## kaynak_id -> GOSTERIM birimi basina kredi (su icin kg, yapi tasi icin adet).
	var prices: Dictionary = {}
	## Haritada gosterilen yol maliyeti (m/s). Yalnizca bilgi; NPC tedarikcinin
	## yakit bedeli kargo ucretine ve fiyata zaten yansir.
	var delta_v: int = 0
	## Acilma (docs/05 D5, D8; docs/09): pencere bu tick'te acilir, oyuncu tek
	## seferlik yatirim bedelini oder. Pencere acildiktan sonra her late_step_ticks
	## tick'te bedel late_step_credits artar: gec kalan daha pahali oder.
	## invest_credits = 0 ise tedarikci bastan aciktir.
	var opens_tick: int = 0
	var invest_credits: int = 0
	var late_step_ticks: int = 0
	var late_step_credits: int = 0

	func sells(resource_id: String) -> bool:
		return prices.has(resource_id)

	func needs_invest() -> bool:
		return invest_credits > 0

	## Verilen tick'teki yatirim bedeli; pencere henuz acilmadiysa -1.
	func invest_cost_at(at_tick: int) -> int:
		if not needs_invest():
			return 0
		if at_tick < opens_tick:
			return -1
		if late_step_ticks <= 0:
			return invest_credits
		return invest_credits + (at_tick - opens_tick) / late_step_ticks * late_step_credits

class Scenario extends RefCounted:
	var id: String
	var display_name: String
	var station_name: String = ""
	var seed_value: int = 0
	var start_credits: int = 0
	var base_build_slots: int = 1    ## kontrol modulunun sagladigi taban kapasite
	var start_altitude: int = 0      ## metre
	var drag_factor: int = 0         ## surukleme = drag_factor * (taban + alan)
	var base_drag: int = 0
	var thrust_setpoint: int = 0     ## iticiler bu irtifanin altinda calisir
	## Surukleme ve itici degerleri bu kutledeki (mili-kg) bir istasyon icin
	## yazilmistir; gercek kutleyle ters orantili olceklenir.
	var reference_mass: int = 0
	var start_store: Dictionary = {} ## kaynak_id -> baslangic miktari

var resources: Dictionary = {}       ## id -> ResourceDef
var modules: Dictionary = {}         ## id -> ModuleDef
## Deterministik siralama icin: Dictionary uzerinde sirali gezinme yapilmaz.
var resource_order: Array[String] = []
var module_order: Array[String] = []
var suppliers: Dictionary = {}       ## id -> SupplierDef
var supplier_order: Array[String] = []
## Insa faturalarinda kullanilan yapi tasi kaynaklari, gosterim sirasinda.
var block_order: Array[String] = []
var scenario: Scenario = Scenario.new()


func get_supplier(id: String) -> SupplierDef:
	return suppliers.get(id, null)


## Bir siparisin toplam bedeli: kalem bedelleri + sabit kargo ucreti.
## Fiyatlar GOSTERIM birimi basinadir, miktarlar ic birimdedir; donusum burada
## yapilir ki sim ile arayuz ayni sayiyi gostersin.
func order_cost(supplier_id: String, items: Dictionary) -> int:
	var s := get_supplier(supplier_id)
	if s == null:
		return -1
	var total := s.cargo_fee
	for rid in items.keys():
		var amount := int(items[rid])
		if amount <= 0:
			continue
		if not s.sells(rid):
			return -1
		var r := get_resource(rid)
		var scale := 1 if r == null else maxi(r.scale, 1)
		total += Fixed.div_ceil(amount * int(s.prices[rid]), scale)
	return total


## Bir siparisin kapladigi kargo hacmi. Roketin kapasitesi sinirli oldugu icin
## "hepsini bir kerede ismarla" bir strateji degil, reddedilen bir istektir.
func order_payload(items: Dictionary) -> int:
	var total := 0
	for rid in items.keys():
		var amount := int(items[rid])
		if amount <= 0:
			continue
		var r := get_resource(rid)
		if r == null:
			continue
		total += Fixed.div_ceil(amount * r.payload, maxi(r.scale, 1))
	return total


## Iticilerin yaktigi kaynak. Ara perdelerde zafer/hedef yoktur (docs/05 D5b);
## eskiden bu kaynak senaryonun zafer blogundan okunuyordu.
const THRUST_RESOURCE := "propellant"


func get_module(id: String) -> ModuleDef:
	return modules.get(id, null)


## Yerlesim siniflari (docs/08 §1). Siralama yalnizca belge ve hata mesaji icin.
const PLACEMENT_CLASSES: Array[String] = ["basincli", "kafes", "agir", "kucuk", "kanat", "platform"]

## Birbirine baglanabilen sinif ciftleri (docs/08 §2). Simetriktir; her cift bir
## kez yazilir. "kanat" ile "kanat" ayrica AYNI TUR olmalidir (panel yalnizca
## panele, radyator yalnizca radyatore).
const PLACEMENT_LINKS: Array = [
	["basincli", "basincli"], ["basincli", "kafes"], ["basincli", "platform"],
	["kafes", "kafes"], ["kafes", "agir"], ["kafes", "kucuk"], ["kafes", "kanat"],
	["kafes", "platform"],
	["agir", "agir"], ["agir", "kucuk"],
	["kanat", "kanat"],
]

## Sinif tablosunda izinsiz olsa da AYNI TURDEN bir komsuya baglanabilen
## moduller (docs/08 §2). Batarya kucuk siniftadir ve kucuk-kucuk izinsizdir;
## ama bataryalar yan yana dizilip bir batarya bankasi olusturabilir.
const SAME_TYPE_LINKS: Array[String] = ["battery"]


## Iki modul tipi birbirine BAGLANABILIR mi? Izinsiz cift yan yana durabilir
## ama aralarinda baglanti olmaz (docs/08 §3).
func can_link(a: ModuleDef, b: ModuleDef) -> bool:
	if a == null or b == null:
		return false
	if a.id == b.id and SAME_TYPE_LINKS.has(a.id):
		return true
	for pair in PLACEMENT_LINKS:
		if (pair[0] == a.placement_class and pair[1] == b.placement_class) \
				or (pair[0] == b.placement_class and pair[1] == a.placement_class):
			if a.placement_class == "kanat" and b.placement_class == "kanat":
				return a.id == b.id
			return true
	return false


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
		if m.requires_module != "" and not modules.has(m.requires_module):
			errors.append("%s: tanimsiz on kosul modulu '%s'" % [mid, m.requires_module])
		if m.build_ticks < 0:
			errors.append("%s: build_ticks negatif olamaz" % mid)
		if m.mass <= 0:
			errors.append("%s: kutle pozitif olmali" % mid)
		if not PLACEMENT_CLASSES.has(m.placement_class):
			errors.append("%s: gecersiz yerlesim sinifi '%s'" % [mid, m.placement_class])
		if m.is_root and m.placement_class != "basincli":
			errors.append("%s: kok modul basincli olmali (basincli govdenin koku)" % mid)
		if m.zone_length < 0 or m.zone_width < 0 or (m.zone_length > 0) != (m.zone_width > 0):
			errors.append("%s: insaat bolgesinin eni ve boyu birlikte pozitif olmali" % mid)
		elif m.zone_width > 0 and m.zone_width % 2 == 0:
			errors.append("%s: insaat bolgesinin eni tek sayi olmali (kizaga ortali)" % mid)
		for rid in m.storage.keys():
			if not resources.has(rid):
				errors.append("%s: tanimsiz depo kaynagi '%s'" % [mid, rid])
		for rid in m.cost.keys():
			if not resources.has(rid):
				errors.append("%s: tanimsiz insa malzemesi '%s'" % [mid, rid])
			elif not block_order.has(rid):
				errors.append("%s: '%s' yapi tasi olarak isaretlenmemis" % [mid, rid])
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
	if scenario.reference_mass <= 0:
		errors.append("senaryo: reference_mass pozitif olmali")
	for mid in module_order:
		if modules[mid].thrust_propellant > 0 and not resources.has(THRUST_RESOURCE):
			errors.append("%s: itici yakiti '%s' kaynaklarda yok" % [mid, THRUST_RESOURCE])
	for rid in scenario.start_store.keys():
		if not resources.has(rid):
			errors.append("senaryo: tanimsiz baslangic kaynagi '%s'" % rid)
	if supplier_order.is_empty():
		errors.append("en az bir tedarikci gerekir")
	for sid in supplier_order:
		for rid in suppliers[sid].prices.keys():
			if not resources.has(rid):
				errors.append("%s: tanimsiz satis kaynagi '%s'" % [sid, rid])
		var sup: SupplierDef = suppliers[sid]
		if sup.invest_credits < 0 or sup.opens_tick < 0 or sup.late_step_ticks < 0 or sup.late_step_credits < 0:
			errors.append("%s: acilma degerleri negatif olamaz" % sid)
		if sup.late_step_credits > 0 and sup.late_step_ticks <= 0:
			errors.append("%s: gecikme zammi icin late_step_ticks pozitif olmali" % sid)
	if not supplier_order.is_empty() and suppliers[supplier_order[0]].needs_invest():
		errors.append("ilk tedarikci (%s) bastan acik olmali" % supplier_order[0])
	# Insa faturasinda gecen her yapi tasi bir yerden temin edilebilmeli;
	# aksi halde o modul hicbir zaman kurulamaz ve oyun sessizce kitlenir.
	for rid in block_order:
		var available := false
		for sid in supplier_order:
			if suppliers[sid].sells(rid):
				available = true
		if not available:
			errors.append("'%s' hicbir tedarikcide yok" % rid)
		if not has_storage_for(rid):
			errors.append("'%s' icin depo kapasitesi veren modul yok" % rid)
	return errors


## Istasyon genelinde bir kaynagi depolayabilen modul var mi? Kapasitesi olmayan
## bir kaynak uretilemez; bu denetim sessiz kilitlenmenin onune gecer.
func has_storage_for(resource_id: String) -> bool:
	for mid in module_order:
		if modules[mid].storage.has(resource_id):
			return true
	return false
