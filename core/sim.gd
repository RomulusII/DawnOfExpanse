class_name Sim
extends RefCounted
## [1] Deterministik tick simulasyonu — yorunge istasyonu modeli.
##
## Bu sinif motora hicbir bicimde bagimli degildir: sahne, render, girdi, dosya IO
## ve kayan nokta kullanmaz. Girdi = (seed, eylem listesi); cikti = (durum, skor).
## Ayni girdi her platformda bit-birebir ayni ciktiyi vermek zorundadir.
##
## MODEL: Istasyon bir izgara uzerinde modullerden olusur. Bitisik moduller
## kendiliginden baglidir (docs/05). Bagli olan her sey ORTAK HATTI paylasir —
## tek bir guc barasi, tek bir isi butcesi, tek bir madde stogu. Gercek
## istasyonlar boyle calisir ve bu, elle kablolamayi tumden ortadan kaldirir.
## Oksijen fazlasi gerilimi kaybolmaz: ortak stokta O2 birikir, tank kapasitesi
## dolar, elektrolizor geri basincla durur.

## Bir modulun yasam dongusu. Oyuncu once TASARLAR (PLANNED), sonra "Insa Et"
## der (AWAITING); malzeme geldiginde insaat baslar (BUILDING).
## Sira onemlidir: is_built() bunun uzerine kuruludur.
enum ModuleState { PLANNED, AWAITING, BUILDING, IDLE, RUNNING, STALLED }

## Siparisin yolculugu: yolda -> dok bekliyor -> dokta bosaltiliyor.
## DOCKING: gemi iskeleyi tuttu, yanasiyor; kargo kenetlenme bitince
## (dock_ticks sonra) BERTHED'da aktarilir. Kayittaki sayilar degismesin
## diye sona eklendi.
enum OrderState { TRANSIT, WAITING_BERTH, BERTHED, DOCKING }

## Bir modulun NEDEN durdugu. Sadece "DURDU" demek yetmez: istasyonun toplam
## isi/guc gostergesi saglikli gorunurken bir surec yine de durabilir, cunku
## duran surec kendi yukunu da uretmez. Sebep kaydedilmezse oyuncu bakip
## "bozuk galiba" der — nitekim dedi.
enum StallReason {
	NONE,
	INPUT,          ## girdi kaynagi yok
	OUTPUT_FULL,    ## cikti icin depo kapasitesi yok (geri basinc)
	POWER,          ## enerji butcesi yetmedi
	HEAT,           ## atik isi atilamiyor (radyator yuzeyi yetmiyor)
	BLACKOUT,       ## taban yukler bile karsilanamiyor
	OVERHEAT,       ## taban isi bile atilamiyor
	NO_FUEL,        ## itici yakacak yakit bulamadi
	NO_BERTH,       ## bos iskele yok (tanker yanasamiyor)
	RESERVE,        ## satis stoku rezerve indirirdi (ornek: yakitin %10'u kalir)
}

class StationModule extends RefCounted:
	var id: int
	var def_id: String
	var x: int
	var y: int
	var state: int = ModuleState.PLANNED
	var stall_reason: int = StallReason.NONE
	var build_progress: int = 0     ## yapilan kurulum isi
	## Calisma hizi, binde (tam hiz = 1000).
	var pace: int = 0
	var enabled: bool = true
	## Secenek surec acik mi (Metan Unitesi: oksijenini kendisi uretir).
	var opt: bool = false
	## Yedek surecle mi calisiyor (Yakit Unitesi: yakit dolu, yalniz O2)?
	var alt: bool = false
	## Kizaksa insaat bolgesinin baktigi yon (konduğu anda tek komsunun tersi).
	var zone_dir: String = ""
	## Buyuk modulse (footprint) alaninin baktigi yon: tek komsunun tersi.
	var foot_dir: String = ""
	## Boy basamagi (docs/15): kurulunca istasyondaki ayni ailenin kucuk
	## boylarini sok (bedelleri iade edilir).
	var replaces: bool = false
	## Sokulen bir modulun yerinde kalmis dolgu parca (omurga, koridor): ussu
	## bir arada tuttugu surece durur, ucta kalinca kendiliginden sokulur.
	var left: bool = false
	## Insaat alanina tasinmis yapi taslari (AWAITING): depodan cikar, yer
	## acar; fatura tamamlaninca insaat baslar. Sokulurse depoya doner.
	var staged: Dictionary = {}

	func is_built() -> bool:
		return state >= ModuleState.IDLE

	## Malzemesi odenmis mi? Odenmemis modul sokulurse iade de olmaz.
	## Faturanin insaat alanina henuz gelmemis kismi.
	func bill_left(cost: Dictionary) -> Dictionary:
		var out := {}
		for rid in cost.keys():
			var n := int(cost[rid]) - int(staged.get(rid, 0))
			if n > 0:
				out[rid] = n
		return out

	func is_paid() -> bool:
		return state >= ModuleState.BUILDING

class Order extends RefCounted:
	var id: int
	var supplier_id: String
	var items: Dictionary = {}       ## kaynak_id -> kalan miktar
	var cost: int = 0
	var arrive_tick: int = 0
	var state: int = OrderState.TRANSIT
	var berth_module: int = 0        ## hangi dokta bagli
	var price_permille: int = 1000   ## verildigi andaki irtifa fiyat carpani (iade icin)
	var dock_tick: int = 0           ## yanasmaya basladigi tick (DOCKING)

	func remaining() -> int:
		var total := 0
		for rid in items.keys():
			total += int(items[rid])
		return total

## Gemi durumu (docs/10 §2.4).
enum ShipState {
	AWAITING,   ## kizakta, malzeme bekliyor
	BUILDING,   ## kizakta insa ediliyor
	READY,      ## kizakta hazir, gorev bekliyor
	DOCKING,    ## istasyonda, iskele bekliyor
	BERTHED,    ## iskelede: bosaltiyor, yukluyor, yakit aliyor
	WAITING,    ## istasyonun yorungesinde: pencere ya da gorev bekliyor
	TRANSIT,    ## yolda
}

## Gemi neden bekliyor?
## SWAP: eskiden alet degisimi (docs/11 G10); alet yuvasi kalkti (G14), artik
## kullanilmaz. Kayittaki sayilar degismesin diye yerinde duruyor.
## NO_WORK: tahsisli gemi Safak'ta bekliyor, kurallar tasinacak yuk istemiyor
## (docs/11 L3).
enum ShipStall { NONE, NO_ROUTE, NO_BERTH, NO_SPACE, NO_FUEL, WINDOW, SWAP, NO_WORK }

## Durakta hangi evrede: varista bosaltir, sonra yukler; Safak'ta yukleme bitince
## iskeleyi birakip pencereyi bekler (READY).
enum ShipPhase { UNLOAD, LOAD, READY }

## Kati urun alicisi (docs/11 F3): yok, Dunya'dan yolda, liman bekliyor,
## yanasiyor, yukleniyor.
enum BuyerState { NONE, TRANSIT, WAITING, DOCKING, LOADING }

class Ship extends RefCounted:
	## Tasarimindan turetilen tanim (onbellek, ship_def): kayda girmez.
	var def: ContentDb.ShipDef = null
	var def_design: Array = []
	var id: int
	var def_id: String
	var state: int = ShipState.AWAITING
	var stall: int = ShipStall.NONE
	var phase: int = ShipPhase.LOAD
	## Bulundugu istasyon. Yoldayken HEDEF istasyon; -1 = varinca yeni istasyon kurulur.
	var at: int = 0
	var slipway: int = 0          ## kizaktaysa kizagin modul id'si
	var progress: int = 0         ## yapilan insaat isi
	var staged: Dictionary = {}   ## kizaga tasinmis yapi taslari (AWAITING)
	var target: String = ""       ## cekirdek gemisinin adayi
	var route: int = 0            ## is gemisinin gorev yeri (0 = Safak)
	## Tasiyicinin tahsisi (docs/11 L2): hizmet ettigi asteroit istasyonlari, sirayla.
	var routes: Array = []
	var next_route: int = 0       ## sirada bakilacak tahsis (routes indeksi)
	var leg: int = 0              ## Safak'tan bu sefer gidilecek istasyon (0 = secilmedi)
	## Sabit manifesto (docs/11 L4): kurallar yerine deliver/bring tasinir.
	var manifest: bool = false
	var deliver: Dictionary = {}  ## Safak'tan her sefer goturulecek: kaynak -> miktar
	var bring: Array = []         ## asteroitten getirilecek kaynaklar (sirali)
	var fast: bool = false        ## rota hep hizli kalksin mi
	## Istasyon emirlerini otomatik uygula: tasiyici en acil istasyona gider.
	var auto: bool = false
	var hurry: bool = false       ## siradaki kalkis hemen ve hizli
	var from_station: int = 0
	var depart_tick: int = 0
	var arrive_tick: int = 0
	var cargo: Dictionary = {}
	var fuel: int = 0
	var berth: int = 0            ## yanastigi iskele modulu
	## Gemi tasarimi (docs/11 §2): kanonik parca listesi [{p, x, y}]; turun bir
	## surumunun tasarimi (G14), surumu de buradan cikar (ship_variant). Bos:
	## elle kurulmus (test/arac) gemi, turunun ilk surumu.
	var design: Array = []
	## Arastirma gemisi hedefte: geri cagrildi mi (donus penceresinde kalkar).
	var recall: bool = false
	var turn_tick: int = -1       ## yolda geri dondugu tick (gorsel: donus manevrasi)
	var leg_fuel: int = 0         ## bu sefer icin kalkista ayrilan yakit (geri donuste hesap)
	var fuel_order: int = 0       ## Dunya'dan gemiye gelen acil yakit (0 = yok)
	var fuel_order_tick: int = 0  ## o yakitin varis tick'i
	## Kizakta yukseltme (docs/11 G14): { design } eski tasarim (iptalde geri
	## gelir). Bos = yukseltme yok. Yukseltilen gemi kizakta
	## AWAITING/BUILDING durumundadir; is bitince limana doner.
	var refit: Dictionary = {}

var content: ContentDb
var rng: DetRng

var tick: int = 0
## Takvimin ilk gunu ("YYYY-AA-GG"): yeni oyun gercek tarihle baslar. Yalniz
## gosterim (saat, harita); simulasyon tarih kullanmaz. Bos: senaryonunki.
var start_date: String = ""
var modules: Array = []              ## StationModule, id sirasinda
var _grid: Dictionary = {}           ## hucre anahtari (_key) -> modul id
var _next_id: int = 1
var _instance_count: Dictionary = {} ## def_id -> kurulu + insa halindeki sayi
var _scan: ScanCache = null          ## acik arama oturumu (kayda girmez; bkz. scan_begin)
var _scan_off := false               ## yalniz test: onbelleksiz ve budamasiz referans yol
## Yeniden duzenleme plani (Rearrange) calisma kopyasinda acar: yerlestirilen
## modul zaten ussundur; yer, adet, kilit ve on modul kosullari (quick_block)
## yeni kurulum icindir, sorulmaz. Kayda girmez.
var _owned := false

## Ortak stok: istasyon genelinde tek envanter.
var store: Dictionary = {}           ## kaynak_id -> miktar
var store_capacity: Dictionary = {}  ## kaynak_id -> kapasite (kurulu depolardan)

## Ekonomi
var credits: int = 0
## Kredi hatti (esnek hesap): bakiye eksiye, limite kadar iner. Faiz her
## dakikanin borcundan birikir, gun sonunda tahsil edilir (dunya kokunde).
var debt_minutes: int = 0        ## bu gun biriken borc * dakika
var interest_last: int = 0       ## son tahsil edilen gunluk faiz
var interest_total: int = 0      ## bugune dek odenen faiz
## Kasa defteri (dunya kokunde): son LEDGER_DAYS gunun gelir/giderleri,
## [0] bugun. Her gun { kategori: kredi } (+ gelir, - gider). Kategoriler:
## order, invest, license, institute, research, refund, contract, hire,
## interest, wages, "sale:<modul>".
var ledger: Array = []
var ledger_day: int = 0          ## ledger[0]'in oyun gunu
## Tasima sayaci, defterle ayni gunlerde: tasima kalemi -> sefer sayisi,
## "<kalem>:kg" -> tasinan agirlik. Kasa tasima satirinin altinda gosterir.
var haul: Array = []
var orders: Array = []               ## Order, id sirasinda
var _next_order_id: int = 1
## Depo dolu oldugu icin bosaltilamayan siparis var mi (dok kilitli)?
var port_locked: bool = false

## Guc hatti
var power_generated: int = 0
var power_used: int = 0
var battery_charge: int = 0
var battery_capacity: int = 0
## Karartma: uretim taban yuku gunduz bile karsilamiyor, surecler durur.
var brownout: bool = false
## Batarya golgede taban yuku tasimiyor: surecler yalniz guneste calisir.
var shade_dark: bool = false

## Isi hatti
var heat_generated: int = 0
var heat_capacity: int = 0
var overheat: bool = false

## Bu tick en az bir surec ENERJI / ISI yetmedigi icin durdu mu?
##
## Genel karartma ve asiri isinma bayraklari yetmez: taban yukler karsilaniyor
## ama surecler icin artan kalmiyorsa istasyon "saglikli" gorunurken uretim
## durur. Bu iki bayrak darbogazin gercek sebebini ayirt eder.
var power_limited: bool = false
var heat_limited: bool = false

## Kaynak -> dakikada tuketilen miktar (son hesaptaki gercek hiz). Post yazar,
## alim kurali okur (_buy_burn).
var use_rate: Dictionary = {}

## Yorunge
var altitude: int = 0
var drag_per_tick: int = 0
## Oyuncunun hedef irtifasi: iticiler altinda calisir (docs/03 §4).
var target_altitude: int = 0
## Son tick'in hava yogunlugu (binde; ref irtifada 1000) ve calisabilir
## iticilerin toplam itkisi (m/tick). Itki suruklemeden azsa irtifa duser.
var air_density: int = 1000
var thrust_per_tick: int = 0
## Iticilerin bu tick'te kullandigi itki (m; + yukari, - asagi) ve yaktigi
## yakit (ic birim). Hedefte itki tam suruklemeyi karsilar (docs/03 §4).
var thrust_used: int = 0
var thrust_burn: int = 0
## Istasyon deorbit_altitude'a indi: yorungeden dustu, kosu bitti.
var deorbited: bool = false
## Kurulu modullerin toplam kuru kutlesi (mili-kg).
var station_mass: int = 0
var sunlit: bool = true

## Lojistik kurallari (docs/11 L1): kaynak -> [en az, en cok]. En az 0 = alt
## sinir yok; en cok -1 = ust sinir yok. Tasiyicilar yuku bunlara gore secer.
var rules: Dictionary = {}
## Satis esikleri (yalniz Safak): kaynak -> stogun bu miktarin ustu satilir.
var sell_rules: Dictionary = {}
## Pazar havuzu: kaynak -> yakin zamanda satilan miktar (depo birimi). Fiyat
## havuz buyudukce duser, havuz saatte erir.
var market: Dictionary = {}
var buyer_state: int = BuyerState.NONE
var buyer_tick: int = 0          ## evrenin bittigi ya da basladigi tick
var buyer_port: int = 0          ## yanastigi Gemi Limani
var buyer_last: Dictionary = {}  ## son satis: { tick, credits, items, port }

## --- Dunya'ya teslimat ve hedefler (docs/05 karar 7-9) --- yalnizca dunyada.
## Alicinin goturdugu miktar: kaynak -> ay kutulari (DELIVERY_MONTHS + 1 tane;
## sonuncusu suren ay). delivered_month son kutunun ayidir (tick / DELIVERY_PERIOD).
const DELIVERY_PERIOD := Fixed.TICKS_PER_DAY * 365 / 12
const DELIVERY_MONTHS := 12
const GOAL_ENERGY := "energy"
var delivered: Dictionary = {}
var delivered_month: int = 0
## Oyun boyunca toplam teslimat, kaynak -> miktar.
var delivered_total: Dictionary = {}
## Ulasilan hedefler: hedef -> ulasildigi tick. Kalicidir: 12 aylik teslimat
## sonradan dusse de hedef ulasilmis kalir.
var goals_met: Dictionary = {}
## Gunes Kusagi (docs/05): guc ussunde kurulu ve acik dizilerin urettigi ve
## aktarim modullerinin tasiyabildigi guc, MW (_recalc_station). Ussun kendi
## guc hattindan ayridir.
var array_mw: int = 0
var beam_mw: int = 0
## Guc Alicisi: bu istasyonun alicilarinin istedigi guc, Wh / tick
## (_recalc_station) ve kusagin butun alicilara verebildigi pay, binde (yalniz
## dunyada; cizelge kusak ya da alicilar degisince gunceller).
var beam_need: int = 0
var beam_share: int = 0

## Yatirimla acilmis tedarikciler, tedarikci_id -> true (docs/09). Bastan acik
## tedarikciler burada tutulmaz.
var unlocked: Dictionary = {}

## --- Kilitler (docs/13) --- yalnizca dunyada (Safak) tutulur.
## Alinmis Dunya lisanslari, lisans_id -> true.
var licenses: Dictionary = {}
## Dunyada en az bir kez KURULMUS modul tipleri, def_id -> true. Kilometre
## taslari kalicidir: kazici sokulse de rafineri kilidi acik kalir.
var ever_built: Dictionary = {}

## --- Bilim (docs/14) --- yalnizca dunyada tutulur.
## Tamamlanan seviye, dugum -> seviye.
var research: Dictionary = {}
## Suren seviyede biriken puan, dugum -> puan.
var research_progress: Dictionary = {}
## Arastirma sirasi: [dugum id]. Tek siradir: enstitunun ve yorunge
## cekirdeklerinin puani ilk arastirilabilir dugume gider (docs/05 "Tek bilim").
var research_queue: Array = []
## Anomaliler (docs/14 §2.3): cozulenler ve cozum ilerlemesi (saat).
var anomalies_solved: Dictionary = {}
var anomaly_progress: Dictionary = {}
## Dunya ARGE enstitusu: 0 = kurulmadi. Yukseltme bitis tick'i (0 = yok).
var institute_level: int = 0
var institute_budget: int = 0
var institute_upgrade_at: int = 0
## Son saatte enstitu butcesi odenemedi mi (gosterim + uyari).
var institute_unpaid: bool = false
## Suren arastirmanin saatlik puani, bonus icinde (gosterim).
var research_rate: int = 0
## Etki onbellegi: turetilmis veridir, kayda girmez; arastirma degisince bosalir.
var _effects: Dictionary = {}
var _effects_valid: bool = false
var _kinds: Dictionary = {}            ## _mods_of onbellegi
var _kinds_key: Array = []

## --- Cok istasyon (docs/10 §2.1) ---
## Sim dunyanin kendisidir ve Safak'i (istasyon 0) dogrudan tasir. Asteroit
## istasyonlari outposts icinde alt simulasyonlardir: kendi izgarasi, deposu,
## gucu, isisi ve iskelesi vardir; kredi, tick ve gemiler dunyanindir.
var station_id: int = 0
## Bulundugu aday ("" = Safak, alcak Dunya yorungesi).
var site: String = ""
## Us tipi (Akin, 2027-01-01: "Uslere us tipi diye bir enum ekleriz, sorguyu
## buna gore yapariz"). HOME Safak, MINE asteroit madeni, POWER guc ussu (GEO;
## ayni tip baska yorungelerde de kurulabilir, yer yalniz katsayi degistirir).
enum BaseType { HOME, MINE, POWER }
const SITE_KINDS := ["leo", "nea", "power"]
var _base: int = BaseType.HOME
var _base_site: String = ""          ## _base'in hesaplandigi yer
## Alt istasyonun dunyasi; Safak'ta null. Kayda girmez: yukleyen kurar.
## Zayif referans: dunya alt istasyonu tutar; alt istasyon da dunyayi guclu
## tutsaydi RefCounted dongusu ikisini de hic serbest birakmazdi.
var _world: WeakRef = null
var outposts: Array = []             ## Sim, station_id sirasinda
var _next_station_id: int = 1
var ships: Array = []                ## Ship, id sirasinda
var _next_ship_id: int = 1
## Depodaki regolitin tenoru, binde (docs/10 §2.3): asteroit kendi regolitini
## kazar, tenor adayin bilesimidir (post.gd). Regolit tasinmaz, karismaz;
## rafineri cikisini buna gore verir.
var grade_water: int = 0
var grade_carbon: int = 0
var grade_metal: int = 0      ## metal: demir + nikel
var grade_nickel: int = 0     ## metalin icindeki nikel (regolitin bindesi)
## Fazla gaz atimi (istasyon geneli, varsayilan kapali): acikken elektrolizor
## H2 deposu doluyken durmaz, yalniz yer kalmayan H2'yi uzaya atar. O2 H2'den
## hizli tukendiginde gerekir; kapaliyken dolu H2 elektrolizi durdurur.
var vent_excess: bool = false
## Kosunun baslangic duzeni (scenario.json "starts"; yalnizca bilgi).
var start_id: String = ""
var grade_pgm: int = 0
var grade_ree: int = 0

## --- Isgucu (docs/12) ---
## Robot istasyonlarinda uretilmis robotlar (yerlesik robotlar modulden gelir).
var robots_built: int = 0
## Siparisi verilmis robotlar (docs/12 W11): faturasi bekleyen faturaya girer,
## malzeme gelince modullerden once uretilir.
var robots_queued: int = 0
## Kalici ekip (yasam birimi) ve yoldaki ekip: [{ "n": kisi, "arrive": tick }].
var crew: int = 0
var crew_incoming: Array = []
## Ekibin yasam destegi bu saat karsilandi mi? Karsilanmazsa calismaz.
var crew_supplied: bool = true
## Istasyonun bakim yuku, binde is/dakika (docs/12 §5): kurulu modullerin
## toplami. Turetilir, kaydedilmez; moduller ya da bilim degisince yenilenir.
var maint_load: int = 0
## Oyuncunun insaat sirasi (modul id'leri). Listede olmayan bekleyen moduller
## id sirasiyla sona eklenir. Sira hem malzemenin hem isgucunun once kime
## gidecegini belirler.
var build_order: Array = []
## Otomatik su siparisi: su (stok + yoldaki) kapasitenin %20'sine inince en
## ucuz hattan, kredinin yettigi kadar su ismarlanir. Yalnizca Dunya yorungesinde.
var auto_water: bool = false
## Bilesenler (yapi elemani, mekanizma, elektronik): Depo ekraninda uc bilesen
## icin ORTAK alis ve satis siniri (her bilesenin kendi kapasitesinin yuzdesi).
## Otomatik alis acikken biri alis sinirinin altina dusunce Dunya'dan bir kapsul
## dolusu bilesen ismarlanir, sayilari esitleyecek bicimde. Otomatik satis
## acikken satis sinirinin ustu aliciya satilir. Yalnizca Safak'ta.
var comp_buy_pct: int = 20
var comp_sell_pct: int = 80
## Yakit ve gazlar (FLUIDS): kaynak -> { buy, sell (kapasitenin yuzdesi),
## auto_buy, auto_sell }. Varsayilan: alis kapali %0, satis acik %20.
## Satis siniri %10'un altina inmez. Yalnizca Safak'ta.
var fluid_limits: Dictionary = {}
## Asteroit istasyonu: Safak'ta yeterli yakit/gaz yokken bekleyen kapsul
## (kaynak -> istenen miktar). Bilgi ekraninda uyari olarak gorunur.
var fluid_wait: Dictionary = {}
var auto_comp_buy: bool = false
var auto_comp_sell: bool = false
## Asteroit istasyonu: bilesen kapsulu Safak'tan gelir. Safak'ta istenen kadar
## bilesen yoksa siparis bekler; bekleyen kapsulun icerigi (her tick yeniden
## hesaplanir).
var comp_wait: Dictionary = {}
## Sinirlar (Lojistik ekrani): grup ya da "r:<kaynak>" -> [en az, en cok],
## kapasitenin yuzdesi. Safak'ta en azin alti satin alinir, en cogun ustu
## satilir; ucuncu deger "madenden iste" cizgisidir (req_pct); yakitta en az ayni zamanda gemi ikmal
## payidir. Asteroitte en azin alti Safak'tan istenir, en cogun ustu Safak'a
## gonderilir. Sinir konan kaynakta eski ayarlarin (otomatik su/bilesen/yakit,
## satis esigi, kural) yerine gecer.
var limits: Dictionary = {}
## Tum maden istasyonlarinin ortak sinirlari (yalniz dunyada tutulur). Asteroit
## limits_own acik degilse bunlari kullanir; aciksa kendi limits'ini.
var outpost_limits: Dictionary = {}
## Yeni oyunda madenlerin ortak bilesen siniri (en az %90).
const MINE_COMP_LIMIT := [90, 100]
var limits_own: bool = false
## Madenden Safak'a su geldi mi (bir kez: arayuz satin almayi kismayi onerir).
var mine_water: bool = false
## Otomatik alimlar (yalniz dunyada): [[tick, kredi], ...], son 30 gun.
var auto_log: Array = []
## Asteroit taramasi (docs/09 §4): adaylar gozlemevleri bulunca haritada
## gorunur. Gozlemevinde calisan her kisi/robot tick basina bir puan verir;
## search_ticks * observers puanda bir aday bulunur.
var asteroids_found: bool = false    ## eski kayit/test: izinli adaylarin hepsi gorunur
var nea_found: Array = []            ## bulunan adaylar, bulunma sirasiyla
var nea_search_pts: int = 0
## Son tick'te havuzun gucu (gosterim): robot ve insan sayisi.
var work_robots: int = 0
var work_crew: int = 0
## Bilim ve gozlem arasinda bilimin payi, binde (oyuncunun tek is gucu ayari).
var science_share: int = 500
## Bu saatte biriken yorunge puani (tick basina saatlik hiz toplanir).

## Zaman cizelgesi (dunya kokunde): ince olcekli miktarlar ve siradaki olaylar.
## advance() disinda Sim'e bagli degildir (dongusel referans olmasin).
var _line: Timeline = null
var _line_saved: Dictionary = {}     ## kayittan gelen, henuz kurulmamis cizelge
var _touched: bool = false           ## oyuncu emri verildi: cizelge yeniden bakmali
var _left_hash: int = 0


func _init(content_db: ContentDb, outpost_site: String = "", world: Sim = null,
		start: String = "") -> void:
	content = content_db
	rng = DetRng.new(content.scenario.seed_value)
	site = outpost_site
	_world = weakref(world) if world != null else null
	if site != "":
		# Alt istasyon (maden ya da guc ussu): koku gemiyle gelir. Surukleme,
		# golge, baslangic stogu ve Dunya siparisi yoktur.
		var here := content.get_target(site)
		var root_id := here.root if here != null and here.root != "" else content.outpost_root_id()
		if root_id != "":
			_spawn_built(root_id, 0, 0)
		sunlit = true
		_recalc_station()
		return
	outpost_limits["comp"] = MINE_COMP_LIMIT.duplicate()
	altitude = content.scenario.start_altitude
	target_altitude = content.scenario.thrust_setpoint
	credits = content.scenario.start_credits
	start_id = start if content.scenario.starts.has(start) else content.scenario.base_start
	var sd: ContentDb.StartDef = content.scenario.starts.get(start_id)
	_place_start_modules()
	if sd != null:
		_place_start_layout(sd)
	_recalc_station()
	if sd == null:
		return
	robots_built = mini(sd.robots, robot_slots())
	if sd.credits > 0:
		credits = sd.credits
	# Baslangic stogu kapasite hesaplandiktan SONRA konur, yoksa kirpilir.
	for rid in sd.store.keys():
		store[rid] = mini(int(sd.store[rid]), capacity_of(rid))
	for rid in sd.fill:
		store[rid] = capacity_of(rid)


## Oyun bos bir izgarada baslamaz: kontrol modulu merkezde, yaninda en az bir
## dok hazir durur. Dok olmadan hicbir siparis inemez, yani oyun baslamaz bile.
func _place_start_modules() -> void:
	var root_id := content.root_module_id()
	if root_id == "":
		return
	_spawn_built(root_id, 0, 0)
	for mid in content.module_order:
		var d := content.get_module(mid)
		if not d.starts_built or d.is_root:
			continue
		# Kok modulun ilk bos komsusuna yerlestirilir.
		for dir in Fixed.DIRS:
			var nx := Fixed.dir_delta_x(dir)
			var ny := Fixed.dir_delta_y(dir)
			if _grid.has(_key(nx, ny)):
				continue
			_spawn_built(mid, nx, ny)
			break


## Baslangic duzeninin modulleri kurulu gelir. Yerlesim kurallarina uymayan
## (ya da henuz kilitli olmayan halde konamayacak) giris atlanir; test bunu yakalar.
func _place_start_layout(sd: ContentDb.StartDef) -> void:
	for e in sd.layout:
		var parent := get_module(int(e["parent"]))
		if parent == null:
			continue
		var dir := String(e["dir"])
		var x := parent.x + Fixed.dir_delta_x(dir)
		var y := parent.y + Fixed.dir_delta_y(dir)
		var err := place_error(x, y, String(e["module"]))
		if err != PlaceError.OK and err != PlaceError.LOCKED:
			continue
		_spawn_built(String(e["module"]), x, y)


func _spawn_built(def_id: String, x: int, y: int) -> void:
	var m := StationModule.new()
	m.id = _next_id
	_next_id += 1
	m.def_id = def_id
	m.x = x
	m.y = y
	m.state = ModuleState.IDLE
	_mark_built(def_id)
	if content.get_module(def_id).footprint > 0:
		m.foot_dir = _foot_dir_for(x, y, content.get_module(def_id))
	modules.append(m)
	_occupy(m)
	_instance_count[def_id] = int(_instance_count.get(def_id, 0)) + 1


# ---------------------------------------------------------------- eylemler ---

## Bir oyuncu eylemini uygular. Basarisizsa false doner ve durum degismez.
func apply_action(action: Dictionary) -> bool:
	# Istasyona ozgu eylem baska bir istasyona gidiyorsa oraya yonlenir.
	var sid := int(action.get("station", 0))
	if sid != station_id:
		if _world != null:
			return false
		var st := get_station(sid)
		if st == null:
			return false
		return st.apply_action(action)
	var ok := false
	var kind := String(action.get("type", ""))
	# Acik arama oturumu (tasarim taslagi eylemleri art arda uygularken acik
	# tutar): yerlestirme onbellegi kendi gunceller (_do_place); baska her eylem
	# onbelleksiz calisir, bitince oturum taze kurulur.
	var scan_depth := 0
	if _scan != null and kind != "place" and kind != "attach":
		scan_depth = _scan.depth
		_scan = null
	match kind:
		"place":
			ok = _do_place(int(action.get("x", 0)), int(action.get("y", 0)),
				String(action.get("module", "")))
		"attach":
			# Eski bicim (komsu + yon). Ayni hucreye "place" demektir; eski
			# replay'ler ve testler bu yuzden aynen gecerli kalir.
			var parent := get_module(int(action.get("parent", 0)))
			var dir := String(action.get("dir", ""))
			if parent != null and Fixed.DIRS.has(dir):
				ok = _do_place(parent.x + Fixed.dir_delta_x(dir), parent.y + Fixed.dir_delta_y(dir),
					String(action.get("module", "")))
		"remove":
			ok = _do_remove(int(action.get("module", 0)))
		"replace_small":
			ok = _do_replace_small(int(action.get("module", 0)), bool(action.get("on", true)))
		"toggle":
			ok = _do_toggle(int(action.get("module", 0)), bool(action.get("enabled", true)))
		"set_vent":
			ok = _do_set_vent(bool(action.get("vent", false)))
		"set_option":
			ok = _do_set_option(int(action.get("module", 0)), bool(action.get("on", false)))
		"commit":
			ok = _do_commit()
		"set_science_share":
			science_share = clampi(int(action.get("value", 500)), 0, 1000)
			ok = true
		"quick_build":
			ok = _do_quick_build(String(action.get("module", "")))
		"rearrange":
			ok = _do_rearrange(action.get("steps", []), bool(action.get("drop_small", false)))
		"order":
			ok = _do_order(String(action.get("supplier", "")), action.get("items", {}))
		"return_order":
			ok = _do_return_order(int(action.get("order", 0)))
		"purge":
			ok = _do_purge(int(action.get("module", 0)))
		"invest":
			ok = _do_invest(String(action.get("supplier", "")))
		"buy_license":
			ok = _do_buy_license(String(action.get("license", "")))
		"found_institute":
			ok = _do_found_institute()
		"institute_budget":
			ok = _do_institute_budget(int(action.get("budget", 0)))
		"upgrade_institute":
			ok = _do_upgrade_institute()
		"queue_research":
			ok = _do_queue_research(String(action.get("node", "")), int(action.get("index", -1)))
		"unqueue_research":
			ok = _do_unqueue_research(String(action.get("node", "")))
		"recall_ship":
			ok = _do_recall_ship(int(action.get("ship", 0)))
		"order_ship_fuel":
			ok = _do_order_ship_fuel(int(action.get("ship", 0)))
		"build_ship":
			ok = _do_build_ship(int(action.get("at", 0)), int(action.get("slipway", 0)),
				String(action.get("ship", "")), String(action.get("variant", "")), action.get("options", []))
		"refit_ship":
			ok = _do_refit_ship(int(action.get("ship", 0)), int(action.get("slipway", 0)),
				String(action.get("variant", "")), action.get("options", []))
		"cancel_ship":
			ok = _do_cancel_ship(int(action.get("ship", 0)))
		"launch":
			ok = _do_launch(int(action.get("ship", 0)), String(action.get("target", "")),
				action.get("deliver", {}), bool(action.get("fast", false)))
		"set_route":
			ok = _do_set_route(int(action.get("ship", 0)), int(action.get("route", 0)),
				action.get("deliver", {}), action.get("bring", []), bool(action.get("fast", false)))
		"hurry":
			ok = _do_hurry(int(action.get("ship", 0)))
		"set_rule":
			ok = _do_set_rule(String(action.get("resource", "")), int(action.get("min", 0)),
				int(action.get("max", -1)))
		"allocate":
			ok = _do_allocate(int(action.get("ship", 0)), int(action.get("to", 0)), bool(action.get("on", true)))
		"set_manifest":
			ok = _do_set_manifest(int(action.get("ship", 0)), bool(action.get("on", false)),
				action.get("deliver", null), action.get("bring", null))
		"set_limit":
			ok = _do_set_limit(String(action.get("key", "")), int(action.get("min", 0)),
				int(action.get("max", 100)), bool(action.get("clear", false)), bool(action.get("shared", false)),
				int(action.get("req", -1)))
		"own_limits":
			ok = _do_own_limits(bool(action.get("on", false)))
		"auto_haul":
			ok = _do_auto_haul(int(action.get("ship", 0)), bool(action.get("on", false)))
		"set_fast":
			ok = _do_set_fast(int(action.get("ship", 0)), bool(action.get("fast", false)))
		"advisor_apply":
			ok = _do_advisor_apply()
		"set_sell":
			ok = _do_set_sell(String(action.get("resource", "")), int(action.get("above", -1)))
		"call_buyer":
			ok = _do_call_buyer()
		"build_robot":
			ok = _do_build_robot()
		"queue_robot":
			ok = _do_queue_robot(int(action.get("count", 1)))
		"scrap_robot":
			ok = _do_scrap_robot()
		"hire_crew":
			ok = _do_hire_crew(int(action.get("count", 1)))
		"dismiss_crew":
			ok = _do_dismiss_crew(int(action.get("count", 1)))
		"auto_water":
			ok = _world == null
			if ok:
				auto_water = bool(action.get("on", false))
		"auto_comp":
			ok = _world == null or String(action.get("mode", "")) == "buy"
			if ok:
				if String(action.get("mode", "")) == "sell":
					auto_comp_sell = bool(action.get("on", false))
				elif String(action.get("mode", "")) == "buy":
					auto_comp_buy = bool(action.get("on", false))
				else:
					ok = false
		"comp_limit":
			ok = _do_comp_limit(int(action.get("buy", -1)), int(action.get("sell", -1)))
		"fluid_limit":
			ok = _do_fluid_limit(String(action.get("resource", "")), int(action.get("buy", -1)),
				int(action.get("sell", -1)))
		"auto_fluid":
			ok = _do_auto_fluid(String(action.get("resource", "")), String(action.get("mode", "")),
				bool(action.get("on", false)))
		"set_altitude":
			ok = _do_set_altitude(int(action.get("altitude", 0)))
		"build_priority":
			ok = _do_build_priority(int(action.get("module", 0)), int(action.get("to", 0)))
		"dismiss_ship":
			ok = _do_dismiss_ship(int(action.get("ship", 0)))
	if ok:
		_recalc_station()
		world()._touched = true
	if scan_depth > 0:
		_scan = null
		scan_begin()
		if _scan != null:
			_scan.depth = scan_depth
	return ok


## Bir modulu bos bir hucreye koyar. Proje karari (2026-12-04, docs/05): port
## butcesi yoktur; ussun herhangi bir modulune BITISIK her bos hucreye modul
## konabilir ve bitisik her modul bagli sayilir (basincli ciftler tunelle,
## digerleri kafesle). Hepsi ortak havuzu paylasir.
func _do_place(x: int, y: int, def_id: String) -> bool:
	# Cok hucreli modulde kural ve alan yonu ayni hucreleri birkac kez sorar:
	# ikisi tek arama oturumunda. Disarida acik bir oturum varsa (eylemler art
	# arda uygulaniyor) o kullanilir ve yeni modulle guncellenir.
	var d0 := content.get_module(def_id)
	var scanned := d0 != null and d0.multicell
	if scanned:
		scan_begin()
	if not can_place(x, y, def_id):
		if scanned:
			scan_end()
		# Hucre (ya da alan) bos degil ama orada yalniz dolgu parca varsa ustune.
		return _do_place_over(x, y, def_id)
	# Yeni modul once TASARIDIR. Malzeme ancak "Insa Et" dendikten ve fatura
	# karsilandiktan sonra harcanir; boylece tasarlamak bedava, kurmak pahalidir.
	var m := _new_module(x, y, d0, _foot_dir_for(x, y, d0) if d0.footprint > 0 else "")
	modules.append(m)
	_occupy(m)
	_instance_count[def_id] = int(_instance_count.get(def_id, 0)) + 1
	if _scan != null:
		_scan_add(m)
	if scanned:
		scan_end()
	return true


## Yeni TASARI modul (listeye eklenmez). foot_dir: alanli modulun alan yonu.
func _new_module(x: int, y: int, d: ContentDb.ModuleDef, foot_dir: String) -> StationModule:
	var m := StationModule.new()
	m.id = _next_id
	_next_id += 1
	m.def_id = d.id
	m.x = x
	m.y = y
	m.state = ModuleState.PLANNED
	if d.has_zone():
		m.zone_dir = slipway_dir(x, y)
	if d.footprint > 0:
		m.foot_dir = foot_dir
	return m


# ------------------------------------------------- dolgu parcanin ustune kurma ---

## _over_plan'in "ustune kurma soz konusu degil" yaniti (hucrede / alanda dolgu
## parca yok): cagiran olagan yerlesim hatasini gosterir.
const NO_OVER := -1


## Dolgu parcanin (omurga, basincli koridor) USTUNE kurma. Hucre, cok hucreli
## modulde butun alan, dolgu parcalardan bosalmis sayilir; modul oraya olagan
## kurallarla konabiliyorsa ve yerine gecince hicbir komsu usten kopmuyor,
## basincli govde bolunmuyor, hicbir bilim platformu govdeden ayrilmiyorsa
## konur. Kaldirilan parcalarin bedeli iade edilir. Yaniti: PlaceError.OK, neden
## olmadigi, ya da NO_OVER.
func place_over_error(x: int, y: int, def_id: String) -> int:
	var pre := quick_block(def_id)
	if pre != PlaceError.OK:
		return pre
	return int(_over_plan(x, y, content.get_module(def_id))["err"])


## Olagan yolla ya da dolgu parcanin ustune: bu tip bu hucreye konabilir mi?
func can_place_any(x: int, y: int, def_id: String) -> bool:
	return can_place(x, y, def_id) or place_over_error(x, y, def_id) == PlaceError.OK


## Ustune kurma plani: { err, dir (cok hucrelide alan yonu), lift (kaldirilacak
## dolgu parcalar) }. Deneme gercek listeyi degistirip geri koyar; acik arama
## oturumu varsa bitince taze kurulur.
func _over_plan(x: int, y: int, d: ContentDb.ModuleDef) -> Dictionary:
	var here := module_at(x, y)
	if here != null and (here.def_id == d.id or not content.get_module(here.def_id).filler):
		return { "err": NO_OVER }
	if here == null and not d.multicell:
		return { "err": NO_OVER }
	var depth := 0
	if _scan != null:
		depth = _scan.depth
		_scan = null
	var out := { "err": NO_OVER }
	if not d.multicell:
		out = _over_try(x, y, d, "", [here])
	else:
		# Yon tercihi olagan yerlesimdeki gibi: hucredeki parca yokmus gibi.
		var own: Array = [] if here == null else [here]
		var at := _lift(own)
		var dirs := _multicell_dirs(x, y)
		_unlift(own, at)
		for dir in dirs:
			var lift: Variant = _fillers_in(foot_rect(x, y, dir, d.footprint))
			if lift == null or (lift as Array).is_empty():
				continue
			var res := _over_try(x, y, d, dir, lift)
			if int(res["err"]) == PlaceError.OK:
				out = res
				break
			if int(out["err"]) == NO_OVER:
				out = res
	if depth > 0:
		scan_begin()
		if _scan != null:
			_scan.depth = depth
	return out


## Dikdortgendeki moduller: hepsi dolgu parcaysa listesi (bos olabilir), biri
## bile baska turdense null.
func _fillers_in(r: Dictionary) -> Variant:
	var out: Array = []
	for cy in range(int(r["y0"]), int(r["y1"]) + 1):
		for cx in range(int(r["x0"]), int(r["x1"]) + 1):
			var m := module_at(cx, cy)
			if m == null or out.has(m):
				continue
			if not content.get_module(m.def_id).filler:
				return null
			out.append(m)
	return out


## Parcalar kaldirilmisken modul (x, y)'ye konabiliyor mu, konunca yapi bozuluyor mu?
func _over_try(x: int, y: int, d: ContentDb.ModuleDef, dir: String, lift: Array) -> Dictionary:
	var near := {}
	for f: StationModule in lift:
		for nid in neighbors_of(f.x, f.y):
			near[nid] = true
	var at := _lift(lift)
	var e: int = _multicell_error(x, y, d, dir) if d.multicell else _cell_error(x, y, d)
	if e == PlaceError.OK:
		var m := _new_module(x, y, d, dir if d.multicell else (slipway_dir(x, y) if d.footprint > 0 else ""))
		_next_id -= 1                    # deneme: kimlik harcanmaz
		m.id = -1 - modules.size()
		modules.append(m)
		_occupy(m)
		e = _over_breaks(near)
		modules.pop_back()
		_vacate(m)
	_unlift(lift, at)
	return { "err": e, "dir": dir, "lift": lift }


## Ustune kurma denemesinden sonra yapi: us tek parca mi, govde tek parca mi,
## kaldirilan parcalarin komsusu bilim platformlari hala govdeye bitisik mi?
func _over_breaks(near: Dictionary) -> int:
	if not _stays_connected_without(null, false):
		return PlaceError.OVER_DETACHES
	if not _stays_connected_without(null, true):
		return PlaceError.OVER_SPLITS_PRESSURE
	for nid in near.keys():
		var n := get_module(int(nid))
		if n != null and _needs_hull(n) and not _has_hull_neighbor(n, null):
			return PlaceError.OVER_SCIENCE
	return PlaceError.OK


## Modulleri gecici olarak listeden ve izgaradan kaldirir; yanit _unlift icin
## listedeki yerleridir.
func _lift(mods: Array) -> Array:
	var at: Array = []
	for m: StationModule in mods:
		at.append(modules.find(m))
	var order: Array = range(mods.size())
	order.sort_custom(func(a: int, b: int) -> bool: return int(at[a]) > int(at[b]))
	for i: int in order:
		modules.remove_at(int(at[i]))
		_vacate(mods[i])
	return at


func _unlift(mods: Array, at: Array) -> void:
	var order: Array = range(mods.size())
	order.sort_custom(func(a: int, b: int) -> bool: return int(at[a]) < int(at[b]))
	for i: int in order:
		modules.insert(int(at[i]), mods[i])
		_occupy(mods[i])


func _do_place_over(x: int, y: int, def_id: String) -> bool:
	if quick_block(def_id) != PlaceError.OK:
		return false
	var d := content.get_module(def_id)
	var plan := _over_plan(x, y, d)
	if int(plan["err"]) != PlaceError.OK:
		return false
	var depth := 0
	if _scan != null:
		depth = _scan.depth
		_scan = null
	for f: StationModule in plan["lift"]:
		_give_back(_take_out(f))
	var dir := String(plan["dir"])
	var m := _new_module(x, y, d, dir if d.multicell else (slipway_dir(x, y) if d.footprint > 0 else ""))
	modules.append(m)
	_occupy(m)
	_instance_count[def_id] = int(_instance_count.get(def_id, 0)) + 1
	if depth > 0:
		scan_begin()
		if _scan != null:
			_scan.depth = depth
	return true


## Tasarim ekranina girmeden kurulum: modul en uygun hucreye konur, gerekirse
## once omurga (en cok iki) eklenir; hepsi dogrudan malzeme kuyruguna girer.
func _do_quick_build(def_id: String) -> bool:
	if quick_block(def_id) != PlaceError.OK:
		return false
	var spot := quick_spot(def_id)
	if spot.is_empty():
		return false
	var added: Array[int] = []
	for t in spot["truss"]:
		var c: Vector2i = t
		if not _do_place(c.x, c.y, "truss"):
			break
		added.append(modules[modules.size() - 1].id)
	var at: Vector2i = spot["at"]
	if added.size() != (spot["truss"] as Array).size() or not _do_place(at.x, at.y, def_id):
		for mid in added:
			_do_remove(mid)
		return false
	added.append(modules[modules.size() - 1].id)
	for mid in added:
		get_module(mid).state = ModuleState.AWAITING
	return true


## Hucreden bagimsiz engel (site, kilit, sinir, on kosul); yoksa OK.
func quick_block(def_id: String) -> int:
	var d := content.get_module(def_id)
	if d == null or d.is_root or d.outpost_root or d.arm_only:
		return PlaceError.UNKNOWN
	if _owned:
		return PlaceError.OK
	if not d.allowed_at(site_kind()) or rock_useless(def_id):
		return PlaceError.SITE
	if d.max_instances >= 0 and int(_instance_count.get(def_id, 0)) >= d.max_instances:
		return PlaceError.MAX_INSTANCES
	if d.requires_module != "" and not has_module_type(d.requires_module):
		return PlaceError.REQUIRES
	if not module_unlocked(def_id):
		return PlaceError.LOCKED
	if d.site_requires.has(site_kind()) and not has_module_type(String(d.site_requires[site_kind()])):
		return PlaceError.REQUIRES
	return PlaceError.OK


const QUICK_TRUSS_PENALTY := 60       ## her eklenen omurga puandan duser
const QUICK_GOOD_SCORE := -150        ## bundan iyi dogrudan yer varsa omurga aranmaz
const GROWTH_LOSS_PENALTY := 150      ## basincli govdenin kaybettigi her buyume hucresi
const GROWTH_DEPTH := 3               ## buyume payi govdeden bu kadar adim olculur
const GROWTH_MIN := 12                ## govdenin bundan az buyume hucresi kalmasin
const GROWTH_SQUEEZE_PENALTY := 1000  ## payi alt sinirin altina indiren yer
const GROWTH_GAIN_BONUS := 40         ## basincli modulun govdeye kattigi her buyume hucresi
const HULL_RESERVE_PENALTY := 1500    ## modul (ya da alani) kendi bolgesinin disina tasarsa
const QUICK_BAD_SCORE := -750         ## bundan kotu secim (bolge disi) varken iki omurgali yol da denenir
const ZONE_FAR := 1 << 20             ## bolgelerin "sonsuz" kenari (hucre)


## Ussun iki bolgesi (docs/08 §10; Akin, 2026-12-29). Kokun (kontrol modulu)
## sutunu ve BATISI ("sol", kuzey yukaridayken) basincli govdenindir; DOGUSU
## ("sag") basincsiz modullerin. Boylece govdenin onu hic kapanmaz ve basincli
## moduller birbirine yakin kalir; us dogu-bati ekseninde buyur.
##
## Otomatik yerlestirme ve yeniden duzenleme basincsiz modulu (kizak bolgesi,
## liman alani, buyuk modul alani dahil) govde tarafina, basincli modulu ote
## tarafa KOYMAZ: agir ceza, yani baska hic yer yoksa yine de koyar. Istisna:
## basincli govdeye baglanmasi gereken bilim platformlari (rd_addon) iki
## tarafa da konur. Elle yerlestirme serbesttir. Bolgelerin ucu aciktir
## (ZONE_FAR); eski sabit 7 x 10 "govde alani" 70 hucrelik govdede doluyor,
## otesinde govdenin cevresi kapaniyordu.
##
## hull_reserve(): govde tarafi. Kok basincli degilse (asteroit) bolge yok: {}.
func hull_reserve() -> Dictionary:
	var rid := _root_id()
	if rid == 0:
		return {}
	var rm := get_module(rid)
	if not content.get_module(rm.def_id).pressurized:
		return {}
	return { "x0": rm.x - ZONE_FAR, "x1": rm.x, "y0": rm.y - ZONE_FAR, "y1": rm.y + ZONE_FAR, "hull": true }


## Basincsiz modullerin tarafi (govde tarafinin dogusu); bolge yoksa {}.
static func work_side(hull: Dictionary) -> Dictionary:
	if hull.is_empty():
		return {}
	var x := int(hull["x1"])
	return { "x0": x + 1, "x1": x + ZONE_FAR, "y0": int(hull["y0"]), "y1": int(hull["y1"]) }


## Modul c'ye konursa res alanina girer mi (hucreleri, kizak bolgesi, buyuk
## modul alani ya da liman alani). res: basincsiz modul icin govde tarafi,
## basincli modul icin ote taraf.
func _in_hull_reserve(c: Vector2i, d: ContentDb.ModuleDef, res: Dictionary) -> bool:
	if res.is_empty():
		return false
	if d.multicell:
		# Modulun kaplayacagi hucreler: konabildigi yondeki alan, yon yoksa
		# yalniz kendi hucresi (gecici ekleyip module_cells sormakla ayni).
		var dir := multicell_dir(c.x, c.y, d.id)
		if dir == "":
			if _rect_has(res, c.x, c.y):
				return true
		elif _rects_overlap(res, foot_rect(c.x, c.y, dir, d.footprint)):
			return true
	elif _rect_has(res, c.x, c.y):
		return true
	if d.has_zone() and _rects_overlap(res, zone_rect(c.x, c.y, slipway_dir(c.x, c.y), d)):
		return true
	if d.footprint > 0 and _rects_overlap(res, foot_rect(c.x, c.y, _foot_dir_for(c.x, c.y, d), d.footprint)):
		return true
	if d.port_area > 0 and _rects_overlap(res, port_rect(c.x, c.y, d)):
		return true
	return false


## Basincli govdenin buyume payi: govdeden bos hucreler uzerinden en cok
## GROWTH_DEPTH adimda varilan hucreler (bitisik bos hucre 1. adim). Yalniz
## bitisik hucreleri saymak yetmez: her yani kapali tek bos hucre govdeye bir
## modul daha alir ama govde oradan buyuyemez. Kizak bolgesi, buyuk modul alani
## ve liman gemi alani dolu sayilir. skip: dolu sayilacak hucre; extra: ayrica
## kapanacak alanlar.
func pressure_growth(skip := Vector2i(1 << 30, 0), extra: Array = []) -> int:
	# Arama oturumunda alanlar hucre tablosundan sorulur; oturum disinda
	# listeler burada bir kez kurulur.
	var rects: Array = extra
	var hull: Array = modules
	if _scan != null:
		hull = _scan.press
		_scan.growth_calls += 1
	else:
		rects = build_zones()
		rects.append_array(footprints())
		rects.append_array(port_areas())
		rects.append_array(extra)
	# Hucreler anahtarla gezilir (komsu: anahtar +-1, +-KEY_ROW); koordinat
	# yalniz dikdortgen listesi (rects) doluysa gerekir. Kapali ya da atlanan
	# hucre goruldu sayilir ama ne sayilir ne de oradan yayilinir.
	var sc := _scan
	var skip_k := skip.y * KEY_ROW + skip.x
	var plain := rects.is_empty()
	var seen := {}
	var frontier: Array[int] = []
	var fx: Array[int] = []
	var fy: Array[int] = []
	for m: StationModule in hull:
		if sc == null and not content.get_module(m.def_id).pressurized:
			continue
		for c in module_cells(m):
			var ck := c.y * KEY_ROW + c.x
			for i in 4:
				var k: int = ck + KEY_STEP[i]
				if _grid.has(k) or seen.has(k):
					continue
				seen[k] = true
				if k == skip_k:
					continue
				if sc != null and (sc.zone_cells.has(k) or sc.foot_cells.has(k) or sc.port_cells.has(k)):
					continue
				if not plain and _in_rects(rects, Vector2i(c.x + STEP_X[i], c.y + STEP_Y[i])):
					continue
				frontier.append(k)
				fx.append(c.x + STEP_X[i])
				fy.append(c.y + STEP_Y[i])
	var n := frontier.size()
	for depth in range(1, GROWTH_DEPTH):
		var next: Array[int] = []
		var nx: Array[int] = []
		var ny: Array[int] = []
		for j in frontier.size():
			var ck := frontier[j]
			for i in 4:
				var k: int = ck + KEY_STEP[i]
				if _grid.has(k) or seen.has(k):
					continue
				seen[k] = true
				if k == skip_k:
					continue
				if sc != null and (sc.zone_cells.has(k) or sc.foot_cells.has(k) or sc.port_cells.has(k)):
					continue
				if not plain and _in_rects(rects, Vector2i(fx[j] + STEP_X[i], fy[j] + STEP_Y[i])):
					continue
				next.append(k)
				nx.append(fx[j] + STEP_X[i])
				ny.append(fy[j] + STEP_Y[i])
		n += next.size()
		frontier = next
		fx = nx
		fy = ny
	return n


func _in_rects(rects: Array, c: Vector2i) -> bool:
	for r in rects:
		if _rect_has(r, c.x, c.y):
			return true
	return false


## En iyi yer: { at: Vector2i, truss: [Vector2i...] } ya da {}. Once omurgasiz
## yerler; hicbiri yoksa bir, sonra iki omurgali yollar denenir.
func quick_spot(def_id: String) -> Dictionary:
	scan_begin()
	var out := _quick_spot(def_id)
	scan_end()
	return out


func _quick_spot(def_id: String) -> Dictionary:
	# Buyume payi bir kez, omurgasiz olculur; gecici omurgalarin yedigi de kayba yazilir.
	# Iki bolgeli uste govdenin onu hep acik: pay olculmez (_cell_growth 0 doner).
	var base := -1
	if _has_pressurized():
		base = 0 if _zoned() else pressure_growth()
	# Sinir hucreleri bir kez: asagidaki donguler de ayni (gecici eklemeler
	# geri alinmis) durumdan baslar.
	var edge := _frontier()
	var best := _best_cell(def_id, edge, base)
	if not best.is_empty() and (int(best["score"]) > QUICK_GOOD_SCORE or def_id == "truss"):
		return { "at": best["at"], "truss": [] }
	if def_id == "truss":
		return {}
	# Dogrudan yer yok ya da kotu (liman alani, ayrilmis hucre): omurgali yollar da denenir.
	var pick := {}
	var pick_score := 0
	if not best.is_empty():
		pick = { "at": best["at"], "truss": [] }
		pick_score = int(best["score"])
	var res := hull_reserve()
	# Omurganin hucreden bagimsiz on kosulu (quick_block) dongu boyunca
	# degismez: gecici eklemeler her adimda geri alinir. Bir kez sorulur.
	var truss := content.get_module("truss")
	var truss_ok := truss != null and quick_block("truss") == PlaceError.OK
	for t1 in edge:
		if not _truss_fits(t1, truss, truss_ok):
			continue
		var p1 := QUICK_TRUSS_PENALTY + (HULL_RESERVE_PENALTY if _rect_has_safe(res, t1) else 0)
		_temp_add(t1.x, t1.y, "truss")
		# Esik: bu yol ancak puani eldeki secimi (cezasiyla) gecerse secilir.
		var b := _best_cell(def_id, _cells_around(t1), base, NO_FLOOR if pick.is_empty() else pick_score + p1)
		if not b.is_empty() and (pick.is_empty() or int(b["score"]) - p1 > pick_score):
			pick = { "at": b["at"], "truss": [t1] }
			pick_score = int(b["score"]) - p1
		_temp_pop()
	# Eldeki secim bolgesinin disindaysa (agir cezali) yetinilmez: liman alani
	# yakin cevreyi buyuk modullere kapatmis olabilir, iki omurga otesi aciktir.
	if not pick.is_empty() and pick_score > QUICK_BAD_SCORE:
		return pick
	for t1 in edge:
		if not _truss_fits(t1, truss, truss_ok):
			continue
		_temp_add(t1.x, t1.y, "truss")
		# Ikinci omurga, birincisi eklenmisken sorulur (adet siniri degisebilir).
		var truss2_ok := quick_block("truss") == PlaceError.OK
		for t2 in _cells_around(t1):
			if not _truss_fits(t2, truss, truss2_ok):
				continue
			var p2 := 2 * QUICK_TRUSS_PENALTY + (HULL_RESERVE_PENALTY if _rect_has_safe(res, t1) else 0) \
				+ (HULL_RESERVE_PENALTY if _rect_has_safe(res, t2) else 0)
			_temp_add(t2.x, t2.y, "truss")
			var b := _best_cell(def_id, _cells_around(t2), base, NO_FLOOR if pick.is_empty() else pick_score + p2)
			if not b.is_empty() and (pick.is_empty() or int(b["score"]) - p2 > pick_score):
				pick = { "at": b["at"], "truss": [t1, t2] }
				pick_score = int(b["score"]) - p2
			_temp_pop()
		_temp_pop()
	return pick


## Omurga bu hucreye konur mu? on: hucreden bagimsiz on kosulun (quick_block)
## cagiranin dongu basina bir kez sordugu yaniti. Referans yol (_scan_off) her
## hucrede can_place sorar; ikisi ayni sonucu vermeli (tests/test_quick.gd).
func _truss_fits(c: Vector2i, truss: ContentDb.ModuleDef, on: bool) -> bool:
	if _scan_off:
		return can_place(c.x, c.y, "truss")
	return on and _cell_error(c.x, c.y, truss) == PlaceError.OK


static func _rect_has_safe(r: Dictionary, c: Vector2i) -> bool:
	return not r.is_empty() and _rect_has(r, c.x, c.y)


## Ussun bitisigindeki bos hucreler (y, x sirasinda; deterministik).
func _frontier() -> Array[Vector2i]:
	var seen := {}                 # anahtar -> hucre
	for m in modules:
		var d := content.get_module(m.def_id)
		if d != null and d.multicell and m.foot_dir != "":
			for c in module_cells(m):
				_edge_cells(seen, c.x, c.y)
		else:
			_edge_cells(seen, m.x, m.y)
	# Anahtar sirasi (y, x) sirasidir: sayilari siralamak yeter.
	var keys: Array = seen.keys()
	keys.sort()
	var out: Array[Vector2i] = []
	for k: int in keys:
		out.append(seen[k])
	return out


## (x, y)'nin bos komsularini tabloya ekler (anahtar -> hucre).
func _edge_cells(seen: Dictionary, x: int, y: int) -> void:
	var k := y * KEY_ROW + x
	if not _grid.has(k - KEY_ROW) and not seen.has(k - KEY_ROW):
		seen[k - KEY_ROW] = Vector2i(x, y - 1)
	if not _grid.has(k + 1) and not seen.has(k + 1):
		seen[k + 1] = Vector2i(x + 1, y)
	if not _grid.has(k + KEY_ROW) and not seen.has(k + KEY_ROW):
		seen[k + KEY_ROW] = Vector2i(x, y + 1)
	if not _grid.has(k - 1) and not seen.has(k - 1):
		seen[k - 1] = Vector2i(x - 1, y)


func _cells_around(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var k := c.y * KEY_ROW + c.x
	# DIRS sirasi: kuzey, dogu, guney, bati.
	if not _grid.has(k - KEY_ROW):
		out.append(Vector2i(c.x, c.y - 1))
	if not _grid.has(k + 1):
		out.append(Vector2i(c.x + 1, c.y))
	if not _grid.has(k + KEY_ROW):
		out.append(Vector2i(c.x, c.y + 1))
	if not _grid.has(k - 1):
		out.append(Vector2i(c.x - 1, c.y))
	return out


## Adaylardan kurallara uyan en yuksek puanli hucre: { at, score } ya da {}.
## base: govdenin buyume payi (-1: basincli govde yok, olculmez).
##
## Puanin pahali kismi buyume payinin olcumudur (_cell_growth). Basincsiz
## modulde o terim puani yalniz DUSURUR: ucuz kisim (_cell_static) ust sinirdir.
## Adaylar ucuz puana gore sirayla olculur, ust siniri eldeki en iyinin altinda
## kalan hic olculmez. Sonuc hepsini olcmekle aynidir (_best_cell_full; esitlikte
## ilk gelen kazanir), tests/test_quick.gd ikisini karsilastirir.
##
## beat: cagiran yalniz puani bundan BUYUK sonucla ilgileniyor (omurgali
## aramada eldeki secimi gecmesi gereken esik). Ust siniri esigi gecemeyen aday
## olculmez; en iyi puan esigi gecmiyorsa donen deger {} ya da esik alti bir
## aday olabilir (cagiran ikisini de yok sayar).
const NO_FLOOR := -(1 << 60)

func _best_cell(def_id: String, cells: Array[Vector2i], base := -1, beat := NO_FLOOR) -> Dictionary:
	var d := content.get_module(def_id)
	# Basincli modulde buyume terimi puani ARTIRABILIR (budama gecersiz); iki
	# bolgeli uste terim hep 0 oldugundan o da budamali yoldan gecer.
	if _scan_off or d == null or base < 0 or (d.pressurized and not _zoned()):
		return _best_cell_full(def_id, cells, base)
	# Hucreden bagimsiz on kosul (quick_block) aday basina degil bir kez sorulur.
	if quick_block(def_id) != PlaceError.OK:
		return {}
	var ok: Array[Vector2i] = []
	var stat: Array[int] = []
	for c in cells:
		if _cell_error(c.x, c.y, d) == PlaceError.OK:
			ok.append(c)
			stat.append(_cell_static(c, d, base))
	var best := _pick_best(stat, func(i: int) -> int: return _cell_growth(ok[i], d, base), beat)
	var bi := int(best[0])
	return {} if bi < 0 else { "at": ok[bi], "score": int(best[1]) }


## Budamali secim. stat[i]: i. adayin ucuz puani (tam puaninin UST SINIRI);
## growth.call(i): pahali terim, hep <= 0. Tam puani (stat + growth) en yuksek
## adayin [sirasi, puani] doner ([-1, 0]: aday yok ya da hicbiri esigi gecemez);
## esitlikte en kucuk sira kazanir. Adaylar ust sinira gore buyukten kucuge
## gezilir; eldeki en iyiyi artik gecemeyecek olanlar icin growth cagrilmaz.
static func _pick_best(stat: Array[int], growth: Callable, beat: int) -> Array:
	var order: Array = range(stat.size())
	order.sort_custom(func(a: int, b: int) -> bool: return stat[a] > stat[b] if stat[a] != stat[b] else a < b)
	var best_i := -1
	var best_s := 0
	for i: int in order:
		if stat[i] <= beat:
			break           # bu ve siradakiler esigi gecemez
		if best_i >= 0:
			if stat[i] < best_s:
				break       # siradakilerin ust siniri daha da dusuk
			if stat[i] == best_s and i > best_i:
				continue    # en iyi ihtimalle esitler, o zaman da ilk gelen kazanir
		var s := stat[i] + int(growth.call(i))
		if best_i < 0 or s > best_s or (s == best_s and i < best_i):
			best_i = i
			best_s = s
	return [best_i, best_s]


## _best_cell'in budamasiz hali: her adayin tam puani olculur. Basincli modulde
## (buyume terimi artirabilir) ve govdesiz istasyonda dogrudan bu kullanilir.
func _best_cell_full(def_id: String, cells: Array[Vector2i], base := -1) -> Dictionary:
	var best := {}
	for c in cells:
		if not can_place(c.x, c.y, def_id):
			continue
		var s := _cell_score(c, def_id, base)
		if best.is_empty() or s > int(best["score"]):
			best = { "at": c, "score": s }
	return best


## Yer puani: ayni tur ve ayni kategori komsulari, laboratuvarin ARGE
## cekirdegine bitisikligi, limanin gemi alaninin bos kalmasi, bos yan isteyenin
## acik kalmasi; ussun merkezine yakinlik (derli toplu kalsin).
func _cell_score(c: Vector2i, def_id: String, base := -1) -> int:
	var d := content.get_module(def_id)
	return _cell_static(c, d, base) + _cell_growth(c, d, base)


## Puanin ucuz kismi: komsuluk, govde alani, bos yan, merkeze uzaklik, liman.
func _cell_static(c: Vector2i, d: ContentDb.ModuleDef, base: int) -> int:
	var def_id := d.id
	var s := 0
	# Hucrenin komsulari bir kez sorulur; baglananlar (linked_neighbors) cok
	# hucrelide alanin cevresi, degilse bu komsularin baglanabilenleridir.
	var near := neighbors_of(c.x, c.y)
	var touch: Array[int] = _cand_neighbors(c.x, c.y, d) if d.multicell else near
	for nid in touch:
		var nd := content.get_module(get_module(nid).def_id)
		if not content.can_link(d, nd):
			continue
		if nd.id == def_id:
			s += 100
		elif nd.category == d.category:
			s += 40
		if not d.rd_addon.is_empty() and nd.rd_core:
			s += 300
		if d.rd_core and not nd.rd_addon.is_empty():
			s += 150
	# Yer ayirma: basincli govdenin, ARGE cekirdeginin ve bos yan isteyenlerin
	# komsu hucreleri onlara kalsin (govde buyuyebilsin, laboratuvarlar
	# cekirdege bitisebilsin).
	for nid in near:
		var nd := content.get_module(get_module(nid).def_id)
		if nd.rd_core and d.rd_addon.is_empty():
			s -= 250
	# Iki bolge: basincli modul govde tarafina, basincsiz (bilim platformu
	# disinda) ote tarafa. Alanlari da (liman, kizak, buyuk modul) tasmasin.
	if base >= 0:
		var res := _reserve()
		if res.is_empty():
			pass
		elif d.pressurized:
			if _in_hull_reserve(c, d, _work()):
				s -= HULL_RESERVE_PENALTY
		elif d.rd_addon.is_empty() and _in_hull_reserve(c, d, res):
			s -= HULL_RESERVE_PENALTY
	var free := Fixed.DIRS.size() - near.size()
	if d.needs_free_side:
		s += free * 20
	if d.rd_core:
		s += free * 60
	var root := _root_cell()
	var dist := absi(c.x - root.x) + absi(c.y - root.y)
	if d.port_area > 0:
		# Liman ucta, gemi alani modullerden bos ve govdeden uzak.
		s -= 120 * _modules_in(port_rect(c.x, c.y, d))
		s += dist * 10 + free * 15
	elif d.has_zone() or (d.footprint > 0 and not d.multicell):
		# Kizak ve kazici (onunde alani olanlar) uca gider. Cok hucreli boylar da
		# boyunu `footprint` ile tutar ama kucukler gibi merkeze yakin durur:
		# uzaklik odulunu onlar da alinca her yeni modul oncekinin kokten en uzak
		# ucuna takiliyor, us capraz bir zincir halinde uzuyordu.
		s += dist * 5
	else:
		s -= dist * 3
		# Limanin gemi alanina ya da kizagin onune dusmesin (gemiler gecer).
		for a in _ports():
			if _rect_has(a, c.x, c.y):
				s -= 400
	return s


## Puanin pahali kismi: basincli govdenin buyume payi. Basincsiz modul (ve
## kizak bolgesi, buyuk modul alani, liman gemi alani) govdenin buyuyecegi
## hucreleri yemesin; gecici omurgalar modullerde oldugundan onlarin yedigi de
## sayilir. Basincsiz modulde sonuc <= 0'dir (_best_cell buna dayanir).
func _cell_growth(c: Vector2i, d: ContentDb.ModuleDef, base: int) -> int:
	if base < 0 or _zoned():
		return 0       # iki bolgeli uste govdeyi bolge korur, pay olculmez
	var s := 0
	if base >= 0 and d.pressurized:
		# Basincli modul govdeyi disari dogru buyutsun: payi artiran yer iyi.
		_temp_add(c.x, c.y, d.id)
		var grown := pressure_growth()
		_temp_pop()
		s += (grown - base) * GROWTH_GAIN_BONUS
		if grown < GROWTH_MIN and grown < base:
			s -= GROWTH_SQUEEZE_PENALTY
	if base >= 0 and not d.pressurized:
		var extra: Array = []
		if d.has_zone():
			extra.append(zone_rect(c.x, c.y, slipway_dir(c.x, c.y), d))
		if d.footprint > 0:
			extra.append(foot_rect(c.x, c.y, _foot_dir_for(c.x, c.y, d), d.footprint))
		if d.port_area > 0:
			extra.append(port_rect(c.x, c.y, d))
		var after := pressure_growth(c, extra)
		var lost := base - after
		if lost > 0:
			s -= lost * GROWTH_LOSS_PENALTY
			if after < GROWTH_MIN:
				s -= GROWTH_SQUEEZE_PENALTY
	return s


## Asteroit istasyonunun kapsul iskelesi: Safak'tan gelen bilesen ve yakit
## kapsulleri yalniz buraya baglanir (gemiler limana). Kurulurken kit ile
## hazir gelir; eski kayitta yoksa Capa'nin yanina eklenir. Asteroitte agiz
## yalniz ustte (alti kaya).
const CAPSULE_DOCK := "docking"


func capsule_dock_id() -> int:
	for m in modules:
		var d := content.get_module(m.def_id)
		if d.berths > 0 and d.port_area == 0 and not d.outpost_root and not d.is_root:
			return m.id
	return 0


func _ensure_capsule_dock() -> void:
	if _world == null or capsule_dock_id() != 0:
		return
	var root := get_module(_root_id())
	if root == null:
		return
	var zones := build_zones()
	var best := Vector2i.ZERO
	var found := false
	# Once kurulum duzeninin kosesi (Kontrol'un kuzeyi, limanin dogusu; guney
	# kaziciya kalsin), yoksa Capa'ya en yakin bos, bir module komsu hucre.
	var corners: Array = [Vector2i(1, -1), Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-1, 1)]
	for c: Vector2i in corners:
		if found:
			break
		var cx := root.x + c.x
		var cy := root.y + c.y
		if module_at(cx, cy) == null and foot_owner_at(cx, cy) == 0 and _cell_free_of_zones(cx, cy, zones) \
				and (module_at(cx - c.x, cy) != null or module_at(cx, cy - c.y) != null):
			best = Vector2i(cx, cy)
			found = true
	for r in range(1, 6):
		if found:
			break
		var rows: Array = [r, -r]
		rows.append_array(range(-r + 1, r))
		for dy: int in rows:
			for dx: int in range(-r, r + 1):
				if found or (absi(dx) != r and absi(dy) != r):
					continue
				var x := root.x + dx
				var y := root.y + dy
				if module_at(x, y) != null or foot_owner_at(x, y) != 0:
					continue
				if not _cell_free_of_zones(x, y, zones):
					continue
				var touch := false
				for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if module_at(x + dd.x, y + dd.y) != null:
						touch = true
				if touch:
					best = Vector2i(x, y)
					found = true
		if found:
			break
	if found:
		_spawn_built(CAPSULE_DOCK, best.x, best.y)


func _cell_free_of_zones(x: int, y: int, zones: Array) -> bool:
	for z in zones:
		if x >= int(z["x0"]) and x <= int(z["x1"]) and y >= int(z["y0"]) and y <= int(z["y1"]):
			return false
	return true


func _root_id() -> int:
	for m in modules:
		var d := content.get_module(m.def_id)
		if d.is_root or d.outpost_root:
			return m.id
	return 0


func _root_cell() -> Vector2i:
	for m in modules:
		var d := content.get_module(m.def_id)
		if d.is_root or d.outpost_root:
			return Vector2i(m.x, m.y)
	return Vector2i.ZERO


## Gecici yerlesim (yer aramasi icin): ekle / son ekleneni geri al.
func _temp_add(x: int, y: int, def_id: String) -> void:
	var m := StationModule.new()
	m.id = -1 - modules.size()
	m.def_id = def_id
	m.x = x
	m.y = y
	m.state = ModuleState.PLANNED
	if content.get_module(def_id).multicell:
		m.foot_dir = multicell_dir(x, y, def_id)
	modules.append(m)
	_occupy(m)
	_instance_count[def_id] = int(_instance_count.get(def_id, 0)) + 1
	if _scan != null:
		_scan_add(m)


func _temp_pop() -> void:
	var m: StationModule = modules.pop_back()
	_vacate(m)
	_instance_count[m.def_id] = int(_instance_count.get(m.def_id, 0)) - 1
	if _scan != null:
		_scan_drop(m)


# ------------------------------------------------------------ arama oturumu ---

## Yer aramasi (quick_spot, placeable_cells) yuzlerce hucre icin kural sorar.
## Her sorgu kizak bolgelerinin, buyuk modul alanlarinin ve liman alanlarinin
## listesini butun modulleri gezerek kurarsa sure modul sayisinin karesiyle
## buyur (2026-12-28: 202 modullu Safak'ta tek yerlestirme telefonda saniyeler).
## Oturumda bu listeler BIR KEZ kurulur, yanlarinda hucre tablolari ve id
## dizini durur. Oturum icinde durumu yalniz _temp_add/_temp_pop degistirir;
## onlar onbellegi de gunceller. Oturum disinda hicbir sorgu onbellege bakmaz,
## gercek yerlestirme ve sokum acik kalmis oturumu atar. Sonuclar onbelleksiz
## halle aynidir (tests/test_quick.gd karsilastirir).
class ScanCache extends RefCounted:
	var depth := 1
	var zones: Array = []          ## build_zones() ile ayni liste
	var foots: Array = []          ## footprints() ile ayni liste
	var ports: Array = []          ## port_areas() ile ayni liste
	var zone_cells := {}           ## hucre anahtari -> o hucreyi kapsayan bolge sayisi
	var foot_cells := {}
	var port_cells := {}
	var by_id := {}                ## modul id -> StationModule
	var press: Array = []          ## basincli moduller, modul sirasinda
	var reserve := {}              ## hull_reserve()
	var work := {}                 ## work_side(reserve)
	var reserve_ok := false
	var growth_calls := 0          ## bu oturumda kac buyume payi olcumu yapildi (test)
	var probes := {}               ## "tip|x:y" -> _multicell_probe sonucu
	var probe_calls := 0           ## saklanandan DONMEYEN _multicell_probe sayisi (test)


## Arama oturumunu acar (ic ice acilabilir). Her scan_begin'e bir scan_end.
func scan_begin() -> void:
	if _scan_off:
		return
	if _scan != null:
		_scan.depth += 1
		return
	var sc := ScanCache.new()
	_scan = sc
	for m: StationModule in modules:
		_scan_add(m)


func scan_end() -> void:
	if _scan == null:
		return
	_scan.depth -= 1
	if _scan.depth <= 0:
		_scan = null


## Modulu onbellege ekler: listelerde sona gelir (moduller de sona eklenir).
func _scan_add(m: StationModule) -> void:
	var sc := _scan
	var d := content.get_module(m.def_id)
	if not sc.by_id.has(m.id):
		sc.by_id[m.id] = m
	if d != null and d.pressurized:
		sc.press.append(m)
	# Cogu modulun bolgesi, alani ve liman alani yoktur: onlar icin sozluk
	# kurulmaz (oturum her aramada butun modullerle acilir).
	if m.zone_dir != "":
		var z := _zone_of(m)
		sc.zones.append(z)
		_scan_mark(sc.zone_cells, z, 1)
	if m.foot_dir != "":
		var f := _foot_of(m)
		if not f.is_empty():
			sc.foots.append(f)
			_scan_mark(sc.foot_cells, f, 1)
	if d != null and d.port_area > 0:
		var p := _port_of(m)
		sc.ports.append(p)
		_scan_mark(sc.port_cells, p, 1)
	sc.reserve_ok = false
	sc.probes.clear()


## Son eklenen modulu onbellekten cikarir (_temp_pop: hep sondaki).
func _scan_drop(m: StationModule) -> void:
	var sc := _scan
	if sc.by_id.get(m.id) == m:
		sc.by_id.erase(m.id)
	if not sc.press.is_empty() and sc.press[sc.press.size() - 1] == m:
		sc.press.pop_back()
	if not sc.zones.is_empty() and int(sc.zones[sc.zones.size() - 1]["module"]) == m.id:
		_scan_mark(sc.zone_cells, sc.zones.pop_back(), -1)
	if not sc.foots.is_empty() and int(sc.foots[sc.foots.size() - 1]["module"]) == m.id:
		_scan_mark(sc.foot_cells, sc.foots.pop_back(), -1)
	if not sc.ports.is_empty() and int(sc.ports[sc.ports.size() - 1]["module"]) == m.id:
		_scan_mark(sc.port_cells, sc.ports.pop_back(), -1)
	sc.reserve_ok = false
	sc.probes.clear()


func _scan_mark(cells: Dictionary, r: Dictionary, by: int) -> void:
	for cy in range(int(r["y0"]), int(r["y1"]) + 1):
		for cx in range(int(r["x0"]), int(r["x1"]) + 1):
			var k := _key(cx, cy)
			var n := int(cells.get(k, 0)) + by
			if n > 0:
				cells[k] = n
			else:
				cells.erase(k)


## Alan listeleri: oturumda onbellekten (DEGISTIRILMEZ), disinda taze kurulur.
func _zones() -> Array:
	return _scan.zones if _scan != null else build_zones()


func _foots() -> Array:
	return _scan.foots if _scan != null else footprints()


func _ports() -> Array:
	return _scan.ports if _scan != null else port_areas()


func _reserve() -> Dictionary:
	if _scan == null:
		return hull_reserve()
	if not _scan.reserve_ok:
		_scan.reserve = hull_reserve()
		_scan.work = work_side(_scan.reserve)
		_scan.reserve_ok = true
	return _scan.reserve


## Basincsiz modullerin tarafi (oturumda saklanir).
func _work() -> Dictionary:
	if _scan == null:
		return work_side(hull_reserve())
	_reserve()
	return _scan.work


## Us iki bolgeli mi (kok basincli)?
func _zoned() -> bool:
	return not _reserve().is_empty()


## Usse bitisik bos hucrelerden bu tipin konabilecekleri (tasarim ekrani
## bunlari boyar): modul, hucre ve yon sirasinda, her hucre ilk gorulusunde.
func placeable_cells(def_id: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	# On kosul saglanmiyorsa hicbir hucre olmaz (place_error hepsinde onu doner).
	if quick_block(def_id) != PlaceError.OK:
		return out
	var d := content.get_module(def_id)
	scan_begin()
	var seen := {}
	for m: StationModule in modules:
		for mc in module_cells(m):
			var ck := mc.y * KEY_ROW + mc.x
			for i in 4:
				var k: int = ck + KEY_STEP[i]
				if seen.has(k) or _grid.has(k):
					continue
				seen[k] = true
				var cx: int = mc.x + STEP_X[i]
				var cy: int = mc.y + STEP_Y[i]
				if _cell_error(cx, cy, d) == PlaceError.OK:
					out.append(Vector2i(cx, cy))
	scan_end()
	return out


## placeable_cells'in art arda sorulan hali (tasarim ekrani her yerlestirmeden
## sonra sorar). prev: onceki cagrinin dondurdugu sozluk ({} olabilir). Donen:
## { def, cells, sig, ok, grown }. Onceki yanit ayni tip icinse ve o gunden beri
## yalniz modul EKLENDIYSE (bir ya da birkac), yeni modullerin etki alaninin
## disindaki hucrelerin yaniti degismez: yalniz o alan yeniden denetlenir
## (grown = true). Sonuc placeable_cells ile ayni hucre kumesidir (sira farkli
## olabilir); tests/test_quick.gd karsilastirir.
func placeable_next(prev: Dictionary, def_id: String) -> Dictionary:
	var sig := _layout_sig()
	var ok := quick_block(def_id) == PlaceError.OK
	var cells: Array[Vector2i] = []
	var grown := false
	if ok:
		var old: Array = prev.get("sig", [])
		if String(prev.get("def", "")) == def_id and bool(prev.get("ok", false)) and _sig_extends(old, sig):
			cells = _placeable_grow(content.get_module(def_id), prev["cells"], (old.size() - 1) / SIG_N)
			grown = true
		else:
			cells = placeable_cells(def_id)
	return { "def": def_id, "cells": cells, "sig": sig, "ok": ok, "grown": grown }


## Yerlesimin ozeti: istasyon, sonra modul basina SIG_N deger. Bir ozet
## digerinin BASI ise aradaki fark yalniz sona eklenmis modullerdir.
const SIG_N := 7

func _layout_sig() -> Array:
	var out: Array = [station_id]
	for m: StationModule in modules:
		out.append(m.id)
		out.append(m.def_id)
		out.append(m.x)
		out.append(m.y)
		out.append(m.foot_dir)
		out.append(m.zone_dir)
		out.append(m.state)
	return out


static func _sig_extends(old: Array, now: Array) -> bool:
	if old.is_empty() or old.size() > now.size():
		return false
	for i in old.size():
		if old[i] != now[i]:
			return false
	return true


## Bir tipin (x, y)'ye konup konamayacagi, o hucreden en cok bu kadar uzaktaki
## hucrelere bakar: kendi alani / bolgesi / gemi alani, cevresindeki komsular
## ve komsunun bos yan sayisi (komsu cok hucreliyse capasi 3 hucre otede olabilir).
const PLACE_REACH_EXTRA := 6
const PLACE_GROW_MAX_AREA := 4000     ## etki alanlarinin toplami bundan buyukse hepsi bastan

func _place_reach(d: ContentDb.ModuleDef) -> int:
	return maxi(maxi(d.footprint, d.zone_length), maxi(d.zone_width / 2 + 1, d.port_area / 2 + 1)) + PLACE_REACH_EXTRA


## Modulun dokundugu her sey: hucreleri, kizak bolgesi, buyuk alani, gemi alani.
func _reach_rect(m: StationModule) -> Dictionary:
	var r := { "x0": m.x, "x1": m.x, "y0": m.y, "y1": m.y }
	for a: Dictionary in [_zone_of(m), _foot_of(m), _port_of(m)]:
		if not a.is_empty():
			r = { "x0": mini(int(r["x0"]), int(a["x0"])), "x1": maxi(int(r["x1"]), int(a["x1"])),
				"y0": mini(int(r["y0"]), int(a["y0"])), "y1": maxi(int(r["y1"]), int(a["y1"])) }
	return r


func _placeable_grow(d: ContentDb.ModuleDef, prev: Array[Vector2i], since: int) -> Array[Vector2i]:
	if since >= modules.size():
		return prev.duplicate()
	# Ilk basincli modul kurali her yerde degistirir (basincli tip o ana dek her
	# yere baglanir, sonra yalniz govdeye): bastan.
	var had_hull := false
	for i in since:
		if content.get_module(modules[i].def_id).pressurized:
			had_hull = true
			break
	# Her yeni modulun etki alani ayri tutulur ([x0, x1, y0, y1]): oyuncu baska
	# tipler kurup bu tipe donmusse moduller daginiktir, hepsini saran tek
	# dikdortgen neredeyse butun us olurdu. Bir hucrenin yaniti ancak etki
	# alaninda yeni modul varsa degisir; alanlarin birlesimi yeter. Ust uste
	# binen alanlar (omurga + modul) tek dikdortgende toplanir.
	var g := _place_reach(d)
	var regions: Array = []
	for i in range(since, modules.size()):
		var m: StationModule = modules[i]
		if not had_hull and content.get_module(m.def_id).pressurized:
			return placeable_cells(d.id)
		var r := _reach_rect(m)
		var reg: Array[int] = [int(r["x0"]) - g, int(r["x1"]) + g, int(r["y0"]) - g, int(r["y1"]) + g]
		for j in regions.size():
			var o: Array[int] = regions[j]
			var both: Array[int] = [mini(o[0], reg[0]), maxi(o[1], reg[1]), mini(o[2], reg[2]), maxi(o[3], reg[3])]
			if _region_area(both) <= _region_area(o) + _region_area(reg):
				regions.remove_at(j)
				reg = both
				break
		regions.append(reg)
	var total := 0
	for reg: Array[int] in regions:
		total += _region_area(reg)
	if total > PLACE_GROW_MAX_AREA:
		return placeable_cells(d.id)
	var out: Array[Vector2i] = []
	for c in prev:
		var inside := false
		for reg: Array[int] in regions:
			if c.x >= reg[0] and c.x <= reg[1] and c.y >= reg[2] and c.y <= reg[3]:
				inside = true
				break
		if not inside:
			out.append(c)
	scan_begin()
	var seen := {}
	for reg: Array[int] in regions:
		for cy in range(reg[2], reg[3] + 1):
			for cx in range(reg[0], reg[1] + 1):
				var k := cy * KEY_ROW + cx
				if _grid.has(k):
					continue
				# Usse bitisik bos hucre (placeable_cells'in taradiklari).
				if not (_grid.has(k + 1) or _grid.has(k - 1) or _grid.has(k + KEY_ROW) or _grid.has(k - KEY_ROW)):
					continue
				if seen.has(k):
					continue         # baska bir alanda zaten denetlendi
				seen[k] = true
				if _cell_error(cx, cy, d) == PlaceError.OK:
					out.append(Vector2i(cx, cy))
	scan_end()
	return out


static func _region_area(r: Array[int]) -> int:
	return (r[1] - r[0] + 1) * (r[3] - r[2] + 1)


## Yerlestirme reddinin sebebi. Arayuz bunu oyuncuya okunur bir mesaja cevirir;
## cekirdek metin uretmez.
enum PlaceError {
	OK,
	UNKNOWN,           ## tanimsiz tip ya da kok tipi
	MAX_INSTANCES,     ## tip sinirina ulasildi
	REQUIRES,          ## on kosul modulu yok
	OCCUPIED,          ## hucre dolu
	DETACHED,          ## usse bitisik degil
	INCOMPATIBLE,      ## hicbir komsusuna baglanamaz (docs/08 §2)
	PRESSURE_DETACHED, ## basincli modul basincli govdeye bitismiyor
	BLOCKS_FREE_SIDE,  ## komsunun son bos yanini kapatir (dok, itici, tahliye)
	NO_FREE_SIDE,      ## kendisi bos yan isteyen modul, hucrenin bos yani yok
	IN_BUILD_ZONE,     ## hucre bir kizagin insaat bolgesinde (docs/08 §7)
	IN_FOOTPRINT,      ## hucre buyuk bir modulun (kaziyici) alaninda
	FOOT_BLOCKED,      ## buyuk modulun alanina modul, bolge ya da baska alan dusuyor
	SLIPWAY_EDGE,      ## kizak tam bir komsuyla, ussun ucuna konur
	ZONE_BLOCKED,      ## kizagin bolgesine bir modul dusuyor
	ZONE_OVERLAP,      ## kizagin bolgesi baska bir kizagin bolgesiyle cakisiyor
	SITE,              ## bu modul bu istasyonda kurulamaz (docs/10 §2.1 sites)
	LOCKED,            ## kilidi henuz acilmadi (docs/13: lisans ya da kilometre tasi)
	PORT_OVERLAP,      ## limanin gemi alani baska bir limaninkiyle cakisiyor (docs/11 G9)
	SCIENCE_DETACHED,  ## basincsiz bilim modulu (platform) basincli govdeye bitismiyor
	OVER_DETACHES,     ## dolgu parcanin ustune kurulursa bir komsu usten kopar
	OVER_SPLITS_PRESSURE, ## koridorun ustune kurulursa basincli govde bolunur
	OVER_SCIENCE,      ## koridorun ustune kurulursa bir bilim platformu govdeden kopar
}

## Sokum reddinin sebebi.
enum RemoveError {
	OK,
	UNKNOWN,           ## modul yok
	ROOT,              ## kok modul sokulemez
	SPLITS_STATION,    ## us ikiye bolunur
	SPLITS_PRESSURE,   ## basincli govde ikiye bolunur
	SHIP_ON_SLIPWAY,   ## kizakta gemi var
	DETACHES_SCIENCE,  ## bir bilim platformu basincli govdeden kopar
}


## Bu tip bu hucreye konabilir mi?
func can_place(x: int, y: int, def_id: String) -> bool:
	return place_error(x, y, def_id) == PlaceError.OK


## Yerlesim kurallari (docs/05 bitisiklik + docs/08 siniflar):
## hucre bos ve en az bir komsuya BAGLANABILIR (izinsiz komsu yan yana durabilir
## ama baglanmaz); basincli modul basincli govdeye baglanir; bos yan isteyen
## modullerin bos yani korunur.
func place_error(x: int, y: int, def_id: String) -> int:
	# Hucreden bagimsiz on kosullar (tip, yer, adet, kilit): quick_block.
	var pre := quick_block(def_id)
	if pre != PlaceError.OK:
		return pre
	return _cell_error(x, y, content.get_module(def_id))


## place_error'un hucreye bagli kismi: on kosullar (quick_block) saglanmis
## sayilir. Yalniz modullerin yerine ve alanlarina bakar; placeable_next'in
## "uzaktaki hucrenin yaniti degismez" dayanagi budur.
func _cell_error(x: int, y: int, d: ContentDb.ModuleDef) -> int:
	var def_id := d.id
	var k := _key(x, y)
	if _grid.has(k):
		return PlaceError.OCCUPIED
	if _scan != null:
		# Hucre bos: tabloda olmasi bir bolgenin / baska modulun alaninin icinde demek.
		if _scan.zone_cells.has(k):
			return PlaceError.IN_BUILD_ZONE
		if _scan.foot_cells.has(k):
			return PlaceError.IN_FOOTPRINT
	else:
		if zone_owner_at(x, y) != 0:
			return PlaceError.IN_BUILD_ZONE
		if foot_owner_at(x, y) != 0:
			return PlaceError.IN_FOOTPRINT
	if d.multicell:
		var probe := _multicell_probe(x, y, d)
		return PlaceError.OK if String(probe[0]) != "" else int(probe[1])
	var near := neighbors_of(x, y)
	if near.is_empty():
		return PlaceError.DETACHED
	# Komsular bir kez gezilir: baglanabilen var mi (tek hucrelide
	# linked_neighbors bu komsularin baglanabilenleridir), basincli var mi,
	# son bos yani kapanan var mi.
	var linked := false
	var hull := false
	var blocks := false
	for nid in near:
		var nd := content.get_module(get_module(nid).def_id)
		if not linked and content.can_link(d, nd):
			linked = true
		if nd.pressurized:
			hull = true
		if nd.needs_free_side and not blocks and free_ports(nid).size() <= 1:
			blocks = true
	if not linked:
		return PlaceError.INCOMPATIBLE
	# Basincli govdenin ilk modulu (asteroitte kok basincsizdir) her yere baglanir.
	if d.pressurized and not hull and _has_pressurized():
		return PlaceError.PRESSURE_DETACHED
	# Basincsiz bilim modulu ARGE'ye basincli govde uzerinden baglanir
	# (_linked_to_core): govdeye bitismezse hic calismaz.
	if not d.pressurized and not d.rd_addon.is_empty() and not hull:
		return PlaceError.SCIENCE_DETACHED
	if d.needs_free_side and near.size() >= Fixed.DIRS.size():
		return PlaceError.NO_FREE_SIDE
	if blocks:
		return PlaceError.BLOCKS_FREE_SIDE
	if d.port_area > 0:
		var pr := port_rect(x, y, d)
		for a in _ports():
			if _rects_overlap(pr, a):
				return PlaceError.PORT_OVERLAP
	if d.has_zone():
		if near.size() != 1:
			return PlaceError.SLIPWAY_EDGE
		var r := zone_rect(x, y, slipway_dir(x, y), d)
		if _any_module_in(r):
			return PlaceError.ZONE_BLOCKED
		for z in _zones():
			if _rects_overlap(r, z):
				return PlaceError.ZONE_OVERLAP
		for f in _foots():
			if _rects_overlap(r, f):
				return PlaceError.ZONE_OVERLAP
	if d.footprint > 0:
		if near.size() != 1:
			return PlaceError.SLIPWAY_EDGE
		var fr := foot_rect(x, y, slipway_dir(x, y), d.footprint)
		if _any_module_in(fr):
			return PlaceError.FOOT_BLOCKED
		for z in _zones():
			if _rects_overlap(fr, z):
				return PlaceError.FOOT_BLOCKED
		for f in _foots():
			if _rects_overlap(fr, f):
				return PlaceError.FOOT_BLOCKED
	return PlaceError.OK


## Dikdortgende kurulu hucresi (m.x, m.y) olan modul var mi?
func _any_module_in(r: Dictionary) -> bool:
	return _modules_in(r, true) > 0


## Kurulu hucresi dikdortgende olan modul sayisi (first: ilkinde 1 doner).
func _modules_in(r: Dictionary, first := false) -> int:
	var x0 := int(r["x0"])
	var x1 := int(r["x1"])
	var y0 := int(r["y0"])
	var y1 := int(r["y1"])
	var n := 0
	for m in modules:
		if m.x >= x0 and m.x <= x1 and m.y >= y0 and m.y <= y1:
			n += 1
			if first:
				break
	return n


## Buyuk modulun alani: { x0, y0, x1, y1 } (uclar dahil). Modul hucresi alanin
## yakin kenarinda; alan dir yonunde n hucre uzar, eni modul hucresinin bir
## solundan n-2 sagina (dir'e gore sag: kuzeyde dogu).
func foot_rect(x: int, y: int, dir: String, n: int) -> Dictionary:
	var fx := Fixed.dir_delta_x(dir)
	var fy := Fixed.dir_delta_y(dir)
	var rx := -fy
	var ry := fx
	var ax := x - rx
	var ay := y - ry
	var bx := x + fx * (n - 1) + rx * (n - 2)
	var by := y + fy * (n - 1) + ry * (n - 2)
	return { "x0": mini(ax, bx), "x1": maxi(ax, bx), "y0": mini(ay, by), "y1": maxi(ay, by) }


## Buyuk modullerin (tasari dahil) alanlari; "module": modulun id'si.
func footprints() -> Array:
	var out: Array = []
	for m: StationModule in modules:
		var r := _foot_of(m)
		if not r.is_empty():
			out.append(r)
	return out


## Modulun buyuk alani ({}: yok). footprints() ve arama onbellegi bunu kullanir.
func _foot_of(m: StationModule) -> Dictionary:
	if m.foot_dir == "":
		return {}
	var d := content.get_module(m.def_id)
	if d == null or d.footprint <= 0:
		return {}
	var r := foot_rect(m.x, m.y, m.foot_dir, d.footprint)
	r["module"] = m.id
	return r


## Hucre hangi buyuk modulun alaninda (kendi hucresi haric)? 0 = hicbirinin.
func foot_owner_at(x: int, y: int) -> int:
	if _scan != null and not _scan.foot_cells.has(_key(x, y)):
		return 0
	for f in _foots():
		if _rect_has(f, x, y):
			var m := get_module(int(f["module"]))
			if m != null and m.x == x and m.y == y:
				continue
			return int(f["module"])
	return 0


## Eski kayitlardaki tek hucrelik buyuk moduller (alan yonu yok) kaldirilir.
func _drop_small_footprints() -> void:
	var gone: Array = []
	for m in modules:
		var d := content.get_module(m.def_id)
		if d != null and d.footprint > 0 and m.foot_dir == "":
			gone.append(m)
	for m: StationModule in gone:
		modules.erase(m)
		_vacate(m)
		_instance_count[m.def_id] = maxi(int(_instance_count.get(m.def_id, 1)) - 1, 0)


## Tek komsulu hucreye konan kizagin bolge yonu: komsunun tersi ("" = tek komsu yok).
func slipway_dir(x: int, y: int) -> String:
	# Tek dolu komsunun tersi (DIRS: kuzey, dogu, guney, bati).
	var k := y * KEY_ROW + x
	var n := 0
	var out := ""
	if _grid.has(k - KEY_ROW):
		n += 1
		out = "s"
	if _grid.has(k + 1):
		n += 1
		out = "w"
	if _grid.has(k + KEY_ROW):
		n += 1
		out = "n"
	if _grid.has(k - 1):
		n += 1
		out = "e"
	return out if n == 1 else ""


## Kizagin (x, y) ve yon dir icin insaat bolgesi: { x0, y0, x1, y1 } (uclar dahil).
## Bolge kizagin hemen onunden baslar, boyu dir yonunde, eni ona dik ve ortalidir.
func zone_rect(x: int, y: int, dir: String, d: ContentDb.ModuleDef) -> Dictionary:
	var dx := Fixed.dir_delta_x(dir)
	var dy := Fixed.dir_delta_y(dir)
	var half := d.zone_width / 2
	var ax := x + dx
	var ay := y + dy
	var bx := x + dx * d.zone_length
	var by := y + dy * d.zone_length
	# Dik eksende genislik: yon yataysa y'de, dikeyse x'te.
	if dx != 0:
		return { "x0": mini(ax, bx), "x1": maxi(ax, bx), "y0": y - half, "y1": y + half }
	return { "x0": x - half, "x1": x + half, "y0": mini(ay, by), "y1": maxi(ay, by) }


## Var olan (tasari dahil) butun kizaklarin bolgeleri, modul id sirasinda.
## Her biri zone_rect sozlugu + "module": kizagin id'si.
func build_zones() -> Array:
	var out: Array = []
	for m: StationModule in modules:
		var r := _zone_of(m)
		if not r.is_empty():
			out.append(r)
	return out


## Modulun kizak bolgesi ({}: yok). build_zones() ve arama onbellegi bunu kullanir.
func _zone_of(m: StationModule) -> Dictionary:
	if m.zone_dir == "":
		return {}
	var r := zone_rect(m.x, m.y, m.zone_dir, content.get_module(m.def_id))
	r["module"] = m.id
	return r


## Limanin gemi alani: modulun ortasinda port_area x port_area (istasyon
## duzleminin altinda; us modullerini engellemez, yalniz limanlar cakismaz).
func port_rect(x: int, y: int, d: ContentDb.ModuleDef) -> Dictionary:
	var half := d.port_area / 2
	return { "x0": x - half, "x1": x + half, "y0": y - half, "y1": y + half }


## Butun limanlarin (tasari dahil) gemi alanlari; "module": limanin id'si.
func port_areas() -> Array:
	var out: Array = []
	for m: StationModule in modules:
		var r := _port_of(m)
		if not r.is_empty():
			out.append(r)
	return out


## Modulun liman alani ({}: yok). port_areas() ve arama onbellegi bunu kullanir.
func _port_of(m: StationModule) -> Dictionary:
	var d := content.get_module(m.def_id)
	if d.port_area <= 0:
		return {}
	var r := port_rect(m.x, m.y, d)
	r["module"] = m.id
	r["port"] = true
	return r


## Limanda yanasik gemi (yoksa null).
func ship_at_port(module_id: int) -> Ship:
	for sh in world().ships:
		if sh.at == station_id and sh.berth == module_id and sh.state == ShipState.BERTHED:
			return sh
	return null


## Hucre hangi kizagin insaat bolgesinde? (0 = hicbirinin)
func zone_owner_at(x: int, y: int) -> int:
	if _scan != null and not _scan.zone_cells.has(_key(x, y)):
		return 0
	for z in _zones():
		if _rect_has(z, x, y):
			return int(z["module"])
	return 0


static func _rect_has(r: Dictionary, x: int, y: int) -> bool:
	return x >= int(r["x0"]) and x <= int(r["x1"]) and y >= int(r["y0"]) and y <= int(r["y1"])


static func _rects_overlap(a: Dictionary, b: Dictionary) -> bool:
	return int(a["x0"]) <= int(b["x1"]) and int(b["x0"]) <= int(a["x1"]) 		and int(a["y0"]) <= int(b["y1"]) and int(b["y0"]) <= int(a["y1"])


## Hucreye bu tip konursa baglanamayacagi ilk komsu (0 = yok). Arayuz,
## neden konamadigini anlatirken ornek olarak kullanir.
func incompatible_neighbor(x: int, y: int, def_id: String) -> int:
	var d := content.get_module(def_id)
	for nid in _cand_neighbors(x, y, d):
		if not content.can_link(d, content.get_module(get_module(nid).def_id)):
			return nid
	return 0


## Hucreye bu tip konursa BAGLANACAGI komsular. Yan yana gelen ama izinsiz
## cift baglanmaz: aralarinda ne tunel ne kafes olur, ortak hat da oradan gecmez.
func linked_neighbors(x: int, y: int, def_id: String) -> Array[int]:
	var d := content.get_module(def_id)
	var out: Array[int] = []
	for nid in _cand_neighbors(x, y, d):
		if content.can_link(d, content.get_module(get_module(nid).def_id)):
			out.append(nid)
	return out


## Bu tip (x, y)'ye konsaydi dokunacagi moduller: cok hucreliyse alaninin
## cevresi, degilse hucrenin komsulari.
func _cand_neighbors(x: int, y: int, d: ContentDb.ModuleDef) -> Array[int]:
	if d == null or not d.multicell:
		return neighbors_of(x, y)
	var dir := multicell_dir(x, y, d.id)
	if dir == "":
		var dirs := _multicell_dirs(x, y)
		dir = dirs[0]
	return _rect_neighbors(foot_rect(x, y, dir, d.footprint))


# --------------------------------------------------------- cok hucreli moduller ---

## Modulun izgaradaki hucreleri: cok hucreliyse alaninin tamami (alan, kurulu
## hucreden foot_dir yonunde uzar), degilse kendi hucresi.
func module_cells(m: StationModule) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var d := content.get_module(m.def_id)
	if d != null and d.multicell and m.foot_dir != "":
		var r := foot_rect(m.x, m.y, m.foot_dir, d.footprint)
		for cy in range(int(r["y0"]), int(r["y1"]) + 1):
			for cx in range(int(r["x0"]), int(r["x1"]) + 1):
				out.append(Vector2i(cx, cy))
	else:
		out.append(Vector2i(m.x, m.y))
	return out


## Cok hucreli modulun alani { x0, y0, x1, y1 } ya da tek hucre.
func module_rect(m: StationModule) -> Dictionary:
	var d := content.get_module(m.def_id)
	if d != null and d.multicell and m.foot_dir != "":
		return foot_rect(m.x, m.y, m.foot_dir, d.footprint)
	return { "x0": m.x, "x1": m.x, "y0": m.y, "y1": m.y }


## Modulun hucrelerini izgaraya yazar. Baska modulun hucresine dokunmaz
## (eski kayitta cakisma olursa o hucre eski sahibinde kalir).
func _occupy(m: StationModule) -> void:
	for c in module_cells(m):
		var k := _key(c.x, c.y)
		if not _grid.has(k) or c == Vector2i(m.x, m.y):
			_grid[k] = m.id


func _vacate(m: StationModule) -> void:
	for c in module_cells(m):
		var k := _key(c.x, c.y)
		if int(_grid.get(k, 0)) == m.id:
			_grid.erase(k)


## Izgara modullerden yeniden kurulur (kayit yukleme; eski kayitta yalniz
## kurulu hucreler vardi).
func _rebuild_grid() -> void:
	_grid.clear()
	for m in modules:
		_grid[_key(m.x, m.y)] = m.id
	for m in modules:
		_occupy(m)


## Modulun komsulari (id, tekrarsiz, deterministik): tum hucrelerinin
## alan disindaki komsulari.
func module_neighbors(m: StationModule) -> Array[int]:
	var d := content.get_module(m.def_id)
	if d == null or not d.multicell or m.foot_dir == "":
		return neighbors_of(m.x, m.y)
	return _rect_neighbors(foot_rect(m.x, m.y, m.foot_dir, d.footprint))


## Dikdortgene disaridan bitisen moduller (kenar hucreleri sirasiyla, DIRS).
func _rect_neighbors(r: Dictionary) -> Array[int]:
	var out: Array[int] = []
	var x0 := int(r["x0"])
	var x1 := int(r["x1"])
	var y0 := int(r["y0"])
	var y1 := int(r["y1"])
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			# Yalniz kenar hucrelerinin disari bakan yanlari (DIRS sirasinda).
			var k := cy * KEY_ROW + cx
			if cy == y0:
				_add_id(out, _grid.get(k - KEY_ROW, 0))
			if cx == x1:
				_add_id(out, _grid.get(k + 1, 0))
			if cy == y1:
				_add_id(out, _grid.get(k + KEY_ROW, 0))
			if cx == x0:
				_add_id(out, _grid.get(k - 1, 0))
	return out


static func _add_id(out: Array[int], id: int) -> void:
	if id != 0 and not out.has(id):
		out.append(id)


## Iki modulun bitistigi hucre cifti: [a'nin hucresi, b'nin hucresi] (ilki,
## kenar sirasinda) ya da bos. Tunel ve kafes bu hizaya cizilir.
func touching_cells(a: StationModule, b: StationModule) -> Array[Vector2i]:
	var rb := module_rect(b)
	for c in module_cells(a):
		for dir in Fixed.DIRS:
			var n := Vector2i(c.x + Fixed.dir_delta_x(dir), c.y + Fixed.dir_delta_y(dir))
			if _rect_has(rb, n.x, n.y) and int(_grid.get(_key(n.x, n.y), 0)) == b.id:
				return [c, n]
	return []


## Cok hucreli modulun (x, y)'den uzayabilecegi yonler, tercih sirasiyla:
## once komsularin tersi (us arkada kalsin), sonra kalanlar.
func _multicell_dirs(x: int, y: int) -> Array[String]:
	var out: Array[String] = []
	var k := y * KEY_ROW + x
	# Dolu komsularin tersi, DIRS sirasinda (kuzey, dogu, guney, bati).
	if _grid.has(k - KEY_ROW):
		out.append("s")
	if _grid.has(k + 1):
		out.append("w")
	if _grid.has(k + KEY_ROW):
		out.append("n")
	if _grid.has(k - 1):
		out.append("e")
	for dir in Fixed.DIRS:
		if not out.has(dir):
			out.append(dir)
	return out


## (x, y)'ye konan cok hucreli modulun alan yonu: kurallara uyan ilk yon ("" = yok).
func multicell_dir(x: int, y: int, def_id: String) -> String:
	var d := content.get_module(def_id)
	if d == null or not d.multicell:
		return ""
	return String(_multicell_probe(x, y, d)[0])


## Cok hucreli modul (x, y)'ye hangi yonde konur: [kurallara uyan ilk yon
## ("" = yok), ilk denenen yonun hatasi]. Arama oturumunda hucre basina bir kez
## hesaplanir: kural sorgusu, alan yonu ve puanlama ayni soruyu bes kez
## soruyordu. Gecici ekleme / geri alma saklananlari siler.
func _multicell_probe(x: int, y: int, d: ContentDb.ModuleDef) -> Array:
	var pk := ""
	if _scan != null:
		pk = "%s|%d:%d" % [d.id, x, y]
		if _scan.probes.has(pk):
			return _scan.probes[pk]
	var out: Array = ["", PlaceError.FOOT_BLOCKED]
	if _scan != null:
		_scan.probe_calls += 1
	var dirs := _multicell_dirs(x, y)
	for i in dirs.size():
		var e := _multicell_error(x, y, d, dirs[i])
		if e == PlaceError.OK:
			out = [dirs[i], PlaceError.OK]
			break
		if i == 0:
			out[1] = e
	if _scan != null:
		_scan.probes[pk] = out
	return out


## Buyuk modulun alan yonu: cok hucreliyse kurallara uyan yon, kazici gibi
## alanlilarda tek komsunun tersi.
func _foot_dir_for(x: int, y: int, d: ContentDb.ModuleDef) -> String:
	if d.multicell:
		var dir := multicell_dir(x, y, d.id)
		return dir if dir != "" else _multicell_dirs(x, y)[0]
	return slipway_dir(x, y)


## Cok hucreli modul bu yonde konabilir mi: alan bos (modul, kizak bolgesi,
## kazi sahasi yok), alanin cevresinde baglanabilecegi bir modul var, basincliysa
## basincli govdeye degiyor, bos yan isteyen komsunun son yanini kapatmiyor.
func _multicell_error(x: int, y: int, d: ContentDb.ModuleDef, dir: String) -> int:
	var r := foot_rect(x, y, dir, d.footprint)
	var sc := _scan
	var x0 := int(r["x0"])
	var x1 := int(r["x1"])
	var y0 := int(r["y0"])
	var y1 := int(r["y1"])
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			if sc != null:
				# Dolu, bir bolgede ya da bir alanda: uc tablo, tek anahtar. (Alan
				# sahibinin kendi hucresi zaten doludur.)
				var k := cy * KEY_ROW + cx
				if _grid.has(k) or sc.zone_cells.has(k) or sc.foot_cells.has(k):
					return PlaceError.FOOT_BLOCKED
			elif _grid.has(_key(cx, cy)) or zone_owner_at(cx, cy) != 0 or foot_owner_at(cx, cy) != 0:
				return PlaceError.FOOT_BLOCKED
	var near := _rect_neighbors(r)
	if near.is_empty():
		return PlaceError.DETACHED
	var linked := false
	var touches := false
	for nid in near:
		var nd := content.get_module(get_module(nid).def_id)
		if content.can_link(d, nd):
			linked = true
		if nd.pressurized:
			touches = true
	if not linked:
		return PlaceError.INCOMPATIBLE
	if d.pressurized and _has_pressurized() and not touches:
		return PlaceError.PRESSURE_DETACHED
	for nid in near:
		var n := get_module(nid)
		if not content.get_module(n.def_id).needs_free_side:
			continue
		var left := 0
		for p in free_ports(nid):
			var px := n.x + Fixed.dir_delta_x(p)
			var py := n.y + Fixed.dir_delta_y(p)
			if px < x0 or px > x1 or py < y0 or py > y1:
				left += 1
		if left == 0:
			return PlaceError.BLOCKS_FREE_SIDE
	for z in _zones():
		if _rects_overlap(r, z):
			return PlaceError.FOOT_BLOCKED
	for a in _ports():
		if _rects_overlap(r, a):
			return PlaceError.FOOT_BLOCKED
	return PlaceError.OK


## Eski bicimle uyumluluk: komsunun verilen yonundeki hucreye konabilir mi?
func can_attach(parent_id: int, dir: String, def_id: String) -> bool:
	var parent := get_module(parent_id)
	if parent == null or not Fixed.DIRS.has(dir):
		return false
	return can_place(parent.x + Fixed.dir_delta_x(dir), parent.y + Fixed.dir_delta_y(dir), def_id)


## Bir hucrenin dolu komsulari (modul id'leri, DIRS sirasinda).
func neighbors_of(x: int, y: int) -> Array[int]:
	var out: Array[int] = []
	var k := y * KEY_ROW + x
	# DIRS sirasi: kuzey, dogu, guney, bati. Modul id'si hic 0 olmaz.
	var id: int = _grid.get(k - KEY_ROW, 0)
	if id != 0:
		out.append(id)
	id = _grid.get(k + 1, 0)
	if id != 0:
		out.append(id)
	id = _grid.get(k + KEY_ROW, 0)
	if id != 0:
		out.append(id)
	id = _grid.get(k - 1, 0)
	if id != 0:
		out.append(id)
	return out


func _has_pressurized() -> bool:
	if _scan != null:
		return not _scan.press.is_empty()
	for m in modules:
		if content.get_module(m.def_id).pressurized:
			return true
	return false


## Bu tipte bir modul istasyonda var mi? TASARI olanlar da sayilir: oyuncu
## tezgahi ve romorkoru ayni tasarim turunda cizebilmeli, once birini kurup
## sonra otekini eklemeye zorlanmamali.
func has_module_type(def_id: String) -> bool:
	for m in modules:
		if m.def_id == def_id:
			return true
	return false


## Bir modulun bos komsu yonleri.
func free_ports(module_id: int) -> Array[String]:
	var out: Array[String] = []
	var m := get_module(module_id)
	if m == null:
		return out
	var k := m.y * KEY_ROW + m.x
	if not _grid.has(k - KEY_ROW):
		out.append("n")
	if not _grid.has(k + 1):
		out.append("e")
	if not _grid.has(k + KEY_ROW):
		out.append("s")
	if not _grid.has(k - 1):
		out.append("w")
	return out


## Kok modul sokulemez. Istasyon hicbir zaman parcalanamaz (kopan parca
## yorungede suzulurdu), basincli govde de bolunemez. Sokum bunlardan birini
## bozacaksa (ya da bir bilim platformunu govdeden ayiracaksa) modul yine
## sokulur ama yerinde DOLGU PARCA kalir: basinclinin yerinde koridor,
## digerlerinin yerinde omurga (remove_filler). Boylece sokum hicbir bitisiklik
## kuralini bozmaz. Dolgu parcanin kendisi yerine bir sey birakmaz: boluyorsa
## sokulemez (once ona bagli olan sokulur).
func can_remove(module_id: int) -> bool:
	return remove_error(module_id) == RemoveError.OK


func remove_error(module_id: int) -> int:
	return int(_remove_plan(get_module(module_id))[0])


## Sokulurse yerinde kalacak dolgu parcanin tipi ("" = bir sey kalmaz ya da
## modul sokulemez). Cok hucreli modulde yalniz gereken hucrelere kalir.
func remove_filler(module_id: int) -> String:
	var fd: ContentDb.ModuleDef = _remove_plan(get_module(module_id))[1]
	return "" if fd == null else fd.id


## [RemoveError, yerinde kalacak dolgu parcanin tanimi ya da null].
func _remove_plan(m: StationModule) -> Array:
	if m == null:
		return [RemoveError.UNKNOWN, null]
	var d := content.get_module(m.def_id)
	if d.is_root or d.outpost_root:
		return [RemoveError.ROOT, null]
	if d.has_zone() and slipway_ship(m.id) != null:
		return [RemoveError.SHIP_ON_SLIPWAY, null]
	var why := _removal_breaks(m, d)
	if why == RemoveError.OK:
		return [RemoveError.OK, null]
	var fd := content.filler_for(d)
	if d.filler or fd == null:
		return [why, null]
	return [RemoveError.OK, fd]


## Modul sokulup hucresi BOS kalsaydi bozulacak kural (OK = hicbiri).
func _removal_breaks(m: StationModule, d: ContentDb.ModuleDef) -> int:
	if not _stays_connected_without(m, false):
		return RemoveError.SPLITS_STATION
	if d.pressurized:
		if not _stays_connected_without(m, true):
			return RemoveError.SPLITS_PRESSURE
		for nid in module_neighbors(m):
			var n := get_module(nid)
			if _needs_hull(n) and not _has_hull_neighbor(n, m):
				return RemoveError.DETACHES_SCIENCE
	return RemoveError.OK


## Basincsiz bilim modulu (platform): ARGE'ye basincli govde uzerinden baglanir
## (_linked_to_core), govdeye bitisik durmak zorundadir (SCIENCE_DETACHED).
func _needs_hull(m: StationModule) -> bool:
	var d := content.get_module(m.def_id)
	return not d.pressurized and not d.rd_addon.is_empty()


## `without` disinda basincli bir komsusu var mi?
func _has_hull_neighbor(m: StationModule, without: StationModule) -> bool:
	for nid in module_neighbors(m):
		var n := get_module(nid)
		if n != null and n != without and content.get_module(n.def_id).pressurized:
			return true
	return false


## Kokten baslayip `gone` disindaki modullere BAGLANTILAR uzerinden ulasilabiliyor
## mu? Yan yana ama izinsiz komsular baglanti sayilmaz. gone null olabilir: us
## oldugu haliyle tek parca mi?
## pressurized_only: yalnizca basincli moduller uzerinden yururluk; kalan her
## basincli modul kokun basincli govdesine bagli kalmali.
## Modul kimlikten sozlukle bulunur: get_module listeyi bastan tarar, 300
## modullu uste tek yoklama 300 bin adim ediyordu.
func _stays_connected_without(gone: StationModule, pressurized_only: bool) -> bool:
	var by_id := {}
	var root: StationModule = null
	var first_hull: StationModule = null
	var expected := 0
	for m in modules:
		if m == gone:
			continue
		by_id[m.id] = m
		var d := content.get_module(m.def_id)
		if root == null and (d.is_root or d.outpost_root):
			root = m
		if d.pressurized and first_hull == null:
			first_hull = m
		if not pressurized_only or d.pressurized:
			expected += 1
	if root == null:
		return false
	# Asteroitte kok basincsizdir: basincli govde ilk basincli modulden yurur.
	if pressurized_only and not content.get_module(root.def_id).pressurized:
		root = first_hull
		if root == null:
			return true
	var seen := { root.id: true }
	var queue: Array = [root]
	while not queue.is_empty():
		var c: StationModule = queue.pop_back()
		var cd := content.get_module(c.def_id)
		for nid in module_neighbors(c):
			if seen.has(nid):
				continue
			var n: StationModule = by_id.get(nid)
			if n == null:
				continue
			var nd := content.get_module(n.def_id)
			if not content.can_link(cd, nd):
				continue
			if pressurized_only and not nd.pressurized:
				continue
			seen[nid] = true
			queue.append(n)
	return seen.size() == expected


## Baglanti parcalari: [modul id -> parca numarasi, parca sayisi].
## pressurized_only: yalniz basincli moduller ve aralarindaki baglantilar.
func _link_parts(pressurized_only: bool) -> Array:
	var by_id := {}
	for m in modules:
		by_id[m.id] = m
	var part := {}
	var count := 0
	for m in modules:
		if part.has(m.id) or (pressurized_only and not content.get_module(m.def_id).pressurized):
			continue
		part[m.id] = count
		var todo: Array = [m]
		while not todo.is_empty():
			var c: StationModule = todo.pop_back()
			var cd := content.get_module(c.def_id)
			for nid in module_neighbors(c):
				if part.has(nid):
					continue
				var n: StationModule = by_id.get(nid)
				if n == null:
					continue
				var nd := content.get_module(n.def_id)
				if (pressurized_only and not nd.pressurized) or not content.can_link(cd, nd):
					continue
				part[nid] = count
				todo.append(n)
		count += 1
	return [part, count]


## Boy basamagi (docs/15): bu buyuk modulden KUCUK, ayni ailedeki kurulu
## moduller (sokulmeye uygunlar; bagi koparanlar haric).
func smaller_of(module_id: int) -> Array:
	var big := get_module(module_id)
	if big == null:
		return []
	var bd := content.get_module(big.def_id)
	var out: Array = []
	for m in modules:
		var d := content.get_module(m.def_id)
		if m != big and m.is_built() and d.base_id() == bd.base_id() and d.tier < bd.tier:
			out.append(m)
	return out


## "Kurulunca kucukleri sok": modul kuruluysa hemen soker, degilse bitince.
func _do_replace_small(module_id: int, on: bool) -> bool:
	var m := get_module(module_id)
	if m == null or content.get_module(m.def_id).tier < 2:
		return false
	m.replaces = on
	if on and m.is_built():
		_run_replacements()
	return true


## Kurulmus ve "kucukleri sok" isaretli buyuk modullerin kucuklerini soker.
## Bir sokum baskasinin bagini acabilir: ilerleme kalmayana kadar tekrar.
func _run_replacements() -> void:
	for big in modules.duplicate():
		if not big.replaces or not big.is_built():
			continue
		# Ussu tutan kucugun yerinde dolgu parca kalir; tuttugu sey de sokulunce
		# o parca kendiliginden gider (_drop_spare_fillers), sira farketmez.
		for m: StationModule in smaller_of(big.id):
			_do_remove(m.id)
		big.replaces = false


func _do_remove(module_id: int) -> bool:
	_scan = null    # gercek degisiklik: arama onbellegi (acik kalmissa) gecersiz
	var m := get_module(module_id)
	var plan := _remove_plan(m)
	if int(plan[0]) != RemoveError.OK:
		return false
	var fd: ContentDb.ModuleDef = plan[1]
	var cells := module_cells(m)
	var back := _take_out(m)
	var kept: Array[Vector2i] = []
	if fd != null:
		kept = _leave_fillers(m, fd, cells, back)
	_give_back(back)
	var freed: Array[Vector2i] = []
	for c in cells:
		if not kept.has(c):
			freed.append(c)
	_drop_spare_fillers(freed)
	return true


## Modulu listeden ve izgaradan cikarir; yanit iade edilecek yapi taslaridir.
## Yapi taslari TAM iade edilir. Skor = sure oldugu icin bedel zaten zamandir;
## malzemeden ayrica kesmek "kur, sok, yeniden kur" denemelerini cezalandirir
## ve speedrun oyununda tam istenmeyen sey odur.
func _take_out(m: StationModule) -> Dictionary:
	modules.erase(m)
	_vacate(m)
	_instance_count[m.def_id] = int(_instance_count.get(m.def_id, 1)) - 1
	_free_ships_at(m.id)
	if m.is_paid():
		return content.get_module(m.def_id).cost.duplicate()
	return m.staged.duplicate()


## Not: depo kapasitesi yetmiyorsa tasan kisim kaybolur (_recalc_station kirpar).
func _give_back(back: Dictionary) -> void:
	for rid in back.keys():
		if int(back[rid]) > 0:
			store[rid] = int(store.get(rid, 0)) + int(back[rid])


## Sokulen modulun yerine dolgu parca koyar: tek hucrelide o hucreye, cok
## hucrelide alaninin yalniz GEREKEN hucrelerine (_needed_cells); yanit parca
## kalan hucrelerdir. Parca modulun durumunu devralir: tasarinin yerinde tasari
## kalir; kurulu modulun yerinde hemen kurulu, insaati surenin yerinde insaatta
## gelir. Bedeli once modulun iadesinden dusulur, iade yetmezse fark depodan
## alinir (yapi tasi yoktan var olmaz); depo da yetmiyorsa ya da modul henuz
## odenmemisse parca eldeki payiyla malzeme bekler.
func _leave_fillers(m: StationModule, fd: ContentDb.ModuleDef, cells: Array[Vector2i], back: Dictionary) -> Array[Vector2i]:
	var keep := cells
	if cells.size() > 1:
		keep = _needed_cells(fd, cells)
	for c in keep:
		var f := _new_module(c.x, c.y, fd, "")
		f.left = true
		if m.state != ModuleState.PLANNED:
			var paid := {}
			var covered := m.is_paid()
			for rid in fd.cost.keys():
				var n := mini(int(fd.cost[rid]), int(back.get(rid, 0)))
				if n > 0:
					paid[rid] = n
					back[rid] = int(back[rid]) - n
				if int(store.get(rid, 0)) < int(fd.cost[rid]) - n:
					covered = false
			if covered:
				for rid in fd.cost.keys():
					var short := int(fd.cost[rid]) - int(paid.get(rid, 0))
					if short > 0:
						store[rid] = int(store[rid]) - short
				f.state = ModuleState.BUILDING if not m.is_built() and fd.build_work > 0 else ModuleState.IDLE
				if f.is_built():
					_mark_built(fd.id)
			else:
				f.state = ModuleState.AWAITING
				f.staged = paid
		modules.append(f)
		_occupy(f)
		_instance_count[fd.id] = int(_instance_count.get(fd.id, 0)) + 1
	return keep


## Cok hucreli modul sokuldu (listede yok): alaninin hangi hucrelerinde dolgu
## parca kalmali? Butun hucreler dolu sayilir, sonra cikarilinca yapiyi bozmayan
## hucreler tek tek cikarilir: us tek parca, (koridorda) basincli govde tek
## parca kalmali, govdeye yalniz bu alandan bitisen her bilim platformunun
## yaninda bir koridor durmali. Cikarma sirasi: baglanilacak hucrelere toplam
## uzakligi en buyuk olan once; boylece kalanlar komsulari en kisa yoldan baglar.
## Yoklama ussu yeniden gezmez: alan disindaki moduller parca numarasiyla
## (_link_parts) temsil edilir, sonuc her adimda butun ussu yoklamakla aynidir
## (tests/test_filler.gd karsilastirir).
func _needed_cells(fd: ContentDb.ModuleDef, cells: Array[Vector2i]) -> Array[Vector2i]:
	var n := cells.size()
	var index := {}
	for i in n:
		index[_key(cells[i].x, cells[i].y)] = i
	var by_id := {}
	for m in modules:
		by_id[m.id] = m
	var st: Array = _link_parts(false)
	var hull: Array = _link_parts(true) if fd.pressurized else [{}, 0]
	var adj: Array = []                 # hucre -> bitisik alan hucreleri
	var parts: Array = []               # hucre -> baglandigi dis parcalar
	var hull_parts: Array = []          # hucre -> baglandigi basincli dis parcalar
	var wards := {}                     # govdeye muhtac platform id -> [bitisik hucreler]
	var ends: Array[int] = []           # disariya baglanan hucreler
	for i in n:
		var k := _key(cells[i].x, cells[i].y)
		var a: Array[int] = []
		var p: Array[int] = []
		var hp: Array[int] = []
		var is_end := false
		for step in KEY_STEP:
			var k2 := k + step
			if index.has(k2):
				a.append(int(index[k2]))
				continue
			var o: StationModule = by_id.get(int(_grid.get(k2, 0)))
			if o == null:
				continue
			var od := content.get_module(o.def_id)
			if content.can_link(fd, od):
				is_end = true
				p.append(int(st[0][o.id]))
				if fd.pressurized and od.pressurized:
					hp.append(int(hull[0][o.id]))
			if fd.pressurized and _needs_hull(o) and not _has_hull_neighbor(o, null):
				is_end = true
				if not wards.has(o.id):
					wards[o.id] = []
				(wards[o.id] as Array).append(i)
		adj.append(a)
		parts.append(p)
		hull_parts.append(hp)
		if is_end:
			ends.append(i)
	var order: Array = []
	for i in n:
		var far := 0
		for e in ends:
			far += absi(cells[i].x - cells[e].x) + absi(cells[i].y - cells[e].y)
		order.append([far, i])
	order.sort_custom(func(a: Array, b: Array) -> bool:
		return int(a[0]) > int(b[0]) or (int(a[0]) == int(b[0]) and int(a[1]) < int(b[1])))
	var mask: Array[bool] = []
	mask.resize(n)
	mask.fill(true)
	var again := true
	while again:
		again = false
		for o: Array in order:
			var i := int(o[1])
			if not mask[i]:
				continue
			mask[i] = false
			if _one_part(mask, adj, parts, int(st[1])) and (not fd.pressurized
					or (_one_part(mask, adj, hull_parts, int(hull[1])) and _wards_held(mask, wards))):
				again = true
			else:
				mask[i] = true
	var out: Array[Vector2i] = []
	for i in n:
		if mask[i]:
			out.append(cells[i])
	return out


## Maskedeki hucreler ve `count` dis parca tek bir bagli kume mi? (parts:
## hucre -> baglandigi dis parcalar.)
static func _one_part(mask: Array[bool], adj: Array, parts: Array, count: int) -> bool:
	var n := mask.size()
	var up := PackedInt32Array()
	up.resize(n + count)
	for i in n + count:
		up[i] = i
	for i in n:
		if not mask[i]:
			continue
		for j: int in adj[i]:
			if mask[j]:
				_join(up, i, j)
		for p: int in parts[i]:
			_join(up, i, n + p)
	var root := -1
	for i in n + count:
		if i < n and not mask[i]:
			continue
		var r := _top(up, i)
		if root < 0:
			root = r
		elif r != root:
			return false
	return true


static func _top(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		up[i] = up[up[i]]
		i = up[i]
	return i


static func _join(up: PackedInt32Array, a: int, b: int) -> void:
	var ra := _top(up, a)
	var rb := _top(up, b)
	if ra != rb:
		up[ra] = rb


static func _wards_held(mask: Array[bool], wards: Dictionary) -> bool:
	for id in wards.keys():
		var held := false
		for i: int in wards[id]:
			if mask[i]:
				held = true
				break
		if not held:
			return false
	return true


## Sokum hucre bosaltti: o hucrelerin komsusu, daha once SOKUMDEN KALMIS dolgu
## parcalar (left) artik bir sey tutmuyorsa (cikarilinca hicbir kural
## bozulmuyorsa) kendiliginden sokulur, bedelleri iade edilir; bosalttiklari
## hucrelerin komsulari da ayni gozle yoklanir. Zinciri icten disa soken
## oyuncunun ardinda bos omurgalar birikmez. Yalniz bosalan hucrenin cevresine
## bakilir: baska yerde gereksizlesmis bir parca ilgisiz bir sokumle kaybolmaz.
## Oyuncunun kendi koydugu omurga (left degil) hic kendiliginden sokulmez.
func _drop_spare_fillers(freed: Array[Vector2i]) -> void:
	var todo := freed.duplicate()
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for nid in neighbors_of(c.x, c.y):
			var f := get_module(nid)
			if f == null or not f.left:
				continue
			if _removal_breaks(f, content.get_module(f.def_id)) != RemoveError.OK:
				continue
			todo.append(Vector2i(f.x, f.y))
			_give_back(_take_out(f))


## Eski secenek (fazla H2 atimi). Atilacak ciktilar artik hep atilir; kayit
## ve replay'ler bozulmasin diye eylem kabul edilir, etkisi yoktur.
func _do_set_vent(on: bool) -> bool:
	vent_excess = on
	return true


## Secenek surec (Metan Unitesi'nin kendi oksijeni). Suren cevrim eski
## tarifle biter; secenek bir sonraki cevrimde gecerli olur.
func _do_set_option(module_id: int, on: bool) -> bool:
	var m := get_module(module_id)
	if m == null:
		return false
	var d := content.get_module(m.def_id)
	if d == null or not d.has_process() or d.process.option == null:
		return false
	m.opt = on
	return true


## Modulun gecerli sureci: secenek aciksa secenek, yedekle calisiyorsa yedek.
func proc_of(m: StationModule, with_alt: bool = true) -> ContentDb.ProcessDef:
	var d := content.get_module(m.def_id)
	if d == null or d.process == null:
		return null
	var p := d.process
	if m.opt and p.option != null:
		p = p.option
	if with_alt and m.alt and p.fallback != null:
		p = p.fallback
	return p


## Disaridan oksijen isteyen modulun (Metan Unitesi) kaynak durumu:
## 0 yeterli (ya da oksijen istemiyor), 1 yetersiz, 2 hic kaynak yok.
## Uretim ve tuketim nominaldir (gunluk): acik ve kurulu surecler + ekip.
func o2_source_state(m: StationModule) -> int:
	var p := proc_of(m, false)
	if p == null or not p.inputs.has("o2"):
		return 0
	var day := Fixed.TICKS_PER_HOUR * 24
	var made := 0
	var used := crew * content.scenario.crew_o2_per_hour * 24
	for o in modules:
		if not o.is_built() or not o.enabled:
			continue
		var q := proc_of(o, false)
		if q == null:
			continue
		var cyc := maxi(q.cycle_ticks, 1)
		made += int(_outputs_of(q, o.def_id).get("o2", 0)) * day / cyc
		used += int(q.inputs.get("o2", 0)) * day / cyc
	if not m.is_built() or not m.enabled:
		used += int(p.inputs["o2"]) * day / maxi(p.cycle_ticks, 1)
	if made <= 0:
		return 2
	return 1 if made < used else 0


## Surec bu kaynagi uretiyor mu (yedek ve secenek tarifleri, rafineri dahil)?
static func proc_makes(p: ContentDb.ProcessDef, rid: String) -> bool:
	if p == null:
		return false
	if p.outputs.has(rid) or (p.refines != "" and p.refined().has(rid)):
		return true
	return proc_makes(p.fallback, rid) or proc_makes(p.option, rid)


## Uretici modulun kaynagi olmayan girdileri, tarif sirasinda. Bir girdinin
## kaynagi: bu istasyonda stok, yolda gelen siparis ya da gemi, ya da burada
## onu ureten (acik) bir modul. m verilmezse def_id tipinin kurulacagi varsayilir.
func missing_inputs(def_id: String, m: StationModule = null) -> Array[String]:
	var out: Array[String] = []
	var d := content.get_module(def_id)
	if d == null or not d.has_process():
		return out
	var p := d.process if m == null else proc_of(m, false)
	for k in p.inputs.keys():
		var rid := String(k)
		if amount_of(rid) > 0 or incoming_of(rid) > 0 or world().incoming(station_id, rid) > 0:
			continue
		var made := false
		for o in modules:
			if o != m and o.enabled and proc_makes(content.get_module(o.def_id).process, rid):
				made = true
				break
		if not made:
			out.append(rid)
	return out


## Bu istasyona acik bir tedarikciden siparis edilebilir mi?
func can_buy(rid: String) -> bool:
	if _world != null:
		return false
	for sid in content.suppliers.keys():
		if is_supplier_open(String(sid)) and content.get_supplier(String(sid)).sells(rid):
			return true
	return false


## Kilitliyken hic gorunmeyen modul (hide_locked): on kosul modulu kurulmadan.
func module_hidden(def_id: String) -> bool:
	var d := content.get_module(def_id)
	return d != null and d.hide_locked and d.requires_anywhere != "" \
		and not has_built_anywhere(d.requires_anywhere)


func _do_toggle(module_id: int, enabled: bool) -> bool:
	var m := get_module(module_id)
	if m == null:
		return false
	m.enabled = enabled
	# Kapatmak iskeleyi ANINDA birakir: lojistik surec adimindan once islediginden
	# aksi halde kapali modul limani bir tick daha kilitli tutardi.
	if not enabled:
		m.pace = 0
		_free_ships_at(module_id)
	return true


## Sokulen ya da kapatilan iskeledeki/limandaki gemi ayrilir (yeniden yanasir).
func _free_ships_at(module_id: int) -> void:
	for sh in world().ships:
		if sh.at == station_id and sh.berth == module_id:
			_ship_undock(sh)


# ------------------------------------------------------ yeniden duzenleme ---

## Ussu yeniden duzenler (Akin, 2026-12-29; docs/08 §9). Kok yerinde kalir,
## oteki butun moduller izgaradan kaldirilir ve `steps` sirasiyla yeniden
## konur: her adim [modul id'si, x, y]; id 0 yeni bir omurgadir (TASARI gelir,
## olagan yoldan kurulur). Plani Rearrange (core/rearrange.gd) cikarir; burasi
## yalniz UYGULAR ve denetler: her adim, o ana kadar konmus modullere gore
## olagan yerlesim kuralina uymali (_cell_error); dolgu parca disindaki her
## modul yerini bulmali; ARGE'ye bagli calisan hicbir bilim modulu baglantisini
## yitirmemeli. Biri tutmazsa hicbir sey degismez.
##
## Tasima bedelsiz ve anliktir: modul kimligini ve durumunu (kurulu, insaatta,
## bekleyen) korur. Gemiler ve kapsuller limana kimlikle baglidir, liman
## nereye giderse oraya gider. Yeni yerlesimde yeri olmayan omurgalar ve
## koridorlar sokulur, bedelleri iade edilir.
##
## drop_small ("Kucuk modulleri sok", Akin 2026-12-29): planda yeri olmayan
## KUCUK moduller (droppable_small: ayni turun daha buyugu kurulu) de sokulur,
## bedelleri iade edilir; limanindaki gemi serbest kalir. Bu isaret yokken
## dolgu parca disindaki her modulun yeri olmalidir.
func _do_rearrange(steps: Array, drop_small := false) -> bool:
	var truss := content.filler_of(false)
	if _root_id() == 0 or steps.is_empty():
		return false
	var ok0 := true
	var before := modules.duplicate()
	var small := {}                # id -> true: yeri yoksa sokulebilir
	if drop_small:
		for m in droppable_small():
			small[m.id] = true
	var was := {}                  # id -> [x, y, zone_dir, foot_dir, left]
	for m in modules:
		was[m.id] = [m.x, m.y, m.zone_dir, m.foot_dir, m.left]
	var next0 := _next_id
	var counts0 := _instance_count.duplicate()
	var linked0 := _science_linked()
	var lifted := _lift_all()
	if not _stays_connected_without(null, false):
		ok0 = false
	var placed := {}
	var ok := ok0
	# Adimlar tek arama oturumunda (alan listeleri her adimda bastan kurulmasin).
	scan_begin()
	for s in steps:
		if not ok or not (s is Array) or (s as Array).size() != 3:
			ok = false
			break
		var x := int(s[1])
		var y := int(s[2])
		var m: StationModule = null
		if int(s[0]) == 0:
			if truss == null or quick_block(truss.id) != PlaceError.OK:
				ok = false
				break
			m = _new_module(x, y, truss, "")
		else:
			m = lifted.get(int(s[0]))
			if m == null or placed.has(m.id):
				ok = false
				break
		if _cell_error(x, y, content.get_module(m.def_id)) != PlaceError.OK:
			ok = false
			break
		_set_down(m, x, y)
		placed[m.id] = true
	scan_end()
	if ok:
		for id: int in lifted.keys():
			if not placed.has(id) and not small.has(id) \
					and not content.get_module((lifted[id] as StationModule).def_id).filler:
				ok = false
	# Kural geregi zaten tek parca; yine de sonuc bir butun olarak denetlenir.
	if ok and not (_stays_connected_without(null, false) and _stays_connected_without(null, true)):
		ok = false
	if ok:
		var linked := _science_linked()
		for id: int in linked0.keys():
			# Sokulen kucuk bilim modulu baglantisini "yitirmis" sayilmaz.
			if not linked.has(id) and (placed.has(id) or not lifted.has(id)):
				ok = false
	if not ok:
		for m in before:
			var w: Array = was[m.id]
			m.x = int(w[0])
			m.y = int(w[1])
			m.zone_dir = String(w[2])
			m.foot_dir = String(w[3])
			m.left = bool(w[4])
		modules.assign(before)
		_next_id = next0
		_instance_count = counts0
		_rebuild_grid()
		return false
	# Liste sirasi korunur (uretim onceligi, kapsul doku secimi listeye bakar):
	# eski moduller eski sirasinda, yeni omurgalar sonda.
	var fresh: Array[StationModule] = []
	for m in modules:
		if not was.has(m.id):
			fresh.append(m)
	var kept: Array[StationModule] = []
	var gone: Array[StationModule] = []
	for m: StationModule in before:
		if placed.has(m.id) or not lifted.has(m.id):
			kept.append(m)
		else:
			# Yeri kalmayan dolgu parca ya da kucuk modul: sokulur, bedeli iade
			# edilir (sayimdan _lift_all'da dusmustu).
			gone.append(m)
			_give_back(content.get_module(m.def_id).cost.duplicate() if m.is_paid() else m.staged.duplicate())
	kept.append_array(fresh)
	modules.assign(kept)
	_rebuild_grid()
	for m in gone:
		_free_ships_at(m.id)
	return true


## Yeniden duzenlemede "kucuk modulleri sok"un sokecekleri: ayni turun daha
## BUYUK boyu bu uste kurulu olan kurulu moduller; yani her turun en buyuk
## kurulu boyu kalir. Denetcideki "Kucukleri sok" dugmesinin kurali
## (smaller_of), butun turlere birden. Yerinde kalanlar (kok) ve kizaginda gemi
## olan (SHIP_ON_SLIPWAY) sokulmez.
func droppable_small() -> Array[StationModule]:
	var top := {}                  # tur -> kurulu en buyuk boy
	for m in modules:
		if m.is_built():
			var d := content.get_module(m.def_id)
			top[d.base_id()] = maxi(int(top.get(d.base_id(), 0)), d.tier)
	var out: Array[StationModule] = []
	for m in modules:
		var d := content.get_module(m.def_id)
		if not m.is_built() or d.filler or _stays_put(m) or d.tier >= int(top.get(d.base_id(), 0)):
			continue
		if d.has_zone() and slipway_ship(m.id) != null:
			continue
		out.append(m)
	return out


## Yeniden duzenlemede YERINDE kalan modul: kok ve oyuncunun kuramadigi
## (ussle birlikte gelen) moduller. Otomatik yerlestirme bunlara yer aramaz.
func _stays_put(m: StationModule) -> bool:
	var d := content.get_module(m.def_id)
	return d.is_root or d.outpost_root or d.arm_only


## Yerinde kalanlar disindaki butun modulleri listeden, izgaradan ve tip
## sayimindan kaldirir (durumlari ve kimlikleri durur): id -> modul. Yeniden
## duzenlemenin ilk adimi; her biri _set_down ile geri konur.
func _lift_all() -> Dictionary:
	var out := {}
	var keep: Array[StationModule] = []
	for m in modules:
		if _stays_put(m):
			keep.append(m)
		else:
			out[m.id] = m
			_instance_count[m.def_id] = int(_instance_count.get(m.def_id, 1)) - 1
	modules.assign(keep)
	_rebuild_grid()
	return out


## Kaldirilmis (ya da yeni) modulu (x, y)'ye koyar; yonleri oradaki komsulara
## gore yeniden belirlenir. Kurali cagiran denetler (_cell_error).
func _set_down(m: StationModule, x: int, y: int) -> void:
	var d := content.get_module(m.def_id)
	m.x = x
	m.y = y
	m.zone_dir = slipway_dir(x, y) if d.has_zone() else ""
	m.foot_dir = _foot_dir_for(x, y, d) if d.footprint > 0 else ""
	m.left = false
	modules.append(m)
	_occupy(m)
	_instance_count[m.def_id] = int(_instance_count.get(m.def_id, 0)) + 1
	if _scan != null:
		_scan_add(m)


## ARGE cekirdegine bagli calisan bilim eklentileri (id -> true).
func _science_linked() -> Dictionary:
	var out := {}
	var body := _core_body()
	for m in modules:
		if not content.get_module(m.def_id).rd_addon.is_empty() and _rd_working(m) and _linked_to_core(m, body):
			out[m.id] = true
	return out


## Tasarimi onaylar: butun PLANNED moduller malzeme kuyruguna girer.
func _do_commit() -> bool:
	var changed := false
	for m in modules:
		if m.state == ModuleState.PLANNED:
			m.state = ModuleState.AWAITING
			changed = true
	return changed


func _do_order(supplier_id: String, raw_items: Variant) -> bool:
	var s := content.get_supplier(supplier_id)
	# Asteroit istasyonuna Dunya'dan siparis gelmez: malzeme ancak gemiyle gelir.
	if s == null or _world != null or not (raw_items is Dictionary) or not is_supplier_open(supplier_id):
		return false
	# Kalemler deterministik sirada saklanir: sozluk sirasina guvenilmez.
	var items := {}
	var keys: Array = (raw_items as Dictionary).keys()
	keys.sort()
	for k in keys:
		var amount := int((raw_items as Dictionary)[k])
		if amount > 0:
			items[String(k)] = amount
	if items.is_empty():
		return false
	var cost := order_cost(supplier_id, items)
	if cost < 0 or cost > spendable():
		return false
	# Roketin tasima kapasitesi (kalkis agirligi): asan siparis hic verilemez.
	if s.max_payload > 0 and content.order_launch(items) > supplier_payload(supplier_id):
		return false

	credits -= cost
	# Defterde mal ve tasima ayri kalemdir: oyuncu agir malin asil bedelinin
	# roket oldugunu Kasa'dan gorur (docs/05, 2026-12-31 karar 6).
	var cat := order_category(items)
	var freight := mini(cost, Fixed.div_ceil(s.cargo_fee * supplier_price_permille(supplier_id), 1000))
	_book(cat, -(cost - freight))
	_book(freight_category(cat), -freight)
	_book_haul(freight_category(cat), content.order_launch(items))
	var o := Order.new()
	o.id = _next_order_id
	_next_order_id += 1
	o.supplier_id = supplier_id
	o.items = items
	o.cost = cost
	o.price_permille = supplier_price_permille(supplier_id)
	o.arrive_tick = tick + s.transit_ticks
	o.state = OrderState.TRANSIT
	orders.append(o)
	return true


## Tek seferlik yatirimla bir tedarik hattini acar (docs/09). Pencere acik
## olmali, hat zaten acik olmamali, bedel karsilanabilmeli.
func _do_invest(supplier_id: String) -> bool:
	var s := content.get_supplier(supplier_id)
	if s == null or _world != null or is_supplier_open(supplier_id):
		return false
	var cost := s.invest_cost_at(tick)
	if cost < 0 or cost > spendable():
		return false
	credits -= cost
	_book("invest", -cost)
	unlocked[supplier_id] = true
	return true


## Dunya lisansi satin alir (docs/13). Yalnizca dunyada, bir kez.
func _do_buy_license(license_id: String) -> bool:
	var lic := content.get_license(license_id)
	if lic == null or _world != null or licenses.has(license_id) or lic.credits > spendable():
		return false
	credits -= lic.credits
	_book("license", -lic.credits)
	licenses[license_id] = true
	return true


func has_license(license_id: String) -> bool:
	return world().licenses.has(license_id)


# ------------------------------------------------------------------- bilim ---
# docs/14. Arastirma durumu dunyada tutulur; alt istasyonlar world() uzerinden
# okur. Puanlar saat basinda dagitilir: her yerin kuyrugunda siradaki
# ARASTIRILABILIR dugumun suren asamasina.

func research_level(node_id: String) -> int:
	return int(world().research.get(node_id, 0))


## Dugum bitti mi (K ve A icin son seviye; T hic bitmez)?
func research_done(node_id: String) -> bool:
	var n := content.get_science(node_id)
	if n == null:
		return true
	return not n.repeatable() and research_level(node_id) >= n.levels


func research_prereqs_met(node_id: String) -> bool:
	var n := content.get_science(node_id)
	if n == null:
		return false
	if n.requires_anomaly != "" and not anomaly_solved(n.requires_anomaly):
		return false
	for r in n.requires:
		if research_level(String(r["node"])) < int(r["level"]):
			return false
	return true


func research_points(node_id: String) -> int:
	return int(world().research_progress.get(node_id, 0))


## Suren seviyenin bedeli (puan).
func research_cost(node_id: String) -> int:
	var n := content.get_science(node_id)
	return 0 if n == null else content.level_cost(n, research_level(node_id) + 1)


## Dugum SIMDI puan alabilir mi? Bos dize = evet; degilse engelin kodu:
## done, anomaly, prereq, no_lab, addon.
func research_blocker(node_id: String) -> String:
	if research_done(node_id):
		return "done"
	var n := content.get_science(node_id)
	if n.requires_anomaly != "" and not anomaly_solved(n.requires_anomaly):
		return "anomaly"
	if not research_prereqs_met(node_id):
		return "prereq"
	return _lab_blocker(node_id)


## Puan verecek bir yer var mi? Enstitu de calisan ARGE cekirdegi de yoksa
## no_lab; dugumun istedigi laboratuvar bir cekirdege bagli degilse addon.
func _lab_blocker(node_id: String) -> String:
	if not has_research_source():
		return "no_lab"
	var n := content.get_science(node_id)
	if n != null and n.addon != "" and not rd_addon_ready(n.addon):
		return "addon"
	return ""


## Arastirma puani uretebilecek bir yer: Dunya enstitusu ya da calisan cekirdek.
func has_research_source() -> bool:
	return world().institute_level > 0 or has_rd_core()


## Dugum kuyruga alinabilir mi? Bos dize = evet; degilse research_blocker
## kodlari. On kosulu eksik dugum ancak eksik on kosullarin hepsi kuyruktaysa
## alinir (once X, sonra Y plani); laboratuvari olmayan alinmaz.
func queue_blocker(node_id: String) -> String:
	var n := content.get_science(node_id)
	if n == null:
		return "unknown"
	if research_done(node_id):
		return "done"
	if n.requires_anomaly != "" and not anomaly_solved(n.requires_anomaly):
		return "anomaly"
	for r in n.requires:
		var rid := String(r["node"])
		if research_level(rid) < int(r["level"]) and not is_queued(rid):
			return "prereq"
	return _lab_blocker(node_id)


## On kosullardan henuz bitmemis olanlar (sirayla).
func missing_prereqs(node_id: String) -> Array[String]:
	var out: Array[String] = []
	var n := content.get_science(node_id)
	if n == null:
		return out
	for r in n.requires:
		if research_level(String(r["node"])) < int(r["level"]):
			out.append(String(r["node"]))
	return out


func anomaly_solved(anomaly_id: String) -> bool:
	return world().anomalies_solved.has(anomaly_id)


func anomaly_hours(anomaly_id: String) -> int:
	return int(world().anomaly_progress.get(anomaly_id, 0))


## Gemi hedefinde bir anomaliyi cozuyor mu? Cozdugu anomali (yoksa null):
## adayda cozulmemis anomali olmali ve gemide onun aleti bulunmali.
func ship_anomaly(sh: Ship) -> ContentDb.AnomalyDef:
	if not is_research_ship(sh) or sh.at >= 0 or sh.state == ShipState.TRANSIT:
		return null
	var a := content.anomaly_at(sh.target)
	if a == null or anomaly_solved(a.id) or not ship_def(sh).instruments.has(a.instrument):
		return null
	return a


## Gorunen adaylardaki anomaliler (haritada bilinenler).
func known_anomalies() -> Array:
	var out: Array = []
	var seen := visible_targets()
	for aid in content.anomaly_order:
		var a := content.get_anomaly(aid)
		if seen.has(content.anomaly_target(a)):
			out.append(a)
	return out


## Calisan (kurulu, arizasiz, acik) bir ARGE cekirdegi var mi?
func has_rd_core() -> bool:
	for stn in all_stations():
		for m in stn.modules:
			if content.get_module(m.def_id).rd_core and stn._rd_working(m):
				return true
	return false


func _rd_working(m: StationModule) -> bool:
	return m.is_built() and m.enabled


## Bu eklenti calisan bir ARGE cekirdegine bagli olarak kurulu mu?
func rd_addon_ready(addon_id: String) -> bool:
	for stn in all_stations():
		var body: Dictionary = stn._core_body()
		for m in stn.modules:
			if content.get_module(m.def_id).base_id() == addon_id and stn._rd_working(m) and stn._linked_to_core(m, body):
				return true
	return false


## Calisan bir ARGE cekirdegini iceren basincli govde(ler)in kurulu modulleri
## (id -> true). Basincli moduller arasinda tunel vardir; eklenti bu govdeden
## cekirdege ulasir (karar 2026-12-10: bitisiklik sart degil).
func _core_body() -> Dictionary:
	var body := {}
	var todo: Array[StationModule] = []
	for m in modules:
		if content.get_module(m.def_id).rd_core and _rd_working(m):
			body[m.id] = true
			todo.append(m)
	while not todo.is_empty():
		var cur: StationModule = todo.pop_back()
		# Cok hucreli modulun (Buyuk cekirdek, Buyuk yasam birimi) BUTUN
		# hucrelerinin komsulari: yalniz cikis hucresine bakmak ote yanina
		# bitisen laboratuvari govdeden kopuk sayiyordu.
		for nid in module_neighbors(cur):
			var n := get_module(nid)
			if body.has(nid) or not n.is_built() or not content.get_module(n.def_id).pressurized:
				continue
			body[nid] = true
			todo.append(n)
	return body


## Basincli eklenti govdenin parcasiysa, basincsiz (platform) eklenti govdenin
## bir modulune bitisikse cekirdege baglidir.
func _linked_to_core(m: StationModule, body: Dictionary) -> bool:
	if body.has(m.id):
		return true
	for nid in module_neighbors(m):
		if body.has(nid):
			return true
	return false


## Bonus verilen alanlar: cekirdege bitisik calisan eklentilerden.
func rd_bonus_fields() -> Dictionary:
	var out := {}
	for stn in all_stations():
		var body: Dictionary = stn._core_body()
		for m in stn.modules:
			var d := content.get_module(m.def_id)
			if not d.rd_addon.is_empty() and stn._rd_working(m) and stn._linked_to_core(m, body):
				for f in d.rd_addon:
					out[f] = true
	return out


## Saatlik yorunge puani (bonussuz), butun istasyonlar.
func orbit_points() -> int:
	var total := 0
	for stn in all_stations():
		total += stn.station_points()
	return total


## Bu istasyonun saatlik yorunge puani: cekirdek basina otonomi + bilim
## payindaki insan ve android robotlar.
func station_points(split := {}) -> int:
	var sc := content.science
	var total := 0
	for m in _mods_of("staff"):
		var d := content.get_module(m.def_id)
		if not d.rd_core or not _rd_working(m):
			continue
		if split.is_empty():
			split = staff_split()
		total += sc.autonomy_per_hour
		var a: Array = split["alloc"].get(m.id, [0, 0])
		var power := int(a[0]) + int(a[1]) * android_eff() / 1000
		total += power * sc.crew_per_hour / 1000 * d.staff_eff() / 1000
	return total


## Hedefte duran arastirma gemileri.
func research_ships() -> Array:
	var out: Array = []
	for sh in world().ships:
		if is_research_ship(sh) and sh.at < 0 and sh.state != ShipState.TRANSIT:
			out.append(sh)
	return out


func is_research_ship(sh: Ship) -> bool:
	return ship_def(sh).id == "research_ship"


func institute_max_budget() -> int:
	var lv := world().institute_level
	var levels := content.science.institute_levels
	if lv <= 0 or levels.is_empty():
		return 0
	return int(levels[mini(lv, levels.size()) - 1]["max_budget"])


## Siradaki enstitu seviyesinin bedeli ve suresi (son seviyede bos).
func institute_next() -> Dictionary:
	var lv := world().institute_level
	var levels := content.science.institute_levels
	if lv <= 0 or lv >= levels.size():
		return {}
	return levels[lv]


func _do_found_institute() -> bool:
	var cost := content.science.institute_found
	if _world != null or institute_level > 0 or cost <= 0 or spendable() < cost:
		return false
	credits -= cost
	_book("institute", -cost)
	institute_level = 1
	institute_budget = institute_max_budget()
	return true


func _do_institute_budget(budget: int) -> bool:
	if _world != null or institute_level <= 0 or budget < 0:
		return false
	institute_budget = mini(budget, institute_max_budget())
	return true


func _do_upgrade_institute() -> bool:
	var nxt := institute_next()
	if _world != null or nxt.is_empty() or institute_upgrade_at > 0:
		return false
	if spendable() < int(nxt["upgrade_credits"]):
		return false
	credits -= int(nxt["upgrade_credits"])
	_book("institute", -int(nxt["upgrade_credits"]))
	institute_upgrade_at = tick + maxi(int(nxt["upgrade_ticks"]), 1)
	return true


## Dugumu siraya koyar (index -1 = sona). Zaten siradaysa yeri degisir.
## On kosulu eksik dugum ancak on kosulu siradaysa girer (queue_blocker); on
## kosul bitene kadar atlanir.
func _do_queue_research(node_id: String, index: int) -> bool:
	if _world != null or content.get_science(node_id) == null or research_done(node_id):
		return false
	# Kuyruktaki dugum her zaman yer degistirir; yenisi ancak alinabilirse girer.
	if not is_queued(node_id) and queue_blocker(node_id) != "":
		return false
	research_queue.erase(node_id)
	if index < 0 or index >= research_queue.size():
		research_queue.append(node_id)
	else:
		research_queue.insert(index, node_id)
	return true


func _do_unqueue_research(node_id: String) -> bool:
	if _world != null or not research_queue.has(node_id):
		return false
	research_queue.erase(node_id)
	return true


## Sirada simdi puan alabilecek bir dugum var mi?
func research_active() -> bool:
	return world()._first_researchable() != ""


func is_queued(node_id: String) -> bool:
	return world().research_queue.has(node_id)


## Siradaki ilk arastirilabilir dugum ("" = yok).
func _first_researchable() -> String:
	for nid in research_queue:
		if research_blocker(String(nid)) == "":
			return String(nid)
	return ""


## Suren seviye bitti. Bitmis dugum siradan cikar; T her seviyeden sonra cikar
## (sonsuz dugum sirayi tutmasin); A sonraki seviyesi icin sirada kalir.
func _advance_research(node_id: String) -> void:
	var n := content.get_science(node_id)
	research_progress.erase(node_id)
	research[node_id] = research_level(node_id) + 1
	_effects_valid = false
	if research_done(node_id) or n.repeatable():
		_do_unqueue_research(node_id)


# ------------------------------------------------------------- bilim etkisi ---

## Arastirmanin toplam etkisi: kind/target icin per_level x seviye toplami.
## cls doluysa o aday sinifina ozel etkiler de katilir (sinifsiz etkiler her
## yerde gecerlidir).
func effect(kind: String, target: String, cls: String = "") -> int:
	var w: Sim = self if _world == null else _world.get_ref()
	if not w._effects_valid:
		w._rebuild_effects()
	var by_kind: Dictionary = w._effects.get(kind, {})
	if by_kind.is_empty():
		return 0
	# Buyuk boylar (docs/15) tabanlarinin arastirma etkilerini alir.
	var e: Dictionary = by_kind.get(content.base_of(target), {})
	if e.is_empty():
		return 0
	var v := int(e.get("", 0))
	if cls != "":
		v += int(e.get(cls, 0))
	return v


## Bu turde bir etki arastirilmis mi? Sicak dongulerin hizli yolu.
func has_effect(kind: String) -> bool:
	var w: Sim = self if _world == null else _world.get_ref()
	if not w._effects_valid:
		w._rebuild_effects()
	return w._effects.has(kind)


## Binde carpan: 1000 + tum moduller ("*") + bu modul. En az 100.
func effect_pm(kind: String, target: String, cls: String = "") -> int:
	if not has_effect(kind):
		return 1000
	var v := 1000 + effect(kind, target, cls)
	if target != "*":
		v += effect(kind, "*", cls)
	return maxi(v, 100)


func energy_pm(def_id: String) -> int:
	if not has_effect("energy"):
		return 1000
	return effect_pm("energy", def_id, site_class())


## Istasyonun bulundugu adayin sinifi ("" = Safak).
func site_class() -> String:
	if site == "":
		return ""
	var t := content.get_target(site)
	return "" if t == null else t.kind


func _rebuild_effects() -> void:
	_effects = {}
	for nid in research.keys():
		var n := content.get_science(String(nid))
		if n == null:
			continue
		var lv := int(research[nid])
		for e in n.effects:
			var ef: ContentDb.ScienceEffect = e
			var by_kind: Dictionary = _effects.get(ef.kind, {})
			var by_target: Dictionary = by_kind.get(ef.target, {})
			by_target[ef.target_class] = int(by_target.get(ef.target_class, 0)) + ef.per_level * lv
			by_kind[ef.target] = by_target
			_effects[ef.kind] = by_kind
	_effects_valid = true


## Haritada gorunen aday sayisi: taban + kesif arastirmalari.
## "Asteroit ara" neden yapilamaz ("" = yapilabilir).
## "" = taranıyor; "research" Spektroskopi I yok; "done" arastirmanin izin
## verdigi adaylarin hepsi bulundu; "none" calisan gozlemevi yok.
func asteroid_search_blocker() -> String:
	var w := world()
	if w.research_level("kes_spec_water") < 1:
		return "research"
	if w.next_nea_target() == "":
		return "done"
	if w.observatory_count() <= 0:
		return "none"
	return ""


## Bulunmus aday var mi (harita kusagi acilir).
func asteroids_known() -> bool:
	return world().asteroids_found or not world().nea_found.is_empty()


## Bir aday icin gereken tarama puani (binde birim): tam kadrolu (5 kisi)
## kucuk bir gozlemevi search_ticks'te bulur.
func nea_search_need() -> int:
	return maxi(content.nea.search_ticks * OBS_STAFF * 1000, 1)


const OBS_STAFF := 5    ## puan olcegi: tam kadrolu bir gozlemevi
const OBS_REMOTE := 1   ## Dunya'dan kumanda: kadrosuz gozlemevi bir calisan kadar tarar


## Siradaki adayin taramasi, binde.
func asteroid_search_permille() -> int:
	return clampi(world().nea_search_pts * 1000 / nea_search_need(), 0, 999)


## Siradaki aday kac tick sonra bulunur (taranmiyorsa -1).
func nea_search_eta() -> int:
	var rate := world().observe_rate()
	if asteroid_search_blocker() != "" or rate <= 0:
		return -1
	return (nea_search_need() - world().nea_search_pts + rate - 1) / rate


## Arastirmanin izin verdigi adaylar, bulunma sirasiyla (once C, sonra M).
func nea_candidates() -> Array:
	var out: Array = []
	var n := visible_target_count()
	var c_total := content.c_target_total()
	var m_n := effect("nea_m_targets", "*")
	var all := content.nea_targets()
	for i in all.size():
		if (i < n) if i < c_total else (i - c_total < m_n):
			out.append((all[i] as ContentDb.NeaTarget).id)
	return out


## Siradaki bulunacak aday ("" = kalmadi).
func next_nea_target() -> String:
	var w := world()
	if w.asteroids_found:
		return ""
	for id in w.nea_candidates():
		if not w.nea_found.has(id):
			return id
	return ""


## Kurulu gozlemevi sayisi (tum istasyonlar).
func observatory_count() -> int:
	var n := 0
	for stn in all_stations():
		for m in stn.modules:
			if content.get_module(m.def_id).observers > 0 and stn._rd_working(m):
				n += 1
	return n


## Tick basina tarama puani (binde), butun istasyonlar.
func observe_rate() -> int:
	var n := 0
	for stn in all_stations():
		n += stn.station_observe()
	return n


## Bu istasyonun tarama puani (binde): gozlemevi basina Dunya kumandasi +
## gozlem payindaki calisanlar, boy basamagina gore verimli.
func station_observe(split := {}) -> int:
	var n := 0
	for m in _mods_of("staff"):
		var d := content.get_module(m.def_id)
		if d.observers <= 0 or not _rd_working(m):
			continue
		if split.is_empty():
			split = staff_split()
		var a: Array = split["alloc"].get(m.id, [0, 0])
		n += OBS_REMOTE * 1000 + (int(a[0]) + int(a[1])) * d.staff_eff() / 1000
	return n


## Is varken insaatin payi, binde (bakimdan kalan is gucunun).
const WORK_SHARE := 600
## Bakim is gucunun en cok bu kadarini kilitler (binde): kalani her zaman
## kurar, yoksa yetismeyen us robot istasyonu bile kuramazdi.
const MAINT_SHARE_MAX := 900


## Kurulu tek modulun bakim yuku, binde is/dakika (bilim azaltir: mal_exposure,
## kes_radar).
func maint_of(def_id: String) -> int:
	var d := content.get_module(def_id)
	if d.maint_interval <= 0:
		return 0
	var pm := 1000 + effect("maint_load", "*") + effect("maint_load", def_id, site_class())
	return d.maint_work * maxi(pm, 0) / d.maint_interval


## Bakimin istedigi is gucu payi, binde (1000'i asabilir: yetismiyor).
func maint_need_pm() -> int:
	if maint_load <= 0:
		return 0
	var s := content.scenario
	var power := crew_working() * s.crew_rate + robot_count() * (s.robot_rate + effect("robot_rate", "*"))
	return Fixed.div_ceil(maint_load, power) if power > 0 else 1000


## Yapilacak insaat var mi (_work_tasks bos degil mi).
func has_work() -> bool:
	for m in modules:
		if m.state == ModuleState.BUILDING:
			return true
	for sh in world().ships:
		if sh.at == station_id and sh.slipway != 0 and sh.state == ShipState.BUILDING:
			return true
	return false


## Is gucunun dagilimi. Birim binde kisi/robot: 1200 = 1,2 kisi. Once bakim
## payini kilitler (insandan ve robottan ayni oranda). Insaat varken kalanin
## WORK_SHARE insaata gider; kalani (is yokken hepsi) science_share ile bilim ve
## gozleme bolunur. Yer ya da yapilacak is bulamayan once oteki ise, orada da
## yer yoksa insaata gecer. Robot bilimde ancak Android arastirmasiyla calisir.
## Yalniz olaylarda degisir (is basladi/bitti, modul, ekip): hiz carpani degil.
## { busy, labs, obs, sci_on, obs_on, sci: [insan, robot], look: [insan, robot],
##   build: [insan, robot], maint: [insan, robot], sci_short, obs_short, alloc: { modul: [insan, robot] } }
## sci_open: sirada arastirilacak dugum var mi; -1 = siraya bakilir.
## busy: has_work() biliniyorsa 0/1.
func staff_split(force_busy := false, sci_open := -1, busy := -1) -> Dictionary:
	var labs: Array = []
	var obs: Array = []
	var lab_seats := 0
	var obs_seats := 0
	for m in _mods_of("staff"):
		var d := content.get_module(m.def_id)
		if d.observers + d.researchers <= 0 or not _rd_working(m):
			continue
		if d.researchers > 0:
			labs.append(m)
			lab_seats += d.researchers * 1000
		else:
			obs.append(m)
			obs_seats += d.observers * 1000
	var out := { "busy": force_busy or (busy > 0 if busy >= 0 else has_work()), "labs": labs.size(), "obs": obs.size(),
		"sci_on": not labs.is_empty() and (sci_open > 0 if sci_open >= 0 else research_active()),
		"obs_on": not obs.is_empty() and asteroid_search_blocker() == "",
		"sci": [0, 0], "look": [0, 0], "sci_short": 0, "obs_short": 0, "alloc": {} }
	var held := mini(maint_need_pm(), MAINT_SHARE_MAX)
	var crew_m := crew_working() * (1000 - held)
	var rob_m := robot_count() * (1000 - held)
	out["maint"] = [crew_working() * held, robot_count() * held]
	if out["sci_on"] or out["obs_on"]:
		var keep := 1000 - WORK_SHARE if out["busy"] else 1000
		var free_c := crew_m * keep / 1000
		var free_r := rob_m * keep / 1000
		var android := android_level() > 0
		var sc := free_c * science_share / 1000
		var sr := free_r * science_share / 1000 if android else 0
		var oc := free_c - sc
		var or_ := free_r - sr
		var s_left := lab_seats if out["sci_on"] else 0
		var o_left := obs_seats if out["obs_on"] else 0
		if out["sci_on"]:
			out["sci_short"] = maxi(sc + sr - s_left, 0)
		if out["obs_on"]:
			out["obs_short"] = maxi(oc + or_ - o_left, 0)
		# Once herkes kendi isine; sigmayan oteki ise.
		var c1 := mini(sc, s_left)
		var r1 := mini(sr, s_left - c1)
		var r2 := mini(or_, o_left)
		var c2 := mini(oc, o_left - r2)
		s_left -= c1 + r1
		o_left -= c2 + r2
		var to_o_r := mini(sr - r1, o_left)
		var to_o_c := mini(sc - c1, o_left - to_o_r)
		var to_s_c := mini(oc - c2, s_left)
		var to_s_r := mini(or_ - r2, s_left - to_s_c) if android else 0
		out["sci"] = [c1 + to_s_c, r1 + to_s_r]
		out["look"] = [c2 + to_o_c, r2 + to_o_r]
		_seat_staff(labs, out["sci"], out["alloc"])
		_seat_staff(obs, out["look"], out["alloc"])
	out["build"] = [crew_m - int(out["sci"][0]) - int(out["look"][0]),
		rob_m - int(out["sci"][1]) - int(out["look"][1])]
	return out


## Calisanlari modullere yerlestirir: en verimli boy once, sonra id sirasi.
func _seat_staff(mods: Array, who: Array, alloc: Dictionary) -> void:
	var c := int(who[0])
	var r := int(who[1])
	mods.sort_custom(func(a, b):
		var ea := content.get_module(a.def_id).staff_eff()
		var eb := content.get_module(b.def_id).staff_eff()
		return ea > eb or (ea == eb and a.id < b.id))
	for m in mods:
		var d := content.get_module(m.def_id)
		var seats := (d.researchers if d.researchers > 0 else d.observers) * 1000
		var ci := mini(c, seats)
		var ri := mini(r, seats - ci)
		c -= ci
		r -= ri
		alloc[m.id] = [ci, ri]


## Android robotlar seviyesi (0 = arastirilmadi).
func android_level() -> int:
	return world().research_level("rob_android")


## Android arastirmacinin verimi, binde (insan = 1000): seviye basina 250,
## 1. seviyede 500.
func android_eff() -> int:
	var lv := android_level()
	return 0 if lv <= 0 else mini(250 + 250 * lv, 1000)


## Guc ussu yeri acik mi: bilim dugumu arastirildi (yoksa bastan acik).
func power_site_open(t: ContentDb.NeaTarget) -> bool:
	return t != null and t.power and (t.research == "" or world().research_level(t.research) > 0)


## Haritada gorunen guc ussu yerleri: acik olanlar; uzerinde us ya da yolda
## gemi olan hep gorunur.
func visible_power_sites() -> Array:
	var out: Array = []
	for t in content.power_sites:
		if power_site_open(t) or outpost_at(t.id) != null or _ship_targets(t.id):
			out.append(t)
	return out


func visible_target_count() -> int:
	return mini(content.nea.count + effect("nea_targets", "*"),
		mini(content.c_target_total(), content.nea_targets().size()))


## Haritada gorunen adaylar. Uzerinde istasyon ya da gemi olan aday hep gorunur.
## M-tipi adaylar C-tiplerinden sonra gelir; Spektroskopi II ile gorunur.
func visible_targets() -> Array:
	var out: Array = []
	var n := visible_target_count()
	var c_total := content.c_target_total()
	var m_n := effect("nea_m_targets", "*")
	var all := content.nea_targets()
	for i in all.size():
		var t: ContentDb.NeaTarget = all[i]
		var seen := i < n if i < c_total else i - c_total < m_n
		if (seen and (world().asteroids_found or world().nea_found.has(t.id))) or outpost_at(t.id) != null or _ship_targets(t.id):
			out.append(t)
	return out


func _ship_targets(target_id: String) -> bool:
	for sh in world().ships:
		if sh.target == target_id:
			return true
	return false


func _do_recall_ship(ship_id: int) -> bool:
	var sh := get_ship(ship_id)
	if _world != null or sh == null or sh.recall:
		return false
	if _is_founder(sh) or (is_research_ship(sh) and sh.at > 0):
		return _recall_founder(sh)
	if not is_research_ship(sh) or sh.target == "":
		return false
	if sh.at == 0 and sh.state != ShipState.TRANSIT:
		# Henuz kalkmadi: gorev iptal.
		sh.target = ""
		sh.fast = false
		return true
	if sh.state == ShipState.TRANSIT and sh.at < 0:
		if not can_turn_back(sh):
			return false
		sh.recall = true
		_turn_back(sh)
		return true
	sh.recall = true
	return true


## Acil yakit (yakitsiz kalan gemi): Dunya'dan geminin bulundugu yere tek
## seferde. Miktar uzakliga bagli (dondurecek kadar); fiyat yakitin Dunya
## fiyati, uzakligin delta-v'siyle artar; normal siparisten 5..10 kat yavas.
const SHIP_FUEL_SUPPLIER := "earth"
const SHIP_FUEL_SLOW := 5             ## Safak'a: normal siparisin bu kati
const SHIP_FUEL_MARGIN_PERMILLE := 100  ## ihtiyacin ustune pay


## Geminin bulundugu yerin uzakligi (m/s delta-v; Safak'ta 0).
func _ship_far_dv(sh: Ship) -> int:
	if sh.at >= 0:
		return 0
	var t := content.get_target(sh.target)
	return 0 if t == null else t.dv_min


## Ismarlanacak yakit: geminin oradan ucuz rotayla donmesine (Safak'ta
## gidis-donus yedegine) yetecek kadar, payiyla; depoya sigdigi kadar.
func ship_fuel_order_amount(sh: Ship) -> int:
	var s := content.get_supplier(SHIP_FUEL_SUPPLIER)
	var sd := ship_def(sh)
	if s == null or not s.sells(sd.fuel):
		return 0
	var need := ship_reserve(sh)
	var t := ship_leg_target(sh)
	if sh.at < 0 and t != null:
		# Gemi hangi rotayla kalkacaksa onun yakiti: "hemen kalk" hizli rotayi
		# bekler; yoksa yesil penceredeki ucuz rota (pencerenin en pahali ani).
		if ship_departs_fast(sh):
			need = ship_leg_fuel(sh, true)
		else:
			need = ship_fuel_for(sh, t.dv_min + t.dv_span * t.green_half() * 2 / t.period)
	need += need * SHIP_FUEL_MARGIN_PERMILLE / 1000
	return clampi(need - sh.fuel, 0, sd.fuel_capacity - sh.fuel)


func ship_fuel_order_cost(sh: Ship) -> int:
	var n := ship_fuel_order_amount(sh)
	var s := content.get_supplier(SHIP_FUEL_SUPPLIER)
	if n <= 0 or s == null:
		return -1
	var base := world().order_cost(SHIP_FUEL_SUPPLIER, { ship_def(sh).fuel: n })
	# Uzaga gitmek Dunya'dan kalkis kadar delta-v daha ister: fiyat o oranda artar.
	return Fixed.div_ceil(base * (s.delta_v + _ship_far_dv(sh)), maxi(s.delta_v, 1))


## Teslim suresi: Safak'a normalin 5 kati, uzaga uzakliga gore 10 katina kadar.
func ship_fuel_order_ticks(sh: Ship) -> int:
	var s := content.get_supplier(SHIP_FUEL_SUPPLIER)
	var far := mini(_ship_far_dv(sh), s.delta_v / 2)
	return _earth_transit() * SHIP_FUEL_SLOW * (s.delta_v / 2 + far) / maxi(s.delta_v / 2, 1)


## Gemi gereken yakitin en az bu kadariyla (binde) kalkar; eksikse yavas gider.
const SHIP_MIN_FUEL_PERMILLE := 500


## Siradaki kalkis hizli rotayla mi olur (_ship_try_depart ile ayni kural)?
func ship_departs_fast(sh: Ship) -> bool:
	return sh.hurry or (sh.fast and sh.fuel >= ship_leg_fuel(sh, true))


## Acil yakit dugmesi acik mi?
func can_order_ship_fuel(sh: Ship) -> bool:
	return sh.stall == ShipStall.NO_FUEL and sh.state != ShipState.TRANSIT and sh.fuel_order == 0 \
		and ship_fuel_order_amount(sh) > 0


func _do_order_ship_fuel(ship_id: int) -> bool:
	var sh := get_ship(ship_id)
	if _world != null or sh == null or not can_order_ship_fuel(sh):
		return false
	var cost := ship_fuel_order_cost(sh)
	if cost < 0 or cost > spendable():
		return false
	credits -= cost
	_book("order_fuel", -cost)
	sh.fuel_order = ship_fuel_order_amount(sh)
	sh.fuel_order_tick = tick + ship_fuel_order_ticks(sh)
	return true


## Acil yakit geldi: geminin deposuna (siparis depoya sigacak kadardi).
func _deliver_ship_fuel(sh: Ship) -> void:
	var sd := ship_def(sh)
	sh.fuel = mini(sh.fuel + sh.fuel_order, sd.fuel_capacity)
	sh.fuel_order = 0
	sh.fuel_order_tick = 0
	if sh.stall == ShipStall.NO_FUEL:
		sh.stall = ShipStall.NONE


## Yakit yalniz hizlanmada (yolun ilk bu kadari) ve yavaslamada (son bu
## kadari) yanar; aradaki yol suzulerek gecer.
const BURN_PERMILLE := 200


## Hizlanma suresi (tick) bu sefer icin.
func _burn_ticks(sh: Ship) -> int:
	return maxi((sh.arrive_tick - sh.depart_tick) * BURN_PERMILLE / 1000, 1)


## Yoldaki gemi geri donebilir mi: hizlanmanin yarisini gecmediyse (sonrasinda
## durup geri gelecek yakiti kalmaz).
func can_turn_back(sh: Ship) -> bool:
	if sh.state != ShipState.TRANSIT or sh.at >= 0:
		return true
	return (tick - sh.depart_tick) * 2 <= _burn_ticks(sh)


## Yoldaki gemi geri doner (hizlanmanin p <= 1/2'sinde). Sefer yakiti L'nin
## yarisi hizlanma, yarisi yavaslama icindi; simdiye kadar L*p/2 yandi. Durmak
## yine L*p/2, kalkis noktasina geri gidip durmak L*p yakar; artan L*(1-2p)
## depoya doner. Durmak gecen sure kadar, geri gelmek onun iki kati surer:
## donus toplam gecen surenin uc kati. Haritada gemi hattin ayni noktasindan
## geri gelir (hat ters cevrilir, oran korunur).
func _turn_back(sh: Ship) -> void:
	var span := maxi(sh.arrive_tick - sh.depart_tick, 1)
	var burn := _burn_ticks(sh)
	var gone := clampi(tick - sh.depart_tick, 1, burn)
	sh.fuel = mini(sh.fuel + maxi(sh.leg_fuel - 2 * sh.leg_fuel * gone / burn, 0), ship_def(sh).fuel_capacity)
	sh.leg_fuel = 0
	var back := 3 * gone
	var new_span := maxi(span * 3, back)
	sh.from_station = -1          # hat hedef adadan baslar (sh.target)
	sh.at = 0
	sh.leg = 0
	sh.arrive_tick = tick + back
	sh.depart_tick = sh.arrive_tick - new_span
	sh.turn_tick = tick


## Modul tipinin kilidi acik mi (lisans + kilometre tasi)? Yer (sites) ve
## istasyon ici on kosullar (requires_module, site_requires) ayri denetlenir.
func module_unlocked(def_id: String) -> bool:
	var d := content.get_module(def_id)
	if d == null:
		return false
	if d.requires_license != "" and not has_license(d.requires_license):
		return false
	if missing_research(def_id).size() > 0:
		return false
	return d.requires_anywhere == "" or has_built_anywhere(d.requires_anywhere)


## Modulun bu istasyonda bekledigi bitmemis arastirmalar: kendi bilimi ve
## (yalniz asteroitte) nea_research.
func missing_research(def_id: String) -> Array[String]:
	var out: Array[String] = []
	var d := content.get_module(def_id)
	if d == null:
		return out
	if d.requires_research != "" and research_level(d.requires_research) < 1:
		out.append(d.requires_research)
	if _world != null and d.nea_research != "" and research_level(d.nea_research) < 1:
		out.append(d.nea_research)
	return out


func ship_unlocked(def_id: String) -> bool:
	var sd := content.get_ship(def_id)
	if sd == null:
		return false
	if sd.requires_license != "" and not has_license(sd.requires_license):
		return false
	if sd.requires_research != "" and research_level(sd.requires_research) < 1:
		return false
	return sd.requires_anywhere == "" or has_built_anywhere(sd.requires_anywhere)


## Kilitli ama tek adimda acilabilir mi? Eksik olan TEK sey ya alinabilir bir
## lisans ya da kilidi zaten acik bir modulun kurulmasidir. Arayuz bunlari
## soluk gosterir; daha uzaktakiler gizli kalir (docs/13).
func unlock_near(def_id: String) -> bool:
	var d := content.get_module(def_id)
	if d == null or module_unlocked(def_id) or module_hidden(def_id):
		return false
	var need_license := d.requires_license != "" and not has_license(d.requires_license)
	var need_built := d.requires_anywhere != "" and not has_built_anywhere(d.requires_anywhere)
	var need_res := missing_research(def_id)
	if int(need_license) + int(need_built) + need_res.size() != 1:
		return false
	if need_built:
		return module_unlocked(d.requires_anywhere)
	if not need_res.is_empty():
		return research_prereqs_met(need_res[0])
	return true


## Kilidi yalniz bir arastirma aciyor ve o arastirmanin on kosullari tamam
## (sirada olabilir; laboratuvari eksik olabilir): arastirmanin id'si; degilse
## "". Buyuk boylar dahil.
func research_unlock(def_id: String) -> String:
	var d := content.get_module(def_id)
	if d == null or module_unlocked(def_id):
		return ""
	if d.requires_license != "" and not has_license(d.requires_license):
		return ""
	if d.requires_anywhere != "" and not has_built_anywhere(d.requires_anywhere):
		return ""
	var miss := missing_research(def_id)
	if miss.size() != 1:
		return ""
	var nid := miss[0]
	var w := world()
	if w.is_queued(nid) or ["", "no_lab", "addon"].has(w.queue_blocker(nid)):
		return nid
	return ""


## Modul KURULDU: tipi dunyanin kilometre taslarina yazilir (docs/13). Bir
## modulu kurulu duruma geciren her yer bunu cagirir (_spawn_built,
## _step_builds, _add_work); has_built_anywhere yalniz bu listeye bakar.
func _mark_built(def_id: String) -> void:
	world().ever_built[def_id] = true


## Kayit yuklenirken BIR KEZ: kurulu duran her modulun tipi listede olsun
## (eski kayit, elle duzenlenmis kayit). Oyun akisinda cagrilmaz: orada modul
## listesi taranmaz, isareti _mark_built koyar.
func _note_built() -> void:
	for st in all_stations():
		for m in st.modules:
			if m.is_built():
				ever_built[m.def_id] = true


## Tedarikciye siparis verilebilir mi?
func is_supplier_open(supplier_id: String) -> bool:
	var s := content.get_supplier(supplier_id)
	if s == null:
		return false
	if s.needs_port:
		return (s.follows == "" or is_supplier_open(s.follows)) and world().has_port()
	return not s.needs_invest() or unlocked.has(supplier_id)


## Bir seferin tasiyabilecegi hacim: kapsulde her Agir kapsul seviyesi iki
## katina cikarir; yuk gemisi degismez. 0 = sinir yok.
func supplier_payload(supplier_id: String) -> int:
	var s := content.get_supplier(supplier_id)
	if s == null:
		return 0
	return s.max_payload if s.needs_port else s.max_payload << effect("capsule_load", "*")


## Su anki yatirim bedeli; pencere acilmadiysa -1, hat aciksa 0.
func invest_cost(supplier_id: String) -> int:
	var s := content.get_supplier(supplier_id)
	if s == null:
		return -1
	if is_supplier_open(supplier_id):
		return 0
	return s.invest_cost_at(tick)


## Ortak stoktaki akiskanlari uzaya bosaltir: modulun DEPOLADIGI ya da
## URETTIGI kaynaklar. Yapi taslari dokulmez — onlar kargodur, tikanma sebebi
## degildir.
##
## Kilitlenmenin ELLE cozumu budur. Geri basinc zinciri durdurdugunda oyuncu
## tanki bosaltip yeniden baslatabilir; bedeli kaynagin tamamen kaybidir.
## Tahliye modulu bu isi surekli ve otomatik yapar — bu dugme acil valftir.
func _do_purge(module_id: int) -> bool:
	var m := get_module(module_id)
	if m == null or not m.is_built():
		return false
	var d := content.get_module(m.def_id)
	var targets := {}
	for rid in d.storage.keys():
		targets[String(rid)] = true
	if d.has_process():
		for rid in d.process.outputs.keys():
			targets[String(rid)] = true

	var keys: Array = targets.keys()
	keys.sort()
	var dumped := false
	for rid in keys:
		if content.block_order.has(rid):
			continue
		if int(store.get(rid, 0)) <= 0:
			continue
		store[rid] = 0
		dumped = true
	return dumped


## Bir modulun bosaltabilecegi akiskanlar. Arayuz dugmeyi buna gore gosterir.
func purgeable(module_id: int) -> Array[String]:
	var out: Array[String] = []
	var m := get_module(module_id)
	if m == null or not m.is_built():
		return out
	var d := content.get_module(m.def_id)
	var targets := {}
	for rid in d.storage.keys():
		targets[String(rid)] = true
	if d.has_process():
		for rid in d.process.outputs.keys():
			targets[String(rid)] = true
	var keys: Array = targets.keys()
	keys.sort()
	for rid in keys:
		if content.block_order.has(rid):
			continue
		if int(store.get(rid, 0)) > 0:
			out.append(String(rid))
	return out


## Inemeyen bir siparisi geri gonderir. Yalnizca HENUZ INMEMIS malin bedelinin
## yarisi geri alinir, kargo ucreti hic — depo kapasitesini yanlis planlamanin
## bedeli budur. Inmis mal sayilmaz: yoksa fazla ismarlayip neredeyse hepsini
## indirdikten sonra iade etmek kazandirirdi.
func _do_return_order(order_id: int) -> bool:
	for i in orders.size():
		if orders[i].id != order_id:
			continue
		if orders[i].supplier_id == STATION_SUPPLY:
			# Safak'in kapsulu: inmemis bilesenler Safak'a geri doner.
			var w := world()
			for rid in orders[i].items.keys():
				w.store[rid] = int(w.store.get(rid, 0)) + int(orders[i].items[rid])
			orders.remove_at(i)
			return true
		var refund := return_refund(order_id)
		credits += refund
		_book("refund", refund)
		orders.remove_at(i)
		return true
	return false


## Siparis iade edilirse geri gelecek kredi; siparis yoksa 0.
func return_refund(order_id: int) -> int:
	for o in orders:
		if o.id != order_id:
			continue
		var s := content.get_supplier(o.supplier_id)
		var goods := content.order_cost(o.supplier_id, o.items)
		if s == null or goods < 0:
			return 0
		return maxi(goods - s.cargo_fee, 0) * o.price_permille / 1000 / 2
	return 0


## Dokta bosaltamadan bekleyen (limani kilitleyen) ilk siparis; yoksa null.
func stuck_order() -> Order:
	if not port_locked:
		return null
	for o in orders:
		if o.state == OrderState.BERTHED and o.remaining() > 0:
			return o
	return null


# ------------------------------------------------------------------ gemiler ---



## Kizakta gemi insasi baslatir (docs/11 §2, G14). Gemi turun hazir bir
## surumudur (variant "" = ilk surum). Fatura kizagin istasyonunun deposundan,
## malzeme tamamlaninca odenir; kizak basina bir gemi.
func _do_build_ship(at: int, slipway_id: int, def_id: String, variant_id: String, raw_opts: Variant = []) -> bool:
	var st := get_station(at)
	if _world != null or st == null or not st.slipway_free(slipway_id):
		return false
	var cls := content.get_ship(def_id)
	if cls == null or cls.variants.is_empty():
		return false
	if variant_id == "":
		variant_id = (cls.variants[0] as ContentDb.ShipVariant).id
	var opts: Variant = content.canon_opts(def_id, raw_opts)
	if opts == null or variant_blocker(def_id, variant_id, opts) != "":
		return false
	var sh := Ship.new()
	sh.design = content.option_design(def_id, variant_id, opts)
	sh.id = _next_ship_id
	_next_ship_id += 1
	sh.def_id = def_id
	sh.at = at
	sh.slipway = slipway_id
	sh.state = ShipState.AWAITING
	ships.append(sh)
	return true


## Kurulu, bos (gemisi ve yukseltilen gemisi olmayan) kizak mi?
func slipway_free(slipway_id: int) -> bool:
	var m := get_module(slipway_id)
	return m != null and m.is_built() and content.get_module(m.def_id).has_zone() \
		and slipway_ship(slipway_id) == null


## Bu istasyonun ilk bos kizagi (yoksa 0).
func free_slipway() -> int:
	for m in modules:
		if slipway_free(m.id):
			return m.id
	return 0


## Surum (ve donanim secenekleri) neden kurulamaz? "" = kurulabilir. Turun,
## surumun, seceneklerin ve parcalarinin kilidi (arastirma, kurulu modul).
func variant_blocker(def_id: String, variant_id: String, opts: Array = []) -> String:
	var cls := content.get_ship(def_id)
	var sv := content.get_variant(def_id, variant_id)
	if cls == null or sv == null:
		return "Bilinmeyen gemi."
	if not ship_unlocked(def_id):
		if cls.requires_research != "" and research_level(cls.requires_research) < 1:
			return "%s için %s araştırması gerekir." % [cls.short_name, content.get_science(cls.requires_research).name]
		if cls.requires_anywhere != "" and not has_built_anywhere(cls.requires_anywhere):
			return "%s için önce bir %s kurulmalı." % [cls.short_name, content.get_module(cls.requires_anywhere).display_name]
		return "%s henüz açılmadı." % cls.short_name
	var name := content.variant_title(def_id, variant_id)
	if sv.requires_research != "" and research_level(sv.requires_research) < 1:
		return "%s için %s araştırması gerekir." % [name, content.get_science(sv.requires_research).name]
	if sv.requires_anywhere != "" and not has_built_anywhere(sv.requires_anywhere):
		return "%s için önce bir %s kurulmalı." % [name, content.get_module(sv.requires_anywhere).display_name]
	for oid in opts:
		var o := content.get_option(def_id, String(oid))
		if o == null:
			return "Bilinmeyen seçenek."
		if not ContentDb.option_fits(sv, o):
			return "%s bu gövdeye uymaz." % o.name
		if o.requires_research != "" and research_level(o.requires_research) < 1:
			return "%s için %s araştırması gerekir." % [o.name, content.get_science(o.requires_research).name]
		if o.requires_anywhere != "" and not has_built_anywhere(o.requires_anywhere):
			return "%s için önce bir %s kurulmalı." % [o.name, content.get_module(o.requires_anywhere).display_name]
	for e in content.option_design(def_id, variant_id, opts):
		var p := content.get_ship_part(String(e["p"]))
		var lock := _part_lock(p)
		if lock != "":
			return "%s kilitli: %s." % [p.name, lock]
	return ""


## Gemi tasarimini (tur, surum, secenekler, parcalar) yalniz TEK bir arastirma
## kilitliyorsa ve onun on kosullari tamamsa o arastirma; degilse "".
func design_research_unlock(def_id: String, variant_id: String, opts: Array = []) -> String:
	var cls := content.get_ship(def_id)
	var sv := content.get_variant(def_id, variant_id)
	if cls == null or sv == null or variant_unlocked(def_id, variant_id, opts):
		return ""
	if cls.requires_license != "" and not has_license(cls.requires_license):
		return ""
	var need := {}
	var reqs: Array = [[cls.requires_research, cls.requires_anywhere], [sv.requires_research, sv.requires_anywhere]]
	for oid in opts:
		var o := content.get_option(def_id, String(oid))
		if o == null or not ContentDb.option_fits(sv, o):
			return ""
		reqs.append([o.requires_research, o.requires_anywhere])
	for e in content.option_design(def_id, variant_id, opts):
		var p := content.get_ship_part(String(e["p"]))
		reqs.append([p.requires_research, p.requires_anywhere])
	for r in reqs:
		if String(r[1]) != "" and not has_built_anywhere(String(r[1])):
			return ""
		if String(r[0]) != "" and research_level(String(r[0])) < 1:
			need[String(r[0])] = true
	if need.size() != 1:
		return ""
	var nid: String = need.keys()[0]
	var w := world()
	if w.is_queued(nid) or ["", "no_lab", "addon"].has(w.queue_blocker(nid)):
		return nid
	return ""


func variant_unlocked(def_id: String, variant_id: String, opts: Array = []) -> bool:
	return variant_blocker(def_id, variant_id, opts) == ""


## Parcanin kilidi: "" = acik; degilse eksik olan.
func _part_lock(p: ContentDb.ShipPart) -> String:
	if p.requires_research != "" and research_level(p.requires_research) < 1:
		return "%s araştırması gerekir" % content.get_science(p.requires_research).name
	if p.requires_anywhere != "" and not has_built_anywhere(p.requires_anywhere):
		return "önce bir %s kurulmalı" % content.get_module(p.requires_anywhere).display_name
	return ""


## Gemiyi kizaga cekip turunun baska bir surumune gecirir (docs/11 G14). Gemi
## bir istasyonda, gorevsiz olmali; istasyonda bos kizak olmali. Kargo gemide
## kalir. Fatura surumlerin bedel farki (yalniz artilar), is yeni surumun insa
## isinin refit_work_permille'si; ikisi de yeni gemi gibi kizakta odenir ve
## islenir. Bitince gemi limana doner, rotasina devam eder. Yakit cinsi
## degisirse (metan) tanktaki yakit istasyonun deposuna iner.
func _do_refit_ship(ship_id: int, slipway_id: int, variant_id: String, raw_opts: Variant = []) -> bool:
	var sh := get_ship(ship_id)
	if _world != null or sh == null:
		return false
	var opts: Variant = content.canon_opts(sh.def_id, raw_opts)
	if opts == null or refit_blocker(sh, variant_id, opts) != "":
		return false
	var st := get_station(sh.at)
	if not st.slipway_free(slipway_id):
		return false
	var old := ship_def(sh)
	sh.refit = { "design": sh.design.duplicate(true) }
	sh.design = content.option_design(sh.def_id, variant_id, opts)
	if ship_def(sh).fuel != old.fuel and sh.fuel > 0:
		var room := maxi(int(st.store_capacity.get(old.fuel, 0)) - st.amount_of(old.fuel), 0)
		st.store[old.fuel] = st.amount_of(old.fuel) + mini(sh.fuel, room)
		sh.fuel = 0
	sh.slipway = slipway_id
	sh.state = ShipState.AWAITING
	sh.progress = 0
	sh.berth = 0
	sh.hurry = false
	sh.stall = ShipStall.NONE
	return true


## Gemi bu surume neden yukseltilemez? "" = yukseltilebilir.
func refit_blocker(sh: Ship, variant_id: String, opts: Array = []) -> String:
	if sh.slipway != 0:
		return "Gemi kızakta."
	if sh.state == ShipState.TRANSIT or sh.at < 0:
		return "Gemi yolda ya da adayda; bir istasyonda olmalı."
	if sh.target != "" or sh.recall:
		return "Gemi görevde; önce görevi iptal et."
	if variant_id == ship_variant(sh) and opts == ship_options(sh):
		return "Gemi zaten bu sürümde."
	var why := variant_blocker(sh.def_id, variant_id, opts)
	if why != "":
		return why
	var st := get_station(sh.at)
	if st == null or st.free_slipway() == 0:
		return "Bu istasyonda boş kızak yok."
	return ""


## Bir tasarimdan otekine gecisin faturasi: bedel farki, yalniz artilar.
func refit_cost(def_id: String, from_design: Array, to_design: Array) -> Dictionary:
	var old := _design_or_type(def_id, from_design).cost
	var cost := _design_or_type(def_id, to_design).cost
	var out := {}
	for rid in cost.keys():
		var d := int(cost[rid]) - int(old.get(rid, 0))
		if d > 0:
			out[rid] = d
	return out


func refit_work(def_id: String, to_design: Array) -> int:
	return maxi(_design_or_type(def_id, to_design).build_work * content.refit_work_permille / 1000, 1)


func _design_or_type(def_id: String, design: Array) -> ContentDb.ShipDef:
	return content.get_ship(def_id) if design.is_empty() else content.design_def(design)


## Kizaktaki geminin faturasi: yeni gemide butun bedel, yukseltmede fark.
func ship_bill(sh: Ship) -> Dictionary:
	if sh.refit.is_empty():
		return ship_def(sh).cost
	return refit_cost(sh.def_id, sh.refit.get("design", []), sh.design)


## Kizaktaki geminin isi: yeni gemide insa isi, yukseltmede refit_work.
func ship_work(sh: Ship) -> int:
	if sh.refit.is_empty():
		return ship_def(sh).build_work
	return refit_work(sh.def_id, sh.design)


## Kizaktaki is bitti: yeni gemi hazir bekler, yukseltilen gemi limana doner.
func _ship_built(sh: Ship) -> void:
	if sh.refit.is_empty():
		sh.state = ShipState.READY
		return
	sh.refit = {}
	sh.progress = 0
	sh.fuel = mini(sh.fuel, ship_def(sh).fuel_capacity)
	_leave_slipway(sh)
	if not sh.cargo.is_empty():
		sh.phase = ShipPhase.UNLOAD


## Kizaktaki gemiyi soker. Odenmis fatura TAM iade edilir (modul sokumu gibi).
## Yukseltilen gemide yalniz yukseltme iptal olur: gemi eski surumuyle limana
## doner, odenmis fark geri gelir.
func _do_cancel_ship(ship_id: int) -> bool:
	var sh := get_ship(ship_id)
	if _world != null or sh == null or sh.slipway == 0:
		return false
	if sh.state != ShipState.AWAITING:
		var st := get_station(sh.at)
		var cost := ship_bill(sh)
		for rid in cost.keys():
			st.store[rid] = st.amount_of(rid) + int(cost[rid])
	else:
		var st := get_station(sh.at)
		for rid in sh.staged.keys():
			st.store[rid] = st.amount_of(rid) + int(sh.staged[rid])
		sh.staged = {}
	if sh.refit.is_empty():
		ships.erase(sh)
		return true
	sh.design = (sh.refit.get("design", []) as Array).duplicate(true)
	sh.refit = {}
	sh.progress = 0
	sh.fuel = mini(sh.fuel, ship_def(sh).fuel_capacity)
	_leave_slipway(sh)
	if not sh.cargo.is_empty():
		sh.phase = ShipPhase.UNLOAD
	return true


## Cekirdek gemisini bir adaya yollar. Gemi once istasyonunda yanasip yakit ve
## baslangic kiti alir, sonra pencerede (ya da fast ise hemen) kalkar.
func _do_launch(ship_id: int, target_id: String, raw_deliver: Variant, fast: bool) -> bool:
	var sh := get_ship(ship_id)
	if _world != null or sh == null:
		return false
	if is_research_ship(sh):
		return _launch_research(sh, target_id, fast)
	if not _is_founder(sh) or sh.recall:
		return false
	# Kizaktan ya da Safak'ta bosta (docs/11 G12: gemi istasyonu kurduktan
	# sonra geri cagrilip yeniden gonderilebilir).
	var from_slip := sh.slipway != 0 and sh.state == ShipState.READY
	var idle_home := sh.slipway == 0 and sh.at == 0 and sh.state >= ShipState.DOCKING \
		and sh.state != ShipState.TRANSIT
	if not from_slip and not idle_home:
		return false
	var goal := content.get_target(target_id)
	if goal == null or outpost_at(target_id) != null or ship_heading_to(target_id) != null:
		return false
	if goal.power and not power_site_open(goal):
		return false
	sh.target = target_id
	sh.deliver = _clean_items(raw_deliver)
	sh.fast = fast
	if from_slip:
		_leave_slipway(sh)
	else:
		sh.phase = ShipPhase.LOAD
	return true


## Robotik kollu gemi: bir adaya gidip istasyon kurabilir (docs/11 G11, G12).
## Kabinli olsa da (is gemisi, G13) kurar.
func _is_founder(sh: Ship) -> bool:
	return ship_def(sh).founds != ""


## Kollu gemiyi geri cagirir: Safak'ta kalkmamissa gorev iptal; bir asteroit
## istasyonundaysa yanasip yakit alir ve donus penceresinde Safak'a doner.
## Murettebatli gemi rotayla yonetilir (set_route), geri cagrilmaz.
func _recall_founder(sh: Ship) -> bool:
	if ship_def(sh).crew > 0 or sh.slipway != 0 or sh.state == ShipState.TRANSIT:
		return false
	if sh.at == 0:
		if sh.target == "":
			return false
		sh.target = ""
		sh.fast = false
		return true
	if sh.at < 0:
		return false
	sh.recall = true
	sh.target = ""
	sh.phase = ShipPhase.LOAD
	return true


## Alet yuvali eski kayittaki tasarimin yerine turun en yakin surumu
## (docs/11 G14): robotik kol tasiyan is gemisi kollu surum, metan motorlu
## tanker metan surumu, inis aracli arastirma gemisi inis aracli surum.
static func _old_design_variant(db: ContentDb, def_id: String, raw: Variant) -> Array:
	var cls := db.get_ship(def_id)
	var had := _design_marks(raw)
	for c in db.variant_combos(def_id):
		var d := db.option_design(def_id, String(c[0]), c[1])
		if _design_marks(d) == had:
			return d
	return (cls.variants[0] as ContentDb.ShipVariant).design.duplicate(true)


## Tasarimda (parca ya da eski yuvadaki alet olarak) hangi ayirt edici
## parcalar var: [kol, metan motoru, inis araci].
static func _design_marks(raw: Variant) -> Array:
	var out := [false, false, false]
	if not raw is Array:
		return out
	for e in raw:
		if not e is Dictionary:
			continue
		for v in [String(e.get("p", "")), String(e.get("i", ""))]:
			var k := ["robotic_arm", "engine_methane", "lander"].find(v)
			if k >= 0:
				out[k] = true
	return out


## Geminin donanim secenekleri (docs/11 G15); turun sirasiyla.
func ship_options(sh: Ship) -> Array:
	if sh.design.is_empty():
		return []
	return ship_def(sh).opts


## Geminin surumu: tasarimin uydugu surum; tasarimsiz gemide turun ilk
## surumu; hicbir surume uymayan (eski) tasarimda "".
func ship_variant(sh: Ship) -> String:
	if sh.design.is_empty():
		var cls := content.get_ship(sh.def_id)
		return "" if cls == null or cls.variants.is_empty() else (cls.variants[0] as ContentDb.ShipVariant).id
	return ship_def(sh).variant


## Arastirma gemisi (docs/14 §2.3): Safak'ta bostayken bir adaya yollanir;
## orada geri cagrilana kadar kalir.
func _launch_research(sh: Ship, target_id: String, fast: bool) -> bool:
	if sh.state < ShipState.READY or sh.state == ShipState.TRANSIT or sh.at != 0 or sh.target != "":
		return false
	if not visible_targets().has(content.get_target(target_id)):
		return false
	sh.target = target_id
	sh.recall = false
	sh.fast = fast
	if sh.slipway != 0:
		_leave_slipway(sh)
	elif sh.state != ShipState.BERTHED:
		sh.phase = ShipPhase.LOAD
	return true


## Tankerin rotasi: bir asteroit istasyonu, her sefer goturulecekler ve
## getirilecek kaynaklar. Her an degistirilebilir; siradaki bacaktan gecerlidir.
func _do_set_route(ship_id: int, route: int, raw_deliver: Variant, raw_bring: Variant, fast: bool) -> bool:
	var sh := get_ship(ship_id)
	if _world != null or sh == null or sh.state < ShipState.READY:
		return false
	# Kollu gemi rotayla degil adayla calisir; kollu is gemisi ikisini de yapar
	# (docs/11 G13): rota verilince kurma gorevi biter.
	if _is_founder(sh) and ship_def(sh).crew <= 0:
		return false
	if route != 0 and (route < 0 or get_station(route) == null):
		return false
	if sh.state != ShipState.TRANSIT:
		sh.target = ""
	sh.deliver = _clean_items(raw_deliver)
	sh.bring = _clean_list(raw_bring)
	sh.fast = fast
	if is_hauler(sh):
		# Eski tek rotali eylem (docs/11 L5): tek istasyona tahsis + sabit manifesto.
		sh.routes = [] if route == 0 else [route]
		sh.next_route = 0
		sh.manifest = true
		if sh.state != ShipState.TRANSIT and sh.at == 0 and sh.leg != route:
			sh.leg = 0
	else:
		sh.route = route
	if sh.state == ShipState.READY:
		_leave_slipway(sh)
	return true


func _clean_list(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for rid in raw:
			if content.get_resource(String(rid)) != null and not content.is_local(String(rid)) \
					and not out.has(String(rid)):
				out.append(String(rid))
	out.sort()
	return out


# ------------------------------------------------------------ lojistik ---
# docs/11 §3: istasyon kurallari, cok uslu tahsis, sabit manifesto, danisman.

## Tasiyici: rota ve kurallarla yuk tasiyan gemi (tanker turleri). Is gemisi,
## kollu gemi ve arastirma gemisi tasiyici degildir.
func is_hauler(sh: Ship) -> bool:
	var sd := ship_def(sh)
	return sd.crew <= 0 and sd.founds == "" and sd.id != "research_ship"


## Kural: en az (0 = yok), en cok (-1 = yok). Ikisi de yoksa kural silinir.
func _do_set_rule(rid: String, lo: int, hi: int) -> bool:
	if content.get_resource(rid) == null or content.is_local(rid) or lo < 0 or hi < -1 or (hi >= 0 and hi < lo):
		return false
	if lo == 0 and hi == -1:
		rules.erase(rid)
	else:
		rules[rid] = [lo, hi]
	return true


func rule_min(rid: String) -> int:
	if has_lim(rid):
		return lim_lo_amt(rid)
	return int(rules[rid][0]) if rules.has(rid) else 0


func rule_max(rid: String) -> int:
	if has_lim(rid):
		return -1 if _lim_hi(rid) >= 100 else lim_hi_amt(rid)
	if rules.has(rid):
		return int(rules[rid][1])
	# Madende uretilen yakitin fazlasi Safak'a gider. Arastirma yoksa madende
	# yakit uretilmez: kapsulle gelen yakit geri gonderilmez.
	if _world != null and SELL_FUEL_FLOOR.has(rid) and fluid_sell_pct(rid) < 100 \
			and research_level(NEA_FUEL_RESEARCH) > 0:
		return capacity_of(rid) * fluid_sell_pct(rid) / 100
	return -1


## Safak cekerken madende birakilan pay: en az; sinirsiz yakitta kapsul esigi
## (madenin kendi gemi ikmali).
func haul_keep(rid: String) -> int:
	if _world != null and not has_lim(rid) and not rules.has(rid) and SELL_FUEL_FLOOR.has(rid):
		return capacity_of(rid) * fluid_buy_pct(rid) / 100
	return rule_min(rid)


## Safak bu kaynagi bu istasyondan cekebilir mi? Bileseni yalniz onu ureten
## maden verir: uretmeyenin stogu kendi insaati icin Dunya'dan gelmistir.
func gives(rid: String) -> bool:
	if _world == null or not COMPONENTS.has(rid):
		return true
	for m in modules:
		var d: ContentDb.ModuleDef = content.modules[m.def_id]
		if m.is_built() and d.has_process() and int(proc_of(m, false).outputs.get(rid, 0)) > 0:
			return true
	return false


## Safak'in "madenden iste" cizgisi (yuzde; 0 = kapali): altina inince
## tasiyicilar madenlerden getirir; satis cizgisine ya da (ondan yukaridaysa)
## bu cizgiye kadar. Satin alma cizgisinden yukaridadir ki once kendi usleri
## denensin. Satis cizgisinin ustune de konabilir: madenden gelenin satis
## cizgisini asan kismi Dunya'ya satilir (maden -> Safak -> Dunya zinciri).
const REQ_DEFAULT := { "water": 95 }


func req_pct(rid: String) -> int:
	if _world != null:
		return 0
	var l := lim(rid)
	if l.is_empty():
		return 0 if rules.has(rid) else int(REQ_DEFAULT.get(rid, 0))
	if l.size() > 2:
		return int(l[2])
	return maxi(int(l[0]), mini(int(REQ_DEFAULT.get(rid, 0)), int(l[1])))


## Safak'in madenlerden simdi istedigi miktar; have: stok + yoldaki.
func _mine_request(rid: String, have: int) -> int:
	var cap := capacity_of(rid)
	if have >= cap * req_pct(rid) / 100:
		return 0
	var top := cap
	if FLUIDS.has(rid):
		top = cap * fluid_top_pct(rid) / 100
	elif has_lim(rid):
		top = lim_hi_amt(rid)
	# Iste cizgisi satisin ustundeyse oraya kadar: fazlasi satilir.
	top = maxi(top, cap * req_pct(rid) / 100)
	return maxi(top - have, 0)


## Tasiyiciyi bir asteroit istasyonuna tahsis eder ya da tahsisten cikarir.
func _do_allocate(ship_id: int, sid: int, on: bool) -> bool:
	var sh := get_ship(ship_id)
	if _world != null or sh == null or sh.state < ShipState.READY or not is_hauler(sh):
		return false
	if sid <= 0 or get_station(sid) == null:
		return false
	if on == sh.routes.has(sid):
		return false
	if on:
		sh.routes.append(sid)
	else:
		var i := sh.routes.find(sid)
		sh.routes.remove_at(i)
		if sh.next_route > i:
			sh.next_route -= 1
		if sh.leg == sid and sh.at == 0 and sh.state != ShipState.TRANSIT:
			sh.leg = 0
	sh.next_route = 0 if sh.routes.is_empty() else sh.next_route % sh.routes.size()
	if sh.state == ShipState.READY:
		_leave_slipway(sh)
	return true


## Sabit manifesto ac/kapat; deliver/bring verilirse listeleri degistirir.
func _do_set_manifest(ship_id: int, on: bool, raw_deliver: Variant, raw_bring: Variant) -> bool:
	var sh := get_ship(ship_id)
	if _world != null or sh == null or not is_hauler(sh):
		return false
	sh.manifest = on
	if raw_deliver != null:
		sh.deliver = _clean_items(raw_deliver)
	if raw_bring != null:
		sh.bring = _clean_list(raw_bring)
	return true


# ------------------------------------------------------------- sinirlar ---

const LIMIT_GROUPS := {
	"water": ["water"],
	"comp": ["struct", "mech", "elec"],
	"fuel": ["propellant", "o2"],
	"made": ["carbon", "iron", "nickel", "pgm", "ree"],
}
const LIMIT_GROUP_ORDER: Array[String] = ["water", "comp", "fuel", "made"]
## Otomatik tasiyici: acil degilse en az bu kadar dolu (binde) kalkar.
const AUTO_MIN_LOAD_PERMILLE := 500


static func limit_group(rid: String) -> String:
	if _group_of.is_empty():
		for g in LIMIT_GROUP_ORDER:
			for r in LIMIT_GROUPS[g]:
				_group_of[r] = g
	return _group_of.get(rid, "")


static var _group_of: Dictionary = {}     ## kaynak -> grup (LIMIT_GROUPS'un tersi)


## Kaynagin gecerli siniri: kendi siniri, yoksa grubununki; yoksa [].
func lim(rid: String) -> Array:
	var L := lims()
	var k := "r:" + rid
	if L.has(k):
		return L[k]
	var g := limit_group(rid)
	if g != "" and L.has(g):
		return L[g]
	return []


func has_lim(rid: String) -> bool:
	var L := lims()
	return L.has("r:" + rid) or L.has(limit_group(rid))


## Gecerli sinir sozlugu: Safak ve ayri ayarli asteroit kendi, digerleri ortak.
func lims() -> Dictionary:
	if _world == null or limits_own:
		return limits
	return world().outpost_limits


func lim_lo_amt(rid: String) -> int:
	var l := lim(rid)
	return 0 if l.is_empty() else capacity_of(rid) * int(l[0]) / 100


func lim_hi_amt(rid: String) -> int:
	var l := lim(rid)
	return capacity_of(rid) if l.is_empty() else capacity_of(rid) * int(l[1]) / 100


func _lim_lo(rid: String) -> int:
	var l := lim(rid)
	return 0 if l.is_empty() else int(l[0])


func _lim_hi(rid: String) -> int:
	var l := lim(rid)
	return 100 if l.is_empty() else int(l[1])


## key: grup ("water", "comp", ...) ya da "r:<kaynak>". clear: o siniri kaldirir
## (kaynak siniri kalkinca grubunki gecer).
## req: Safak'in "madenden iste" cizgisi: 0 = kapali, yoksa lo..100 (satis
## cizgisinin ustune cikabilir); -1 = verilmedi.
func _do_set_limit(key: String, lo: int, hi: int, clear: bool, shared := false, req := -1) -> bool:
	if shared and _world != null:
		return false
	var L := outpost_limits if shared else limits
	if key.begins_with("r:"):
		if limit_group(key.substr(2)) == "":
			return false
	elif not LIMIT_GROUPS.has(key):
		return false
	if clear:
		if not L.has(key):
			return false
		L.erase(key)
		return true
	if lo < 0 or hi > 100 or lo > hi:
		return false
	if req > 0 and (req < lo or req > 100):
		return false
	L[key] = [lo, hi] if req < 0 or shared or _world != null else [lo, hi, req]
	return true


## Asteroite ayri sinir: acilinca ortak sinirlar kopyalanir (oradan
## degistirilir); kapaninca kendi sinirlari silinir, ortaklar gecer.
func _do_own_limits(on: bool) -> bool:
	if _world == null or limits_own == on:
		return false
	limits_own = on
	limits = world().outpost_limits.duplicate(true) if on else {}
	return true


## Ekranda gosterilecek sinir: konmussa o, yoksa eski ayarlardan turetilen.
func limit_shown(rid: String) -> Array:
	if has_lim(rid):
		return lim(rid)
	var cap := capacity_of(rid)
	if FLUIDS.has(rid):
		return [fluid_buy_pct(rid) if fluid_auto_buy(rid) else 0,
			fluid_sell_pct(rid) if (_world != null or fluid_auto_sell(rid)) else 100]
	if COMPONENTS.has(rid):
		return [comp_buy_pct if auto_comp_buy else 0, comp_sell_pct if (_world == null and auto_comp_sell) else 100]
	var lo := 0
	var hi := 100
	if cap > 0:
		if rid == "water" and _world == null and auto_water:
			lo = AUTO_WATER_PCT
		elif rule_min(rid) > 0:
			lo = mini(100, rule_min(rid) * 100 / cap)
		if _world == null and sell_rules.has(rid):
			hi = mini(100, int(sell_rules[rid]) * 100 / cap)
		elif rule_max(rid) >= 0:
			hi = mini(100, rule_max(rid) * 100 / cap)
	return [mini(lo, hi), hi]


## Grubun gosterilecek ortak siniri: konmussa o, yoksa depolu ilk kaynaginki.
func group_shown(g: String) -> Array:
	var L := lims()
	if L.has(g):
		return L[g]
	for rid in LIMIT_GROUPS.get(g, []):
		if capacity_of(String(rid)) > 0 and not L.has("r:" + String(rid)):
			return limit_shown(String(rid))
	return [0, 100]


## Kalkista ya da sinir konunca bir kez: sinirsiz kaynaklar icin.
func _lim_selling() -> bool:
	for k in limits.keys():
		if int((limits[k] as Array)[1]) < 100:
			return true
	return false


## Asteroitlerin Safak'tan istedigi (dunyada): en azin altinda kalan pay,
## yoldaki kapsul ve gemiler dahil.
func outpost_demand(rid: String) -> int:
	var n := 0
	for o in world().outposts:
		if not o.has_lim(rid) or o.capacity_of(rid) <= 0:
			continue
		n += maxi(0, o.lim_lo_amt(rid) - o.amount_of(rid) - o.incoming_of(rid) - incoming(o.station_id, rid))
	return n


## Madenlerden gelen ama Safak'in deposuna sigmayan kaynaklar: bosaltamayan
## gemi, depodan buyuk yuk ya da dolmak uzere olan maden deposunun yarisi
## kadar bile yer kalmamasi.
func mine_store_short() -> Array[String]:
	var out: Array[String] = []
	if _world != null or outposts.is_empty():
		return out
	for rid in content.resource_order:
		var cap := capacity_of(rid)
		if cap <= 0:
			continue
		var stuck := false
		for sh in ships:
			if sh.at == 0 and sh.stall == ShipStall.NO_SPACE and int(sh.cargo.get(rid, 0)) > 0 \
					and sh.state != ShipState.TRANSIT:
				stuck = true
		var coming := incoming(0, rid)
		var room := cap - amount_of(rid) - coming - incoming_of(rid)
		if not stuck and coming <= cap and req_pct(rid) > 0 and _can_haul(content.get_resource(rid).cargo):
			for o in outposts:
				var oc: int = o.capacity_of(rid)
				if oc > 0 and o.amount_of(rid) * 10 >= oc * 9 and room < oc / 2 and (o.gives(rid) or o.rule_max(rid) >= 0):
					stuck = true
		if stuck or coming > cap:
			out.append(rid)
	return out


## Bu kargo sinifini tasiyabilen, gorevli (otomatik ya da tahsisli) tasiyici var mi?
func _can_haul(cls: String) -> bool:
	for sh in world().ships:
		if not is_hauler(sh) or sh.slipway != 0 or sh.state < ShipState.READY:
			continue
		if not sh.auto and sh.routes.is_empty():
			continue
		var sd := ship_def(sh)
		if int(sd.cargo_caps.get(cls, 0)) + int(sd.cargo_caps.get("general", 0)) > 0:
			return true
	return false


## Otomatik alimin kaydi (son 30 gun gosterilir).
func _note_auto() -> void:
	if _world == null and not orders.is_empty():
		auto_log.append([tick, orders.back().cost])


func auto_spent() -> int:
	var n := 0
	for e in world().auto_log:
		n += int(e[1])
	return n


func _prune_auto_log() -> void:
	var since := tick - Fixed.TICKS_PER_HOUR * 24 * 30
	while not auto_log.is_empty() and int(auto_log[0][0]) < since:
		auto_log.pop_front()


## Bir istasyonun hattinda tasinmasi gereken ama tasiyacak gemisi olmayanlar:
## { "need": bool (tasinacak bir sey var), "no_ship": [kaynak...] }.
func haul_gaps(sid: int) -> Dictionary:
	var st := get_station(sid)
	var home := world()
	var out := { "need": false, "no_ship": [] }
	if st == null or sid == 0:
		return out
	var plan := transfer_plan(home, st)
	var back := transfer_plan(st, home)
	for rid in content.resource_order:
		if not plan.has(rid) and not back.has(rid):
			continue
		out["need"] = true
		if not _can_haul(content.get_resource(rid).cargo):
			out["no_ship"].append(rid)
	return out


## Istasyon emirlerini otomatik uygula: tahsis ve sabit manifesto birakilir,
## gemi her seferde en acil istasyona gider.
func _do_auto_haul(ship_id: int, on: bool) -> bool:
	var sh := get_ship(ship_id)
	if _world != null or sh == null or not is_hauler(sh) or sh.auto == on:
		return false
	sh.auto = on
	sh.routes = []
	sh.next_route = 0
	sh.manifest = false
	if sh.state != ShipState.TRANSIT and sh.at == 0 and sh.phase != ShipPhase.UNLOAD:
		sh.leg = 0
	if sh.state == ShipState.READY:
		_leave_slipway(sh)
	return true


## Otomatik tasiyicinin bu istasyonla seferinin degeri (0 = gitmez): gidis ve
## donus yukunun payload'u; diger gemilerin ustlendigi duser. Acil degilse
## (asteroitte stok en azin yarisinin altinda ya da depo %90 dolu degilse)
## gemi en az yari dolu kalkmali.
func _auto_leg_score(sh: Ship, sid: int) -> int:
	var st := get_station(sid)
	var home := world()
	var sd := ship_def(sh)
	var out := transfer_plan(home, st, sh)
	var back := transfer_plan(st, home, sh)
	var claimed := 0
	for o in home.ships:
		if o == sh or not is_hauler(o) or o.slipway != 0:
			continue
		var going: bool = (o.state == ShipState.TRANSIT and o.at == sid) or \
			(o.at == 0 and o.leg == sid and o.state != ShipState.TRANSIT) or \
			(o.at == sid and o.state != ShipState.TRANSIT)
		if going:
			claimed += ship_def(o).cargo_capacity
	var out_p := mini(content.order_payload(out), hauler_payload(sd, out))
	var back_p := mini(maxi(0, content.order_payload(back) - claimed), hauler_payload(sd, back))
	if out_p + back_p <= 0:
		return 0
	var urgent := false
	for rid in out.keys():
		if st.amount_of(rid) + st.incoming_of(rid) <= st.rule_min(rid) / 2:
			urgent = true
	if back_p > 0:
		for rid in back.keys():
			if st.capacity_of(rid) > 0 and st.amount_of(rid) * 10 >= st.capacity_of(rid) * 9:
				urgent = true
	if not urgent and (out_p + back_p) * 1000 < sd.cargo_capacity * AUTO_MIN_LOAD_PERMILLE:
		return 0
	return out_p + back_p + (1 << 24 if urgent else 0)


func _pick_auto_leg(sh: Ship) -> int:
	var best := 0
	var best_score := 0
	for o in world().outposts:
		var sc := _auto_leg_score(sh, o.station_id)
		if sc > best_score:
			best_score = sc
			best = o.station_id
	return best


func _do_set_fast(ship_id: int, fast: bool) -> bool:
	var sh := get_ship(ship_id)
	if _world != null or sh == null or ship_def(sh).founds != "":
		return false
	sh.fast = fast
	return true


## Bu istasyona gelmekte olan yuk (sh haric): yoldaki, inmeyi bekleyen ve
## buraya yuklenip kalkisi bekleyen gemilerin kargosu.
func incoming(sid: int, rid: String, except: Ship = null) -> int:
	var n := 0
	for o in world().ships:
		if o == except or not o.cargo.has(rid) or o.slipway != 0:
			continue
		var coming := false
		if o.state == ShipState.TRANSIT:
			coming = o.at == sid
		elif o.at == sid:
			coming = o.phase == ShipPhase.UNLOAD
		elif o.at >= 0 and o.phase != ShipPhase.UNLOAD:
			coming = ship_dest(o) == sid
		if coming:
			n += int(o.cargo[rid])
	return n


## Kurallara gore from'dan to'ya bu sefer tasinacaklar (docs/11 L1):
## - itme: from'da en coktan fazlasi, to'da yer oldukca;
## - cekme: to'da en azdan eksigi (yoldakiler dahil), from'da en azin ustu kadar.
## Hicbir kural yoksa hicbir sey tasinmaz.
func transfer_plan(from: Sim, to: Sim, except: Ship = null) -> Dictionary:
	var ids := {}
	for rid in from.rules.keys():
		ids[rid] = true
	for rid in to.rules.keys():
		ids[rid] = true
	for k in from.lims().keys() + to.lims().keys():
		var g := String(k)
		for rid in ([g.substr(2)] if g.begins_with("r:") else LIMIT_GROUPS.get(g, [])):
			ids[rid] = true
	if to._world == null:
		for rid in REQ_DEFAULT.keys():
			ids[rid] = true
	if from._world != null:
		for rid in SELL_FUEL_FLOOR:
			ids[rid] = true
	var keys: Array = ids.keys()
	keys.sort()
	var plan := {}
	for rid in keys:
		# Yerel kaynak (regolit) cikarildigi yerde kalir.
		if content.is_local(rid):
			continue
		# Verilecek mal ya da yer yoksa plan zaten sifirdir: kurallara bakilmaz.
		var cap := to.capacity_of(rid)
		if cap <= 0 or from.amount_of(rid) <= 0 or to.amount_of(rid) >= cap:
			continue
		# Sinirli Safak: en cok satis esigidir, teslim tavani ya da gonderme
		# sebebi degildir (fazlasi satilir).
		var to_home := to._world == null and to.has_lim(rid)
		var from_home := from._world == null and from.has_lim(rid)
		var have := to.amount_of(rid) + incoming(to.station_id, rid, except)
		if to._world == null:
			have += to.incoming_of(rid)    # Dunya kapsulu de yer tutar
		var most := -1 if to_home else to.rule_max(rid)
		var top := cap if most < 0 else mini(cap, most)
		var room := maxi(0, top - have)
		if room <= 0:
			continue
		var amount := from.amount_of(rid)
		var push := 0
		var spare := -1 if from_home else from.rule_max(rid)
		if spare >= 0:
			push = mini(maxi(0, amount - spare), room)
		var need := to.rule_min(rid) - have
		if to._world == null and to.req_pct(rid) > 0:
			need = to._mine_request(rid, have)
		elif to_home:
			need = 0    # "madenden iste" kapali
		var pull := mini(maxi(0, need), maxi(0, amount - from.haul_keep(rid))) if from.gives(rid) else 0
		# Asteroitte yakit, gaz ve bilesen eksigini kapsul getirir.
		if to._world != null and to.has_lim(rid) and (FLUIDS.has(rid) or COMPONENTS.has(rid)):
			pull = 0
		var n := mini(maxi(push, pull), room)
		if n > 0:
			plan[rid] = n
	return plan


## Gemi bu istasyonla bir sefer yapmali mi (docs/11 L3: yuk yoksa beklenir)?
## Donus yukunu buraya zaten giden gemilerin bos yeri karsilamiyorsa is var.
func hauler_has_work(sh: Ship, sid: int) -> bool:
	var st := get_station(sid)
	var home := world()
	if st == null:
		return false
	if sh.manifest:
		for rid in sh.deliver.keys():
			if home.amount_of(rid) > 0 and st.capacity_of(rid) > 0:
				return true
		for rid in sh.bring:
			if st.amount_of(rid) > 0 and home.capacity_of(rid) > 0:
				return true
		return false
	if not transfer_plan(home, st, sh).is_empty():
		return true
	var back := content.order_payload(transfer_plan(st, home, sh))
	if back <= 0:
		return false
	var claimed := 0
	for o in home.ships:
		if o == sh or not is_hauler(o) or o.slipway != 0:
			continue
		var going: bool = (o.state == ShipState.TRANSIT and o.at == sid) or \
			(o.at == 0 and o.leg == sid and o.state != ShipState.TRANSIT) or \
			(o.at == sid and o.state != ShipState.TRANSIT)
		if going:
			claimed += ship_def(o).cargo_capacity
	return back > claimed


## Istasyonun gunluk net uretimi (nominal; docs/11 L6): kurulu ve acik
## surecli modullerin cevrim basina cikti/girdisi gune olceklenir. Durmalar
## sayilmaz: danisman "tasinmazsa ne olur"u sorar; dolu depo uretimi durdurur.
func nominal_flow() -> Dictionary:
	var day := Fixed.TICKS_PER_HOUR * 24
	var flow := {}
	for m in modules:
		if not m.is_built() or not m.enabled:
			continue
		var p := proc_of(m, false)
		if p == null:
			continue
		var cyc := maxi(p.cycle_ticks, 1)
		var outs := _outputs_of(p, m.def_id)
		for rid in outs.keys():
			flow[rid] = int(flow.get(rid, 0)) + int(outs[rid]) * day / cyc
		for rid in p.inputs.keys():
			flow[rid] = int(flow.get(rid, 0)) - int(p.inputs[rid]) * day / cyc
	return flow


## Bir gidis-donus: yesilde kalkan gemi donus penceresine az bekler (docs/10
## §2.2); yolculuk periyottan uzunsa sonraki pencereler.
func round_trip_ticks(t: ContentDb.NeaTarget) -> int:
	return t.period * maxi(1, Fixed.div_ceil(2 * t.transit_eco, maxi(t.period, 1)))


## Geminin bu kaynaklar icin kullanabilecegi yer (payload birimi): kaynaklarin
## siniflarinin tanklari + genel ambar.
func hauler_payload(sd: ContentDb.ShipDef, items: Dictionary) -> int:
	var classes := {}
	for rid in items.keys():
		var r := content.get_resource(String(rid))
		if r != null:
			classes[r.cargo] = true
	if classes.is_empty():
		return 0
	var n := int(sd.cargo_caps.get("general", 0))
	for c in classes.keys():
		n += int(sd.cargo_caps.get(c, 0))
	return mini(n, sd.cargo_capacity)


## Bosta tasiyicilar: tahsisi yok, kizakta degil (id sirasinda).
func idle_haulers() -> Array:
	var out: Array = []
	for sh in world().ships:
		if is_hauler(sh) and sh.routes.is_empty() and not sh.auto and sh.slipway == 0 and sh.state >= ShipState.READY:
			out.append(sh)
	return out


## Danisman (docs/11 L6): Safak <-> istasyon hattinda kurallarin gerektirdigi
## gunluk tasima (uretim hizindan) ile tahsisli filonun kapasitesini karsilastirir.
## Kural tabanli ve deterministik; oneriyi oyuncu "Uygula" ile tahsise cevirir.
##   back/out: kaynak -> gunluk miktar (donus: Safak'a; gidis: istasyona)
##   need_*, cap_*: gunluk payload birimi; ships: tahsisli gemi id'leri
##   full_ticks/full_rid: tasima yetmezse istasyonda deponun dolmasina kalan
##   empty_ticks/empty_rid: gidis yetmezse istasyonda stokun bitmesine kalan
##   apply: Uygula'nin tahsis edecegi bosta gemiler; extra: yine eksik kalirsa
##   gereken hazir tanker sayisi; classes: yukun kargo siniflari
##   unruled: [kaynak, tick] kurali olmayan, uretilip dolacak depolar
func advice(sid: int) -> Dictionary:
	var st := get_station(sid)
	var home := world()
	if st == null or sid == 0:
		return {}
	var t := content.get_target(st.site)
	var day := Fixed.TICKS_PER_HOUR * 24
	var flow := st.nominal_flow()
	var hflow := home.nominal_flow()
	var ids := {}
	for rid in flow.keys():
		ids[rid] = true
	var keys: Array = ids.keys()
	keys.sort()
	var back := {}
	var out := {}
	var unruled: Array = []
	for rid in keys:
		if content.is_local(rid):
			continue    # tasinmaz: danismanin isi degil
		var f := int(flow[rid])
		if f > 0 and st.rule_max(rid) >= 0:
			back[rid] = f
		elif f > 0 and home.rule_min(rid) > 0 and int(hflow.get(rid, 0)) < 0:
			back[rid] = mini(f, -int(hflow.get(rid, 0)))
		elif f < 0 and st.rule_min(rid) > 0:
			out[rid] = -f
		elif f > 0 and not st.rules.has(rid) and st.capacity_of(rid) > st.amount_of(rid):
			unruled.append([rid, (st.capacity_of(rid) - st.amount_of(rid)) * day / f])
	var a := {
		"back": back, "out": out,
		"need_back": content.order_payload(back), "need_out": content.order_payload(out),
		"cap_back": 0, "cap_out": 0, "ships": [], "round_trip": round_trip_ticks(t),
		"full_ticks": -1, "full_rid": "", "empty_ticks": -1, "empty_rid": "",
		"apply": [], "extra": 0, "classes": [], "unruled": unruled,
	}
	var rt: int = a["round_trip"]
	for sh in home.ships:
		if is_hauler(sh) and sh.routes.has(sid):
			a["ships"].append(sh.id)
			a["cap_back"] += hauler_payload(ship_def(sh), back) * day / (rt * sh.routes.size())
			a["cap_out"] += hauler_payload(ship_def(sh), out) * day / (rt * sh.routes.size())
	# Yetmezlik: tasinamayan pay depoda birikir (ya da stok erir).
	if a["cap_back"] < a["need_back"]:
		for rid in back.keys():
			var fill: int = int(back[rid]) * (a["need_back"] - a["cap_back"]) / maxi(a["need_back"], 1)
			if fill > 0:
				var n: int = maxi(0, st.capacity_of(rid) - st.amount_of(rid)) * day / fill
				if a["full_ticks"] < 0 or n < a["full_ticks"]:
					a["full_ticks"] = n
					a["full_rid"] = rid
	if a["cap_out"] < a["need_out"]:
		for rid in out.keys():
			var drain: int = int(out[rid]) * (a["need_out"] - a["cap_out"]) / maxi(a["need_out"], 1)
			if drain > 0:
				var n: int = st.amount_of(rid) * day / drain
				if a["empty_ticks"] < 0 or n < a["empty_ticks"]:
					a["empty_ticks"] = n
					a["empty_rid"] = rid
	# Oneri: once bosta gemiler, yetmezse kac hazir tanker gerektigi.
	var cb: int = a["cap_back"]
	var co: int = a["cap_out"]
	for sh in idle_haulers():
		if cb >= a["need_back"] and co >= a["need_out"]:
			break
		var sd := ship_def(sh)
		var gb := hauler_payload(sd, back) * day / rt
		var go := hauler_payload(sd, out) * day / rt
		if (cb < a["need_back"] and gb > 0) or (co < a["need_out"] and go > 0):
			a["apply"].append(sh.id)
			cb += gb
			co += go
	var tk := content.get_ship("tanker")
	if tk != null and (cb < a["need_back"] or co < a["need_out"]):
		var rb := hauler_payload(tk, back) * day / rt
		var ro := hauler_payload(tk, out) * day / rt
		var nb := 0 if cb >= a["need_back"] or rb <= 0 else Fixed.div_ceil(a["need_back"] - cb, rb)
		var no := 0 if co >= a["need_out"] or ro <= 0 else Fixed.div_ceil(a["need_out"] - co, ro)
		a["extra"] = maxi(nb, no)
	var cls := {}
	for rid in back.keys() + out.keys():
		cls[content.get_resource(String(rid)).cargo] = true
	var cl: Array = cls.keys()
	cl.sort()
	a["classes"] = cl
	return a


## Danismanin onerisini uygular: bosta gemileri bu istasyona tahsis eder.
func _do_advisor_apply() -> bool:
	if _world == null:
		return false
	var w := world()
	var a := w.advice(station_id)
	var ok := false
	for id in a.get("apply", []):
		ok = w._do_allocate(int(id), station_id, true) or ok
	return ok


## Safak'ta siradaki seferi secer: tahsisler sirayla, isi olmayan atlanir.
func _pick_leg(sh: Ship) -> int:
	if sh.auto:
		return _pick_auto_leg(sh)
	var n := sh.routes.size()
	for k in n:
		var i := (sh.next_route + k) % n
		var sid := int(sh.routes[i])
		if hauler_has_work(sh, sid):
			sh.next_route = (i + 1) % n
			return sid
	return 0


## Siradaki kalkis pencere beklemeden, hizli ve pahali olur.
func _do_hurry(ship_id: int) -> bool:
	var sh := get_ship(ship_id)
	if _world != null or sh == null or sh.state < ShipState.DOCKING or sh.state == ShipState.TRANSIT:
		return false
	sh.hurry = true
	return true


## Testler ve araclar icin: bir gemiyi Dunya'dan Safak'a yola cikarir (bedelsiz,
## tanki dolu). Oyuncu eylemi DEGILDIR; oyunda gemiler kizakta insa edilir.
func spawn_ship_from_earth(def_id: String) -> Ship:
	var sd := content.get_ship(def_id)
	if _world != null or sd == null:
		return null
	var sh := Ship.new()
	sh.id = _next_ship_id
	_next_ship_id += 1
	sh.def_id = def_id
	sh.at = 0
	sh.from_station = 0
	sh.depart_tick = tick
	sh.arrive_tick = tick + _earth_transit()
	sh.state = ShipState.TRANSIT
	sh.phase = ShipPhase.UNLOAD
	sh.fuel = sd.fuel_capacity
	ships.append(sh)
	return sh


## Murettebatli gemiyi gorevden alir (gemi hizmet disi):
## yalnizca Safak'tayken ve kargosu bosken. Bedel iade edilmez.
func _do_dismiss_ship(ship_id: int) -> bool:
	var sh := get_ship(ship_id)
	if _world != null or sh == null or ship_def(sh).crew <= 0:
		return false
	if sh.at != 0 or sh.slipway != 0 or sh.state == ShipState.TRANSIT or not sh.cargo.is_empty():
		return false
	ships.erase(sh)
	return true


## Gemi bir Gemi Limani'na yanasik mi (docs/11 G9)?
func ship_in_port(sh: Ship) -> bool:
	if sh.state != ShipState.BERTHED or sh.berth == 0 or sh.at < 0:
		return false
	var st := get_station(sh.at)
	if st == null:
		return false
	var m := st.get_module(sh.berth)
	return m != null and content.get_module(m.def_id).port_area > 0


## Robot istasyonunda bir robot uretir: fatura bu istasyonun deposundan,
## bos yuva olmali (docs/12 W11).
func _do_build_robot() -> bool:
	if robots_built >= robot_slots():
		return false
	var bill := content.scenario.robot_cost
	for rid in bill.keys():
		if amount_of(rid) < int(bill[rid]):
			return false
	for rid in bill.keys():
		store[rid] = amount_of(rid) - int(bill[rid])
	robots_built += 1
	return true


## Uretilmis bir robotu soker: yapi taslari depoya doner (yer yoksa fazlasi
## bir sonraki adimda depo sinirina takilir).
func _do_scrap_robot() -> bool:
	if robots_built <= 0:
		return false
	robots_built -= 1
	var bill := content.scenario.robot_cost
	for rid in bill.keys():
		store[rid] = amount_of(rid) + int(bill[rid])
	return true


## Robot siparisi: count > 0 sıraya ekler (bos yuva kadar), < 0 geri alir.
func _do_queue_robot(count: int) -> bool:
	if count == 0 or robots_queued + count < 0:
		return false
	if count > 0 and robots_built + robots_queued + count > robot_slots():
		return false
	robots_queued += count
	return true


## Sıradaki robotlarin toplam faturasi.
func robot_bill() -> Dictionary:
	var bill := {}
	if robots_queued <= 0:
		return bill
	for rid in content.scenario.robot_cost.keys():
		bill[rid] = int(content.scenario.robot_cost[rid]) * robots_queued
	return bill


## Kalici ekip getirir: yasam biriminde yer olmali (yoldakiler dahil). Ekip
## Dunya'dan gelir; asteroite ayrica yolculuk suresi eklenir (docs/12 §2.4).
func _do_hire_crew(count: int) -> bool:
	if count <= 0 or crew + crew_on_way() + count > crew_capacity():
		return false
	var cost := count * content.scenario.crew_hire_credits
	if cost > world().spendable():
		return false
	world().credits -= cost
	_book("hire", -cost)
	var t := content.get_target(site)
	var travel := _earth_transit() + (t.transit_eco if t != null else 0)
	crew_incoming.append({ "n": count, "arrive": tick + travel })
	return true


## Kalici ekipten kisi gonderir (Dunya'ya doner, maas durur).
func _do_dismiss_crew(count: int) -> bool:
	if count <= 0 or count > crew:
		return false
	crew -= count
	return true


func _earth_transit() -> int:
	return content.scenario.earth_transit_ticks


func _leave_slipway(sh: Ship) -> void:
	sh.slipway = 0
	sh.state = ShipState.DOCKING
	sh.phase = ShipPhase.LOAD


func _clean_items(raw: Variant) -> Dictionary:
	var out := {}
	if not (raw is Dictionary):
		return out
	var keys: Array = (raw as Dictionary).keys()
	keys.sort()
	for k in keys:
		var amount := int((raw as Dictionary)[k])
		if amount > 0 and content.get_resource(String(k)) != null and not content.is_local(String(k)):
			out[String(k)] = amount
	return out


## Gemilerin bir tick'i: insaat, yolculuk, duraktaki isler. Istasyonlar
## adimlarini attiktan sonra, gemi id sirasinda.
func _step_ships() -> void:
	for sh in ships:
		if sh.fuel_order > 0 and tick >= sh.fuel_order_tick and sh.state != ShipState.TRANSIT:
			_deliver_ship_fuel(sh)
		match sh.state:
			ShipState.AWAITING, ShipState.BUILDING:
				_ship_build(sh)
			ShipState.READY:
				sh.stall = ShipStall.NO_ROUTE
			ShipState.TRANSIT:
				if tick < sh.arrive_tick:
					continue
				if sh.at < 0 and is_research_ship(sh):
					# Hedefte: yorungede kalir, aletleriyle calisir.
					sh.state = ShipState.WAITING
					sh.phase = ShipPhase.READY
					sh.stall = ShipStall.NONE
				elif sh.at < 0:
					_found_outpost(sh)
				else:
					sh.state = ShipState.DOCKING
					sh.phase = ShipPhase.UNLOAD
					if sh.recall:
						sh.recall = false
						sh.target = ""
						sh.fast = false
			_:
				if sh.at < 0:
					# Hedefteki arastirma gemisi: isi bitince (anomali cozuldu)
					# kendiliginden, yoksa cagrilinca donus penceresini bekler.
					if _survey_done(sh):
						sh.recall = true
					if sh.recall:
						_ship_try_depart(sh, 0)
					else:
						sh.stall = ShipStall.NONE
				else:
					_ship_at_station(sh)


func _ship_build(sh: Ship) -> void:
	var st := get_station(sh.at)
	if sh.state == ShipState.AWAITING:
		# Yapi taslari elde oldukca kizaga tasinir (depoda yer acilir).
		var cost := ship_bill(sh)
		var ok := true
		for rid in cost.keys():
			var need := int(cost[rid]) - int(sh.staged.get(rid, 0))
			var n := mini(need, st.amount_of(rid))
			if n > 0:
				st.store[rid] = st.amount_of(rid) - n
				sh.staged[rid] = int(sh.staged.get(rid, 0)) + n
			if need - n > 0:
				ok = false
		if not ok:
			return
		# Bedel kuculduyse (tasarim degisti) fazlasi depoya doner.
		for rid in sh.staged.keys():
			var extra := int(sh.staged[rid]) - int(cost.get(rid, 0))
			if extra > 0:
				st.store[rid] = st.amount_of(rid) + extra
		sh.staged = {}
		sh.state = ShipState.BUILDING
	# Insaatin kendisi kizagin istasyonunun is havuzundan ilerler (Post.run).
	if sh.state == ShipState.BUILDING and sh.progress >= ship_work(sh):
		_ship_built(sh)


## Geminin siradaki hedefi: istasyon id'si; -1 = yeni istasyon (cekirdek
## gemisi); -2 = rota yok.
func ship_dest(sh: Ship) -> int:
	var sd := ship_def(sh)
	if sd.id == "research_ship":
		# Arastirma gemisi: -1 = hedef aday, 0 = eve donus.
		if sh.at != 0:
			return 0 if sh.recall else -2
		return -1 if (sh.target != "" and not sh.recall) else -2
	# Kollu gemi adayina gider (docs/11 G12); kabinliyse de (G13).
	if sd.founds != "" and sh.target != "" and not sh.recall:
		return -1
	if sd.crew > 0:
		# Is gemisi rotadaki istasyona gider ve orada kalip calisir; asteroitler
		# arasinda hep Safak uzerinden (docs/11 F10).
		if sh.route != 0 and get_station(sh.route) == null:
			return -2
		if sh.at == sh.route:
			return -2
		return 0 if (sh.at != 0 and sh.route != 0) else sh.route
	if sd.founds != "":
		# Kurdugu istasyonda kalir; geri cagrilinca Safak'a doner.
		return 0 if (sh.recall and sh.at > 0) else -2
	# Tasiyici (docs/11 L2): asteroitten hep Safak'a doner; Safak'tan secilen
	# sefere gider (hep Safak uzerinden, F10).
	if sh.at > 0:
		return 0
	return sh.leg if (sh.leg != 0 and get_station(sh.leg) != null) else -2


## Bacagin takvimi: asteroit ucunun adayi.
func ship_leg_target(sh: Ship) -> ContentDb.NeaTarget:
	var dest := ship_dest(sh)
	if dest == -1 or (is_research_ship(sh) and sh.at < 0):
		return content.get_target(sh.target)
	if dest == -2:
		return null
	var far := get_station(sh.at if dest == 0 else dest)
	return null if far == null else content.get_target(far.site)


## Safak'tan kalkmadan once tankta olmasi gereken yakit: yesil penceredeki
## bacak (tanker icin gidis-donus; asteroitte yakit uretimi olmayabilir).
func ship_reserve(sh: Ship) -> int:
	var t := ship_leg_target(sh)
	var sd := ship_def(sh)
	if t == null:
		return 0
	var dv := t.fast_dv_at(ship_leg_tick(sh)) if (sh.fast or sh.hurry) else \
		t.dv_min + t.dv_span * t.green_half() * 2 / t.period
	# Istasyon kurmaya giden kollu gemi gidis ve donus yakitini, donusun %50
	# fazlasiyla birlikte yaninda getirir: pencere disinda da geri donebilsin.
	if sd.founds != "" and ship_dest(sh) == -1:
		return mini(ship_fuel_for(sh, dv) * 5 / 2, sd.fuel_capacity)
	return mini(ship_fuel_for(sh, dv) * 2, sd.fuel_capacity)


## Bacagin takvimdeki ani. Donus bacaginin (asteroitten Safak'a) penceresi
## gidisinkinden yarim periyot kaymistir: yesilde kalkan gemi varinca az
## bekler ve bir sonraki gidis penceresine Safak'ta olur (docs/10 §2.2).
func ship_leg_tick(sh: Ship) -> int:
	var t := ship_leg_target(sh)
	if t == null or ship_dest(sh) != 0:
		return tick
	return tick + t.period / 2


## Bu tick kalkilirsa gereken yakit.
func ship_leg_fuel(sh: Ship, fast: bool) -> int:
	var t := ship_leg_target(sh)
	if t == null:
		return 0
	var at := ship_leg_tick(sh)
	return ship_fuel_for(sh, t.fast_dv_at(at) if fast else t.dv_at(at))


## Geminin bu delta-v icin yakiti: aletlerin kutlesi ve motor verimi dahil.
func ship_fuel_for(sh: Ship, dv: int) -> int:
	return Fixed.div_ceil(ship_def(sh).fuel_for(dv) * effect_pm("ship_fuel", "*"), 1000)


## Gemi modelinin (aletsiz) yakiti, motor verimi dahil: harita tahmini icin.
func def_fuel_for(sd: ContentDb.ShipDef, dv: int) -> int:
	return Fixed.div_ceil(sd.fuel_for(dv) * effect_pm("ship_fuel", "*"), 1000)


## Arastirma gemisinin hedefteki isi bitti mi: oradaki anomali cozuldu.
## Anomalisi olmayan adaya yollanan gemi geri cagrilana kadar kalir.
func _survey_done(sh: Ship) -> bool:
	var a := content.anomaly_at(sh.target)
	return a != null and anomaly_solved(a.id)


## Cekirdek gemisinin asteroitteki isi bitti mi: ambari bosaldi, istasyonda
## kurulmamis modul kalmadi ve donus yakiti var (gemide + istasyonda). Yakit
## yoksa limanda kalir; geri cagrilirsa eskisi gibi yakit bekler.
func _founding_done(sh: Ship, st: Sim) -> bool:
	if sh.at <= 0 or sh.recall or ship_def(sh).crew > 0 or not sh.cargo.is_empty():
		return false
	for m in st.modules:
		if not m.is_built():
			return false
	var t := content.get_target(st.site)
	if t == null:
		return false
	var fuel := ship_def(sh).fuel
	return sh.fuel + st.amount_of(fuel) * (1000 - REFUEL_KEEP_PERMILLE) / 1000 \
		>= ship_fuel_for(sh, t.dv_min + t.dv_span * t.green_half() * 2 / t.period)


func _ship_at_station(sh: Ship) -> void:
	var st := get_station(sh.at)
	if st == null:
		return
	var sd := ship_def(sh)
	var dest := ship_dest(sh)
	var home := sh.at == 0
	var worker := sd.crew > 0
	var founder := sd.founds != ""
	var hauler := is_hauler(sh)
	# Safak'ta isi olmayan gemi (cekirdek, arastirma, bos tasiyici): yakitini
	# alir, limani bosaltir, park eder. Is cikinca yeniden yanasir. Is gemisi
	# Safak'ta calisir, limanda kalir.
	var parks := home and not worker
	if hauler and home and sh.leg == 0 and sh.phase != ShipPhase.UNLOAD:
		sh.leg = _pick_leg(sh)
		dest = ship_dest(sh)
		# Park etmis tasiyiciya is cikti: yuklemek icin limana doner.
		if dest != -2 and sh.phase == ShipPhase.READY:
			sh.phase = ShipPhase.LOAD
	if dest == -2 and sh.phase != ShipPhase.UNLOAD:
		# Is gemisi hedefinde: yorungede kalir ve calisir. Kollu gemi de
		# istasyonda kalir; kolu orada calisir (docs/11 G11).
		sh.stall = ShipStall.NONE if (worker or founder) else ShipStall.NO_ROUTE
		if hauler and (sh.auto or not sh.routes.is_empty()):
			sh.stall = ShipStall.NO_WORK
		if parks:
			if sh.state == ShipState.BERTHED:
				_ship_refuel(sh, st)
			sh.phase = ShipPhase.READY
			_ship_undock(sh)
			return
		if founder:
			_ship_settle(sh, st)
		_ship_release(sh, st)
		return
	# Safak'ta yukleme bitince yakit eksikse yeniden yanasilir.
	if home and sh.phase == ShipPhase.READY and sh.fuel < ship_reserve(sh) \
			and sh.fuel < sd.fuel_capacity and st.amount_of(sd.fuel) > 0:
		sh.phase = ShipPhase.LOAD
	var wants_berth := sh.phase != ShipPhase.READY
	if wants_berth and sh.state != ShipState.BERTHED:
		var b := st._find_free_berth(st._occupied_berths(), true)
		if b == 0:
			b = st._yield_port(sh)
		if b == 0:
			sh.state = ShipState.DOCKING
			sh.stall = ShipStall.NO_BERTH
			return
		sh.berth = b
		sh.state = ShipState.BERTHED
	# Isi biten gemi limanda kalir (G9); yukleme her tick yinelenmesin.
	if sh.state == ShipState.BERTHED and wants_berth:
		if sh.phase == ShipPhase.UNLOAD:
			# Safak'ta kargo tamamen inmeden kalkilmaz: tanker yuzen depo gibi
			# yer acildikca bosaltir. Asteroitte sigmayan kalir, geri doner.
			if _ship_unload(sh, st) and home:
				sh.stall = ShipStall.NO_SPACE
				return
			sh.phase = ShipPhase.LOAD
			if dest == -2:
				if worker or parks:
					# Varan is gemisi yakit alir, iskeleyi birakir, isine baslar.
					_ship_refuel(sh, st)
				if worker or founder:
					sh.phase = ShipPhase.READY
					sh.stall = ShipStall.NONE
					if parks:
						_ship_undock(sh)
						return
					if founder:
						_ship_settle(sh, st)
					_ship_release(sh, st)
				return
		var loaded := _ship_load(sh, st, dest)
		_ship_refuel(sh, st)
		if home:
			if sh.fuel < ship_reserve(sh) and sh.fuel < sd.fuel_capacity:
				sh.stall = ShipStall.NO_FUEL
				return
			loaded = true
		# Yuku ve yakiti tamam olan gemi limani birakir, istasyonun yakininda
		# park eder; pencereyi orada bekler. Asteroitte yuk tamamlanana kadar
		# (ambar dolana ya da istenen kalmayana kadar) limanda yuklemeye devam eder.
		if loaded:
			sh.phase = ShipPhase.READY
			if not _ship_leaves_now(sh):
				_ship_undock(sh)
	_ship_try_depart(sh, dest)


## Gemi bu tick kalkacak mi (pencere acik ya da hizli rota): kalkacaksa
## park etmeye gerek yok, dogrudan limandan cikar.
func _ship_leaves_now(sh: Ship) -> bool:
	var t := ship_leg_target(sh)
	if t == null:
		return false
	if sh.hurry or (sh.fast and sh.fuel >= ship_leg_fuel(sh, true)):
		return true
	return t.is_green(ship_leg_tick(sh))


func _ship_try_depart(sh: Ship, dest: int) -> void:
	var t := ship_leg_target(sh)
	if t == null:
		sh.stall = ShipStall.NO_ROUTE
		return
	var go_fast := sh.hurry or sh.fast
	# "Hep hizli" rota yakit hizliya yetmiyorsa takilmaz: yesil pencerede
	# ekonomik kalkar. "Hemen kalk" (hurry) ise yakit gelene kadar bekler.
	if go_fast and not sh.hurry and sh.fuel < ship_leg_fuel(sh, true):
		go_fast = false
	if not go_fast and not t.is_green(ship_leg_tick(sh)):
		sh.stall = ShipStall.WINDOW
		return
	var need := ship_leg_fuel(sh, go_fast)
	# Yakit biraz eksikse beklemez: eldekiyle daha yavas gider (sure
	# gereken/olan oraninda uzar). Yarisindan azsa takilir (acil yakit).
	if sh.fuel * 1000 < need * SHIP_MIN_FUEL_PERMILLE:
		sh.stall = ShipStall.NO_FUEL
		if sh.state != ShipState.BERTHED:
			sh.phase = ShipPhase.LOAD
		return
	var burn := mini(need, sh.fuel)
	sh.fuel -= burn
	sh.leg_fuel = burn
	_ship_undock(sh)
	if dest == 0:
		sh.leg = 0
	sh.from_station = sh.at
	sh.at = dest
	sh.depart_tick = tick
	var trip := t.transit_fast() if go_fast else t.transit_eco
	if burn < need:
		trip = Fixed.div_ceil(trip * need, maxi(burn, 1))
	sh.arrive_tick = tick + trip
	sh.state = ShipState.TRANSIT
	sh.stall = ShipStall.NONE
	sh.hurry = false
	sh.phase = ShipPhase.UNLOAD


## Isini bitiren gemi dok agzini birakir; limandaysa (docs/11 G9) kalkana
## kadar limanda kalir: liman yalniz gemilerindir, siparisleri bekletmez.
func _ship_release(sh: Ship, st: Sim) -> void:
	if sh.state == ShipState.BERTHED and sh.berth != 0:
		var m := st.get_module(sh.berth)
		if m != null and content.get_module(m.def_id).port_area > 0:
			return
	_ship_undock(sh)


func _ship_undock(sh: Ship) -> void:
	sh.berth = 0
	if sh.state == ShipState.BERTHED or sh.state == ShipState.DOCKING:
		sh.state = ShipState.WAITING


## Kargoyu istasyona indirir; sigmayan kalir. Yer acilmasi beklenebilecek
## (istasyonda deposu olan) kargo kaldiysa true. Deposu hic olmayan kaynak
## gemide kalir ve gemiyi tutmaz: yoksa gemi sonsuza dek bekler.
func _ship_unload(sh: Ship, st: Sim) -> bool:
	var keys: Array = sh.cargo.keys()
	keys.sort()
	for rid in keys:
		var amount := int(sh.cargo[rid])
		var n := mini(amount, maxi(st.capacity_of(rid) - st.amount_of(rid), 0))
		if n <= 0:
			continue
		st.store[rid] = st.amount_of(rid) + n
		sh.cargo[rid] = amount - n
		if rid == "water" and st._world == null and is_hauler(sh):
			st.mine_water = true
	var waiting := false
	for rid in keys:
		if int(sh.cargo[rid]) <= 0:
			sh.cargo.erase(rid)
		elif st.capacity_of(rid) > 0:
			waiting = true
	return waiting


## Yukleme: disari giderken "goturulecekler" (sefer basina tavan), eve donerken
## "getirilecekler" (yer oldukca). Kargo hacmi payload birimiyle sinirlidir.
## Yukleme tamamsa (istenen hepsi alindi ya da ambar dolu) true.
func _ship_load(sh: Ship, st: Sim, dest: int) -> bool:
	var done := true
	var sd := ship_def(sh)
	var plan := {}
	if is_hauler(sh) and not sh.manifest:
		# Kurallar (docs/11 L1): plan miktari kadar, yer oldukca.
		var to := get_station(dest)
		if to != null:
			plan = transfer_plan(st, to, sh)
	var list: Array = sh.deliver.keys() if dest != 0 else sh.bring
	if is_hauler(sh) and not sh.manifest:
		list = plan.keys()
	list = list.duplicate()
	list.sort()
	for rid in list:
		var r := content.get_resource(String(rid))
		if r == null or r.local:
			continue
		var free := cargo_room(sh, r.cargo)
		if free <= 0:
			continue
		var by_space := free * maxi(r.scale, 1) / maxi(r.payload, 1)
		var want := by_space
		if plan.has(rid):
			want = int(plan[rid])
		elif dest != 0:
			want = int(sh.deliver[rid]) - int(sh.cargo.get(rid, 0))
		var n := mini(mini(want, st.amount_of(rid)), by_space)
		if mini(want, by_space) > n:
			done = false
		if n <= 0:
			continue
		st.store[rid] = st.amount_of(rid) - n
		sh.cargo[rid] = int(sh.cargo.get(rid, 0)) + n
	return done


## Bu kargo sinifina kalan yer (payload birimi): sinifin kendi tankinda bos
## kalan + genel ambarda bos kalan. Sinif tankini asan yuk genel ambarda durur.
func cargo_room(sh: Ship, cls: String) -> int:
	var sd := ship_def(sh)
	var used := {}
	for rid in sh.cargo.keys():
		var r := content.get_resource(String(rid))
		if r == null:
			continue
		used[r.cargo] = int(used.get(r.cargo, 0)) + content.order_payload({ rid: sh.cargo[rid] })
	var spill := 0
	for c in used.keys():
		spill += maxi(0, int(used[c]) - int(sd.cargo_caps.get(c, 0)))
	var general := maxi(0, int(sd.cargo_caps.get("general", 0)) - spill)
	return maxi(0, int(sd.cargo_caps.get(cls, 0)) - int(used.get(cls, 0))) + general


## Us gemiye yakit verirken deposunun binde bu kadarini kendine ayirir.
const REFUEL_KEEP_PERMILLE := 50


func _ship_refuel(sh: Ship, st: Sim) -> void:
	var sd := ship_def(sh)
	# Sinir konmussa en az zaten gemilerin ikmal payidir.
	var keep := 0 if st.has_lim(sd.fuel) else st.capacity_of(sd.fuel) * REFUEL_KEEP_PERMILLE / 1000
	var n := mini(sd.fuel_capacity - sh.fuel, st.amount_of(sd.fuel) - keep)
	if n <= 0:
		return
	st.store[sd.fuel] = st.amount_of(sd.fuel) - n
	sh.fuel += n


## Cekirdek gemisi vardi: adayda yeni istasyon kurulur, gemi onun koku olur.
## Kit ve artan yakit sigdigi kadar depoya iner.
func _found_outpost(sh: Ship) -> void:
	var o := Sim.new(content, sh.target, self)
	o.station_id = _next_station_id
	_next_station_id += 1
	o.tick = tick
	outposts.append(o)
	# Ilk moduller: madende kolun duzeni, guc ussunde yerin duzeni.
	var here := content.get_target(sh.target)
	var layout: Array = here.layout if here != null and here.power else ship_def(sh).layout
	if not layout.is_empty():
		o._arm_layout(layout)
	o._ensure_capsule_dock()
	o._recalc_station()
	sh.at = o.station_id
	sh.target = ""
	sh.fast = false
	sh.hurry = false
	sh.state = ShipState.DOCKING
	sh.phase = ShipPhase.UNLOAD
	if ship_def(sh).crew > 0:
		sh.route = o.station_id


## Kolun yerlestirdigi ilk moduller (docs/11 G12): onayli tasari olarak konur,
## yapi taslari depoya inince odenir, is havuzuyla (once yalniz kol) kurulur.
## Yerlesim ve kilit kurallari aranmaz: duzeni icerik belirler (test denetler).
func _arm_layout(layout: Array) -> void:
	for e in layout:
		var x := int(e["x"])
		var y := int(e["y"])
		var def_id := String(e["module"])
		if content.get_module(def_id) == null or _grid.has(_key(x, y)):
			continue
		var m := StationModule.new()
		m.id = _next_id
		_next_id += 1
		m.def_id = def_id
		m.x = x
		m.y = y
		m.state = ModuleState.AWAITING
		modules.append(m)
		_grid[_key(x, y)] = m.id
		_instance_count[def_id] = int(_instance_count.get(def_id, 0)) + 1


## Gorevsiz kollu gemi istasyonda kalir (docs/11 G11): bos limana yanasir;
## ambarinda kalan kit depoda yer acildikca iner.
func _ship_settle(sh: Ship, st: Sim) -> void:
	if sh.state != ShipState.BERTHED:
		var p := st._find_free_port(st._occupied_berths())
		if p != 0:
			sh.berth = p
			sh.state = ShipState.BERTHED
	if sh.at != 0 and not sh.cargo.is_empty():
		_ship_unload(sh, st)
	if _founding_done(sh, st):
		_recall_founder(sh)


# ------------------------------------------------------------------- tick ---

## Dunyayi `minutes` kadar ilerletir (docs/16). Adim boyu yalniz hizdir:
## advance(10080) ile 10080 kez advance(1) birebir ayni sonucu verir. Gercek
## zaman burada yoktur. Yorungeden dusen istasyonda zaman durur: kosu bitti.
## turns > 0: o kadar olaydan sonra erken durur (kare butcesi). Ilerleyen
## dakikayi dondurur.
func advance(minutes: int, turns: int = 0) -> int:
	if _world != null or deorbited or minutes <= 0:
		return 0
	# Arama oturumu zamani asamaz: acik kalmis (sizmis) onbellek burada atilir.
	_scan = null
	for o: Sim in outposts:
		o._scan = null
	if _line == null:
		_line = Timeline.new(self, _line_saved)
		_line_saved = {}
	else:
		_line.bind(self)
	if _touched:
		_line.absorb()
		_touched = false
	var done := _line.advance(minutes, turns)
	_line.release()
	return done


## Bugune dek islenen olay sayisi: arayuz bir olayin suresini bununla olcer.
## Son okumadan beri verilen kararlarin nedenleri (yalniz telemetri).
func take_tally() -> Dictionary:
	if _line == null or _line.tally.is_empty():
		return {}
	var out: Dictionary = _line.tally
	_line.tally = {}
	return out


func events_done() -> int:
	return 0 if _line == null else _line.steps


## Testler ve araclar: durum elle degistirilmis olabilir (sim.store[..] = ..).
## Oyun advance() kullanir; elle degisiklik yoksa sonuc aynidir.
func run_ticks(count: int) -> void:
	if _line != null and to_dict().hash() != _left_hash:
		_touched = true
	advance(count)
	_left_hash = to_dict().hash()


func step() -> void:
	run_ticks(1)


## Kurulu modullerden turetilen toplamlar. Her tick yeniden hesaplanir ki
## sokme/ekleme sonrasi durum tutarsiz kalmasin.
func _recalc_station() -> void:
	store_capacity.clear()
	battery_capacity = 0
	heat_capacity = 0
	array_mw = 0
	beam_mw = 0
	beam_need = 0
	var mass := 0
	var loads := {}
	maint_load = 0
	for m in modules:
		if m.is_built():
			var def := content.get_module(m.def_id)
			mass += def.mass
			if not loads.has(m.def_id):
				loads[m.def_id] = maint_of(m.def_id)
			maint_load += loads[m.def_id]
	station_mass = maxi(mass, 1)
	var pm_bat := effect_pm("battery", "*")
	var pm_rad := effect_pm("radiator", "*")
	for m in modules:
		if not m.is_built() or not m.enabled:
			continue
		var d := content.get_module(m.def_id)
		for rid in d.storage.keys():
			store_capacity[rid] = int(store_capacity.get(rid, 0)) + int(d.storage[rid])
		battery_capacity += d.battery_capacity * pm_bat / 1000
		array_mw += d.array_mw
		beam_mw += d.beam_mw
		beam_need += d.power_beam
		if d.heat_reject > 0:
			heat_capacity += d.heat_reject * pm_rad / 1000
	battery_charge = mini(battery_charge, battery_capacity)
	# Kapasite dusunce tasan stok kaybolur (tank sokuldu, icindeki gitti).
	for rid in store.keys():
		store[rid] = mini(int(store[rid]), capacity_of(rid))


func capacity_of(resource_id: String) -> int:
	return int(store_capacity.get(resource_id, 0))


func _step_builds() -> void:
	# 1) Malzemesi tamamlanan tasarilar insaata gecer. KISMI TEDARIK: her modul
	#    KENDI faturasi karsilandiginda baslar. Aksi halde tek eksik elektronik
	#    butun tasarimi dondurur ve bu can sikici olur. Insaat sirasinda one
	#    alinmis bir modulu bekleyen yapi taslari ondan sonrakilere verilmez.
	var reserved := {}
	# 0) Siparisi verilmis robotlar once: yapi taslari modullere gitmeden alinir,
	#    eksikse ayrilir (yoksa mekanizma ve elektronik depoda hic bir arada durmaz).
	if robots_queued != 0:
		robots_queued = clampi(robots_queued, 0, maxi(robot_slots() - robots_built, 0))
	var bill: Dictionary = content.scenario.robot_cost
	while robots_queued > 0:
		var enough := true
		for rid in bill.keys():
			if int(store.get(rid, 0)) < int(bill[rid]):
				enough = false
		if not enough:
			for rid in bill.keys():
				reserved[rid] = int(bill[rid]) * robots_queued
			break
		for rid in bill.keys():
			store[rid] = int(store.get(rid, 0)) - int(bill[rid])
		robots_built += 1
		robots_queued -= 1
	# Modullere yapi taslari depoda biriktirilmez: elde oldukca sira onundeki
	# modulun insaat alanina tasinir (depoda yer acilir, faturasi depo
	# kapasitesinden buyuk modul de tamamlanabilir). Fatura tamamlaninca baslar.
	for m in build_queue():
		if m.state != ModuleState.AWAITING:
			continue
		var d := content.get_module(m.def_id)
		var ok := true
		for rid in d.cost.keys():
			var need := int(d.cost[rid]) - int(m.staged.get(rid, 0))
			var n := mini(need, maxi(int(store.get(rid, 0)) - int(reserved.get(rid, 0)), 0))
			if n > 0:
				store[rid] = int(store.get(rid, 0)) - n
				m.staged[rid] = int(m.staged.get(rid, 0)) + n
			if need - n > 0:
				ok = false
		if ok:
			m.staged.clear()
			m.state = ModuleState.BUILDING if d.build_work > 0 else ModuleState.IDLE
			if m.is_built():
				_mark_built(m.def_id)
	# 2) Insaatin kendisi is havuzundan ilerler (Post.run, docs/12).


# ---------------------------------------------------------------- isgucu ---

## Turune gore moduller (kurulu olsun olmasin, listedeki sirayla): "staff"
## calisan, laboratuvar ya da robot yeri olanlar, "port" gemi limanlari, "berth"
## gemilerin yanastigi her yer (liman, maden koku). Yalniz
## modul listesi degisince yeniden ayrilir; kisa listeyi dolasmak yeter.
func _mods_of(kind: String) -> Array:
	var key := [modules.hash(), _next_id]
	if key != _kinds_key:
		_kinds_key = key
		_kinds = { "staff": [], "port": [], "berth": [] }
		for m in modules:
			var d: ContentDb.ModuleDef = content.modules[m.def_id]
			if d.researchers + d.observers + d.robots + d.robot_slots + d.crew_capacity > 0 or d.rd_core:
				_kinds["staff"].append(m)
			if d.port_area > 0:
				_kinds["port"].append(m)
			if d.port_area > 0 or d.outpost_root:
				_kinds["berth"].append(m)
	return _kinds[kind]


## Calisan robot sayisi: modullerin yerlesik robotlari + yuvasina sigan
## uretilmis robotlar. Robotlarin kendi
## bataryasi vardir: ilk paneller guc yokken de kurulabilmeli.
func robot_count() -> int:
	var n := 0
	for m in _mods_of("staff"):
		var d: ContentDb.ModuleDef = content.modules[m.def_id]
		if d.robots > 0 and m.is_built() and m.enabled:
			n += d.robots
	n += mini(robots_built, robot_slots())
	for sh in world().ships:
		if arm_works_at(sh, station_id):
			n += ship_def(sh).robots
	return n


## Robotik kol bu istasyonda calisiyor mu (docs/11 G11)? Gemi istasyonda
## (yolda, kizakta degil) ve kol degisimde degilken.
func arm_works_at(sh: Ship, sid: int) -> bool:
	return sh.at == sid and sh.slipway == 0 and sh.state != ShipState.TRANSIT and sh.state >= ShipState.DOCKING


func robot_slots() -> int:
	var n := 0
	for m in _mods_of("staff"):
		if m.state >= ModuleState.IDLE and m.enabled:
			n += (content.modules[m.def_id] as ContentDb.ModuleDef).robot_slots
	return n


## Kalici ekip yeri: kurulu ve acik yasam birimleri.
func crew_capacity() -> int:
	var n := 0
	for m in _mods_of("staff"):
		var d: ContentDb.ModuleDef = content.modules[m.def_id]
		if d.crew_capacity > 0 and m.is_built() and m.enabled:
			n += d.crew_capacity
	return n


func crew_on_way() -> int:
	var n := 0
	for e in crew_incoming:
		n += int(e["n"])
	return n


## Bu istasyonda calisan insanlar: yasam destegi karsilanan kalici ekip +
## burada bulunan is gemilerinin murettebati (docs/12 W9).
func crew_working() -> int:
	var n := crew if crew_supplied else 0
	for sh in world().ships:
		if ship_works_at(sh, station_id):
			n += ship_def(sh).crew
	return n


## Murettebatli gemi bu istasyonda calisiyor mu? Yoldayken calismaz.
func ship_works_at(sh: Ship, sid: int) -> bool:
	if ship_def(sh).crew <= 0 or sh.at != sid:
		return false
	return sh.state != ShipState.TRANSIT and sh.state >= ShipState.READY


func _land_crew() -> void:
	var still: Array = []
	for e in crew_incoming:
		if tick >= int(e["arrive"]):
			crew += int(e["n"])
		else:
			still.append(e)
	crew_incoming = still
	if crew > 0:
		crew = mini(crew, crew_capacity())


## Harcanabilir para: bakiye + kullanilmayan kredi hatti. Bakiye eksiye
## (borca) kredi limitine kadar iner; bedeli bunu asan islem yapilmaz.
func spendable() -> int:
	var w := world()
	return w.credits + w.credit_limit()


## Esnek hesap limiti: baslangic duzeninin (zorluk) ya da senaryonun.
func credit_limit() -> int:
	var sd: ContentDb.StartDef = content.scenario.starts.get(world().start_id)
	if sd != null and sd.credit_limit > 0:
		return sd.credit_limit
	return content.scenario.credit_limit


func _charge_interest() -> void:
	interest_last = daily_interest(debt_minutes)
	debt_minutes = 0
	credits -= interest_last
	_book("interest", -interest_last)
	interest_total += interest_last


## Bir gunun borc*dakika toplamina dusen faiz (yukari yuvarlanir).
func daily_interest(minutes: int) -> int:
	if minutes <= 0:
		return 0
	var rate := content.scenario.credit_annual_permille
	return Fixed.div_ceil(minutes * rate, 1000 * 365 * Fixed.TICKS_PER_DAY)


## Simdiki borcun bir gunluk faizi (gosterim).
func interest_per_day() -> int:
	return daily_interest(maxi(-world().credits, 0) * Fixed.TICKS_PER_DAY)


const LEDGER_DAYS := 7


## Siparisin kasa defterindeki kalemi: yalniz su, yalniz bilesen (yapi
## elemani, mekanizma, elektronik), yalniz yakit/gaz; karisik ise genel.
func order_category(items: Dictionary) -> String:
	var water := true
	var comp := true
	var fluid := true
	for rid in items.keys():
		water = water and rid == "water"
		comp = comp and COMPONENTS.has(rid)
		fluid = fluid and FLUIDS.has(rid)
	if water:
		return "order_water"
	if comp:
		return "order_comp"
	if fluid:
		return "order_fuel"
	return "order"


## Siparis kaleminin tasima (kargo ucreti) karsiligi.
func freight_category(cat: String) -> String:
	match cat:
		"order_water":
			return "freight_water"
		"order_comp":
			return "freight_comp"
		"order_fuel":
			return "freight_fuel"
	return "freight"


## Kasa defterine yazar (her zaman dunya kokune). amount: + gelir, - gider.
func _book(cat: String, amount: int) -> void:
	var w := world()
	if w != self:
		w._book(cat, amount)
		return
	if amount == 0:
		return
	_ledger_roll()
	var today: Dictionary = ledger[0]
	today[cat] = int(today.get(cat, 0)) + amount


## Gun donunce deftere yeni bir gun acar; LEDGER_DAYS'ten eskisi duser.
func _ledger_roll() -> void:
	var day := tick / Fixed.TICKS_PER_DAY
	if ledger.is_empty() or day - ledger_day >= LEDGER_DAYS:
		ledger = [{}]
		haul = [{}]
		ledger_day = day
		return
	while haul.size() < ledger.size():
		haul.append({})
	while ledger_day < day:
		ledger.push_front({})
		haul.push_front({})
		ledger_day += 1
	if ledger.size() > LEDGER_DAYS:
		ledger.resize(LEDGER_DAYS)
	if haul.size() > ledger.size():
		haul.resize(ledger.size())


## Tasima sayacina bir sefer yazar (her zaman dunya kokune).
func _book_haul(cat: String, kg: int) -> void:
	var w := world()
	if w != self:
		w._book_haul(cat, kg)
		return
	_ledger_roll()
	var today: Dictionary = haul[0]
	today[cat] = int(today.get(cat, 0)) + 1
	today[cat + ":kg"] = int(today.get(cat + ":kg", 0)) + kg


## Son `days` gunun tasima sayaci: kalem -> sefer, "<kalem>:kg" -> agirlik.
func haul_totals(days: int = LEDGER_DAYS) -> Dictionary:
	var out := {}
	var w := world()
	for i in mini(days, w.haul.size()):
		var day: Dictionary = w.haul[i]
		for k in day.keys():
			out[k] = int(out.get(k, 0)) + int(day[k])
	return out


## Son `days` gunun (bugun dahil) kategori toplamlari.
func ledger_totals(days: int = LEDGER_DAYS) -> Dictionary:
	var out := {}
	var w := world()
	for i in mini(days, w.ledger.size()):
		var day: Dictionary = w.ledger[i]
		for k in day.keys():
			out[k] = int(out.get(k, 0)) + int(day[k])
	return out


## Her oyun gununde maas: kalici ekip + murettebatli gemiler (dunya kasasindan).
func _step_payroll() -> void:
	var wages := wages_per_day()
	credits -= wages
	_book("wages", -wages)


## Bir gunluk maas: kalici ekip + murettebatli gemiler.
func wages_per_day() -> int:
	var w := world()
	if w != self:
		return w.wages_per_day()
	var station_people := 0
	for stn in all_stations():
		station_people += stn.crew
	var ship_people := 0
	for sh in ships:
		ship_people += ship_def(sh).crew
	var wage := content.scenario.crew_daily_credits
	var wages := station_people * wage * effect_pm("crew_wage", "*") / 1000
	wages += ship_people * wage * maxi(1000 + effect("crew_wage", "*") + effect("ship_crew_wage", "*"), 100) / 1000
	return wages


## Kim hangi iste, dakikada kac is: [[is, miktar], ...]; once robotlar.
func _assign_work(split := {}, tasks := _work_tasks()) -> Array:
	var out: Array = []
	var build: Array = (staff_split() if split.is_empty() else split)["build"]
	var crew_m := int(build[0])
	var rob_m := int(build[1])
	work_robots = (rob_m + 999) / 1000
	work_crew = (crew_m + 999) / 1000
	if tasks.is_empty():
		return out
	var s := content.scenario
	var robot_task := _pick_task(tasks, false)
	var crew_task := _pick_task(tasks, true)
	if rob_m > 0 and robot_task >= 0:
		var t: Dictionary = tasks[robot_task]
		var rate := (s.robot_complex_rate + effect("robot_complex_rate", "*")) if bool(t["complex"]) \
			else (s.robot_rate + effect("robot_rate", "*"))
		out.append([t, _work_amount(t, rob_m * rate / 1000)])
	if crew_m > 0 and crew_task >= 0:
		out.append([tasks[crew_task], _work_amount(tasks[crew_task], crew_m * s.crew_rate / 1000)])
	return out


const MAINT_LOOK := 4 * Fixed.TICKS_PER_HOUR


## Su an robotlarin ve insanlarin calistigi is (yalniz gorsel; durumu
## degistirmez): { "robot": [kind, modul id], "crew": [kind, modul id] }.
## kind "build", insaat yokken "maint"; kizaktaki gemi "build" sayilir, modul kizaktir.
## Calisan yoksa o anahtar bulunmaz.
func work_now() -> Dictionary:
	var out := {}
	var tasks := _work_tasks()
	var split := staff_split()
	if tasks.is_empty():
		# Insaat yokken bakimdakiler gorunur: her birkac saatte baska modulde.
		var ids: Array = []
		for m in modules:
			if m.is_built() and content.get_module(m.def_id).maint_interval > 0:
				ids.append(m.id)
		if ids.is_empty():
			return out
		var turn := tick / MAINT_LOOK
		for k in 2:
			if int(split["maint"][k]) > 0:
				out[["crew", "robot"][k]] = ["maint", ids[(turn * 7 + k * 3) % ids.size()]]
		return out
	var build: Array = split["build"]
	if int(build[1]) > 0:
		out["robot"] = _task_ref(tasks[_pick_task(tasks, false)])
	if int(build[0]) > 0:
		out["crew"] = _task_ref(tasks[_pick_task(tasks, true)])
	return out


func _task_ref(t: Dictionary) -> Array:
	match String(t["kind"]):
		"build":
			return ["build", (t["ref"] as StationModule).id]
	return ["build", (t["ref"] as Ship).slipway]


## Siradaki isler: { kind: "build"|"ship", ref, complex }.
func _work_tasks() -> Array:
	var build: Array = []
	for m in build_queue():
		if m.state == ModuleState.BUILDING:
			build.append({ "kind": "build", "ref": m, "complex": content.get_module(m.def_id).complex })
	for sh in world().ships:
		if sh.at == station_id and sh.slipway != 0 and sh.state == ShipState.BUILDING:
			build.append({ "kind": "ship", "ref": sh, "complex": true })
	return build


## Ilk uygun isin sirasi: want_complex turunden ilki, yoksa ilk is.
func _pick_task(tasks: Array, want_complex: bool) -> int:
	for i in tasks.size():
		if bool(tasks[i]["complex"]) == want_complex:
			return i
	return 0 if not tasks.is_empty() else -1


## Vakumda kaynak (docs/14): kurulum daha az is ister = is daha cok sayar.
func _work_amount(t: Dictionary, amount: int) -> int:
	return amount * 1000 / effect_pm("build_work", "*")


## Bu isin bitmesine kalan is.
func _work_left(t: Dictionary) -> int:
	match String(t["kind"]):
		"build":
			var m: StationModule = t["ref"]
			return content.get_module(m.def_id).build_work - m.build_progress
	return ship_work(t["ref"]) - (t["ref"] as Ship).progress


func _add_work(t: Dictionary, amount: int) -> void:
	match String(t["kind"]):
		"build":
			var m: StationModule = t["ref"]
			if m.state != ModuleState.BUILDING:
				return
			m.build_progress += amount
			if m.build_progress >= content.get_module(m.def_id).build_work:
				m.build_progress = content.get_module(m.def_id).build_work
				m.state = ModuleState.IDLE
				_mark_built(m.def_id)
		"ship":
			var sh: Ship = t["ref"]
			if sh.state != ShipState.BUILDING:
				return
			sh.progress += amount
			if sh.progress >= ship_work(sh):
				_ship_built(sh)


## Insaat sirasi: malzeme bekleyen ve kurulmakta olan moduller, oyuncunun
## sirasinda; sirada olmayanlar id sirasiyla sonda.
func build_queue() -> Array:
	var waiting: Array = []
	for m in modules:
		if m.state == ModuleState.AWAITING or m.state == ModuleState.BUILDING:
			waiting.append(m)
	var out: Array = []
	for mid in build_order:
		for m in waiting:
			if m.id == int(mid):
				out.append(m)
				waiting.erase(m)
				break
	out.append_array(waiting)
	return out


## Modulu insaat sirasinda `to` sirasina tasir (0 = en on).
func _do_build_priority(module_id: int, to: int) -> bool:
	var ids: Array = []
	for m in build_queue():
		ids.append(m.id)
	if not ids.has(module_id) or to < 0:
		return false
	ids.erase(module_id)
	ids.insert(mini(to, ids.size()), module_id)
	build_order = ids
	return true


## Sirayla bekleyen modullerin eksik yapi taslari: modul id -> { "missing":
## stokta da sipariste de olmayan, "coming": sipariste yolda olan }. Malzeme
## once sirada ondekine ayrilir (insaattaki modul zaten odemistir).
func build_needs() -> Dictionary:
	var stock := {}
	var coming := {}
	for rid in content.block_order:
		stock[rid] = amount_of(rid)
		coming[rid] = 0
	for o in orders:
		for rid in o.items.keys():
			if coming.has(rid):
				coming[rid] = int(coming[rid]) + int(o.items[rid])
	var out := {}
	# Siparisi verilmis robotlar sirada en ondedir (_step_builds); "robot"
	# anahtariyla doner.
	var entries: Array = []
	if robots_queued > 0:
		entries.append(["robot", robot_bill()])
	for m in build_queue():
		if m.state == ModuleState.AWAITING:
			entries.append([m.id, m.bill_left(content.get_module(m.def_id).cost)])
	for e in entries:
		var cost: Dictionary = e[1]
		var missing := {}
		var incoming := {}
		for rid in content.block_order:
			var need := int(cost.get(rid, 0))
			if need <= 0:
				continue
			var from_stock := mini(need, int(stock[rid]))
			stock[rid] = int(stock[rid]) - from_stock
			need -= from_stock
			var from_order := mini(need, int(coming[rid]))
			coming[rid] = int(coming[rid]) - from_order
			need -= from_order
			if from_order > 0:
				incoming[rid] = from_order
			if need > 0:
				missing[rid] = need
		out[e[0]] = { "missing": missing, "coming": incoming }
	return out


func _can_afford_build(d: ContentDb.ModuleDef) -> bool:
	for rid in d.cost.keys():
		if int(store.get(rid, 0)) < int(d.cost[rid]):
			return false
	return true


## Yolculuk -> iskele bekleme -> yanasma -> bagli.
func _dock_orders() -> void:
	var occupied := _occupied_berths()
	for o in orders:
		if o.state == OrderState.TRANSIT:
			if tick >= o.arrive_tick:
				o.state = OrderState.WAITING_BERTH
			else:
				continue
		if o.state == OrderState.WAITING_BERTH:
			var berth := _find_free_port(occupied) if content.is_freighter(o.supplier_id) \
				else _find_free_berth(occupied)
			if _world != null and o.supplier_id == STATION_SUPPLY:
				# Safak'in kucuk kapsulu kapsul iskelesine baglanir; iskele
				# doluysa da (sirayla bosaltir) beklemez.
				berth = capsule_dock_id()
				if berth == 0:
					berth = _root_id()
			if berth == 0:
				continue
			o.state = OrderState.DOCKING
			o.berth_module = berth
			o.dock_tick = tick
			occupied[berth] = int(occupied.get(berth, 0)) + 1
		# Yanasma: gemi kenetlenene kadar kargo aktarilmaz (animasyonla esit).
		if o.state == OrderState.DOCKING:
			if tick < o.dock_tick + content.scenario.capsule_dock_ticks:
				continue
			o.state = OrderState.BERTHED


## Bilesen / su kendiliginden ismarlaniyor mu: anahtar acik ya da Lojistik'te
## alt sinir konmus.
func comp_auto_buys() -> bool:
	return auto_comp_buy or _comp_lim_buy()


func water_auto_buys() -> bool:
	return auto_water or (has_lim("water") and _lim_lo("water") > 0)


## Otomatik alim kararlari (su, bilesen, yakit ve gaz).
func _auto_buys() -> void:
	if auto_water or (_world == null and has_lim("water") and (_lim_lo("water") > 0 or outpost_demand("water") > 0)):
		_auto_water_order()
	if auto_comp_buy or _comp_lim_buy():
		_auto_comp_order()
	else:
		comp_wait = {}
	for rid in FLUIDS:
		if not fluid_auto_buy(rid) and not (_world == null and has_lim(rid) and outpost_demand(rid) > 0):
			fluid_wait.erase(rid)
		elif _world == null:
			_auto_fluid_order(rid)
		else:
			_station_fluid_order(rid)


## Satis esigi: stogun "above" ustu satilir; -1 esigi kaldirir. Yalniz Safak'ta
## ve alicinin aldigi kaynaklarda.
func _do_set_sell(rid: String, above: int) -> bool:
	if _world != null or not content.scenario.buyer.sells(rid) or above < -1 or FLUIDS.has(rid):
		return false
	if above == -1:
		sell_rules.erase(rid)
	else:
		sell_rules[rid] = above
	return true


func sell_above(rid: String) -> int:
	return int(sell_rules[rid]) if sell_rules.has(rid) else -1


## Satisa ayrilan miktar (esik ustu stok).
func sellable(rid: String) -> int:
	var keep := sell_keep(rid)
	return 0 if keep < 0 else maxi(amount_of(rid) - keep, 0)


## Satilmayip depoda kalacak miktar; -1 = bu kaynak satilmiyor.
func sell_keep(rid: String) -> int:
	if SELL_FUEL_FLOOR.has(rid) and not has_fuel_depot():
		return -1
	if has_lim(rid):
		# Madenlerin istedigi satilmaz; yakitta en az (ikmal payi) da kalir.
		if _world != null or _lim_hi(rid) >= 100 or not content.scenario.buyer.sells(rid):
			return -1
		return maxi(lim_hi_amt(rid), lim_lo_amt(rid)) + outpost_demand(rid)
	if COMPONENTS.has(rid):
		if not auto_comp_sell or _world != null or not content.scenario.buyer.sells(rid):
			return -1
		return comp_sell_above(rid)
	if FLUIDS.has(rid):
		if not fluid_auto_sell(rid) or _world != null or not content.scenario.buyer.sells(rid):
			return -1
		return capacity_of(rid) * fluid_sell_pct(rid) / 100
	if not sell_rules.has(rid):
		return -1
	var keep := int(sell_rules[rid])
	if SELL_FUEL_FLOOR.has(rid):
		# Yakitin altini satilmaz: once gemi ikmali, sonra satis.
		keep = maxi(keep, capacity_of(rid) * SELL_FUEL_KEEP_PERMILLE / 1000)
	return keep


## Alicinin gelmesine tek basina degecek stok; -1 = satilmiyor ya da hic degmez.
func sell_line(rid: String) -> int:
	var keep := sell_keep(rid)
	var b := content.scenario.buyer
	var most := capacity_of(rid) - keep
	if keep < 0 or most <= 0 or sale_value(rid, most) < b.min_value:
		return -1
	# sale_value'nun tersi; bolmelerin yuvarlamasi asagida duzeltilir.
	var r := content.get_resource(rid)
	var want := b.min_value * (1 if r == null else maxi(r.scale, 1))
	var price := int(b.prices[rid])
	var depth := _market_depth(rid)
	var n := Fixed.div_ceil(want, price)
	if depth > 0:
		n = Fixed.div_ceil(want * (depth + int(market.get(rid, 0))), maxi(price * depth - want / 2, 1))
	n = clampi(n, 1, most)
	while n < most and sale_value(rid, n) < b.min_value:
		n += 1
	while n > 1 and sale_value(rid, n - 1) >= b.min_value:
		n -= 1
	return keep + n


## Gemi yakitlari: satis esigi ne olursa olsun kapasitenin binde bu kadari kalir.
const SELL_FUEL_FLOOR: Array[String] = ["propellant"]
const SELL_FUEL_KEEP_PERMILLE := 100


## Gemi Limani var mi (alici yalniz limana yanasir)?
func has_port() -> bool:
	for m in _mods_of("port"):
		if m.is_built() and content.get_module(m.def_id).port_area > 0:
			return true
	return false


## Fiyatin taban fiyata orani (binde): havuz derinlige esitken yari fiyat.
func price_permille(rid: String, extra: int = 0) -> int:
	var depth := _market_depth(rid)
	if depth <= 0:
		return 1000
	return depth * 1000 / (depth + int(market.get(rid, 0)) + extra)


func _market_depth(rid: String) -> int:
	var b := content.scenario.buyer
	var r := content.get_resource(rid)
	return int(b.depth.get(rid, 0)) * (1 if r == null else maxi(r.scale, 1))


## Bu miktari simdi satmanin geliri: fiyat satis boyunca duser, ortalamasi
## partinin ortasindaki fiyattir.
func sale_value(rid: String, amount: int) -> int:
	var b := content.scenario.buyer
	if amount <= 0 or not b.sells(rid):
		return 0
	var r := content.get_resource(rid)
	var scale := 1 if r == null else maxi(r.scale, 1)
	var depth := _market_depth(rid)
	var base := amount * int(b.prices[rid])
	if depth <= 0:
		return base / scale
	return base * depth / (scale * (depth + int(market.get(rid, 0)) + amount / 2))


## Alicinin simdi alacaklari: tasima birimi basina en degerli urunden baslar,
## gemi dolunca durur. kaynak -> miktar.
func buyer_plan() -> Dictionary:
	var b := content.scenario.buyer
	var ranked: Array = []
	for rid in b.order:
		var n := sellable(rid)
		if n <= 0:
			continue
		var r := content.get_resource(rid)
		var per := maxi(r.payload, 1)
		ranked.append([int(b.prices[rid]) * price_permille(rid) / per, rid])
	ranked.sort_custom(func(x: Array, y: Array) -> bool:
		return x[0] > y[0] if x[0] != y[0] else String(x[1]) < String(y[1]))
	var room := b.capacity
	var plan := {}
	for e in ranked:
		if room <= 0:
			break
		var rid: String = e[1]
		var r := content.get_resource(rid)
		var scale := maxi(r.scale, 1)
		var per := maxi(r.payload, 1)
		var amount := mini(sellable(rid), room * scale / per)
		if amount <= 0:
			continue
		plan[rid] = amount
		room -= Fixed.div_ceil(amount * per, scale)
	return plan


func plan_value(plan: Dictionary) -> int:
	var total := 0
	for rid in plan.keys():
		total += sale_value(rid, int(plan[rid]))
	return total


## Alici neden cagrilamaz? "" = cagrilabilir.
func buyer_blocker() -> String:
	if buyer_state != BuyerState.NONE:
		return "busy"
	if not has_port():
		return "port"
	if buyer_plan().is_empty():
		return "empty"
	return ""


func _do_call_buyer() -> bool:
	if _world != null or buyer_blocker() != "":
		return false
	buyer_state = BuyerState.TRANSIT
	buyer_tick = tick + content.scenario.buyer.transit_ticks
	buyer_port = 0
	return true


## Alici: satilacak mal yeterince degerliyse kendiliginden yola cikar; varinca
## bos limana yanasir, yukleme bitince esik ustunu alip oder.
func _step_buyer() -> void:
	var b := content.scenario.buyer
	match buyer_state:
		BuyerState.NONE:
			if (not sell_rules.is_empty() or auto_comp_sell or _fluid_selling() or _lim_selling()) and has_port():
				var plan := buyer_plan()
				if not plan.is_empty() and plan_value(plan) >= b.min_value:
					_do_call_buyer()
		BuyerState.TRANSIT:
			if tick >= buyer_tick:
				buyer_state = BuyerState.WAITING
	if buyer_state == BuyerState.WAITING:
		var port := _find_free_port(_occupied_berths())
		if port != 0:
			buyer_port = port
			buyer_state = BuyerState.DOCKING
			buyer_tick = tick + content.scenario.dock_ticks
	elif buyer_state == BuyerState.DOCKING:
		if get_module(buyer_port) == null or not get_module(buyer_port).is_built():
			buyer_state = BuyerState.WAITING
			buyer_port = 0
		elif tick >= buyer_tick:
			buyer_state = BuyerState.LOADING
			buyer_tick = tick + b.load_ticks
	elif buyer_state == BuyerState.LOADING:
		if get_module(buyer_port) == null or not get_module(buyer_port).is_built():
			buyer_state = BuyerState.WAITING
			buyer_port = 0
		elif tick >= buyer_tick:
			_buyer_sell()


## Pazar havuzunun bir saatlik erimesi.
func _fade_market() -> void:
	for rid in market.keys():
		var left := int(market[rid]) * (1000 - content.scenario.buyer.recover_permille_per_hour) / 1000
		if left > 0:
			market[rid] = left
		else:
			market.erase(rid)


func _buyer_sell() -> void:
	var plan := buyer_plan()
	var total := 0
	var keys: Array = plan.keys()
	keys.sort()
	for rid in keys:
		var amount := int(plan[rid])
		var value := sale_value(rid, amount)
		store[rid] = int(store.get(rid, 0)) - amount
		market[rid] = int(market.get(rid, 0)) + amount
		credits += value
		_book("sale:" + rid, value)
		total += value
		_note_delivery(rid, amount)
	buyer_last = { "tick": tick, "credits": total, "items": plan, "port": buyer_port }
	buyer_state = BuyerState.NONE
	buyer_port = 0
	buyer_tick = 0
	_check_goals()


# ------------------------------------------------- teslimat ve hedefler ---

## Ay kutularini suren aya kaydirir; 12 aydan eskisi duser.
func _roll_deliveries() -> void:
	var month := tick / DELIVERY_PERIOD
	var shift := month - delivered_month
	if shift <= 0:
		return
	delivered_month = month
	for rid in delivered.keys():
		var b: Array = delivered[rid]
		for _i in mini(shift, b.size()):
			b.pop_front()
			b.append(0)
		if int(b.max()) <= 0:
			delivered.erase(rid)


func _note_delivery(rid: String, amount: int) -> void:
	if amount <= 0:
		return
	_roll_deliveries()
	if not delivered.has(rid):
		var fresh: Array = []
		fresh.resize(DELIVERY_MONTHS + 1)
		fresh.fill(0)
		delivered[rid] = fresh
	var b: Array = delivered[rid]
	b[DELIVERY_MONTHS] = int(b[DELIVERY_MONTHS]) + amount
	delivered_total[rid] = int(delivered_total.get(rid, 0)) + amount


## Son 12 ayda Dunya'ya satilan miktar. Pencere kayar: en eski ayin, suren ayin
## gecen kismi kadari pencereden cikmis sayilir.
func delivered_year(rid: String) -> int:
	var w := world()
	var b: Array = w.delivered.get(rid, [])
	if b.is_empty():
		return 0
	var shift := w.tick / DELIVERY_PERIOD - w.delivered_month
	var into := w.tick % DELIVERY_PERIOD
	var total := 0
	for i in b.size():
		var at := i - shift
		if at > 0:
			total += int(b[i])
		elif at == 0:
			total += int(b[i]) * (DELIVERY_PERIOD - into) / DELIVERY_PERIOD
	return total


## Hedefler veri sirasiyla: teslimat hedefleri, sonra (varsa) enerji.
func goal_ids() -> Array[String]:
	var out: Array[String] = []
	out.assign(content.scenario.goal_order)
	if content.scenario.goal_energy_gw > 0:
		out.append(GOAL_ENERGY)
	return out


## Hedef: teslimatta kaynagin olceginde miktar, enerjide MW.
func goal_target(id: String) -> int:
	if id == GOAL_ENERGY:
		return content.scenario.goal_energy_gw * 1000
	return int(content.scenario.goal_delivery.get(id, 0))


## Hedefin olcusu: teslimatta son 12 ayin satisi (kaynagin olceginde), enerjide
## Dunya'ya o an aktarilan guc (MW).
func goal_value(id: String) -> int:
	if id == GOAL_ENERGY:
		return earth_mw()
	return delivered_year(id)


# --- Gunes Kusagi (docs/05): guc usleri -> aktarim -> Dunya ---
# Zincirin uc halkasi: dizilerin urettigi, aktarim modullerinin tasiyabildigi,
# verimden sonra yere inen. Hepsi kurulu modullerden turer, kayda girmez.

## Bu ussun dizilerinin urettigi guc (MW), yerin gunes katsayisiyla.
func made_mw() -> int:
	if not is_power():
		return 0
	var t := content.get_target(site)
	return array_mw * (t.sun_permille if t != null else 1000) / 1000


## Bu ussun gonderdigi guc (MW): uretimle aktarim kapasitesinin kucugu.
func sent_mw() -> int:
	return mini(made_mw(), beam_mw)


## Butun guc uslerinin urettigi guc (MW).
func belt_made_mw() -> int:
	var out := 0
	for o in world().outposts:
		out += (o as Sim).made_mw()
	return out


## Butun guc uslerinin aktarim kapasitesi (MW).
func belt_cap_mw() -> int:
	var out := 0
	for o in world().outposts:
		if (o as Sim).is_power():
			out += (o as Sim).beam_mw
	return out


## Butun guc uslerinin gonderdigi guc (MW), verimden once.
func belt_sent_mw() -> int:
	var out := 0
	for o in world().outposts:
		out += (o as Sim).sent_mw()
	return out


## Aktarimin verimi, binde: senaryonun tabani + bilim ("beam" etkisi).
func beam_eff() -> int:
	return clampi(content.scenario.energy_eff + effect("beam", "*"), 1, 1000)


## Kusaktan inen guc (MW): gonderilen, verimden sonra. Once uslerin alicilari
## alir, kalani Dunya'ya gider.
func belt_out_mw() -> int:
	return belt_sent_mw() * beam_eff() / 1000


## Butun istasyonlardaki alicilarin istedigi guc (Wh / tick).
func beam_need_total() -> int:
	var out := 0
	for s in all_stations():
		out += (s as Sim).beam_need
	return out


## Alicilarin isteginin kusakca karsilanabilen payi (binde), o anki modullerden.
## 1 Wh / tick = 60 W.
func beam_share_now() -> int:
	var have := belt_out_mw() * 1000000 / 60
	var need := beam_need_total()
	if have <= 0:
		return 0
	return 1000 if have >= need else have * 1000 / need


## Bu istasyonun alicilarindan gelen guc (Wh / tick): gece gunduz sabit.
func beam_power() -> int:
	return beam_need * world().beam_share / 1000


## Uslerin kusaktan cektigi guc (MW, yukari yuvarlanir).
func beam_used_mw() -> int:
	var wh := 0
	for s in all_stations():
		wh += (s as Sim).beam_power()
	return mini(belt_out_mw(), Fixed.div_ceil(wh * 60, 1000000))


## Dunya'ya inen guc (MW): kusaktan inenin uslerden artani.
func earth_mw() -> int:
	return belt_out_mw() - beam_used_mw()


## Enerjinin gunluk fiyati (kredi / GW): guc buyudukce duser, tabanin altina
## inmez (docs/05 karar 5: hep karli kalir).
func energy_price(mw: int = -1) -> int:
	var s := content.scenario
	if mw < 0:
		mw = earth_mw()
	return s.energy_floor + (s.energy_price - s.energy_floor) * s.energy_half_mw / (s.energy_half_mw + maxi(mw, 0))


## Dunya'ya aktarilan gucun bir gunluk geliri (kredi).
func energy_income_per_day() -> int:
	var mw := earth_mw()
	return mw * energy_price(mw) / 1000


## Gun basi: enerji geliri yatar, enerji hedefine bakilir.
func _step_energy() -> void:
	var income := energy_income_per_day()
	credits += income
	_book("sale:energy", income)
	_check_goals()


func goal_permille(id: String) -> int:
	var target := goal_target(id)
	return 0 if target <= 0 else clampi(goal_value(id) * 1000 / target, 0, 1000)


## Hedefe ulasildigi tick; ulasilmadiysa -1.
func goal_met_tick(id: String) -> int:
	return int(world().goals_met.get(id, -1))


## Butun hedeflere ulasildiysa sonuncusunun tick'i (skor = sure); degilse -1.
func won_tick() -> int:
	var last := -1
	for id in goal_ids():
		var at := goal_met_tick(id)
		if at < 0:
			return -1
		last = maxi(last, at)
	return last


func _check_goals() -> void:
	for id in goal_ids():
		if not goals_met.has(id) and goal_value(id) >= goal_target(id):
			goals_met[id] = tick


## Otomatik suyun varsayilan satin alma cizgisi (kapasitenin yuzdesi).
const AUTO_WATER_PCT := 80
## Kritik stok (yuzde): altinda tam kapsul beklenmez, sigan kadar alinir.
const CRITICAL_PCT := 20


## Satin alma kurali (su, yakit, gaz): VARISTAKI stok (depodaki + yoldaki
## kapsuller + madenden yola cikmis gemiler - yol boyunca tuketilecek olan)
## alis cizgisinin altindaysa ust sinira kadar istenir. Boylece ayni anda
## birden cok kapsul yolda olabilir; depo kucuk diye su bitmez.
## Doner { want, urgent } ya da {}. urgent: depodaki + yoldaki kapsuller kritik
## stogun (%20) altinda; tam kapsul beklenmez. Yolu uzun gemiler burada sayilmaz.
## Yuk gemisi yeni yoldaysa uzaktaki sayilir; kapsulden once varacaksa yakin.
func _buy_want(rid: String, lo_pct: int, hi_pct: int) -> Dictionary:
	var cap := capacity_of(rid)
	var demand := outpost_demand(rid) if has_lim(rid) else 0
	if cap <= 0 or (lo_pct <= 0 and demand <= 0):
		return {}
	var late := _freight_late(rid)
	var near := amount_of(rid) + incoming_of(rid) - late
	var far := incoming(0, rid) + late
	var top := mini(cap, cap * hi_pct / 100 + demand)
	var by_ship := _freight_serves(rid, top)
	# Madenlerin istedigi gemiyi bekler; kapsulle yalniz Safak'in kritik stogu.
	var crit := cap * mini(lo_pct, CRITICAL_PCT) / 100 + (0 if by_ship else demand)
	var urgent := near < crit
	# Varistaki stok: yolda yanacak olan duser (eldekinden fazlasi yanamaz).
	var left := maxi(near + far - _buy_burn(rid, by_ship), 0)
	if not urgent and left >= cap * lo_pct / 100 + demand:
		return {}
	var want := top - left
	if urgent:
		# En az deponun %10'u: stok indikce her dakika minik kapsul cikmasin.
		want = maxi(want, mini(crit + cap / 10, cap) - near)
	return {} if want <= 0 else { "want": want, "urgent": urgent, "top": top, "ship": by_ship and not urgent }


## Simdi verilecek siparis yolda ve yanasmadayken tuketilecek miktar: gercek
## tuketim hizi x en ucuz acik hattin suresi. Tuketim durmussa 0 (eski kural).
func _buy_burn(rid: String, by_ship: bool) -> int:
	var use := int(use_rate.get(rid, 0))
	if use <= 0:
		return 0
	var lead := 0
	var best := 0
	for sid in content.supplier_order:
		var s := content.get_supplier(sid)
		if s.needs_port != by_ship or not s.sells(rid) or not is_supplier_open(sid):
			continue
		var price := int(s.prices[rid])
		if lead == 0 or price < best:
			best = price
			lead = s.transit_ticks + content.scenario.capsule_dock_ticks
	return use * lead


## Yoldaki yuk gemilerinden, simdi kalkacak bir kapsulden sonra varacaklarin yuku.
func _freight_late(rid: String) -> int:
	var n := 0
	for o in orders:
		if o.state == OrderState.TRANSIT and o.items.has(rid) and content.is_freighter(o.supplier_id) \
				and o.arrive_tick > tick + content.get_supplier(content.supplier_order[0]).transit_ticks:
			n += int(o.items[rid])
	return n


## Kritik olmayan siparisin en az yuku. Kapsul: tam dolu. Yuk gemisi: dolu ya da
## deponun (top) yarisi; geminin 1/6'sindan azi icin yola cikmaz. 0 = sinir yok.
const FREIGHT_MIN_PART := 6

func trip_load(sid: String, rid: String, top: int) -> int:
	var full := full_load(sid, rid)
	if not content.is_freighter(sid):
		return full
	return maxi(mini(full, top / 2), full / FREIGHT_MIN_PART)


## Bu kaynagi artik yuk gemisi mi getiriyor (liman var, depo bir sefere yeter)?
func _freight_serves(rid: String, top: int) -> bool:
	for sid in content.supplier_order:
		var s := content.get_supplier(sid)
		if s.needs_port and s.sells(rid) and trip_load(sid, rid, top) <= top and is_supplier_open(sid):
			return true
	return false


## _buy_want kararinin degisebilecegi stoklar: miktar bunlardan birinin ALTINA
## inince siparis verilebilir (alis cizgisi, kritik cizgi, tam kapsule yer).
func buy_lines(rid: String) -> Array:
	if _world != null:
		# Asteroit: yakit/gaz ve bilesen Safak'tan kapsulle; su gemiyle gelir.
		if FLUIDS.has(rid):
			var pct := fluid_buy_pct(rid)
			return [Fixed.div_ceil(capacity_of(rid) * pct, 100)] if fluid_auto_buy(rid) and incoming_of(rid) <= 0 else []
		if not COMPONENTS.has(rid):
			return []
	var lo := 0
	var hi := 0
	if rid == "water":
		if not auto_water and not has_lim(rid):
			return []
		lo = _lim_lo(rid) if has_lim(rid) else AUTO_WATER_PCT
		hi = _lim_hi(rid)
	elif COMPONENTS.has(rid):
		return [comp_buy_below(rid) - incoming_of(rid)] if auto_comp_buy or _comp_lim_buy() else []
	else:
		if not fluid_auto_buy(rid):
			return []
		lo = fluid_buy_pct(rid)
		hi = fluid_top_pct(rid)
	var cap := capacity_of(rid)
	var demand := outpost_demand(rid) if has_lim(rid) else 0
	var late := _freight_late(rid)
	var near := incoming_of(rid) - late
	var far := incoming(0, rid) + late
	var brim := mini(cap, cap * hi / 100 + demand)
	var by_ship := _freight_serves(rid, brim)
	var burn := _buy_burn(rid, by_ship)
	var top := cap * lo / 100 + demand + burn - near - far
	var out := [cap * mini(lo, CRITICAL_PCT) / 100 + (0 if by_ship else demand) - near]
	for sid in content.supplier_order:
		if content.is_freighter(sid) != by_ship or not content.get_supplier(sid).sells(rid):
			continue
		var full := trip_load(sid, rid, brim)
		if full > 0 and is_supplier_open(sid):
			# Alis cizgisinin altinda VE tam kapsule yer varken alinir.
			var line := mini(top, brim + burn - near - far - full + 1)
			if not out.has(line):
				out.append(line)
	return out


## Su: alis cizgisinin altinda en ucuz acik hattan tam kapsul; kritikse sigan
## ve kredinin yettigi kadar. Bir sey ismarlandiysa true.
func _auto_water_order() -> bool:
	if _world != null:
		return false
	var limited := has_lim("water")
	var w := _buy_want("water", _lim_lo("water") if limited else AUTO_WATER_PCT, _lim_hi("water"))
	if w.is_empty():
		return false
	var plan := buy_plan("water", int(w["want"]), not bool(w["urgent"]), int(w["top"]) if bool(w["ship"]) else 0)
	if plan.is_empty() or not _do_order(String(plan["supplier"]), { "water": int(plan["amount"]) }):
		return false
	_note_auto()
	return true


## Bir hattin tek roketle getirebilecegi en cok miktar; sinir yoksa 0.
func full_load(sid: String, rid: String) -> int:
	var s := content.get_supplier(sid)
	var r := content.get_resource(rid)
	if s == null or r == null or s.max_payload <= 0 or r.launch() <= 0:
		return 0
	return supplier_payload(sid) * maxi(r.scale, 1) / r.launch()


const COMPONENTS: Array[String] = ["struct", "mech", "elec"]

## Depo ekraninda alis/satis cizgisi olan yakit ve gazlar.
const FLUIDS: Array[String] = ["propellant", "o2"]
const FLUID_SELL_MIN_PCT := 10        ## satis siniri bundan asagi cekilemez
const FLUID_DEFAULT := { "buy": 5, "sell": 20, "auto_buy": true, "auto_sell": true }
## Asteroit istasyonunda yakitlar: %50'nin altina inince Safak'tan kapsul gelir
## ve %80'e doldurur; madende uretiliyorsa %80'in ustu Safak'a gider. Gazlar kapali.
const OUTPOST_FUEL_DEFAULT := { "buy": 50, "sell": 80, "auto_buy": true, "auto_sell": false }
## Madende yakit uretimini acan arastirma.
const NEA_FUEL_RESEARCH := "itk_nea_fuel"
const OUTPOST_GAS_DEFAULT := { "buy": 0, "sell": 100, "auto_buy": false, "auto_sell": false }


func _fluid(rid: String) -> Dictionary:
	if fluid_limits.has(rid):
		return fluid_limits[rid]
	if _world == null:
		return FLUID_DEFAULT
	return OUTPOST_FUEL_DEFAULT if SELL_FUEL_FLOOR.has(rid) else OUTPOST_GAS_DEFAULT


func fluid_buy_pct(rid: String) -> int:
	if has_lim(rid):
		return _lim_lo(rid)
	return int(_fluid(rid)["buy"])


func fluid_sell_pct(rid: String) -> int:
	if has_lim(rid):
		return _lim_hi(rid)
	return int(_fluid(rid)["sell"])


## Yakit deposu modulu kurulu mu? Kontrol modulunun kendi 5 kg'lik deposu
## sayilmaz: depo yokken yakit satilmaz.
func has_fuel_depot() -> bool:
	for m in modules:
		if m.is_built() and m.enabled:
			var d := content.get_module(m.def_id)
			if not d.starts_built and int(d.storage.get(ContentDb.THRUST_RESOURCE, 0)) > 0:
				return true
	return false


## Alimin dolduracagi ust sinir (yuzde): satis cizgisi; yakit satilamiyorsa
## (depo modulu yok) deponun tamami.
func fluid_top_pct(rid: String) -> int:
	if _world == null and SELL_FUEL_FLOOR.has(rid) and not has_fuel_depot():
		return 100
	return fluid_sell_pct(rid)


func fluid_auto_buy(rid: String) -> bool:
	if has_lim(rid):
		return _lim_lo(rid) > 0
	return bool(_fluid(rid)["auto_buy"])


func fluid_auto_sell(rid: String) -> bool:
	if has_lim(rid):
		return _world == null and _lim_hi(rid) < 100
	return bool(_fluid(rid)["auto_sell"])


## Alicinin aldigi ve otomatik satisi acik bir yakit/gaz var mi?
func _fluid_selling() -> bool:
	if _world != null:
		return false
	for rid in FLUIDS:
		if SELL_FUEL_FLOOR.has(rid) and not has_fuel_depot():
			continue
		if fluid_auto_sell(rid) and content.scenario.buyer.sells(rid) and capacity_of(rid) > 0:
			return true
	return false


## Yakit/gaz sinirlari (yuzde): 0 <= alis <= satis <= 100, satis >= %10.
## -1 o siniri degistirmez.
func _do_fluid_limit(rid: String, buy: int, sell: int) -> bool:
	if not FLUIDS.has(rid):
		return false
	var b := fluid_buy_pct(rid) if buy < 0 else buy
	var s := fluid_sell_pct(rid) if sell < 0 else sell
	if _world != null:
		s = 100    # asteroitte satis yok: yalniz alis cizgisi
	if b > s or s > 100 or (_world == null and s < FLUID_SELL_MIN_PCT):
		return false
	var f := _fluid(rid).duplicate()
	f["buy"] = b
	f["sell"] = s
	fluid_limits[rid] = f
	return true


func _do_auto_fluid(rid: String, mode: String, on: bool) -> bool:
	if not FLUIDS.has(rid) or not (mode == "buy" or (mode == "sell" and _world == null)):
		return false
	var f := _fluid(rid).duplicate()
	f["auto_" + mode] = on
	fluid_limits[rid] = f
	return true


## Yakit/gaz getiren ilk acik hat (asteroitte Safak); yoksa "".
func fluid_supplier(rid: String) -> String:
	if _world != null:
		return STATION_SUPPLY
	for sid in content.supplier_order:
		if is_supplier_open(sid) and content.get_supplier(sid).sells(rid):
			return sid
	return ""


## Yakit/gaz siparisi (Safak): _buy_want kurali. Kritik degilse yalniz tam
## kapsul. Doner { supplier, amount } ya da {}.
func fluid_order_plan(rid: String) -> Dictionary:
	if _world != null:
		return {}
	var w := _buy_want(rid, fluid_buy_pct(rid), fluid_top_pct(rid))
	return {} if w.is_empty() else buy_plan(rid, int(w["want"]), not bool(w["urgent"]), int(w["top"]) if bool(w["ship"]) else 0)


## Asteroit istasyonu: yakit/gaz (stok + yoldaki) alis sinirinin altindaysa
## ust sinira kadari Safak'tan kapsulle gelir; Safak kendi deposunun
## ikmal payini (%5) tutar. Yolda tek kapsul olur; Safak'ta hic yoksa (deponun
## %2'si kadar bile) bekler ve fluid_wait'e yazilir.
func _station_fluid_order(rid: String) -> bool:
	var cap := capacity_of(rid)
	if cap <= 0:
		fluid_wait.erase(rid)
		return false
	var have := amount_of(rid) + incoming_of(rid)
	if have * 100 >= cap * fluid_buy_pct(rid):
		fluid_wait.erase(rid)
		return false
	# Kaynak basina yolda tek kapsul: Safak'ta ne varsa onu getirir.
	if incoming_of(rid) > 0:
		return false
	var want := cap * fluid_sell_pct(rid) / 100 - have
	var w := world()
	var keep := w.lim_lo_amt(rid) if w.has_lim(rid) else w.capacity_of(rid) * REFUEL_KEEP_PERMILLE / 1000
	var n := mini(want, w.amount_of(rid) - keep)
	if n < mini(want, cap / 50) or n <= 0:
		fluid_wait[rid] = want
		return false
	fluid_wait.erase(rid)
	w.store[rid] = w.amount_of(rid) - n
	var o := Order.new()
	o.id = _next_order_id
	_next_order_id += 1
	o.supplier_id = STATION_SUPPLY
	o.items = { rid: n }
	o.cost = 0
	o.arrive_tick = tick + station_transit()
	o.state = OrderState.TRANSIT
	orders.append(o)
	return true


func _auto_fluid_order(rid: String) -> bool:
	var plan := fluid_order_plan(rid)
	if plan.is_empty():
		return false
	if not _do_order(String(plan["supplier"]), { rid: int(plan["amount"]) }):
		return false
	_note_auto()
	return true


## Bilesen deposu olcegi: en kucuk bilesen kapasitesi (varsayilan sinirlar buna gore).
func comp_capacity() -> int:
	var c := 0
	for rid in COMPONENTS:
		var k := capacity_of(rid)
		if k > 0 and (c == 0 or k < c):
			c = k
	return c


## Alis siniri (adet): bilesenin kendi kapasitesinin ortak yuzdesi.
func comp_buy_below(rid: String) -> int:
	if has_lim(rid):
		return lim_lo_amt(rid) + (outpost_demand(rid) if _world == null else 0)
	return capacity_of(rid) * comp_buy_pct / 100 + _comp_demand(rid)


func comp_sell_above(rid: String) -> int:
	if has_lim(rid):
		return lim_hi_amt(rid)
	return capacity_of(rid) * comp_sell_pct / 100


## Bilesen satisi acik mi (sinir konmussa en cok < %100).
func comp_auto_sell(rid: String) -> bool:
	if has_lim(rid):
		return _world == null and _lim_hi(rid) < 100
	return auto_comp_sell


## Sinirla bilesen alisi gerekiyor mu (en az > 0 ya da madenler istiyor)?
func _comp_lim_buy() -> bool:
	for rid in COMPONENTS:
		if has_lim(rid) and (_lim_lo(rid) > 0 or (_world == null and outpost_demand(rid) > 0)):
			return true
	return false


## Ortak bilesen sinirlari (yuzde): 0 <= alis <= satis <= 100; -1 o siniri
## degistirmez.
func _do_comp_limit(buy: int, sell: int) -> bool:
	var b := comp_buy_pct if buy < 0 else buy
	var s := comp_sell_pct if sell < 0 else sell
	if b > s or s > 100:
		return false
	comp_buy_pct = b
	comp_sell_pct = s
	return true


## Yoldaki siparislerdeki miktar.
func incoming_of(rid: String) -> int:
	var n := 0
	for o in orders:
		n += int(o.items.get(rid, 0))
	return n


## Asteroit istasyonlarinin bilesen kapsulunun kaynagi: Safak.
const STATION_SUPPLY := "safak"


## Bilesenleri getiren ilk acik hat (Dunya); asteroit istasyonunda Safak;
## yoksa "".
func comp_supplier() -> String:
	if _world != null:
		return STATION_SUPPLY
	for sid in content.supplier_order:
		var s := content.get_supplier(sid)
		if not is_supplier_open(sid):
			continue
		for rid in COMPONENTS:
			if s.sells(rid):
				return sid
	return ""


## Otomatik bilesen siparisi: biri (stok + yoldaki) alis sinirinin altindaysa.
func _auto_comp_order() -> bool:
	comp_wait = {}
	var low := false
	var urgent := false
	# Malzeme bekleyen modullerin eksigi de siparis sebebidir: stok alis
	# sinirinin ustunde olsa bile insaat durmasin.
	var short := shortfall()
	for rid in COMPONENTS:
		var have := amount_of(rid) + incoming_of(rid)
		var shorted := int(short.get(rid, 0)) > 0 and (auto_comp_buy or _lim_lo(rid) > 0)
		if capacity_of(rid) <= 0:
			continue
		# Kritik stok ya da bekleyen insaat: tam kapsul beklenmez.
		var line := comp_buy_below(rid)
		var above := maxi(line - capacity_of(rid) * CRITICAL_PCT / 100 - _comp_demand(rid), 0)
		if shorted or have < line - above:
			urgent = true
		if _world == null:
			have += incoming(0, rid)
		if urgent or have < line:
			low = true
	if not low:
		return false
	if _world == null and _comp_by_ship():
		return true
	var plan := comp_order_plan()
	if plan.is_empty():
		return false
	if _world != null:
		return _station_comp_order(plan["items"])
	if not urgent and not _comp_capsule_full(plan):
		return false
	if not _do_order(String(plan["supplier"]), plan["items"]):
		return false
	_note_auto()
	return true


## Liman varsa ve depoda yeterince yer varsa bilesenler yuk gemisiyle gelir.
func _comp_by_ship() -> bool:
	for sid in content.supplier_order:
		var s := content.get_supplier(sid)
		if not s.needs_port or not s.sells(COMPONENTS[0]) or not is_supplier_open(sid):
			continue
		var least := s.max_payload / FREIGHT_MIN_PART
		var room := 0
		for rid in COMPONENTS:
			var top := comp_sell_above(rid) if comp_auto_sell(rid) else capacity_of(rid)
			room += content.order_launch({ rid: maxi(top - amount_of(rid) - incoming_of(rid), 0) })
		if room < least:
			continue
		var plan := comp_order_plan(sid)
		if not plan.is_empty() and content.order_launch(plan["items"]) >= least and _do_order(sid, plan["items"]):
			_note_auto()
			return true
	return false


func _comp_demand(rid: String) -> int:
	return outpost_demand(rid) if _world == null and (has_lim(rid) or auto_comp_buy) else 0


## Kapsulde en agir bilesenden bir adetlik bile yer kalmadi mi?
func _comp_capsule_full(plan: Dictionary) -> bool:
	var s := content.get_supplier(String(plan["supplier"]))
	if s == null or s.max_payload <= 0:
		return true
	var big := 0
	for rid in COMPONENTS:
		if s.sells(rid):
			big = maxi(big, content.order_launch({ rid: 1 }))
	return content.order_launch(plan["items"]) + big > supplier_payload(s.id)


## Safak'tan asteroit istasyonuna bilesen kapsulu: Safak'ta hepsi varsa
## stoktan dusulur ve kapsul yola cikar (kredi istemez, Safak'in mali);
## yoksa siparis bekler ve comp_wait'e yazilir.
func _station_comp_order(items: Dictionary) -> bool:
	var w := world()
	for rid in items.keys():
		if w.amount_of(String(rid)) < int(items[rid]):
			comp_wait = items.duplicate()
			return false
	var keys: Array = items.keys()
	keys.sort()
	var sorted := {}
	for rid in keys:
		w.store[rid] = int(w.store.get(rid, 0)) - int(items[rid])
		sorted[String(rid)] = int(items[rid])
	var o := Order.new()
	o.id = _next_order_id
	_next_order_id += 1
	o.supplier_id = STATION_SUPPLY
	o.items = sorted
	o.cost = 0
	o.arrive_tick = tick + station_transit()
	o.state = OrderState.TRANSIT
	orders.append(o)
	return true


## Safak'tan bu istasyona kapsulun yolculugu (tick): kucuk kapsul hizli
## rotayla gider (ekonomik yolculugun yarisi).
func station_transit() -> int:
	var t := content.get_target(site)
	return maxi(t.transit_fast() if t != null else _earth_transit(), 1)


## Bilesen kapsulunun tasima siniri: Dunya hattinin roketi (Safak'tan giden
## kapsul ayni tur).
func _comp_capsule() -> ContentDb.SupplierDef:
	for sid in content.supplier_order:
		var s := content.get_supplier(sid)
		for rid in COMPONENTS:
			if s.sells(rid):
				return s
	return null


## Bir kapsul dolusu bilesen: her adimda sayisi (stok + yoldaki + eklenen) en az
## olana bir adet eklenir; kapsulun tasima siniri, depo ve (otomatik satis
## aciksa) satis siniri asilmaz. Kredi yetmezse sayisi en cok olandan eksiltilir.
## Doner { supplier, items } ya da {}.
func comp_order_plan(sid := comp_supplier()) -> Dictionary:
	if sid == "":
		return {}
	var station := _world != null
	var s := _comp_capsule() if station else content.get_supplier(sid)
	if s == null:
		return {}
	var have := {}
	var room := {}
	var per := {}
	for rid in COMPONENTS:
		var r := content.get_resource(rid)
		if r == null or not s.sells(rid) or capacity_of(rid) <= 0:
			continue
		have[rid] = amount_of(rid) + incoming_of(rid)
		var top := capacity_of(rid)
		if comp_auto_sell(rid) and not station:
			top = mini(top, comp_sell_above(rid))
		room[rid] = maxi(top - int(have[rid]), 0)
		# Dunya'dan gelen kapsul kalkis agirligiyla, Safak'tan giden hacimle dolar.
		per[rid] = maxi(Fixed.div_ceil(r.payload if station else r.launch(), maxi(r.scale, 1)), 1)
	var load := supplier_payload(s.id) if s.max_payload > 0 else 1 << 30
	# Tavan: en cok olanin seviyesi. Onun ustune ancak hepsi oraya varinca
	# birlikte cikilir; boylece fazla olana (digerleri depo yuzunden takilsa da)
	# eklenmez.
	var ceiling := 0
	for rid in have.keys():
		ceiling = maxi(ceiling, int(have[rid]))
	var items := {}
	while true:
		var all_up := true
		for rid in have.keys():
			if int(have[rid]) + int(items.get(rid, 0)) < ceiling:
				all_up = false
		var pick := ""
		for rid in COMPONENTS:
			if not have.has(rid) or int(items.get(rid, 0)) >= int(room[rid]):
				continue
			if int(per[rid]) > load:
				continue
			if not all_up and int(have[rid]) + int(items.get(rid, 0)) >= ceiling:
				continue
			if pick == "" or int(have[rid]) + int(items.get(rid, 0)) < int(have[pick]) + int(items.get(pick, 0)):
				pick = rid
		if pick == "":
			break
		items[pick] = int(items.get(pick, 0)) + 1
		load -= int(per[pick])
	while not station and not items.is_empty() and order_cost(sid, items) > spendable():
		var most := ""
		for rid in items.keys():
			if most == "" or int(have[rid]) + int(items[rid]) > int(have[most]) + int(items[most]):
				most = rid
		items[most] = int(items[most]) - 1
		if int(items[most]) <= 0:
			items.erase(most)
	if items.is_empty():
		return {}
	return { "supplier": sid, "items": items }


## En ucuz siparis: { supplier, amount } ya da {}. Her acik hat icin miktar
## istenene, roketin tasima sinirina ve krediye gore kisilir; birim basina en
## ucuz olan secilir (esitlikte hat sirasi). full_only: yalniz tam kapsul
## (istenen ya da kredi yetmiyorsa o hat atlanir). ship_top > 0: yalniz yuk
## gemileri, deponun ust siniri bu (trip_load); 0: yalniz kapsuller.
func buy_plan(rid: String, want: int, full_only := false, ship_top := 0) -> Dictionary:
	var r := content.get_resource(rid)
	if r == null:
		return {}
	var scale := maxi(r.scale, 1)
	var best := {}
	var best_unit := 0
	for sid in content.supplier_order:
		var s := content.get_supplier(sid)
		if s.needs_port != (ship_top > 0) or not s.sells(rid) or not is_supplier_open(sid):
			continue
		var full := full_load(sid, rid)
		var amount := want if full <= 0 else mini(want, full)
		var goal := trip_load(sid, rid, ship_top) if full > 0 else want
		# Istasyon alcaldikca Dunya fiyati degisir: krediye sigana kadar kisilir.
		var price := int(s.prices[rid])
		if price > 0:
			amount = mini(amount, maxi(spendable() - s.cargo_fee, 0) * scale / price)
		if amount <= 0 or order_cost(sid, { rid: amount }) > spendable():
			continue
		if full_only and amount < goal:
			continue
		var unit := order_cost(sid, { rid: amount }) * 1000 / amount
		if best.is_empty() or unit < best_unit:
			best = { "supplier": sid, "amount": amount }
			best_unit = unit
	return best


## O an dolu iskeleler (modul id -> dolu agiz sayisi): yanasmis kargo,
## cevrimi suren satis modulu ve yanasmis gemiler. Bir dokun birden cok agzi
## olabilir (ust ve alt).
## Ikisi ayni havuzdan beslenir — iskele bu yuzden gercek bir kitliktir.
func _occupied_berths() -> Dictionary:
	var occupied := {}
	for o in orders:
		if o.state == OrderState.BERTHED or o.state == OrderState.DOCKING:
			occupied[o.berth_module] = int(occupied.get(o.berth_module, 0)) + 1
	for sh in world().ships:
		if sh.at == station_id and sh.state == ShipState.BERTHED and sh.berth != 0:
			occupied[sh.berth] = int(occupied.get(sh.berth, 0)) + 1
	if buyer_port != 0 and (buyer_state == BuyerState.DOCKING or buyer_state == BuyerState.LOADING):
		occupied[buyer_port] = int(occupied.get(buyer_port, 0)) + 1
	return occupied


## Bos iskele. Limanlar (docs/11 G9) yalniz oyuncunun gemilerine; gemiler
## YALNIZ limana yanasir (dok agzi kapsuller icindir), liman yoksa ya da
## doluysa istasyonun yakininda bekler. Asteroitte Capa'nin agzi kucuk liman
## sayilir. Siparisler ve moduller limani almaz.
func _find_free_berth(occupied: Dictionary, ship := false) -> int:
	if ship:
		for m in modules:
			if m.is_built() and m.enabled and is_ship_berth(m.def_id) \
					and int(occupied.get(m.id, 0)) < content.get_module(m.def_id).berths:
				return m.id
		return 0
	for pass_ports in [false]:
		for m in modules:
			if not m.is_built() or not m.enabled:
				continue
			var d := content.get_module(m.def_id)
			if (d.port_area > 0) != pass_ports:
				continue
			# Asteroitte Capa'nin agzi gemiler icindir (kucuk liman).
			if d.outpost_root and capsule_dock_id() != 0:
				continue
			if int(occupied.get(m.id, 0)) < d.berths:
				return m.id
	return 0


## Limanda isi bitmis bekleyen (park etmis) gemi, limana ihtiyaci olan gemiye
## yer acar: ayrilip istasyonun yakininda bekler. Bosalan liman, yoksa 0.
func _yield_port(for_ship: Ship) -> int:
	for other in world().ships:
		if other == for_ship or other.at != station_id or other.state != ShipState.BERTHED:
			continue
		if other.phase != ShipPhase.READY or other.berth == 0 or not is_ship_berth(get_module(other.berth).def_id):
			continue
		var b: int = other.berth
		_ship_undock(other)
		return b
	return 0


## Gemi yanasabilir mi: Gemi Limani ya da asteroitte Capa (kucuk liman).
func is_ship_berth(def_id: String) -> bool:
	var d := content.get_module(def_id)
	return d.port_area > 0 or d.outpost_root


## Bos Gemi Limani (dok agizlari sayilmaz).
func _find_free_port(occupied: Dictionary) -> int:
	for m in _mods_of("port"):
		if not m.is_built() or not m.enabled:
			continue
		var d := content.get_module(m.def_id)
		if d.port_area > 0 and int(occupied.get(m.id, 0)) < d.berths:
			return m.id
	return 0


## Sureci olmayan modullerden hangileri "calisiyor" sayilir (gosterim icin).
func _passive_active(d: ContentDb.ModuleDef) -> bool:
	if d.power_beam > 0:
		return world().beam_share > 0
	if d.is_generator():
		return sunlit
	return d.heat_reject > 0 or d.battery_capacity > 0 or d.robots > 0 or d.robot_slots > 0 \
		or d.crew_capacity > 0


## Duran modulde sorunlu kaynaklar (gosterim icin, durumu degistirmez):
## girdi yoksa eksik girdiler, rezervdeyse rezerve takilan girdiler, depo
## doluysa yeri kalmayan ciktilar.
func stall_items(m: StationModule) -> Array[String]:
	var out: Array[String] = []
	var p := proc_of(m)
	if p == null:
		return out
	match m.stall_reason:
		StallReason.INPUT:
			for rid in p.inputs.keys():
				if int(store.get(rid, 0)) < int(p.inputs[rid]):
					out.append(String(rid))
		StallReason.RESERVE:
			for rid in p.inputs.keys():
				if (int(store.get(rid, 0)) - int(p.inputs[rid])) * 1000 < capacity_of(rid) * p.reserve_permille:
					out.append(String(rid))
		StallReason.OUTPUT_FULL:
			var outs := _outputs_of(p, m.def_id)
			for rid in outs.keys():
				if p.refines == "" and p.vent_outputs.has(rid):
					continue
				if int(outs[rid]) > 0 and int(store.get(rid, 0)) + int(outs[rid]) > capacity_of(rid):
					out.append(String(rid))
	return out


## Surecin cevrim ciktisi. Rafineri (docs/10 §2.3) girdisini depodaki regolitin
## tenorune gore su ve karbona ayirir; kalani curuftur.
func _outputs_of(p: ContentDb.ProcessDef, def_id: String = "") -> Dictionary:
	if p.refines == "":
		var pm := effect_pm("output", def_id, site_class()) if def_id != "" and has_effect("output") else 1000
		if pm == 1000:
			return p.outputs
		var out := {}
		for rid in p.outputs.keys():
			out[rid] = int(p.outputs[rid]) * pm / 1000
		return out
	var amount := int(p.inputs[p.refines])
	var out := {}
	for rid in p.refined():
		match rid:
			"water":
				# Ucucu olcumu (docs/14): rafineri ayni regolitten daha cok su
				# ayirir; su regolitin kendisini gecemez.
				var water := amount * grade_water / 1000
				if has_effect("refine_water"):
					water = mini(water * effect_pm("refine_water", def_id, site_class()) / 1000, amount)
				out["water"] = water
			"carbon":
				out["carbon"] = amount * grade_carbon / 1000
			"iron":
				out["iron"] = amount * (grade_metal - grade_nickel) / 1000
			"nickel":
				out["nickel"] = amount * grade_nickel / 1000
			"pgm":
				out["pgm"] = amount * grade_pgm / 1000
			"ree":
				out["ree"] = amount * grade_ree / 1000
	return out


## Referans kutle icin yazilmis bir irtifa degisimini gercek kutleye olcekler
## (yuvarlayarak). Kutle iki yonde de ayni oranda etki ettigi icin irtifayi
## korumanin yakit bedeli kutleden bagimsiz kalir; fizikte de boyledir.
func _mass_scaled(meters_at_reference: int) -> int:
	var ref := content.scenario.reference_mass
	return Fixed.div_floor(meters_at_reference * ref + station_mass / 2, station_mass)


## Surukleme alani: taban + kurulu moduller + kizakta insa edilen gemiler.
func station_drag_area() -> int:
	var area := content.scenario.base_drag
	for m in modules:
		if m.is_built():
			area += content.get_module(m.def_id).drag_area
	for sh in world().ships:
		if sh.at == station_id and sh.slipway != 0 and sh.state != ShipState.AWAITING:
			area += ship_def(sh).drag_area
	return area


## Hedefte irtifa tutmanin yakiti (gunluk): iticiler suruklemeyi karsilayacak
## kadar kisik calisir; itici sayisindan bagimsizdir. Yukselip alcalirken
## iticiler tam guc calisir ve daha cok yakar (thrust_burn).
func thrust_fuel_per_day() -> int:
	return _thrust_fuel_day(drag_per_tick)


## Su anki itkiyle (thrust_used) gunluk yakit: yukselis/alcalista tam guc.
func thrust_fuel_now_per_day() -> int:
	return _thrust_fuel_day(absi(thrust_used))


func _thrust_fuel_day(meters_per_tick: int) -> int:
	var unit := thrust_unit()
	if unit <= 0:
		return 0
	var prop := 0
	for mid in content.module_order:
		var d := content.get_module(mid)
		if d.thrust_altitude > 0:
			prop = d.thrust_propellant
			break
	return meters_per_tick * prop * Fixed.TICKS_PER_DAY / unit


## Hava yogunlugu (binde): ref irtifada 1000, her scale_height metrede yarisi.
## Tam katlar kaydirmayla, aradaki kesir dogrusal (deterministik, tamsayi).
func density_permille(alt: int) -> int:
	var s := content.scenario
	var h := maxi(s.scale_height, 1)
	var d := s.drag_ref_altitude - alt
	var n := Fixed.div_floor(d, h)
	var r := d - n * h
	n = clampi(n, -20, 20)
	var base := (1000 << n) if n >= 0 else (1000 >> -n)
	if n < 0 and base == 0:
		return 0
	return base + base * r / h


## Hedef irtifayi ayarlar (adima yuvarlanir, sinirlara kisilir). Iticiler
## altinda calisir; yukarisi suruklemeyi azaltir, Dunya siparisini pahalandirir.
func _do_set_altitude(alt: int) -> bool:
	var s := content.scenario
	if _world != null or alt <= 0:
		return false
	var step_m := maxi(s.setpoint_step, 1)
	alt = clampi(Fixed.div_floor(alt + step_m / 2, step_m) * step_m, s.setpoint_min, s.setpoint_max)
	target_altitude = alt
	return true


## Irtifa fiyatli tedarikcinin (Dunya) bedel carpani (binde): ref irtifada
## 1000, her 100 km yukarisi binde price_permille_per_100km fazla.
func supplier_price_permille(supplier_id: String) -> int:
	var sup := content.get_supplier(supplier_id)
	if sup == null or not sup.altitude_priced:
		return 1000
	var s := content.scenario
	var w := world()
	var above := w.target_altitude - s.drag_ref_altitude
	return maxi(1000 + above * s.price_permille_per_100km / 100000, 100)


## Siparisin bedeli: icerik fiyati * irtifa carpani (yukari yuvarlanir).
func order_cost(supplier_id: String, items: Dictionary) -> int:
	var base := content.order_cost(supplier_id, items)
	if base < 0:
		return base
	return Fixed.div_ceil(base * supplier_price_permille(supplier_id), 1000)


## Bir iticinin bu kutlede itkisi (m/tick); itici tanimi yoksa 0.
func thrust_unit() -> int:
	for mid in content.module_order:
		var d := content.get_module(mid)
		if d.thrust_altitude > 0:
			return _mass_scaled(d.thrust_altitude)
	return 0


## Surukleme icin gereken itici sayisi (calisan iticilerin bu kadari olmali).
func thrusters_needed() -> int:
	var unit := thrust_unit()
	return 0 if unit <= 0 else Fixed.div_ceil(drag_per_tick, unit)


# ------------------------------------------------------------- sorgulamalar ---

## Dunya (Safak). Alt istasyonda dunyasi, Safak'ta kendisi.
func world() -> Sim:
	return self if _world == null else _world.get_ref()


## Us tipi yerden turer; yer degismedikce bir kez hesaplanir.
func base_type() -> int:
	if _base_site != site:
		_base_site = site
		var t := content.get_target(site)
		_base = BaseType.POWER if t != null and t.power else BaseType.MINE
	return BaseType.HOME if site == "" else _base


func is_home() -> bool:
	return site == ""


func is_mine() -> bool:
	return base_type() == BaseType.MINE


func is_power() -> bool:
	return base_type() == BaseType.POWER


## Us tipinin modul tanimlarindaki adi (ModuleDef.sites): "leo" Safak, "nea"
## maden, "power" guc ussu.
func site_kind() -> String:
	return SITE_KINDS[base_type()]


## Ayni ad, Sim kurulmadan (kayit okunurken): yerin kimliginden.
static func site_kind_of(content_db: ContentDb, site_id: String) -> String:
	if site_id == "":
		return SITE_KINDS[BaseType.HOME]
	var t := content_db.get_target(site_id)
	return SITE_KINDS[BaseType.POWER if t != null and t.power else BaseType.MINE]


## Istasyonun asteroidinden bu madde cikmaz (Safak'ta hep false). Yalniz bazi
## asteroitlerde bulunan maddeler sorulur: metal (demir ve nikel), PGM,
## nadir toprak. Su ve karbon her asteroitte vardir ya da gemiyle gelir; yakit,
## oksijen ve yapi taslari gemiyle gelir.
func rock_lacks(rid: String) -> bool:
	if site == "":
		return false
	var t := content.get_target(site)
	if t == null:
		return false
	match rid:
		"iron", "nickel":
			return t.metal_permille <= 0
		"pgm":
			return t.pgm_permille <= 0
		"ree":
			return t.ree_permille <= 0
	return false


## Bu asteroitte ise yaramayan modul (Akin, 2026-12-29: "Madenlerde o madenden
## cikmayan hammaddelerle ilgili binalar kurulmasin, rafineriler, depolar vs.
## Yakit depolari kurulmali tabii ki."): cikmayan maddeyi isler (girdisi), yalniz
## cikmayanlari ayirir ya da yalniz cikmayanlari depolar. Boyle modul burada
## KURULAMAZ (quick_block: SITE) ve tasarim menusunde gorunmez; zaten kurulu
## olan durur ve yeniden duzenlemede tasinir.
func rock_useless(def_id: String) -> bool:
	if site == "":
		return false
	var d := content.get_module(def_id)
	if d == null:
		return false
	if d.process != null:
		for rid in d.process.inputs.keys():
			if rock_lacks(String(rid)):
				return true
		if d.process.refines == "":
			return false
		for rid in d.process.refined():
			if not rock_lacks(rid):
				return false
		return true
	if d.category != "storage" or d.storage.is_empty():
		return false
	for rid in d.storage.keys():
		if not rock_lacks(String(rid)):
			return false
	return true


## Istasyon id'sinden istasyon: 0 = Safak.
func get_station(id: int) -> Sim:
	var w := world()
	if id == 0:
		return w
	for o in w.outposts:
		if o.station_id == id:
			return o
	return null


## Butun istasyonlar, id sirasinda.
func all_stations() -> Array:
	var w := world()
	var out: Array = [w]
	out.append_array(w.outposts)
	return out


## Adaydaki asteroit istasyonu (yoksa null).
func outpost_at(target_id: String) -> Sim:
	for o in world().outposts:
		if o.site == target_id:
			return o
	return null


## B5: dunyadaki herhangi bir istasyonda bu tipte modul KURULMUS mu (tasari
## degil)? Bir kez kurulmus olmasi yeter (docs/13). Yalniz kilometre tasi
## listesine bakar; modul listesi TARANMAZ (arayuz bunu her karede, modul
## basina birkac kez sorar). Listeyi _mark_built gunceller.
func has_built_anywhere(def_id: String) -> bool:
	return world().ever_built.has(def_id)


## Geminin tasarimi: modeli + aletleri + ek parcalari (turetilmis).
## Geminin tanimi: tasarimindan turetilir. Tasarimsiz gemi (test ve araclarin
## elle kurdugu) turunun hazir tasarimini kullanir.
func ship_def(sh: Ship) -> ContentDb.ShipDef:
	if sh.design.is_empty():
		return content.get_ship(sh.def_id)
	if sh.def == null or not is_same(sh.def_design, sh.design):
		sh.def = content.design_def(sh.design)
		sh.def_design = sh.design
	return sh.def


func get_ship(ship_id: int) -> Ship:
	for sh in world().ships:
		if sh.id == ship_id:
			return sh
	return null


## Bu istasyonun kizagindaki gemi (yoksa null).
func slipway_ship(slipway_id: int) -> Ship:
	for sh in world().ships:
		if sh.at == station_id and sh.slipway == slipway_id:
			return sh
	return null


## Bu adaya giden (ya da gitmek uzere ayarlanmis) cekirdek gemisi.
## Adaya giden cekirdek gemisi (istasyon kuracak). Arastirma gemisi sayilmaz:
## adayda istasyon kurulmasini engellemez.
func ship_heading_to(target_id: String) -> Ship:
	for sh in world().ships:
		if sh.target == target_id and not is_research_ship(sh):
			return sh
	return null


func get_module(module_id: int) -> StationModule:
	if _scan != null:
		return _scan.by_id.get(module_id)
	for m in modules:
		if m.id == module_id:
			return m
	return null


func module_at(x: int, y: int) -> StationModule:
	var id: int = int(_grid.get(_key(x, y), 0))
	return null if id == 0 else get_module(id)


func instance_count(def_id: String) -> int:
	return int(_instance_count.get(def_id, 0))


func amount_of(resource_id: String) -> int:
	return int(store.get(resource_id, 0))


## Onaylanmis ama henuz malzemesi gelmemis modullerin (ve bu istasyonun
## kizaginda malzeme bekleyen gemilerin) toplam faturasi.
func pending_bill() -> Dictionary:
	var bill := {}
	for m in modules:
		if m.state != ModuleState.AWAITING:
			continue
		var left: Dictionary = m.bill_left(content.get_module(m.def_id).cost)
		for rid in left.keys():
			bill[rid] = int(bill.get(rid, 0)) + int(left[rid])
	for sh in world().ships:
		if sh.state == ShipState.AWAITING and sh.at == station_id:
			# Yeni gemide butun bedel, yukseltmede surumlerin farki (_ship_build gibi).
			var cost := ship_bill(sh)
			for rid in cost.keys():
				bill[rid] = int(bill.get(rid, 0)) + maxi(int(cost[rid]) - int(sh.staged.get(rid, 0)), 0)
	var rb := robot_bill()
	for rid in rb.keys():
		bill[rid] = int(bill.get(rid, 0)) + int(rb[rid])
	return bill


## Faturanin stokla karsilanamayan kismi — siparis dugmesi bunu ismarlar.
## Yolda olan siparisler de dusulur, yoksa oyuncu ayni malzemeyi iki kez alir.
func shortfall() -> Dictionary:
	return _short_of(pending_bill())


## Bir faturanin stokla ve yoldaki siparislerle karsilanamayan kismi.
func _short_of(need: Dictionary) -> Dictionary:
	var out := {}
	for rid in content.block_order:
		var missing := int(need.get(rid, 0)) - amount_of(rid) - incoming_of(rid)
		if missing > 0:
			out[rid] = missing
	return out


## Kuyruga eklenecek faturanin satin alinmasi gereken kismi: stok ve yoldaki
## yapi taslari once sirada bekleyenlere ayrilir, artani bu faturaya gider.
func extra_shortfall(bill: Dictionary) -> Dictionary:
	var need := pending_bill()
	var before := _short_of(need)
	for rid in bill.keys():
		need[rid] = int(need.get(rid, 0)) + int(bill[rid])
	var after := _short_of(need)
	var out := {}
	for rid in after.keys():
		var n := int(after[rid]) - int(before.get(rid, 0))
		if n > 0:
			out[rid] = n
	return out


## Modul siradan kaldirilirsa artik satin alinmasi gerekmeyen yapi taslari.
func shortfall_freed(module_id: int) -> Dictionary:
	var m := get_module(module_id)
	if m == null or m.state != ModuleState.AWAITING:
		return {}
	var need := pending_bill()
	var before := _short_of(need)
	var left := m.bill_left(content.get_module(m.def_id).cost)
	for rid in left.keys():
		need[rid] = int(need.get(rid, 0)) - int(left[rid])
	var after := _short_of(need)
	var out := {}
	for rid in before.keys():
		var n := int(before[rid]) - int(after.get(rid, 0))
		if n > 0:
			out[rid] = n
	return out


## Yapi taslarinin bugunku kredi karsiligi: bilesen hattinin fiyati (irtifa
## carpaniyla) ve roket dolusu basina kargo ucreti. Hat yoksa 0.
func blocks_value(items: Dictionary) -> int:
	return int(blocks_breakdown(items).get("total", 0))


## Siparisi roketlere boler: her parca hattin tasima sinirina (kalkis agirligi)
## sigar. Her kapsule once kalemlerin payi (hafiften agira; elektronik son
## kapsule kalmasin), sonra kalan yere sirayla ne sigarsa konur. Hattin
## satmadigi kalem atlanir; tek birimi bile sigmayan kalem de.
func capsule_split(sid: String, items: Dictionary) -> Array:
	var s := content.get_supplier(sid)
	if s == null:
		return []
	var order: Array = content.block_order.duplicate()
	var rest: Array = items.keys()
	rest.sort()
	for rid in rest:
		if not order.has(rid):
			order.append(rid)
	var left := {}
	var light: Array = []
	for rid in order:
		var r := content.get_resource(String(rid))
		if r != null and int(items.get(rid, 0)) > 0 and s.sells(String(rid)):
			left[rid] = int(items[rid])
			light.append([r.launch() * 1000 / maxi(r.scale, 1), order.find(rid), rid])
	if left.is_empty():
		return []
	var load := supplier_payload(sid)
	if s.max_payload <= 0 or load <= 0:
		return [left]
	light.sort()
	var out: Array = []
	while not left.is_empty():
		var caps := maxi(Fixed.div_ceil(content.order_launch(left), load), 1)
		var cap := {}
		for pass_no in 2:
			for e in (light if pass_no == 0 else order):
				var rid: String = String(e[2]) if pass_no == 0 else String(e)
				if not left.has(rid):
					continue
				var r := content.get_resource(rid)
				var room := load - content.order_launch(cap)
				var fits := room * maxi(r.scale, 1) / maxi(r.launch(), 1)
				var want := Fixed.div_ceil(int(left[rid]), caps) if pass_no == 0 else int(left[rid])
				var take := mini(want, fits)
				if take <= 0:
					continue
				cap[rid] = int(cap.get(rid, 0)) + take
				left[rid] = int(left[rid]) - take
				if int(left[rid]) <= 0:
					left.erase(rid)
		if cap.is_empty():
			break
		var sorted := {}
		for rid in order:
			if cap.has(rid):
				sorted[rid] = int(cap[rid])
		out.append(sorted)
	return out


## Yapi taslarini bilesen hattindan getirmenin dokumu (gosterim icin): kac
## sefer, toplam agirlik, mal ve tasima bedeli; kalem kalem adet, agirlik, mal
## ve tasima payi. Tasima bedeli kalemlere agirlik payiyla dagitilir (son kalem
## kalani alir; toplam tutar). Hat yoksa ya da satilan kalem yoksa {}.
## known_trips > 0: sefer sayisi verilir (ismarlanacak kapsuller belliyse).
## { supplier, trips, load, kg, goods, freight, total, rows: [{ rid, amount, kg, goods, freight }] }
func blocks_breakdown(items: Dictionary, known_trips := 0) -> Dictionary:
	var w := world()
	var sid := w.comp_supplier()
	var s := content.get_supplier(sid)
	if s == null:
		return {}
	var order: Array = content.block_order.duplicate()
	var rest: Array = items.keys()
	rest.sort()
	for rid in rest:
		if not order.has(rid):
			order.append(rid)
	var rows: Array = []
	var kg_total := 0
	var base := 0
	for rid in order:
		var n := int(items.get(rid, 0))
		if n <= 0 or not s.sells(String(rid)):
			continue
		var one := { rid: n }
		var kg := content.order_launch(one)
		var price := content.order_cost(sid, one) - s.cargo_fee
		rows.append({ "rid": String(rid), "amount": n, "kg": kg, "goods": price })
		kg_total += kg
		base += price
	if rows.is_empty():
		return {}
	var load := w.supplier_payload(sid)
	var sold := {}
	for row in rows:
		sold[row["rid"]] = int(row["amount"])
	var trips := known_trips if known_trips > 0 else maxi(w.capsule_split(sid, sold).size(), 1)
	var pm := w.supplier_price_permille(sid)
	var total := Fixed.div_ceil((base + trips * s.cargo_fee) * pm, 1000)
	var goods := 0
	for row in rows:
		row["goods"] = int(row["goods"]) * pm / 1000
		goods += int(row["goods"])
	var freight := total - goods
	var left := freight
	for i in rows.size():
		var row: Dictionary = rows[i]
		var part := left if i == rows.size() - 1 else freight * int(row["kg"]) / maxi(kg_total, 1)
		row["freight"] = part
		left -= part
	return { "supplier": sid, "trips": trips, "load": load, "kg": kg_total,
		"goods": goods, "freight": freight, "total": total, "rows": rows }


## Defterde yatirim sayilan kalemler: isletme gelirine katilmaz.
const CAPITAL_BOOKS := ["order_comp", "freight_comp", "invest", "license", "institute", "hire", "refund"]
const BUILD_PAYBACK_DAYS := 20      ## isletme geliri bu kadar gunde karsilarsa sorulmaz
const BUILD_ASK_MIN := 50000        ## bundan ucuz insaat hic sorulmaz


## Isletmenin gunluk net geliri: son gunlerin satislari eksi maas, faiz, su ve
## yakit (bilesen alimi ve yatirimlar haric). En az bir gunle bolunur: ilk
## saatlerin tek satisi gunluk gelir sanilmasin.
func operating_per_day() -> int:
	var w := world()
	var days := mini(w.ledger.size(), LEDGER_DAYS)
	if days == 0:
		return 0
	var total := 0
	for i in days:
		var day: Dictionary = w.ledger[i]
		for k in day.keys():
			if not CAPITAL_BOOKS.has(String(k)):
				total += int(day[k])
	var ticks := (days - 1) * Fixed.TICKS_PER_DAY + w.tick % Fixed.TICKS_PER_DAY
	return total * Fixed.TICKS_PER_DAY / maxi(ticks, Fixed.TICKS_PER_DAY)


## Insaat faturasinin kasaya yuku. cash: satin alinacak yapi taslarinin
## bedeli; queued: siradakilerin henuz alinmamis yapi taslari; room: borca
## girmeden ve isletme geliriyle BUILD_PAYBACK_DAYS gunde karsilanabilecek
## tutar; after: hepsi alininca bakiye; heavy: oyuncuya sorulmali mi.
func build_burden(bill: Dictionary) -> Dictionary:
	var w := world()
	var cash := blocks_value(extra_shortfall(bill))
	var queued := blocks_value(shortfall())
	var net := operating_per_day()
	var room := maxi(w.credits - queued, 0) + maxi(net, 0) * BUILD_PAYBACK_DAYS
	return { "cash": cash, "queued": queued, "net": net, "room": room,
		"after": w.credits - queued - cash, "heavy": cash >= BUILD_ASK_MIN and cash > room }


func planned_count() -> int:
	var n := 0
	for m in modules:
		if m.state == ModuleState.PLANNED:
			n += 1
	return n


func awaiting_count() -> int:
	var n := 0
	for m in modules:
		if m.state == ModuleState.AWAITING:
			n += 1
	return n


func berth_total() -> int:
	var n := 0
	for m in modules:
		if m.is_built() and m.enabled and content.get_module(m.def_id).port_area == 0:
			n += content.get_module(m.def_id).berths
	return n


## Yorunge dongusunde bir sonraki golge/isik gecisine kalan tick.
func ticks_to_orbit_change() -> int:
	var phase := tick % Fixed.ORBIT_TICKS
	if phase < Fixed.ORBIT_SUNLIT_TICKS:
		return Fixed.ORBIT_SUNLIT_TICKS - phase
	return Fixed.ORBIT_TICKS - phase


## Hucre anahtari: y * KEY_ROW + x. Komsular toplamayla bulunur (dogu +1, bati
## -1, guney +KEY_ROW, kuzey -KEY_ROW) ve anahtar sirasi (y, x) sirasidir;
## |x| < 2^31 icin tektir. 2026-12-28'e kadar "x:y" dizesiydi: her izgara
## sorgusu bir dize kuruyordu ve yer aramasinin en buyuk payi buydu.
const KEY_ROW := 4294967296
## Dort komsu, Fixed.DIRS sirasinda (kuzey, dogu, guney, bati).
const KEY_STEP: Array[int] = [-KEY_ROW, 1, KEY_ROW, -1]
const STEP_X: Array[int] = [0, 1, 0, -1]
const STEP_Y: Array[int] = [-1, 0, 1, 0]

func _key(x: int, y: int) -> int:
	return y * KEY_ROW + x


## Cizelgenin kayda giren hali. Emir verilip zaman ilerlemediyse isaret kalir.
func _line_dict() -> Dictionary:
	var out := _line_saved.duplicate(true) if _line == null else _line.save()
	if _touched and not out.is_empty():
		out["touched"] = true
	return out


## Durumun bagimsiz bir kopyasi. Sunum katmani tasarim modunda taslaklari
## bunun uzerinde dener: gercek kosuya dokunmadan "bu modul buraya takilir mi?"
## sorusu, kurallarin TEK sahibi olan bu siniftan cevaplanir. Kopya ayni
## eylemlerle ayni kimlikleri uretir; kabulde eylemler gercek kosuya aynen uygulanir.
##
## Kopya kayit bicimi uzerinden kurulur: durum alanlarinin listesi tek yerde
## (to_dict) durur, kopya ile kayit birbirinden ayrisamaz.
func clone() -> Sim:
	return Sim.from_dict(content, to_dict())


# ------------------------------------------------------------------- kayit ---

## Durum kaydinin bicim surumu. Alan EKLEMEK surum artirmaz: from_dict eksik
## alana yeni kosunun degerini verir. Bir alanin ANLAMI degisirse artar ve
## eski kayitlar reddedilir.
const STATE_VERSION := 2

## Simulasyonun tam durumu, yalnizca int / bool / String / Array / Dictionary
## ile. Anahtarlar degisken adlaridir; tests/test_save.gd her durum
## degiskeninin burada oldugunu dogrular. Icerik (ContentDb) kayda girmez:
## yukleyen taraf kendi icerigini verir.
func to_dict() -> Dictionary:
	var mods: Array = []
	for m in modules:
		mods.append({
			"id": m.id,
			"def_id": m.def_id,
			"x": m.x,
			"y": m.y,
			"state": m.state,
			"stall_reason": m.stall_reason,
			"build_progress": m.build_progress,
			"pace": m.pace,
			"enabled": m.enabled,
			"opt": m.opt,
			"alt": m.alt,
			"zone_dir": m.zone_dir,
			"foot_dir": m.foot_dir,
			"replaces": m.replaces,
			"left": m.left,
			"staged": m.staged.duplicate(),
		})
	var ords: Array = []
	for o in orders:
		ords.append({
			"id": o.id,
			"supplier_id": o.supplier_id,
			"items": o.items.duplicate(),
			"cost": o.cost,
			"arrive_tick": o.arrive_tick,
			"state": o.state,
			"berth_module": o.berth_module,
			"dock_tick": o.dock_tick,
			"price_permille": o.price_permille,
		})
	var outs: Array = []
	for o in outposts:
		outs.append(o.to_dict())
	var shs: Array = []
	for sh in ships:
		shs.append({
			"id": sh.id,
			"def_id": sh.def_id,
			"state": sh.state,
			"stall": sh.stall,
			"phase": sh.phase,
			"at": sh.at,
			"slipway": sh.slipway,
			"progress": sh.progress,
			"staged": sh.staged.duplicate(),
			"target": sh.target,
			"route": sh.route,
			"routes": sh.routes.duplicate(),
			"next_route": sh.next_route,
			"leg": sh.leg,
			"manifest": sh.manifest,
			"deliver": sh.deliver.duplicate(),
			"bring": sh.bring.duplicate(),
			"fast": sh.fast,
			"auto": sh.auto,
			"hurry": sh.hurry,
			"from_station": sh.from_station,
			"depart_tick": sh.depart_tick,
			"arrive_tick": sh.arrive_tick,
			"cargo": sh.cargo.duplicate(),
			"fuel": sh.fuel,
			"berth": sh.berth,
			"design": sh.design.duplicate(true),
			"recall": sh.recall,
			"turn_tick": sh.turn_tick,
			"leg_fuel": sh.leg_fuel,
			"fuel_order": sh.fuel_order,
			"fuel_order_tick": sh.fuel_order_tick,
			"refit": sh.refit.duplicate(true),
		})
	return {
		"version": STATE_VERSION,
		"rng": rng.get_state(),
		"tick": tick,
		"start_date": start_date,
		"modules": mods,
		"_grid": _grid.duplicate(),
		"_next_id": _next_id,
		"_instance_count": _instance_count.duplicate(),
		"store": store.duplicate(),
		"store_capacity": store_capacity.duplicate(),
		"credits": credits,
		"debt_minutes": debt_minutes,
		"interest_last": interest_last,
		"interest_total": interest_total,
		"ledger": ledger.duplicate(true),
		"ledger_day": ledger_day,
		"haul": haul.duplicate(true),
		"orders": ords,
		"_next_order_id": _next_order_id,
		"port_locked": port_locked,
		"power_generated": power_generated,
		"power_used": power_used,
		"battery_charge": battery_charge,
		"battery_capacity": battery_capacity,
		"array_mw": array_mw,
		"beam_mw": beam_mw,
		"beam_need": beam_need,
		"beam_share": beam_share,
		"brownout": brownout,
		"shade_dark": shade_dark,
		"heat_generated": heat_generated,
		"heat_capacity": heat_capacity,
		"overheat": overheat,
		"power_limited": power_limited,
		"use_rate": use_rate.duplicate(),
		"heat_limited": heat_limited,
		"altitude": altitude,
		"target_altitude": target_altitude,
		"air_density": air_density,
		"thrust_per_tick": thrust_per_tick,
		"thrust_used": thrust_used,
		"thrust_burn": thrust_burn,
		"deorbited": deorbited,
		"drag_per_tick": drag_per_tick,
		"station_mass": station_mass,
		"sunlit": sunlit,
		"rules": rules.duplicate(true),
		"sell_rules": sell_rules.duplicate(),
		"market": market.duplicate(),
		"buyer_state": buyer_state,
		"buyer_tick": buyer_tick,
		"buyer_port": buyer_port,
		"buyer_last": buyer_last.duplicate(true),
		"delivered": delivered.duplicate(true),
		"delivered_month": delivered_month,
		"delivered_total": delivered_total.duplicate(),
		"goals_met": goals_met.duplicate(),
		"unlocked": _sorted_keys(unlocked),
		"licenses": _sorted_keys(licenses),
		"ever_built": _sorted_keys(ever_built),
		"research": research.duplicate(),
		"research_progress": research_progress.duplicate(),
		"research_queue": research_queue.duplicate(),
		"institute_level": institute_level,
		"institute_budget": institute_budget,
		"institute_upgrade_at": institute_upgrade_at,
		"institute_unpaid": institute_unpaid,
		"research_rate": research_rate,
		"anomalies_solved": _sorted_keys(anomalies_solved),
		"anomaly_progress": anomaly_progress.duplicate(),
		"station_id": station_id,
		"site": site,
		"outposts": outs,
		"_next_station_id": _next_station_id,
		"ships": shs,
		"_next_ship_id": _next_ship_id,
		"grade_water": grade_water,
		"grade_carbon": grade_carbon,
		"grade_metal": grade_metal,
		"grade_nickel": grade_nickel,
		"vent_excess": vent_excess,
		"start_id": start_id,
		"grade_pgm": grade_pgm,
		"grade_ree": grade_ree,
		"robots_built": robots_built,
		"robots_queued": robots_queued,
		"crew": crew,
		"crew_incoming": crew_incoming.duplicate(true),
		"crew_supplied": crew_supplied,
		"science_share": science_share,
		"line": _line_dict(),
		"build_order": build_order.duplicate(),
		"auto_water": auto_water,
		"comp_buy_pct": comp_buy_pct,
		"comp_sell_pct": comp_sell_pct,
		"fluid_limits": fluid_limits.duplicate(true),
		"fluid_wait": fluid_wait.duplicate(),
		"auto_comp_buy": auto_comp_buy,
		"auto_comp_sell": auto_comp_sell,
		"comp_wait": comp_wait.duplicate(),
		"limits": limits.duplicate(true),
		"outpost_limits": outpost_limits.duplicate(true),
		"limits_own": limits_own,
		"mine_comp": true,
		"mine_water": mine_water,
		"auto_log": auto_log.duplicate(true),
		"asteroids_found": asteroids_found,
		"nea_found": nea_found.duplicate(),
		"nea_search_pts": nea_search_pts,
		"work_robots": work_robots,
		"work_crew": work_crew,
	}


## to_dict() ciktisindan durumu kurar. Deger JSON'dan gelmis olabilir (sayilar
## orada ondalikli okunur), bu yuzden her alan acikca tamsayiya cevrilir.
## Surum tutmuyorsa ya da kayittaki bir modul tipi icerikte yoksa null doner:
## yarim kurulmus bir simulasyon sessizce yanlis oynar.
static func from_dict(content_db: ContentDb, d: Dictionary, world: Sim = null) -> Sim:
	if int(d.get("version", 0)) != STATE_VERSION:
		return null
	var site_id := String(d.get("site", ""))
	if site_id != "" and (world == null or content_db.get_target(site_id) == null):
		return null
	var s := Sim.new(content_db, site_id, world)
	s.rng.set_state(int(d.get("rng", s.rng.get_state())))
	s.tick = int(d.get("tick", s.tick))
	s.start_date = String(d.get("start_date", ""))
	var migrated := false
	var retired: Array = []     ## [kalkan modul, yerine konan dolgu] ciftleri
	if d.has("modules"):
		s.modules = []
		for e in d["modules"]:
			var def_id := String(e.get("def_id", ""))
			if def_id == "mining_core" and content_db.get_module("anchor") != null:
				def_id = "anchor"
				migrated = true
			var twin := retired_twin(content_db, def_id)
			if twin != "":
				retired.append([def_id, twin])
				def_id = twin
			var fill := retired_fill(content_db, def_id, site_id)
			if fill != "":
				retired.append([def_id, fill])
				def_id = fill
			if content_db.get_module(def_id) == null:
				return null
			var m := StationModule.new()
			m.id = int(e.get("id", 0))
			m.def_id = def_id
			m.x = int(e.get("x", 0))
			m.y = int(e.get("y", 0))
			if fill != "":
				# Kalkan modulun yerinde kurulu, yalin bir dolgu parca durur:
				# insaat durumu, alan yonu, tasinmis malzeme onunla gider.
				m.state = ModuleState.IDLE
				s.modules.append(m)
				continue
			m.state = int(e.get("state", ModuleState.PLANNED))
			m.stall_reason = int(e.get("stall_reason", StallReason.NONE))
			m.build_progress = int(e.get("build_progress", 0))
			m.pace = int(e.get("pace", 0))
			m.enabled = bool(e.get("enabled", true))
			m.opt = bool(e.get("opt", false))
			m.alt = bool(e.get("alt", false))
			m.zone_dir = String(e.get("zone_dir", ""))
			m.foot_dir = String(e.get("foot_dir", ""))
			m.replaces = bool(e.get("replaces", false))
			m.left = bool(e.get("left", false))
			var stg: Dictionary = e.get("staged", {})
			for rid in stg.keys():
				m.staged[String(rid)] = int(stg[rid])
			s.modules.append(m)
	# Izgara kayittan okunmaz: modullerden yeniden kurulur.
	s._rebuild_grid()
	s._next_id = int(d.get("_next_id", s._next_id))
	if d.has("_instance_count"):
		s._instance_count = _int_map(d["_instance_count"])
	if migrated:
		s._migrate_mining_core()
	for pair: Array in retired:
		var old := String(pair[0])
		var left_n := int(s._instance_count.get(old, 1)) - 1
		if left_n > 0:
			s._instance_count[old] = left_n
		else:
			s._instance_count.erase(old)
		s._instance_count[pair[1]] = int(s._instance_count.get(pair[1], 0)) + 1
	s._drop_small_footprints()
	s._ensure_capsule_dock()
	if d.has("store"):
		s.store = _int_map(d["store"])
		_retire_resources(content_db, s.store)
	if d.has("store_capacity"):
		s.store_capacity = _int_map(d["store_capacity"])
	s.credits = int(d.get("credits", s.credits))
	s.debt_minutes = int(d.get("debt_minutes", 0))
	s.interest_last = int(d.get("interest_last", 0))
	s.interest_total = int(d.get("interest_total", 0))
	s.ledger = []
	for e in d.get("ledger", []):
		s.ledger.append(_int_map(e))
	s.ledger_day = int(d.get("ledger_day", 0))
	s.haul = []
	for e in d.get("haul", []):
		s.haul.append(_int_map(e))
	if d.has("orders"):
		s.orders = []
		for e in d["orders"]:
			var o := Order.new()
			o.id = int(e.get("id", 0))
			o.supplier_id = String(e.get("supplier_id", ""))
			o.items = _int_map(e.get("items", {}))
			o.cost = int(e.get("cost", 0))
			o.arrive_tick = int(e.get("arrive_tick", 0))
			o.state = int(e.get("state", OrderState.TRANSIT))
			o.berth_module = int(e.get("berth_module", 0))
			o.dock_tick = int(e.get("dock_tick", 0))
			o.price_permille = int(e.get("price_permille", 1000))
			s.orders.append(o)
	s._next_order_id = int(d.get("_next_order_id", s._next_order_id))
	s.port_locked = bool(d.get("port_locked", s.port_locked))
	s.power_generated = int(d.get("power_generated", s.power_generated))
	s.power_used = int(d.get("power_used", s.power_used))
	s.battery_charge = int(d.get("battery_charge", s.battery_charge))
	s.battery_capacity = int(d.get("battery_capacity", s.battery_capacity))
	s.array_mw = int(d.get("array_mw", 0))
	s.beam_mw = int(d.get("beam_mw", 0))
	s.beam_need = int(d.get("beam_need", 0))
	s.beam_share = int(d.get("beam_share", 0))
	s.brownout = bool(d.get("brownout", s.brownout))
	s.shade_dark = bool(d.get("shade_dark", false))
	s.heat_generated = int(d.get("heat_generated", s.heat_generated))
	s.heat_capacity = int(d.get("heat_capacity", s.heat_capacity))
	s.overheat = bool(d.get("overheat", s.overheat))
	s.power_limited = bool(d.get("power_limited", s.power_limited))
	for rid in (d.get("use_rate", {}) as Dictionary).keys():
		s.use_rate[String(rid)] = int(d["use_rate"][rid])
	s.heat_limited = bool(d.get("heat_limited", s.heat_limited))
	s.altitude = int(d.get("altitude", s.altitude))
	s.target_altitude = int(d.get("target_altitude", s.target_altitude))
	s.air_density = int(d.get("air_density", s.air_density))
	s.thrust_per_tick = int(d.get("thrust_per_tick", s.thrust_per_tick))
	s.thrust_used = int(d.get("thrust_used", 0))
	s.thrust_burn = int(d.get("thrust_burn", 0))
	s.deorbited = bool(d.get("deorbited", false))
	s.drag_per_tick = int(d.get("drag_per_tick", s.drag_per_tick))
	s.station_mass = int(d.get("station_mass", s.station_mass))
	s.sunlit = bool(d.get("sunlit", s.sunlit))
	var raw_rules: Dictionary = d.get("rules", {})
	for rid in raw_rules.keys():
		var r: Array = raw_rules[rid]
		if content_db.get_resource(String(rid)) != null and not content_db.is_local(String(rid)) and r.size() == 2:
			s.rules[String(rid)] = [int(r[0]), int(r[1])]
	var raw_sell: Dictionary = d.get("sell_rules", {})
	for rid in raw_sell.keys():
		if content_db.scenario.buyer.sells(String(rid)) and not FLUIDS.has(String(rid)):
			s.sell_rules[String(rid)] = int(raw_sell[rid])
	var raw_market: Dictionary = d.get("market", {})
	for rid in raw_market.keys():
		if content_db.get_resource(String(rid)) != null:
			s.market[String(rid)] = int(raw_market[rid])
	s.buyer_state = clampi(int(d.get("buyer_state", 0)), 0, BuyerState.LOADING)
	s.buyer_tick = int(d.get("buyer_tick", 0))
	s.buyer_port = int(d.get("buyer_port", 0))
	var raw_last: Dictionary = d.get("buyer_last", {})
	if not raw_last.is_empty():
		var items := {}
		var raw_items: Dictionary = raw_last.get("items", {})
		for rid in raw_items.keys():
			items[String(rid)] = int(raw_items[rid])
		s.buyer_last = { "tick": int(raw_last.get("tick", 0)), "credits": int(raw_last.get("credits", 0)),
			"items": items, "port": int(raw_last.get("port", 0)) }
	var raw_del: Dictionary = d.get("delivered", {})
	for rid in raw_del.keys():
		var row: Array = raw_del[rid]
		if content_db.get_resource(String(rid)) != null and row.size() == DELIVERY_MONTHS + 1:
			s.delivered[String(rid)] = row.map(func(v: Variant) -> int: return int(v))
	s.delivered_month = int(d.get("delivered_month", 0))
	var raw_total: Dictionary = d.get("delivered_total", {})
	for rid in raw_total.keys():
		if content_db.get_resource(String(rid)) != null:
			s.delivered_total[String(rid)] = int(raw_total[rid])
	var raw_goals: Dictionary = d.get("goals_met", {})
	for gid in raw_goals.keys():
		s.goals_met[String(gid)] = int(raw_goals[gid])
	for lid in d.get("licenses", []):
		if content_db.get_license(String(lid)) != null:
			s.licenses[String(lid)] = true
	# Sim.new() varsayilan baslangicin modullerini isaretledi: liste kayittan gelir.
	s.ever_built.clear()
	for mid in d.get("ever_built", []):
		var built := String(mid)
		if content_db.get_module(built) == null:
			built = retired_twin(content_db, built)    # kalkan modulun esi kurulmus sayilir
		if content_db.get_module(built) != null:
			s.ever_built[built] = true
	for key in ["research", "research_progress"]:
		var src: Dictionary = d.get(key, {})
		var dst: Dictionary = s.get(key)
		for nid in src.keys():
			if content_db.get_science(String(nid)) != null:
				dst[String(nid)] = int(src[nid])
	# Kalkan arastirmanin esi: bitmis seviye esine gecer (yarim kalan duser).
	var old_research: Dictionary = d.get("research", {})
	for nid: String in RETIRED_SCIENCE.keys():
		var twin := String(RETIRED_SCIENCE[nid])
		if old_research.has(nid) and content_db.get_science(nid) == null and content_db.get_science(twin) != null:
			s.research[twin] = maxi(int(s.research.get(twin, 0)), int(old_research[nid]))
	s._effects_valid = false    # kurulurken arastirmasiz hesaplanmisti
	# Eski kayit: yer basina iki sira (D, Y) tek siraya eklenir; asama sayaci
	# (research_stage) okunmaz, suren seviyenin puani kalir.
	var rq: Variant = d.get("research_queue", [])
	var queued: Array = []
	if rq is Dictionary:
		for p in ["D", "Y"]:
			queued.append_array((rq as Dictionary).get(p, []))
	elif rq is Array:
		queued = rq
	for nid in queued:
		if content_db.get_science(String(nid)) != null and not s.research_queue.has(String(nid)):
			s.research_queue.append(String(nid))
	s.institute_level = int(d.get("institute_level", 0))
	s.institute_budget = int(d.get("institute_budget", 0))
	s.institute_upgrade_at = int(d.get("institute_upgrade_at", 0))
	s.institute_unpaid = bool(d.get("institute_unpaid", false))
	var rate: Variant = d.get("research_rate", 0)
	if rate is Dictionary:
		for p in (rate as Dictionary).keys():
			s.research_rate += int((rate as Dictionary)[p])
	else:
		s.research_rate = int(rate)
	for aid in d.get("anomalies_solved", []):
		if content_db.get_anomaly(String(aid)) != null:
			s.anomalies_solved[String(aid)] = true
	var ap: Dictionary = d.get("anomaly_progress", {})
	for aid in ap.keys():
		if content_db.get_anomaly(String(aid)) != null:
			s.anomaly_progress[String(aid)] = int(ap[aid])
	for sid in d.get("unlocked", []):
		if content_db.get_supplier(String(sid)) != null:
			s.unlocked[String(sid)] = true
	s.station_id = int(d.get("station_id", s.station_id))
	s.grade_water = int(d.get("grade_water", 0))
	s.grade_carbon = int(d.get("grade_carbon", 0))
	s.grade_metal = int(d.get("grade_metal", 0))
	s.grade_nickel = int(d.get("grade_nickel", 0))
	s.vent_excess = bool(d.get("vent_excess", false))
	s.start_id = String(d.get("start_id", s.start_id))
	s.grade_pgm = int(d.get("grade_pgm", 0))
	s.grade_ree = int(d.get("grade_ree", 0))
	s.robots_built = int(d.get("robots_built", 0))
	s.robots_queued = int(d.get("robots_queued", 0))
	s.crew = int(d.get("crew", 0))
	for e in d.get("crew_incoming", []):
		s.crew_incoming.append({ "n": int(e.get("n", 0)), "arrive": int(e.get("arrive", 0)) })
	s.crew_supplied = bool(d.get("crew_supplied", true))
	s.science_share = clampi(int(d.get("science_share", 500)), 0, 1000)
	s._line_saved = _whole(d.get("line", {}))
	s._touched = bool(s._line_saved.get("touched", false))
	s._line_saved.erase("touched")
	for mid in d.get("build_order", []):
		s.build_order.append(int(mid))
	s.auto_water = bool(d.get("auto_water", false))
	# Eski kayitlarda sinirlar adetti: varsayilan yuzdelere doner.
	s.comp_buy_pct = clampi(int(d.get("comp_buy_pct", 20)), 0, 100)
	s.comp_sell_pct = clampi(int(d.get("comp_sell_pct", 80)), s.comp_buy_pct, 100)
	var raw_fw: Dictionary = d.get("fluid_wait", {})
	for rid in raw_fw.keys():
		if FLUIDS.has(String(rid)):
			s.fluid_wait[String(rid)] = int(raw_fw[rid])
	var raw_fluid: Dictionary = d.get("fluid_limits", {})
	for rid in raw_fluid.keys():
		var f: Dictionary = raw_fluid[rid]
		if FLUIDS.has(String(rid)) and f is Dictionary:
			var sp := clampi(int(f.get("sell", 20)), FLUID_SELL_MIN_PCT, 100)
			s.fluid_limits[String(rid)] = { "buy": clampi(int(f.get("buy", 0)), 0, sp), "sell": sp,
				"auto_buy": bool(f.get("auto_buy", false)), "auto_sell": bool(f.get("auto_sell", true)) }
	s.auto_comp_buy = bool(d.get("auto_comp_buy", false))
	s.auto_comp_sell = bool(d.get("auto_comp_sell", false))
	s.outpost_limits.clear()
	for pair in [["limits", s.limits], ["outpost_limits", s.outpost_limits]]:
		var raw_lim: Dictionary = d.get(String(pair[0]), {})
		var dst: Dictionary = pair[1]
		for k in raw_lim.keys():
			var v: Array = raw_lim[k]
			# Grubu kalmayan kaynagin (regolit) ve kalkan grubun siniri dusurulur.
			if String(k).begins_with("r:") and limit_group(String(k).substr(2)) == "":
				continue
			if not String(k).begins_with("r:") and not LIMIT_GROUPS.has(String(k)):
				continue
			if v is Array and v.size() >= 2:
				var lo := clampi(int(v[0]), 0, 100)
				var hi := clampi(int(v[1]), lo, 100)
				dst[String(k)] = [lo, hi]
				if v.size() > 2:
					dst[String(k)].append(0 if int(v[2]) <= 0 else clampi(int(v[2]), lo, hi))
	# Ortak sinirdan once kendi siniri olan asteroit ayri ayarli sayilir.
	s.limits_own = bool(d.get("limits_own", not s.limits.is_empty() and d.get("site", "") != ""))
	# Madenlerin %90 bilesen istegi yokken yazilmis kayit: konmamissa eklenir.
	if not bool(d.get("mine_comp", false)):
		var own: Dictionary = s.outpost_limits if String(d.get("site", "")) == "" else s.limits
		if (String(d.get("site", "")) == "" or s.limits_own) and not own.has("comp"):
			own["comp"] = MINE_COMP_LIMIT.duplicate()
	s.mine_water = bool(d.get("mine_water", false))
	for e in d.get("auto_log", []):
		if e is Array and e.size() == 2:
			s.auto_log.append([int(e[0]), int(e[1])])
	var cw: Dictionary = d.get("comp_wait", {})
	for k in cw.keys():
		s.comp_wait[String(k)] = int(cw[k])
	# Aramadan onceki kayitlarda adaylar hep gorunurdu.
	s.asteroids_found = bool(d.get("asteroids_found", true))
	for id in d.get("nea_found", []):
		s.nea_found.append(String(id))
	s.nea_search_pts = int(d.get("nea_search_pts", 0))
	s.work_robots = int(d.get("work_robots", 0))
	s.work_crew = int(d.get("work_crew", 0))
	s._next_station_id = int(d.get("_next_station_id", s._next_station_id))
	s._next_ship_id = int(d.get("_next_ship_id", s._next_ship_id))
	for e in d.get("outposts", []):
		var o := Sim.from_dict(content_db, e, s)
		if o == null:
			return null
		s.outposts.append(o)
	# Kurulu duran her modulun tipi listede olsun (yuklemede bir kez; oyun
	# akisinda _mark_built yazar, modul listesi taranmaz).
	if world == null:
		s._note_built()
	for e in d.get("ships", []):
		var def_id := String(e.get("def_id", ""))
		# Metan tankeri artik tankerin surumu (docs/11 G14).
		if def_id == "methane_tanker":
			def_id = "tanker"
		if content_db.get_ship(def_id) == null:
			return null
		# Izgara tasarimindan onceki kayitlarin gemileri silinir (docs/11 G8).
		# Bos tasarim: elle kurulmus (test/arac) gemi, turunun hazir tasarimi.
		if not e.has("design"):
			continue
		var raw_design := ContentDb.canon_design(e["design"])
		if not raw_design.is_empty() and (content_db.design_error(raw_design) != ""
				or content_db.variant_of(raw_design).is_empty()):
			# Kalkan parcali (alet yuvasi) eski tasarim ya da artik olmayan surum
			# (kollu is gemisi, G15): en yakin surum.
			raw_design = _old_design_variant(content_db, def_id, e["design"])
		var sh := Ship.new()
		sh.id = int(e.get("id", 0))
		sh.def_id = def_id
		sh.state = int(e.get("state", ShipState.AWAITING))
		sh.stall = int(e.get("stall", ShipStall.NONE))
		sh.phase = int(e.get("phase", ShipPhase.LOAD))
		sh.at = int(e.get("at", 0))
		sh.slipway = int(e.get("slipway", 0))
		sh.progress = int(e.get("progress", 0))
		var sstg: Dictionary = e.get("staged", {})
		for rid in sstg.keys():
			sh.staged[String(rid)] = int(sstg[rid])
		sh.target = String(e.get("target", ""))
		sh.route = int(e.get("route", 0))
		for sid in e.get("routes", []):
			sh.routes.append(int(sid))
		sh.next_route = int(e.get("next_route", 0))
		sh.leg = int(e.get("leg", 0))
		sh.manifest = bool(e.get("manifest", false))
		# Yerel kaynak (regolit) artik tasinmaz: eski kayittaki yuk ve emir duser.
		sh.deliver = _int_map(e.get("deliver", {}))
		for rid in e.get("bring", []):
			var want := String(RETIRED_RESOURCES.get(String(rid), rid))
			if content_db.get_resource(want) != null and not content_db.is_local(want) and not sh.bring.has(want):
				sh.bring.append(want)
		sh.fast = bool(e.get("fast", false))
		sh.auto = bool(e.get("auto", false))
		sh.hurry = bool(e.get("hurry", false))
		sh.from_station = int(e.get("from_station", 0))
		sh.depart_tick = int(e.get("depart_tick", 0))
		sh.arrive_tick = int(e.get("arrive_tick", 0))
		sh.cargo = _int_map(e.get("cargo", {}))
		_retire_resources(content_db, sh.cargo)
		for rid in content_db.resource_order:
			if content_db.is_local(rid):
				sh.cargo.erase(rid)
				sh.deliver.erase(rid)
		sh.fuel = int(e.get("fuel", 0))
		sh.berth = int(e.get("berth", 0))
		sh.recall = bool(e.get("recall", false))
		sh.turn_tick = int(e.get("turn_tick", -1))
		sh.leg_fuel = int(e.get("leg_fuel", 0))
		sh.fuel_order = int(e.get("fuel_order", 0))
		sh.fuel_order_tick = int(e.get("fuel_order_tick", 0))
		sh.design = raw_design
		if not sh.design.is_empty():
			# Tur tasarimdan (icerik degistiyse de tutarli kalsin).
			sh.def_id = content_db.design_class(sh.design)
		var rf: Dictionary = e.get("refit", {})
		if not rf.is_empty() and sh.slipway != 0:
			var from_design := ContentDb.canon_design(rf.get("design", []))
			if from_design.is_empty() or content_db.design_error(from_design) == "":
				sh.refit = { "design": from_design }
		if not e.has("routes") and s.is_hauler(sh) and sh.route > 0:
			# Lojistik oncesi kayit (docs/11 L5): tek rota tahsis olur, yuk
			# listeleri sabit manifesto olarak kalir; yoldaki sefer korunur.
			sh.routes = [sh.route]
			sh.manifest = true
			if sh.at == 0 and sh.state != ShipState.TRANSIT and sh.phase != ShipPhase.UNLOAD:
				sh.leg = sh.route
			sh.route = 0
		s.ships.append(sh)
	return s


## Eski kayit (docs/11 G12 oncesi): Madencilik Cekirdegi Capa'ya donustu.
func _migrate_mining_core() -> void:
	_instance_count["anchor"] = int(_instance_count.get("anchor", 0)) + int(_instance_count.get("mining_core", 0))
	_instance_count.erase("mining_core")


## Kalkan modulun kayittaki esi ("" = esi yok): Genel Ambar (Akin,
## 2026-12-29: "tamamen kaldiralim", deposu Asteroit Kontrol'de) ayni boydaki
## Ambar olur. Ayni aile, ayni alan: yeri, yonu ve insaat durumu aynen kalir,
## icindeki yapi taslari da kaybolmaz (Ambar daha cok tutar). Su, karbon ve
## regolitten Genel Ambar'in tuttugu pay ise ozel depolara sigmazsa gider.
##
## Manyetik Ayirici ve Karbonil Rafinerisi (docs/05, 2026-12-31 karar 4) tek
## Metal Rafinerisi oldu: madendeki ikisi de ona doner, Safak'taki Karbonil ise
## orada kurulamadigi icin omurgaya (retired_fill).
const RETIRED_TWINS := { "general_store": "warehouse", "mag_separator": "metal_refinery",
	"carbonyl_refinery": "metal_refinery" }
## Kalkan kaynagin kayittaki esi: Fe-Ni Tanesi ve Saf Metal demire eklenir.
const RETIRED_RESOURCES := { "feni": "iron", "metal": "iron" }
## Kalkan arastirmanin esi: Manyetik ayirma ve Karbonil aritma tek dugum oldu.
const RETIRED_SCIENCE := { "mad_magsep": "mad_metal", "kim_mond": "mad_metal" }


## Depo / yuk sozlugunde kalkan kaynagi esine ekler; taninmayan kaynak duser.
static func _retire_resources(content_db: ContentDb, map: Dictionary) -> void:
	for rid: String in map.keys():
		if content_db.get_resource(rid) != null:
			continue
		var twin := String(RETIRED_RESOURCES.get(rid, ""))
		if twin != "" and content_db.get_resource(twin) != null:
			map[twin] = int(map.get(twin, 0)) + int(map[rid])
		map.erase(rid)


static func retired_twin(content_db: ContentDb, def_id: String) -> String:
	if content_db.get_module(def_id) != null:
		return ""
	for old: String in RETIRED_TWINS.keys():
		if def_id == old or def_id.begins_with(old + "_"):
			var twin := String(RETIRED_TWINS[old]) + def_id.substr(old.length())
			return twin if content_db.get_module(twin) != null else ""
	return ""


## Kayitta duran ama artik o yerde kurulamayan modulun yerine konacak dolgu
## parcanin kimligi ("" = modul yerinde kalir). Akin, 2026-12-29: fabrikalar
## yalniz Safak'ta kurulur, "kayitli oyunda kurulu varsa kaldir, yerine omurga
## yerlestir". Basinclinin yerinde, oyundaki sokmede oldugu gibi, basincli
## koridor kalir.
static func retired_fill(content_db: ContentDb, def_id: String, site_id: String) -> String:
	var d := content_db.get_module(def_id)
	if d == null or d.allowed_at(site_kind_of(content_db, site_id)):
		return ""
	var f := content_db.filler_for(d)
	return "" if f == null else f.id


## Sozluk anahtarlari sirali dizi olarak: kayit ve parmak izi deterministik kalsin.
static func _sorted_keys(src: Dictionary) -> Array:
	var keys: Array = []
	for k in src.keys():
		keys.append(String(k))
	keys.sort()
	return keys


## JSON'dan ondalikli donen sayilari tamsayiya cevirir (ic ice).
static func _whole(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			return int(v)
		TYPE_ARRAY:
			return (v as Array).map(func(e: Variant) -> Variant: return _whole(e))
		TYPE_DICTIONARY:
			var out := {}
			for k in v.keys():
				out[k] = _whole(v[k])
			return out
	return v


static func _int_map(src: Dictionary) -> Dictionary:
	var out := {}
	for k in src.keys():
		out[String(k)] = int(src[k])
	return out


## Determinizm testleri icin durumun bit-birebir parmak izi. to_dict() uzerinden
## kurulur: kayda giren her alan parmak izine de girer, ikisi ayrisamaz.
func fingerprint() -> String:
	return _canon(to_dict())


## Sirali anahtarlarla kararli metin. Dictionary'nin kendi str() ciktisi ekleme
## sirasina baglidir; ayni durum farkli sirayla kurulmus olabilir.
static func _canon(v: Variant) -> String:
	if v is Dictionary:
		var keys: Array = v.keys()
		keys.sort()
		var parts: Array[String] = []
		for k in keys:
			parts.append("%s=%s" % [k, _canon(v[k])])
		return "{" + ",".join(parts) + "}"
	if v is Array:
		var items: Array[String] = []
		for e in v:
			items.append(_canon(e))
		return "[" + ",".join(items) + "]"
	if v is bool:
		return "1" if v else "0"
	return str(v)
