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
	## Bir birimin kapladigi kargo hacmi (gemi ambari, alici gemi, istasyon kapsulu).
	var payload: int = 0
	## Dunya'dan kalkista bir birimin agirligi (kg). Roket kutleyle sinirlidir,
	## ambar hacimle: yapi elemani agir, elektronik hafiftir (docs/05, 2026-12-31
	## karar 6). 0 = payload ile ayni.
	var launch_kg: int = 0
	var cargo: String = "solid"  ## gemi kargo sinifi (docs/11 §2.1)
	## Cikarildigi istasyonda kalir: gemi tasimaz (regolit). Onu isleyen ve
	## depolayan modul yalniz uretildigi yerde kurulur (validate denetler).
	var local: bool = false

	func launch() -> int:
		return launch_kg if launch_kg > 0 else payload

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
	## Satis rezervi: girdi, cevrimden sonra stokta kapasitenin binde bu
	## kadari kalmayacaksa cevrim baslamaz (itici yakiti satilip bitmesin).
	var reserve_permille: int = 0
	## Rafineri (docs/10 §2.3): bu kaynagi girdiden alir ve TENORUNE gore su ile
	## karbona ayirir; outputs bos kalir, cikti istasyonun tenorunden hesaplanir.
	var refines: String = ""
	## Tenore gore ayrilan ciktilar (su, karbon, demir, nikel...). Bos birakilirsa
	## rafineri gibi su ve karbon. Metal Rafinerisi "iron" ve "nickel" ayirir.
	var grade_outputs: Array[String] = []
	## Deposu doluysa disari atilan ciktilar: surec bunlar yuzunden durmaz.
	## Yakit Unitesinde O2 — yoksa O2 dolup yakit uretimi kilitlenir.
	var vent_outputs: Array[String] = []
	## Ana surecin bir ciktisina yer yoksa kendiliginden calisan yedek surec
	## (Yakit Unitesi: yakit deposu dolu -> yalnizca oksijen; ekip havasiz kalmasin).
	var fallback: ProcessDef = null
	## Oyuncunun modul modul acabildigi secenek surec (Metan Unitesi: oksijenini
	## kendisi uretir). option_name dugmede ve bilgide gorunur.
	var option: ProcessDef = null
	var option_name: String = ""

	func refined() -> Array[String]:
		if not grade_outputs.is_empty():
			return grade_outputs
		return ["water", "carbon"] as Array[String]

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

	## Gemi Limani (docs/11 G9): >0 ise liman; modulun altinda (asteroitte
	## ustunde) port_area x port_area hucrelik gemi alani, limanlar cakismaz.
	## Limana yalniz oyuncunun gemileri yanasir.
	var port_area: int = 0
	## Buyuk modul (kaziyici): ussun ucuna tek komsuyla konur; kendi hucresi
	## dahil, komsunun tersi yonunde footprint x footprint hucre kaplar. Bu
	## alana baska modul konamaz. 0 = tek hucre.
	var footprint: int = 0
	## Boy basamagi (docs/15): 1 = taban modul. Buyuk boylar yukleyicide
	## tabandan turetilir (size_base = taban id); her basamak kapasiteyi x10,
	## bedeli ve bakimi x7 buyutur, footprint ile size x size hucre kaplar.
	var tier: int = 1
	var size_base: String = ""
	## Cok hucreli (docs/15 S3): buyuk boy alani modulun KENDISIDIR; alanin
	## her hucresi izgarada ona aittir, her kenarina modul baglanabilir.
	## Kazicinin alani ise kazi sahasidir (footprint ama cok hucreli degil).
	var multicell: bool = false

	## Tabanin id'si (taban modulse kendisi).
	func base_id() -> String:
		return id if size_base == "" else size_base

	## Isgucu ve bakim (docs/12). Kurulum ve bakim IS ister; istasyonun is
	## havuzu (robotlar + insan) onu tick tick oder.
	var build_work: int = 0          ## kurulum isi (0 = aninda kurulur)
	## Karmasik is: robot cok yavas calisir, insan ayni hizda (work_tier).
	var complex: bool = false
	var maint_interval: int = 0      ## bakim yuku = maint_work / maint_interval (0 = yok)
	var maint_work: int = 0          ## bu aralikta istenen is
	var robots: int = 0              ## modulle gelen yerlesik robotlar
	var robot_slots: int = 0         ## uretilen robotlarin yuvasi
	var observers: int = 0           ## gozlemevi: tahsis edilebilen insan ya da robot
	var researchers: int = 0         ## ARGE cekirdegi: tahsis edilebilen arastirmaci (insan)

	## Tahsisli calisanin verimi, binde: her boy basamagi %10 ekler.
	func staff_eff() -> int:
		return 1000 + 100 * (tier - 1)
	var crew_capacity: int = 0       ## kalici ekip yeri (yasam birimi)
	## Yer -> o yerde kurulabilmesi icin istasyonda BULUNMASI gereken modul
	## (asteroitte yasam birimi siginak ister).
	var site_requires: Dictionary = {}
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
	## B5 (docs/10 §2.1): kilidi acan modul. Dunyadaki herhangi bir istasyonda
	## bir kez kurulmus olmasi yeter (docs/13): "X kurulunca Y acilir".
	var requires_anywhere: String = ""
	## requires_anywhere kurulana kadar listelerde hic gorunmez (soluk da degil).
	var hide_locked: bool = false
	## Kilidi acan Dunya lisansi (docs/13; bos = lisans gerekmez).
	var requires_license: String = ""
	## Kilidi acan bilim dugumu (docs/14; bos = gerekmez).
	var requires_research: String = ""
	## Yalniz asteroitte kurmak icin gereken bilim dugumu (bos = gerekmez).
	var nea_research: String = ""
	## ARGE cekirdegi (docs/14 §2.2): yorunge arastirma puani uretir.
	var rd_core: bool = false
	## Cekirdege bitisik eklentinin bonus verdigi bilim alanlari.
	var rd_addon: Array[String] = []
	## Kurulabildigi yerler: "leo" (Safak), "nea" (asteroit madeni), "power"
	## (guc ussu). Yazilmayan modul Safak'ta ve madende kurulur; guc ussunde
	## kurulacak modul "power"i acikca sayar.
	var sites: Array[String] = ["leo", "nea"]
	## Asteroit istasyonunun koku (gemiyle gelir; Sim.outposts).
	var outpost_root: bool = false
	## Yalniz robotik kol kurar (docs/11 G12): oyuncu elle koyamaz.
	var arm_only: bool = false
	## Dolgu parca (omurga, basincli koridor): islevi yalniz komsularini
	## birbirine baglamaktir. Bir modul sokulunce us ya da basincli govde
	## bolunecekse yerinde dolgu parca kalir (Sim.remove_filler); dolgu parcanin
	## ustune baska modul kurulabilir (Sim.place_over_error).
	var filler: bool = false

	func allowed_at(site: String) -> bool:
		return sites.has(site)

	## Guc: surekli tuketim, gunes gorurken uretim, batarya.
	var power_use: int = 0           ## Wh / tick (kurulu ve acikken daima)
	var power_solar: int = 0         ## Wh / tick (yalnizca gunes gorurken)
	var battery_capacity: int = 0    ## Wh
	var battery_rate: int = 0        ## Wh / tick (sarj ve desarj tavani)
	## Guc ussu (docs/05 "Gunes Kusagi"): dizinin urettigi ve aktarim modulunun
	## tasiyabildigi guc, MW. Ussun kendi guc hattindan gecmez (o hat Wh/tick
	## olcegindedir, TW'lar tamsayiya sigmaz): Sim.array_mw / beam_mw'de toplanir.
	var array_mw: int = 0
	var beam_mw: int = 0
	## Guc Alicisi: kusaktan gelen guc, Wh / tick (golge tanimaz). Kusak
	## yetmiyorsa butun alicilar ayni oranda az alir (Sim.beam_share).
	var power_beam: int = 0

	## Isi: vakumda tek atim yolu isimadir.
	var heat_out: int = 0            ## kurulu ve acikken uretilen taban isi
	var heat_reject: int = 0         ## radyator kapasitesi

	## Depolama: istasyon genelindeki ortak stogun kapasitesine eklenir.
	var storage: Dictionary = {}     ## kaynak_id -> kapasite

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
		return power_solar > 0 or power_beam > 0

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
	var altitude_priced: bool = false  ## bedel istasyonun hedef irtifasiyla degisir (Dunya)
	## Bir sevkiyatin tasiyabilecegi azami kargo hacmi. Buyuk tedarik tek
	## seferde gelmez — parti bolmek bu yuzden bir karardir, kayip degil.
	var max_payload: int = 0
	## Yuk gemisi: Gemi Limani kurulunca acilir ve limana yanasir. follows:
	## ancak bu hat (Ay) da aciksa.
	var needs_port: bool = false
	var follows: String = ""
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

## Gemi (data/ships.json, docs/11 §2). Turun tanimi (adi, kilidi, surumleri)
## ya da bir tasarimdan turetilmis tanim (design_def): degerler hep
## parcalardan gelir. Turun degerleri ilk surumunkilerdir.
class ShipDef extends RefCounted:
	var id: String                   ## tur: core_ship, tanker, research_ship...
	## Turun surumleri (ShipVariant, sirali; docs/11 G14). Yalniz tur taniminda.
	var variants: Array = []
	## Turetilmis tanimda tasarimin surumu ("" = hicbir surume uymuyor).
	var variant: String = ""
	var options: Array = []          ## turun donanim secenekleri (ShipOption)
	var opts: Array = []             ## tasarimdaki secenek id'leri (turun sirasiyla)
	var display_name: String
	var short_name: String
	var description: String = ""
	var build_work: int = 0          ## kizaktaki insaat isi
	var mass: int = 0                ## kuru kutle (aletler dahil)
	var drag_area: int = 0
	var cost: Dictionary = {}
	## Murettebat (is gemisi, docs/12 W9): gemi bir istasyondayken insanlari
	## o istasyonun is havuzuna katilir.
	var crew: int = 0
	var fuel: String = ""            ## yaktigi kaynak (motorlardan)
	var fuel_capacity: int = 0       ## mili-kg
	var fuel_per_kms: int = 0        ## 1 km/s icin mili-kg
	var cargo_capacity: int = 0      ## payload birimi, siniflarin toplami
	var cargo_caps: Dictionary = {}  ## sinif (general dahil) -> payload birimi
	var founds: String = ""          ## varinca kurdugu istasyonun kok modulu
	## Robotik kol: varinca koyup kurdugu ilk moduller [{ module, x, y }] (docs/11 G12).
	var layout: Array = []
	## Robotik kolun is gucu (robot sayisi): gemi bir istasyondayken oraya katilir.
	var robots: int = 0
	var requires_anywhere: String = ""
	var requires_license: String = ""
	var requires_research: String = ""
	## Arastirma aletleri: alet parcalarinin id'leri (sirali, tekrarsiz).
	var instruments: Array[String] = []
	var thrust_mass: int = 0         ## motorlarin kaldirdigi dolu kutle
	var power: int = 0               ## kW, panellerin uretimi
	var power_use: int = 0           ## kW, kokpit + kabin + yuva + aletler
	var battery: int = 0             ## kWh
	var heat_reject: int = 0         ## kW, govdenin ve radyatorlerin attigi isi
	## Kuru kutle merkezinin itki ekseninden yana kaymasi (binde gemi hucresi;
	## + sag). Kural degil uyari: tasarimcida "Denge" satiri (docs/11 §2.2).
	var axis_offset: int = 0
	var design: Array = []           ## kanonik tasarim (hazir ya da oyuncunun)
	var cells: int = 0

	## Verilen delta-v (m/s) icin gereken yakit.
	func fuel_for(dv: int) -> int:
		return Fixed.div_ceil(fuel_per_kms * dv, 1000)

	## Yakit ve kargo dolu kutle (kargo payload birimi ~1 kg sayilir).
	func full_mass() -> int:
		return mass + fuel_capacity + cargo_capacity * 1000

	## Motorlar dolu tasarimi kaldirabiliyor mu?
	func thrust_ok() -> bool:
		return full_mass() <= thrust_mass


## Gemi parcasi (docs/11 §2.2). Izgarada w x h gemi hucresi kaplar.
class ShipPart extends RefCounted:
	var id: String
	var name: String
	var short: String
	var category: String = "structure"  ## tasarim paletindeki grup (main.gd SHIP_PALETTE_GROUPS)
	var description: String = ""
	var w: int = 1
	var h: int = 1
	var mass: int = 0
	var cost: Dictionary = {}
	var build_work: int = 0
	var fuel_capacity: int = 0
	var cargo: Dictionary = {}       ## sinif -> payload birimi
	var thrust_mass: int = 0
	var fuel: String = ""            ## motorun yaktigi
	var fuel_rate: int = 0           ## 1 km/s icin tonaj basina mili-kg
	var crew: int = 0
	var instrument: bool = false     ## arastirma aleti: anomaliler bu parcayi ister
	var dock: bool = false
	var root: bool = false
	var founds: String = ""          ## robotik kol: varinca kurdugu istasyonun koku
	var robots: int = 0              ## robotik kol: is havuzuna kattigi robot
	var layout: Array = []           ## robotik kol: ilk moduller [{ module, x, y }]
	var power: int = 0               ## kW uretim (gunes paneli)
	var power_use: int = 0           ## kW tuketim
	var battery: int = 0             ## kWh
	var heat_reject: int = 0         ## kW isi atimi (govde az, radyator cok)
	var requires_research: String = ""
	var requires_anywhere: String = ""

## Gemi turunun hazir surumu (docs/11 G14): Mk1, Mk2... Kilidi kendi
## kilidi ve parcalarininki; teknoloji acildikca gemi kizakta yukseltilir.
class ShipVariant extends RefCounted:
	var id: String
	var name: String                 ## kisa etiket: "Küçük", "İniş araçlı"
	var title: String = ""           ## tam ad: "Küçük Tanker" (bos: tur adi + name)
	var description: String = ""
	var requires_research: String = ""
	var requires_anywhere: String = ""
	var design: Array = []


## Donanim secenegi (docs/11 G15): govdenin parcalarini ayni boyda baska
## parcalarla degistirir (metan motoru gibi). Yeni tur ya da surum acmaz;
## her surume uygulanabilir, birlesimlerin hepsi yuklemede dogrulanir.
class ShipOption extends RefCounted:
	var id: String
	var name: String
	var short: String = ""           ## ada eklenen etiket: "metan"
	var description: String = ""
	var swap: Dictionary = {}        ## parca id -> yerine gelen parca id
	var requires_research: String = ""
	var requires_anywhere: String = ""


## Asteroit aday araliklari (scenario.json "nea").
class NeaConfig extends RefCounted:
	var count: int = 0
	## "Asteroit ara" (docs/09 §4): Spektroskopi I'den sonra acilir; bu kadar
	## tick surer, bitince adaylar haritada gorunur.
	var search_ticks: int = 720
	var dv_min: Array[int] = [0, 0]
	var dv_span: Array[int] = [0, 0]
	var period: Array[int] = [1, 1]
	var transit_eco: Array[int] = [1, 1]
	var water_permille: Array[int] = [0, 0]
	var carbon_permille: Array[int] = [0, 0]
	## M-tipi (metal) adaylar: C-tiplerinden sonra, ayri RNG akisiyla turetilir
	## ve Spektroskopi II ile gorunur (docs/14, B asamasi).
	var m_count: int = 0
	var m_water_permille: Array[int] = [0, 0]
	var m_carbon_permille: Array[int] = [0, 0]
	var metal_permille: Array[int] = [0, 0]
	## Metalin binde kaci nikel (kalani demir); adaydan adaya degisir.
	var nickel_share_permille: Array[int] = [100, 100]
	## M-tipinde PGM ve nadir toprak izi (binde); Spektroskopi III ile gorunur.
	var pgm_permille: Array[int] = [0, 0]
	var ree_permille: Array[int] = [0, 0]
	var green_div: int = 5
	var fast_dv_extra: int = 0
	var home_name: String = ""
	## Arastirmayla gorunur olabilecek ek aday sayisi (docs/14).
	var extra: int = 0

## Seed'den turetilen C-tipi aday (docs/10 §2.2). Takvim saf bir tick fonksiyonu.
class NeaTarget extends RefCounted:
	var id: String
	var name: String
	## Asteroit sinifi (C, S, M). Bugun tum adaylar C-tipi.
	var kind: String = "C"
	var water_permille: int = 0
	var carbon_permille: int = 0
	var metal_permille: int = 0    ## metal: demir + nikel (M-tipi)
	## Regolitin binde kaci nikel (metalin icinden); kalan metal demirdir.
	var nickel_permille: int = 0
	var pgm_permille: int = 0      ## platin grubu (M-tipi)
	var ree_permille: int = 0      ## nadir toprak (M-tipi)
	var diameter_m: int = 0        ## cap, metre (yalniz gosterim)
	var dv_min: int = 0
	var dv_span: int = 0
	var period: int = 1
	var phase: int = 0
	var transit_eco: int = 0
	var green_div: int = 5
	var fast_dv_extra: int = 0
	## Guc ussu yeri (scenario.json "power_sites"): asteroit degil, bir yorunge.
	## Ayni us tipi baska yerlerde de kurulabilir; yerler yalniz katsayilariyla
	## ayrilir (yol, gunes, gorunus).
	var power: bool = false
	var sub: String = ""             ## haritadaki alt yazi ("jeosenkron yorunge")
	var sun_permille: int = 1000     ## dizilerin ciktisi bu katsayiyla carpilir
	var view_km: int = 0             ## 3B'de Dunya'nin uzakligi (km)
	var root: String = ""            ## ussun kok modulu
	var layout: Array = []           ## kolun kurdugu ilk moduller [{ module, x, y }]
	var research: String = ""        ## yeri acan bilim dugumu

	func iron_permille() -> int:
		return metal_permille - nickel_permille

	## Pencere merkezinden uzaklik (tick).
	func _offset(at_tick: int) -> int:
		var x := (at_tick + phase) % period
		return mini(x, period - x)

	## Ekonomik kalkisin delta-v'si (m/s): ucgen dalga.
	func dv_at(at_tick: int) -> int:
		return dv_min + dv_span * _offset(at_tick) * 2 / period

	func fast_dv_at(at_tick: int) -> int:
		return dv_at(at_tick) + fast_dv_extra

	## Yesil pencerenin yari genisligi (tick).
	func green_half() -> int:
		return period / (2 * maxi(green_div, 1))

	func is_green(at_tick: int) -> bool:
		return _offset(at_tick) <= green_half()

	## Yesil pencereye kalan tick (icindeyse 0).
	func ticks_to_green(at_tick: int) -> int:
		if is_green(at_tick):
			return 0
		var x := (at_tick + phase) % period
		return period - green_half() - x

	## Icindeyse pencerenin kapanmasina kalan tick; disindaysa 0.
	func green_left(at_tick: int) -> int:
		if not is_green(at_tick):
			return 0
		var x := (at_tick + phase) % period
		return (green_half() - x) if x <= green_half() else (period - x + green_half())

	func transit_fast() -> int:
		return maxi(transit_eco / 2, 1)

## --- Bilim (docs/14) ---

class ScienceEffect extends RefCounted:
	var kind: String
	var target: String = "*"
	var per_level: int = 0
	var target_class: String = ""    ## bos = her yerde

class ScienceNode extends RefCounted:
	var id: String
	var name: String
	var field: String
	var kind: String = "K"           ## K / A / T
	var tier: int = 1
	var levels: int = 1              ## T icin 0 = sonsuz
	## Istedigi laboratuvar (bir ARGE cekirdegine bagli olmali); bos = herhangi
	## bir puan kaynagi (enstitu ya da cekirdek) yeter.
	var addon: String = ""
	var requires: Array = []         ## [{ "node": id, "level": n }]
	## Kilidi acan anomali (bos = gerekmez). Arastirma gemisi cozer.
	var requires_anomaly: String = ""
	var effects: Array = []          ## ScienceEffect
	var description: String = ""

	func repeatable() -> bool:
		return kind == "T"

## Adaydaki anomali (docs/14 §2.3): dogru aletli arastirma gemisi orada
## hours saat kalinca cozulur ve bagli dugumlerin kilidini acar.
class AnomalyDef extends RefCounted:
	var id: String
	var name: String
	var description: String = ""
	var target_index: int = 0        ## seed'den turetilen aday listesinde sira
	var instrument: String = ""
	var hours: int = 1

class ScienceConfig extends RefCounted:
	var tier_cost: Array[int] = [200, 600, 1500, 4000]
	var repeat_growth: int = 1500
	var institute_found: int = 0
	var credits_per_point: int = 10
	## [{ max_budget, upgrade_credits, upgrade_ticks }], seviye 1'den baslar.
	var institute_levels: Array = []
	var autonomy_per_hour: int = 0
	var crew_per_hour: int = 0
	var addon_bonus: int = 0
	var fields: Dictionary = {}

const EFFECT_KINDS: Array[String] = ["solar", "battery", "radiator", "energy", "output",
	"refine_water", "robot_rate", "robot_complex_rate", "build_work", "maint_load",
	"crew_supply", "crew_wage", "ship_crew_wage", "ship_fuel", "capsule_load", "nea_targets", "nea_m_targets",
	"beam"]
## Regolit tenorunden ayrilabilen kaynaklar (Sim.grade_*).
const GRADE_RESOURCES: Array[String] = ["water", "carbon", "iron", "nickel", "pgm", "ree"]

## Dunya'dan kredi ile alinan izin (docs/13): bir kez alinir, kalicidir.
class LicenseDef extends RefCounted:
	var id: String
	var display_name: String
	var description: String = ""
	var credits: int = 0

## Kati urun alicisi (scenario.json "buyer", docs/11 F3): Dunya'dan gelen yabanci
## gemi Safak'in Gemi Limani'na yanasir, satis esiginin ustundeki stogu alir.
class BuyerDef extends RefCounted:
	var transit_ticks: int = 60
	var load_ticks: int = 120
	var capacity: int = 0            ## tasima birimi (payload)
	var min_value: int = 0           ## kendiliginden cagrilma esigi (kredi)
	var recover_permille_per_hour: int = 0
	var prices: Dictionary = {}      ## kaynak -> gosterim birimi basina kredi
	var depth: Dictionary = {}       ## kaynak -> fiyatin yariya indigi havuz (gosterim birimi)
	var order: Array[String] = []    ## fiyat listesi sirasi
	var design: Array = []           ## yalniz gorsel: limandaki geminin parcalari

	func sells(rid: String) -> bool:
		return prices.has(rid)


## Yeni oyunun baslangic duzeni (scenario.json "starts").
class StartDef extends RefCounted:
	var id: String
	var display_name: String
	var description: String = ""
	var summary: String = ""          ## zorluk ekraninda tek satir: ne kurulu gelir
	var store: Dictionary = {}        ## kaynak_id -> baslangic miktari
	var fill: Array[String] = []      ## depoyu tam dolduran kaynaklar
	var robots: int = 0               ## robot istasyonunda hazir robot
	## Zorluk: baslangic parasi ve esnek hesap limiti; 0 ise senaryonunki.
	var credits: int = 0
	var credit_limit: int = 0
	## Sirayla kurulu eklenen moduller: { parent (modul id), dir, module }.
	var layout: Array = []

class Scenario extends RefCounted:
	var id: String
	var display_name: String
	var station_name: String = ""
	## Oyunun ilk gunu (YYYY-AA-GG): haritadaki gezegen ve Ay konumlari buna
	## gore hesaplanir. Simulasyonu etkilemez.
	var start_date: String = "2030-01-01"
	var seed_value: int = 0
	var start_credits: int = 0
	## Kredi hatti: bakiye bu kadar eksiye inebilir; borcun yillik faizi (binde).
	var credit_limit: int = 0
	var credit_annual_permille: int = 0
	var start_altitude: int = 0      ## metre
	## Surukleme (m/tick, binde): ref irtifa ve ref kutlede drag_factor_milli * alan / 1000.
	var drag_factor_milli: int = 0
	var base_drag: int = 0
	var thrust_setpoint: int = 0     ## varsayilan hedef irtifa: iticiler altinda calisir
	## Irtifa (docs/03 §4): hava yogunlugu her scale_height metrede yariya iner;
	## drag_ref_altitude'da surukleme drag_factor_milli * alan / 1000'dir.
	var drag_ref_altitude: int = 410000
	var scale_height: int = 40000
	var shake_altitude: int = 350000     ## altinda istasyon titrer (yalnizca gorsel)
	var critical_altitude: int = 300000  ## altinda kritik uyari
	var deorbit_altitude: int = 200000   ## burada istasyon yorungeden duser
	var setpoint_min: int = 350000
	var setpoint_max: int = 600000
	var setpoint_step: int = 10000
	## Irtifa fiyatli tedarikcide (Dunya) bedel, ref irtifadan her 100 km icin binde bu kadar degisir.
	var price_permille_per_100km: int = 200
	## Surukleme ve itici degerleri bu kutledeki (mili-kg) bir istasyon icin
	## yazilmistir; gercek kutleyle ters orantili olceklenir.
	var reference_mass: int = 0
	var starts: Dictionary = {}      ## id -> StartDef
	var start_order: Array[String] = []
	var base_start: String = ""      ## oyun disi simulasyonlarin baslangici
	var default_start: String = ""   ## yeni oyunda onerilen
	## Isgucu (docs/12): hizlar is/tick.
	## Kargo gemisinin iskeleye yanasma suresi (tick): kargo ancak sonra aktarilir.
	var dock_ticks: int = 40
	var capsule_dock_ticks: int = 40   ## siparislerin (kapsul, yuk gemisi) kenetlenmesi
	var earth_transit_ticks: int = 30  ## Dunya'dan gelen ekip ve satin alinan gemi
	var buyer: BuyerDef = BuyerDef.new()
	## Kazanma hedefleri (docs/05 karar 7-9). goal_delivery: kaynak -> son 12 ayda
	## Dunya'ya satilacak miktar (kaynagin kendi olceginde); goal_order veri sirasi.
	## goal_energy_gw: Dunya'ya aktarilan guc (0 = hedef yok).
	var goal_delivery: Dictionary = {}
	var goal_order: Array[String] = []
	var goal_energy_gw: int = 0
	## Dunya'ya aktarilan gucun gunluk fiyati, kredi / GW (1000 MW): ilk MW
	## energy_price, guc buyudukce energy_floor'a iner; energy_half_mw'ta farkin
	## yarisi kalir. energy_eff: aktarimin verimi, binde (bilim artirir).
	var energy_price: int = 0
	var energy_floor: int = 0
	var energy_half_mw: int = 1
	var energy_eff: int = 1000
	var robot_rate: int = 10          ## robot basina, basit iste
	var robot_complex_rate: int = 2   ## robot basina, karmasik iste
	var crew_rate: int = 30           ## kisi basina, her iste
	var robot_cost: Dictionary = {}   ## bir robotun faturasi
	var crew_hire_credits: int = 0    ## kisi basina Dunya'dan getirme bedeli
	var crew_daily_credits: int = 0   ## kisi basina gunluk maas + rotasyon
	var crew_o2_per_hour: int = 0     ## kalici ekip, kisi basina (mili-kg)
	var crew_water_per_hour: int = 0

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
var ships: Dictionary = {}           ## id -> ShipDef
var ship_order: Array[String] = []
var ship_parts: Dictionary = {}      ## id -> ShipPart
var ship_part_order: Array[String] = []
var _designs: Dictionary = {}        ## turetilmis veri: tasarim anahtari -> ShipDef
const SHIP_GRID := 18                ## gemi izgarasi (gemi hucresi), docs/11 G1
## Yukseltmenin isi: yeni surumun insa isinin binde bu kadari (docs/11 G14).
var refit_work_permille: int = 400
## Surumlerin tasarim anahtari -> [tur, surum] (yukleyici doldurur).
var _variant_keys: Dictionary = {}
var nea: NeaConfig = NeaConfig.new()
var _nea_targets: Array = []
## Guc ussu yerleri (NeaTarget, power = true); veri sirasinda.
var power_sites: Array = []
var licenses: Dictionary = {}        ## id -> LicenseDef
var license_order: Array[String] = []
var science: ScienceConfig = ScienceConfig.new()
var science_nodes: Dictionary = {}   ## id -> ScienceNode
var science_order: Array[String] = []
var anomalies: Dictionary = {}       ## id -> AnomalyDef
var anomaly_order: Array[String] = []


func get_ship(id: String) -> ShipDef:
	return ships.get(id, null)


func get_ship_part(id: String) -> ShipPart:
	return ship_parts.get(id, null)


## Turun surumu (yoksa null).
func get_variant(ship_id: String, variant_id: String) -> ShipVariant:
	var sd := get_ship(ship_id)
	if sd == null:
		return null
	for v in sd.variants:
		if (v as ShipVariant).id == variant_id:
			return v
	return null


func get_option(ship_id: String, opt_id: String) -> ShipOption:
	var sd := get_ship(ship_id)
	if sd == null:
		return null
	for o in sd.options:
		if (o as ShipOption).id == opt_id:
			return o
	return null


## Secenek listesinin kanonik bicimi: turun secenek sirasinda, tekrarsiz.
## Bilinmeyen secenek varsa null.
func canon_opts(ship_id: String, raw: Variant) -> Variant:
	var want := {}
	if raw is Array:
		for o in raw:
			if get_option(ship_id, String(o)) == null:
				return null
			want[String(o)] = true
	var out: Array = []
	var sd := get_ship(ship_id)
	if sd != null:
		for o in sd.options:
			if want.has((o as ShipOption).id):
				out.append((o as ShipOption).id)
	return out


## Surumun tasarimina secenekleri uygular (kanonik tasarim).
func option_design(ship_id: String, variant_id: String, opts: Array) -> Array:
	var sv := get_variant(ship_id, variant_id)
	if sv == null:
		return []
	var out: Array = sv.design.duplicate(true)
	for oid in opts:
		var o := get_option(ship_id, String(oid))
		if o == null:
			continue
		for e in out:
			if o.swap.has(String(e["p"])):
				e["p"] = String(o.swap[String(e["p"])])
	return canon_design(out)


## Turun butun surum x secenek birlesimleri: [[surum, [secenekler]], ...].
## Bir surumu degistirmeyen secenek o surumde atlanir.
func variant_combos(ship_id: String) -> Array:
	var sd := get_ship(ship_id)
	var out: Array = []
	if sd == null:
		return out
	for vv in sd.variants:
		var sv: ShipVariant = vv
		var subsets: Array = [[]]
		for o in sd.options:
			var opt: ShipOption = o
			if not option_fits(sv, opt):
				continue
			var more: Array = []
			for s in subsets:
				more.append((s as Array) + [opt.id])
			subsets.append_array(more)
		for s in subsets:
			out.append([sv.id, s])
	return out


## Secenek bu surumde bir parcayi degistiriyor mu?
static func option_fits(sv: ShipVariant, opt: ShipOption) -> bool:
	for e in sv.design:
		if opt.swap.has(String(e["p"])):
			return true
	return false


## Surumun ve seceneklerin oyuncuya gorunen adi: "Küçük Tanker · metan".
func variant_title(ship_id: String, variant_id: String, opts: Array = []) -> String:
	var cls := get_ship(ship_id)
	var sv := get_variant(ship_id, variant_id)
	if cls == null or sv == null:
		return ship_id
	var t := sv.title
	if t == "":
		t = cls.short_name if cls.variants.size() < 2 else "%s %s" % [cls.short_name, sv.name]
	for oid in opts:
		var o := get_option(ship_id, String(oid))
		if o != null:
			t += " · " + (o.short if o.short != "" else o.name)
	return t


## Tasarim bir surume mi uyuyor: [tur, surum, secenekler]; uymuyorsa bos dizi.
func variant_of(design: Array) -> Array:
	return _variant_keys.get(design_key(canon_design(design)), [])


## Ham tasarimi (eylem ya da kayittan) kanonik bicime cevirir: [{p,x,y}],
## y sonra x sirasinda. Bicim bozuksa bos dizi.
static func canon_design(raw: Variant) -> Array:
	var out: Array = []
	if not raw is Array:
		return out
	for e in raw:
		if not e is Dictionary:
			return []
		var d := e as Dictionary
		out.append({ "p": String(d.get("p", "")), "x": int(d.get("x", -1)), "y": int(d.get("y", -1)) })
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["y"]) < int(b["y"]) or (int(a["y"]) == int(b["y"]) and int(a["x"]) < int(b["x"])))
	return out


static func design_key(design: Array) -> String:
	var bits: Array[String] = []
	for e in design:
		bits.append("%s@%d,%d" % [e["p"], int(e["x"]), int(e["y"])])
	return ";".join(bits)


## Tasarimin hucre haritasi: "x:y" -> tasarimdaki sira. Cakisma ya da izgara
## disi varsa bos sozluk.
func design_cells(design: Array) -> Dictionary:
	var cells := {}
	for k in design.size():
		var e: Dictionary = design[k]
		var p := get_ship_part(String(e["p"]))
		if p == null:
			return {}
		for dx in p.w:
			for dy in p.h:
				var x := int(e["x"]) + dx
				var y := int(e["y"]) + dy
				if x < 0 or y < 0 or x >= SHIP_GRID or y >= SHIP_GRID:
					return {}
				var key := "%d:%d" % [x, y]
				if cells.has(key):
					return {}
				cells[key] = k
	return cells


## Tasarim kurallari (docs/11 §2.2). "" = gecerli; degilse oyuncuya yazilan neden.
## Kilitler (arastirma, kurulu modul) dunyaya baglidir: Sim.variant_blocker.
func design_error(design: Array) -> String:
	if design.is_empty():
		return "Izgara boş: bir kokpitle başla."
	var cells := design_cells(design)
	if cells.is_empty():
		for e in design:
			if get_ship_part(String(e["p"])) == null:
				return "Bilinmeyen parça."
		return "Parçalar üst üste biniyor ya da ızgaranın dışında."
	var roots := 0
	var engines := 0
	var tanks := 0
	var rings := 0
	var fuels := {}
	for e in design:
		var p := get_ship_part(String(e["p"]))
		if p.root:
			roots += 1
		if p.dock:
			rings += 1
		if p.fuel_capacity > 0:
			tanks += 1
		if p.thrust_mass > 0:
			engines += 1
			fuels[p.fuel] = true
			# Motor agzi guneye bakar: alttaki hucre bos olmali.
			for dx in p.w:
				if cells.has("%d:%d" % [int(e["x"]) + dx, int(e["y"]) + p.h]):
					return "%s ağzının önü dolu: motorun altındaki hücre boş kalmalı." % p.name
	if roots != 1:
		return "Kokpit yok." if roots == 0 else "Bir gemide tek kokpit olur."
	if engines == 0:
		return "Motor yok."
	if fuels.size() > 1:
		return "Motorlar aynı yakıtı yakmalı."
	if tanks == 0:
		return "Yakıt tankı yok."
	if rings == 0:
		return "Kenetlenme halkası yok."
	# Tek parca: kokpitten kenar komsulugu ile butun hucrelere ulasilmali.
	var start := ""
	for key in cells.keys():
		if get_ship_part(String(design[cells[key]]["p"])).root:
			start = key
			break
	var seen := { start: true }
	var todo: Array = [start]
	while not todo.is_empty():
		var key: String = todo.pop_back()
		var x := int(key.get_slice(":", 0))
		var y := int(key.get_slice(":", 1))
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nk := "%d:%d" % [x + d.x, y + d.y]
			if cells.has(nk) and not seen.has(nk):
				seen[nk] = true
				todo.append(nk)
	if seen.size() != cells.size():
		return "Bütün parçalar kokpite bağlı tek parça olmalı."
	var sd := design_def(design)
	if sd.power < sd.power_use:
		return "Enerji az: tüketim %d kW, paneller %d kW verir." % [sd.power_use, sd.power]
	if sd.heat_reject < sd.power_use:
		return "Isı fazla: %d kW harcanır, gövde ve radyatörler %d kW atar. Radyatör ekle." % [sd.power_use, sd.heat_reject]
	if not sd.thrust_ok():
		return "Motor az: dolu gemi %.1f t, motorlar %.1f t kaldırır." % [sd.full_mass() / 1e6, sd.thrust_mass / 1e6]
	return ""


## Tasarimin turu (docs/11 G6). Kabin once gelir (G13): kollu is gemisi
## yine is gemisidir, kol ona istasyon kurmayi ekler. Metan motorlu tanker
## de tankerdir (surumu, G14).
func design_class(design: Array) -> String:
	var founds := false
	var instrument := false
	var crew := false
	for e in design:
		var p := get_ship_part(String(e["p"]))
		if p == null:
			continue
		founds = founds or p.founds != ""
		instrument = instrument or p.instrument
		crew = crew or p.crew > 0
	if crew:
		return "work_ship"
	if founds:
		return "core_ship"
	if instrument:
		return "research_ship"
	return "tanker"


## Tasarimin turetilmis tanimi (onbellekte): butun degerler parcalardan.
## Kurallara uyup uymadigini design_error soyler; bu her tasarim icin bir tanim verir.
func design_def(raw: Array) -> ShipDef:
	var design := canon_design(raw)
	var key := design_key(design)
	if _designs.has(key):
		return _designs[key]
	var v := ShipDef.new()
	var cls := get_ship(design_class(design))
	if cls != null:
		for prop in ["id", "display_name", "short_name", "description", "requires_anywhere",
				"requires_license", "requires_research"]:
			v.set(prop, cls.get(prop))
	# Surumune uyan tasarim surumun adini alir: "Tanker Mk2" (docs/11 G14).
	var vk: Array = _variant_keys.get(key, [])
	if cls != null and vk.size() == 3 and String(vk[0]) == cls.id:
		var sv := get_variant(cls.id, String(vk[1]))
		v.variant = sv.id
		v.opts = (vk[2] as Array).duplicate()
		v.short_name = variant_title(cls.id, sv.id, v.opts)
		v.display_name = v.short_name if sv.title != "" or cls.variants.size() > 1 or not v.opts.is_empty() \
			else cls.display_name
		if sv.requires_research != "":
			v.requires_research = sv.requires_research
		if sv.requires_anywhere != "":
			v.requires_anywhere = sv.requires_anywhere
	var rate := 0
	var moment := 0                  ## kutle * 2x (hucre merkezinin iki kati)
	var thrust_x := 0
	for e in design:
		var p := get_ship_part(String(e["p"]))
		if p == null:
			continue
		var cx := 2 * int(e["x"]) + p.w
		var pm := p.mass
		v.cells += p.w * p.h
		v.mass += p.mass
		v.heat_reject += p.heat_reject
		if p.thrust_mass > 0:
			thrust_x += cx * p.thrust_mass
		v.build_work += p.build_work
		v.fuel_capacity += p.fuel_capacity
		v.thrust_mass += p.thrust_mass
		v.crew += p.crew
		v.power += p.power
		v.power_use += p.power_use
		v.battery += p.battery
		for c in p.cargo.keys():
			v.cargo_caps[c] = int(v.cargo_caps.get(c, 0)) + int(p.cargo[c])
			v.cargo_capacity += int(p.cargo[c])
		for rid in p.cost.keys():
			v.cost[rid] = int(v.cost.get(rid, 0)) + int(p.cost[rid])
		if p.fuel != "":
			v.fuel = p.fuel
			rate = maxi(rate, p.fuel_rate)
		if p.founds != "":
			v.founds = p.founds
			v.layout = p.layout
		v.robots += p.robots
		if p.instrument and not v.instruments.has(p.id):
			v.instruments.append(p.id)
		if p.requires_research != "" and v.requires_research == "":
			v.requires_research = p.requires_research
		moment += cx * pm
	if v.thrust_mass > 0 and v.mass > 0:
		v.axis_offset = moment * 500 / v.mass - thrust_x * 500 / v.thrust_mass
	v.instruments.sort()
	v.fuel_per_kms = v.mass / 1000 * rate / 1000
	v.drag_area = 2 + v.cells / 8
	v.design = design
	_designs[key] = v
	return v


func get_license(id: String) -> LicenseDef:
	return licenses.get(id, null)


func get_science(id: String) -> ScienceNode:
	return science_nodes.get(id, null)


func get_anomaly(id: String) -> AnomalyDef:
	return anomalies.get(id, null)


## Adaydaki anomali (yoksa null).
func anomaly_at(target_id: String) -> AnomalyDef:
	var all := nea_targets()
	for aid in anomaly_order:
		var a: AnomalyDef = anomalies[aid]
		if a.target_index < all.size() and (all[a.target_index] as NeaTarget).id == target_id:
			return a
	return null


func anomaly_target(a: AnomalyDef) -> NeaTarget:
	var all := nea_targets()
	return all[a.target_index] if a.target_index < all.size() else null


## Anomalinin kilidini actigi dugumler.
func anomaly_unlocks(anomaly_id: String) -> Array[String]:
	var out: Array[String] = []
	for nid in science_order:
		if (science_nodes[nid] as ScienceNode).requires_anomaly == anomaly_id:
			out.append(nid)
	return out


## Dugumun `level`. seviyesinin (1'den) bedeli (puan).
## K: taban; A: taban x seviye; T: taban x growth^(seviye-1).
func level_cost(n: ScienceNode, level: int) -> int:
	var base: int = science.tier_cost[clampi(n.tier, 1, science.tier_cost.size()) - 1]
	match n.kind:
		"A":
			return base * maxi(level, 1)
		"T":
			var c := base
			for _i in maxi(level - 1, 0):
				c = c * science.repeat_growth / 1000
			return c
	return base


## Alt istasyonun kok modulu: o yer turunde ("nea" / "power") kurulabilen kok.
func outpost_root_id(site: String = "nea") -> String:
	for mid in module_order:
		if modules[mid].outpost_root and modules[mid].allowed_at(site):
			return mid
	return ""


## Seed'den turetilen adaylar (docs/10 §2.2). Turetilmis veridir, kayda girmez:
## ayni seed hep ayni adaylari verir. Sim'in RNG akisina dokunmamak icin ayri
## bir DetRng kullanilir.
func nea_targets() -> Array:
	if not _nea_targets.is_empty() or nea.count <= 0:
		return _nea_targets
	var rng := DetRng.new(scenario.seed_value * 31 + 7)
	const LETTERS := "ABCDEFGHJKLMNOPQRSTUVWXY"
	for i in nea.count + nea.extra:
		var t := NeaTarget.new()
		t.id = "nea%d" % (i + 1)
		t.name = "2026 %s%s%d" % [LETTERS[rng.next_range(0, LETTERS.length() - 1)],
			LETTERS[rng.next_range(0, LETTERS.length() - 1)], rng.next_range(1, 99)]
		t.dv_min = rng.next_range(nea.dv_min[0], nea.dv_min[1]) / 100 * 100
		t.dv_span = rng.next_range(nea.dv_span[0], nea.dv_span[1]) / 100 * 100
		t.period = rng.next_range(nea.period[0], nea.period[1]) / 60 * 60
		t.phase = rng.next_range(0, t.period - 1)
		t.transit_eco = rng.next_range(nea.transit_eco[0], nea.transit_eco[1]) / 60 * 60
		t.water_permille = rng.next_range(nea.water_permille[0], nea.water_permille[1])
		t.carbon_permille = rng.next_range(nea.carbon_permille[0], nea.carbon_permille[1])
		t.green_div = nea.green_div
		t.fast_dv_extra = nea.fast_dv_extra
		_nea_targets.append(t)
	# M-tipi adaylar ayri akistan: C-tiplerinin degerleri degismez.
	var mrng := DetRng.new(scenario.seed_value * 31 + 13)
	for i in nea.m_count:
		var t := NeaTarget.new()
		t.kind = "M"
		t.id = "nea%d" % (nea.count + nea.extra + i + 1)
		t.name = "2026 %s%s%d" % [LETTERS[mrng.next_range(0, LETTERS.length() - 1)],
			LETTERS[mrng.next_range(0, LETTERS.length() - 1)], mrng.next_range(1, 99)]
		t.dv_min = mrng.next_range(nea.dv_min[0], nea.dv_min[1]) / 100 * 100
		t.dv_span = mrng.next_range(nea.dv_span[0], nea.dv_span[1]) / 100 * 100
		t.period = mrng.next_range(nea.period[0], nea.period[1]) / 60 * 60
		t.phase = mrng.next_range(0, t.period - 1)
		t.transit_eco = mrng.next_range(nea.transit_eco[0], nea.transit_eco[1]) / 60 * 60
		t.water_permille = mrng.next_range(nea.m_water_permille[0], nea.m_water_permille[1])
		t.carbon_permille = mrng.next_range(nea.m_carbon_permille[0], nea.m_carbon_permille[1])
		t.metal_permille = mrng.next_range(nea.metal_permille[0], nea.metal_permille[1])
		t.green_div = nea.green_div
		t.fast_dv_extra = nea.fast_dv_extra
		_nea_targets.append(t)
	# PGM ve nadir toprak ayri akistan: B asamasinin degerleri degismez.
	var rrng := DetRng.new(scenario.seed_value * 31 + 17)
	for t in _nea_targets:
		if (t as NeaTarget).kind == "M":
			t.pgm_permille = rrng.next_range(nea.pgm_permille[0], nea.pgm_permille[1])
			t.ree_permille = rrng.next_range(nea.ree_permille[0], nea.ree_permille[1])
	# Nikel payi ayri akistan: metalin bir kismi nikel, kalani demir.
	var nrng := DetRng.new(scenario.seed_value * 31 + 23)
	for t in _nea_targets:
		if (t as NeaTarget).kind == "M":
			t.nickel_permille = t.metal_permille * nrng.next_range(nea.nickel_share_permille[0], nea.nickel_share_permille[1]) / 1000
	# Cap ayri akistan: oteki degerler degismez.
	var drng := DetRng.new(scenario.seed_value * 31 + 19)
	for t in _nea_targets:
		var nt: NeaTarget = t
		nt.diameter_m = drng.next_range(80, 500) if nt.kind == "M" else drng.next_range(150, 900)
		nt.diameter_m = nt.diameter_m / 10 * 10
	return _nea_targets


## C-tipi aday sayisi (gorunur + arastirmayla acilabilir); M-tipleri bundan sonra.
func c_target_total() -> int:
	return nea.count + nea.extra


func get_target(id: String) -> NeaTarget:
	for t in power_sites:
		if t.id == id:
			return t
	for t in nea_targets():
		if t.id == id:
			return t
	return null


func get_supplier(id: String) -> SupplierDef:
	return suppliers.get(id, null)


## Bu hat limana yanasan yuk gemisi mi?
func is_freighter(id: String) -> bool:
	var s := get_supplier(id)
	return s != null and s.needs_port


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


## Dunya'dan gelen siparisin kalkis agirligi (kg): kapsulun ve yuk gemisinin
## tasima siniri bununla olculur. Gemi ambarlari order_payload'a bakar.
func order_launch(items: Dictionary) -> int:
	var total := 0
	for rid in items.keys():
		var amount := int(items[rid])
		if amount <= 0:
			continue
		var r := get_resource(rid)
		if r == null:
			continue
		total += Fixed.div_ceil(amount * r.launch(), maxi(r.scale, 1))
	return total


## Iticilerin yaktigi kaynak. Ara perdelerde zafer/hedef yoktur (docs/05 D5b);
## eskiden bu kaynak senaryonun zafer blogundan okunuyordu.
const THRUST_RESOURCE := "propellant"


func get_module(id: String) -> ModuleDef:
	return modules.get(id, null)


## Boy ailesi (docs/15): taban id -> [taban, Buyuk, Dev, ...] (yukleyici doldurur).
var size_variants: Dictionary = {}


## Modulun taban id'si (boy basamagi degilse kendisi).
func base_of(id: String) -> String:
	var d: ModuleDef = modules.get(id, null)
	return id if d == null else d.base_id()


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

var _link_table := {}             ## sinif -> { baglanabildigi sinif: true } (PLACEMENT_LINKS'ten)
const _NO_LINKS := {}
var _fillers := {}                ## basincli mi -> dolgu parca tanimi (filler_for)


## Bu modul sokulunce yerinde kalabilecek dolgu parca: basinclinin yerinde
## basincli koridor, digerlerinin yerinde omurga (yoksa null).
func filler_for(d: ModuleDef) -> ModuleDef:
	if d == null:
		return null
	return filler_of(d.pressurized)


## Dolgu parca: basincli (koridor) ya da basincsiz (omurga); yoksa null.
func filler_of(pressurized: bool) -> ModuleDef:
	if _fillers.is_empty():
		_fillers = { true: null, false: null }
		for mid in module_order:
			var m: ModuleDef = modules[mid]
			if m.filler and _fillers[m.pressurized] == null:
				_fillers[m.pressurized] = m
	return _fillers[pressurized]


## Iki modul tipi birbirine BAGLANABILIR mi? Izinsiz cift yan yana durabilir
## ama aralarinda baglanti olmaz (docs/08 §3).
func can_link(a: ModuleDef, b: ModuleDef) -> bool:
	if a == null or b == null:
		return false
	if a.id == b.id and SAME_TYPE_LINKS.has(a.id):
		return true
	# Sinif cifti tablodan (yer aramasi bunu hucre basina birkac kez sorar).
	if _link_table.is_empty():
		for pair in PLACEMENT_LINKS:
			for i in 2:
				var links: Dictionary = _link_table.get(pair[i], {})
				links[pair[1 - i]] = true
				_link_table[pair[i]] = links
	var row: Dictionary = _link_table.get(a.placement_class, _NO_LINKS)
	if not row.has(b.placement_class):
		return false
	if a.placement_class == "kanat" and b.placement_class == "kanat":
		return a.id == b.id
	return true


func get_resource(id: String) -> ResourceDef:
	return resources.get(id, null)


## Cikarildigi istasyonda kalan kaynak mi (gemi tasimaz)?
func is_local(id: String) -> bool:
	var r: ResourceDef = resources.get(id, null)
	return r != null and r.local


## Kaynagi ureten modullerin kurulabildigi yerler ("leo" / "nea").
func local_sites(id: String) -> Array[String]:
	var out: Array[String] = []
	for mid in module_order:
		var m: ModuleDef = modules[mid]
		if m.has_process() and int(m.process.outputs.get(id, 0)) > 0:
			for site in m.sites:
				if not out.has(site):
					out.append(site)
	return out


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
		if m.requires_anywhere != "" and not modules.has(m.requires_anywhere):
			errors.append("%s: tanimsiz on kosul modulu '%s'" % [mid, m.requires_anywhere])
		if m.requires_license != "" and not licenses.has(m.requires_license):
			errors.append("%s: tanimsiz lisans '%s'" % [mid, m.requires_license])
		for site in m.sites:
			if site != "leo" and site != "nea" and site != "power":
				errors.append("%s: gecersiz yer '%s'" % [mid, site])
		if m.outpost_root and (m.is_root or m.allowed_at("leo") or m.sites.size() != 1):
			errors.append("%s: alt istasyon koku tek bir yer turunde kurulmali ve Safak'in koku olmamali" % mid)
		if m.array_mw < 0 or m.beam_mw < 0 or ((m.array_mw > 0 or m.beam_mw > 0) and m.sites != ["power"]):
			errors.append("%s: array_mw / beam_mw yalniz guc ussu modulunde ve pozitif olabilir" % mid)
		if m.power_beam < 0 or (m.power_beam > 0 and m.allowed_at("power")):
			errors.append("%s: power_beam negatif olamaz; alici guc ussune kurulmaz" % mid)
		# Dolgu parca her yerde, kosulsuz ve sinirsiz birakilabilmeli; tek hucre.
		if m.filler and (m.is_root or m.outpost_root or m.has_zone() or m.footprint > 0 or m.port_area > 0
				or m.needs_free_side or m.max_instances >= 0 or m.sites.size() < 2 or m.requires_module != ""
				or m.requires_anywhere != "" or m.requires_license != "" or m.requires_research != ""
				or m.nea_research != "" or not m.site_requires.is_empty() or not m.rd_addon.is_empty()
				or m.rd_core or m.berths > 0 or m.tier != 1 or m.size_base != ""):
			errors.append("%s: dolgu parca tek hucreli, kosulsuz ve sinirsiz olmali" % mid)
		if m.filler and filler_for(m) != m:
			errors.append("%s: ayni turden (basincli / basincsiz) ikinci dolgu parca" % mid)
		if m.build_work < 0 or m.maint_interval < 0 or m.maint_work < 0:
			errors.append("%s: is ve bakim degerleri negatif olamaz" % mid)
		if m.maint_interval > 0 and m.maint_work <= 0:
			errors.append("%s: bakim araligi olan modulun bakim isi pozitif olmali" % mid)
		for site in m.site_requires.keys():
			if not modules.has(String(m.site_requires[site])):
				errors.append("%s: tanimsiz yer kosulu modulu '%s'" % [mid, m.site_requires[site]])
		if m.mass <= 0:
			errors.append("%s: kutle pozitif olmali" % mid)
		if not PLACEMENT_CLASSES.has(m.placement_class):
			errors.append("%s: gecersiz yerlesim sinifi '%s'" % [mid, m.placement_class])
		if m.is_root and m.placement_class != "basincli":
			errors.append("%s: kok modul basincli olmali (basincli govdenin koku)" % mid)
		if m.zone_length < 0 or m.zone_width < 0 or (m.zone_length > 0) != (m.zone_width > 0):
			errors.append("%s: insaat bolgesinin eni ve boyu birlikte pozitif olmali" % mid)
		elif m.port_area < 0 or (m.port_area > 0 and m.port_area % 2 == 0):
			errors.append("%s: port_area tek sayi olmali" % mid)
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
			if p.refines != "" and not p.inputs.has(p.refines):
				errors.append("%s: rafineri girdisi '%s' tanimsiz" % [mid, p.refines])
			if p.refines != "":
				for rid in p.refined():
					if not GRADE_RESOURCES.has(rid) or not resources.has(rid):
						errors.append("%s: tenorle ayrilamayan cikti '%s'" % [mid, rid])
	if roots != 1:
		errors.append("tam olarak bir kok modul gerekir, %d bulundu" % roots)
	# Yerel kaynak (regolit) tasinmaz: onu isleyen ya da depolayan modul,
	# uretilmedigi yerde kurulabilirse hic calismayan bir tuzak olur.
	for rid in resource_order:
		if not resources[rid].local:
			continue
		var made := local_sites(rid)
		for mid in module_order:
			var m: ModuleDef = modules[mid]
			if not m.storage.has(rid) and not (m.has_process() and m.process.inputs.has(rid)):
				continue
			for site in m.sites:
				if not made.has(site):
					errors.append("%s: yerel kaynak '%s' %s'de uretilmez" % [mid, rid, site])
	if scenario.reference_mass <= 0:
		errors.append("senaryo: reference_mass pozitif olmali")
	for rid in scenario.buyer.order:
		if not resources.has(rid):
			errors.append("alici: tanimsiz kaynak '%s'" % rid)
		elif int(scenario.buyer.prices[rid]) <= 0:
			errors.append("alici: '%s' fiyati pozitif olmali" % rid)
	for rid in scenario.goal_order:
		if not scenario.buyer.sells(rid):
			errors.append("hedef: '%s' aliciya satilmiyor" % rid)
		elif int(scenario.goal_delivery[rid]) <= 0:
			errors.append("hedef: '%s' miktari pozitif olmali" % rid)
	if scenario.goal_energy_gw < 0:
		errors.append("hedef: enerji negatif olamaz")
	if scenario.energy_floor < 0 or scenario.energy_price < scenario.energy_floor or scenario.energy_half_mw <= 0:
		errors.append("senaryo: enerji fiyati (price >= floor >= 0, half_mw > 0) gecersiz")
	if scenario.energy_eff <= 0 or scenario.energy_eff > 1000:
		errors.append("senaryo: aktarim verimi 1..1000 olmali")
	var site_ids := {}
	for ps in power_sites:
		var pt: NeaTarget = ps
		if pt.id == "" or site_ids.has(pt.id) or pt.id.begins_with("nea"):
			errors.append("guc yeri: id'siz, tekrar eden ya da asteroit adiyla cakisan '%s'" % pt.id)
		site_ids[pt.id] = true
		if pt.dv_min <= 0 or pt.transit_eco <= 0 or pt.period <= 0 or pt.sun_permille <= 0:
			errors.append("guc yeri %s: dv, yol suresi ve gunes katsayisi pozitif olmali" % pt.id)
		if not modules.has(pt.root) or not modules[pt.root].outpost_root or not modules[pt.root].allowed_at("power"):
			errors.append("guc yeri %s: '%s' bir guc ussu koku degil" % [pt.id, pt.root])
		if pt.research != "" and not science_nodes.has(pt.research):
			errors.append("guc yeri %s: tanimsiz bilim dugumu '%s'" % [pt.id, pt.research])
		var pcells := { "0:0": true }
		for e in pt.layout:
			var pm := String(e.get("module", ""))
			var pkey := "%d:%d" % [int(e.get("x", 0)), int(e.get("y", 0))]
			if not modules.has(pm) or modules[pm].outpost_root or modules[pm].is_root or not modules[pm].allowed_at("power"):
				errors.append("guc yeri %s: kurulum duzeninde gecersiz modul '%s'" % [pt.id, pm])
			if pcells.has(pkey):
				errors.append("guc yeri %s: kurulum duzeninde %s hucresi dolu" % [pt.id, pkey])
			pcells[pkey] = true
	for part in scenario.buyer.design:
		if not ship_parts.has(String(part.get("p", ""))):
			errors.append("alici gemisi: tanimsiz parca '%s'" % part.get("p", ""))
	for mid in module_order:
		if modules[mid].thrust_propellant > 0 and not resources.has(THRUST_RESOURCE):
			errors.append("%s: itici yakiti '%s' kaynaklarda yok" % [mid, THRUST_RESOURCE])
	if not scenario.starts.has(scenario.base_start):
		errors.append("senaryo: base_start '%s' tanimsiz" % scenario.base_start)
	if not scenario.starts.has(scenario.default_start):
		errors.append("senaryo: default_start '%s' tanimsiz" % scenario.default_start)
	for stid in scenario.start_order:
		var sd: StartDef = scenario.starts[stid]
		for rid in sd.store.keys():
			if not resources.has(rid):
				errors.append("baslangic %s: tanimsiz kaynak '%s'" % [stid, rid])
		for rid in sd.fill:
			if not resources.has(rid):
				errors.append("baslangic %s: tanimsiz doldurulan kaynak '%s'" % [stid, rid])
		if sd.robots < 0:
			errors.append("baslangic %s: robot sayisi negatif" % stid)
		# Ust modul id'leri: kontrol + kurulu gelenler, sonra listedeki sira.
		var placed := 1
		for mid in module_order:
			if modules[mid].starts_built and not modules[mid].is_root:
				placed += 1
		for e in sd.layout:
			var mid := String(e.get("module", ""))
			if not modules.has(mid):
				errors.append("baslangic %s: tanimsiz modul '%s'" % [stid, mid])
			var parent := int(e.get("parent", 0))
			if parent < 1 or parent > placed:
				errors.append("baslangic %s: %s icin ust modul %d henuz yok" % [stid, mid, parent])
			if not Fixed.DIRS.has(String(e.get("dir", ""))):
				errors.append("baslangic %s: %s icin gecersiz yon" % [stid, mid])
			placed += 1
	for lid in license_order:
		if (licenses[lid] as LicenseDef).credits <= 0:
			errors.append("lisans %s: bedel pozitif olmali" % lid)
	errors.append_array(_validate_science())
	for sid in ship_order:
		var sh: ShipDef = ships[sid]
		if not resources.has(sh.fuel):
			errors.append("gemi %s: tanimsiz yakit '%s'" % [sid, sh.fuel])
		if sh.fuel_capacity <= 0 or sh.fuel_per_kms <= 0 or sh.mass <= 0:
			errors.append("gemi %s: yakit, tuketim ve kutle pozitif olmali" % sid)
		if sh.founds != "" and (not modules.has(sh.founds) or not modules[sh.founds].outpost_root):
			errors.append("gemi %s: '%s' bir asteroit koku degil" % [sid, sh.founds])
		if sh.requires_anywhere != "" and not modules.has(sh.requires_anywhere):
			errors.append("gemi %s: tanimsiz on kosul '%s'" % [sid, sh.requires_anywhere])
		if sh.requires_license != "" and not licenses.has(sh.requires_license):
			errors.append("gemi %s: tanimsiz lisans '%s'" % [sid, sh.requires_license])
		for rid in sh.cost.keys():
			if not block_order.has(rid):
				errors.append("gemi %s: '%s' yapi tasi degil" % [sid, rid])
		if sh.build_work < 0 or sh.crew < 0:
			errors.append("gemi %s: is ve murettebat negatif olamaz" % sid)
	for rid in scenario.robot_cost.keys():
		if not block_order.has(rid):
			errors.append("senaryo: robot faturasinda '%s' yapi tasi degil" % rid)
	if scenario.robot_rate <= 0 or scenario.robot_complex_rate <= 0 or scenario.crew_rate <= 0:
		errors.append("senaryo: isgucu hizlari pozitif olmali")
	if nea.count > 0:
		for pair in [nea.dv_min, nea.dv_span, nea.period, nea.transit_eco, nea.water_permille, nea.carbon_permille]:
			if pair.size() != 2 or pair[0] > pair[1] or pair[0] < 0:
				errors.append("senaryo nea: aralik [alt, ust] olmali: %s" % str(pair))
		if nea.period[0] < 60:
			errors.append("senaryo nea: periyot en az 60 tick olmali")
		if nea.water_permille[1] + nea.carbon_permille[1] > 1000:
			errors.append("senaryo nea: su + karbon binde 1000'i asamaz")
		if nea.m_water_permille[1] + nea.m_carbon_permille[1] + nea.metal_permille[1] \
				+ nea.pgm_permille[1] + nea.ree_permille[1] > 1000:
			errors.append("senaryo nea: M-tipi su + karbon + metal binde 1000'i asamaz")
		if nea.nickel_share_permille[0] < 0 or nea.nickel_share_permille[1] > 1000:
			errors.append("senaryo nea: nikel payi binde 0-1000 olmali")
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


## Bilim icerigi: laboratuvarlar, aletler, on kosullar, kilitler.
func _validate_science() -> Array[String]:
	var errors: Array[String] = []
	for nid in science_order:
		var n: ScienceNode = science_nodes[nid]
		if not ["K", "A", "T"].has(n.kind):
			errors.append("bilim %s: gecersiz tur '%s'" % [nid, n.kind])
		if n.kind == "K" and n.levels != 1:
			errors.append("bilim %s: kesif tek seviyeli olmali" % nid)
		if not science.fields.has(n.field):
			errors.append("bilim %s: tanimsiz alan '%s'" % [nid, n.field])
		if n.addon != "" and (not modules.has(n.addon) or modules[n.addon].rd_addon.is_empty()):
			errors.append("bilim %s: '%s' bir ARGE eklentisi degil" % [nid, n.addon])
		if n.requires_anomaly != "" and get_anomaly(n.requires_anomaly) == null:
			errors.append("bilim %s: tanimsiz anomali '%s'" % [nid, n.requires_anomaly])
		for r in n.requires:
			if not science_nodes.has(String(r["node"])):
				errors.append("bilim %s: tanimsiz on kosul '%s'" % [nid, r["node"]])
		for e in n.effects:
			if not EFFECT_KINDS.has((e as ScienceEffect).kind):
				errors.append("bilim %s: tanimsiz etki '%s'" % [nid, (e as ScienceEffect).kind])
			var tgt := (e as ScienceEffect).target
			if tgt != "*" and not modules.has(tgt):
				errors.append("bilim %s: etki hedefi '%s' bir modul degil" % [nid, tgt])
	for mid in module_order:
		var m: ModuleDef = modules[mid]
		if m.requires_research != "" and not science_nodes.has(m.requires_research):
			errors.append("%s: tanimsiz bilim dugumu '%s'" % [mid, m.requires_research])
		if m.nea_research != "" and not science_nodes.has(m.nea_research):
			errors.append("%s: tanimsiz bilim dugumu '%s'" % [mid, m.nea_research])
		for f in m.rd_addon:
			if not science.fields.has(f):
				errors.append("%s: tanimsiz bilim alani '%s'" % [mid, f])
	for sid in ship_order:
		var sh: ShipDef = ships[sid]
		if sh.requires_research != "" and not science_nodes.has(sh.requires_research):
			errors.append("gemi %s: tanimsiz bilim dugumu '%s'" % [sid, sh.requires_research])
		if sh.variants.is_empty():
			errors.append("gemi %s: surumu yok" % sid)
		var vids := {}
		for vv in sh.variants:
			var sv: ShipVariant = vv
			var tag := "gemi %s %s" % [sid, sv.id]
			if sv.id == "" or vids.has(sv.id):
				errors.append("%s: surum id'si bos ya da tekrar" % tag)
			vids[sv.id] = true
			if sv.requires_research != "" and not science_nodes.has(sv.requires_research):
				errors.append("%s: tanimsiz bilim dugumu '%s'" % [tag, sv.requires_research])
			if sv.requires_anywhere != "" and not modules.has(sv.requires_anywhere):
				errors.append("%s: tanimsiz modul '%s'" % [tag, sv.requires_anywhere])
			var why := design_error(sv.design)
			if why != "":
				errors.append("%s: tasarim gecersiz: %s" % [tag, why])
			elif design_class(sv.design) != sid:
				errors.append("%s: tasarim %s turu veriyor" % [tag, design_class(sv.design)])
			var vk: Array = variant_of(sv.design)
			if vk.size() != 3 or String(vk[0]) != sid or String(vk[1]) != sv.id or not (vk[2] as Array).is_empty():
				errors.append("%s: tasarimi baska bir surumle ayni" % tag)
		for oo in sh.options:
			var opt: ShipOption = oo
			var tag := "gemi %s secenek %s" % [sid, opt.id]
			if opt.requires_research != "" and not science_nodes.has(opt.requires_research):
				errors.append("%s: tanimsiz bilim dugumu '%s'" % [tag, opt.requires_research])
			if opt.requires_anywhere != "" and not modules.has(opt.requires_anywhere):
				errors.append("%s: tanimsiz modul '%s'" % [tag, opt.requires_anywhere])
			for from in opt.swap.keys():
				var a := get_ship_part(String(from))
				var b := get_ship_part(String(opt.swap[from]))
				if a == null or b == null:
					errors.append("%s: tanimsiz parca" % tag)
				elif a.w != b.w or a.h != b.h:
					errors.append("%s: %s ile %s ayni boyda degil" % [tag, a.id, b.id])
		# Her birlesim gecerli bir gemi olmali (enerji, isi, itki): dengesiz
		# birlesim oyuna girmeden burada yakalanir.
		for c in variant_combos(sid):
			if (c[1] as Array).is_empty():
				continue
			var d := option_design(sid, String(c[0]), c[1])
			var why := design_error(d)
			if why != "":
				errors.append("gemi %s %s + %s: %s" % [sid, c[0], ", ".join(c[1]), why])
			elif design_class(d) != sid:
				errors.append("gemi %s %s + %s: tasarim %s turu veriyor" % [sid, c[0], ", ".join(c[1]), design_class(d)])
			else:
				var ck: Array = variant_of(d)
				if ck.size() != 3 or String(ck[1]) != String(c[0]) or ck[2] != c[1]:
					errors.append("gemi %s %s + %s: tasarimi baska bir birlesimle ayni" % [sid, c[0], ", ".join(c[1])])
	for pid in ship_part_order:
		var ins: ShipPart = ship_parts[pid]
		var iid := pid
		if ins.founds != "" and (not modules.has(ins.founds) or not modules[ins.founds].outpost_root):
			errors.append("parca %s: '%s' bir asteroit koku degil" % [iid, ins.founds])
		if not ins.layout.is_empty() and ins.founds == "":
			errors.append("parca %s: kurulum duzeni yalniz istasyon kuran alette olur" % iid)
		var cells := { "0:0": true }
		for e in ins.layout:
			var lm := String(e.get("module", ""))
			var key := "%d:%d" % [int(e.get("x", 0)), int(e.get("y", 0))]
			if not modules.has(lm) or modules[lm].outpost_root or modules[lm].is_root:
				errors.append("parca %s: kurulum duzeninde gecersiz modul '%s'" % [iid, lm])
			elif not modules[lm].allowed_at("nea"):
				errors.append("parca %s: '%s' asteroitte kurulamaz" % [iid, lm])
			if cells.has(key):
				errors.append("parca %s: kurulum duzeninde %s hucresi dolu" % [iid, key])
			cells[key] = true
		if ins.robots < 0:
			errors.append("parca %s: robot sayisi negatif olamaz" % iid)
	for pid in ship_part_order:
		var sp: ShipPart = ship_parts[pid]
		if sp.requires_research != "" and not science_nodes.has(sp.requires_research):
			errors.append("parca %s: tanimsiz bilim dugumu '%s'" % [pid, sp.requires_research])
		if sp.requires_anywhere != "" and not modules.has(sp.requires_anywhere):
			errors.append("parca %s: tanimsiz modul '%s'" % [pid, sp.requires_anywhere])
		if sp.founds != "" and not modules.has(sp.founds):
			errors.append("parca %s: tanimsiz kok modul '%s'" % [pid, sp.founds])
		if sp.fuel != "" and not resources.has(sp.fuel):
			errors.append("parca %s: tanimsiz yakit '%s'" % [pid, sp.fuel])
		if sp.w < 1 or sp.h < 1 or sp.w > SHIP_GRID or sp.h > SHIP_GRID:
			errors.append("parca %s: boyut gecersiz" % pid)
		for c in sp.cargo.keys():
			if not ["general", "liquid", "gas", "cryo", "solid"].has(c):
				errors.append("parca %s: tanimsiz kargo sinifi '%s'" % [pid, c])
	var used := {}
	for aid in anomaly_order:
		var a: AnomalyDef = anomalies[aid]
		var ap := get_ship_part(a.instrument)
		if ap == null or not ap.instrument:
			errors.append("anomali %s: tanimsiz alet '%s'" % [aid, a.instrument])
		if a.target_index < 0 or a.target_index >= nea.count + nea.extra:
			errors.append("anomali %s: aday sirasi aralik disinda" % aid)
		if used.has(a.target_index):
			errors.append("anomali %s: adayda zaten anomali var" % aid)
		used[a.target_index] = true
		if a.hours <= 0:
			errors.append("anomali %s: sure pozitif olmali" % aid)
		if anomaly_unlocks(aid).is_empty():
			errors.append("anomali %s: hicbir dugumun kilidini acmiyor" % aid)
	if not science_order.is_empty() and science.institute_levels.is_empty():
		errors.append("bilim: enstitu seviyeleri yok")
	return errors


## Istasyon genelinde bir kaynagi depolayabilen modul var mi? Kapasitesi olmayan
## bir kaynak uretilemez; bu denetim sessiz kilitlenmenin onune gecer.
func has_storage_for(resource_id: String) -> bool:
	for mid in module_order:
		if modules[mid].storage.has(resource_id):
			return true
	return false
