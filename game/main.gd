extends Node
## [3] Sunum katmani — Safak Istasyonu, 3D yorunge ussu gorunumu.
##
## Bu katman simulasyonun durumunu OKUR ve ona KOMUT gonderir; ic durumunu asla
## dogrudan yazmaz (docs/02, §2). Godot'a bagimli tek katman burasidir.
##
## Iki mod vardir (docs/05):
## - IZLEME: kamera ussun guneyinde, egik. Module dokunmak bilgisini acar.
## - TASARIM: oyun durur, kamera tepeye gecer. Eklenen taslaklar saydam yesil,
##   sokulecekler saydam kirmizi gorunur; ↶ geri al / ↷ ileri al. ✓ kabul edip
##   cikar; ✗ degisiklik varsa "kaybolacak, emin misin?" diye sorar.
##   Taslaklar simulasyonun bir KOPYASI uzerinde denenir (Sim.clone), boylece
##   "buraya takilir mi" sorusunu kurallarin tek sahibi olan core/ cevaplar.
##   Kabulde taslak eylemleri gercek kosuya aynen uygulanir ve insaat baslar.

## Duraklat / 1x / 2x / 4x / 16x / 64x  (tick / saniye). Duraklatmak skor saatini de
## durdurur: skor = tick sayisi ve tick yalnizca simulasyon ilerlerken artar.
## 16x ve 64x uzun kampanya icin (docs/05 B1, D3): 64x'te bir oyun gunu ~11 sn.
## Saniyede tick (1 tick = 1 oyun dakikasi). 1x gercek zamanin 10 kati: bir
## yorunge turu (90 dk) 9 gercek dakika; yildizlar ve Dunya gercek hizda doner.
## Son uc hiz uzun kampanya icin (docs/16): 6 saat, 1 gun, 1 hafta / saniye.
const TICK_RATES := [0.0, 1.0 / 6.0, 2.0, 4.0, 8.0, 32.0, 128.0, 360.0, 1440.0, 10080.0]
const SPEED_LABELS := ["II", "1×", "12×", "24×", "48×", "192×", "768×", "6sa", "1g", "7g"]
## Menudeki uzun adlar (dugmeye sigmaz).
const SPEED_NAMES := ["Dur", "1×", "12×", "24×", "48×", "192×", "768×", "6 saat/s", "1 gün/s", "1 hafta/s"]
## Onemli olayda ve "siradaki olay"dan sonra en cok bu hizla surulur (48x).
const CALM_SPEED := 4
## Bir karede hesaba ayrilan sure (us). Cihaz yetisemezse oyun saati yavaslar,
## sonuc degismez: hesap adim boyundan bagimsizdir.
const SIM_BUDGET_USEC := 14000
## Hizli ilerlerken (1 gun/s ve ustu, "siradaki olay") akicilik yerine hiz.
const SIM_BUDGET_FAST_USEC := 30000
const SIM_FAST_RATE := 1440.0
## En yuksek hizda (1 hafta/s) cihaz yetisemiyorsa kare hesaba daha da cok sure
## verir: kare hizi duser, oyun saati hizlanir. Yetisen cihazda etkisi yoktur.
const SIM_BUDGET_TOP_USEC := 60000
const SIM_TOP_RATE := 10080.0
## Bir cagrida en cok bu kadar olay.
const SIM_BATCH_MAX := 200
## Ayni uyari kesildikten sonra bu kadar oyun suresi gecmeden yeniden yavaslatmaz.
const ALARM_REST := 5 * Fixed.TICKS_PER_DAY
## "Siradaki olay" en cok bu kadar ileri gider.
const SKIP_MAX := 60 * Fixed.TICKS_PER_DAY
## Otomatik kayit araligi (gercek saniye, 5 dk). Elle kayit yoktur; ayrica
## tasarim modundan cikarken, ana menuye donerken, uygulama arka plana gecince
## ya da kapatilirken kaydedilir: mobilde oyunu cogunlukla isletim sistemi kapatir.
const AUTOSAVE_SECONDS := 300.0

## Mantiksal cozunurluk mobil hedefe gore 1080x1920 (project.godot). Yazi
## boyutlari mantiksal olcege gore verilir.
const FONT_BASE := 30
const FONT_TITLE := 40
const FONT_SMALL := 25
const TOUCH_HEIGHT := 84
const STATS_WIDTH := 640
## Arayuz olcegi (yazi, dugme, panel birlikte; 3B gorunum etkilenmez). Ana
## menuden degisir, cihazda saklanir (kayda/tekrara girmez).
const UI_SCALES := [1.0, 1.25, 1.5, 1.75, 2.0, 2.25, 2.5]
const UI_SCALE_DEFAULT := 2.0
const SETTINGS_PATH := "user://ayarlar.cfg"
## Bu mantiksal genisligin altinda dugme satirlari sutun azaltir.
const NARROW_WIDTH := 760.0
## Varsayilan olcek secilirken mantiksal genislik bunun altina inmez.
const MIN_LOGICAL_WIDTH := 600.0
const MAX_CELL_LINES := 4
const UNDO_LIMIT := 200

const GlassBox := preload("res://game/glass_box.gd")
const CARD_GAP := 14                 ## pencere bolumleri arasindaki bosluk
const C_PANEL := Color(0.027, 0.04, 0.07, 0.78)
const C_ACCENT := Color(1.0, 0.48, 0.1)
const C_DIM := Color(0.62, 0.68, 0.76)
## Yazi renkleri koyu panelde parlak kalmali: koyu kirmizi dusuk parlaklikta okunmaz.
const C_WARN := Color(1.0, 0.62, 0.55)
## Olacak sorun (turuncu uyari rozetiyle ayni): simdilik yetiyor, tam yukte yetmez.
const C_CAUTION := Color(1.0, 0.72, 0.36)
const C_OK := Color(0.5, 0.89, 0.66)
const C_DOT_BAD := Color(1.0, 0.45, 0.42)     ## eksik malzeme noktasi / eksik girdi (parlak kirmizi)
const C_SPEC_WATER := Color(0.35, 0.62, 0.95)
const C_SPEC_CARBON := Color(0.28, 0.28, 0.3)
const C_SPEC_METAL := Color(0.72, 0.74, 0.78)
const C_SPEC_NICKEL := Color(0.95, 0.86, 0.55)
const C_SPEC_SLAG := Color(0.55, 0.43, 0.3)
const C_WIN_GOOD := Color(0.3, 0.82, 0.5)     ## takvim: ucuz pencere
const C_WIN_BAD := Color(1.0, 0.36, 0.3)      ## takvim: pahali
const C_TEXT := Color(0.92, 0.94, 0.97)

## Tasarim paleti: moduller gruplara ayrilir, her grup kendi minik menusunde
## listelenir. Grup, verideki `category` alanindan turetilir; yeni bir kategori
## eklenirse buraya baglanana kadar ilk gruba duser. Semboller DejaVu Sans'ta
## bulunmali (web'de sistem fontu yok; bkz. _ui_font).
const PALETTE_GROUPS := [
	{ "id": "build", "title": "Yapı", "symbol": "⌂",
		"categories": ["structure", "logistics", "propulsion", "industry", "crew"] },
	{ "id": "energy", "title": "Enerji", "symbol": "⚡", "categories": ["power", "thermal"] },
	{ "id": "storage", "title": "Depo", "symbol": "⛁", "categories": ["storage"] },
	{ "id": "process", "title": "Üretim", "symbol": "⚙", "categories": ["process", "sink", "mining", "refining", "manufacture"] },
	{ "id": "trade", "title": "Ticaret", "symbol": "₢", "categories": ["trade", "service"] },
	{ "id": "science", "title": "Bilim", "symbol": "⚗", "categories": ["science"] },
]
const REMOVE_SYMBOL := "⊖"
## Tersanedeki tur dugmelerinin sembolleri (docs/11 G14).
const SHIP_TYPE_SYMBOLS := {
	"core_ship": "⚓",
	"tanker": "⛁",
	"work_ship": "⚒",
	"research_ship": "⚗",
}
const MODULE_SYMBOLS := {
	"control": "◉",
	"truss": "╬",
	"corridor": "═",
	"docking": "⚓",
	"thruster": "➤",
	"assembler": "⚒",
	"slipway": "⬚",
	"ship_port": "⊥",
	"solar": "☀",
	"battery": "▮",
	"radiator": "♨",
	"warehouse": "▣",
	"tank_water": "≈",
	"tank_gas": "◌",
	"tank_cryo": "❄",
	"electrolyzer": "⊕",
	"o2_transfer": "⇄",
	"fuel_depot": "⇶",
	"tug": "☄",
	"anchor": "◈",
	"outpost_control": "⌂",
	"regolith_digger": "⇣",
	"refinery": "⊛",
	"regolith_silo": "▤",
	"carbon_silo": "▦",
	"methane_plant": "✱",
	"composite_shop": "⬡",
	"metal_refinery": "⊚",
	"metal_silo": "▥",
	"foundry": "▣",
	"machine_shop": "⚒",
	"belt_core": "◈",
	"sps_array": "☼",
	"sps_beam": "◎",
	"rectenna": "◎",
	"pgm_refinery": "◇",
	"ree_refinery": "◎",
	"electronics_fab": "⌬",
	"robot_station": "⚙",
	"habitat": "⌂",
	"shelter": "◘",
	"rd_core": "⚗",
	"lab_materials": "▧",
	"lab_process": "⊗",
	"lab_fluids": "∿",
	"lab_bio": "♣",
	"lab_power": "↯",
	"lab_propulsion": "▲",
	"observatory": "◎",
	"exposure_platform": "▩",
}
## Cekirdek gemisinin yanina aldigi baslangic kiti: kazici + rafineri +
## bir radyator cikacak kadar yapi tasi (stokta olan kadari yuklenir).
const CORE_KIT := { "struct": 30, "mech": 16, "elec": 8 }
## Tankerin "yapi tasi gotur" secenegi: her sefer en fazla bu kadar.
const TANKER_DELIVER := { "struct": 30, "mech": 15, "elec": 10 }
## Tankerin getirebilecegi kaynaklar (sirali).
const BRING_CHOICES := ["water", "carbon", "iron", "nickel", "pgm", "ree"]
const MENU_WIDTH := 560

var content: ContentDb
var sim: Sim
var replay: Replay
var view: BaseView
var _content_hash := ""

## Son kayittan beri bir sey degisti mi? Degismeyen kosu tekrar yazilmaz;
## boylece acilip hic oynanmayan bir kosu eski otomatik kayitlari ezmez.
var _saved_mark := ""
var _autosave_left := AUTOSAVE_SECONDS
## false: kayit ne okunur ne yazilir. Testler ve araclar sahneyi eklemeden
## once kapatir; oyuncunun gercek kayitlari onlardan etkilenmez.
var persist := true
var ui_scale := UI_SCALE_DEFAULT
var _scale_saved := false
## Kenar yumusatma (MSAA 2x): ana menuden acilip kapanir, varsayilan acik.
## Kare hizi AA_SLOW_SECONDS boyunca AA_MIN_FPS'in altinda kalirsa oturumda
## bir kez dusuk grafik kendiliginden acilir (acilistan sonraki ilk 8 sn sayilmaz).
const AA_MIN_FPS := 30
const AA_SLOW_SECONDS := 3.0
## Pil ve isi (web): telefonda kare hizi tavani; oyun duraklatilmisken ya da
## tam ekran pencere acikken 2 sn dokunulmazsa sahne seyrek cizilir.
## Arka plandaki sekmeyi tarayici zaten cizdirmez.
const MOBILE_FPS := 30
## Arayuz yazilarinin yenilenme araligi (sn). Her karede yenilemek telefonda
## kare basina ~20 ms yiyordu; dugmeler ve secimler _refresh'i zaten hemen cagirir.
const REFRESH_DT := 0.1
const REFRESH_DT_MOBILE := 0.25
## Telefonda 3B sahne ekran cozunurlugunun bu kadariyla cizilir (arayuz keskin
## kalir). Yogun pikselli ekranlarda (x2,75) dolgu GPU'yu bogar.
const MOBILE_3D_SCALE := 0.6
const MOBILE_3D_SCALE_LOW := 0.45
var _refresh_left := 0.0
const IDLE_FPS := 10
const IDLE_AFTER := 2.0
var _mobile_web := false
var _idle_t := 0.0
var antialias := true
var _aa_check: CheckBox
## Tasarimda secilen modul kendiliginden en iyi yere konur (ayarlarda saklanir).
var auto_place := true
## Tasarim menusu her turun yalniz kurulabilen en buyuk boyunu listeler (Akin,
## 2026-12-29); kapaliyken boy sekmeleriyle butun boylar. Ayar kalicidir.
var big_only := true
var _auto_check: CheckBox
## Dusuk grafik: golge, kaynak isigi, puskurtme ve kenar yumusatma kapali.
## Us ekraninda kare hizi uzun sure dusuk kalirsa kendiliginden acilir.
var low_gfx := false
var _low_check: CheckBox
var _aa_slow := 0.0
var _aa_asked := false
## Dar ekranda kisilan paneller: [panel, tasarim genisligi, kenar payi].
var _glass: StyleBox                  ## bolum kutularinin ortak gorunumu
var _fit_panels: Array = []
## Dar ekranda sutunu azalan dugme satirlari: [grid, genis, dar].
var _fit_grids: Array = []
## Ekran yuksekligine kisilan kaydirma alanlari: [scroll, tasarim yuks., pay].
var _fit_scrolls: Array = []
## Dar ekranda kisa metne gecen dugmeler: [dugme, genis, dar].
var _narrow_texts: Array = []
var _ui_scale_label: Label
## Devam edilebilecek bir kosu var mi (kayittan yuklendi ya da yeni baslatildi).
var _has_run := false

var _speed := 0
var _last_tick_usec := 0
var _held_fraction := 0.0             ## duraklatilinca donan tick kesri (gorsel)
var _layout_key := ""
var _draft_rev := 0                   ## taslak her degistiginde artar (tasarimda gorunum anahtari)
var _valid_states := {}               ## tip -> son konabilir hucre yaniti (Sim.placeable_next)
const VALID_KEEP := 12                ## en cok bu kadar tipin yaniti saklanir (son kullanilanlar)
var _draft_stamp: Array = []          ## taslagin kuruldugu andaki gercek kosu (_real_stamp)
var _real_rev := 0                    ## gercek kosuya uygulanan eylem sayisi (_do)

## Tasarim modu durumu
var design := false
var _draft: Sim = null
var _ops: Array = []                 ## taslak eylemleri, uygulanma sirasinda
var _undo: Array = []                ## onceki _ops kopyalari
var _redo: Array = []
var _tool := "solar"                 ## secili modul tipi ya da "remove"
var _selected_module := 0            ## izleme modunda incelenen modul

# --- arayuz dugumleri
var _ui: Control
var _title: Button                   ## istasyon / gemi adi; dokununca liste acilir
var _mode_tag: Label
var _clock: Label
var _date_label: Label                ## duraklat dugmesinin solunda: oyun tarihi ve saati
var _pause_button: Button               ## duraklat / surdur (ayri dugme)
var _speed_button: Button               ## hiz menusunu acar; secili hizi yazar
var _speed_menu: PanelContainer         ## acilir hiz menusu (1x..64x)
var _skip_button: Button
var _speed_items: Array[Button] = []    ## menu satirlari; TICK_RATES[i + 1]
var _speed_resume := 1                  ## duraklatmadan donulecek hiz (son secilen)
var _compass: Button
var _credits: Label
var _power: Label
var _heat: Label
var _work: Label
var _status: HFlowContainer            ## uyari rozetleri
var _warn_panel: PanelContainer        ## uyari kutusu: bilgi kutusunun altinda, ayri
var _warn_toggle: Button
var _warn_style: StyleBoxFlat
var _warn_btn_style: StyleBoxFlat      ## kapaliyken + dugmesinin kutusu (renkli)
var warn_open := true
var _warn_has := false
var _warn_bad := false                 ## kirmizi uyari var: kutu yanip soner
var _warn_clock := 0.0
var _status_sig := ""
var _status_text := ""                  ## rozetlerin yazisi (testler ve telemetri icin)
var _details: Control                ## istatistik kutusunun acilir kismi
var _details_button: Button
var _stats_panel: Control
var _ib_body: Control                  ## bilgi kutusunun basliktan sonraki kismi
var _ib_toggle: Button                 ## bilgi kutusunu tek satira indirir / acar
## Kapali bilgi kutusunda adin yaninda duran kredi (baska satir yok).
var _head_credits: Label
var ib_open := true
var _badges: Dictionary = {}           ## dugme -> sag ustteki ● (yeni bir sey var)
## Kasa penceresi (Kredi satirina dokununca): bakiye, kredi hatti, sabit
## giderler, son 7 gunun gelir/gider dokumu.
var _info: Control
const INFO_TABS := ["hedef", "kasa", "enerji", "yorunge", "depo", "yakit", "maden", "uretim"]
const INFO_TAB_NAMES := { "hedef": "Hedef", "kasa": "Kasa", "enerji": "Güç ve Isı", "yorunge": "Yörünge", "depo": "Depo",
	"yakit": "Yakıt/O₂", "maden": "Maden", "uretim": "İmalat" }
## Yakit ve O2 sekmesi: su ayristirma ve yakit isleme modulleri (Uretim
## sekmesinden ayri) ve ilgili depolar.
const FUEL_MODS := ["electrolyzer", "methane_plant"]
const FUEL_RIDS := ["water", "o2", "propellant"]
## Maden sekmesinin altindaki depolar: ham madde ve aritilmis metal.
const PROD_RIDS := ["regolith", "carbon", "iron", "nickel", "pgm", "ree"]
## Tasarim ekranina girmeden kurulabilen moduller, sekme sekme (omurga otomatik).
const QUICK_KASA := ["docking", "ship_port", "o2_transfer", "fuel_depot", "tug"]
const QUICK_ORBIT := ["thruster"]
## Uretim sekmesindeki kategoriler (rehber modulun sekmesini bulur).
const PRODUCTION_CATS := ["process", "mining", "refining", "manufacture", "industry", "sink", "crew", "science"]
## Uretim sekmeleri: [sekme, baslik, kategoriler] (o kategorideki her modul
## bir satir). Maden: kazma ve aritma; Imalat (anahtari "uretim"): imalat,
## sanayi, ekip ve bilim.
const PRODUCTION_GROUPS := [
	["maden", "Kazma ve arıtma", ["mining", "refining"]],
	["uretim", "İmalat", ["process", "manufacture", "industry", "sink"]],
	["uretim", "Ekip", ["crew"]],
	["uretim", "Bilim", ["science"]],
]
var _info_tab := "kasa"
var _info_tab_buttons := {}
var _info_pages := {}
var _info_scroll: ScrollContainer
var _sci_scroll: ScrollContainer
var _builds_scroll: ScrollContainer
var _energy_summary: Label
var _energy_beam_row: Control         ## Gunes Kusagi'ndan gelen guc ve kusaga gecis
var _energy_beam: Label
var _energy_beam_go: Button
var _energy_bars := {}
var _energy_help := ""
var _energy_grid: GridContainer
var _orbit_summary: Label
var _orbit_help := ""
var _orbit_grid: GridContainer
var _orbit_down: Button
var _orbit_up: Button
var _store_grid: GridContainer
var _store_bars: VBoxContainer
## Depo gorunumleri (doluluk cubuklari + depo kurma dugmeleri): Depo
## sekmesindeki tam liste ve baska sekmelerdeki suzulmus kopyalar. Her biri
## { box, only (bos: hepsi), tiers (boy sekmeleri gosterilsin mi), key, rows,
## counts, tabs }. Depo sekmesininkinin sozlukleri asagidaki adlarla da erisilir.
var _store_views: Array = []
var _store_bar_rows := {}             ## kaynak -> [Label, ProgressBar] (Depo sekmesi)
var _store_counts := {}               ## modul id -> [kurulu Label, insaatta Label, satir] (Depo sekmesi)
## Depo sekmesinde bilesenler: otomatik alis/satis secenekleri ve sinir cubuklari.
var _comp_box: VBoxContainer
var _comp_info: Label
var _comp_wait_line: Label            ## istasyon kutusunda: Safak'ta bilesen yok uyarisi
const LimitBar := preload("res://game/limit_bar.gd")
var _cash_balance: Label
var _cash_line: Label
var _cash_fixed: Label
var _cash_grid: GridContainer
var _cash_days: Label
var _cash_key := ""
## Kutunun en altinda sabit satir: duran moduller (yer tutar, kaydirmaz).
var _stalled_line: Label
## Duran moduller penceresi (alt satira dokununca): modul, sebep; satira
## dokununca o modulun incelemesi acilir.
var _stalled_popup: Control
var _stalled_list: VBoxContainer
var _stalled_key := ""
var _bars: GridContainer
var _bar_rows: Dictionary = {}       ## kaynak_id -> [Label, ProgressBar]
var _fps: Label

var _view_bar: Control
var _bill: Label
var _orders_label: Label
var _order_button: Button
var _water_button: Button
## Yalnizca liman kilitliyken gorunur: dokta bekleyen kargoyu iade eder.
var _return_button: Button
var _fuel_button: Button = null   ## hazir yakit; yalnizca yakit modullerinin incelemesinde

var _design_bar: Control
var _design_tag: Label
var _design_bill: Label
var _undo_button: Button
var _redo_button: Button
var _palette: HBoxContainer
var _rearrange_button: Button         ## tasarim cubugunda "Yeniden düzenle"
var _rearrange_job: Rearrange = null  ## plan cikariliyor (karelere bolunur)
var _rearrange_row: Control           ## ilerleme satiri (plan cikarilirken)
var _rearrange_bar: ProgressBar
var _rearrange_label: Label
var _rearrange_note: Label            ## duzenlenmis taslakta paletin yerindeki not
## "Yeniden düzenle"ye basildi, sokulebilecek kucuk modul var: kutu + Basla /
## Vazgec satiri acik (plan henuz baslamadi).
var _rearrange_asking := false
var _rearrange_opts: Control
var _rearrange_drop: CheckBox         ## "Küçük modülleri sök (N)"
var _rearrange_t0 := 0                ## planin basladigi an (ms; olcum)
var _palette_buttons: Dictionary = {}     ## arac ("remove" ya da modul id) -> menu satiri
var _group_buttons: Dictionary = {}       ## grup id -> palet dugmesi
var _group_menus: Dictionary = {}         ## grup id -> minik menu paneli
var _group_members: Dictionary = {}       ## grup id -> Array[modul id], veri sirasiyla
var _group_choice: Dictionary = {}        ## grup id -> o grupta en son secilen modul
var _menu_shade: Control                  ## acik menunun disina dokunusu yakalar
var _open_group := ""
## Palet menusunun boy sekmeleri (docs/15): grup id -> secili boy (1..4),
## grup id -> { boy: sekme dugmesi }, modul id -> bu istasyonda gosterilebilir mi.
const TIER_TABS := ["Küçük", "Büyük", "Dev", "Devasa"]
var _group_tier: Dictionary = {}
var _group_tier_tabs: Dictionary = {}
var _palette_ok: Dictionary = {}
var _menu_counts: Dictionary = {}         ## modul id -> menu satirindaki sayi etiketi
var _menu_costs: Dictionary = {}   ## modul id -> menu satirinin fatura etiketi
var _menu_names: Dictionary = {}   ## modul id -> menu satirinin ad etiketi
var _menu_flasks: Dictionary = {}  ## modul id -> "arastirmayla acilir" simgesi
var _menu_sizes: Dictionary = {}   ## modul id -> boy etiketi ("Büyük"); yalniz boy ailesi olan modullerde
var _group_big_checks: Dictionary = {}    ## grup id -> "Sadece en büyük modüller" kutusu
var _big_top: Dictionary = {}      ## aile (kucuk boyun id'si) -> menude acik en buyuk boy (_filter_palette)
var _event_usec := 3000.0            ## bir olayin olculen suresi (kayan ortalama)
var _skip_until := 0                 ## "siradaki olay" kosusunun son dakikasi; 0 = kapali
var _news_mark: Dictionary = {}      ## olay izleme: son bakistaki kurulu modul, bilim, gemi
var _alarms: Dictionary = {}         ## acik uyari -> en son goruldugu dakika
var _speed_before_design := 0        ## tasarimdan cikinca geri gelen hiz

var _main_menu: Control
var _version_label: Label            ## ana menude surum + build (meta/build_info.gd)
var _update_button: Button           ## ana menude "Guncellemeleri kontrol et"
var _update_http: HTTPRequest
const UPDATE_URL := "https://akinayan.de/dawn/version.txt"
var _continue_button: Button
var _menu_box: Control                 ## ana menunun dugmeleri
var _menu_center: Control              ## ana menu kutusu (firlatmada gizlenir)
var _ground: Control                  ## ana menunun arka plani: yer istasyonu
var _design_bar_button: Button         ## izleme cubugundaki "Tasarım" (rehber isaretler)
var _tutorial: Control                 ## egitim rehberi (game/tutorial.gd)
## Egitim rehberi acik mi (ayar): yeni oyunda karsilar, kayitli oyunda kaldigi yerden.
var tutorial := true
var _tut_auto_taught := false          ## ayardan; rehber kurulunca ona gecer
var _tut_checks: Array[CheckBox] = []  ## ana menu ve yeni oyun ekranindaki "Eğitim rehberi"
var _start_box: Control                ## yeni oyun: baslangic duzeni secimi
var _continue_info: Label
var _fullscreen_button: Button         ## yalniz tarayicida gorunur
var _deorbit_shown := false
var _moon_key := ""                 ## gokteki Ay en son hangi tick/takvim icin

var _confirm: Control                ## evet/hayir onayi (tasarimi at, yeni oyun)
var _confirm_title: Label
var _confirm_text: Label
var _confirm_ok: Button
var _confirm_action: Callable
var _confirm_help: Control
var _confirm_detail := ""

var _inspector: PanelContainer
var _ship_pick: PanelContainer        ## ekranda dokunulan gemi: kimin, ne yapiyor
var _ship_pick_label: Label
var _ship_pick_actions: HFlowContainer
var _ship_pick_info: Dictionary = {}  ## { order, supplier, items, station } | { buyer } | { ship }
var _ship_pick_key := ""
var _ship_pick_help := ""
var _inspect_label: RichTextLabel
var _inspect_actions: HFlowContainer

var _toast: Label
var _toast_left := 0.0
var _rebuild_note: Label               ## "Us yeniden kuruluyor… %N" (sessiz yenileme surerken)
## Ust ortadaki duyuru: arastirma bitti, asteroit bulundu/analiz edildi.
var _news: PanelContainer
var _news_label: Label
var _news_left := 0.0
const NEWS_MAX_LINES := 4

## Delta-v haritasi (docs/09 §4). Acikken istasyon cubugu ve 3D sahne gizlenir.
var _map: MapView
var _map_opens := 0                   ## olcum: harita kacinci kez aciliyor
var _map_zoom_bar: Control           ## haritanin solunda dikey yakinlik cubugu
var _map_slider: VSlider
var _map_slider_drag := false
var _map_slider_sync := false
var _map_bar_top := -1.0             ## harita alani sabit: panelin ilk ust kenari
var _map_frames := 0                 ## harita acildiktan sonraki kare (panel yerlessin)
var _map_seen := ""                  ## secim/panel boyu degisince gorunurluk kontrolu
var _spec: Control                   ## secili adayin tayf seridi
var _spec_target := ""
var _strip_title: Label
var _strip_tick := -1                ## seridin ve basliginin son yenilendigi tick
var _map_bar: Control
var _map_title: Label
var _map_help := ""                    ## harita panelinin "?" aciklamasi (bos: dugme gizli)
var _map_help_btn: Control
var _map_text: Label
var _map_action: Button
var _map_button: Button
var map_open := false
var _map_selected := ""
var _map_key := ""
## Penceresi acildigi bildirilmis tedarikciler (bildirim bir kez gosterilir).
var _announced: Dictionary = {}
var _unlocks_seeded := false
## Harita alt cubugunun secime gore kurulan dugmeleri; imza degismedikce
## yeniden kurulmaz (basili dugme kare ortasinda yok olmasin).
var _map_extra: VBoxContainer          ## gruplar: [baslik], sarilan dugme satiri
## Haritanin yakinlik seviyesi (MapView.Level); acik seviyeler _map_levels().
var _map_level: int = MapView.Level.EARTH
var _map_minus: Button
var _map_plus: Button
var _stats_box: Control               ## istasyon kutusu: haritada gizli
var _batt_row: Control                ## Guc altinda pil doluluk cubugu satiri
var _batt_bar: ProgressBar
var _speed_tools: Control             ## sagdaki hiz dugmeleri
var _map_extra_sig := ""
## Bilim ekrani (docs/14): yer sekmeleri, laboratuvar kutusu, kuyruk, agac.
var _sci: Control
## Bilim > Arastirma sekmesinin arka plani: firlatma merkezi (soluk, sabit kamera).
## Dunya'dan kapsul istenince buradan roket kalkar, en az LAUNCH_GAP_MS arayla.
var _sci_ground: Control
var _sci_shade: ColorRect
var _launch_seen := 0                 ## gorulen en buyuk Dunya siparis kimligi
var _launch_last_ms := -10000000
const LAUNCH_GAP_MS := 120000
var _sci_open := false
var _sci_tab := "A"
var _sci_selected := ""
var _sci_key := ""
var _sci_live: Array[Callable] = []  ## her tick yazisi tazelenen kontroller
var _sci_live_tick := -1
var _sci_tree_live: Array[Callable] = []  ## agac kartlarininkiler (agac sayfadan seyrek kurulur)
var _sci_tree_key := ""
var _sci_built_ms := 0
## Hizli oyunda kredi, puan hizi gibi surekli degisenler icin sayfa en sik bu
## arayla yeniden kurulur (telefonda her kurulus pahali); emirler beklemez.
const LIST_REBUILD_MS := 1000
var _staff_drag := false   ## bilim/gozlem cubugu suruklenirken bilim sayfasi yeniden kurulmaz
var _sci_notes_card: Control
var _sci_notes: Label                  ## arastirma ve tarama eksikleri (is gucu kutusunun altinda)
var _share_box: VBoxContainer         ## is gucu dagilimi satirlari (Bilim ekrani)
var _share_key := ""
var _share_paint: Array[Callable] = []
var _sci_button: Button
var _sci_tabs: Dictionary = {}       ## yer -> sekme dugmesi
var _sci_status: Label
var _sci_body: VBoxContainer
var _sci_detail: PanelContainer
var _sci_detail_label: RichTextLabel
var _sci_detail_actions: HFlowContainer
var _sci_msg: Label
## Insaat kutucugu ve sirasi (ust panelde; dokununca acilan liste).
var _build_box: Button
## Lojistik ekrani (docs/11 §3): kurallar, danisman, tahsis.
var _logi: Control
var _logi_key := ""
var _logi_list: VBoxContainer
var _logi_tab := "s0"                    ## "s<istasyon>", "all" (ortak maden siniri) ya da "ships"
var _logi_tabs: HFlowContainer
var _logi_tab_buttons: Dictionary = {}   ## sekme -> Button
var _logi_title: Label
var _logi_panel: PanelContainer
var _logi_scroll: ScrollContainer
var _logi_button: Button
var _logi_rows: Array = []               ## [istasyon, anahtar, kaynaklar, adlar, LimitBar, uyari yazisi, {cizgi: ozet yazisi}, {cizgi: kural dugmesi}]
var _logi_open := ""                     ## kural dugmeleri acik kart: "<sekme>|<grup>"; "" = hepsi kapali
var _logi_extras: Dictionary = {}        ## kart -> [ac/kapa dugmesi, gizlenen satirlar...]
var _logi_last: Dictionary = {}          ## "<istasyon>|<anahtar>|<cizgi>" -> kapatilmadan onceki yuzde
var _logi_notes: Dictionary = {}         ## istasyon -> alt satir (uyari)
var _logi_ships: Array = []              ## [gemi id, durum yazisi]
var _logi_warn := false
var _logi_warn_tick := -1

var _builds: Control
var _builds_key := ""
var _builds_title: Label
var _builds_dot: Button
var _builds_summary: Label
var _builds_detail: Control
var _builds_detail_text: Label
var _builds_order: Button
var _builds_bill: GridContainer
var _builds_list: VBoxContainer
var _builds_show_total := false
var _builds_open_row := 0                ## eksik listesi acik satirin modul id'si
var _builds_tab := 0                     ## 0 insaat, 1 bakim
var _builds_tabs: Array[Button] = []
var _builds_supply: Control
## Is gucu bolumleri (insaat penceresi, Bilim ekrani): her biri
## { robot, crew: Label; rbtn, cbtn: [-, +]; rhint, chint: Button; fold: Button;
##   body: VBox; rows: [[Label, mid, Button]]; scroll: ScrollContainer|null }.
var _work_views: Array = []
var _sci_work: Dictionary = {}
## Is gucunu artiran moduller (akordeonda kurulur, Imalat'ta degil).
const WORK_MODS := ["habitat", "robot_station"]
## Arastirma gemisinin kizakta secilen aletleri.
## Gemi tasarimi penceresi (kizak): model + ek parcalar + aletler.
## Gemi tasarimcisi (docs/11 §2.4)
var _sd_bar: Control
var _sd_status: Label
var _sd_info: Control                ## sol ust: tasarimin degerleri
var _sd_info_title: Label
var _sd_info_table: GridContainer
var _sd_type_row: HBoxContainer
var _sd_type_buttons: Dictionary = {}     ## tur id -> dugme
var _sd_variant_row: HBoxContainer
var _sd_variant_buttons: Dictionary = {}  ## surum id -> dugme
var _sd_option_buttons: Dictionary = {}   ## secenek id -> dugme (ayni satirda)
var _sd_opts: Array = []             ## secili donanim secenekleri (G15)
var _sd_part := -1                   ## onizlemede dokunulan parca (tasarim sirasi), -1 = gemi
var _sd_build: Button
var _sd_slip := 0                    ## tersanesi acik kizak (0 = kapali)
var _sd_ship := ""                   ## secili tur
var _sd_variant := ""                ## secili surum
var _sd_design: Array = []           ## secili surumun tasarimi (kizakta gorunur)
var _sd_hatch := 1.0                 ## onizlemenin govde kapaklari (acik: ic gorunur)
var _ship_view_key := ""
var _top_ui: Control                 ## ust serit (istasyon paneli, hiz); gemi tasariminda gizli
var _strip: Control                  ## secili adayin takvim seridi
var _strip_target := ""
var _order_row: Control
var _auto_row: Control                  ## Depo sayfasinda otomatik siparis anahtarlari
var _auto_head: Label
var _auto_comp_button: Button
var _auto_water_button: Button
var _hud_order_row: Control              ## bilgi kutusunda: otomatik kapaliysa siparis dugmeleri
var _hud_order_button: Button
var _hud_water_button: Button
var _supply_box: VBoxContainer         ## Depo sayfasinda siparis dugmeleri ve durumu

## Ekrandaki istasyon (0 = Safak, docs/10 §2.1). Dunya eylemleri (gemi,
## yatirim, siparis) `sim` uzerinden; izgara, depo ve gostergeler bu
## istasyondan okunur, istasyona ozgu eylemler "station" anahtari alir.
var _focus := 0
var _inspect_key := ""
## Gemi animasyonu icin izlenen siparisler: id -> { "kind", "shown" }.
## "shown": gemisi gosterildi mi. Ilk esitleme sessizdir (yukleme/acilis).
var _ship_watch: Dictionary = {}
var _ship_watch_ready := false
## Limandaki oyuncu gemileri (yalniz gorsel): sim gemiyi aninda yanastirir,
## gorunum yanasma ve ayrilmayi dock_ticks boyunca oynar.
## liman modul id'si -> { ship, design, start } (start: yanasmanin basladigi an)
var _port_watch: Dictionary = {}
## liman modul id'si -> { ship, design, start } (start: ayrilmanin basladigi an)
var _port_leaving: Dictionary = {}
var _port_watch_ready := false
## Alici gemi animasyonu: liman -> { kind "in"/"out", start (sim), flow, fstart }.
var _buyer_anim: Dictionary = {}
## Akis rejimi saati (gercek saniye; oyun duraklayinca durur).
var _flow_clock := 0.0

## Kaydirmali pencerelerin surukleyerek kaydirilmasi (game/drag_scroll.gd).
const DragScrollScript := preload("res://game/drag_scroll.gd")
const TutorialScript := preload("res://game/tutorial.gd")
const GroundSceneScript := preload("res://game/ground_scene.gd")
const Icons := preload("res://game/icons.gd")
var _drag_scroll: Node

# Baslik listesi: istasyonlar ve gemiler (dokununca oraya gecilir).
var _pick_menu: PanelContainer
var _pick_scroll: ScrollContainer
var _pick_box: VBoxContainer
var _station_body: VBoxContainer      ## ust kutunun istasyona ait kismi (gemi ekraninda gizli)
var _ship_line: Label                 ## gemi ekraninda ust kutudaki durum
var _ship_info: VBoxContainer         ## gemi ekraninda ust kutu: yakit, yuk, is cubuklari
var _ship_info_sig := ""

# Gemi ekrani: kamera gemiye kilitli, parcalara dokunulur (docs/11 §2.7).
var _ship_open := 0                   ## ekrandaki gemi (0 = kapali)
var telemetry: Telemetry               ## teknik olcum (kare, CPU bolumleri, bellek, hatalar)
var _device_name_edit: LineEdit        ## ana menude test kaydi icin cihaz adi
var _ship_part := -1                  ## secili parca (tasarim sirasi), -1 = genel bakis
var _ship_fit := 0                    ## >0: bu kadar esitleme sonra kamera gemiye sigdirilir (panel yerlessin)
var _ship_was_space := false          ## onceki karede gemi bos uzaydaydi (yoldaydi)
var _ship_syncing := false
var _ship_panel: PanelContainer
var _ship_panel_title: Label
var _ship_panel_text: Label
var _ship_panel_acts: HFlowContainer
var _ship_panel_sig := ""
var _ship_back: Button
var _ship_whole: Button               ## parca seciliyken genel bakisa doner


func _ready() -> void:
	_mobile_web = OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile")
	_pwa_watch.call_deferred()
	# 3B sahne cizilmedigi karelerde (pencere ekrani kapliyorken) arka uzay karasi.
	RenderingServer.set_default_clear_color(Color.BLACK)
	# Telemetri ilk: yukleme sirasindaki hatalar da yakalansin.
	telemetry = Telemetry.new()
	telemetry.screen_name = _telemetry_screen
	telemetry.context = _telemetry_context
	add_child(telemetry)
	# Ag (3B model) uretim sureleri: her ag ilk istendiginde bir kez. "ag": hepsi
	# (pencerede kac ag, en kotusu); "ag:<ad>": hangisi (perf_report tablosu).
	ModuleArt.on_build = _on_mesh_built
	# Acilisin adim adim suresi ("stages" satiri). motor_ms: motorun kendi
	# acilisi (bu satira dek); sayfa_ms: web'de sayfa yuklenmeye basladigindan
	# beri (indirme + WASM derleme dahil).
	var boot := { "motor_ms": Time.get_ticks_msec() }
	if OS.has_feature("web"):
		boot["sayfa_ms"] = snappedf(float(JavaScriptBridge.eval("performance.now()", true)), 1.0)
	telemetry.stage_begin("acilis", boot)
	var loader := ContentLoader.new()
	content = loader.load_all()
	_content_hash = loader.content_hash
	telemetry.stage("acilis", "icerik")
	if not loader.errors.is_empty():
		push_error("Icerik yuklenemedi: %s" % str(loader.errors))

	view = BaseView.new()
	var pressurized := {}
	for mid in content.module_order:
		pressurized[mid] = content.get_module(mid).pressurized
	view.setup(pressurized, func(a: String, b: String) -> bool:
		return content.can_link(content.get_module(a), content.get_module(b)))
	add_child(view)
	view.input_blocked = _popup_open
	view.ui_at = _ui_hit
	view.cell_tapped.connect(_on_cell_tapped)
	view.ground_tapped.connect(_on_ground_tapped)
	view.camera_turned.connect(_on_camera_turned)
	view.ship_part_tapped.connect(_on_ship_part_tapped)
	view.ship_tapped.connect(_open_ship_pick)
	telemetry.stage("acilis", "sahne")

	_new_run()
	if persist:
		_load_settings()
	else:
		tutorial = false    # testler ve ekran goruntuleri rehbersiz (gerekirse acarlar)
	telemetry.stage("acilis", "yeni_kosu")
	_build_ui()
	telemetry.stage("acilis", "arayuz")
	if not _scale_saved:
		ui_scale = _default_ui_scale()
	_apply_ui_scale()
	_apply_antialias()
	telemetry.stage("acilis", "olcek")
	get_viewport().size_changed.connect(_fit_widths)
	get_viewport().size_changed.connect(_refresh_fullscreen)
	# Acilista son kayit hemen yuklenir; ana menu onun ustunde acilir ve
	# "Devam et" yalnizca menuyu kapatir.
	if persist:
		var path := SaveGame.latest()
		if path != "":
			_load_from(path, false, false)
	telemetry.stage("acilis", "kayit_diger")
	# Kayit yuklendiyse us sahnesi burada kurulmaz: ana menu hemen acilir,
	# sahne onun arkasinda kare kare hazirlanir (_boot_tick).
	if _has_run:
		_boot_start()
	else:
		_sync_view(true)
	telemetry.stage("acilis", "esitle")
	_refresh()
	telemetry.stage("acilis", "yenile")
	_open_main_menu()
	telemetry.stage("acilis", "menu")
	_trace_frames("acilis", 4)
	_hd_start()


func _new_run(start_id := "") -> void:
	_boot_cancel()
	_map_warm_end(false)
	_return_to = {}
	if design:
		_exit_design()
	sim = Sim.new(content, "", null, start_id)
	sim.start_date = Time.get_date_string_from_system()
	_deorbit_shown = false
	replay = Replay.new()
	replay.scenario_id = content.scenario.id
	replay.seed_value = content.scenario.seed_value
	replay.start_id = sim.start_id
	replay.content_hash = _content_hash
	_saved_mark = _save_mark()
	_autosave_left = AUTOSAVE_SECONDS
	_speed = 0
	_speed_resume = 1
	_skip_until = 0
	_news_mark = {}
	_alarms = {}
	_last_tick_usec = 0
	_held_fraction = 0.0
	_layout_key = ""
	view.cancel_rebuild()            # onceki kosunun sahnesi ekranda kalmasin
	_announced.clear()
	_unlocks_seeded = false
	_reset_ship_watch()
	_map_key = ""
	_map_extra_sig = ""
	_sci_key = ""
	_sci_selected = ""
	_focus = 0
	view.set_site("leo")
	if _ship_panel != null:
		_close_ship()
	_ship_open = 0
	_ship_part = -1
	_refresh_title()


# --------------------------------------------------------------------- UI ---

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.theme = _make_theme()
	layer.add_child(_ui)

	_map = MapView.new()
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map.visible = false
	_map.node_tapped.connect(_on_map_node)
	_map.level_changed.connect(_on_map_level_changed)
	_map.zoom_changed.connect(_on_map_zoom_changed)
	_map.date_changed.connect(func(_real: bool) -> void:
		_map_key = ""
		if _map.is_visible_in_tree():
			_refresh_map())
	_ui.add_child(_map)
	_build_map_zoom_bar()

	# --- ust: solda istasyon kutusu, sagda zaman ve pusula (prototipteki duzen)
	var top := _hbox(16)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top_margin := _margin(top, 16, 16)
	top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_ui.add_child(top_margin)
	_top_ui = top_margin
	# Sol sutun: bilgi kutusu, altinda uyari kutusu.
	var left := _vbox(10)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(left)
	_stats_box = _build_stats()
	_stats_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(_stats_box)
	left.add_child(_build_warn())
	_set_ib_open(ib_open)
	_set_warn_open(warn_open)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(gap)
	var tools := _vbox(10)
	tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tools.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(tools)
	_speed_tools = tools
	_pause_button = _button(SPEED_LABELS[0], _toggle_pause, Vector2(TOUCH_HEIGHT + 12, TOUCH_HEIGHT))
	_pause_button.toggle_mode = true
	_pause_button.tooltip_text = "Duraklat / sürdür — skor saati de durur (boşluk)"
	# Duraklat dugmesinin solunda oyunun tarihi ve saati.
	var pause_row := _hbox(10)
	pause_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_row.size_flags_horizontal = Control.SIZE_SHRINK_END
	_date_label = _label(FONT_SMALL, C_TEXT)
	_date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_date_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_date_label.size_flags_vertical = Control.SIZE_FILL
	_date_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_date_label.add_theme_constant_override("outline_size", 8)
	_date_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_row.add_child(_date_label)
	pause_row.add_child(_pause_button)
	tools.add_child(pause_row)
	_speed_button = _button(SPEED_LABELS[1] + " ▾", _toggle_speed_menu, Vector2(TOUCH_HEIGHT + 12, TOUCH_HEIGHT))
	_speed_button.toggle_mode = true
	_speed_button.clip_text = false
	_speed_button.tooltip_text = "Simülasyon hızı: dokun, menüden seç"
	_speed_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	tools.add_child(_speed_button)
	_compass = _button("K", _on_compass, Vector2(TOUCH_HEIGHT + 12, TOUCH_HEIGHT))
	_compass.tooltip_text = "Kamerayı yeniden güneyden kuzeye çevir"
	_compass.size_flags_horizontal = Control.SIZE_SHRINK_END
	tools.add_child(_compass)

	# --- alt: bildirim, modul bilgisi ve modun cubugu; yukari dogru buyur
	var bottom := _vbox(10)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bottom_margin := _margin(bottom, 16, 16)
	bottom_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_margin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_ui.add_child(bottom_margin)

	_rebuild_note = _label(FONT_SMALL)
	_rebuild_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rebuild_note.add_theme_color_override("font_outline_color", Color.BLACK)
	_rebuild_note.add_theme_constant_override("outline_size", 10)
	_rebuild_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rebuild_note.visible = false
	bottom.add_child(_rebuild_note)
	_toast = _label(FONT_BASE)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 10)
	_toast.visible = false
	# Ayrintisi olan bildirim dokununca uzun metni acar.
	_on_tap(_toast, func() -> void:
		if _toast_detail != "":
			_show_help("", _toast_detail))
	bottom.add_child(_toast)
	_build_news()

	_inspector = _panel()
	_inspector.visible = false
	bottom.add_child(_inspector)
	var ib := _vbox(6)
	_inspector.add_child(_margin(ib, 22, 14))
	_inspect_label = _rich(FONT_SMALL)
	ib.add_child(_inspect_label)
	_inspect_actions = _flow()
	ib.add_child(_inspect_actions)

	_ship_pick = _panel()
	_ship_pick.visible = false
	bottom.add_child(_ship_pick)
	var sb := _vbox(6)
	_ship_pick.add_child(_margin(sb, 22, 14))
	_ship_pick_label = _label(FONT_SMALL)
	_ship_pick_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sb.add_child(_ship_pick_label)
	_ship_pick_actions = _flow()
	sb.add_child(_ship_pick_actions)

	bottom.add_child(_build_ship_screen_bar())
	bottom.add_child(_build_view_bar())
	bottom.add_child(_build_design_bar())
	bottom.add_child(_build_ship_bar())
	bottom.add_child(_build_map_bar())
	_build_science()

	_build_main_menu()
	_build_builds()
	_build_logistics()
	_build_info()
	_build_stalled()
	_build_ship_info()
	_build_confirm()    # en ustte: ana menudeki "Yeni oyun" onayi da bunu kullanir
	_build_help()
	_tutorial = TutorialScript.new()
	_tutorial.main = self
	_tutorial.auto_taught = _tut_auto_taught
	_ui.add_child(_tutorial)
	_tutorial.build()
	_drag_scroll = DragScrollScript.new()
	_drag_scroll.root = _ui
	add_child(_drag_scroll)


## Arayuz olcegini uygular: kok pencerenin icerik olcegi (yalnizca 2B).
func _apply_ui_scale() -> void:
	get_tree().root.content_scale_factor = ui_scale
	if _ui_scale_label != null:
		_ui_scale_label.text = "%%%d" % roundi(ui_scale * 100.0)
	_fit_widths()


## Sabit genislikli paneller mantiksal ekrandan genis olmasin; dugme
## satirlari dar ekranda iki (ya da bir) sutuna iner.
func _fit_widths() -> void:
	var w := get_viewport().get_visible_rect().size.x
	_place_date(w < NARROW_WIDTH)
	for e in _fit_panels:
		var panel: Control = e[0]
		if is_instance_valid(panel):
			var reserve := float(e[2])
			if reserve < 0.0:
				# Istasyon kutusu: sagdaki sutun (duraklat, hiz, pusula, tarih) + kenar bosluklari.
				reserve = (_speed_tools.get_combined_minimum_size().x if _speed_tools != null else TOUCH_HEIGHT + 12.0) + 16.0 * 3
			panel.custom_minimum_size.x = minf(float(e[1]), maxf(w - reserve, 200.0))
			if panel == _warn_panel and not warn_open:
				panel.custom_minimum_size.x = 0.0
			if panel == _stats_panel and not ib_open:
				panel.custom_minimum_size.x = 0.0
	for e in _fit_grids:
		var g: GridContainer = e[0]
		if is_instance_valid(g):
			g.columns = int(e[1]) if w >= NARROW_WIDTH else int(e[2])
	for e in _narrow_texts:
		var b: Button = e[0]
		if is_instance_valid(b):
			b.text = String(e[1]) if w >= NARROW_WIDTH else String(e[2])
	var h := get_viewport().get_visible_rect().size.y
	for e in _fit_scrolls:
		var sc: Control = e[0]
		if is_instance_valid(sc):
			sc.custom_minimum_size.y = minf(float(e[1]), maxf(h - float(e[2]), 200.0))


## Dar ekranda (dik telefon) tarih duraklat dugmesinin solundan sutunun
## altina iner ve kisalir: sag sutun yalniz dugme genisliginde kalir.
var _date_narrow := false


func _place_date(narrow: bool) -> void:
	if _date_label == null or _speed_tools == null:
		return
	_date_narrow = narrow
	var want: Node = _speed_tools if narrow else _pause_button.get_parent()
	if _date_label.get_parent() != want:
		_date_label.get_parent().remove_child(_date_label)
		want.add_child(_date_label)
		if not narrow:
			want.move_child(_date_label, 0)
		_fit_widths.call_deferred()    # sutun genisligi yer degisince yeniden olculur
	_date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if narrow else HORIZONTAL_ALIGNMENT_RIGHT
	if sim != null:
		_date_label.text = _date_text()


func _date_text() -> String:
	var hm := "%02d:%02d" % [(sim.tick % 1440) / 60, sim.tick % 60]
	if not _date_narrow:
		return "%s\n%s" % [_date_of(sim.tick), hm]
	# "19 Ara\n20:04": ay ilk uc harf.
	var full := _date_of(sim.tick).split(" ")
	return "%s %s\n%s" % [full[0], String(full[1]).left(3), hm]


## Dugme satiri: genis ekranda `wide`, dar ekranda `narrow` sutun.
func _grid_row(wide: int, narrow: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = wide
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	_fit_grids.append([g, wide, narrow])
	return g


func _on_ui_scale(step: int) -> void:
	var i := UI_SCALES.find(ui_scale)
	if i < 0:
		i = UI_SCALES.find(UI_SCALE_DEFAULT)
	ui_scale = float(UI_SCALES[clampi(i + step, 0, UI_SCALES.size() - 1)])
	_scale_saved = true
	_apply_ui_scale()
	if persist:
		_save_settings()


## Kayitli olcek yoksa: 2x, ama dar telefonda arayuz sahneyi tamamen
## kapatmasin diye mantiksal genislik MIN_LOGICAL_WIDTH'in altina inmez.
func _default_ui_scale() -> float:
	var w1 := get_viewport().get_visible_rect().size.x * get_tree().root.content_scale_factor
	for v in [2.0, 1.75, 1.5, 1.25]:
		if w1 / v >= MIN_LOGICAL_WIDTH:
			return v
	return 1.0


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	_scale_saved = cfg.has_section_key("arayuz", "olcek")
	var v := float(cfg.get_value("arayuz", "olcek", UI_SCALE_DEFAULT))
	ui_scale = v if UI_SCALES.has(v) else UI_SCALE_DEFAULT
	antialias = bool(cfg.get_value("grafik", "kenar_yumusatma", true))
	low_gfx = bool(cfg.get_value("grafik", "dusuk", false))
	hd_on = bool(cfg.get_value("grafik", "hd", true))
	_fold_open = cfg.get_value("arayuz", "acik_bolumler", {})
	tutorial = bool(cfg.get_value("egitim", "acik", true))
	ib_open = bool(cfg.get_value("arayuz", "bilgi_kutusu", true))
	warn_open = bool(cfg.get_value("arayuz", "uyari_kutusu", true))
	_tut_auto_taught = bool(cfg.get_value("egitim", "oto_siparis", false))
	auto_place = bool(cfg.get_value("tasarim", "oto_yerlestir", true))
	big_only = bool(cfg.get_value("tasarim", "en_buyukler", true))


func _save_settings() -> void:
	if not persist:
		return    # testler ve ekran goruntuleri oyuncunun ayarlarini ezmez
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("arayuz", "olcek", ui_scale)
	cfg.set_value("grafik", "kenar_yumusatma", antialias)
	cfg.set_value("grafik", "dusuk", low_gfx)
	cfg.set_value("grafik", "hd", hd_on)
	cfg.set_value("arayuz", "acik_bolumler", _fold_open)
	cfg.set_value("egitim", "acik", tutorial)
	cfg.set_value("arayuz", "bilgi_kutusu", ib_open)
	cfg.set_value("arayuz", "uyari_kutusu", warn_open)
	cfg.set_value("tasarim", "oto_yerlestir", auto_place)
	cfg.set_value("tasarim", "en_buyukler", big_only)
	cfg.set_value("egitim", "oto_siparis", _tutorial.auto_taught if _tutorial != null else _tut_auto_taught)
	cfg.save(SETTINGS_PATH)


func _apply_antialias() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_2X if antialias and not low_gfx else Viewport.MSAA_DISABLED
	if _mobile_web:
		get_viewport().scaling_3d_scale = MOBILE_3D_SCALE_LOW if low_gfx else MOBILE_3D_SCALE
	if _aa_check != null:
		_aa_check.set_pressed_no_signal(antialias)
		_aa_check.disabled = low_gfx
	if _low_check != null:
		_low_check.set_pressed_no_signal(low_gfx)
	view.set_low_gfx(low_gfx)
	_hd_refresh()


func _set_low_gfx(on: bool) -> void:
	low_gfx = on
	_aa_slow = 0.0
	_apply_antialias()
	if not on and hd_on:
		_hd_begin(0.0)
	if persist:
		_save_settings()


func _set_antialias(on: bool) -> void:
	antialias = on
	_aa_slow = 0.0
	_apply_antialias()
	if persist:
		_save_settings()


## Telefonda cihaz adi: tarayicinin prompt kutusu (vazgecilirse degismez).
func _ask_device_name_web() -> void:
	_device_name_edit.release_focus()
	var js := "(function(){var r=prompt(%s,%s);return r===null?'__doe_iptal__':r;})()" % [
		JSON.stringify("Cihaz adı (ör. Ali – Pixel 7)"), JSON.stringify(_device_name_edit.text)]
	var v: Variant = JavaScriptBridge.eval(js, true)
	if v == null or String(v) == "__doe_iptal__":
		return
	var t := String(v).strip_edges().left(_device_name_edit.max_length)
	_device_name_edit.text = t
	telemetry.set_device_name(t)


## Web (PWA): oyun dosyalari telefonda saklanir, yeni surum arka planda iner.
## Acilista yeni surum hazirsa hemen ona gecilir; oyun sirasinda gelirse sorulur.
func _pwa_watch() -> void:
	if not OS.has_feature("web"):
		return
	if JavaScriptBridge.pwa_needs_update():
		JavaScriptBridge.pwa_update()
		return
	JavaScriptBridge.pwa_update_available.connect(func() -> void:
		_ask("Yeni sürüm hazır", "Şimdi yenilensin mi? Oyun kaldığı yerden açılır.",
			"Yenile", func() -> void:
				_autosave()
				JavaScriptBridge.pwa_update()))


## Ana menudeki dugme: sunucudaki version.txt'yi (onbellege bakmadan) okur,
## build numarasini bu kopyayla karsilastirir; yeniyse oyunu kaydedip yeni
## surumu yukler.
func _check_update() -> void:
	if _update_http == null:
		_update_http = HTTPRequest.new()
		_update_http.timeout = 15.0
		add_child(_update_http)
		_update_http.request_completed.connect(_on_update_info)
	_update_http.cancel_request()
	var url := UPDATE_URL
	if OS.has_feature("web"):
		var here: Variant = JavaScriptBridge.eval("new URL('version.txt', location.href).href", true)
		if here != null and String(here).begins_with("http"):
			url = String(here)
	_update_button.text = "Kontrol ediliyor…"
	_update_button.disabled = true
	var err := _update_http.request("%s?t=%d" % [url, Time.get_ticks_usec()],
		PackedStringArray(["Cache-Control: no-cache"]))
	if err != OK:
		_update_done("Sunucuya ulaşılamadı")


func _on_update_info(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_update_done("Sunucuya ulaşılamadı")
		return
	var latest := 0
	for line in body.get_string_from_utf8().split("\n"):
		if line.strip_edges().begins_with("build="):
			latest = int(line.strip_edges().substr(6))
	var mine := int(BuildInfo.info()["build"])
	var r := update_verdict(mine, latest, OS.has_feature("web"))
	_update_done(r)
	if r.begins_with("Yeni sürüm"):
		_apply_update()


## Karar metni (testte de kullanilir): web'de yeni build varsa yukleme baslar.
static func update_verdict(mine: int, latest: int, web: bool) -> String:
	if latest <= 0:
		return "Sürüm bilgisi okunamadı"
	if mine > 0 and latest <= mine:
		return "Güncel ✓ (build %d)" % mine
	if not web:
		return "Sunucuda build %d var" % latest
	return "Yeni sürüm: build %d · yükleniyor…" % latest


func _update_done(text: String) -> void:
	_update_button.text = text
	_update_button.disabled = text.begins_with("Yeni sürüm")
	if not _update_button.disabled:
		get_tree().create_timer(4.0).timeout.connect(func() -> void:
			if is_instance_valid(_update_button) and not _update_button.disabled:
				_update_button.text = "Güncellemeleri kontrol et")


## Oyunu kaydeder; PWA guncellemesi hazirsa ona gecer, degilse kayitli
## service worker'lari ve onbellegi silip sayfayi yeniler (dosyalar
## sunucudan yeniden iner).
func _apply_update() -> void:
	_autosave(true)
	if JavaScriptBridge.pwa_needs_update():
		JavaScriptBridge.pwa_update()
		return
	JavaScriptBridge.eval("""(async function(){
		try {
			if ('serviceWorker' in navigator) {
				const rs = await navigator.serviceWorker.getRegistrations();
				for (const r of rs) { await r.unregister(); }
			}
			if (window.caches) {
				const ks = await caches.keys();
				for (const k of ks) { await caches.delete(k); }
			}
		} catch (e) {}
		location.reload();
	})()""", true)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventMouseMotion or event is InputEventScreenTouch \
			or event is InputEventScreenDrag or event is InputEventKey or event is InputEventMagnifyGesture \
			or event is InputEventPanGesture:
		_idle_t = 0.0
	if _help != null:
		_long_press_input(event)
	_guard_touch(event)


## Telefonda bir dokunus iki olaydir: once fare, sonra dokunus. Fare olayi bir
## pencereyi acar ya da kapatirsa dokunus olayi artik oraya gelen ogeye giderdi
## (yeni pencerenin dugmesi basilmis sayilirdi). Parmagin altindaki oge arada
## degistiyse dokunus olayi yutulur: o dokunus bitmistir.
var _touch_ctl: Control = null


func _guard_touch(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_touch_ctl = _control_at(_ui, event.position)
	elif event is InputEventScreenTouch and event.pressed and event.index == 0:
		var was: Variant = _touch_ctl
		_touch_ctl = null
		if not is_instance_valid(was) and typeof(was) == TYPE_OBJECT or was != _control_at(_ui, event.position):
			get_viewport().set_input_as_handled()


## Ekran noktasinda fareyi/dokunusu tutan gorunur bir arayuz ogesi var mi.
func _ui_hit(p: Vector2) -> bool:
	return _ui != null and _ui_hit_in(_ui, p)


func _ui_hit_in(n: Node, p: Vector2) -> bool:
	for c in n.get_children():
		var ctl := c as Control
		if ctl == null or not ctl.visible:
			continue
		if ctl.mouse_filter != Control.MOUSE_FILTER_IGNORE and ctl.get_global_rect().has_point(p):
			return true
		if _ui_hit_in(ctl, p):
			return true
	return false


## Sahneyi ortan bir pencere ya da menu acik mi (sahne girdisi almaz).
func _popup_open() -> bool:
	return (_info != null and _info.visible) or (_stalled_popup != null and _stalled_popup.visible) \
		or (_sci != null and _sci.visible) or (_logi != null and _logi.visible) or (_builds != null and _builds.visible) \
		or (_menu_shade != null and _menu_shade.visible) or (_confirm != null and _confirm.visible)


## Buyuk pencere (bilgi, lojistik, insaat) ekrani kapliyor mu: telefonda
## neredeyse tamamini orter, arkadaki 3B sahne gorunmez ve cizilmez (kare
## hesaba kalir). Genis ekranda sahne kenarlardan gorunur, cizilmeye devam eder.
func _scene_covered() -> bool:
	var screen_w := get_viewport().get_visible_rect().size.x
	for shade: Control in [_info, _logi, _builds]:
		if shade == null or not shade.visible:
			continue
		var panel := shade.get_child(0).get_child(0) as Control
		if panel.size.x >= screen_w * COVER_SHARE:
			return true
	return false


## Pencere ekran genisliginin bu kadarini tutuyorsa sahneyi ortmus sayilir.
const COVER_SHARE := 0.8


## Yalniz web: gelistirme masaustunde (ve test araclarinda) tavan yok.
func _pace_frames(delta: float) -> void:
	if not OS.has_feature("web"):
		return
	_idle_t += delta
	if _working():
		_idle_t = 0.0    # oyuncu bekliyor: tavan 10'a inerse plan dort kat yavaslar
	var covered := (_info != null and _info.visible) or (_stalled_popup != null and _stalled_popup.visible) \
		or (_sci != null and _sci.visible) or (_logi != null and _logi.visible) or (_builds != null and _builds.visible)
	var cap := MOBILE_FPS if _mobile_web else 0
	# Hizli ilerlerken (1 gun/s ve ustu) pencere acikken de tavan inmez: her
	# kare hesaba sure verir, az kare oyun saatini yavaslatir.
	if _idle_t > IDLE_AFTER and (_speed == 0 or (covered and TICK_RATES[_speed] < SIM_FAST_RATE)):
		cap = IDLE_FPS
	if Engine.max_fps != cap:
		Engine.max_fps = cap


## Oyuncunun bitmesini bekledigi kareye bolunmus bir is suruyor: yeniden
## duzenleme plani ya da ardindan sahnenin sessiz yenilenmesi. Ekrana
## dokunulmasa da "bosta" sayilmaz (telefon gunlugu b277: plan 14,8 sn surdu,
## cunku oyun durmusken kare tavani 10'a inip plana karede 24 ms birakiyordu).
func _working() -> bool:
	return _rearrange_job != null or (view != null and view.rebuilding())


## Kare hizi uzun sure dusukse dusuk grafigi oturumda bir kez kendiliginden
## acar. Oyun durmusken, bir pencere acikken ya da sekme arka plandayken sayilmaz.
func _watch_frame_rate(delta: float) -> void:
	# Acilistaki ilk saniyeler (yukleme, golgelendirici derleme) sayilmaz.
	# Yalniz us (3B) ekranlari olculur; harita, menu ve tam ekran listeler sayilmaz.
	if low_gfx or _aa_asked or _confirm == null or _confirm.visible or not get_window().has_focus() \
			or Time.get_ticks_msec() < 8000 or not _on_base_screen():
		_aa_slow = 0.0
		return
	# Tavanli karede (telefon 30, bostayken 10) yavaslik sayilmaz. Kareyi hesap
	# uzatiyorsa (oyun saatine yetisemiyor) da sayilmaz: grafik dusurmek care degil.
	if (Engine.max_fps > 0 and Engine.max_fps < AA_MIN_FPS) or (_sim_behind and TICK_RATES[_speed] > 0):
		_aa_slow = 0.0
		return
	var min_fps := AA_MIN_FPS if Engine.max_fps == 0 else mini(AA_MIN_FPS, Engine.max_fps * 4 / 5)
	if Engine.get_frames_per_second() < min_fps:
		_aa_slow += delta
	else:
		_aa_slow = 0.0
	if _aa_slow >= AA_SLOW_SECONDS:
		# Sormadan acilir: oyun akmaya devam etsin, suslemeler azalsin.
		_aa_asked = true
		var fps := roundi(Engine.get_frames_per_second())
		_set_low_gfx(true)
		_toast_msg("Düşük grafik açıldı (%d fps)" % fps, "Kare hızı düşük olduğu için düşük grafik açıldı. Ana menüden kapatılabilir.")


## Us sahnesi ekranda mi: harita, ana menu, arastirma/lojistik/insa listeleri degil.
func _on_base_screen() -> bool:
	return not map_open and not _main_menu.visible and not (_sci != null and _sci.visible) \
		and not (_logi != null and _logi.visible) and not (_builds != null and _builds.visible)


## Sol ustteki istasyon kutusu: yalnizca karar verdiren degerler. Depolar ve
## tam kapasite ayrintisi ▾ ile acilir; kapaliyken sahne gorunur kalir.
func _build_stats() -> Control:
	var panel := _panel()
	panel.custom_minimum_size = Vector2(STATS_WIDTH, 0)
	# Sagdaki hiz dugmeleri kadar yer birakir (-1: genislik _fit_widths'te olculur).
	_fit_panels.append([panel, STATS_WIDTH, -1])
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_stats_panel = panel
	var box := _vbox(4)
	# Kenar boslugu uyari kutusuyla ayni: ac/kapa dugmeleri alt alta hizali.
	panel.add_child(_margin(box, 0, 4))

	var head := _hbox(12)
	box.add_child(head)
	# Ac/kapa: kapaliyken kutu yalniz bu dugme ve istasyon adi kadar.
	_ib_toggle = _icon_button("fold", _toggle_ib, Vector2(TOUCH_HEIGHT - 24, TOUCH_HEIGHT - 24), 30)
	_ib_toggle.tooltip_text = "Bilgi kutusunu kapat / aç"
	_ib_toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_ib_toggle)
	_ib_body = _vbox(4)
	box.add_child(_ib_body)
	_ship_line = _label(FONT_SMALL, C_DIM)
	_ship_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ship_line.visible = false
	_ib_body.add_child(_ship_line)
	# Gemi bilgi satirlari: yakit, yukler, suren is (cubuklu).
	_ship_info = _vbox(3)
	_ship_info.visible = false
	_ib_body.add_child(_ship_info)
	_station_body = _vbox(4)
	_ib_body.add_child(_station_body)
	_title = Button.new()
	_title.text = content.scenario.station_name + " ▾"
	_title.icon = Icons.tex("base")
	_title.expand_icon = false
	_title.add_theme_font_size_override("font_size", FONT_TITLE)
	_title.add_theme_constant_override("icon_max_width", FONT_TITLE)
	_title.add_theme_constant_override("h_separation", 12)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.focus_mode = Control.FOCUS_NONE
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		_title.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	_title.add_theme_color_override("font_color", Color(0.91, 0.93, 0.96))
	_title.add_theme_color_override("font_hover_color", Color(1.0, 0.72, 0.45))
	_title.add_theme_color_override("font_pressed_color", C_ACCENT)
	_title.add_theme_color_override("font_disabled_color", Color(0.91, 0.93, 0.96))
	_title.tooltip_text = "İstasyonlar ve gemiler: dokun, birine geç"
	_title.pressed.connect(_toggle_pick_menu)
	head.add_child(_title)
	# Kapali kutuda kredi adin yaninda durur: dokununca kasa.
	_head_credits = _label(FONT_SMALL, Color(0.91, 0.93, 0.96))
	# Addan ayrik dursun.
	var credit_pad := StyleBoxEmpty.new()
	credit_pad.content_margin_left = 6
	_head_credits.add_theme_stylebox_override("normal", credit_pad)
	_head_credits.visible = false
	_head_credits.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_head_credits.mouse_filter = Control.MOUSE_FILTER_STOP
	_head_credits.tooltip_text = "Kasa: kredi hattı, giderler, son 7 günün geliri"
	_head_credits.set_meta("uzun_bas", true)
	_on_tap(_head_credits, _open_info.bind("kasa"))
	head.add_child(_head_credits)
	_mode_tag = Label.new()
	_mode_tag.text = "TASARIM"
	_mode_tag.add_theme_font_size_override("font_size", FONT_SMALL)
	_mode_tag.add_theme_color_override("font_color", Color(0.09, 0.035, 0.0))
	var tag_box := StyleBoxFlat.new()
	tag_box.bg_color = C_ACCENT
	tag_box.set_corner_radius_all(10)
	tag_box.content_margin_left = 12
	tag_box.content_margin_right = 12
	_mode_tag.add_theme_stylebox_override("normal", tag_box)
	_mode_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mode_tag.visible = false
	head.add_child(_mode_tag)
	# Irtifa satiri; sagda depolar ve ayrintilar (▾ / ▴).
	var crow := _hbox(8)
	_station_body.add_child(crow)
	_clock = _label(FONT_SMALL, C_DIM)
	_clock.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_clock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clock.set_meta("uzun_bas", true)
	_tap_info(_clock, "yorunge")
	crow.add_child(_clock)
	_details_button = _button("▾", _toggle_details, Vector2(TOUCH_HEIGHT - 24, TOUCH_HEIGHT - 32))
	_details_button.tooltip_text = "Depolar ve ayrıntılar"
	_details_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crow.add_child(_details_button)

	# Hedef satiri: oyunun amaci hep gorunur; dokununca Hedef sayfasi. Uc hedef
	# tek satira sigsin diye izgaranin disinda, tam genislikte ve kucuk yaziyla.
	_goal_line = _label(FONT_SMALL)
	_goal_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_goal_line.tooltip_text = "Hedef: Dünya'ya teslimat ve enerji"
	_goal_line.set_meta("uzun_bas", true)
	_tap_info(_goal_line, "hedef")
	_station_body.add_child(_goal_line)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 2)
	_station_body.add_child(grid)
	_credits = _stat_row(grid, "₢ Kredi")
	# Kredi satiri dokunulur: kasa penceresi.
	for c in [grid.get_child(grid.get_child_count() - 2), _credits]:
		var l: Label = c
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		l.tooltip_text = "Kasa: kredi hattı, giderler, son 7 günün geliri"
		l.set_meta("uzun_bas", true)
		_on_tap(l, _open_info.bind("kasa"))
	_power = _stat_row(grid, SYM_POWER + " Güç")
	_power.set_meta("uzun_bas", true)
	_tap_info(grid.get_child(grid.get_child_count() - 2), "enerji")
	_tap_info(_power, "enerji")
	# Pil doluluk cubugu: Guc degerinin altinda, depo cubuklariyla ayni
	# genislikte (iki esit sutunun sagi), ayni mavi. Cubuk satiri ayri bir izgarada
	# durdugu icin alttaki satirlar ikinci izgaraya gecer.
	_batt_row = GridContainer.new()
	_batt_row.columns = 2
	_batt_row.add_theme_constant_override("h_separation", 20)
	_station_body.add_child(_batt_row)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_batt_row.add_child(gap)
	_batt_bar = ProgressBar.new()
	_batt_bar.show_percentage = false
	_batt_bar.custom_minimum_size = Vector2(0, 8)
	_batt_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_batt_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_batt_row.add_child(_batt_bar)
	_tap_info(_batt_row, "enerji")
	grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 2)
	_station_body.add_child(grid)
	_heat = _stat_row(grid, SYM_HEAT + " Isı")
	_heat.set_meta("uzun_bas", true)
	_tap_info(grid.get_child(grid.get_child_count() - 2), "enerji")
	_tap_info(_heat, "enerji")
	_work = _stat_row(grid, SYM_ROBOT + " İşgücü")
	_work.set_meta("uzun_bas", true)
	for c: Control in [grid.get_child(grid.get_child_count() - 2), _work]:
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		_on_tap(c, _open_maint)
	_build_box = _button("", _open_builds, Vector2(0, TOUCH_HEIGHT - 16))
	_build_box.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_build_box.add_theme_font_size_override("font_size", FONT_SMALL)
	_build_box.tooltip_text = "İnşaat sırası: süren inşaat · +sıradaki · ● eksik malzeme. Dokun: sırayı ve eksikleri gör."
	_build_box.visible = false
	_station_body.add_child(_build_box)


	_details = _vbox(6)
	_details.visible = false
	_station_body.add_child(_details)
	# Depolama: iki sutunlu kucuk kartlar — ad + stok/kapasite, altinda ince cubuk.
	_bars = GridContainer.new()
	_bars.columns = 2
	_bars.add_theme_constant_override("h_separation", 20)
	_bars.add_theme_constant_override("v_separation", 6)
	_details.add_child(_bars)
	for rid in content.resource_order:
		var cellbox := _vbox(2)
		cellbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var val := _label(FONT_SMALL - 3, C_DIM)
		val.clip_text = true
		var pb := ProgressBar.new()
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0, 8)
		pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tap_info(cellbox, "depo")
		cellbox.add_child(val)
		cellbox.add_child(pb)
		_bars.add_child(cellbox)
		_bar_rows[rid] = [val, pb]
	_fps = _label(FONT_SMALL - 4, C_DIM)
	_details.add_child(_fps)
	# Siparis: Depo sayfasinda (bilgi penceresi), "Depo kur"un altinda.
	# Dugmeler ustte; altinda sabit yukseklikli yazi alani: ne ismarlanacagi
	# (yapi taslari) ve yoldaki/dokdaki siparisler. Yazi degisince dugmeler
	# ve alttaki Bilesenler kaymaz.
	_supply_box = _vbox(8)
	var shead := _label(FONT_SMALL, C_ACCENT)
	shead.text = "Sipariş"
	_supply_box.add_child(_with_help(shead, "Sipariş", "Dünya'dan yapı taşı (▦ yapı elemanı, ❂ mekanizma, ⌁ elektronik) ve su ısmarlanır; "
		+ "roketle gelir, iskeleye yanaşıp depoya iner.\nOtomatik sipariş — Bileşen ✓: stok %20'nin altına inince ya da inşaata eksik kalınca kendiliğinden ısmarlanır. "
		+ "Su ✓: satın alma çizgisinin (%80) altına inince tam kapsül; Gemi Limanı varsa depo yarıya inince yük gemisi.\nAlttaki satır: depodaki / inşaatların istediği, (−n) eksik; ➶ yolda, ⚓ dokta / iskele."))
	var r1 := _grid_row(2, 2)
	_supply_box.add_child(r1)
	_order_row = r1
	_order_button = _button("Sipariş Ver", _on_order_pressed)
	r1.add_child(_order_button)
	_water_button = _button("Su Siparişi", _on_water_pressed)
	r1.add_child(_water_button)
	# Otomatik siparis anahtarlari (yeni oyunda ikisi de acik).
	var auto_head := _label(FONT_SMALL, C_DIM)
	auto_head.text = "Otomatik sipariş ver:"
	_supply_box.add_child(auto_head)
	_auto_head = auto_head
	_auto_row = _grid_row(2, 2)
	_supply_box.add_child(_auto_row)
	_auto_comp_button = _button("", _toggle_auto_comp)
	_auto_comp_button.tooltip_text = "Bileşen %20'nin altına inince ya da inşaata eksik kalınca Dünya'dan kendiliğinden ısmarlanır."
	_auto_row.add_child(_auto_comp_button)
	_auto_water_button = _button("", _toggle_auto_water)
	_auto_water_button.tooltip_text = "Su satın alma çizgisinin altına inince en ucuz hattan tam kapsül ısmarlanır; yolda tüketilecek su hesaba katılır. Çizgiler Lojistik'te."
	_auto_row.add_child(_auto_water_button)
	var supply_text := _vbox(4)
	supply_text.custom_minimum_size = Vector2(0, FONT_SMALL * 3)
	_supply_box.add_child(supply_text)
	_bill = _label(FONT_SMALL, C_DIM)
	_bill.set_meta("uzun_bas", true)
	_bill.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	supply_text.add_child(_bill)
	_orders_label = _label(FONT_SMALL, C_DIM)
	_orders_label.set_meta("uzun_bas", true)
	_orders_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	supply_text.add_child(_orders_label)
	_return_button = _button("Kargoyu iade et", _on_return_pressed)
	_return_button.visible = false
	supply_text.add_child(_return_button)
	# Buyuk yazida bedel kirpilmasin: metin dugme icinde iki satira iner.
	for b in [_order_button, _water_button, _return_button]:
		(b as Button).clip_text = false
		(b as Button).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_comp_wait_line = _label(FONT_SMALL, C_WARN)
	_comp_wait_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_comp_wait_line.visible = false
	_tap_info(_comp_wait_line, "depo")
	_comp_wait_line.tooltip_text = "Maden istasyonunun siparişi Şafak'tan gönderilir: Şafak'ta stok yoksa bekler. Madenden gelen yük sığmıyorsa Şafak'a depo kur ya da satın almayı kıs."
	_comp_wait_line.set_meta("uzun_bas", true)
	_station_body.add_child(_comp_wait_line)
	# Bilesen ya da su otomatik ismarlanmiyorsa siparis dugmeleri burada da.
	_hud_order_row = _grid_row(2, 2)
	_hud_order_row.visible = false
	_station_body.add_child(_hud_order_row)
	_hud_order_button = _button("Sipariş Ver", _on_order_pressed)
	_hud_water_button = _button("Su Siparişi", _on_water_pressed)
	for b in [_hud_order_button, _hud_water_button]:
		(b as Button).add_theme_font_size_override("font_size", FONT_SMALL)
		(b as Button).clip_text = false
		(b as Button).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hud_order_row.add_child(b)
	# En altta, hep yer tutan satir: duran moduller gelip gidince ustteki
	# yazilar kaymaz.
	_stalled_line = _label(FONT_SMALL, C_WARN)
	_stalled_line.text = " "
	_stalled_line.clip_text = true
	_stalled_line.mouse_filter = Control.MOUSE_FILTER_STOP
	_on_tap(_stalled_line, func() -> void:
		if _stalled_line.text.strip_edges() != "":
			_open_stalled())
	_station_body.add_child(_stalled_line)
	return panel


## Uyari kutusu: solda -/+ ile kuculur (yalniz + kalir). Kirmizi uyari varsa
## kutu kirmizi-pembe yanip soner, yalniz sari varsa sari durur; uyari yoksa
## gorunmez.
func _build_warn() -> Control:
	_warn_panel = PanelContainer.new()
	_warn_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_warn_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_warn_style = _box(C_PANEL, Color(1, 1, 1, 0.1), 24)
	_warn_style.content_margin_left = 18
	_warn_style.content_margin_right = 18
	_warn_style.content_margin_top = 12
	_warn_style.content_margin_bottom = 12
	_warn_panel.add_theme_stylebox_override("panel", _warn_style)
	_fit_panels.append([_warn_panel, STATS_WIDTH, -1])
	_warn_panel.visible = false
	var row := _hbox(10)
	_warn_panel.add_child(row)
	_warn_toggle = _icon_button("fold", _toggle_warn, Vector2(TOUCH_HEIGHT - 24, TOUCH_HEIGHT - 24), 30)
	_warn_toggle.tooltip_text = "Uyarıları küçült / aç"
	_warn_btn_style = _box(C_PANEL, Color(1, 1, 1, 0.1), 16)
	_warn_toggle.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(_warn_toggle)
	# Uyarilar: kisa sembollu rozetler; dokununca nedeni ve cozumu.
	_status = _flow()
	_status.add_theme_constant_override("h_separation", 6)
	_status.add_theme_constant_override("v_separation", 6)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_status)
	return _warn_panel


func _toggle_warn() -> void:
	_set_warn_open(not warn_open)
	_save_settings()


func _set_warn_open(on: bool) -> void:
	warn_open = on
	if _warn_panel == null:
		return
	_status.visible = on
	_warn_toggle.icon = Icons.tex("fold" if on else "unfold")
	# Renk yalniz -/+ dugmesinde; kutunun zemini sade, kapaliyken hic yok.
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		_warn_toggle.add_theme_stylebox_override(st, _warn_btn_style)
	if on:
		_warn_panel.remove_theme_stylebox_override("panel")
		_warn_panel.add_theme_stylebox_override("panel", _warn_style)
	else:
		var clear := _warn_style.duplicate() as StyleBoxFlat
		clear.bg_color = Color(0, 0, 0, 0)
		clear.border_color = Color(0, 0, 0, 0)
		_warn_panel.add_theme_stylebox_override("panel", clear)
	_warn_panel.reset_size()
	_fit_widths()


## Gorunurluk ve renk (her kare): istasyon kutusu gorunurken ve uyari varken.
func _sync_warn(delta: float) -> void:
	if _warn_panel == null:
		return
	var show := _warn_has and _stats_box.visible and _ship_open == 0
	_warn_panel.visible = show
	if not show:
		return
	# Yalniz -/+ dugmesi renkli (kirmizi ya da sari); kapaliyken kirmizi
	# uyari varsa kirmizi-pembe yanip soner.
	var bg := Color(0.42, 0.3, 0.03, 0.88)
	var border := Color(1.0, 0.78, 0.3, 0.85)
	if _warn_bad:
		bg = Color(0.5, 0.06, 0.06, 0.88)
		border = Color(1.0, 0.35, 0.3, 0.9)
		if not warn_open:
			_warn_clock += delta
			var k := 0.5 + 0.5 * sin(_warn_clock * TAU * 0.8)
			bg = bg.lerp(Color(0.82, 0.32, 0.5, 0.88), k)
			border = border.lerp(Color(1.0, 0.65, 0.8, 0.9), k)
	_warn_btn_style.bg_color = bg
	_warn_btn_style.border_color = border


## Dokununca bilgi penceresini o sekmede acar.
func _tap_info(c: Control, tab: String) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	_on_tap(c, _open_info.bind(tab))


## Tam dokunus (dugme olmayan ogeler): bas, kaydirmadan ayni ogede birak.
## Basar basmaz calissaydi acilan pencerede parmagin altina gelen dugme de
## ayni dokunusla calisirdi.
const TAP_SLOP := 24.0


func _on_tap(c: Control, cb: Callable) -> void:
	var down := [false, Vector2.ZERO]
	c.gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			down[0] = true
			down[1] = mb.position
			return
		var ok: bool = down[0] and mb.position.distance_to(down[1]) < TAP_SLOP
		down[0] = false
		# Uzun basmanin actigi ipucu: ayni dokunus ogenin kendisini acmaz.
		if _help != null and _help.visible and c != _help and not _help.is_ancestor_of(c):
			return
		if ok:
			cb.call())


## Iki sutunlu satir: solda soluk ad, sagda deger. Degerin etiketini dondurur.
func _stat_row(grid: GridContainer, name: String) -> Label:
	var k := _label(FONT_BASE - 2, C_DIM)
	k.text = name
	grid.add_child(k)
	var v := _label(FONT_BASE - 2)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Dar ekranda (buyuk yazi) kirpilmaz, ikinci satira iner.
	v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	grid.add_child(v)
	return v


func _toggle_details() -> void:
	_details.visible = not _details.visible
	_details_button.text = "▴" if _details.visible else "▾"


## Bilgi kutusu: acik (tum satirlar) ya da tek satir (ac/kapa + ad + kredi).
func _toggle_ib() -> void:
	_set_ib_open(not ib_open)
	_save_settings()


func _set_ib_open(on: bool) -> void:
	ib_open = on
	if _ib_body == null:
		return
	_ib_body.visible = on
	_ib_toggle.icon = Icons.tex("fold" if on else "unfold")
	var fs := FONT_TITLE if on else FONT_BASE
	_title.add_theme_font_size_override("font_size", fs)
	_title.add_theme_constant_override("icon_max_width", fs)
	# Tek satirda ad sarilmaz: kutu adin genisligine iner.
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if on else TextServer.AUTOWRAP_OFF
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL if on else Control.SIZE_SHRINK_BEGIN
	_sync_head_credits()
	_stats_panel.reset_size()
	_fit_widths()


## Kapali kutuda kredi adin yaninda; acik kutuda ve gemi ekraninda gorunmez.
func _sync_head_credits() -> void:
	if _head_credits != null:
		_head_credits.visible = not ib_open and _ship_open == 0


## Yalniz simgeli dugme; px: simgenin ekrandaki kenari.
func _icon_button(icon: String, cb: Callable, min_size := Vector2(0, TOUCH_HEIGHT), px := 44) -> Button:
	var b := _button("", cb, min_size)
	b.icon = Icons.tex(icon)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", px)
	return b


## Dugmenin sag ust kosesinde turuncu nokta: bakilacak yeni bir sey var.
func _set_badge(b: Button, on: bool) -> void:
	var dot: Label = _badges.get(b)
	if dot == null:
		if not on:
			return
		dot = _label(FONT_SMALL - 6, C_ACCENT)
		dot.text = "●"
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		dot.position += Vector2(-22, 2)
		b.add_child(dot)
		_badges[b] = dot
	dot.visible = on


func has_badge(b: Button) -> bool:
	var dot: Label = _badges.get(b)
	return dot != null and dot.visible


## Izleme modu cubugu: tedarik ve tasarima gecis.
func _build_view_bar() -> Control:
	_view_bar = _panel()
	# Genis ekranda ortada, en cok 640; dar ekranda ekran boyu.
	_view_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_fit_panels.append([_view_bar, 640, 32])
	var r2 := _hbox(10)
	_view_bar.add_child(_margin(r2, 14, 8))
	var h := TOUCH_HEIGHT - 16
	var design_b := _icon_button("design", _enter_design, Vector2(0, h))
	design_b.tooltip_text = "Tasarım"
	_design_bar_button = design_b
	design_b.theme_type_variation = "PrimaryButton"
	design_b.tooltip_text = "Oyun durur, kamera tepeye geçer; modül ekle/sök, sonra ✓ ile kabul et."
	r2.add_child(design_b)
	_map_button = _icon_button("map", _open_map, Vector2(0, h))
	_map_button.tooltip_text = "Delta-v haritası: Dünya, istasyon ve Ay hattı."
	r2.add_child(_map_button)
	_sci_button = _icon_button("science", _open_science, Vector2(0, h))
	_sci_button.tooltip_text = "Araştırma: Dünya enstitüsü, yörünge laboratuvarı, araştırma gemisi."
	r2.add_child(_sci_button)
	_logi_button = _icon_button("logistics", _open_logistics, Vector2(0, h))
	_logi_button.tooltip_text = "İstasyon sınırları, satın alma, satış ve taşıyıcılar."
	r2.add_child(_logi_button)
	var menu_b := _icon_button("menu", _on_main_menu_pressed, Vector2(0, h))
	menu_b.tooltip_text = "Koşuyu kaydeder ve ana menüye döner."
	r2.add_child(menu_b)
	return _view_bar


## Ana menu: tam ekran ortu, ortada oyunun adi, "Devam et" ve "Yeni oyun".
## Arkada yuklenmis kosu gorunur; ortu dokunusu ona gecirmez.
func _build_main_menu() -> void:
	_main_menu = ColorRect.new()
	(_main_menu as ColorRect).color = Color(0.0, 0.01, 0.03, 0.62)
	_main_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_main_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	_main_menu.visible = false
	_ui.add_child(_main_menu)
	_ground = GroundSceneScript.new()
	_ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_main_menu.add_child(_ground)
	# Ekrana sigmazsa dikey kaydirilir (cubuk ya da parmakla); sigarsa ortada.
	# Genislik ekrana gore daralir: yatay kaydirma yok.
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_main_menu.add_child(scroll)
	_menu_center = scroll
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(center)
	var panel := _panel()
	panel.custom_minimum_size = Vector2(760, 0)
	_fit_panels.append([panel, 760, 32])
	center.add_child(panel)
	var stack := _vbox(14)
	panel.add_child(_margin(stack, 40, 40))
	var box := _vbox(14)
	_menu_box = box
	stack.add_child(box)
	_start_box = _build_start_choice()
	_start_box.visible = false
	stack.add_child(_start_box)
	var title := _label(FONT_TITLE + 24)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.text = String(ProjectSettings.get_setting("application/config/name", "Dawn of Expanse"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _label(FONT_BASE, C_DIM)
	sub.text = content.scenario.station_name
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 24)
	box.add_child(gap)
	_continue_button = _button("Devam et", _on_continue_pressed, Vector2(0, TOUCH_HEIGHT + 16))
	_continue_button.theme_type_variation = "PrimaryButton"
	box.add_child(_continue_button)
	_boot_bar = ProgressBar.new()
	_boot_bar.min_value = 0.0
	_boot_bar.max_value = 1.0
	_boot_bar.show_percentage = false
	_boot_bar.custom_minimum_size = Vector2(0, 14)
	_boot_bar.visible = false
	box.add_child(_boot_bar)
	_continue_info = _label(FONT_SMALL, C_DIM)
	_continue_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_continue_info)
	box.add_child(_button("Yeni oyun", _on_new_game_pressed, Vector2(0, TOUCH_HEIGHT + 16)))
	# Tam ekran: tarayicida sayfa cubuklari yer kaplar. Masaustunde pencere
	# zaten oyunun; dugme yalniz web'de gorunur.
	_fullscreen_button = _button("Tam ekran", _toggle_fullscreen, Vector2(0, TOUCH_HEIGHT + 16))
	_fullscreen_button.visible = OS.has_feature("web")
	box.add_child(_fullscreen_button)
	# Yazi boyutu: tum arayuz birlikte buyur/kuculur.
	var scale_title := _label(FONT_BASE, C_DIM)
	scale_title.text = "Yazı boyutu"
	scale_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(scale_title)
	var scale_row := _hbox(12)
	scale_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(scale_row)
	scale_row.add_child(_button("A−", _on_ui_scale.bind(-1), Vector2(TOUCH_HEIGHT + 16, TOUCH_HEIGHT)))
	_ui_scale_label = _label(FONT_BASE)
	_ui_scale_label.custom_minimum_size = Vector2(110, 0)
	_ui_scale_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scale_row.add_child(_ui_scale_label)
	scale_row.add_child(_button("A+", _on_ui_scale.bind(1), Vector2(TOUCH_HEIGHT + 16, TOUCH_HEIGHT)))
	var aa_row := _hbox(0)
	aa_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(aa_row)
	_aa_check = CheckBox.new()
	_aa_check.text = "Kenar yumuşatma"
	_aa_check.add_theme_font_size_override("font_size", FONT_BASE)
	_aa_check.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
	_aa_check.button_pressed = antialias
	_aa_check.toggled.connect(_set_antialias)
	aa_row.add_child(_aa_check)
	var low_row := _hbox(0)
	low_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(low_row)
	_low_check = CheckBox.new()
	_low_check.text = "Düşük grafik"
	_low_check.tooltip_text = "Gölge, kaynak ışığı ve püskürtmeler kapanır; zayıf cihazlarda oyun akıcı kalır."
	_low_check.set_meta("uzun_bas", true)
	_low_check.add_theme_font_size_override("font_size", FONT_BASE)
	_low_check.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
	_low_check.button_pressed = low_gfx
	_low_check.toggled.connect(_set_low_gfx)
	low_row.add_child(_low_check)
	var hd_row := _hbox(0)
	hd_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(hd_row)
	_hd_check = CheckBox.new()
	_hd_check.text = "HD görüntüler"
	_hd_check.tooltip_text = "Yüksek çözünürlüklü gökyüzü ve Dünya dokuları sunucudan iner (70 MB, bir kez). Kapalıyken paketteki dokular kullanılır."
	_hd_check.set_meta("uzun_bas", true)
	_hd_check.add_theme_font_size_override("font_size", FONT_BASE)
	_hd_check.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
	_hd_check.button_pressed = hd_on
	_hd_check.visible = false
	_hd_check.toggled.connect(_set_hd)
	hd_row.add_child(_hd_check)
	box.add_child(_tutorial_check())
	if telemetry != null and telemetry.enabled:
		# Test kaydi icin cihaz adi: kayitlar rastgele bir kimlikle gelir;
		# hangisinin kimin cihazi oldugunu bu ad soyler.
		_device_name_edit = LineEdit.new()
		_device_name_edit.placeholder_text = "Cihaz adı (ör. Ali – Pixel 7)"
		_device_name_edit.tooltip_text = "Test kaydında bu cihazı tanımak için. Boş bırakılabilir."
		_device_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
		_device_name_edit.add_theme_stylebox_override("normal", _box(Color(0.06, 0.09, 0.15, 0.86), Color(1, 1, 1, 0.22), 16))
		_device_name_edit.add_theme_stylebox_override("focus", _box(Color(0.06, 0.09, 0.15, 0.86), C_ACCENT, 16))
		_device_name_edit.text = telemetry.device_name
		_device_name_edit.max_length = 40
		_device_name_edit.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
		_device_name_edit.add_theme_font_size_override("font_size", FONT_SMALL)
		_device_name_edit.text_submitted.connect(func(t: String) -> void:
			telemetry.set_device_name(t)
			_device_name_edit.release_focus())
		_device_name_edit.focus_exited.connect(func() -> void: telemetry.set_device_name(_device_name_edit.text))
		if _mobile_web:
			# Telefon tarayicisinda Godot, Android klavyesinin yazdigini canvas'ta
			# almiyor (klavye acilir, kutu bos kalir): tarayicinin kendi kutusu.
			_device_name_edit.focus_entered.connect(_ask_device_name_web, CONNECT_DEFERRED)
		box.add_child(_device_name_edit)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 12)
	box.add_child(gap2)
	# Surum: "Devam et"in hemen ustunde, okunur boyda.
	_version_label = _label(FONT_BASE, C_DIM)
	_version_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_version_label.text = BuildInfo.label()
	_version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_version_label)
	box.move_child(_version_label, _continue_button.get_index())
	_update_button = _button("Güncellemeleri kontrol et", _check_update, Vector2(0, TOUCH_HEIGHT))
	_update_button.add_theme_font_size_override("font_size", FONT_SMALL)
	box.add_child(_update_button)
	box.move_child(_update_button, _continue_button.get_index())
	# Gorsel kaynaklari (docs/uzay-kaynaklari.md); bulut dokusu CC BY 4.0.
	var src := _label(FONT_SMALL - 6, C_DIM)
	src.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	src.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	src.text = "Dünya ve yıldızlar: NASA Blue Marble, Black Marble, Deep Star Maps · bulutlar: Solar System Scope (CC BY 4.0)"
	box.add_child(src)


## Yeni oyun (yer istasyonu): once gorev ozeti, sonra zorluk. Her zorlugun
## baslangic parasi, esnek hesabi ve ne kurulu geldigi; onerilen birincil dugme.
## Secilince roket kalkar, istasyona gecilir ve rehber (aciksa) karsilar.
func _build_start_choice() -> Control:
	var box := _vbox(10)
	var title := _label(FONT_TITLE)
	title.text = "Yer istasyonu · Görev"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var brief := _label(FONT_BASE)
	brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	brief.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brief.text = "Alçak yörüngede kalıcı bir üs kur, kasayı dengede tut."
	box.add_child(_with_help(brief, "Görev", "Şafak İstasyonu ~410 km'de, alçak Dünya yörüngesinde. "
		+ "Hava sürtünmesi onu her gün biraz alçaltır: itici ve yakıt olmadan sonunda düşer.\n\n"
		+ "Önce güç (panel, batarya), ısı (radyatör), itki ve yakıt üretimi gelir. Yapı taşları Dünya'dan roketle ısmarlanır; "
		+ "her şeyin bedeli kasadan çıkar.\n\n"
		+ "Esnek hesap: bakiye bu limite kadar eksiye inebilir; borcun faizi işler ve borç kendiliğinden kapanmaz. "
		+ "Kalıcı olmak için gelir (yakıt satışı, hizmetler, bilim) gideri karşılamalı."))
	for stid in content.scenario.start_order:
		var sd: ContentDb.StartDef = content.scenario.starts[stid]
		var cash := sd.credits if sd.credits > 0 else content.scenario.start_credits
		var limit := sd.credit_limit if sd.credit_limit > 0 else content.scenario.credit_limit
		var b := _button("%s · %s" % [sd.display_name, _money_short(cash)], _on_start_chosen.bind(stid), Vector2(0, TOUCH_HEIGHT + 16))
		b.tooltip_text = sd.description
		b.set_meta("uzun_bas", true)
		if stid == content.scenario.default_start:
			b.theme_type_variation = "PrimaryButton"
		box.add_child(b)
		var desc := _label(FONT_SMALL, C_DIM)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.text = "esnek hesap %s · %s" % [_money_short(limit), sd.summary]
		desc.tooltip_text = sd.description
		desc.set_meta("uzun_bas", true)
		desc.mouse_filter = Control.MOUSE_FILTER_PASS
		box.add_child(desc)
	box.add_child(_tutorial_check())
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	box.add_child(gap)
	box.add_child(_button("Geri", _show_start_choice.bind(false), Vector2(0, TOUCH_HEIGHT)))
	return box


## "Eğitim rehberi" anahtari (ana menude ve yeni oyun ekraninda; ikisi ayni ayar).
func _tutorial_check() -> Control:
	var row := _hbox(0)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var c := CheckBox.new()
	c.text = "Eğitim rehberi"
	c.tooltip_text = "Eksik kilit modülleri ve ayarları adım adım gösterir; basılacak düğme turuncu çerçevede."
	c.add_theme_font_size_override("font_size", FONT_BASE)
	c.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
	c.button_pressed = tutorial
	c.toggled.connect(_set_tutorial)
	row.add_child(c)
	_tut_checks.append(c)
	return row


func _set_tutorial(on: bool) -> void:
	if on and not tutorial and _tutorial != null:
		_tutorial.resume()
	tutorial = on
	for c in _tut_checks:
		c.set_pressed_no_signal(on)
	if persist:
		_save_settings()


## Rehber "Eğitimi bitir" ile kapandi.
func _tutorial_closed() -> void:
	_set_tutorial(false)
	_toast_msg("Eğitim kapandı · Menü'den yeniden açılır")


func _tutorial_saved() -> void:
	if persist:
		_save_settings()


func _show_start_choice(on: bool) -> void:
	_start_box.visible = on
	_menu_box.visible = not on


## Tasarim modu cubugu: ↶ ↷ | ozet | ✗ ✓, altinda fatura ve modul paleti.
func _build_design_bar() -> Control:
	_design_bar = _panel()
	_design_bar.visible = false
	var db := _vbox(8)
	_design_bar.add_child(_margin(db, 20, 14))
	var acts := _hbox(10)
	db.add_child(acts)
	var icon := Vector2(TOUCH_HEIGHT + 28, TOUCH_HEIGHT)
	_undo_button = _button("↶", _design_undo, icon)
	_undo_button.tooltip_text = "Geri al (Ctrl+Z)"
	acts.add_child(_undo_button)
	_redo_button = _button("↷", _design_redo, icon)
	_redo_button.tooltip_text = "İleri al (Ctrl+Y)"
	acts.add_child(_redo_button)
	_design_tag = _label(FONT_BASE)
	_design_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_design_tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_design_tag.clip_text = true
	acts.add_child(_design_tag)
	var cancel := _button("✗", _cancel_design, icon)
	cancel.theme_type_variation = "DangerButton"
	cancel.tooltip_text = "Tasarımdan çık, değişiklikleri at (Esc)"
	acts.add_child(cancel)
	var accept := _button("✓", _accept_design, icon)
	_accept_button = accept
	accept.theme_type_variation = "PrimaryButton"
	accept.tooltip_text = "Değişiklikleri kabul et ve çık"
	acts.add_child(accept)
	_design_bill = _label(FONT_SMALL, C_DIM)
	_design_bill.mouse_filter = Control.MOUSE_FILTER_PASS
	_design_bill.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var bill_row := _hbox(8)
	db.add_child(bill_row)
	_design_bill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bill_row.add_child(_design_bill)
	# Yeniden duzenle (Akin, 2026-12-29): yalniz taslakta degisiklik yokken gorunur.
	_rearrange_button = _button("⇄ Yeniden düzenle", _ask_rearrange, Vector2(270, 56))
	_rearrange_button.add_theme_font_size_override("font_size", FONT_SMALL)
	_rearrange_button.focus_mode = Control.FOCUS_NONE
	_rearrange_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rearrange_button.tooltip_text = "Modülleri kaydırarak üssü derli toplu hale getirir; gereksiz omurgalar sökülür"
	bill_row.add_child(_rearrange_button)
	_auto_check = CheckBox.new()
	_auto_check.text = "Oto. yerleştir"
	_auto_check.tooltip_text = "Seçilen modül kendiliğinden en uygun yere konur, kamera ona kayar"
	_auto_check.add_theme_font_size_override("font_size", FONT_SMALL)
	_auto_check.focus_mode = Control.FOCUS_NONE
	_auto_check.button_pressed = auto_place
	_auto_check.toggled.connect(func(on: bool) -> void:
		auto_place = on
		_save_settings())
	_auto_check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bill_row.add_child(_auto_check)
	_rearrange_row = _hbox(12)
	_rearrange_row.visible = false
	db.add_child(_rearrange_row)
	_rearrange_label = _label(FONT_SMALL)
	_rearrange_row.add_child(_rearrange_label)
	_rearrange_bar = ProgressBar.new()
	_rearrange_bar.show_percentage = false
	_rearrange_bar.custom_minimum_size = Vector2(0, 26)
	_rearrange_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rearrange_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rearrange_row.add_child(_rearrange_bar)
	var stop := _button("Durdur", _stop_rearrange, Vector2(170, 64))
	stop.add_theme_font_size_override("font_size", FONT_SMALL)
	_rearrange_row.add_child(stop)
	# Secenekler (Akin, 2026-12-29): kucuk modulleri sok + Basla / Vazgec. Kutu
	# kendi satirinda: dar telefonda iki dugmeyle yan yana yazisi sigmiyor.
	_rearrange_opts = _vbox(10)
	_rearrange_opts.visible = false
	db.add_child(_rearrange_opts)
	_rearrange_drop = CheckBox.new()
	_rearrange_drop.add_theme_font_size_override("font_size", FONT_SMALL)
	_rearrange_drop.focus_mode = Control.FOCUS_NONE
	_rearrange_drop.button_pressed = true
	_rearrange_drop.tooltip_text = "Aynı türün daha büyük boyu kurulu olan modüller sökülür (her türün en büyük boyu kalır); bileşenleri depoya döner"
	_rearrange_opts.add_child(_rearrange_drop)
	var opt_buttons := _hbox(12)
	_rearrange_opts.add_child(opt_buttons)
	var go := _button("Başla", _begin_rearrange, Vector2(170, 64))
	go.theme_type_variation = "PrimaryButton"
	go.add_theme_font_size_override("font_size", FONT_SMALL)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_buttons.add_child(go)
	var no := _button("Vazgeç", _dismiss_rearrange, Vector2(170, 64))
	no.add_theme_font_size_override("font_size", FONT_SMALL)
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_buttons.add_child(no)
	_rearrange_note = _label(FONT_SMALL, Color(1.0, 0.86, 0.35))
	_rearrange_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rearrange_note.visible = false
	db.add_child(_rearrange_note)
	# Palet: Sok + her grup icin bir dugme. Grup dugmesi kendi minik menusunu
	# acar; menu satirinda sembol, ad ve fatura vardir.
	_palette = _hbox(8)
	db.add_child(_palette)
	var remove := _palette_tile(REMOVE_SYMBOL, "Sök", _set_tool.bind("remove"), Color(1.0, 0.62, 0.56))
	(remove.get_meta("sub") as Label).text = "kaldır"
	remove.theme_type_variation = "RemoveTool"
	remove.tooltip_text = "Taslağı ya da modülü kaldır"
	remove.size_flags_stretch_ratio = 0.7
	_palette.add_child(remove)
	_palette_buttons["remove"] = remove
	_build_group_menus()
	_build_speed_menu()
	_build_pick_menu()
	for g in PALETTE_GROUPS:
		var gid: String = g["id"]
		if (_group_members[gid] as Array).is_empty():
			continue
		var b := _palette_tile(g["symbol"], g["title"], _toggle_group_menu.bind(gid))
		b.tooltip_text = g["title"]
		_palette.add_child(b)
		_group_buttons[gid] = b
		_group_choice[gid] = _group_members[gid][0]
		_update_group_button(gid)
	return _design_bar


## Palet satirindaki kare dugme: ustte iri sembol ve ad, altta soluk bir alt
## satir (grup dugmesinde o grupta secili modul). Semboller DejaVu yedeginden
## gelir ve yazi boyunda kucuk kalir; bu yuzden ayri, iri bir etikettedir.
func _palette_tile(symbol: String, title: String, cb: Callable, color := Color(0.91, 0.93, 0.96)) -> Button:
	var b := _button("", cb, Vector2(0, 124))
	b.toggle_mode = true
	b.clip_contents = true
	# Ust uste: sembol, ad, secili modul. Dar ekranda yedi dugme yan yana
	# sigsin diye her satir dugme genisliginde kirpilir ("…").
	var col := _vbox(0)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 2
	col.offset_right = -2
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var sym := _sym_node(symbol, FONT_BASE, color)
	if sym is Label:
		(sym as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sym)
	var name := _label(FONT_SMALL - 6, color)
	name.text = title
	b.set_meta("name", name)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.clip_text = true
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(name)
	var sub := _label(FONT_SMALL - 7, C_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.clip_text = true
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(sub)
	b.set_meta("sub", sub)
	return b


## Modulleri gruplara dagitir ve her grubun minik menusunu kurar. Menuler
## tam ekran bir ortunun icindedir: menu disina dokunmak menuyu kapatir ve
## dokunus sahneye gecmez (yanlislikla modul konmasin).
func _build_group_menus() -> void:
	var group_of := {}
	for g in PALETTE_GROUPS:
		_group_members[g["id"]] = []
		for cat in g["categories"]:
			group_of[cat] = g["id"]
	for mid in content.module_order:
		var d := content.get_module(mid)
		if d.is_root or d.outpost_root:
			continue
		var gid: String = group_of.get(d.category, PALETTE_GROUPS[0]["id"])
		(_group_members[gid] as Array).append(mid)

	_menu_shade = Control.new()
	_menu_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu_shade.visible = false
	_menu_shade.gui_input.connect(_on_shade_input)
	_ui.add_child(_menu_shade)
	for g in PALETTE_GROUPS:
		var gid: String = g["id"]
		if (_group_members[gid] as Array).is_empty():
			continue
		var menu := _menu_panel()
		_menu_shade.add_child(menu)
		_group_menus[gid] = menu
		var box := _vbox(6)
		menu.add_child(_margin(box, 12, 12))
		var head := _label(FONT_SMALL, C_DIM)
		head.text = "%s  %s" % [g["symbol"], g["title"]]
		box.add_child(head)
		# Boy sekmeleri: grupta buyuk boylu modul varsa gorunur (docs/15).
		var tiers := {}
		for mid in _group_members[gid]:
			tiers[content.get_module(mid).tier] = true
		_group_tier[gid] = 1
		_group_tier_tabs[gid] = {}
		if tiers.size() > 1:
			var only := CheckBox.new()
			only.name = "BigOnly"
			only.text = "Sadece en büyük modüller"
			only.tooltip_text = "Her türün yalnız kurulabilen en büyük boyu listelenir; kapalıyken bütün boylar sekmelerle"
			only.add_theme_font_size_override("font_size", FONT_SMALL)
			only.focus_mode = Control.FOCUS_NONE
			only.button_pressed = big_only
			only.toggled.connect(_set_big_only)
			box.add_child(only)
			_group_big_checks[gid] = only
			var tabs := _hbox(6)
			tabs.name = "TierTabs"
			box.add_child(tabs)
			for t in range(1, TIER_TABS.size() + 1):
				if not tiers.has(t):
					continue
				var tb := _button(TIER_TABS[t - 1], _set_group_tier.bind(gid, t))
				tb.toggle_mode = true
				tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				tabs.add_child(tb)
				_group_tier_tabs[gid][t] = tb
		# Uzun liste kayar: menu ekranin alt yarisini asmaz (_place_menu).
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		box.add_child(scroll)
		var items := _vbox(6)
		items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(items)
		menu.set_meta("scroll", scroll)
		for mid in _group_members[gid]:
			items.add_child(_menu_item(mid))


## Acilir hiz menusu (sagdaki hiz dugmesinin solunda): 1x..64x. Ortu palet
## menuleriyle ortak; disina dokunmak kapatir.
func _build_speed_menu() -> void:
	_speed_menu = _menu_panel()
	_speed_menu.custom_minimum_size = Vector2(400, 0)
	_menu_shade.add_child(_speed_menu)
	var box := _vbox(6)
	_speed_menu.add_child(_margin(box, 12, 12))
	var head := _label(FONT_SMALL, C_DIM)
	head.text = "Hız"
	box.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for i in range(1, TICK_RATES.size()):
		var b := _button(SPEED_NAMES[i], _pick_speed.bind(i))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.tooltip_text = "Oyun saatinde 1 saat ≈ %s gerçek" % _real_span(TICK_RATES[i])
		grid.add_child(b)
		_speed_items.append(b)
	_skip_button = _button("Sıradaki olay ▸▸", _skip_to_event)
	_skip_button.tooltip_text = "İnşaat, araştırma, gemi varışı ya da bir uyarıya kadar ileri sarar"
	box.add_child(_skip_button)


## Bir oyun saatinin bu hizda kac gercek saniye/dakika surdugu.
func _real_span(rate: float) -> String:
	var secs := 60.0 / rate
	return "%d sn" % roundi(secs) if secs < 90.0 else "%.1f dk" % (secs / 60.0)


func _toggle_speed_menu() -> void:
	if _speed_menu.visible:
		_close_speed_menu()
		return
	_close_group_menu()
	_speed_menu.visible = true
	_menu_shade.visible = true
	_ui.move_child(_menu_shade, -1)
	_speed_menu.reset_size()
	var msize := _speed_menu.get_combined_minimum_size()
	var btn := _speed_button.get_global_rect()
	var screen := _ui.get_rect().size
	_speed_menu.position = Vector2(maxf(16.0, btn.position.x - msize.x - 12.0),
		clampf(btn.position.y, 16.0, maxf(16.0, screen.y - msize.y - 16.0)))
	_refresh_speed_buttons()


func _close_speed_menu() -> void:
	if _speed_menu == null or not _speed_menu.visible:
		return
	_speed_menu.visible = false
	_menu_shade.visible = false
	_refresh_speed_buttons()


func _pick_speed(index: int) -> void:
	_on_speed_selected(index)
	_close_speed_menu()


## Duraklat dugmesi: duruyorsa son secilen hiza doner.
func _toggle_pause() -> void:
	_on_speed_selected(_speed_resume if _speed == 0 else 0)
	_refresh_speed_buttons()


func _refresh_speed_buttons() -> void:
	if _pause_button == null:
		return
	_pause_button.set_pressed_no_signal(_speed == 0)
	_speed_button.text = SPEED_LABELS[_speed_resume] + " ▾"
	_speed_button.set_pressed_no_signal(_speed_menu != null and _speed_menu.visible)
	_speed_button.modulate = Color(1, 1, 1, 0.6 if _speed == 0 else 1.0)
	for i in _speed_items.size():
		_speed_items[i].set_pressed_no_signal(i + 1 == _speed)


## Palet menusunun paneli: opak (arkadaki bilgi kutusu ve sahne yazisi
## karismasin), gizli baslar.
func _menu_panel() -> PanelContainer:
	var menu := _panel()
	menu.visible = false
	menu.custom_minimum_size = Vector2(MENU_WIDTH, 0)
	menu.add_theme_stylebox_override("panel", _box(Color(C_PANEL, 1.0), Color(1, 1, 1, 0.12), 24))
	return menu


## Acik palet menusunu grup dugmesinin hemen ustune, ekrana sigacak sekilde
## koyar; ortu en uste alinir (bilgi kutulari menunun ustunde kalmasin).
func _place_menu(menu: Control, button: Control) -> void:
	if not menu.visible:
		return
	_ui.move_child(_menu_shade, -1)
	var btn := button.get_global_rect()
	var screen := _ui.get_rect().size
	# Tasarim menusu cubugun tamaminin ustunde durur: ✓ ✗ ↶ hep gorunur.
	var floor_y := btn.position.y - 12.0
	if menu.has_meta("scroll") and _design_bar.is_visible_in_tree():
		floor_y = _design_bar.get_global_rect().position.y - 8.0
	if menu.has_meta("scroll"):
		# Ustte us gorunsun: modul konurken menu acik kalir.
		var sc: ScrollContainer = menu.get_meta("scroll")
		sc.custom_minimum_size.y = 0.0
		var rest := menu.get_combined_minimum_size().y
		var room := minf(floor_y - 24.0, maxf(screen.y * 0.45, 400.0)) - rest
		sc.custom_minimum_size.y = minf((sc.get_child(0) as Control).get_combined_minimum_size().y, maxf(room, 180.0))
	menu.reset_size()
	var msize := menu.get_combined_minimum_size()
	var x := clampf(btn.position.x + btn.size.x * 0.5 - msize.x * 0.5, 16.0, maxf(16.0, screen.x - msize.x - 16.0))
	var y := maxf(16.0, floor_y - msize.y)
	menu.position = Vector2(x, y)


## Menu satiri: solda iri sembol, ortada ad, sagda soluk fatura.
func _menu_item(mid: String) -> Button:
	var d := content.get_module(mid)
	var b := _button("", _pick_module.bind(mid))
	b.toggle_mode = true
	b.tooltip_text = _module_tooltip(d)
	var row := _hbox(14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -18
	b.add_child(row)
	var sym := _sym_node(_module_symbol(mid), FONT_TITLE, C_TEXT)
	sym.custom_minimum_size.x = 52
	if sym is Label:
		(sym as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		(sym as Label).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sym.size_flags_vertical = Control.SIZE_FILL
	row.add_child(sym)
	var flask := _sci_icon(FONT_BASE)
	flask.visible = false
	flask.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(flask)
	_menu_flasks[mid] = flask
	var name := _label(FONT_BASE)
	name.text = d.short_name
	_menu_names[mid] = name
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name.size_flags_vertical = Control.SIZE_FILL
	row.add_child(name)
	if _family(d.base_id()).size() > 1:
		var size := _label(FONT_SMALL, C_DIM if d.tier == 1 else C_ACCENT)
		size.text = TIER_TABS[d.tier - 1]
		size.visible = false
		size.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		size.size_flags_vertical = Control.SIZE_FILL
		row.add_child(size)
		_menu_sizes[mid] = size
	var count := _label(FONT_SMALL)
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.size_flags_vertical = Control.SIZE_FILL
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(count)
	_menu_counts[mid] = count
	var cost := _label(FONT_SMALL - 2, C_DIM)
	cost.text = _cost_text(d)
	cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost.size_flags_vertical = Control.SIZE_FILL
	row.add_child(cost)
	_menu_costs[mid] = cost
	_palette_buttons[mid] = b
	return b


## Boy sekmesi secildi: menu yalniz o boydaki modulleri gosterir.
func _set_group_tier(gid: String, tier: int) -> void:
	_group_tier[gid] = tier
	_apply_group_tier(gid)
	_place_mark()
	if _open_group == gid:
		_place_menu(_group_menus[gid], _group_buttons[gid])


## "Sadece en büyük modüller" kutusu (grup menulerinin ustunde, hepsi ayni ayar).
func _set_big_only(on: bool) -> void:
	if big_only == on:
		return
	big_only = on
	_save_settings()
	if not on:
		# Sekmeler geri gelir: her grup secili modulunun boyunda acilir.
		for gid in _group_choice.keys():
			_group_tier[gid] = content.get_module(_group_choice[gid]).tier
	_filter_palette()
	_set_tool(_tool)
	_place_mark()
	_menu_settle = 3    # liste kisalir / uzar: menu yeniden yerlesir


## Modul menuden secilebilir mi: menude var (_menu_ok) ve "en buyukler" kipinde
## ailesinin acik en buyuk boyundan kucuk degil. Acik en buyuk boyun ustundeki
## boylar (tek arastirmayla acilanlar) listede kalir; daha kucukleri cikmaz.
func _listed(mid: String) -> bool:
	if not bool(_palette_ok.get(mid, false)):
		return false
	var d := content.get_module(mid)
	return not big_only or d.tier >= int(_big_top.get(d.base_id(), 0))


## Ailenin menude acik en buyuk boyu (yoksa modulun kendisi).
func _big_of(mid: String) -> String:
	var base := content.base_of(mid)
	var top := int(_big_top.get(base, 0))
	for v in _family(base):
		if content.get_module(String(v)).tier == top:
			return String(v)
	return mid


## Grubun menusunde secili boydaki gosterilebilir moduller gorunur. Bir boyun
## gosterilecek modulu yoksa sekmesi gizlenir; tek boy kaldiysa sekmeler hic
## gorunmez. Secili boy bosaldiysa en kucuk dolu boya donulur.
## "En buyukler" kipinde (big_only) sekmeler gizlenir, her ailenin acik en buyuk
## boyu ile onun ustundeki tek arastirmalik boylar tek listede durur; adin
## yaninda boyu yazar (grupta birden cok boy gorunuyorsa: sekmelerin gorunecegi
## durum). Kutu da yalniz o durumda gorunur.
func _apply_group_tier(gid: String) -> void:
	var tabs: Dictionary = _group_tier_tabs.get(gid, {})
	var filled := {}
	for mid in _group_members[gid]:
		if bool(_palette_ok.get(mid, false)):
			filled[content.get_module(mid).tier] = true
	var tier: int = _group_tier.get(gid, 1)
	if not filled.has(tier):
		tier = 1
		for t in range(1, TIER_TABS.size() + 1):
			if filled.has(t):
				tier = t
				break
		_group_tier[gid] = tier
	var many := filled.size() > 1
	for t in tabs.keys():
		var tb := tabs[t] as Button
		tb.visible = filled.has(t)
		tb.set_pressed_no_signal(t == tier)
	if not tabs.is_empty():
		((tabs.values()[0] as Control).get_parent() as Control).visible = many and not big_only
	var only: CheckBox = _group_big_checks.get(gid)
	if only != null:
		only.visible = many
		only.set_pressed_no_signal(big_only)
	for mid in _group_members[gid]:
		var d := content.get_module(mid)
		(_palette_buttons[mid] as Button).visible = _listed(mid) if big_only \
			else bool(_palette_ok.get(mid, false)) and d.tier == tier
		var tag: Label = _menu_sizes.get(mid)
		var tagged := tag != null and big_only and many
		if tag != null:
			tag.visible = tagged
		# Boy ayri yazildiginda ad yalin kalir: "Ambar  Büyük" ("Büyük Ambar  Büyük" degil).
		(_menu_names[mid] as Label).text = content.get_module(d.base_id()).short_name if tagged else d.short_name


func _module_symbol(mid: String) -> String:
	return MODULE_SYMBOLS.get(content.base_of(mid), "■")


func _group_title(gid: String) -> String:
	for g in PALETTE_GROUPS:
		if g["id"] == gid:
			return g["title"]
	return ""


func _group_of(tool: String) -> String:
	for gid in _group_members.keys():
		if (_group_members[gid] as Array).has(tool):
			return gid
	return ""


## Grup dugmesinin alt satiri o grupta secili modulu gosterir. Basili gorunen
## tek grup vardir: menu aciksa acik olan, degilse secili aracin grubu.
func _update_group_button(gid: String) -> void:
	var mid: String = _group_choice[gid]
	var b: Button = _group_buttons[gid]
	# Dar dugmede sembol yer yer: yalniz kisa ad (grup sembolu zaten ustte).
	# "En buyukler" kipinde boy onekisiz ad: dar dugmede "Devasa Ambar"in yalniz
	# "Devasa"si sigiyordu.
	(b.get_meta("sub") as Label).text = content.get_module(content.base_of(mid) if big_only else mid).short_name
	b.set_pressed_no_signal(_open_group == gid if _open_group != "" else _tool == mid)


func _toggle_group_menu(gid: String) -> void:
	if _open_group == gid:
		_close_group_menu()
	else:
		_open_group_menu(gid)


## Menuyu grup dugmesinin hemen ustunde, ekrana sigacak sekilde acar.
func _open_group_menu(gid: String) -> void:
	_close_group_menu()
	_open_group = gid
	var menu: Control = _group_menus[gid]
	menu.visible = true
	_menu_shade.visible = true
	_refresh_menu_counts()
	_place_mark()
	_place_menu(menu, _group_buttons[gid])
	for k in _group_buttons.keys():
		_update_group_button(k)


func _close_group_menu() -> void:
	if _open_group == "":
		return
	(_group_menus[_open_group] as Control).visible = false
	_menu_shade.visible = false
	_stats_panel.visible = true
	_open_group = ""
	_mark_base = ""
	_place_mark()
	for k in _group_buttons.keys():
		_update_group_button(k)


## Menu satirindaki sayi: "(2)" ussde 2 tane var; "(1 +1)" 1 var, taslakta
## 1 daha ekleniyor; "(+1)" hic yok, ilk kez ekleniyor; "(2 −1)" biri
## sokulecek. Ussde olan = gercek kosudaki moduller (insaati suren dahil);
## +/− = taslagin gercek kosudan farki (_change_counts ile ayni sayim).
## Taslagin gercek usten farki: [eklenen moduller, sokulen moduller, sokumden
## kalan dolgu parcalar]. Kalan parca (omurga, koridor) oyuncunun ekledigi bir
## modul degildir: sokulen modulun yerinde kendiliginden kalir, bedeli iadeden
## dusulur; sayilara ve faturaya girmez. Tasari halindeki (sokulen de tasariydi)
## kalan parca ise kurulacaktir: eklenenlerle sayilir. Modul
## kimlikten sozlukle aranir: get_module listeyi bastan tarar, 200 modulde her
## cagrida 40 bin adim ediyordu (menu sayilari 8 ms, fatura 5 ms; 2026-12-28).
func _draft_diff() -> Array:
	var added: Array = []
	var removed: Array = []
	var left: Array = []
	var moved: Array = []
	var real_by := {}
	for m in st().modules:
		real_by[m.id] = m
	var draft_by := {}
	for m in _dst().modules:
		draft_by[m.id] = m
		var real: Sim.StationModule = real_by.get(m.id)
		if real == null or real.def_id != m.def_id:
			if m.left and m.state != Sim.ModuleState.PLANNED:
				left.append(m)
			else:
				added.append(m)
		elif _moved(real, m):
			moved.append(m)
	for m in st().modules:
		var d: Sim.StationModule = draft_by.get(m.id)
		if d == null or d.def_id != m.def_id:
			removed.append(m)
	return [added, removed, left, moved]


## Taslaktaki modul gercektekinden baska yerde ya da yonde mi (yeniden duzenleme)?
static func _moved(real: Sim.StationModule, draft: Sim.StationModule) -> bool:
	return real.x != draft.x or real.y != draft.y or real.foot_dir != draft.foot_dir \
		or real.zone_dir != draft.zone_dir


## Taslak bir yeniden duzenleme mi? O taslaga modul eklenip cikarilamaz: ya
## kabul edilir ya vazgecilir (geri al da vazgecmektir).
func _rearranged() -> bool:
	return design and not _ops.is_empty() and String((_ops[0] as Dictionary).get("type", "")) == "rearrange"


func _refresh_menu_counts() -> void:
	var have := {}
	var added := {}
	var removed := {}
	for m in st().modules:
		have[m.def_id] = int(have.get(m.def_id, 0)) + 1
	if _draft != null:
		var diff := _draft_diff()
		for m: Sim.StationModule in diff[0]:
			added[m.def_id] = int(added.get(m.def_id, 0)) + 1
		for m: Sim.StationModule in diff[1]:
			removed[m.def_id] = int(removed.get(m.def_id, 0)) + 1
	for mid in _menu_counts.keys():
		var l: Label = _menu_counts[mid]
		l.text = _count_text(int(have.get(mid, 0)), int(added.get(mid, 0)), int(removed.get(mid, 0)))
		l.add_theme_color_override("font_color",
			C_OK if added.has(mid) else (C_WARN if removed.has(mid) else C_DIM))


func _count_text(have: int, added: int, removed: int) -> String:
	var parts: Array[String] = []
	if have > 0:
		parts.append(str(have))
	if added > 0:
		parts.append("+%d" % added)
	if removed > 0:
		parts.append("−%d" % removed)
	return "" if parts.is_empty() else "(%s)" % " ".join(parts)


## Tam ekran pencerenin karartmasi: yalniz pencerenin DISINA kisa bir dokunus
## (bas-birak, kaymadan) kapatir. Tekerlek, kaydirma ve pencerenin icinden
## tasan surukleme kapatmaz.
var _shade_down := Vector2(-1e9, -1e9)


func _shade_tap(shade: Control, e: InputEvent, close: Callable) -> void:
	if not (e is InputEventMouseButton) or (e as InputEventMouseButton).button_index != MOUSE_BUTTON_LEFT:
		return
	var p := shade.get_local_mouse_position()
	if (e as InputEventMouseButton).pressed:
		_shade_down = p
		return
	var panel := shade.get_child(0).get_child(0) as Control
	var outside := func(q: Vector2) -> bool:
		return not panel.get_global_rect().has_point(shade.get_global_transform() * q)
	if p.distance_to(_shade_down) < 24.0 and outside.call(p) and outside.call(_shade_down):
		close.call()
	_shade_down = Vector2(-1e9, -1e9)


func _on_shade_input(event: InputEvent) -> void:
	var press := (event is InputEventMouseButton and (event as InputEventMouseButton).pressed
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed)
	if press:
		# Menu acikken tasarim cubugundaki dugmeler tek dokunusla calisir.
		var hit := _design_button_at(_menu_shade.get_global_mouse_position()) if _open_group != "" else null
		if hit != null:
			_menu_shade.accept_event()
			if event is InputEventScreenTouch:
				return    # ayni dokunusun fare olayi isler
			if hit != _group_buttons.get(_open_group) and hit != _undo_button and hit != _redo_button:
				_close_group_menu()
			hit.pressed.emit()
			if _open_group != "":
				_refresh_menu_counts()
			return
		_close_group_menu()
		_close_speed_menu()
		_close_pick_menu()
		_menu_shade.accept_event()


## Tasarim cubugunda bu noktadaki basilabilir dugme.
func _design_button_at(p: Vector2) -> Button:
	for c in _design_bar.find_children("*", "Button", true, false):
		var b := c as Button
		if b != _auto_check and b.is_visible_in_tree() and not b.disabled and b.get_global_rect().has_point(p):
			return b
	return null


func _pick_module(mid: String) -> void:
	if not _dst().module_unlocked(mid):
		_close_group_menu()
		_set_tool(_tool)
		_offer_unlock(content.get_module(mid))
		return
	_set_tool(mid)
	if not (design and auto_place):
		_close_group_menu()
		return
	# Menu acik kalir: ayni modulden art arda kurulabilsin. Bilgi kutusu
	# kapanana kadar gizlenir ki us gorunsun.
	if _open_group != "":
		_stats_panel.visible = false
		_mark_base = content.base_of(mid)
		_place_mark()
	_auto_place(mid)
	_refresh_menu_counts()
	_menu_settle = 3    # fatura satiri uzayinca cubuk yukselir


## Otomatik yerlestir: hizli kurmanin yer secimi taslakta; gerekirse omurgayla.
## Kamera yeni modulu gorunen alanin ortasina kaydirir.
func _auto_place(mid: String) -> bool:
	var d := content.get_module(mid)
	if _dst().quick_block(mid) != Sim.PlaceError.OK:
		_toast_msg(_why_not(Vector2i(-9999, -9999), mid))
		return false
	var t0 := Time.get_ticks_usec()
	var spot := _dst().quick_spot(mid)
	telemetry.part("tasarim:yer", (Time.get_ticks_usec() - t0) / 1000.0)
	if spot.is_empty():
		_toast_msg("%s için yer yok" % d.short_name, "Kurallara uyan boş yer bulunamadı: elle yer aç.")
		return false
	var ops: Array = []
	for t in spot.get("truss", []):
		var c: Vector2i = t
		ops.append(_at({ "type": "place", "x": c.x, "y": c.y, "module": "truss" }))
	var at: Vector2i = spot["at"]
	ops.append(_at({ "type": "place", "x": at.x, "y": at.y, "module": mid }))
	if not _push_change(_ops + ops):
		_toast_msg("%s yerleştirilemedi" % d.short_name)
		return false
	_show_cell(at)
	return true


## Hucreyi menu ve cubuklarin orttugu yerin disinda kalan alanin ortasina
## getirir. Zaten ortalardaysa kamera oynamaz: art arda kurarken gidip gelmez.
func _show_cell(cell: Vector2i) -> void:
	var screen := _ui.get_rect().size
	var bottom: float = _design_bar.get_global_rect().position.y
	if _open_group != "":
		bottom = minf(bottom, (_group_menus[_open_group] as Control).position.y)
	var top := 0.0
	if _stats_panel.visible:
		top = _stats_panel.get_global_rect().end.y
	if bottom - top < 160.0:
		top = 0.0
	var free := Rect2(0.0, top, screen.x, bottom - top)
	var p := view.screen_of(cell) * screen.y / maxf(view.get_viewport().get_visible_rect().size.y, 1.0)
	if not view.gliding() and free.grow_individual(-free.size.x * 0.3, -free.size.y * 0.3,
			-free.size.x * 0.3, -free.size.y * 0.3).has_point(p):
		return
	view.glide_to(cell, (free.get_center() - screen * 0.5) / screen.y)


## Kilitli modulun nedeni (docs/13): eksik lisans ya da kilometre tasi.
func _lock_reason(d: ContentDb.ModuleDef) -> String:
	if d.requires_license != "" and not sim.has_license(d.requires_license):
		var lic := content.get_license(d.requires_license)
		return "%s: %s gerekli (%s ₢)" % [d.short_name, lic.display_name.to_lower(), _short(lic.credits)]
	if d.requires_anywhere != "" and not sim.has_built_anywhere(d.requires_anywhere):
		return "%s %s açılır" % [d.display_name, _milestone_text(d.requires_anywhere)]
	var miss := st().missing_research(d.id)
	if not miss.is_empty():
		return "%s %s: %s araştırması (Bilim)" % [SYM_SCI, d.short_name, content.get_science(miss[0]).name]
	return ""


## Modulu acmak icin yalniz lisans alinmasi mi gerekiyor (simdi satin alinabilir)?
func _license_only(d: ContentDb.ModuleDef) -> bool:
	return d.requires_license != "" and not sim.has_license(d.requires_license) \
		and (d.requires_anywhere == "" or sim.has_built_anywhere(d.requires_anywhere)) \
		and st().missing_research(d.id).is_empty()


## "bir Kazıcı kurulunca"; asteroit koku icin "ilk asteroit istasyonu kurulunca".
func _milestone_text(mid: String) -> String:
	if content.get_module(mid).outpost_root:
		return "ilk güç üssü kurulunca" if content.get_module(mid).allowed_at("power") else "ilk asteroit istasyonu kurulunca"
	return "bir %s kurulunca" % content.get_module(mid).display_name


## Kilitli modul secilince: lisansla aciliyorsa satin almayi sorar, yoksa
## kilometre tasini soyler.
func _offer_unlock(d: ContentDb.ModuleDef) -> void:
	var lid := d.requires_license
	if lid != "" and not sim.has_license(lid) and (d.requires_anywhere == ""
			or sim.has_built_anywhere(d.requires_anywhere)):
		_offer_license(lid)
		return
	var nid := st().research_unlock(d.id)
	if nid != "":
		_offer_research(nid, d)
		return
	_toast_msg(_lock_reason(d))


## Tek arastirmayla acilan modul secildi: arastirma sirasina eklensin mi?
func _offer_research(nid: String, d: ContentDb.ModuleDef) -> void:
	_offer_research_for(nid, d.display_name)


## Bir sey (modul, gemi, surum) tek arastirmayla aciliyor: siraya eklensin mi?
func _offer_research_for(nid: String, what: String) -> void:
	var n := content.get_science(nid)
	if sim.is_queued(nid):
		_show_research_wait(nid, what)
		return
	if sim.queue_blocker(nid) != "":
		_toast_msg("%s %s gerekli" % [SYM_SCI, n.name],
			"%s için %s araştırması gerekli, ama şimdi sıraya alınamaz: %s." % [what, n.name, _queue_blocker_text(nid)])
		return
	_ask("%s araştırılsın mı?" % n.name,
		"%s için %s araştırması gerekli (%s puan). Araştırma sırasının sonuna eklensin mi?" % [
			what, n.name, _short(sim.research_cost(nid))],
		"Sıraya ekle", _queue_unlock.bind(nid), n.description)


## Acacak arastirma zaten sirada: adi, ilerlemesi ve sirasi bir pencerede.
func _show_research_wait(nid: String, what: String) -> void:
	var n := content.get_science(nid)
	var cost := maxi(sim.research_cost(nid), 1)
	var pts := mini(sim.research_points(nid), cost)
	var pos := sim.world().research_queue.find(nid) + 1
	var t := "%s, [b]%s[/b] araştırması bitince açılır.\n\n" % [what, n.name]
	var prog := "lerleme %%%d (%s / %s puan)" % [pts * 100 / cost, _short(pts), _short(cost)]
	if n.levels > 1:
		t += "Seviye %d / %d · i%s" % [sim.research_level(nid) + 1, n.levels, prog]
	else:
		t += "İ" + prog
	var why := sim.research_blocker(nid)
	if pos > 0:
		t += " · şimdi araştırılıyor" if pos == 1 and why == "" else " · sırada %d." % pos
	if why != "" and why != "done":
		t += "\n\n[color=#%s]Şimdi ilerlemiyor: %s.[/color]" % [C_WARN.to_html(false), _blocker_text(nid)]
	_show_help("%s %s sürüyor" % [SYM_WAIT, n.name], t, "Bilim ▸", _open_science_tab.bind("A"))


func _queue_unlock(nid: String) -> void:
	if _do({ "type": "queue_research", "node": nid, "index": -1 }):
		_toast_msg("%s %s sıraya eklendi" % [SYM_SCI, content.get_science(nid).name])
	else:
		_toast_msg("Sıraya eklenemedi: %s" % _queue_blocker_text(nid))
	_sci_key = ""
	if design:
		_filter_palette()
	if _sd_slip != 0:
		_sd_refresh()


func _offer_license(lid: String) -> void:
	var lic := content.get_license(lid)
	var opens: Array[String] = []
	for mid in content.module_order:
		if content.get_module(mid).requires_license == lid:
			opens.append(content.get_module(mid).short_name)
	_ask("%s alınsın mı?" % lic.display_name,
		"%s ₢ · açar: %s" % [_exact(lic.credits), ", ".join(opens)],
		"Satın al", _buy_license.bind(lid), lic.description)


func _buy_license(lid: String) -> void:
	var lic := content.get_license(lid)
	if lic.credits > sim.spendable():
		_toast_msg("Kredi yetmiyor")
		return
	if not _do({ "type": "buy_license", "license": lid }):
		_toast_msg("Lisans alınamadı")
		return
	_map_key = ""
	if design:
		_rebuild_draft()
		_filter_palette()
		_set_tool(_tool)
	_check_unlocks()


## ✗ ile cikarken, degisiklik varsa sorulan onay. Tam ekran ortu: arkadaki
## sahneye ve dugmelere dokunus gecmez.
func _build_confirm() -> void:
	_confirm = ColorRect.new()
	(_confirm as ColorRect).color = Color(0, 0, 0, 0.55)
	_confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.visible = false
	_ui.add_child(_confirm)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm.add_child(center)
	var panel := _panel()
	panel.custom_minimum_size = Vector2(760, 0)
	_fit_panels.append([panel, 760, 32])
	center.add_child(panel)
	var box := _vbox(16)
	panel.add_child(_margin(box, 32, 28))
	_confirm_title = _label(FONT_TITLE)
	_confirm_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_confirm_title)
	_confirm_text = _label(FONT_BASE, C_DIM)
	_confirm_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_confirm_text)
	var row := _hbox(12)
	box.add_child(row)
	_confirm_help = _help_btn("", func() -> String: return _confirm_detail)
	(_confirm_help as Button).pressed.connect(func() -> void:
		_help_title.text = _confirm_title.text
		_help_title.visible = true)
	row.add_child(_confirm_help)
	row.add_child(_button("Vazgeç", _close_confirm))
	_confirm_ok = _button("", _on_confirm_ok)
	_confirm_ok.theme_type_variation = "DangerButton"
	row.add_child(_confirm_ok)


## Onay penceresini acar. Tamam'a basilinca action calisir. Metin tek kisa
## cumle; uzun aciklama detail ile "?" dugmesinin arkasinda.
func _ask(title: String, text: String, ok_text: String, action: Callable, detail := "") -> void:
	_confirm_title.text = title
	_confirm_text.text = text
	_confirm_detail = detail
	_confirm_help.visible = detail != ""
	_confirm_ok.text = ok_text
	_confirm_action = action
	_confirm.visible = true
	# Acik pencerelerin (insaat sirasi gibi) ustunde gorunsun.
	_confirm.get_parent().move_child(_confirm, -1)


func _on_confirm_ok() -> void:
	_confirm.visible = false
	if _confirm_action.is_valid():
		_confirm_action.call()


# ------------------------------------------------------- yardim ve sade yazi ---
# Ilke: ekranda sembol ve en kisa ozet; uzun aciklama "?" dugmesinin
# arkasinda, tablolar katlanir "Ayrıntı" bolumunde. Telefonda fare ipucu
# (tooltip) olmadigi icin uzun basma ayni ipucunu yardim kutusunda acar.

## Semboller (yalniz DejaVu Sans'ta olanlar; renkli emoji web'de yok).
const SYM_POWER := "⚡"
const SYM_HEAT := "♨"
const SYM_SUN := "☀"
const SYM_SHADE := "☾"
const SYM_OK := "✓"
const SYM_BAD := "✗"
const SYM_WARN := "⚠"
const SYM_BUILD := "⚒"
const SYM_FIX := "✚"
const SYM_ROBOT := "⚙"
const SYM_CREW := "☺"
const SYM_DOWN := "⬇"
const SYM_UP := "⬆"
const SYM_SHIP := "➶"
const SYM_DOCK := "⚓"
## Bilim: yazida imbik (yazi tipinde Erlenmeyer yok); dugme ve menude alt
## cubuktaki Erlenmeyer sisesi cizimi (_sci_icon).
const SYM_SCI := "⚗"


## Erlenmeyer sisesi simgesi (alt cubuktaki Bilim cizimi), px boyunda.
func _sci_icon(px: int, color := C_SCI) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Icons.tex("science", 96)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.modulate = color
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## Arastirmayla acilan secenegin rengi: arastirma siradaysa turuncu, degilse mavi.
func _sci_col(nid: String) -> Color:
	return C_SCI_QUEUED if nid != "" and sim.is_queued(nid) else C_SCI


## Arastirmayla acilan secenegin ikinci satiri: arastirmanin adi; siradaysa
## "◷ ad" (suruyor).
func _sci_line(nid: String) -> String:
	var nm := content.get_science(nid).name
	return "%s %s" % [SYM_WAIT, nm] if sim.is_queued(nid) else nm


## Sembol yazisi; bilim sembolu ise Erlenmeyer cizimi.
func _sym_node(symbol: String, font: int, color: Color) -> Control:
	if symbol == SYM_SCI:
		var t := _sci_icon(font + 6, color)
		t.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		return t
	var l := _label(font, color)
	l.text = symbol
	return l


## Dugmeye "arastirmayla acilir" gorunumu: Erlenmeyer simgesi ve bilim mavisi;
## acacak arastirma zaten siradaysa arastirma sirasinin turuncusu.
func _mark_research(b: Button, on: bool, nid := "") -> void:
	var col := _sci_col(nid)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		if on:
			b.add_theme_color_override(k, col)
		else:
			b.remove_theme_color_override(k)
	b.icon = Icons.tex("science", 96) if on else null
	if on:
		b.add_theme_constant_override("icon_max_width", FONT_SMALL + 6)
		for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_disabled_color"]:
			b.add_theme_color_override(k, col)
const SYM_WAIT := "◷"
## Yapi taslari: Yapı Elemanı ▦, Mekanizma ❂, Elektronik ⌁ ("▦28 ❂2 ⌁3").
const BLOCK_SYMBOLS := { "struct": "▦", "mech": "❂", "elec": "⌁" }

const LONG_PRESS_SEC := 0.55
var _help: Control
var _help_title: Label
var _help_text: RichTextLabel
var _help_go: Button
var _help_action: Callable
var _fold_open: Dictionary = {}       ## katlanir bolum anahtari -> acik mi (ayarlarda saklanir)
var _lp_pos := Vector2.ZERO           ## uzun basma: dokunusun yeri
var _lp_t := -1.0                     ## basili tutulan sure (-1: dokunus yok)
var _lp_popup := false                ## dokunus basladiginda bir pencere acik miydi
var _lp_button: BaseButton = null     ## uzun basilan dugme: birakinca tetiklenmesin
var _lp_button_was := false
var _toast_detail := ""
var _news_details: Array[String] = []
var _news_help: Control


func _build_help() -> void:
	_help = ColorRect.new()
	(_help as ColorRect).color = Color(0, 0, 0, 0.45)
	_help.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_help.mouse_filter = Control.MOUSE_FILTER_STOP
	_help.visible = false
	_help.z_index = 60
	_on_tap(_help, _close_help)
	_ui.add_child(_help)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.add_child(center)
	var panel := _panel()
	panel.custom_minimum_size = Vector2(720, 0)
	_fit_panels.append([panel, 720, 32])
	center.add_child(panel)
	var box := _vbox(14)
	panel.add_child(_margin(box, 30, 24))
	_help_title = _label(FONT_TITLE - 4, C_ACCENT)
	_help_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_help_title)
	# Zengin metin: aciklamalarda renk adi yerine renkli isaret (_swatch).
	_help_text = RichTextLabel.new()
	_help_text.bbcode_enabled = true
	_help_text.fit_content = true
	_help_text.scroll_active = false
	_help_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help_text.add_theme_font_size_override("normal_font_size", FONT_BASE - 2)
	_help_text.add_theme_color_override("default_color", C_TEXT)
	_help_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_help_text)
	var row := _hbox(12)
	box.add_child(row)
	_help_go = _button("", func() -> void:
		var go := _help_action
		_close_help()
		if go.is_valid():
			go.call())
	_help_go.theme_type_variation = "PrimaryButton"
	row.add_child(_help_go)
	row.add_child(_button("Tamam", _close_help))


## Uzun aciklamayi kutuda gosterir. go_text verilirse yaninda bir is dugmesi
## (ör. "Enerji ›": ilgili sekmeyi acar).
func _show_help(title: String, text: String, go_text := "", go := Callable()) -> void:
	_help_title.text = title
	_help_title.visible = title != ""
	_help_text.text = text
	_help_go.text = go_text
	_help_go.visible = go_text != "" and go.is_valid()
	_help_action = go
	_help.visible = true
	_help.get_parent().move_child(_help, -1)


## Aciklama metninde renkli isaret: renk adini yazmak yerine rengin kendisi.
func _swatch(c: Color, ch := "●") -> String:
	return "[color=#%s]%s[/color]" % [c.to_html(false), ch]


func _close_help() -> void:
	_help.visible = false
	_help_action = Callable()


## Kucuk yuvarlak "?" dugmesi: dokununca uzun aciklama. text bir Callable da
## olabilir (o anki degerlerle yazilan aciklama).
func _help_btn(title: String, text: Variant, go_text := "", go := Callable()) -> Button:
	var b := Button.new()
	b.text = "?"
	b.theme_type_variation = "HelpButton"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(TOUCH_HEIGHT - 26, TOUCH_HEIGHT - 26)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void:
		_show_help(title, String(text.call()) if text is Callable else String(text), go_text, go))
	return b


## Baslik ya da ozet satiri + sagda "?" dugmesi.
func _with_help(c: Control, title: String, text: Variant) -> HBoxContainer:
	var row := _hbox(10)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(c)
	row.add_child(_help_btn(title, text))
	return row


## Katlanir bolumun basligi: solda kucuk kutuda + / − dugmesi, yaninda yazi;
## ikisi de acip kapatir. Doner: [kutu dugme, yazi dugmesi].
func _fold_head(parent: Control, on_press: Callable) -> Array:
	var row := _hbox(12)
	parent.add_child(row)
	var t := _button("+", on_press, Vector2(FOLD_BOX, FOLD_BOX))
	t.focus_mode = Control.FOCUS_NONE
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.clip_text = false
	t.add_theme_font_size_override("font_size", FONT_BASE)
	row.add_child(t)
	var b := Button.new()
	b.theme_type_variation = "FoldButton"
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", FONT_SMALL)
	b.custom_minimum_size = Vector2(0, FOLD_BOX)
	b.pressed.connect(on_press)
	row.add_child(b)
	return [t, b]


const FOLD_BOX := 60
## Kutu dugmenin zemini: icerideki en agir uyari (0 yok, 1 sari, 2 kirmizi).
const FOLD_COLORS: Array[Color] = [Color(0.2, 0.27, 0.38), Color(1.0, 0.8, 0.25), Color(1.0, 0.42, 0.38)]


func _paint_fold(t: Button, open: bool, level := 0) -> void:
	var sign := "−" if open else "+"
	if t.text != sign:
		t.text = sign
	if int(t.get_meta("lv", -1)) == level:
		return
	t.set_meta("lv", level)
	var bg := FOLD_COLORS[level]
	for n in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb := _box(bg if n == "normal" else bg.lightened(0.15), bg.lightened(0.35), 12)
		sb.set_content_margin_all(0)
		t.add_theme_stylebox_override(n, sb)
	for n in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.add_theme_color_override(n, C_TEXT if level == 0 else Color(0.08, 0.05, 0.02))


## Katlanir ayrinti: baslik ve altinda gizli kutu. Kapali baslar; acik/kapali
## durumu anahtarla hatirlanir. Kutuyu dondurur.
func _fold(parent: Control, key: String, title := "Ayrıntı") -> VBoxContainer:
	var body := _vbox(6)
	body.visible = bool(_fold_open.get(key, false))
	var head: Array = []
	head.append_array(_fold_head(parent, func() -> void:
		body.visible = not body.visible
		_fold_open[key] = body.visible
		_paint_fold(head[0], body.visible)
		if persist:
			_save_settings()))
	_paint_fold(head[0], body.visible)
	(head[1] as Button).text = title
	parent.add_child(body)
	return body


## Gruplari ayiran ince golgeli cizgi: uclara dogru soner, altinda golge.
func _soft_line() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 26)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var w := c.size.x
		var y := floorf(c.size.y * 0.5)
		for e in [[y + 2.0, 3.0, Color(0, 0, 0, 0.55)], [y, 2.0, Color(0.72, 0.84, 1.0, 0.38)]]:
			var col: Color = e[2]
			var off := Color(col, 0.0)
			var x := [0.0, w * 0.12, w * 0.88, w]
			var cs := [off, col, col, off]
			for i in 3:
				c.draw_polygon(PackedVector2Array([Vector2(x[i], e[0]), Vector2(x[i + 1], e[0]),
					Vector2(x[i + 1], e[0] + e[1]), Vector2(x[i], e[0] + e[1])]),
					PackedColorArray([cs[i], cs[i + 1], cs[i + 1], cs[i]])))
	c.resized.connect(c.queue_redraw)
	return c


## Kutunun icinde tek bir nesnenin (asteroit, anomali) kendi kutusu.
func _item_card(parent: Control) -> VBoxContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := _box(Color(0.03, 0.05, 0.09, 0.75), Color(0.72, 0.84, 1.0, 0.28), 14)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	var inner := _vbox(6)
	p.add_child(inner)
	parent.add_child(p)
	return inner


func _wrap_label(text: String, size: int, color := C_TEXT) -> Label:
	var l := _label(size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.text = text
	return l


## Yapi tasi listesi sembollerle: "▦28 ⚙2 ▣3".
func _blocks_short(items: Dictionary) -> String:
	var parts: Array[String] = []
	for rid in content.block_order:
		if int(items.get(rid, 0)) > 0:
			parts.append("%s%s" % [BLOCK_SYMBOLS.get(rid, _res_abbr(rid)), _short(int(items[rid]))])
	for rid in items.keys():
		if not content.block_order.has(rid) and int(items[rid]) > 0:
			parts.append("%s %s" % [_res_abbr(rid), _fmt_short(int(items[rid]), rid)])
	return " ".join(parts)


## Sembol sozlugu (yardim kutularinda).
func _symbol_legend() -> String:
	return "%s güç · %s ısı · %s güneş · %s gölge · %s inşaat · %s bakım · %s robot · %s insan\n" % [
		SYM_POWER, SYM_HEAT, SYM_SUN, SYM_SHADE, SYM_BUILD, SYM_FIX, SYM_ROBOT, SYM_CREW] \
		+ "▦ yapı elemanı · ❂ mekanizma · ⌁ elektronik · ₢ kredi\n" \
		+ "%s tamam · %s dikkat · %s olmuyor" % [SYM_OK, SYM_WARN, SYM_BAD]


# --- uzun basma: telefonda ipucu ---

func _long_press_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and t.index == 0:
			_lp_pos = t.position
			_lp_t = 0.0
			_lp_popup = _popup_open() or _help.visible
		elif not t.pressed:
			_lp_t = -1.0
			if _lp_button != null:
				# Birakma olayi dugmeye ulastiktan sonra eski haline don.
				_restore_lp_button.call_deferred()
	elif event is InputEventScreenDrag and _lp_t >= 0.0:
		if (event as InputEventScreenDrag).position.distance_to(_lp_pos) > 24.0:
			_lp_t = -1.0


func _restore_lp_button() -> void:
	if _lp_button != null and is_instance_valid(_lp_button):
		_lp_button.disabled = _lp_button_was
	_lp_button = null


func _long_press_tick(delta: float) -> void:
	if _lp_t < 0.0:
		return
	_lp_t += delta
	if _lp_t < LONG_PRESS_SEC:
		return
	_lp_t = -1.0
	# Basinca pencere acan ogeler (kredi satiri...) zaten aciklamasini gosterdi.
	if (_popup_open() or _help.visible) != _lp_popup:
		return
	_long_press(_lp_pos)


## Noktadaki ogenin (ya da ustlerinden birinin) ipucunu yardim kutusunda acar.
func _long_press(p: Vector2) -> bool:
	var c := _control_at(_ui, p)
	var tip := ""
	var n: Node = c
	# Yalniz isaretli ogeler (uzun_bas): HUD satirlari, aciklamali secimler.
	# Dugmelerin ve insaat satirlarinin ipucu gorunen yaziyi tekrarliyordu.
	while n != null and n != _ui:
		if n is Control and (n as Control).tooltip_text != "":
			if n.has_meta("uzun_bas"):
				tip = (n as Control).tooltip_text
			break
		n = n.get_parent()
	if tip == "":
		return false
	if c is BaseButton:
		_lp_button = c
		_lp_button_was = (c as BaseButton).disabled
		(c as BaseButton).disabled = true
	_show_help("", tip)
	return true


## Noktada en ustte cizilen, fareyi tutan gorunur oge (kirpilan alanlar haric).
func _control_at(n: Node, p: Vector2) -> Control:
	for i in range(n.get_child_count() - 1, -1, -1):
		var c := n.get_child(i) as Control
		if c == null or not c.visible:
			continue
		var inside := c.get_global_rect().has_point(p)
		if c.clip_contents and not inside:
			continue
		var deep := _control_at(c, p)
		if deep != null:
			return deep
		if inside and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			return c
	return null


## Prototipin gorunumu: yari saydam koyu paneller, yuvarlak koseler, turuncu
## birincil dugme (docs/05; prototypes/web/yorunge-ussu-3d.html).
func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = _ui_font()
	t.default_font_size = FONT_BASE
	t.set_stylebox("panel", "PanelContainer", _box(C_PANEL, Color(1, 1, 1, 0.1), 24))

	var text := Color(0.91, 0.93, 0.96)
	_button_styles(t, "Button", Color(0.06, 0.09, 0.15, 0.86), Color(1, 1, 1, 0.14), text)
	# Secili hiz / palet araci: turuncu cerceve ve hafif turuncu zemin.
	t.set_stylebox("pressed", "Button", _box(Color(1.0, 0.48, 0.1, 0.18), C_ACCENT, 16))
	t.set_stylebox("hover_pressed", "Button", _box(Color(1.0, 0.48, 0.1, 0.24), C_ACCENT, 16))
	t.set_color("font_pressed_color", "Button", text)
	t.set_color("font_hover_pressed_color", "Button", text)

	t.set_type_variation("PrimaryButton", "Button")
	_button_styles(t, "PrimaryButton", C_ACCENT, C_ACCENT, Color(0.09, 0.035, 0.0))
	t.set_type_variation("DangerButton", "Button")
	_button_styles(t, "DangerButton", Color(0.42, 0.08, 0.06, 0.9), Color(1.0, 0.42, 0.36, 0.7), Color(1.0, 0.8, 0.76))
	t.set_type_variation("RemoveTool", "Button")
	_button_styles(t, "RemoveTool", Color(0.06, 0.09, 0.15, 0.86), Color(1, 1, 1, 0.14), Color(1.0, 0.62, 0.56))
	t.set_stylebox("pressed", "RemoveTool", _box(Color(1.0, 0.35, 0.27, 0.2), Color(1.0, 0.42, 0.36), 16))
	t.set_stylebox("hover_pressed", "RemoveTool", _box(Color(1.0, 0.35, 0.27, 0.26), Color(1.0, 0.42, 0.36), 16))

	var bar_bg := _box(Color(1, 1, 1, 0.1), Color(0, 0, 0, 0), 4)
	bar_bg.set_content_margin_all(0)
	var bar_fill := _box(Color(0.45, 0.7, 1.0, 0.9), Color(0, 0, 0, 0), 4)
	bar_fill.set_content_margin_all(0)
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)

	# "?" dugmesi: yuvarlak, ince turuncu cerceve.
	t.set_type_variation("HelpButton", "Button")
	_button_styles(t, "HelpButton", Color(0.06, 0.09, 0.15, 0.86), Color(C_ACCENT, 0.7), Color(1.0, 0.72, 0.45))
	for st_name in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var hb := t.get_stylebox(st_name, "HelpButton") as StyleBoxFlat
		hb.set_corner_radius_all(40)
		hb.content_margin_left = 4
		hb.content_margin_right = 4
		hb.content_margin_top = 0
		hb.content_margin_bottom = 0
	t.set_font_size("font_size", "HelpButton", FONT_SMALL)
	# Katlanir bolum basligi: zeminsiz, soluk yazi.
	t.set_type_variation("FoldButton", "Button")
	for st_name in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var fb := StyleBoxEmpty.new()
		fb.content_margin_left = 2
		t.set_stylebox(st_name, "FoldButton", fb)
	t.set_color("font_color", "FoldButton", Color(1.0, 0.72, 0.45))
	t.set_color("font_hover_color", "FoldButton", C_ACCENT)
	t.set_color("font_pressed_color", "FoldButton", C_ACCENT)
	t.set_color("font_hover_pressed_color", "FoldButton", C_ACCENT)
	# Uyari rozetleri: kirmizi (olan sorun) ve turuncu (olacak sorun).
	t.set_type_variation("ChipBad", "Button")
	_button_styles(t, "ChipBad", Color(0.55, 0.1, 0.08, 0.75), Color(1.0, 0.42, 0.36, 0.8), Color(1.0, 0.86, 0.82))
	t.set_type_variation("ChipWarn", "Button")
	_button_styles(t, "ChipWarn", Color(0.45, 0.25, 0.04, 0.7), Color(1.0, 0.65, 0.3, 0.7), Color(1.0, 0.9, 0.78))
	for chip in ["ChipBad", "ChipWarn"]:
		for st_name in ["normal", "hover", "pressed", "hover_pressed"]:
			var cb := t.get_stylebox(st_name, chip) as StyleBoxFlat
			cb.set_corner_radius_all(12)
			cb.content_margin_left = 10
			cb.content_margin_right = 10
			cb.content_margin_top = 2
			cb.content_margin_bottom = 2
		t.set_font_size("font_size", chip, FONT_SMALL)

	var tip := _box(Color(0.03, 0.05, 0.09, 0.96), Color(1, 1, 1, 0.14), 12)
	t.set_stylebox("panel", "TooltipPanel", tip)
	return t


func _box(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2 if border.a > 0.0 else 0)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


func _button_styles(t: Theme, type: String, bg: Color, border: Color, font: Color) -> void:
	t.set_stylebox("normal", type, _box(bg, border, 16))
	t.set_stylebox("hover", type, _box(bg.lightened(0.12), border.lightened(0.2), 16))
	t.set_stylebox("pressed", type, _box(bg.darkened(0.15), border, 16))
	t.set_stylebox("hover_pressed", type, _box(bg.darkened(0.1), border, 16))
	var off := bg
	off.a *= 0.45
	t.set_stylebox("disabled", type, _box(off, Color(border, border.a * 0.4), 16))
	t.set_stylebox("focus", type, StyleBoxEmpty.new())
	t.set_color("font_color", type, font)
	t.set_color("font_hover_color", type, font)
	t.set_color("font_pressed_color", type, font)
	t.set_color("font_focus_color", type, font)
	t.set_color("font_hover_pressed_color", type, font)
	t.set_color("font_disabled_color", type, Color(font, 0.4))


## Godot'nun yerlesik fontu ₢ ↶ ↷ ↺ ✓ ✗ icermez. Masaustunde isletim sistemi
## eksikleri tamamlar; web'de sistem fontu yoktur ve kutu gorunur. Gorunum ayni
## kalsin diye yerlesik font temel, DejaVu Sans yalnizca yedek (fallback).
func _ui_font() -> Font:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.fallbacks = [preload("res://game/fonts/DejaVuSans.ttf")]
	return f


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


## Pencere bolumu: cam gorunumlu kutu. Icine eklenecek dikey kutuyu dondurur;
## kutunun kendisi _card_of ile alinir (bolum bosken gizlemek icin).
func _card(parent: Control, sep := 8) -> VBoxContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _glass == null:
		_glass = GlassBox.new()
	p.add_theme_stylebox_override("panel", _glass)
	var inner := _vbox(sep)
	p.add_child(inner)
	parent.add_child(p)
	return inner


func _card_of(inner: Control) -> Control:
	return inner.get_parent() as Control


func _margin(child: Control, h: int, v: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", h)
	m.add_theme_constant_override("margin_right", h)
	m.add_theme_constant_override("margin_top", v)
	m.add_theme_constant_override("margin_bottom", v)
	m.add_child(child)
	return m


func _vbox(sep: int) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b


func _hbox(sep: int) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b


func _label(size: int, color := Color(0.91, 0.93, 0.96)) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Sarilan dugme satiri (denetci, harita cubugu): dugme sayisi degisken.
func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 10)
	f.add_theme_constant_override("v_separation", 10)
	return f


## Sarilan satirdaki dugme: metni kirpilmaz, satira yayilir.
func _flow_button(text: String, cb: Callable) -> Button:
	var b := _button(text, cb)
	b.clip_text = false
	return b


func _button(text: String, cb: Callable, min_size := Vector2(0, TOUCH_HEIGHT)) -> Button:
	var b := Button.new()
	b.text = text
	b.clip_text = true
	b.custom_minimum_size = min_size
	if min_size.x == 0:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	return b


# ------------------------------------------------------------------ dongu ---

func _process(delta: float) -> void:
	if not _traces.is_empty():
		_trace_tick()
	if _boot != BOOT_NONE:
		_boot_tick()
	if _mw_on:
		_map_warm_tick()
	_pace_frames(delta)
	# Ana menude yer istasyonu ekrani kaplar: 3B sahne cizilmez (acilistaki on
	# cizim haric: _boot_tick). Bilim ekrani da tam ekran opaktir; buyuk
	# pencereler telefonda oyle.
	var no3d := (_main_menu != null and _main_menu.visible and _boot != BOOT_DRAW and not _mw_on) or (_sci != null and _sci.visible) \
		or _scene_covered()
	if get_viewport().disable_3d != no3d:
		get_viewport().disable_3d = no3d
	_watch_frame_rate(delta)
	_long_press_tick(delta)
	_sync_warn(delta)
	_map_keep_visible()
	_watch_launches()
	if _menu_settle > 0:
		_menu_settle -= 1
		if _open_group != "":
			_place_menu(_group_menus[_open_group], _group_buttons[_open_group])
			if _mark_frame != null and _mark_frame.is_visible_in_tree():
				(_group_menus[_open_group].get_meta("scroll") as ScrollContainer).ensure_control_visible(_mark_frame)
	if not _scroll_back.is_empty():
		_restore_scrolls()
	if _rearrange_job != null:
		_rearrange_tick()
	_rebuild_tick()
	# Simulasyon delta ALMAZ. Gercek zaman yalnizca burada, kac tick'in
	# isletilecegine karar vermek icin kullanilir (docs/02, §3.3).
	var t0 := Time.get_ticks_usec()
	var steps := 0
	var rate: float = TICK_RATES[_speed]
	if rate > 0:
		_flow_clock += delta
		var now := Time.get_ticks_usec()
		if _last_tick_usec == 0:
			_last_tick_usec = now
		var want := int((now - _last_tick_usec) * rate / 1000000.0)
		if _skip_until > 0:
			want = _skip_until - sim.tick
		_sim_behind = false
		if want > 0:
			steps = _run_sim(want)
			_sim_behind = steps < want
			if steps < want or _skip_until > 0:
				_last_tick_usec = now    # kalan borc birikmez: saat yavaslar
			else:
				_last_tick_usec += roundi(steps * 1000000.0 / rate)
			if _skip_until > 0 and sim.tick >= _skip_until:
				_end_skip("%d günde önemli bir olay olmadı" % (SKIP_MAX / Fixed.TICKS_PER_DAY))
	var t1 := Time.get_ticks_usec()
	if telemetry.enabled and steps > 0:
		_note_sim(steps, delta)
	# Us sahnesi ekranda degilken (harita, ekrani kaplayan pencere, Bilim, ana
	# menu) esitlenmez: yalniz goruntudur, gorunecegi karede yetisir.
	if not view.visible or get_viewport().disable_3d:
		if not _view_asleep:
			_view_asleep = true
			_view_sleep_tick = sim.tick
	elif _view_asleep:
		_wake_view()
	else:
		_sync_view()
	var t2 := Time.get_ticks_usec()
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = REFRESH_DT_MOBILE if _mobile_web else REFRESH_DT
		_refresh()
	var t3 := Time.get_ticks_usec()
	_autosave_left -= delta
	if _autosave_left <= 0.0:
		_autosave()
	if telemetry.enabled:
		telemetry.frame((t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0,
			(Time.get_ticks_usec() - t3) / 1000.0, steps)
	if _news_left > 0.0:
		# Sarilan yazinin boyu ancak genislik oturunca belli olur: kutu
		# kendi kendine kuculmez, her karede yaziya uydurulur.
		var nm := _news.get_combined_minimum_size()
		if not is_equal_approx(_news.size.y, nm.y):
			_news.size = Vector2(_news.size.x, nm.y)
		_news_left -= delta
		_news.modulate.a = clampf(_news_left / 0.6, 0.0, 1.0)
		if _news_left <= 0.0:
			_news.visible = false
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			_toast.visible = false
			if _sci_msg != null:
				_sci_msg.visible = false


## Sim'i en cok `want` dakika ilerletir; kare butcesi dolunca ya da onemli bir
## olayda erken durur. Ilerleyen dakikayi dondurur.
func _run_sim(want: int) -> int:
	var t0 := Time.get_ticks_usec()
	var rate: float = TICK_RATES[_speed]
	var budget := SIM_BUDGET_USEC
	if rate >= SIM_TOP_RATE:
		budget = SIM_BUDGET_TOP_USEC
	elif _skip_until > 0 or rate >= SIM_FAST_RATE:
		budget = SIM_BUDGET_FAST_USEC
	var done := 0
	while done < want and not sim.deorbited:
		var t1 := Time.get_ticks_usec()
		# Son olcumlere gore kalan sureye sigacak kadar olay; "siradaki olay"
		# tam yerinde dursun diye tek tek.
		var turns := 1 if _skip_until > 0 else \
			clampi(int((budget - (t1 - t0)) / _event_usec), 1, SIM_BATCH_MAX)
		var n0 := sim.events_done()
		done += sim.advance(want - done, turns)
		var now := Time.get_ticks_usec()
		_event_usec = lerpf(_event_usec, maxf(float(now - t1) / maxi(sim.events_done() - n0, 1), 20.0), 0.3)
		if _watch_events() or now - t0 + _event_usec > budget:
			break
	return done


## Olay izleme: hizli oyunda uyari cikinca yavaslar, "siradaki olay" kosusunda
## biten is de durdurur. Oyunu durduran bir sey olduysa true.
func _watch_events() -> bool:
	var hit := ""
	var on := _alarm_now()
	for key in on.keys():
		if not _alarms.has(key):
			hit = on[key]
		_alarms[key] = sim.tick
	for key in _alarms.keys():
		if sim.tick - int(_alarms[key]) > ALARM_REST:
			_alarms.erase(key)
	var news := _news_since() if _skip_until > 0 else ""
	if _skip_until > 0:
		if hit == "" and news == "":
			return false
		_end_skip(hit if hit != "" else news)
		return true
	if hit == "" or _speed <= CALM_SPEED:
		return false
	_on_speed_selected(CALM_SPEED)
	_toast_msg("%s\nOyun yavaşladı: %s" % [hit, SPEED_NAMES[CALM_SPEED]])
	return true


## Su an suren onemli sorunlar: anahtar -> yazi.
func _alarm_now() -> Dictionary:
	var out := {}
	if sim.credits < 0:
		out["borc"] = "Kasa eksiye düştü"
	if sim.spendable() <= 0:
		out["para"] = "Para bitti: kredi hattı doldu"
	if sim.altitude < content.scenario.critical_altitude:
		out["irtifa"] = "İrtifa kritik"
	elif sim.altitude < sim.target_altitude and sim.thrust_used < sim.drag_per_tick:
		out["dusus"] = "Yörünge düşüyor"
	for stn in sim.all_stations():
		var here: Sim = stn
		if here.crew > 0 and not here.crew_supplied:
			out["ekip%d" % here.station_id] = "%s: ekibin oksijeni ya da suyu bitti" % _station_name(here.station_id)
	return out


## Son bakistan beri biten is, varan gemi, biten arastirma; yoksa "".
func _news_since() -> String:
	var last := ""
	var built := {}
	for stn in sim.all_stations():
		for m in (stn as Sim).modules:
			if m.is_built():
				var key: int = stn.station_id * 100000 + m.id
				built[key] = true
				if not _news_mark.get("built", {}).has(key):
					last = content.get_module(m.def_id).display_name
	var mark := { "built": built, "sci": sim.research.hash(), "goals": sim.world().goals_met.size(),
		"found": sim.nea_found.size(), "anom": sim.anomalies_solved.size(), "outposts": sim.outposts.size(), "ships": {} }
	for sh in sim.ships:
		mark["ships"][sh.id] = [sh.state == Sim.ShipState.TRANSIT, sh.state >= Sim.ShipState.READY, sh.at]
	var old := _news_mark
	_news_mark = mark
	if old.is_empty():
		return ""
	if int(mark["goals"]) > int(old.get("goals", 0)):
		return "Hedefe ulaşıldı"
	if mark["outposts"] > old["outposts"]:
		return "Yeni üs kuruldu"
	if last != "":
		return "Kuruldu: " + last
	if mark["sci"] != old["sci"]:
		return "Araştırma bitti"
	if mark["found"] > old["found"]:
		return "Yeni asteroit bulundu"
	if mark["anom"] > old["anom"]:
		return "Anomali çözüldü"
	for sh in sim.ships:
		var was: Array = old["ships"].get(sh.id, [])
		var cur: Array = mark["ships"][sh.id]
		if was.size() == 3 and was[0] and not cur[0]:
			return "%s #%d vardı: %s" % [sim.ship_def(sh).short_name, sh.id,
				_station_name(sh.at) if sh.at >= 0 else sh.target]
		if was.size() == 3 and not was[1] and cur[1]:
			return "%s #%d hazır" % [sim.ship_def(sh).short_name, sh.id]
	return ""


## Siradaki onemli olaya kadar en yuksek hizla ilerler.
func _skip_to_event() -> void:
	_close_speed_menu()
	if design or sim.deorbited:
		return
	_news_since()
	for key in _alarm_now().keys():
		_alarms[key] = sim.tick
	_skip_until = sim.tick + SKIP_MAX
	if _speed == 0 or _speed > CALM_SPEED:
		_on_speed_selected(CALM_SPEED)
	_skip_until = sim.tick + SKIP_MAX
	_toast_msg("Sıradaki olaya gidiliyor…")


func _end_skip(text: String) -> void:
	_skip_until = 0
	_last_tick_usec = 0
	_toast_msg(text)


## Telemetri: o anki ekranin adi (kare basina; ucuz kalmali).
func _telemetry_screen() -> String:
	if _main_menu != null and _main_menu.visible:
		return "menu"
	if design:
		return "design"
	if map_open:
		return "map"
	if _ship_open != 0:
		return "ship"
	if _sci != null and _sci.visible:
		return "science"
	if _logi != null and _logi.visible:
		return "logistics"
	if _builds != null and _builds.visible:
		return "builds:" + ("maint" if _builds_tab == 1 else "queue")
	if _info != null and _info.visible:
		return "info:" + _info_tab
	return "base" if _focus == 0 else "asteroid"


## Telemetri: olcumun hangi yukte alindigi (pencere basina bir kez).
## Hizli oyunda bir sure oynaninca (ve sonra seyrek) kaydin kopyasi gider:
## yavaslik telefondaki us'le bilgisayarda birebir aranabilsin.
const SNAP_FIRST := 20.0
const SNAP_EVERY := 600.0
var _snap_left := SNAP_FIRST


func _note_sim(steps: int, delta: float) -> void:
	var why := sim.take_tally()
	for k: String in why:
		telemetry.count("k:" + k, int(why[k]))
	if TICK_RATES[_speed] < SIM_FAST_RATE:
		return
	_snap_left -= delta
	if _snap_left <= 0.0:
		_snap_left = SNAP_EVERY
		telemetry.snapshot(SaveGame.capture(sim, replay))


func _telemetry_context() -> Dictionary:
	var wait := { "ship": 0, "pod": 0, "way": 0 }
	for o in sim.orders:
		if o.state != Sim.OrderState.WAITING_BERTH:
			wait["way"] += 1
		elif content.is_freighter(o.supplier_id):
			wait["ship"] += 1
		else:
			wait["pod"] += 1
	var mods := 0
	for stn in [sim] + sim.outposts:
		mods += (stn as Sim).modules.size()
	return { "speed": TICK_RATES[_speed], "tick": sim.tick, "modules": mods, "here": st().modules.size(),
		"ships": sim.ships.size(), "queue": wait, "berths": sim._mods_of("berth").size(), "locked": sim.port_locked,
		"outposts": sim.outposts.size(), "dist": snappedf(view.dist, 0.1),
		"low_gfx": low_gfx, "mobile": _mobile_web }


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if _confirm.visible:
		if k.keycode == KEY_ESCAPE:
			_close_confirm()
		return
	if _main_menu.visible:
		return
	if k.keycode == KEY_SPACE and not design:
		_toggle_pause()
	elif design and k.ctrl_pressed and k.keycode == KEY_Z:
		if k.shift_pressed:
			_design_redo()
		else:
			_design_undo()
	elif design and k.ctrl_pressed and k.keycode == KEY_Y:
		_design_redo()
	elif map_open and k.keycode == KEY_ESCAPE:
		_close_map()
	elif _ship_open != 0 and k.keycode == KEY_ESCAPE:
		if _ship_part >= 0:
			_ship_select_part(-1)
		else:
			_close_ship()
	elif _builds.visible and k.keycode == KEY_ESCAPE:
		_close_builds()
	elif _sci_open and k.keycode == KEY_ESCAPE:
		_close_science()
	elif design and k.keycode == KEY_ESCAPE:
		if _open_group != "":
			_close_group_menu()
		else:
			_cancel_design()


## Ekrandaki istasyon. Kaybolursa (yeni kosu, kayit) Safak'a duser.
func st() -> Sim:
	var s := sim.get_station(_focus)
	return s if s != null else sim


## Taslak dunyasinda ekrandaki istasyon.
func _dst() -> Sim:
	var s := _draft.get_station(_focus)
	return s if s != null else _draft


## Istasyona ozgu eyleme ekrandaki istasyonu yazar (Safak'ta anahtar yok:
## eski replay'lerle ayni bicim).
func _at(action: Dictionary) -> Dictionary:
	if _focus != 0:
		action["station"] = _focus
	return action


## Guc ussunde Dunya'nin uzakligi (km); oteki uslerde 0.
func _site_km(here: Sim) -> float:
	var t := content.get_target(here.site)
	return float(t.view_km) if t != null and t.power else 0.0


## Ussun turu, kucuk harfle: "asteroit istasyonu" / "güç üssü".
func _base_words(here: Sim) -> String:
	return "güç üssü" if here.is_power() else "asteroit istasyonu"


func _station_name(id: int) -> String:
	if id == 0:
		return content.scenario.station_name
	var o := sim.get_station(id)
	if o == null:
		return "?"
	var t := content.get_target(o.site)
	return o.site if t == null else t.name


## Istasyon degistirir: izgara, 3D zemin, ust panel. Tasarimda degismez.
func _set_focus(id: int) -> void:
	if design or sim.get_station(id) == null:
		return
	_focus = id
	_close_inspector()
	_close_ship_pick()
	_reset_ship_watch()
	view.set_site(st().site_kind(), _site_km(st()))
	view.focus_on(Vector2i.ZERO)
	_refresh_title()
	_layout_key = ""
	_sync_view(true)


## Tek giris noktasi: her oyuncu eylemi hem simulasyona hem replay'e gider.
## Kayit ile oynanan kosunun ayrisamamasi bu tekillige bagli.
func _do(action: Dictionary) -> bool:
	var at_tick := sim.tick
	if not sim.apply_action(action):
		return false
	_real_rev += 1
	replay.record(at_tick, action)
	return true


# ---------------------------------------------------------------- gorunum ---

## Basincli govde tarafinin ekranda cizilen kismi: ussun kutusu + HULL_SHOW_PAD
## hucre, batida kokten en az HULL_SHOW_MIN hucre. Bolge yoksa (asteroit) {}.
const HULL_SHOW_PAD := 6
const HULL_SHOW_MIN := 14

static func _hull_side_shown(stn: Sim) -> Dictionary:
	var hr := stn.hull_reserve()
	if hr.is_empty():
		return {}
	var east := int(hr["x1"])
	var x0 := east - HULL_SHOW_MIN + HULL_SHOW_PAD
	var y0 := 1 << 30
	var y1 := -(1 << 30)
	for m in stn.modules:
		x0 = mini(x0, m.x)
		y0 = mini(y0, m.y)
		y1 = maxi(y1, m.y)
	return { "x0": x0 - HULL_SHOW_PAD, "x1": east, "y0": y0 - HULL_SHOW_PAD, "y1": y1 + HULL_SHOW_PAD, "hull": true }


## 3D yerlesimi yalnizca bir sey degistiyse yeniden kurar (modul eklendi,
## sokuldu, insaat bitti...). Her kare kurmak gereksiz is olurdu.
func _sync_view(force := false) -> void:
	var key := _view_key()
	var fresh := key != _layout_key or force
	if fresh:
		_layout_key = key
		var zs: Array = (_dst() if design else st()).build_zones()
		if design:
			zs.append_array(_dst().port_areas())    # liman alanlari yalniz tasarimda (docs/11 G9)
			# Basincli govdenin tarafi (docs/08 §10): otomatik yerlestirme buraya
			# basincsiz modul koymaz. Bolgenin ucu acik; ussun cevresi kadari cizilir.
			var hr := _hull_side_shown(_dst())
			if not hr.is_empty():
				zs.append(hr)
		view.set_zones(zs)
		var t0 := Time.get_ticks_usec()
		if design or not view.restore_layout(_focus, key):
			view.show_layout(_layout_entries(), _focus, "" if design else key)
		var t1 := Time.get_ticks_usec()
		view.set_valid_cells(_valid_cells() if design else [])
		if design:
			telemetry.part("tasarim:sahne", (t1 - t0) / 1000.0)
			telemetry.part("tasarim:hucre", (Time.get_ticks_usec() - t1) / 1000.0)
	# Akista (16x+) time-lapse: isik yorunge ortalamasinda (asteroitte golge yok).
	view.set_timelapse(_flow_mode() and not view.in_space(), 1.0 if st().site_kind() != "leo"
		else float(Fixed.ORBIT_SUNLIT_TICKS) / Fixed.ORBIT_TICKS)
	view.set_sunlit(st().sunlit)
	view.set_ground_track(sim.tick + _tick_fraction())
	var mk := "%d|%s" % [sim.tick, _start_date()]
	if mk != _moon_key:
		_moon_key = mk
		var jd := Ephem.jd_of(_start_date()) + sim.tick / 1440.0
		view.set_sky(Ephem.sun_dir(jd), Ephem.moon_km(jd))
	view.set_ship_clock(sim.tick + _tick_fraction(), content.scenario.capsule_dock_ticks)
	view.set_shake(_shake_strength())
	# Iscilik yalniz gorsel: saniyede birkac kez bakmak yeter.
	var ms := Time.get_ticks_msec()
	if fresh or ms - _work_sync_ms >= WORK_SYNC_MS:
		_work_sync_ms = ms
		_sync_work()
	_sync_ships()
	_sync_slip_ships()
	_ship_sync()


const WORK_SYNC_MS := 250
var _work_sync_ms := 0

## Sahne ekranda degilken esitlenmiyor (_process). Uyurken bu kadar oyun
## dakikasindan cok gectiyse gemi animasyonlari bastan alinir: eski yanasma ve
## ayrilmalar oynamaz, sahne bugunku haliyle gorunur (kayit yuklemedeki gibi).
var _view_asleep := false
var _view_sleep_tick := 0
var _sim_behind := false              ## son karede hesap kare butcesine takildi
const VIEW_WAKE_RESET_TICKS := 120


## Sahne yeniden gorunuyor (ya da ona bakacak bir ekran aciliyor): yetistir.
func _wake_view() -> void:
	if not _view_asleep:
		return
	_view_asleep = false
	if absi(sim.tick - _view_sleep_tick) > VIEW_WAKE_RESET_TICKS:
		_reset_ship_watch()
	_sync_view()


## Yerlesimin ozeti. Izlemede moduller yerinden oynamaz: liste ve kurulu
## sayisi yeter, her karede butun modullerin yazisi kurulmaz.
func _view_key() -> String:
	if not design:
		var built := 0
		var mods := st().modules
		for m in mods:
			if m.state >= Sim.ModuleState.IDLE:
				built += 1
		return "%d/%d/%d/%d/%d" % [_focus, sim.get_instance_id(), mods.hash(), mods.size(), built]
	# Tasarimda yerlesim yalniz taslak yeniden kurulunca degisir (_draft_rev:
	# giris, ekleme, sokme, geri al, yinele); gercek istasyon o sirada durur,
	# yine de modul ve kurulu sayisi anahtardadir. Eskiden her karede butun
	# modullerin yazisi kurulurdu: 250 modulde telefonda kare basina ~45 ms
	# (2026-12-28 olcumu).
	var real := st().modules
	var done := 0
	for m in real:
		if m.is_built():
			done += 1
	return "%d/#d#%d#%s#%d#%d#%d#%d#%d" % [_focus, sim.get_instance_id(), _tool, _draft_rev, _ops.size(),
		_undo.size(), real.size(), done]


## Insaat saydamligi ve iscilerin animasyonu (yalniz gorsel).
func _sync_work() -> void:
	var here := st()
	var prog := {}
	for m in here.modules:
		if not m.is_built():
			var bw := content.get_module(m.def_id).build_work
			prog[m.id] = 0.0 if bw <= 0 else float(m.build_progress) / bw
	view.set_build_progress(prog)
	var jobs := {} if design else here.work_now()
	var n := [here.work_robots, here.work_crew]
	if (jobs.get("robot", jobs.get("crew", ["build"])) as Array)[0] == "maint":
		var held: Array = here.staff_split()["maint"]
		n = [ceili(int(held[1]) / 1000.0), ceili(int(held[0]) / 1000.0)]
	view.set_work(_work_job(here, jobs.get("robot", [])), n[0], _work_job(here, jobs.get("crew", [])), n[1], here.robot_count())


func _work_job(here: Sim, ref: Array) -> Dictionary:
	if ref.is_empty():
		return {}
	var m := here.get_module(int(ref[1]))
	if m == null:
		return {}
	var c := BaseView.cell_to_world(Vector2i(m.x, m.y))
	var r := 5.2
	if m.foot_dir != "":
		var f: Dictionary = here.foot_rect(m.x, m.y, m.foot_dir, content.get_module(m.def_id).footprint)
		c = (BaseView.cell_to_world(Vector2i(int(f["x0"]), int(f["y0"]))) + BaseView.cell_to_world(Vector2i(int(f["x1"]), int(f["y1"])))) * 0.5
		r = float(int(f["x1"]) - int(f["x0"]) + 1) * 0.5 * BaseView.CELL
	return { "kind": String(ref[0]), "center": c, "r": r, "module": m.id }


## Siparis gemileri (yalnizca gorsel). Sim kargoyu cogu zaman ayni tick'te
## yanastirip bosaltir ve siler; bu yuzden "yolda iken gorulup sonra kaybolan"
## siparis de inmis sayilir. Dokta bekleyen (kilitli) kargonun gemisi kalkmaz.
## Ekrandaki istasyonun siparisleri izlenir; odak degisince izleme sifirlanir.
func _sync_ships() -> void:
	var now := {}
	var busy := {}
	var busy_orders := {}
	for o in st().orders:
		if content.is_freighter(o.supplier_id):
			continue    # yuk gemisi limana yanasir: _freight_motion
		var w: Dictionary = _ship_watch.get(o.id, {})
		if w.is_empty():
			w = { "kind": _ship_kind(o), "shown": false, "earth": o.supplier_id == "earth",
				"info": { "order": o.id, "supplier": o.supplier_id, "items": o.items.duplicate(), "station": _focus } }
		if o.state == Sim.OrderState.BERTHED or o.state == Sim.OrderState.DOCKING:
			busy[o.berth_module] = int(busy.get(o.berth_module, 0)) + 1
			busy_orders[o.id] = true
			if not w["shown"]:
				# Yanasma oyun saatine bagli: kayittan acilista da gemi yolun
				# kaldigi yerinden (ya da kenetli) baslar.
				w["shown"] = true
				view.ship_arrive(o.berth_module, w["kind"], w["earth"], float(o.dock_tick), w["info"])
		now[o.id] = w
	if _ship_watch_ready:
		for id in _ship_watch.keys():
			var gone: Dictionary = _ship_watch[id]
			if not now.has(id) and not gone["shown"]:
				view.ship_arrive(0, gone["kind"], gone["earth"], -1.0, gone["info"])
	_ship_watch = now
	_ship_watch_ready = true
	view.set_busy_berths(busy, busy_orders)
	# Gemiler oyun hizina gore hizlanir ama asiri degil; duraklatinca durur.
	var rate: float = TICK_RATES[_speed]
	# 1x ve 12x'te animasyonlar normal hizda; daha hizlida en cok 4 kat.
	view.set_ship_time_scale(0.0 if rate == 0 else clampf(sqrt(rate / 2.0), 1.0, 4.0), rate)


## Siparis gemisi izlemesini bastan alir (yeni kosu, yukleme, istasyon degisimi):
## siradaki esitleme sessizdir, zaten dokta olan kargo animasyonsuz gosterilir.
func _reset_ship_watch() -> void:
	_ship_watch.clear()
	_ship_watch_ready = false
	_port_watch.clear()
	_port_leaving.clear()
	_park.clear()
	_buyer_anim.clear()
	_freight_anim.clear()
	_inbound_seen.clear()
	_port_watch_ready = false
	if view != null:
		view.clear_ships()
		# Isciler ekrandaki istasyonundur: baska usse gecince oraya ucmasinlar.
		view.reset_workers()


# ------------------------------------------------------ dokunulan gemiler ---

## Ekranda dokunulan gemi: alttaki panelde kimin oldugu ve ne yaptigi.
func _open_ship_pick(info: Dictionary) -> void:
	_close_inspector()
	_ship_pick_info = info
	_ship_pick_key = ""
	_ship_pick.visible = true
	_refresh_ship_pick()


func _close_ship_pick() -> void:
	_ship_pick_info = {}
	if _ship_pick != null:
		_ship_pick.visible = false


func _refresh_ship_pick() -> void:
	if _ship_pick_info.is_empty() or not _ship_pick.visible:
		return
	if design:
		_close_ship_pick()
		return
	var lines: Array[String] = []
	var acts: Array = []
	var info := _ship_pick_info
	var help := ""
	if info.has("ship"):
		var sh := sim.get_ship(int(info["ship"]))
		if sh == null:
			lines.append("Bu gemi artık yok.")
		else:
			var sd := sim.ship_def(sh)
			lines.append("%s #%d · senin" % [sd.display_name, sh.id])
			lines.append(_ship_status(sh))
			if sd.cargo_capacity > 0:
				lines.append(_hold_text(sh))
			acts.append(["Gemiye git ▸", _ship_pick_go.bind(sh.id)])
	elif info.has("buyer"):
		lines.append("Alıcı gemi · Dünya firması")
		help = "Dünya'dan bir ticaret firmasının gemisi. Gemi Limanı'na yanaşır, satış eşiğinin (Lojistik: en çok) üstündeki malı satın alır, bedelini öder ve gider."
		lines.append(_buyer_text())
		if not sim.buyer_last.is_empty():
			lines.append("Son satış: %s → %s ₢" % [_items_text(sim.buyer_last["items"]),
				_short(int(sim.buyer_last["credits"]))])
		acts.append(["Satış ayarları ▸", _ship_pick_sales])
	elif info.has("order"):
		var sid := String(info.get("supplier", ""))
		var here := sim.get_station(int(info.get("station", 0)))
		var tanker := _items_tanker(info.get("items", {}))
		if sid == Sim.STATION_SUPPLY:
			lines.append("Bileşen kapsülü · senin")
			help = "%s'tan bu istasyona bileşen getiren insansız kapsül." % _station_name(0)
		else:
			var s := content.get_supplier(sid)
			var who := sid if s == null else s.display_name
			lines.append(who if content.is_freighter(sid) else "%s · %s" % ["Tanker" if tanker else "Kargo gemisi", who])
			help = "Sahibi: %s (tedarikçi hattı). Senin verdiğin siparişi getiriyor; bedeli sipariş verilirken ödendi." % who
		var o: Sim.Order = null
		if here != null:
			for x in here.orders:
				if x.id == int(info["order"]):
					o = x
		var items: Dictionary = info.get("items", {}) if o == null else o.items
		lines.append("Yük: %s" % _blocks_short(items))
		help += "\nYük: %s" % _items_text(items)
		var state := SYM_OK + " teslim etti, dönüyor"
		if o != null:
			match o.state:
				Sim.OrderState.TRANSIT:
					state = SYM_SHIP + " yolda"
				Sim.OrderState.WAITING_BERTH:
					state = SYM_WAIT + " boş iskele bekliyor"
				Sim.OrderState.DOCKING:
					state = SYM_DOCK + " yanaşıyor"
				Sim.OrderState.BERTHED:
					state = SYM_DOCK + " yükü boşaltıyor"
					help += "\nYanaşık: yükü depoda yer açıldıkça boşaltır."
		lines.append("Sipariş #%d · %s" % [int(info["order"]), state])
	_ship_pick_label.text = "\n".join(lines)
	_ship_pick_help = help
	var key := str(acts.map(func(a: Array) -> String: return String(a[0]))) + str(help != "")
	if key != _ship_pick_key:
		_ship_pick_key = key
		for c in _ship_pick_actions.get_children():
			_ship_pick_actions.remove_child(c)
			c.queue_free()
		for a in acts:
			_ship_pick_actions.add_child(_flow_button(String(a[0]), a[1]))
		if help != "":
			_ship_pick_actions.add_child(_help_btn("", func() -> String: return _ship_pick_help))
		_ship_pick_actions.add_child(_flow_button("Kapat ×", _close_ship_pick))


func _ship_pick_go(ship_id: int) -> void:
	_close_ship_pick()
	_open_ship(ship_id)


func _ship_pick_sales() -> void:
	_close_ship_pick()
	_open_logistics("s0")


func _items_tanker(items: Dictionary) -> bool:
	for rid in items.keys():
		if rid != "water" and rid != "propellant":
			return false
	return true


## Yalnizca su / yakit tasiyan siparis tankerle, digerleri kargo gemisiyle gelir.
func _ship_kind(o: Sim.Order) -> String:
	for rid in o.items.keys():
		if rid != "water" and rid != "propellant":
			return "cargo"
	return "tanker"


func _layout_entries() -> Array:
	var out: Array = []
	if not design:
		for m in st().modules:
			out.append(_entry(m, BaseView.Look.OK if m.is_built() else BaseView.Look.BUILD))
		return out
	# Kimlikten module: get_module listeyi bastan tarar, 200 modulde iki dongu
	# 40 bin adim ediyordu (5 ms; 2026-12-28).
	var real_by := {}
	for m in st().modules:
		real_by[m.id] = m
	var draft_by := {}
	for m in _dst().modules:
		draft_by[m.id] = m
	# Sokulecekler once: ayni hucreye gelen taslak (sokulenin yerinde kalan
	# omurga, dolgu parcanin ustune kurulan modul) listede sonra gelir, hucre ve
	# baglantilar ona gore cizilir (BaseView: hucre son girdide kalir).
	for m in st().modules:
		var d: Sim.StationModule = draft_by.get(m.id)
		if d == null or d.def_id != m.def_id:
			out.append(_entry(m, BaseView.Look.REMOVE))
	for m in _dst().modules:
		var real: Sim.StationModule = real_by.get(m.id)
		if real == null or real.def_id != m.def_id:
			out.append(_entry(m, BaseView.Look.ADD))
		elif _moved(real, m):
			# Yeniden duzenlemede kayan modul yeni yerinde, sari.
			out.append(_entry(m, BaseView.Look.MOVE))
		else:
			out.append(_entry(real, BaseView.Look.OK if real.is_built() else BaseView.Look.BUILD))
	return out


## Buyuk modulun alan yonune gore model donusu (yerel -Z alanin yonu).
const FOOT_YAW := { "n": 0.0, "e": -PI / 2, "s": PI, "w": PI / 2 }


func _entry(m: Sim.StationModule, look: int) -> Dictionary:
	var md := content.get_module(m.def_id)
	var e := { "id": m.id, "def": m.def_id, "art": md.base_id(), "x": m.x, "y": m.y, "look": look }
	if m.foot_dir != "":
		# Buyuk modul: model alani kaplar; yerel ileri (-Z) alanin yonune bakar.
		e["yaw"] = float(FOOT_YAW.get(m.foot_dir, 0.0))
		e["foot"] = st().foot_rect(m.x, m.y, m.foot_dir, md.footprint) \
			if not design else _dst().foot_rect(m.x, m.y, m.foot_dir, md.footprint)
		e["anim"] = md.base_id()
		if md.tier > 1:
			# Boy basamagi (docs/15): tabanin modeli alana olceklenir. Tek
			# hucreli tabanin modeli alanin ortasina, alanli tabaninki (kazici)
			# kendi hucresine gore buyur.
			var bfoot := content.get_module(md.base_id()).footprint
			e["scale"] = float(md.footprint) / float(maxi(bfoot, 1))
			e["center"] = bfoot <= 0
		if md.multicell:
			# Cok hucreli: alanin her hucresi modulun; baglantilar kenar
			# hucrelerine hizalanir, modelin sabit yan agizlari yoktur.
			e["art"] = md.base_id() + "@big"
			e["cells"] = (st() if not design else _dst()).module_cells(m)
	var berths := content.get_module(m.def_id).berths
	var nea := (st() if not design else _dst()).is_mine()
	if berths > 0 and content.get_module(m.def_id).port_area == 0 \
			and not (nea and content.get_module(m.def_id).outpost_root):
		# Gemiler istasyon duzlemine dik yanasir: dokun ustunde ve altinda
		# birer agiz. Tek yerli modul (madencilik cekirdegi) yalnizca alttan
		# alir; ustunde iletisim direkleri var. Asteroitte alt yok (kaya):
		# kapsuller iskelenin ustune baglanir; Capa'nin ustu gemi limanidir.
		e["port"] = true
		e["slots"] = [0] if nea else ([0, 1] if berths >= 2 else [1])
		if m.def_id != "docking":
			e["port_face"] = 2.0
	return e


func _on_camera_turned(yaw: float) -> void:
	# Pusula metni kuzeyin ekranda hangi yone dustugunu gosterir.
	_compass.text = "K" if absf(yaw) < 0.05 else "K↺"


# ------------------------------------------------------------- dokunuslar ---

func _on_cell_tapped(cell: Vector2i) -> void:
	if _sd_slip != 0:
		return    # tersanede sahne dokunusu bir sey yapmaz
	if design:
		_design_tap(cell)
		return
	var m := st().module_at(cell.x, cell.y)
	if m == null and st().foot_owner_at(cell.x, cell.y) != 0:
		m = st().get_module(st().foot_owner_at(cell.x, cell.y))
	if m == null:
		_close_inspector()
		return
	_open_inspector(m.id)


func _open_inspector(module_id: int) -> void:
	_close_ship_pick()
	_selected_module = module_id
	_inspector.visible = true
	# Agactan hemen cikar (yenilenen dugmeler eskileriyle karismasin), sonra sil:
	# dugme kendi sinyalinin icindeyken aninda silinemez.
	for c in _inspect_actions.get_children():
		_inspect_actions.remove_child(c)
		c.queue_free()
	_fuel_button = null
	var fluids := st().purgeable(module_id)
	if not fluids.is_empty():
		_inspect_actions.add_child(_flow_button("Boşalt", _on_purge.bind(module_id)))
	var m := st().get_module(module_id)
	var d: ContentDb.ModuleDef = null if m == null else content.get_module(m.def_id)
	if m != null and m.is_built() and not d.is_root and not d.outpost_root:
		_inspect_actions.add_child(_flow_button("Durdur" if m.enabled else "Çalıştır", _on_toggle.bind(module_id)))
	if m != null and d.process != null and d.process.option != null:
		# Secenek surec (Metan Unitesi: oksijenini kendisi uretir).
		var ob := _flow_button("%s: %s" % [d.process.option_name, "açık" if m.opt else "kapalı"],
			_on_option.bind(module_id))
		ob.toggle_mode = true
		ob.set_pressed_no_signal(m.opt)
		ob.tooltip_text = "Açıkken oksijeni de sudan kendisi üretir: dışarıdan O₂ istemez, ama daha çok su ve enerji harcar. Kapalıyken oksijen deposundan çeker (Yakıt Ünitesi'nin fazlası)."
		_inspect_actions.add_child(ob)
	if m != null and d.tier > 1:
		# Boy basamagi (docs/15): ayni ailenin kucuklerini sok (bedel iade).
		var small := st().smaller_of(module_id).size()
		if m.is_built() and small > 0:
			_inspect_actions.add_child(_flow_button("Küçükleri sök (%d)" % small, _on_replace_small.bind(module_id, true)))
		elif not m.is_built():
			var rb := _flow_button("Bitince küçükleri sök: " + ("açık" if m.replaces else "kapalı"),
				_on_replace_small.bind(module_id, not m.replaces))
			rb.toggle_mode = true
			rb.set_pressed_no_signal(m.replaces)
			rb.tooltip_text = "Bu modül kurulunca istasyondaki aynı türden küçük modüller sökülür; bileşenleri depoya döner. Üssü ikiye bölecek olanlar kalır."
			_inspect_actions.add_child(rb)
	if m != null and d.is_root and st().site_kind() == "leo":
		_altitude_actions(module_id)
	# Gozlemevi: taramanin ve calisanlarin oldugu Kesif sekmesine.
	if m != null and d.observers > 0:
		_inspect_actions.add_child(_flow_button("Keşif ▸", _open_science_tab.bind("K")))
	if m != null and m.is_built() and _fuel_module(m.def_id) and st().site_kind() == "leo":
		_fuel_button = _flow_button("Hazır Yakıt", _on_fuel_pressed)
		_inspect_actions.add_child(_fuel_button)
		_refresh_fuel_button()
	if m != null and _auto_water_module(m.def_id) and st().site_kind() == "leo":
		var b := _flow_button("Otomatik su: " + ("Açık ✓" if st().auto_water else "Kapalı"),
			_on_auto_water.bind(module_id))
		b.tooltip_text = "Su (depodaki + yoldaki) satın alma çizgisinin (varsayılan %80) altına inince en ucuz " \
			+ "hattan tam kapsül ısmarlanır; Gemi Limanı varsa depo yarıya inince yük gemisi gelir. Sığmıyorsa ya da kredi yetmiyorsa beklenir. %20'nin " \
			+ "altında beklenmez: sığan kadar alınır."
		_inspect_actions.add_child(b)
	if m != null and m.is_built() and d.has_zone():
		_slipway_actions(module_id)
	if m != null and m.is_built():
		_work_actions(m, d)
	if m != null:
		_inspect_actions.add_child(_help_btn(d.display_name, func() -> String: return _inspector_help(module_id)))
	_inspect_actions.add_child(_flow_button("Kapat ×", _close_inspector))
	_inspect_key = _inspector_key(module_id)
	_refresh_inspector()


## Modul panelinin "?" aciklamasi: modulun ozellikleri ve uzun notlar.
func _inspector_help(module_id: int) -> String:
	var m := st().get_module(module_id)
	if m == null:
		return ""
	var d := content.get_module(m.def_id)
	var t := _module_tooltip(d).trim_prefix(d.display_name + "\n")
	if d.port_area > 0:
		t += "\nGemiler istasyona önce limana yanaşır."
	if m.is_built() and d.crew_capacity > 0:
		var s := content.scenario
		t += "\nKalıcı ekip: kişi başı saatte %s O₂ + %s su · günde %s ₢. O₂/su yetmezse ekip çalışmaz." % [
			_fmt(s.crew_o2_per_hour, "o2"), _fmt(s.crew_water_per_hour, "water"), _short(s.crew_daily_credits)]
	if m.is_built() and (d.robot_slots > 0 or d.robots > 0):
		t += "\nRobotlar basit inşaat ve bakım işlerine çalışır; her yuva bir robot alır."
	return t


## Kontrol modulunde hedef irtifa: asagi/yukari 10 km. Yukarisi suruklemeyi
## azaltir, Dunya siparisini pahalandirir; iticiler hedefe kadar yakar.
func _altitude_actions(module_id: int) -> void:
	var s := content.scenario
	var tgt := st().target_altitude
	var tip := "Yükseğe çıktıkça sürüklenme azalır (her 40 km'de yarıya), Dünya siparişi her 100 km'de %%%d pahalanır. İticiler hedefe kadar yakıt yakar." % (
		s.price_permille_per_100km / 10)
	var down := _flow_button("▼ Hedef %d km" % ((tgt - s.setpoint_step) / 1000), _on_set_altitude.bind(module_id, tgt - s.setpoint_step))
	down.disabled = tgt <= s.setpoint_min
	down.tooltip_text = tip
	_inspect_actions.add_child(down)
	var up := _flow_button("▲ Hedef %d km" % ((tgt + s.setpoint_step) / 1000), _on_set_altitude.bind(module_id, tgt + s.setpoint_step))
	up.disabled = tgt >= s.setpoint_max
	up.tooltip_text = tip
	_inspect_actions.add_child(up)


func _on_set_altitude(module_id: int, alt: int) -> void:
	if _do(_at({ "type": "set_altitude", "altitude": alt })):
		var here := st()
		var pm := here.supplier_price_permille("earth")
		_toast_msg("Hedef %d km" % (here.target_altitude / 1000), "Hedef irtifa %d km · sürüklenme ×%.2f · Dünya siparişi %s%%%d" % [here.target_altitude / 1000,
			here.density_permille(here.target_altitude) / 1000.0, "+" if pm >= 1000 else "−", absi(pm - 1000) / 10])
	_open_inspector(module_id)


## Otomatik su siparisi dok ve su tanklarinda acilip kapanir (istasyon ayari).
func _auto_water_module(def_id: String) -> bool:
	return def_id == "docking" or int(content.get_module(def_id).storage.get("water", 0)) > 0 \
		and def_id != "control"


func _toggle_auto_comp() -> void:
	_do(_at({ "type": "auto_comp", "mode": "buy", "on": not st().auto_comp_buy }))
	_refresh()


func _toggle_auto_water() -> void:
	_do(_at({ "type": "auto_water", "on": not st().auto_water }))
	_refresh()


func _on_auto_water(module_id: int) -> void:
	_do(_at({ "type": "auto_water", "on": not st().auto_water }))
	_open_inspector(module_id)


func _on_purge(module_id: int) -> void:
	_do(_at({ "type": "purge", "module": module_id }))


func _on_option(module_id: int) -> void:
	var m := st().get_module(module_id)
	if m == null:
		return
	_do(_at({ "type": "set_option", "module": module_id, "on": not m.opt }))
	_open_inspector(module_id)


func _on_replace_small(module_id: int, on: bool) -> void:
	var before := st().smaller_of(module_id).size()
	_do(_at({ "type": "replace_small", "module": module_id, "on": on }))
	var m := st().get_module(module_id)
	if m != null and m.is_built():
		var gone := before - st().smaller_of(module_id).size()
		var left := before - gone
		_toast_msg("%d küçük modül söküldü" % gone, "" if left == 0 else "%d tanesi üssü böleceği için kaldı." % left)
	_open_inspector(module_id)


func _on_toggle(module_id: int) -> void:
	var m := st().get_module(module_id)
	if m != null:
		_do(_at({ "type": "toggle", "module": module_id, "enabled": not m.enabled }))
		_open_inspector(module_id)


func _close_inspector() -> void:
	_selected_module = 0
	_inspector.visible = false


func _refresh_inspector() -> void:
	if _selected_module == 0:
		return
	var t0 := Time.get_ticks_usec()
	_refresh_inspector_body()
	telemetry.part("inspector", (Time.get_ticks_usec() - t0) / 1000.0)


func _refresh_inspector_body() -> void:
	var m := st().get_module(_selected_module)
	if m == null:
		_close_inspector()
		return
	var d := content.get_module(m.def_id)
	if _inspector_key(m.id) != _inspect_key:
		_open_inspector(m.id)
		return
	var head := "%s %s%s" % [_module_symbol(m.def_id), d.display_name, "" if m.enabled else "  · durduruldu"]
	# Uyari satiri (eksik girdi, oksijen) turuncu; tarifte eksik girdi kirmizi.
	var warn := _input_warning(m.def_id, m) if m.is_built() else (_input_warning(m.def_id) if d.has_process() else "")
	var in_miss: Array = []
	if warn != "":
		in_miss = st().missing_inputs(m.def_id, m if m.is_built() else null)
	if d.has_process() and st().o2_source_state(m) == 2 and not in_miss.has("o2"):
		in_miss.append("o2")
	var status := _bb_esc(_module_status(m).replace("\n", "  ·  "))
	for w in [warn, _o2_warning(m) if d.has_process() else ""]:
		if w != "":
			status = status.replace(_bb_esc(w), _bb_col(w, C_WARN))
	var text := _bb_esc(head) + "\n" + status
	if d.has_process():
		text += "\n" + _recipe_line(d, st().proc_of(m, false), in_miss)
		if not m.is_built() and warn != "":
			text += "\n" + _bb_col(warn, C_WARN)
		if m.alt and m.pace > 0:
			text += "\nYakıt deposu dolu: yalnızca oksijen üretiyor"
	if d.has_zone() and m.is_built():
		text += "\n" + _bb_esc(_slipway_text(m.id))
	if d.port_area > 0 and m.is_built():
		var docked := st().ship_at_port(m.id)
		text += "\n" + _bb_esc("Limanda: %s #%d" % [sim.ship_def(docked).short_name, docked.id] if docked != null
			else SYM_DOCK + " Liman boş")
	if m.is_built() and d.maint_interval > 0:
		text += "\n" + _bb_esc("%s bakım payı: iş gücünden %s" % [SYM_FIX,
			_share_text(float(st().maint_need_pm()) * st().maint_of(m.def_id) / maxi(st().maint_load, 1))])
	if m.is_built() and (d.robot_slots > 0 or d.robots > 0):
		text += "\n" + _bb_esc("%s %d çalışıyor · yuva %d/%d" % [SYM_ROBOT,
			st().robot_count(), st().robots_built, st().robot_slots()])
		if st().robots_queued > 0:
			var rn: Dictionary = st().build_needs().get("robot", {})
			var miss: Dictionary = rn.get("missing", {})
			text += "\n" + _bb_esc("Sırada %d robot · %s" % [st().robots_queued,
				SYM_SHIP + " yolda" if miss.is_empty() else "● eksik " + _blocks_short(miss)])
	if m.is_built() and d.crew_capacity > 0:
		text += "\n" + _bb_esc(_crew_line())
	_set_rich(_inspect_label, text)


## Oyun saati: bir tick bir dakika; baslangic tarihinden sayilir. "3 Ocak 2030 05:17"
func _clock_text(ticks: int) -> String:
	return "%s %02d:%02d" % [_date_of(ticks), (ticks % 1440) / 60, ticks % 60]


## Oyunun ilk gunu: yeni oyunda o gunun gercek tarihi; eski kayitta senaryonunki.
func _start_date() -> String:
	var w := sim.world()
	return w.start_date if w.start_date != "" else content.scenario.start_date


## Bir tick'in tarihi: "3 Ocak 2030".
func _date_of(ticks: int) -> String:
	var t0 := Time.get_unix_time_from_datetime_string(_start_date() + "T00:00:00")
	var d := Time.get_datetime_dict_from_unix_time(int(t0) + ticks / 1440 * 86400)
	return "%d %s %d" % [int(d["day"]), MONTHS[int(d["month"]) - 1], int(d["year"])]


## Ust ortada, normal yazidan iri, birkac saniye kalan duyuru kutusu.
## Dokunusu engellemez; tam ekran listelerin de ustunde gorunur.
func _build_news() -> void:
	_news = _panel()
	_news.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_news.add_theme_stylebox_override("panel", _box(Color(0.03, 0.05, 0.09, 0.93), Color(C_ACCENT, 0.85), 14))
	_news.z_index = 50
	_news.visible = false
	_news_label = _label(FONT_TITLE - 6, C_TEXT)
	_news_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_news_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_news_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_news_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Kutu dokunusu gecirir (ustteki dugmeleri ortmesin); ayrinti yalniz "?" ile.
	var row := _hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_news_label)
	_news_help = _help_btn("", func() -> String: return "\n\n".join(_news_details))
	(_news_help as Button).pressed.connect(func() -> void:
		_news_left = 0.0
		_news.visible = false)
	row.add_child(_news_help)
	var m := _margin(row, 8, 6)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_news.add_child(m)
	_ui.add_child(_news)


## Duyurunun ust kenari: duraklat ve hiz dugmelerinin altinda baslar. Bilim
## ekrani o dugmeleri zaten orter; orada sekmeleri kapatmasin diye en ustte.
func _news_top() -> float:
	if _sci_open or _speed_button == null or not _speed_button.is_visible_in_tree():
		return 18.0
	return _speed_button.get_global_rect().end.y + 12.0


## Duyuru: tek satirlik kisa baslik; gosterilirken yenisi gelirse alta
## eklenir (en cok NEWS_MAX_LINES). detail verilirse duyuruya dokununca acilir.
func _news_msg(text: String, detail := "") -> void:
	var lines: Array = []
	if _news.visible and _news_left > 0.6:
		lines = Array(_news_label.text.split("\n"))
	else:
		_news_details.clear()
	if detail != "" and not _news_details.has(detail):
		_news_details.append(detail)
	for l in text.split("\n"):
		if not lines.has(l):
			lines.append(l)
	lines = lines.slice(maxi(lines.size() - NEWS_MAX_LINES, 0))
	_news_label.text = "\n".join(lines)
	_news_help.visible = not _news_details.is_empty()
	var vw := get_viewport().get_visible_rect().size.x
	var w := minf(vw - 32.0, 900.0)
	_news_label.add_theme_font_size_override("font_size", FONT_TITLE - 6 if vw >= 700.0 else FONT_BASE)
	_news_label.custom_minimum_size.x = w - 52.0 - (0.0 if _news_details.is_empty() else TOUCH_HEIGHT - 18.0)
	_news.size = Vector2(w, 0.0)
	_news.position = Vector2((vw - w) * 0.5, _news_top())
	_news.modulate.a = 1.0
	_news.visible = true
	_news_left = 4.5 + 1.5 * (lines.size() - 1)


## Kisa bildirim (tek cumle). detail verilirse sonuna "?" konur; dokununca
## uzun aciklama acilir.
func _toast_msg(text: String, detail := "") -> void:
	_toast_detail = detail
	_toast.text = text + ("  ?" if detail != "" else "")
	_toast.mouse_filter = Control.MOUSE_FILTER_STOP if detail != "" else Control.MOUSE_FILTER_IGNORE
	_toast.visible = true
	_toast_left = 2.8 + 1.8 * text.count("\n") + (1.7 if detail != "" else 0.0)
	if _sci_msg != null:
		_sci_msg.text = text
		_sci_msg.visible = true


# ------------------------------------------------------------ tasarim modu ---

## Tasarim modunda oyun durur: taslak kurarken us degismesin, kaynaklar
## erimesin. Cikista onceki hiz geri gelir.
func _enter_design() -> void:
	_close_ship()
	_close_science()
	_close_builds()
	_speed_before_design = _speed
	_on_speed_selected(0)
	design = true
	_close_inspector()
	_ops = []
	_rearrange_asking = false
	_undo.clear()
	_redo.clear()
	_valid_states.clear()
	_draft = sim.clone()
	_draft_rev += 1
	_draft_stamp = _real_stamp()
	view.set_design(true)
	_view_bar.visible = false
	_design_bar.visible = true
	_mode_tag.visible = true
	_close_speed_menu()
	_pause_button.disabled = true
	_speed_button.disabled = true
	_filter_palette()
	_set_tool(_tool)


func _exit_design() -> void:
	design = false
	_rearrange_job = null
	if _menu_shade != null:
		_close_group_menu()
	_draft = null
	_ops = []
	_undo.clear()
	_redo.clear()
	_valid_states.clear()
	view.set_design(false)
	if _view_bar != null:
		_view_bar.visible = true
		_design_bar.visible = false
		_mode_tag.visible = false
		_confirm.visible = false
		_pause_button.disabled = false
		_speed_button.disabled = false
	_layout_key = ""
	_on_speed_selected(_speed_before_design)
	_speed_before_design = 0
	# Kabul edilen tasarim hemen kayda girer. Iptalde kosu degismedigi icin
	# _autosave yazmaz (taslak hicbir zaman kaydedilmez).
	_autosave()
	_go_back()


## ✗: degisiklik yoksa hemen cikar; varsa once sorar.
func _cancel_design() -> void:
	if not design:
		return
	_stop_rearrange()
	if _ops.is_empty():
		_exit_design()
		return
	_ask("Değişiklikler kaybolacak",
		"%s Tasarım modundan çıkılsın mı?" % _change_summary(), "Evet, at", _discard_design)


func _discard_design() -> void:
	_exit_design()
	_toast_msg("Değişiklikler atıldı")


func _close_confirm() -> void:
	_confirm.visible = false


## "2 modül eklenecek, 1 modül sökülecek." — onayda ve cubukta ayni sayim.
func _change_summary() -> String:
	var c := _change_counts()
	var parts: Array[String] = []
	if c.x > 0:
		parts.append("%d modül eklenecekti" % c.x)
	if c.y > 0:
		parts.append("%d modül sökülecekti" % c.y)
	var moved := (_draft_diff()[3] as Array).size()
	if moved > 0:
		parts.append("%d modül kaydırılacaktı" % moved)
	if parts.is_empty():
		return "Taslakta değişiklik var."
	return ", ".join(parts) + "."


## x = eklenen, y = sokulen modul sayisi (taslak ile gercek kosu farki).
func _change_counts() -> Vector2i:
	var diff := _draft_diff()
	return Vector2i((diff[0] as Array).size(), (diff[1] as Array).size())


## Taslakta eklenen modullerin faturasi.
func _design_added_bill() -> Dictionary:
	var bill := {}
	for m: Sim.StationModule in _draft_diff()[0]:
		var d := content.get_module(m.def_id)
		for rid in d.cost.keys():
			bill[rid] = int(bill.get(rid, 0)) + int(d.cost[rid])
	return bill


## Kasayi zorlayacak bir taslaksa once sorar.
func _accept_design() -> void:
	if _rearrange_job != null or _rearrange_asking:
		return
	var c := _change_counts()
	_ask_if_heavy("Tasarımdaki %d modül" % c.x, _design_added_bill(), "Yine de kabul et", _accept_design_go)


## Taslak eylemleri gercek kosuya sirasiyla uygulanir, ardindan insaat
## onaylanir: malzeme kuyruguna girer, fatura siparis panelinde cikar.
func _accept_design_go() -> void:
	var applied := 0
	var failed := false
	var re := _rearranged()
	var moved := (_draft_diff()[3] as Array).size() if re else 0
	var small := int(_removed_split()[1]) if re else 0
	for op in _ops:
		if _do(op):
			applied += 1
		else:
			failed = true
			break
	if st().planned_count() > 0:
		_do(_at({ "type": "commit" }))
	_exit_design()
	if failed:
		_toast_msg("Bazı değişiklikler uygulanamadı (üs bu arada değişti)")
	elif re:
		_toast_msg(SYM_OK + " Üs yeniden düzenlendi", "%d modül yeni yerine geçti%s. Gemiler bağlı oldukları limanla birlikte taşındı." % [
			moved, "" if small == 0 else "; %d küçük modül söküldü, bileşenleri depoya döndü" % small])
	elif applied > 0:
		_toast_msg(SYM_OK + " Tasarım kabul edildi", "Malzeme depoya gelince inşaat başlar. İnşaat sırası istasyon kutusunda (⚒).")


func _set_tool(tool: String) -> void:
	if design and tool != _tool and content.modules.has(tool) and st().module_unlocked(tool):
		var iw := _input_warning(tool)
		if iw != "":
			_toast_msg("%s seçildi" % content.get_module(tool).short_name, iw)
	_tool = tool
	for k in _palette_buttons.keys():
		(_palette_buttons[k] as Button).set_pressed_no_signal(k == tool)
	var gid := _group_of(tool)
	if gid != "":
		_group_choice[gid] = tool
	if tool == "remove":
		_close_group_menu()
	for k in _group_buttons.keys():
		_update_group_button(k)
	_layout_key = ""


## Taslagi gercek kosunun taze bir kopyasina _ops'u uygulayarak yeniden kurar.
## Uygulanamayan eylem (kosu bu arada degisti) dusurulur.
func _rebuild_draft() -> void:
	_draft = sim.clone()
	_draft_rev += 1
	_draft_stamp = _real_stamp()
	var kept: Array = []
	# Eylemler tek arama oturumunda: her biri alan listelerini bastan kurmasin
	# (oturumsuz islem basina ~2 ms; 60 islemde 125 ms, 2026-12-28 olcumu).
	var ds := _dst()
	ds.scan_begin()
	for op in _ops:
		if _draft.apply_action(op):
			kept.append(op)
	ds.scan_end()
	_ops = kept


## Gercek kosunun o anki kimligi: nesne (yukleme / yeni oyun degistirir), tick
## ve uygulanan eylem sayisi. Taslak bununla kurulduysa ve hala ayniysa gercek
## kosu o gunden beri degismemistir.
func _real_stamp() -> Array:
	return [sim.get_instance_id(), sim.tick, _real_rev]


## Hizli yol: yeni eylemler eskilerin SONUNA eklenmisse ve gercek kosu taslak
## kurulali beri degismediyse yalniz eklenenler taslaga uygulanir; sonuc bastan
## kurmakla aynidir (ayni kopya, ayni eylemler, ayni sira). Bastan kurmak butun
## dunyayi kopyalayip butun eylemleri yeniden uygular: art arda yerlestirmede
## sure eylem sayisiyla buyuyordu. false: uygulanmadi ya da yarim kaldi, cagiran
## bastan kurar.
func _extend_draft(new_ops: Array) -> bool:
	var n := _ops.size()
	if _draft == null or new_ops.size() <= n or _draft_stamp != _real_stamp():
		return false
	for i in n:
		if new_ops[i] != _ops[i]:
			return false
	for i in range(n, new_ops.size()):
		if not _draft.apply_action(new_ops[i]):
			return false
	_ops = new_ops
	_draft_rev += 1
	return true


func _push_change(new_ops: Array) -> bool:
	if _rearranged() or _rearrange_job != null or _rearrange_asking:
		return false    # duzenlenmis taslaga ekleme / cikarma yok
	var old := _ops.duplicate()
	var t0 := Time.get_ticks_usec()
	if not _extend_draft(new_ops):
		_ops = new_ops
		_rebuild_draft()
	telemetry.part("tasarim:taslak", (Time.get_ticks_usec() - t0) / 1000.0)
	if _ops.size() != new_ops.size():
		_ops = old
		_rebuild_draft()
		return false
	_undo.append(old)
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo.clear()
	_layout_key = ""
	return true


func _design_undo() -> void:
	if _rearrange_job != null or _rearrange_asking:
		return
	if not design or _undo.is_empty():
		return
	_redo.append(_ops.duplicate())
	_ops = _undo.pop_back()
	_rebuild_draft()
	_layout_key = ""


func _design_redo() -> void:
	if _rearrange_job != null or _rearrange_asking:
		return
	if not design or _redo.is_empty():
		return
	_undo.append(_ops.duplicate())
	_ops = _redo.pop_back()
	_rebuild_draft()
	_layout_key = ""


func _design_tap(cell: Vector2i) -> void:
	if _rearrange_job != null or _rearrange_asking:
		return
	if _rearranged():
		_toast_msg("Yeniden düzenlenmiş taslak", "Bu taslağa modül eklenip çıkarılamaz: kabul et (✓) ya da vazgeç (✗).")
		return
	var here := _dst().module_at(cell.x, cell.y)
	if _tool == "remove":
		# Kirmizi (sokulecek) module dokunmak onu geri getirir. Yerinde dolgu
		# parca (omurga, koridor) kaldiysa o parcaya dokunmak da ayni seydir.
		var gone := st().module_at(cell.x, cell.y)
		if gone != null and _dst().get_module(gone.id) == null \
				and (here == null or (here.left and st().get_module(here.id) == null)):
			var trimmed: Array = []
			for op in _ops:
				if not (op["type"] == "remove" and int(op["module"]) == gone.id):
					trimmed.append(op)
			if trimmed.size() != _ops.size() and _push_change(trimmed):
				_toast_msg("%s geri getirildi" % content.get_module(gone.def_id).display_name)
				return
			if here == null:
				if trimmed.size() == _ops.size():
					_toast_msg("Geri al (↶) ile geri getirilir", "%s, üstüne başka modül kurulduğu için söküldü." % content.get_module(gone.def_id).display_name)
				return
		if here != null:
			var d := content.get_module(here.def_id)
			if d.is_root or d.outpost_root:
				_toast_msg("%s sökülemez" % d.display_name)
				return
			var leaves := _dst().remove_filler(here.id)
			if not _push_change(_ops + [_at({ "type": "remove", "module": here.id })]):
				_toast_remove_error(_dst().remove_error(here.id), "Sökülemez", "sök")
			elif leaves != "":
				var fd := content.get_module(leaves)
				_toast_msg("Yerinde %s kalır" % fd.short_name.to_lower(),
					"%s komşularını üsse bağlıyordu: sökülünce yerinde %s kalır ve onları tutar, bedeli iadeden düşülür. Üstüne başka modül kurabilirsin; tuttuğu modüller de sökülünce kendiliğinden gider." % [
						d.display_name, fd.display_name.to_lower()])
		return

	if here != null and (here.def_id == _tool or not content.get_module(here.def_id).filler):
		_toast_msg("%s · bu hücre dolu" % content.get_module(here.def_id).display_name)
		return
	var action := _attach_action_for(cell, _tool)
	if action.is_empty():
		_toast_msg(_why_not(cell, _tool))
		return
	# Olagan yolla konamiyorsa dolgu parcanin (omurga, koridor) ustune kuruluyor.
	var over := not _dst().can_place(cell.x, cell.y, _tool)
	if _push_change(_ops + [action]) and over:
		_toast_msg("Üstüne kuruldu", "Altında kalan omurga ya da koridor sökülür; yapı taşları depoya döner.")


## Sokum reddinin nedeni. verb: "sök" (tasarim) ya da "kaldır" (insaat sirasi).
func _toast_remove_error(why: int, head: String, verb: String) -> void:
	match why:
		Sim.RemoveError.SHIP_ON_SLIPWAY:
			_toast_msg("%s: kızakta gemi var" % head)
		Sim.RemoveError.SPLITS_PRESSURE:
			_toast_msg("%s: gövde bölünür" % head, "Bu koridor basınçlı gövdeyi bir arada tutuyor: önce uçtaki modülü %s ya da üstüne basınçlı bir modül kur." % verb)
		Sim.RemoveError.DETACHES_SCIENCE:
			_toast_msg("%s: bilim platformu gövdeden kopar" % head, "Yanındaki platform basınçlı gövdeye yalnız bu koridorla bitişiyor.")
		_:
			_toast_msg("%s: üs ikiye bölünür" % head, "Bu parça komşularını üsse bağlıyor: önce ona bağlı modülü %s ya da üstüne başka bir modül kur." % verb)


## Hucreye bu tipi koymak icin gecerli bir "place" eylemi (yoksa bos).
## Kural (docs/05): usse bitisik her bos hucre; bitisik moduller kendiliginden bagli.
## Dolgu parcanin (omurga, koridor) ustune de kurulur (Sim.place_over_error).
func _attach_action_for(cell: Vector2i, def_id: String) -> Dictionary:
	if not _dst().can_place_any(cell.x, cell.y, def_id):
		return {}
	return _at({ "type": "place", "x": cell.x, "y": cell.y, "module": def_id })


func _why_not(cell: Vector2i, def_id: String) -> String:
	var d := content.get_module(def_id)
	if d.max_instances >= 0 and _dst().instance_count(def_id) >= d.max_instances:
		return "%s en fazla %d adet olabilir" % [d.display_name, d.max_instances]
	if d.requires_module != "" and not _dst().has_module_type(d.requires_module):
		return "%s için önce %s gerekli" % [d.display_name, content.get_module(d.requires_module).display_name]
	if not d.allowed_at(_dst().site_kind()):
		return "%s burada kurulamaz: yalnızca %s" % [d.display_name, _sites_text(d)]
	if _dst().rock_useless(def_id):
		return "%s burada işe yaramaz: bu asteroitten %s çıkmıyor" % [d.display_name, _rock_missing(def_id, _dst())]
	if not _dst().module_unlocked(def_id):
		return _lock_reason(d)
	var err := _dst().place_error(cell.x, cell.y, def_id)
	# Hucrede (ya da alanda) dolgu parca varsa neden ustune kurulamadigi.
	var over := _dst().place_over_error(cell.x, cell.y, def_id)
	if over != Sim.NO_OVER:
		err = over
	match err:
		Sim.PlaceError.OVER_DETACHES:
			return "%s buraya kurulamaz: bir komşu üsten kopar" % d.short_name
		Sim.PlaceError.OVER_SPLITS_PRESSURE:
			return "Kurulamaz: basınçlı gövde bölünür"
		Sim.PlaceError.OVER_SCIENCE:
			return "Kurulamaz: bilim platformu gövdeden kopar"
		Sim.PlaceError.OCCUPIED:
			return "Bu hücre dolu"
		Sim.PlaceError.INCOMPATIBLE:
			var bad := _dst().get_module(_dst().incompatible_neighbor(cell.x, cell.y, def_id))
			if bad == null:
				return "%s buradaki komşularına bağlanamaz" % d.short_name
			var other := content.get_module(bad.def_id)
			if d.placement_class == "kanat":
				return "%s yalnızca omurgaya ya da başka bir %s modülüne bağlanır" % [
					d.display_name, d.short_name.to_lower()]
			return "%s, %s modülüne bağlanamaz" % [d.short_name, other.short_name]
		Sim.PlaceError.PRESSURE_DETACHED:
			return "Basınçlı modül, basınçlı gövdeye bitişik konmalı"
		Sim.PlaceError.SCIENCE_DETACHED:
			return "%s basınçlı bir modüle bitişik konmalı" % d.short_name
		Sim.PlaceError.BLOCKS_FREE_SIDE:
			return "Docking, itici ve O₂ tahliyesinin bir yanı boş kalmalı"
		Sim.PlaceError.NO_FREE_SIDE:
			return "%s için en az bir yanı boş bir hücre gerekli" % d.display_name
		Sim.PlaceError.IN_BUILD_ZONE:
			return "Kızak bölgesi: modül konamaz"
		Sim.PlaceError.IN_FOOTPRINT:
			return "Kazıcı alanı: modül konamaz"
		Sim.PlaceError.FOOT_BLOCKED:
			return "%s %d×%d hücre kaplar; önündeki alan boş olmalı" % [d.display_name, d.footprint, d.footprint]
		Sim.PlaceError.SLIPWAY_EDGE:
			return "%s üssün ucuna, tek bir modüle bitişik konmalı" % d.display_name
		Sim.PlaceError.ZONE_BLOCKED:
			return "%s önündeki %d×%d inşaat bölgesinde modül var" % [
				d.display_name, d.zone_width, d.zone_length]
		Sim.PlaceError.ZONE_OVERLAP:
			return "Kızak bölgeleri çakışıyor"
	return "Modül, üsse bitişik bir hücreye konmalı"


func _valid_cells() -> Array:
	var out: Array = []
	if _draft == null or _tool == "remove" or _rearranged() or _rearrange_job != null or _rearrange_asking:
		return out
	# Tek arama oturumunda sorulur (Sim.placeable_cells): hucre basina alan
	# listeleri yeniden kurulmaz.
	# Art arda yerlestirmede yalniz yeni modullerin cevresi yeniden denetlenir
	# (Sim.placeable_next); yerlesim baska turlu degistiyse hepsi. Yanit tip
	# basina saklanir: menuden baska tipe gecip geri donunce de aradaki
	# modullerin cevresi yeter (dokunus araci degistirip ayni karede yerlestirir).
	var state: Dictionary = _dst().placeable_next(_valid_states.get(_tool, {}), _tool)
	_valid_states.erase(_tool)          # son kullanilan sona
	_valid_states[_tool] = state
	if _valid_states.size() > VALID_KEEP:
		_valid_states.erase(_valid_states.keys()[0])
	return state["cells"]


# ---------------------------------------------------------------- HUD ---

## Bir modul kumesinin TAM KAPASITEDEKI isi/guc dengesi: her surec ayni anda
## calisirsa radyatorler yetiyor mu? Anlik deger yaniltir — duran surec isi
## uretmez, bu yuzden "saglikli" gorunen us yuk binince durabilir.
func _capacity_stats(modules: Array) -> Dictionary:
	var s := { "heat": 0, "reject": 0, "use": 0, "solar": 0, "beam": 0, "battery": 0, "storage": {} }
	for m in modules:
		var d := content.get_module(m.def_id)
		s["heat"] += d.heat_out + (d.process.heat_per_tick if d.has_process() else 0)
		s["reject"] += d.heat_reject
		s["use"] += d.power_use + (d.process.energy_per_tick() if d.has_process() else 0)
		s["solar"] += d.power_solar
		s["beam"] += d.power_beam
		s["battery"] += d.battery_capacity
		for rid in d.storage.keys():
			s["storage"][rid] = int(s["storage"].get(rid, 0)) + int(d.storage[rid])
	# Alici, kusagin verebildigi kadarini alir; golge tanimaz.
	s["beam"] = s["beam"] * sim.world().beam_share / 1000
	return s


## Tam yukte golge boyunca bataryadan istenen enerji (Wh); golge yoksa 0.
func _shade_need(here: Sim, cap: Dictionary) -> int:
	if here.site_kind() != "leo":
		return 0
	return maxi(int(cap["use"]) - int(cap["beam"]), 0) * (Fixed.ORBIT_TICKS - Fixed.ORBIT_SUNLIT_TICKS)


## Tam yukte enerjinin neden yetmedigi ve caresi; yetiyorsa "".
func _power_cause(cap: Dictionary, orbit_avg: int, shade_need: int) -> String:
	if int(cap["use"]) > orbit_avg:
		return "Üretim yetmiyor: tam yük %s, yörünge ortalaması %s. Güneş paneli ekle." % [_kw(cap["use"]), _kw(orbit_avg)]
	if shade_need > int(cap["battery"]):
		return "Pil gölgeyi taşımıyor: gölgede tam yük için %s gerek, pil %s. Batarya ekle." % [_kwh(shade_need), _kwh(cap["battery"])]
	return ""


func _refresh() -> void:
	var text := Color(0.91, 0.93, 0.96)
	var here := st()
	_date_label.text = _date_text()
	if here.site_kind() != "leo":
		_clock.text = "%s · %s sürekli" % ["güç üssü" if here.is_power() else "asteroit", SYM_SUN]
		_clock.tooltip_text = "Burada gölge yok: güneş panelleri hep üretir."
	else:
		_clock.text = "%d km · %s %d dk ›" % [sim.altitude / 1000,
			SYM_SUN if sim.sunlit else SYM_SHADE + " gölge", sim.ticks_to_orbit_change()]
		_clock.tooltip_text = "Yörünge irtifası · %s %d dakika daha sürer. Dokun: Yörünge." % [
			"güneşli kısım" if sim.sunlit else "gölge (panel üretmez, batarya besler)", sim.ticks_to_orbit_change()]
	_check_windows()
	if sim.deorbited and not _deorbit_shown:
		# Kosu bitti: ana menu acilir, "Devam et" yerine dusus yazar.
		_deorbit_shown = true
		_autosave(true)
		_open_main_menu()
	if _ship_open == 0:
		_refresh_build_box()
	if map_open:
		_refresh_map()
	if _sci_open:
		_refresh_science()
	if _ship_open != 0:
		_refresh_ship_panel()
	_refresh_speed_buttons()
	# Kredi hatti: eksi bakiye borctur; faizi gunluk odenir.
	if sim.credits < 0:
		_credits.text = "%s · faiz %s/gün ›" % [_money_short(sim.credits), _short(sim.interest_per_day())]
		_credits.add_theme_color_override("font_color", C_WARN)
		_head_credits.add_theme_color_override("font_color", C_WARN)
	else:
		_credits.text = "%s ₢ ›" % _short(sim.credits)
		_credits.remove_theme_color_override("font_color")
		_head_credits.add_theme_color_override("font_color", Color(0.91, 0.93, 0.96))
	# Sondaki › dokunulur oldugunu soyler; ₢ satir sonunda kalirsa kirpilir.
	_head_credits.text = "%s ›" % _money_short(sim.credits)
	_refresh_goal_line()
	_watch_goals()
	_refresh_info()
	if _ship_open != 0:
		# Istasyon kutusu gizli; gemi ekrani kapaninca yenilenir (_close_ship).
		_refresh_ship_pick()
		return

	# Tasarim modunda taslagin, izleme modunda kurulu usun tam kapasite dengesi.
	# Izlemede yalniz kurulu ve acik moduller; atim bilim etkisi dahil.
	var shown: Array = _dst().modules if design else here.modules.filter(
		func(m: Sim.StationModule) -> bool: return m.is_built() and m.enabled)
	var cap := _capacity_stats(shown)
	if not design:
		cap["reject"] = here.heat_capacity
	var battery_pct := 0
	if here.battery_capacity > 0:
		battery_pct = here.battery_charge * 100 / here.battery_capacity
	# Asteroitte golge yok: yorunge ortalamasi gunes uretiminin kendisi.
	var orbit_avg: int = cap["beam"] + (cap["solar"] if here.site_kind() != "leo"
		else cap["solar"] * Fixed.ORBIT_SUNLIT_TICKS / Fixed.ORBIT_TICKS)
	var power_cause := _power_cause(cap, orbit_avg, _shade_need(here, cap))
	var power_short: bool = power_cause != ""
	_power.text = "%s · ▮%%%d" % [_kw_pair(here.power_used, here.power_generated), battery_pct]
	_power.tooltip_text = "Şimdi tüketim / üretim · ▮ batarya doluluğu. Dokun: Güç ve Isı."
	_batt_bar.max_value = maxi(here.battery_capacity, 1)
	_batt_bar.value = here.battery_charge
	_batt_bar.tooltip_text = "batarya %%%d" % battery_pct
	_batt_row.visible = here.battery_capacity > 0
	var power_now_bad: bool = here.brownout or here.shade_dark or here.power_limited
	_power.add_theme_color_override("font_color", C_WARN if power_now_bad else (C_CAUTION if power_short and not design else (C_WARN if power_short else text)))
	var heat_ok: bool = cap["heat"] <= cap["reject"]
	_heat.text = "%s %s" % [_kw_pair(cap["heat"], cap["reject"]), SYM_OK if heat_ok else SYM_BAD]
	_heat.tooltip_text = "Tam kapasitede ısı üretimi / atımı." if design else \
		"Modüllerin tam kapasitede ısısı / radyatörlerin bugünkü atımı. Dokun: Güç ve Isı."
	var heat_now_bad: bool = here.overheat or here.heat_limited
	_heat.add_theme_color_override("font_color", C_OK if heat_ok and not heat_now_bad else (C_WARN if heat_now_bad or design else C_CAUTION))

	_work.text = _work_line(here)
	_work.tooltip_text = "%s çalışan robot · %s çalışan insan · %s bakımın sürekli meşgul ettiği pay · bekleyen inşaat. Dokun: Bakım." % [SYM_ROBOT, SYM_CREW, SYM_FIX]
	# Uyari rozetleri: [kisa yazi, agir mi, aciklama, gidilecek yer].
	var flags: Array = []
	var go_energy := _open_info.bind("enerji")
	if here.brownout:
		flags.append([SYM_POWER + " Karartma", true, "Üretim, modüllerin sabit tüketimini bile karşılamıyor: üretim modülleri duruyor.\n"
			+ "Güneş paneli ekle ya da bazı modülleri kapat.", go_energy])
	elif here.shade_dark:
		flags.append([SYM_POWER + " Karartma", true, "Gölgede batarya yetersiz kalıyor. Batarya ekle.", go_energy])
	if here.overheat:
		flags.append([SYM_HEAT + " Aşırı ısınma", true, "Radyatörler ısıyı atamıyor: modüller yavaşlıyor ya da duruyor.\n"
			+ "Radyatör ekle ya da bazı modülleri kapat.", go_energy])
	if here.power_limited and not here.shade_dark:
		flags.append([SYM_POWER + " Enerji az", true, ("Enerji yetmiyor: enerji kullanan bütün modüller aynı oranda yavaşladı, hiçbiri durmaz.\n"
			+ power_cause).strip_edges(), go_energy])
	if here.heat_limited:
		flags.append([SYM_HEAT + " Radyatör az", true, "Radyatörler yetmediği için modüller tam hızda çalışamıyor.", go_energy])
	if power_short and not here.power_limited and not here.brownout and not here.shade_dark:
		flags.append([SYM_POWER + " Tam yükte yetmez", false, "Bütün modüller aynı anda tam çalışırsa yörünge boyunca enerji yetmez "
			+ "(gölgede panel üretmez). Şimdilik sorun yok.\n" + power_cause, go_energy])
	if not heat_ok and not here.heat_limited:
		flags.append([SYM_HEAT + " Tam yükte fazla", false, "Bütün modüller aynı anda tam çalışırsa radyatörler ısıyı atamaz. "
			+ "Şimdilik sorun yok; büyürken radyatör ekle.", go_energy])
	var stalled := 0
	for m in here.modules:
		if m.state == Sim.ModuleState.STALLED:
			stalled += 1
	_refresh_stalled_line(here)
	if here.maint_need_pm() > Sim.MAINT_SHARE_MAX:
		flags.append([SYM_FIX + " Bakım yetişmiyor", true, "İş gücünün neredeyse tamamı bakımda: inşaat ve bilim çok yavaş. Robot ya da ekip ekle.", _open_maint])
	if here.crew > 0 and not here.crew_supplied:
		flags.append([SYM_CREW + " O₂/su yok", true, "Ekibe oksijen ya da su yetmiyor: ekip çalışmıyor. Su siparişi ver, elektroliz kur.",
			_open_info.bind("depo")])
	flags.append_array(_orbit_flags(here))
	_set_status_chips(flags)

	# Depolama: stok / kapasite. Tasarimda yeni kapasite okla gosterilir.
	for rid in _bar_rows.keys():
		var row: Array = _bar_rows[rid]
		var now_cap := here.capacity_of(rid)
		var new_cap := int(cap["storage"].get(rid, 0))
		var amount := here.amount_of(rid)
		var pb := row[1] as ProgressBar
		pb.max_value = maxi(now_cap, 1)
		pb.value = amount
		var txt := "%s  %s / %s" % [_res_name(rid), _fmt_short(amount, rid), _fmt_short(now_cap, rid)]
		if design and new_cap != now_cap:
			txt += " → " + _fmt_short(new_cap, rid)
		(row[0] as Label).text = txt
		# Hic deposu olmayan kaynak (Safak'ta regolit, asteroitte itki yakiti...)
		# yer kaplamasin.
		(row[0] as Label).get_parent().visible = now_cap > 0 or new_cap > 0 or amount > 0

	_fps.text = "%d fps · %d modül" % [Engine.get_frames_per_second(), here.modules.size()]
	if design:
		_refresh_design_bar()
	else:
		_refresh_supply()
		_refresh_inspector()
	_refresh_ship_pick()


func _refresh_design_bar() -> void:
	var c := _change_counts()
	var bill := _design_added_bill()
	var busy := _rearrange_job != null
	var asking := _rearrange_asking
	var re := _rearranged()
	var moved := (_draft_diff()[3] as Array).size() if re else 0
	_design_tag.text = "+%d  −%d" % [c.x, c.y] + ("" if moved == 0 else "  ⇄%d" % moved)
	_design_tag.add_theme_color_override("font_color",
		Color(0.91, 0.93, 0.96) if c.x + c.y + moved > 0 else C_DIM)
	# Yeniden duzenle: taslakta degisiklik varsa dugme yok; plan cikarilirken
	# ve duzenlenmis taslakta palet yok (yalniz kabul ya da vazgec).
	_rearrange_button.visible = _ops.is_empty() and not busy and not asking and st().modules.size() > 2
	_rearrange_row.visible = busy
	_rearrange_opts.visible = asking
	_rearrange_note.visible = re and not busy
	_palette.visible = not busy and not re and not asking
	_auto_check.visible = not busy and not re and not asking
	_accept_button.disabled = busy or asking
	if re:
		var gone := _removed_split()
		_rearrange_note.text = "⇄ %d modül yeni yerine kaydı (sarı)%s%s%s. Bu taslağa modül eklenip çıkarılamaz: kabul et (✓) ya da vazgeç (✗)." % [
			moved, "" if int(gone[1]) == 0 else ", %d küçük modül sökülüyor (%s)" % [gone[1], gone[2]],
			"" if int(gone[0]) == 0 else ", %d omurga / koridor sökülüyor" % gone[0],
			"" if c.x == 0 else ", %d yeni omurga kurulacak" % c.x]
	var price := st().blocks_value(bill)
	var short := _blocks_short(bill)
	_design_bill.text = "Fatura " + ("—" if short == "" else short) \
		+ ("" if price <= 0 else " · ~%s" % _money_short(price))
	_design_bill.tooltip_text = "Eklenen modüllerin yapı taşı faturası: %s%s" % [
		"—" if bill.is_empty() else _items_text(bill), "" if price <= 0 else " · bugünkü fiyatı ~%s ₢" % _short(price)]
	# Bos taslakta ("Fatura —") yazi gizlenir: dar ekranda "Yeniden düzenle"
	# dugmesinin yaninda harf harf alt alta kiriliyor, cubugu uzatiyordu.
	_design_bill.visible = not _rearrange_button.visible
	_undo_button.disabled = _undo.is_empty() or busy or asking
	_redo_button.disabled = _redo.is_empty() or busy or asking


## Taslakta sokulen moduller: [dolgu parca sayisi, oteki (kucuk) modul sayisi,
## otekilerin tur dokumu "40 Ambar, 22 Güneş Paneli, ..."]. Dokum en cok
## SMALL_KINDS_SHOWN tur sayar (coktan aza), kalani "ve N tür daha".
const SMALL_KINDS_SHOWN := 5
func _removed_split() -> Array:
	var fillers := 0
	var by := {}
	var n := 0
	for m: Sim.StationModule in _draft_diff()[1]:
		if content.get_module(m.def_id).filler:
			fillers += 1
		else:
			by[m.def_id] = int(by.get(m.def_id, 0)) + 1
			n += 1
	var kinds: Array = by.keys()
	kinds.sort_custom(func(a: String, b: String) -> bool:
		return int(by[a]) > int(by[b]) if by[a] != by[b] else content.module_order.find(a) < content.module_order.find(b))
	var parts: Array[String] = []
	for i in mini(kinds.size(), SMALL_KINDS_SHOWN):
		parts.append("%d %s" % [by[kinds[i]], content.get_module(kinds[i]).short_name])
	if kinds.size() > SMALL_KINDS_SHOWN:
		parts.append("ve %d tür daha" % (kinds.size() - SMALL_KINDS_SHOWN))
	return [fillers, n, ", ".join(parts)]


# ------------------------------------------------------- yeniden duzenleme ---

## Plan karelere bolunur: kare basina en cok bu kadar ms (en az bir modul).
## Buyuk uste tek modulun yer aramasi bundan uzun surebilir; o karede oyun
## takilir ama cubuk ilerler. Plan surerken ekranda yalniz ilerleme cubugu
## oynar: kare hizi 12-15'e inse de surenin cogu plana gitsin (24 iken telefonda
## karenin ucte ikisi cizime gidiyordu).
const REARRANGE_SLICE_MS := 60


## "Yeniden düzenle" dugmesi (Akin, 2026-12-29): sokulebilecek kucuk modul
## varsa once secenek satiri acilir ("Küçük modülleri sök (N)" isaretli gelir;
## Basla / Vazgec). Yoksa sorulacak bir sey yoktur: plan hemen baslar.
func _ask_rearrange() -> void:
	if not design or not _ops.is_empty() or _rearrange_job != null or _rearrange_asking:
		return
	var n := _dst().droppable_small().size()
	if n == 0:
		_start_rearrange()
		return
	_close_group_menu()
	_rearrange_asking = true
	_rearrange_drop.text = "Küçük modülleri sök (%d)" % n
	_rearrange_drop.set_pressed_no_signal(true)
	_layout_key = ""
	_refresh_design_bar()


func _begin_rearrange() -> void:
	if not _rearrange_asking:
		return
	_rearrange_asking = false
	_start_rearrange(_rearrange_drop.button_pressed)


func _dismiss_rearrange() -> void:
	if not _rearrange_asking:
		return
	_rearrange_asking = false
	_layout_key = ""
	_refresh_design_bar()


## Taslagin kopyasinda plan cikarilmaya baslar. Taslak ve gercek kosu plan
## bitene kadar degismez. drop_small: kucuk moduller plana girmez (sokulur).
func _start_rearrange(drop_small := false) -> void:
	if not design or not _ops.is_empty() or _rearrange_job != null:
		return
	_close_group_menu()
	_rearrange_asking = false
	_rearrange_t0 = Time.get_ticks_msec()
	_rearrange_job = Rearrange.begin(_dst(), true, drop_small)
	_rearrange_bar.value = 0.0
	_rearrange_label.text = "Yeniden düzenleniyor… 0 / %d" % _rearrange_job.total
	_layout_key = ""
	_refresh_design_bar()


func _stop_rearrange() -> void:
	if _rearrange_job == null and not _rearrange_asking:
		return
	_rearrange_job = null
	_rearrange_asking = false
	_layout_key = ""
	_refresh_design_bar()


## Buyuk uste bir sey sokuldu ya da us yeniden duzenlendi: sahne yenisini
## arkada hazirlarken (eski goruntu ekranda, BaseView sessiz yenileme) bildirimin
## ustunde ilerleme yazar. Sokulen modulun bir iki saniye daha gorunmesinin
## nedeni budur.
func _rebuild_tick() -> void:
	var on := view.rebuilding()
	if on:
		_rebuild_note.text = "⇄ Üs yeniden kuruluyor… %%%d" % int(view.merge_progress() * 100.0)
	if _rebuild_note.visible != on:
		_rebuild_note.visible = on


func _rearrange_tick() -> void:
	if not design or _draft == null:
		_rearrange_job = null      # tasarim baska yoldan kapandi (yukleme, yeni oyun)
		return
	var job := _rearrange_job
	var until := Time.get_ticks_msec() + REARRANGE_SLICE_MS
	var more := true
	while more and Time.get_ticks_msec() < until:
		more = job.step()
	_rearrange_bar.value = job.placed() * 100.0 / maxi(job.total, 1)
	_rearrange_label.text = "Yeniden düzenleniyor… %d / %d" % [job.placed(), job.total]
	if not more:
		_finish_rearrange()


## Plan bitti: bir sey degistiriyorsa taslaga TEK eylem olarak girer (kurallari
## Sim yeniden denetler); degistirmiyorsa ya da cikmadiysa taslak oldugu gibi kalir.
func _finish_rearrange() -> void:
	var job := _rearrange_job
	_rearrange_job = null
	_layout_key = ""
	telemetry.part("tasarim:duzenle", float(Time.get_ticks_msec() - _rearrange_t0))
	if job.failed != "":
		var d := content.get_module(job.failed)
		_toast_msg("Yeniden düzenlenemedi", "%s için uygun yer bulunamadı. Üs olduğu gibi kaldı." % (
			d.short_name if d != null else job.failed))
	elif not job.changes():
		_toast_msg("Üs zaten derli toplu", "Yeniden düzenleme hiçbir modülün yerini değiştirmiyor.")
	elif not _push_change([_at(_rearrange_op(job))]):
		_toast_msg("Yeniden düzenlenemedi", "Yeni yerleşim kurallara uymadı. Üs olduğu gibi kaldı.")
	else:
		_toast_msg("⇄ Yeniden düzenlendi", "%d modül yeni yerinde (sarı)%s. Kabul et (✓) ya da vazgeç (✗)." % [
			job.moved, "" if job.dropped_n == 0 else ", %d küçük modül sökülecek" % job.dropped_n])
	_refresh_design_bar()


## Planin eylemi. Kucuk modul sokulmuyorsa isaret hic yazilmaz (eski kayit ve
## tekrar oynatmayla ayni eylem).
func _rearrange_op(job: Rearrange) -> Dictionary:
	var op := { "type": "rearrange", "steps": job.steps }
	if job.dropped_n > 0:
		op["drop_small"] = true
	return op


func _refresh_supply() -> void:
	# Fatura ve eksik yan yana durur: oyuncunun neyi neden ismarladigini
	# gormek icin baska bir ekrana gitmesi gerekmez.
	var outpost := _focus != 0
	_order_row.visible = not outpost
	_auto_row.visible = not outpost
	_auto_head.visible = not outpost
	_auto_comp_button.text = "Bileşen " + ("✓" if st().auto_comp_buy else "✗")
	_auto_water_button.text = "Su " + ("✓" if st().auto_water else "✗")
	# Kendiliginden ismarlananin dugmesi gorunmez.
	_hud_order_button.visible = not st().comp_auto_buys()
	_hud_water_button.visible = not st().water_auto_buys()
	_hud_order_row.visible = not outpost and (_hud_order_button.visible or _hud_water_button.visible)
	var bill := st().pending_bill()
	var short := st().shortfall()
	var parts: Array[String] = []
	for rid in content.block_order:
		var r := content.get_resource(rid)
		var missing := int(short.get(rid, 0))
		parts.append("%s %s/%s%s" % [
			BLOCK_SYMBOLS.get(rid, r.display_name), _short(st().amount_of(rid)), _short(int(bill.get(rid, 0))),
			"" if missing <= 0 else " (−%s)" % _short(missing)])
	_bill.text = "  ·  ".join(parts)
	_bill.tooltip_text = "Depodaki / bekleyen inşaatların istediği yapı taşı; (−n) stokta ve yolda olmayan eksik.\n" \
		+ "▦ yapı elemanı · ❂ mekanizma · ⌁ elektronik"

	var wait := _comp_wait_text(st())
	var fwait := _fluid_wait_text(st())
	if fwait != "":
		wait = fwait if wait == "" else wait + "\n" + fwait
	if not outpost:
		wait = _mine_short_text()
	_comp_wait_line.visible = wait != ""
	_comp_wait_line.text = wait
	if outpost:
		_return_button.visible = false
		_orders_label.text = _outpost_line()
		_orders_label.tooltip_text = "Malzeme Şafak'tan gelir. %s burada / iskele · %s yolda olan gemi." % [SYM_DOCK, SYM_SHIP]
		return
	var caps := _plan_block_orders()
	var cost := _plan_cost(caps, _block_supplier()) if not caps.is_empty() else -1
	var hud_order := ""
	if caps.is_empty():
		_order_button.text = "%s Sipariş" % BLOCK_SYMBOLS["struct"]
		_order_button.disabled = true
		_order_button.tooltip_text = "Eksik malzeme yok ya da depoda yer kalmadı."
	else:
		# Kac kapsul gerektigi dugmede yazar: agir yapi elemaninin bedeli oradan okunur.
		var n := "" if caps.size() == 1 else " · " + _trips_text(caps.size(), _block_supplier())
		_order_button.text = "%s Sipariş%s · %s" % [BLOCK_SYMBOLS["struct"], n, _money_short(cost)]
		hud_order = "%s %s" % [BLOCK_SYMBOLS["struct"], _money_short(cost)]
		_order_button.disabled = cost > sim.spendable()
		_order_button.tooltip_text = _order_tooltip(_plan_items(caps), cost, _block_supplier(), caps.size())

	var water := _plan_water_order()
	var water_from := _supplier_for(["water"])
	var water_cost := sim.order_cost(water_from, water) if not water.is_empty() else -1
	if water.is_empty():
		_water_button.text = "H₂O Sipariş"
		_water_button.disabled = true
		_water_button.tooltip_text = "Su deposunda yer yok — önce su tankı kur."
	else:
		_water_button.text = "H₂O %s · %s%s" % [
			_fmt_short(int(water["water"]), "water"), _money_short(water_cost),
			"" if water_from == content.supplier_order[0] else " · " + content.get_supplier(water_from).display_name]
		_water_button.disabled = water_cost > sim.spendable()
		_water_button.tooltip_text = _order_tooltip(water, water_cost, water_from)

	_refresh_fuel_button()
	for pair in [[_order_button, _hud_order_button], [_water_button, _hud_water_button]]:
		var src: Button = pair[0]
		var dst: Button = pair[1]
		# Kutuda yer dar: miktar ipucunda, dugmede yalniz sembol ve bedel.
		dst.text = src.text if src.disabled else src.text.get_slice(" ", 0) + " " + src.text.get_slice(" · ", 1)
		if src == _order_button and not src.disabled:
			dst.text = hud_order
		dst.disabled = src.disabled
		dst.tooltip_text = src.tooltip_text

	var in_transit := 0
	var docking := 0
	var berthed := 0
	for o in st().orders:
		if o.state == Sim.OrderState.BERTHED:
			berthed += 1
		elif o.state == Sim.OrderState.DOCKING:
			docking += 1
		else:
			in_transit += 1
	var line := "%s %d yolda · %s%s %d/%d dokta" % [SYM_SHIP,
		in_transit, "" if docking == 0 else "%d yanaşıyor · " % docking, SYM_DOCK, berthed, st().berth_total()]
	if st().port_locked:
		line += "  ·  %s liman kilitli" % SYM_WARN
	var awaiting := st().awaiting_count()
	if awaiting > 0:
		line += "  ·  %s%d %s malzeme" % [SYM_BUILD, awaiting, SYM_WAIT]
	_orders_label.text = line
	_orders_label.tooltip_text = "Siparişler: Dünya'dan yolda olan · iskeleye yanaşan · dokta boşaltılan / iskele sayısı.\n" \
		+ "Liman kilitli: depo dolu, kargo inemiyor. ⚒n ◷: malzeme bekleyen modül."

	var stuck := st().stuck_order()
	_return_button.visible = stuck != null
	if stuck != null:
		_return_button.text = "Kargoyu iade et — %s ₢ geri" % _short(st().return_refund(stuck.id))
		_return_button.tooltip_text = "Depoda yer yok, kargo dokta bekliyor ve iskeleyi tutuyor.
" 			+ "İade edilirse inmemiş malın yarısı geri gelir, kargo ücreti yanar."


# ---------------------------------------------------------------- tedarik ---

func _on_order_pressed() -> void:
	# Her kapsul ayri sipariştir; iskeleye sirayla yanasirlar.
	for c in _plan_block_orders():
		if not _do({ "type": "order", "supplier": _block_supplier(), "items": c }):
			break


## Limani kilitleyen kargoyu iade eder (onayla). Inmemis malin yarisi geri
## gelir; iskele bosalir, satis modulu yeniden yanasabilir.
func _on_return_pressed() -> void:
	var o := sim.stuck_order()
	if o == null:
		return
	var parts: Array[String] = []
	for rid in o.items.keys():
		if int(o.items[rid]) > 0:
			parts.append("%s %s" % [_fmt(int(o.items[rid]), String(rid)), _res_name(String(rid))])
	var refund := sim.return_refund(o.id)
	_ask("Kargo iadesi",
		"İade edilirse %s ₢ geri gelir." % _exact(refund),
		"İade et", _return_order.bind(o.id),
		"Dokta %s bekliyor; depoda yer olmadığı için liman kilitli.\n" % ", ".join(parts)
			+ "İade edilirse malın yarısı geri ödenir, kargo ücreti yanar.\n"
			+ "Alternatif: depoyu boşalt ya da yer açılmasını bekle.")


func _return_order(order_id: int) -> void:
	_do({ "type": "return_order", "order": order_id })


func _on_water_pressed() -> void:
	var items := _plan_water_order()
	if items.is_empty():
		return
	_do({ "type": "order", "supplier": _supplier_for(["water"]), "items": items })


## Hazir yakit dugmesi kontrol modulu, kriyojenik tank ve ikmal kolunun
## incelemesinde durur; metni (miktar, bedel) her karede guncellenir.
func _refresh_fuel_button() -> void:
	if _fuel_button == null or not is_instance_valid(_fuel_button):
		return
	var fuel := _plan_fuel_order()
	var fuel_cost := sim.order_cost(_supplier_for(["propellant"]), fuel) if not fuel.is_empty() else -1
	if fuel.is_empty():
		_fuel_button.text = "Hazır Yakıt Siparişi"
		_fuel_button.disabled = true
		_fuel_button.tooltip_text = "Yakıt deposunda yer yok — önce kriyojenik tank kur."
	else:
		_fuel_button.text = "Hazır Yakıt %s — %s ₢" % [
			_fmt(int(fuel["propellant"]), "propellant"), _short(fuel_cost)]
		_fuel_button.disabled = fuel_cost > sim.spendable()
		_fuel_button.tooltip_text = "Elektrolize gerek kalmadan hazır yakıt. Kilogramı pahalı ve kargo hacmi üç kat — zincir kurmak uzun vadede ucuzdur."


func _fuel_module(def_id: String) -> bool:
	return def_id == "fuel_depot" or int(content.get_module(def_id).storage.get("propellant", 0)) > 0


func _on_fuel_pressed() -> void:
	var items := _plan_fuel_order()
	if items.is_empty():
		return
	_do({ "type": "order", "supplier": _supplier_for(["propellant"]), "items": items })


func _on_speed_selected(index: int) -> void:
	if design:
		return    # tasarim modunda oyun durur; hiz cikista geri gelir
	# Siradaki tick'e dogru yol alinmis kesir hiz degisiminde ve duraklamada
	# korunur: yoksa ara degerlenen Dunya bir tick'lik geri sicrardi.
	var frac := _tick_fraction()
	_skip_until = 0
	_speed = index
	if index > 0:
		_speed_resume = index
	var rate: float = TICK_RATES[_speed]
	if rate > 0:
		_last_tick_usec = maxi(1, Time.get_ticks_usec() - roundi(frac * 1000000.0 / rate))
	else:
		_held_fraction = frac


## Siradaki tick'e kadar gecen surenin kesri (0..1). Yalnizca gorsel ara
## degerleme icindir; simulasyon tick'leri bundan etkilenmez.
func _tick_fraction() -> float:
	var rate: float = TICK_RATES[_speed]
	if rate == 0 or _last_tick_usec == 0:
		return _held_fraction
	return clampf((Time.get_ticks_usec() - _last_tick_usec) * rate / 1000000.0, 0.0, 1.0)


# ----------------------------------------------------------------- harita ---

## Harita alt cubugu: secili dugumun bilgisi, eylem dugmesi, istasyona donus.
func _build_map_bar() -> Control:
	_map_bar = _panel()
	_map_bar.visible = false
	var vb := _vbox(8)
	_map_bar.add_child(_margin(vb, 20, 14))
	_map_title = _label(FONT_BASE)
	_map_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var trow := _with_help(_map_title, "", func() -> String: return _map_help)
	_map_help_btn = trow.get_child(1)
	(_map_help_btn as Button).pressed.connect(func() -> void: _help_title.text = _map_title.text; _help_title.visible = true)
	vb.add_child(trow)
	_spec = Control.new()
	_spec.custom_minimum_size = Vector2(0, 22)
	_spec.visible = false
	_spec.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spec.draw.connect(_draw_spec)
	vb.add_child(_spec)
	_map_text = _label(FONT_SMALL, C_DIM)
	_map_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_map_text)
	_strip_title = _label(FONT_SMALL, C_TEXT)
	_strip_title.text = ""
	_strip_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART    # dar ekranda paneli tasirmasin
	_strip_title.visible = false
	vb.add_child(_strip_title)
	_strip = Control.new()
	_strip.custom_minimum_size = Vector2(0, 74)
	_strip.visible = false
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.draw.connect(_draw_strip)
	vb.add_child(_strip)
	_map_extra = _vbox(6)
	vb.add_child(_map_extra)
	var row := _hbox(10)
	vb.add_child(row)
	row.add_child(_button("◂ İstasyon", _close_map))
	_map_action = _button("", _on_map_action)
	_map_action.theme_type_variation = "PrimaryButton"
	_map_action.size_flags_stretch_ratio = 1.6
	row.add_child(_map_action)
	return _map_bar

func _open_map() -> void:
	if design or map_open:
		return
	_close_ship()
	_close_science()
	_close_inspector()
	map_open = true
	_map_key = ""
	_map_opens += 1
	telemetry.stage_begin("harita", { "kacinci": _map_opens })
	_map.epoch_jd = Ephem.jd_of(_start_date())
	_map.visible = true
	telemetry.stage("harita", "kur")
	_map_zoom_bar.visible = true
	_map_bar_top = -1.0
	_map_frames = 0
	_map_seen = ""
	_stats_box.visible = false
	view.visible = false
	_view_bar.visible = false
	_map_bar.visible = true
	_refresh_map()
	telemetry.stage("harita", "yenile")
	_trace_frames("harita", 5)
	_map_warm_begin()


func _close_map() -> void:
	if not map_open:
		return
	_map_warm_end(false)
	map_open = false
	_map.visible = false
	_map_zoom_bar.visible = false
	_stats_box.visible = true
	view.visible = true
	_view_bar.visible = true
	_map_bar.visible = false


## Modulun kurulabildigi yerler: "asteroitte", "güç üssünde", "alçak yörüngede ve asteroitte".
func _sites_text(d: ContentDb.ModuleDef) -> String:
	var parts: Array[String] = []
	for e in [["leo", "alçak yörüngede"], ["nea", "asteroitte"], ["power", "güç üssünde"]]:
		if d.allowed_at(String(e[0])):
			parts.append(String(e[1]))
	return " ve ".join(parts)


## Istasyona dokunmak onun izgarasini acar (D11); tedarikciye dokunmak secer.
func _on_map_node(id: String) -> void:
	if id == "station":
		_set_focus(0)
		_close_map()
		return
	# Asteroit istasyonu: ilk dokunus secer (takvim, bilgi), ikincisi girer.
	var o := sim.outpost_at(id)
	if o != null and _map_selected == id:
		_set_focus(o.station_id)
		_close_map()
		return
	_map_selected = id
	_map_key = ""
	_refresh_map()


## "open" | "window" (pencere acik, yatirim bekliyor) | "locked" (pencere kapali)
func _supplier_state(sid: String) -> String:
	if sim.is_supplier_open(sid):
		return "open"
	return "window" if sim.invest_cost(sid) >= 0 else "locked"


func _supplier_sub(sid: String) -> String:
	match _supplier_state(sid):
		"open":
			return "hat açık"
		"window":
			return "yatırım: %s ₢" % _short(sim.invest_cost(sid))
		_:
			var s := content.get_supplier(sid)
			return "pencere %s sonra" % _span_text(s.opens_tick - sim.tick)


## "2 g 05 sa", "3 sa 20 dk", "45 dk" — kalan sureyi kisa yazar.
func _span_text(ticks: int) -> String:
	ticks = maxi(ticks, 0)
	if ticks >= 1440:
		return "%d g %02d sa" % [ticks / 1440, (ticks % 1440) / 60]
	if ticks >= 60:
		return "%d sa %02d dk" % [ticks / 60, ticks % 60]
	return "%d dk" % ticks


func _km_s(m_s: int) -> String:
	return "%d,%d km/s" % [m_s / 1000, (m_s % 1000) / 100]


## Yakinlik seviyeleri: oyunun basindan hepsi acik (Dunya, Dunya ve Ay,
## asteroit kusagi, Gunes sistemi). Kapali hatlar ve bulunmamis adaylar
## soluk ya da hic cizilmez.
func _map_levels() -> Array:
	return [MapView.Level.EARTH, MapView.Level.MOON, MapView.Level.BELT, MapView.Level.SYSTEM]


## Seviye acik degilse ondan kucuk en yakin acik seviye.
func _map_fit_level() -> int:
	var levels := _map_levels()
	var best: int = levels[0]
	for l in levels:
		if int(l) <= _map_level:
			best = int(l)
	return best


## dir +1 uzaklasir, -1 yakinlasir (komsu seviyeye hemen gecer).
func _map_zoom(dir: int) -> void:
	var levels := _map_levels()
	var i := clampi(levels.find(_map_fit_level()) + dir, 0, levels.size() - 1)
	_map_level = int(levels[i])
	_map_key = ""
	_refresh_map()


## Haritanin solunda dikey yakinlik cubugu: ustu yakin (+), alti uzak (−);
## dort seviyede durur. Teker ve iki parmak ara kademelerde de durur.
func _build_map_zoom_bar() -> void:
	var panel := _panel()
	panel.visible = false
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	panel.position = Vector2(16, 80)
	_ui.add_child(panel)
	_map_zoom_bar = panel
	var box := _vbox(6)
	panel.add_child(_margin(box, 6, 10))
	var plus := _label(FONT_TITLE, C_TEXT)
	plus.text = "+"
	plus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(plus)
	_map_slider = VSlider.new()
	_map_slider.custom_minimum_size = Vector2(TOUCH_HEIGHT, 320)
	_map_slider.step = 0.01
	_map_slider.tick_count = 2
	_map_slider.ticks_on_borders = true
	_map_slider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# Kalin ray, turuncu dolu kisim ve iri tutamak: fark edilsin.
	var rail := StyleBoxFlat.new()
	rail.bg_color = Color(1, 1, 1, 0.14)
	rail.set_corner_radius_all(6)
	rail.content_margin_left = 6
	rail.content_margin_right = 6
	_map_slider.add_theme_stylebox_override("slider", rail)
	var fill := rail.duplicate() as StyleBoxFlat
	fill.bg_color = Color(C_ACCENT, 0.55)
	_map_slider.add_theme_stylebox_override("grabber_area", fill)
	_map_slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	var img := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	for y in 40:
		for x in 40:
			var d := Vector2(x - 19.5, y - 19.5).length()
			img.set_pixel(x, y, Color(C_ACCENT, clampf(19.5 - d, 0.0, 1.0)) if d > 15.0 else Color(1, 1, 1, clampf(19.5 - d, 0.0, 1.0)))
	var knob := ImageTexture.create_from_image(img)
	_map_slider.add_theme_icon_override("grabber", knob)
	_map_slider.add_theme_icon_override("grabber_highlight", knob)
	_map_slider.tooltip_text = "Yakınlık: Dünya · Dünya ve Ay · asteroit kuşağı · Güneş sistemi"
	_map_slider.value_changed.connect(_on_map_slider)
	_map_slider.drag_started.connect(func() -> void: _map_slider_drag = true)
	_map_slider.drag_ended.connect(func(_changed: bool) -> void:
		_map_slider_drag = false
		_on_map_slider(_map_slider.value))
	box.add_child(_map_slider)
	var minus := _label(FONT_TITLE, C_TEXT)
	minus.text = "−"
	minus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(minus)


func _on_map_slider(v: float) -> void:
	if _map_slider_sync or _map_slider_drag:
		return
	var n := _map.levels.size()
	var i := (n - 1) - roundi(v)
	_map_slider_sync = true
	_map_slider.value = n - 1 - i
	_map_slider_sync = false
	_map.go_level_index(i)


func _on_map_zoom_changed(z: float) -> void:
	if _map_slider == null or _map_slider_drag:
		return
	_map_slider_sync = true
	_map_slider.max_value = maxf(_map.levels.size() - 1, 0.01)
	_map_slider.tick_count = _map.levels.size()
	_map_slider.value = (_map.levels.size() - 1) - z
	_map_slider_sync = false


func _on_map_level_changed(l: int) -> void:
	_map_level = l
	_map_key = ""
	_refresh_map()


## K: haritada seviyenin merkezine (istasyon ya da Gunes), istasyonda kuzeye.
func _on_compass() -> void:
	if map_open:
		_map.center_home()
	else:
		view.reset_north()


## Secim degisince ya da panel uzayinca: secili dugum panelin altinda kaldiysa
## harita yalniz o kadar kayar. Harita alani panelle degismez.
func _map_keep_visible() -> void:
	if not map_open:
		return
	_map.set_clock(sim.tick + _tick_fraction(), _flow_mode())
	if _strip.visible and sim.tick != _strip_tick:
		var st := content.get_target(_strip_target)
		if st != null:
			_strip_tick = sim.tick
			_strip_title.text = _window_text(st)
			_strip.queue_redraw()
	if _map_bar_top < 0.0:
		_map_frames += 1
		if _map_frames >= 3:
			_map_key = ""
			_refresh_map()
	if _map_selected == "" or not _map_bar.is_visible_in_tree():
		return
	var top := _map_bar.get_global_rect().position.y
	var sel := "earth" if _map_selected == content.supplier_order[0] else _map_selected
	var key := "%s|%d" % [sel, roundi(top)]
	if key == _map_seen:
		return
	_map_seen = key
	_map.ensure_visible(sel, top)


const MONTHS := MapView.MONTHS

## Oyun tarihi: "12 Mart 2030" (baslangic tarihi + gecen gunler).
func _game_date() -> String:
	return _date_of(sim.tick)


func _on_moon_contract() -> void:
	var cost := sim.invest_cost("moon")
	if cost < 0:
		return
	_ask("Ay kontratı yapılsın mı?",
		"Tek seferlik %s ₢ · Ay'dan ucuz su." % _exact(cost),
		"Kontrat yap", _invest.bind("moon"), "Kontrat yapılınca Ay'dan ucuz su alınır.")


## Harita durumu ve alt cubuk. Yalnizca bir sey degistiyse yeniden cizer.
func _refresh_map() -> void:
	var home := content.supplier_order[0]
	var nodes := {}
	var edges: Array = []
	_map.set_levels(_map_levels())
	_map_level = _map_fit_level()
	if _map_level != _map.level:
		_map.set_level(_map_level)
	_map.set_clock(sim.tick + _tick_fraction(), _flow_mode())
	# Harita alani panelin ILK yuksekligiyle sabitlenir: panel buyuyup kuculunce
	# harita kaymaz (gerekirse yalniz secili dugum icin kayar).
	var vr := Rect2(Vector2(0, 16), _map.size - Vector2(0, 16))
	if _map_bar_top < 0.0 and _map_frames >= 3 and _map_bar.is_visible_in_tree() and _map_bar.size.y > 0.0:
		_map_bar_top = _map_bar.get_global_rect().position.y
	elif _map_bar_top < 0.0 and _map_bar.size.y > 0.0:
		vr.end.y = minf(vr.end.y, _map_bar.get_global_rect().position.y - 8.0)
	if _map_bar_top > 0.0:
		vr.end.y = minf(vr.end.y, _map_bar_top - 8.0)
	if _speed_tools != null:
		vr.end.x = minf(vr.end.x, _speed_tools.get_global_rect().position.x - 8.0)
	if _map_zoom_bar != null:
		var bw := maxf(_map_zoom_bar.size.x, TOUCH_HEIGHT + 20.0)
		vr.size.x -= maxf(16.0 + bw + 8.0 - vr.position.x, 0.0)
		vr.position.x = maxf(vr.position.x, 16.0 + bw + 8.0)
		# Cubuk harita alaninin solunda, dikeyde ortada; alana sigacak boyda.
		var sh := clampf(vr.size.y - 150.0, 100.0, 420.0)
		_map_slider.custom_minimum_size.y = sh
		_map_zoom_bar.size = Vector2.ZERO
		_map_zoom_bar.position = Vector2(16.0, vr.position.y + maxf((vr.size.y - sh - 130.0) * 0.5, 0.0))
	_map.set_view_rect(vr)
	nodes["station"] = { "label": content.scenario.station_name, "sub": "alçak yörünge", "state": "home" }
	for sid in content.supplier_order:
		if content.is_freighter(sid):
			continue
		# Kapali hat da gorunur (soluk); kontrati alt cubuktaki dugmeyle yapilir.
		var s := content.get_supplier(sid)
		var key := "earth" if sid == home else sid
		nodes[key] = { "label": s.display_name, "sub": "" if sid == home else _supplier_sub(sid),
			"state": _supplier_state(sid) }
		edges.append({ "a": "station", "b": key, "state": _supplier_state(sid),
			"label": "Δv %s · %s" % [_km_s(s.delta_v), _span_text(s.transit_ticks)] })
	var all_targets := content.nea_targets()
	for t in sim.visible_targets():
		var target: ContentDb.NeaTarget = t
		var o := sim.outpost_at(target.id)
		var green := target.is_green(sim.tick)
		var sub := ""
		var anomaly := content.anomaly_at(target.id)
		if o != null:
			sub = "asteroit istasyonu"
		elif anomaly != null and not sim.anomaly_solved(anomaly.id):
			sub = "anomali: %s" % anomaly.name.to_lower()
		elif green:
			sub = "pencere açık · %s" % _span_text(target.green_left(sim.tick))
		else:
			sub = "pencereye %s" % _span_text(target.ticks_to_green(sim.tick))
		# slot = adayin degismeyen sirasi: haritadaki yorungesi bundan turer.
		nodes[target.id] = { "label": target.name, "sub": sub, "kind": "nea", "slot": all_targets.find(target),
			"state": "home" if o != null else ("open" if green else "locked") }
		edges.append({ "a": "station", "b": target.id, "label": "",
			"state": "open" if o != null else ("window" if green else "locked") })
	# Guc ussu yerleri (Gunes Kusagi): Dunya ve Ay gorunumunde, Dunya'nin cevresinde.
	for t in sim.visible_power_sites():
		var site: ContentDb.NeaTarget = t
		var po := sim.outpost_at(site.id)
		nodes[site.id] = { "label": site.name, "sub": "güç üssü" if po != null else site.sub, "kind": "power",
			"km": site.view_km, "state": "home" if po != null else "open" }
		edges.append({ "a": "station", "b": site.id, "state": "open" if po != null else "window",
			"label": "Δv %s · %s" % [_km_s(site.dv_min), _span_text(site.transit_eco)] })
	var slots := {}
	for sh in sim.ships:
		nodes["ship:%d" % sh.id] = _ship_node(sh, slots)
	var sel_key := "earth" if _map_selected == home else _map_selected
	if sel_key != "" and not nodes.has(sel_key):
		_map_selected = ""
		sel_key = ""
	var key := "%s|%s|%d|%d|%d|%d|%s|%d" % [str(nodes), sel_key, sim.credits, _map_level,
		sim.visible_targets().size(), sim.invest_cost("moon"), sim.asteroid_search_blocker(), sim.tick / 60]
	if key == _map_key:
		return
	_map_key = key
	_map.set_state(nodes, edges, sel_key)

	_map_action.visible = false
	_strip.visible = false
	_strip_title.visible = false
	_spec.visible = false
	_map_help = ""
	var acts: Array = []
	if _map_selected.begins_with("ship:"):
		_map_ship(int(_map_selected.substr(5)), acts)
	elif content.get_target(_map_selected) != null:
		_map_target(content.get_target(_map_selected), acts)
	elif _map_selected == "" or content.get_supplier(_map_selected) == null:
		_map_title.text = "Harita · %s · %s" % [MapView.LEVEL_NAMES[_map_level],
			("bugün, " + MapView.real_date_text()) if _map.showing_real_date() else _game_date()]
		_map_text.text = _map_level_short()
		_map_help = _map_level_text()
	else:
		_map_supplier()
		if _map_selected == home:
			_map_licenses(acts)
	if _map_selected == "" or _map_selected == home:
		var cost := sim.invest_cost("moon")
		if not sim.is_supplier_open("moon") and cost >= 0:
			acts.append({ "text": "Ay kontratı — %s ₢" % _short(cost), "call": _on_moon_contract,
				"primary": cost <= sim.spendable() })
		if not sim.asteroids_known() and sim.asteroid_search_blocker() != "research":
			acts.append({ "text": "Asteroit taraması ▸", "call": _open_science_tab.bind("K"),
				"primary": sim.asteroid_search_blocker() != "" })
	_map_help_btn.visible = _map_help != ""
	_set_map_actions(acts)


## Secimsiz haritanin tek satiri: kredi ve ne yapilacagi.
func _map_level_short() -> String:
	var credits := "%s ₢" % _short(sim.credits)
	match _map_level:
		MapView.Level.EARTH:
			var t := "%s · istasyona dokun, gir" % credits
			if not sim.is_supplier_open("moon") and sim.invest_cost("moon") < 0:
				t += " · Ay %s %s" % [SYM_WAIT, _span_text(content.get_supplier("moon").opens_tick - sim.tick)]
			return t
		MapView.Level.MOON:
			return "%s · simgelere dokun" % credits
		MapView.Level.BELT:
			return "%s · asteroit adayına dokun" % credits
	return credits


## Secimsiz haritanin uzun aciklamasi ("?"): seviyeye gore.
func _map_level_text() -> String:
	var name := content.scenario.station_name
	var credits := "Kredi %s ₢." % _short(sim.credits)
	match _map_level:
		MapView.Level.EARTH:
			var t := "%s alçak yörüngede Dünya'nın çevresinde döner (90 dk; gölgede 35 dk). İstasyona girmek için ona dokun. %s" % [name, credits]
			if not sim.is_supplier_open("moon"):
				var s := content.get_supplier("moon")
				t += "\nAy kontratı yapılınca Ay'dan ucuz su alınır." if sim.invest_cost("moon") >= 0 \
					else "\nAy kontratı penceresi %s sonra açılır." % _span_text(s.opens_tick - sim.tick)
			return t
		MapView.Level.MOON:
			return "Dünya ve Ay gerçek boyut ve uzaklıkta: Ay 384.400 km ötede. Hat ve gemi bilgisi için simgelere dokun. %s" % credits
		MapView.Level.BELT:
			return "İç Güneş sistemi ve asteroit kuşağı. Dünya'nın yerinde %s, Dünya ve Ay simgeleri; asteroit adaylarına dokun. %s" % [name, credits]
	return "Güneş sistemi: gezegenler gerçek konumlarında ve uzaklıklarında, boyları abartılı. Sürükle: çevir. İki parmak: yakınlaş ve kaydır. %s" % credits


## Secili tedarikcinin bilgisi ve yatirim dugmesi.
func _map_supplier() -> void:
	var s := content.get_supplier(_map_selected)
	var goods: Array[String] = []
	for rid in s.prices.keys():
		goods.append("%s %s ₢" % [_res_name(String(rid)), _short(int(s.prices[rid]))])
	var head := "Δv %s · %s %s · kargo %s ₢" % [
		_km_s(s.delta_v), SYM_WAIT, _span_text(s.transit_ticks), _short(s.cargo_fee)]
	_map_title.text = s.display_name
	var status := ""
	var short := ""
	match _supplier_state(_map_selected):
		"open":
			status = "Hat açık. Siparişler istasyon ekranından, açık hatların en ucuzundan verilir."
			short = SYM_OK + " hat açık"
		"window":
			var cost := sim.invest_cost(_map_selected)
			status = "Pencere açık. Tek seferlik yatırım: %s ₢ — her geçen gün %s ₢ artar." % [
				_short(cost), _short(s.late_step_credits)]
			short = "pencere açık · her gün +%s ₢" % _short(s.late_step_credits)
			_map_action.visible = true
			_map_action.text = "Yatırım yap — %s ₢" % _short(cost)
			_map_action.disabled = cost > sim.spendable()
		_:
			status = "Pencere %s sonra açılır (%s). Açılınca tek seferlik yatırımla hat kurulur; geç kalan daha pahalı öder." % [
				_span_text(s.opens_tick - sim.tick), _clock_text(s.opens_tick)]
			short = "%s pencere %s sonra" % [SYM_WAIT, _span_text(s.opens_tick - sim.tick)]
	_map_text.text = "%s\n%s" % [head, short]
	_map_help = "NPC tedarikçi · Δv %s · yol %s · kargo ücreti %s ₢\nSatış (birim başına): %s\n%s" % [
		_km_s(s.delta_v), _span_text(s.transit_ticks), _short(s.cargo_fee), ", ".join(goods), status]


## Dunya: alinabilir lisanslar (docs/13).
func _map_licenses(acts: Array) -> void:
	for lid in content.license_order:
		var lic := content.get_license(lid)
		if sim.has_license(lid):
			_map_text.text += "\n%s %s" % [SYM_OK, lic.display_name]
			_map_help += "\n\n%s: alındı." % lic.display_name
			continue
		_map_help += "\n\n%s: %s" % [lic.display_name, lic.description]
		acts.append({ "text": "%s — %s ₢" % [lic.display_name, _short(lic.credits)],
			"call": _offer_license.bind(lid) })


## Spektroskopi gelisince: kac adayin bileşimi artik biliniyor.
func _spec_news(nid: String) -> String:
	var n := 0
	for t in sim.visible_targets():
		if (t as ContentDb.NeaTarget).kind == ("C" if nid == "kes_spec_water" else "M"):
			n += 1
	if n == 0:
		return "Spektroskopi sayesinde artık asteroit aranabilir (Harita → Asteroit ara)." \
			if nid == "kes_spec_water" else "Spektroskopi geliştirildi; yeni asteroitler bulununca analiz edilecek."
	return "Spektroskopideki ilerlememiz sayesinde %d asteroidin analizi yapıldı." % n


## Yeni acilan modul ve gemileri bir kez duyurur. Kosu basinda (yeni oyun,
## yukleme) acik olanlar sessizce isaretlenir.
func _check_unlocks() -> void:
	var done: Array[String] = []
	var spec: Array[String] = []
	for nid in content.science_order:
		var lv := sim.research_level(nid)
		var rk := "research:%s:%d" % [nid, lv]
		if lv > 0 and not _announced.has(rk):
			_announced[rk] = true
			if nid.begins_with("kes_spec") and not spec.has(_spec_news(nid)):
				spec.append(_spec_news(nid))
			done.append(content.get_science(nid).name + ("" if content.get_science(nid).kind == "K" else " (seviye %d)" % lv))
	for aid in content.anomaly_order:
		if sim.anomaly_solved(aid) and not _announced.has("anomaly:" + aid):
			_announced["anomaly:" + aid] = true
			var opened: Array[String] = []
			for nid in content.anomaly_unlocks(aid):
				opened.append(content.get_science(nid).name)
			done.append("%s anomalisi çözüldü (açıldı: %s)" % [content.get_anomaly(aid).name, ", ".join(opened)])
	# Ayni anda gelen duyurular tek mesajda: biri otekini silmesin. Ekranda
	# kisa baslik; uzun metin duyuruya dokununca.
	var news: Array[String] = []
	var details: Array[String] = []
	if not done.is_empty():
		var short: Array[String] = []
		for d in done:
			short.append(d.get_slice(" (", 0))
		news.append("%s %s %s" % [SYM_SCI, ", ".join(short), SYM_OK])
		details.append("Araştırma tamamlandı: " + ", ".join(done))
		details.append_array(spec)
	var fresh: Array[String] = []
	var fresh_ships: Array[String] = []
	for mid in content.module_order:
		var d := content.get_module(mid)
		if d.is_root or d.outpost_root or not sim.module_unlocked(mid):
			continue
		if not _announced.has("unlock:" + mid):
			_announced["unlock:" + mid] = true
			fresh.append(d.short_name)
	for sid in content.ship_order:
		if sim.ship_unlocked(sid) and not _announced.has("unlock-ship:" + sid):
			_announced["unlock-ship:" + sid] = true
			fresh_ships.append(content.get_ship(sid).short_name)
	var says: Array[String] = []    # acilan modul/gemi: alttaki kisa bildirim
	var says_more: Array[String] = []
	if not fresh.is_empty():
		says.append("+ Yeni modül: " + ", ".join(fresh))
		says_more.append("Tasarım paletinde artık kurulabilir: " + ", ".join(fresh))
	if not fresh_ships.is_empty():
		says.append("+ Yeni gemi: " + ", ".join(fresh_ships))
		says_more.append("Kızakta artık inşa edilebilir: " + ", ".join(fresh_ships))
	if sim.mine_water and not _announced.has("mine_water") and (not _unlocks_seeded or not _popup_open()):
		_announced["mine_water"] = true
		if _unlocks_seeded and int(sim.limit_shown("water")[0]) > 50:
			_ask("Su üretimi başladı", "Kendi suyunu kullanmak için satın alma limitini düşür.",
				"Lojistik'i aç", _open_logistics.bind("s0"))
	for pt in sim.visible_power_sites():
		var site: ContentDb.NeaTarget = pt
		if not _announced.has("power:" + site.id):
			_announced["power:" + site.id] = true
			if _unlocks_seeded and sim.outpost_at(site.id) == null:
				news.append("☼ %s açıldı" % site.name)
				details.append("%s (%s) artık haritada: Dünya ve Ay görünümünde, Dünya'nın çevresinde. Robotik kollu bir gemi gönder, güç üssünü o kurar."
					% [site.name, site.sub])
	var first_nea := sim.asteroids_known() and not _announced.has("asteroids")
	for id in sim.nea_found:
		if not _announced.has("nea:" + String(id)):
			_announced["nea:" + String(id)] = true
			if _unlocks_seeded and not first_nea:
				var t := content.get_target(String(id))
				news.append("☄ Yeni asteroit: %s" % t.name)
				details.append("Gözlemevleri yeni bir aday buldu: %s (%s-tipi)%s. Bilim ▸ Keşif'te ve haritada."
					% [t.name, t.kind, " · üzerinde bir anomali var" if content.anomaly_at(t.id) != null else ""])
	if first_nea:
		_announced["asteroids"] = true
		if _unlocks_seeded:
			news.append("☄ İlk asteroit bulundu")
			details.append("Gözlemevleri ilk adayı buldu. Haritada kuşak görünümünde; tarama sıradaki adayı arıyor.")
			_map_level = MapView.Level.BELT
			_map.set_levels(_map_levels())
			_map.set_level(_map_level)
			_map_key = ""
	if _unlocks_seeded and not news.is_empty():
		_news_msg("\n".join(news), "\n".join(details))
	if _unlocks_seeded and not says.is_empty():
		_toast_msg("\n".join(says), "\n".join(says_more))
	_unlocks_seeded = true


func _dismiss_ship(ship_id: int) -> void:
	_ask("Gemi görevden alınsın mı?", "Mürettebat Dünya'ya döner, maaş durur. Gemi geri gelmez.",
		"Görevden al", func() -> void:
			_do({ "type": "dismiss_ship", "ship": ship_id })
			_map_selected = ""
			_map_key = "")


## Secili aday: tayf seridi ve bilesim, boyut, kalkis penceresi seridi;
## gemi gonderme dugmeleri. Yalniz karar verdiren bilgi.
func _map_target(t: ContentDb.NeaTarget, acts: Array) -> void:
	if t.power:
		_map_power_site(t, acts)
		return
	var o := sim.outpost_at(t.id)
	_map_title.text = "%s · %s-tipi asteroit" % [t.name, t.kind]
	var lines: Array[String] = []
	var known := sim.research_level("kes_spec_water") > 0 and (t.kind != "M" or sim.research_level("kes_spec_feni") > 0)
	if known:
		_spec_target = t.id
		_spec.visible = true
		_spec.queue_redraw()
		var comp := "H₂O %s · C %s" % [_pct_permille(t.water_permille), _pct_permille(t.carbon_permille)]
		if t.kind == "M":
			comp += " · Fe %s · Ni %s" % [_pct_permille(t.iron_permille()), _pct_fine(t.nickel_permille)]
			if sim.research_level("kes_spec_pgm") > 0:
				comp += " · PGM ‰%d · NTE ‰%d" % [t.pgm_permille, t.ree_permille]
		lines.append(comp)
		_map_help = "Spektrometre analizi: su %s · karbon %s%s.\nŞerit: %s su · %s karbon · %s demir · %s nikel · %s cüruf\n" % [
			_pct_permille(t.water_permille), _pct_permille(t.carbon_permille),
			"" if t.kind != "M" else " · demir %s · nikel %s" % [_pct_permille(t.iron_permille()), _pct_fine(t.nickel_permille)],
			_swatch(C_SPEC_WATER, "■"), _swatch(C_SPEC_CARBON.lightened(0.25), "■"), _swatch(C_SPEC_METAL, "■"),
			_swatch(C_SPEC_NICKEL, "■"), _swatch(C_SPEC_SLAG, "■")]
	else:
		lines.append("Bileşim ? (Spektroskopi I)")
		_map_help = "Bileşim bilinmiyor: Spektroskopi I araştırması gerekir.\n"
	_map_help += "Alttaki takvim: %s ucuz kalkış penceresi · %s pahalı, koyulaştıkça Δv artar. Sol uç şimdi.\n" % [
		_swatch(C_WIN_GOOD, "■"), _swatch(C_WIN_BAD, "■")] \
		+ "C-tipi su ve karbon, M-tipi metal (demir ve nikel) zengindir."
	lines.append(_rock_size_text(t))
	_strip_target = t.id
	_strip_title.text = _window_text(t)
	_strip_tick = sim.tick
	_strip_title.visible = true
	_strip.visible = true
	_strip.queue_redraw()
	if o != null:
		lines.append("Asteroit istasyonu: %d modül" % o.modules.size())
		acts.append({ "text": "İstasyona git ▸", "call": _goto_station.bind(o.station_id), "primary": true })
	else:
		var going := sim.ship_heading_to(t.id)
		var ready := _ready_core_ship()
		if going != null:
			lines.append("Çekirdek gemisi: " + _ship_status(going))
		elif ready != null:
			_send_acts(acts, "Çekirdek gemisi gönder", t, func(fast: bool) -> void: _launch(ready.id, t.id, fast))
	var an := content.anomaly_at(t.id)
	var studying := false
	for rs in sim.ships:
		if sim.is_research_ship(rs) and rs.target == t.id:
			studying = true
			lines.append("Araştırma gemisi: " + _ship_status(rs))
			if rs.at < 0 and rs.state != Sim.ShipState.TRANSIT:
				lines.append(_ship_anomaly_text(rs))
	if an != null and not studying:
		lines.append("Anomali çözüldü." if sim.anomaly_solved(an.id)
			else "Bir anomali tespit edildi.")
	var idle := _idle_research_ship()
	if idle != null and not studying:
		_send_acts(acts, "Araştırma gemisi gönder", t, func(fast: bool) -> void: _launch_research(idle.id, t.id, fast))
	_map_text.text = "\n".join(lines)


## Secili guc ussu yeri (Gunes Kusagi): ne ise yaradigi, yol, durum. Pencere
## hep acik: tek "gonder" dugmesi.
func _map_power_site(t: ContentDb.NeaTarget, acts: Array) -> void:
	var o := sim.outpost_at(t.id)
	_map_title.text = "%s · %s" % [t.name, t.sub]
	var lines: Array[String] = []
	_map_help = "Güç üssü yeri: burada güneş dizileri kurulur, ürettikleri güç Dünya'ya aktarılır. Gölge yok, diziler hep üretir.\n" \
		+ "Üssü robotik kollu gemi kurar; yapı taşları sonra Şafak'tan kapsülle gelir.\n" \
		+ "Yere inen güç her gün gelir getirir ve Enerji hedefine sayılır."
	lines.append("Δv %s · yol %s · kalkış penceresi hep açık" % [_km_s(t.dv_min), _span_text(t.transit_eco)])
	if o != null:
		lines.append("Güç üssü: %d modül · Dünya'ya inen %s" % [o.modules.size(), _mw(sim.earth_mw())])
		acts.append({ "text": "Üsse git ▸", "call": _goto_station.bind(o.station_id), "primary": true })
	else:
		var going := sim.ship_heading_to(t.id)
		var ready := _ready_core_ship()
		if going != null:
			lines.append("Çekirdek gemisi: " + _ship_status(going))
		elif ready != null:
			lines.append("Çekirdek gemisi hazır: güç üssünü o kurar.")
			acts.append({ "text": "Çekirdek gemisi gönder", "call": _launch.bind(ready.id, t.id, false), "primary": true })
		else:
			lines.append("Güç üssü kurmak için robotik kollu bir gemi gerekir (Kızak).")
	_map_text.text = "\n".join(lines)


## Guc, MW'tan: "850 MW", "12,0 GW", "1,4 TW".
func _mw(mw: int) -> String:
	return NumFmt.short(mw, 1, GOAL_POWER_UNITS).strip_edges()


## Gemi gonderme grubu: baslik ve iki dugme. Yesil pencere acikken
## "Hemen" ucuzdur, "Planla" kapali; degilse "Hemen" pahali, "Planla"
## gemiyi pencere acilinca kaldirir.
func _send_acts(acts: Array, title: String, t: ContentDb.NeaTarget, launch: Callable) -> void:
	if t.is_green(sim.tick):
		acts.append({ "heading": title + " · zaten yeşil pencerede" })
		acts.append({ "text": "Hemen (yeşil pencerede)", "call": launch.bind(false), "primary": true })
		acts.append({ "text": "Planla", "call": func() -> void: pass, "disabled": true })
	else:
		acts.append({ "heading": title })
		acts.append({ "text": "Hemen (pahalı)", "call": launch.bind(true) })
		acts.append({ "text": "Planla (yeşil pencere %s sonra)" % _span_words(t.ticks_to_green(sim.tick)),
			"call": launch.bind(false), "primary": true })


## Binde -> "%12".
func _pct_permille(v: int) -> String:
	return "%%%d" % roundi(v / 10.0)


## Kucuk oran (nikel, PGM): yuzde 10'un altinda bir ondalikla ("%3,1");
## tam yuzdede ondalik yazilmaz ("%3").
func _pct_fine(v: int) -> String:
	return _pct_permille(v) if v >= 100 or v % 10 == 0 else ("%%%.1f" % (v / 10.0)).replace(".", ",")


## "Çap ~450 m · kütle ~67 milyon ton" (kaba yogunluk: C 1,4 · M 5,3 t/m³).
func _rock_size_text(t: ContentDb.NeaTarget) -> String:
	var r := t.diameter_m * 0.5
	var tons := 4.0 / 3.0 * PI * r * r * r * (5.3 if t.kind == "M" else 1.4)
	var mass := ""
	if tons >= 1e9:
		mass = ("%.1f milyar ton" % (tons / 1e9)).replace(".", ",")
	else:
		mass = "%d milyon ton" % maxi(roundi(tons / 1e6), 1)
	return "Çap ~%d m · kütle ~%s" % [t.diameter_m, mass]


## Tayf seridi: su (mavi), karbon (koyu), demir (gri), nikel (sari), geri kalan cüruf.
func _draw_spec() -> void:
	_paint_spec(_spec, content.get_target(_spec_target))


func _paint_spec(on: Control, t: ContentDb.NeaTarget) -> void:
	if t == null:
		return
	var w := on.size.x
	var h := on.size.y
	var parts := [[t.water_permille, C_SPEC_WATER], [t.carbon_permille, C_SPEC_CARBON]]
	if t.kind == "M":
		parts.append([t.iron_permille(), C_SPEC_METAL])
		parts.append([t.nickel_permille, C_SPEC_NICKEL])
	var x := 0.0
	for p in parts:
		var pw := w * int(p[0]) / 1000.0
		on.draw_rect(Rect2(x, 0.0, pw, h), p[1])
		x += pw
	on.draw_rect(Rect2(x, 0.0, w - x, h), C_SPEC_SLAG)


## Secili gemi: durum, yakit, kargo; tankerde rota ve yuk secimi.
func _map_ship(ship_id: int, acts: Array) -> void:
	var sh := sim.get_ship(ship_id)
	if sh == null:
		_map_title.text = "Gemi"
		_map_text.text = "Bu gemi artık yok."
		return
	var sd := sim.ship_def(sh)
	_map_title.text = "%s #%d" % [sd.display_name, sh.id]
	var lines: Array[String] = []
	_ship_lines(sh, lines, acts)
	acts.append({ "text": "Gemiye git ▸", "call": _map_open_ship.bind(sh.id) })
	_map_text.text = "\n".join(lines)


## Haritadan gemi ekranina.
func _map_open_ship(ship_id: int) -> void:
	_close_map()
	_open_ship(ship_id)


## Geminin durumu ve dugmeleri (harita paneli ve gemi ekrani ortak). Her
## dugmenin "tag"i gemi ekraninda hangi parcada gorunecegini soyler
## (SHIP_PART_TAGS).
func _ship_lines(sh: Sim.Ship, lines: Array[String], acts: Array) -> void:
	var sd := sim.ship_def(sh)
	lines.append(_ship_status(sh))
	lines.append(_fuel_line(sh))
	_ship_fuel_order_lines(sh, lines, acts)
	if sd.cargo_capacity > 0:
		lines.append(_hold_text(sh))
	if sd.founds != "":
		var n := acts.size()
		_founder_lines(sh, lines, acts)
		_tag_acts(acts, n, "arm")
	var n_refit := acts.size()
	_refit_lines(sh, lines, acts)
	_tag_acts(acts, n_refit, "refit")
	if not sd.instruments.is_empty() and sd.crew == 0 and sd.founds == "":
		lines.append("Aletler: %s" % _instrument_names(sd.instruments))
		if sh.at > 0 and sh.target == "" and not sh.recall and sh.state != Sim.ShipState.TRANSIT:
			acts.append({ "text": "Şafak'a geri çağır", "call": _recall_ship.bind(sh.id), "tag": "science" })
		if sh.target != "":
			lines.append("Hedef: %s%s" % [content.get_target(sh.target).name, " · geri çağrıldı" if sh.recall else ""])
			if sh.at < 0 and sh.state != Sim.ShipState.TRANSIT:
				lines.append(_ship_anomaly_text(sh))
			if not sh.recall and sim.can_turn_back(sh):
				acts.append({ "text": "Geri çağır", "call": _recall_ship.bind(sh.id), "tag": "science" })
			elif not sh.recall:
				lines.append("Geri çağrılamaz: dönecek yakıt yok")
		elif sh.at == 0 and sh.state >= Sim.ShipState.READY and sh.state != Sim.ShipState.TRANSIT:
			lines.append("Bir adaya dokun, gönder.")
		acts.append({ "text": "Bilim ▸", "call": _open_science_tab.bind("K"), "tag": "science" })
	elif sd.crew > 0:
		var here := sim.get_station(sh.at)
		if here != null and here.ship_works_at(sh, sh.at):
			lines.append("%s%d %s'da çalışıyor" % [SYM_CREW, sd.crew, _station_name(sh.at)])
		else:
			lines.append("%s%d · varınca çalışır" % [SYM_CREW, sd.crew])
		lines.append("Görev yeri: %s" % _station_name(sh.route))
		if sh.state >= Sim.ShipState.READY:
			acts.append({ "text": "Görev: %s" % _station_name(0), "call": _send_worker.bind(sh.id, 0),
				"toggled": sh.route == 0, "tag": "crew" })
			for o in sim.outposts:
				acts.append({ "text": "Görev: %s" % _station_name(o.station_id),
					"call": _send_worker.bind(sh.id, o.station_id), "toggled": sh.route == o.station_id,
					"tag": "crew" })
			acts.append({ "text": "Götür: yapı taşı", "call": _toggle_deliver.bind(sh.id),
				"toggled": not sh.deliver.is_empty(), "tag": "cargo" })
			if sh.at == 0 and sh.slipway == 0 and sh.state != Sim.ShipState.TRANSIT:
				acts.append({ "text": "Görevden al", "call": _dismiss_ship.bind(sh.id), "tag": "crew" })
	elif sh.state >= Sim.ShipState.READY:
		lines.append(_route_text(sh))
		_hauler_acts(sh, acts)
		acts.append({ "text": "Lojistik ▸", "call": _open_logistics_from_map, "tag": "route" })
	var dest := sim.ship_dest(sh)
	if sh.state >= Sim.ShipState.DOCKING and sh.state != Sim.ShipState.TRANSIT and dest != -2:
		if not sh.hurry:
			acts.append({ "text": "Hemen kalk (%s, %s)" % [_kg(sim.ship_leg_fuel(sh, true)),
				_eta_short(sim.ship_leg_target(sh).transit_fast())], "call": _hurry.bind(sh.id), "tag": "fuel" })
	if sh.slipway != 0:
		acts.append({ "text": "Sök", "call": _cancel_ship.bind(sh.id), "tag": "ship" })


func _tag_acts(acts: Array, from: int, tag: String) -> void:
	for i in range(from, acts.size()):
		if not (acts[i] as Dictionary).has("tag"):
			acts[i]["tag"] = tag

func _on_map_action() -> void:
	var sid := _map_selected
	var cost := sim.invest_cost(sid)
	if cost <= 0:
		return
	var s := content.get_supplier(sid)
	_ask("%s hattına yatırım yapılsın mı?" % s.display_name,
		"Tek seferlik %s ₢." % _exact(cost),
		"Yatırım yap", _invest.bind(sid), "Hat açılınca %s'dan sipariş verilebilir; siparişler açık hatların en ucuzundan verilir." % s.display_name)


func _invest(sid: String) -> void:
	if _do({ "type": "invest", "supplier": sid }):
		_toast_msg("%s hattı açıldı" % content.get_supplier(sid).display_name)
		if sid == "moon":
			_map_level = MapView.Level.MOON    # Ay goruntuye girer
			_map.set_levels(_map_levels())
			_map.set_level(_map_level)
	else:
		_toast_msg("Yatırım yapılamadı")
	_map_key = ""


## Bir tedarikcinin penceresi acilinca bir kez haber verir ve Harita dugmesini
## isaretler; boylece oyuncu firsati kacirmaz.
func _check_windows() -> void:
	_check_unlocks()
	var pending := false
	for sid in content.supplier_order:
		if content.is_freighter(sid):
			if not _announced.has(sid) and sim.is_supplier_open(sid):
				_announced[sid] = true
				_toast_msg("%s hattı açıldı" % content.get_supplier(sid).display_name,
					"Gemi Limanı var: otomatik siparişler artık büyük ve ucuz yük gemileriyle gelir. Kapsül yalnız stok kritikse (%20 altı) ya da depo bir gemi yüküne yetmiyorsa çağrılır.")
			continue
		if _supplier_state(sid) != "window":
			continue
		pending = true
		if not _announced.has(sid):
			_announced[sid] = true
			_toast_msg("%s koridoru açıldı" % content.get_supplier(sid).display_name, "Haritadan bu hatta yatırım yapabilirsin.")
	for sh in sim.ships:
		if sh.state != Sim.ShipState.READY:
			continue
		pending = true
		var k := "ship:%d" % sh.id
		if not _announced.has(k):
			_announced[k] = true
			_toast_msg("%s hazır — haritadan görev ver" % sim.ship_def(sh).display_name)
	for o in sim.outposts:
		var k := "outpost:%d" % o.station_id
		if not _announced.has(k):
			_announced[k] = true
			_toast_msg("⌂ %s kuruldu" % _station_name(o.station_id), ("Güç üssü kuruldu: Güneş Dizisi ve Aktarım Modülü kur (Kuşak sekmesi). "
				if o.is_power() else "Asteroit istasyonu kuruldu. ") + "Haritadan ya da istasyon adından ona geçebilirsin.")
	_set_badge(_map_button, pending)
	_set_badge(_sci_button, _science_idle())
	_logi_button.visible = not sim.outposts.is_empty()
	_set_badge(_logi_button, _logistics_warn())
	if _logi.visible:
		_refresh_logistics()


# ----------------------------------------------------------------- gemiler ---

## Modul bu istasyonun tasarim menusunde var mi (soluk ya da bilim isaretli
## olabilir): burada kurulabilen, kilidi acik ya da acilmasina tek adim kalan.
## Buyuk boylar (docs/15) acilmadan gorunmez: soluk on izleme yalniz kucuk
## boyda; tek arastirmayla acilan her boy gorunur. Bilgi sayfalarindaki "+"lar
## da buna bakar: menude olmayan modulun "+"si olmaz.
func _menu_ok(mid: String, here: Sim) -> bool:
	var d := content.get_module(mid)
	if not d.allowed_at(here.site_kind()) or here.rock_useless(mid):
		return false    # bu istasyonun isi degil; asteroitten cikmayan maddenin modulu de oyle
	if here.module_unlocked(mid) or here.research_unlock(mid) != "":
		return true
	return d.tier == 1 and here.unlock_near(mid)


## Modul bu istasyonun isi mi: sites (leo / nea) tutuyor ve asteroitten cikmayan
## bir maddenin modulu degil.
func _fits_here(mid: String) -> bool:
	return content.get_module(mid).allowed_at(st().site_kind()) and not st().rock_useless(mid)


## Tasarim paleti yalnizca bu istasyonda kurulabilen modulleri gosterir
## (sites: leo / nea; asteroitten cikmayan maddenin modulleri de yok). Grubu
## bosalan dugme gizlenir.
func _filter_palette() -> void:
	var kind := st().site_kind()
	var fallback := ""
	_big_top = {}
	for gid in _group_members.keys():
		var first := ""     ## gruptaki ilk ACIK ve listelenen modul
		var shown := ""     ## gruptaki ilk listelenen (soluk olabilir)
		for mid in _group_members[gid]:
			var open := st().module_unlocked(mid)
			# Tek arastirmayla acilan modul (buyuk boy dahil) bilim renginde ve
			# isaretiyle gorunur; dokununca arastirmayi siraya almayi sorar.
			var sci := "" if open else st().research_unlock(mid)
			var ok := _menu_ok(mid, st())
			_palette_ok[mid] = ok
			if ok and open:
				var md := content.get_module(mid)
				_big_top[md.base_id()] = maxi(int(_big_top.get(md.base_id(), 0)), md.tier)
			var b := _palette_buttons[mid] as Button
			b.visible = ok
			# Tek adim uzaktaki kilitli modul soluk gorunur (docs/13); yalniz
			# lisansi eksikse normal gorunur, faturasi yerine lisans bedeli yazar.
			var buy := not open and _license_only(content.get_module(mid))
			b.modulate = Color.WHITE if open or buy or sci != "" else Color(1, 1, 1, 0.42)
			if _menu_names.has(mid):
				var nl: Label = _menu_names[mid]
				if _menu_flasks.has(mid):
					(_menu_flasks[mid] as Control).visible = sci != ""
					(_menu_flasks[mid] as Control).modulate = _sci_col(sci)
				if sci != "":
					nl.add_theme_color_override("font_color", _sci_col(sci))
				else:
					nl.remove_theme_color_override("font_color")
			if _menu_costs.has(mid):
				var cl: Label = _menu_costs[mid]
				if sci != "":
					cl.text = ("%s sürüyor" % SYM_WAIT) if sim.is_queued(sci) else "araştır ▸"
				else:
					cl.text = ("lisans %s ₢" % _short(content.get_license(content.get_module(mid).requires_license).credits)) \
						if buy else _cost_text(content.get_module(mid))
				var iw := _input_warning(mid) if open else ""
				if iw != "":
					cl.text = "⚠ " + cl.text
				cl.add_theme_color_override("font_color", _sci_col(sci) if sci != "" else (C_WARN if buy or iw != "" else C_DIM))
				cl.tooltip_text = content.get_science(sci).name if sci != "" else ""
			b.tooltip_text = _module_tooltip(content.get_module(mid), true) if open else \
				_lock_reason(content.get_module(mid)) + "\n\n" + _module_tooltip(content.get_module(mid))
		_apply_group_tier(gid)
		for mid in _group_members[gid]:
			if not _listed(mid):
				continue
			if shown == "":
				shown = mid
			if first == "" and st().module_unlocked(mid):
				first = mid
		if _group_buttons.has(gid):
			# Yalnizca soluk uyeleri olan grup da gorunur: oyuncu sonraki adimi gorsun.
			(_group_buttons[gid] as Control).visible = shown != ""
			var choice: String = _group_choice[gid]
			if not (_fits_here(choice) and st().module_unlocked(choice)):
				_group_choice[gid] = first if first != "" else (shown if shown != "" else choice)
			elif not _listed(choice):
				# Listeden cikan kucuk boy: secim ailesinin listelenen boyuna gecer.
				_group_choice[gid] = _big_of(choice)
			_update_group_button(gid)
		if fallback == "":
			fallback = first
	if _tool != "remove" and not (_fits_here(_tool) and st().module_unlocked(_tool)):
		_tool = fallback
	elif _tool != "remove" and not _listed(_tool):
		_tool = _big_of(_tool)


## Denetcinin dugmeleri bu anahtar degisince yeniden kurulur: kizaktaki gemi,
## robot ve ekip sayilari, oncelik.
func _inspector_key(module_id: int) -> String:
	var here := st()
	return "%s|%d|%d|%d|%d|%d|%d|%d" % [_slipway_key(module_id), here.robots_built, here.robots_queued, here.robot_slots(),
		here.crew, here.crew_on_way(), sim.credits / 1000, here.science_share]


## Istasyonun is gucu satiri: "2 robot · 6 kişi · 3 iş".
func _work_line(here: Sim) -> String:
	var tasks := here._work_tasks().size()
	var maint := mini(here.maint_need_pm(), Sim.MAINT_SHARE_MAX)
	return "%s%d %s%d" % [SYM_ROBOT, here.robot_count(), SYM_CREW, here.crew_working()] \
		+ ("" if maint <= 0 else " · %s%s" % [SYM_FIX, _share_text(maint)]) \
		+ ("" if tasks == 0 else " · %d iş" % tasks)


func _crew_line() -> String:
	var here := st()
	var line := "%s Kalıcı ekip %d/%d" % [SYM_CREW, here.crew, here.crew_capacity()]
	if here.crew_on_way() > 0:
		line += " · %d yolda" % here.crew_on_way()
	if here.crew > 0 and not here.crew_supplied:
		line += " · %s O₂/su yok" % SYM_WARN
	return line


## Robot istasyonu ve yasam birimi dugmeleri; her is modulunde oncelik anahtari.
func _work_actions(m: Sim.StationModule, d: ContentDb.ModuleDef) -> void:
	var here := st()
	if d.robot_slots > 0:
		# Yapi taslari depoda yoksa robot siparise girer: faturasi eksik
		# listesine eklenir, malzeme gelince modullerden once uretilir.
		var b := _flow_button("Robot üret (%s)" % _items_text(content.scenario.robot_cost), _build_robot)
		b.disabled = here.robots_built + here.robots_queued >= here.robot_slots()
		_inspect_actions.add_child(b)
		if here.robots_queued > 0:
			_inspect_actions.add_child(_flow_button("Robot siparişi −1", _unqueue_robot))
	if d.crew_capacity > 0:
		var cost := content.scenario.crew_hire_credits
		var hire := _flow_button("Ekip getir +1 (%s ₢)" % _short(cost), _hire_crew)
		hire.disabled = here.crew + here.crew_on_way() >= here.crew_capacity() or sim.spendable() < cost
		_inspect_actions.add_child(hire)
		if here.crew > 0:
			_inspect_actions.add_child(_flow_button("Ekip gönder −1", _dismiss_crew))


func _build_robot() -> void:
	var here := st()
	var ready := here.robots_queued == 0
	for rid in content.scenario.robot_cost.keys():
		if here.amount_of(rid) < int(content.scenario.robot_cost[rid]):
			ready = false
	if ready and _do(_at({ "type": "build_robot" })):
		_toast_msg("Robot üretildi")
	elif _do(_at({ "type": "queue_robot", "count": 1 })):
		var short := here.build_needs().get("robot", {}).get("missing", {}) as Dictionary
		_toast_msg("%s Robot sırada" % SYM_ROBOT, "Yapı taşları gelince üretilir." if short.is_empty()
			else "Eksik listesine eklendi: %s. Sipariş ver." % _items_text(short))
	_builds_key = ""
	if _selected_module >= 0:
		_open_inspector(_selected_module)


func _unqueue_robot() -> void:
	_do(_at({ "type": "queue_robot", "count": -1 }))
	_builds_key = ""
	if _selected_module >= 0:
		_open_inspector(_selected_module)


func _hire_crew() -> void:
	if _do(_at({ "type": "hire_crew", "count": 1 })):
		_toast_msg("Ekip yolda — Dünya roketiyle gelir")


func _dismiss_crew() -> void:
	_do(_at({ "type": "dismiss_crew", "count": 1 }))


## Kizak denetcisi, gemisinin durumu degisince dugmelerini yeniden kurar.
func _slipway_key(module_id: int) -> String:
	var sh := st().slipway_ship(module_id)
	return "" if sh == null else "%d:%d" % [sh.id, sh.state]


func _slipway_text(module_id: int) -> String:
	var sh := st().slipway_ship(module_id)
	if sh == null:
		return "Kızak boş"
	return _ship_status(sh)


## Bos kizak: gemi tasarimcisi. Dolu kizak: hazirsa gorev, her durumda sokum.
func _slipway_actions(module_id: int) -> void:
	var sh := st().slipway_ship(module_id)
	if sh == null:
		var b := _flow_button("Gemi inşa et ▸", _open_ship_designer.bind(module_id, ""))
		b.theme_type_variation = "PrimaryButton"
		b.tooltip_text = "Tersane: gemi türünü ve sürümünü seç; yeni sürümler araştırmayla açılır."
		_inspect_actions.add_child(b)
		return
	if sh.state == Sim.ShipState.READY:
		var go := _flow_button("Görev ver ▸", _show_ship.bind(sh.id))
		go.theme_type_variation = "PrimaryButton"
		_inspect_actions.add_child(go)
	_inspect_actions.add_child(_flow_button("Gemiyi sök" if sh.refit.is_empty() else "Yükseltmeyi iptal et",
		_cancel_ship.bind(sh.id)))


func _cancel_ship(ship_id: int) -> void:
	var sh := sim.get_ship(ship_id)
	if sh == null:
		return
	if not sh.refit.is_empty():
		var old := content.design_def(sh.refit.get("design", [])) if not (sh.refit.get("design", []) as Array).is_empty() \
			else content.get_ship(sh.def_id)
		_ask("Yükseltme iptal edilsin mi?",
			"Gemi %s olarak döner; ödenen malzeme depoya." % old.short_name,
			"İptal et", func() -> void:
				_do({ "type": "cancel_ship", "ship": ship_id })
				_map_key = "")
		return
	_ask("Gemi sökülsün mü?",
		"Ödenen malzeme depoya tam döner.",
		"Sök", func() -> void:
			_do({ "type": "cancel_ship", "ship": ship_id })
			_map_key = "")


## Haritayi gemi secili acar.
func _show_ship(ship_id: int) -> void:
	_open_map()
	_map_selected = "ship:%d" % ship_id
	_map_key = ""
	_refresh_map()


func _goto_station(id: int) -> void:
	_set_focus(id)
	_close_map()


func _ready_core_ship() -> Sim.Ship:
	for sh in sim.ships:
		if sim.ship_def(sh).founds != "" and _founder_idle(sh):
			return sh
	return null


## Kollu gemi gonderilebilir mi: kizakta hazir ya da Safak'ta gorevsiz (docs/11 G12).
func _founder_idle(sh: Sim.Ship) -> bool:
	if sh.target != "" or sh.recall:
		return false
	if sh.state == Sim.ShipState.READY:
		return true
	return sh.at == 0 and sh.slipway == 0 and sh.state >= Sim.ShipState.DOCKING \
		and sh.state != Sim.ShipState.TRANSIT


func _launch(ship_id: int, target_id: String, fast: bool) -> void:
	var t := content.get_target(target_id)
	if _do({ "type": "launch", "ship": ship_id, "target": target_id, "deliver": CORE_KIT.duplicate(), "fast": fast }):
		var now := fast or t.power    # guc yerinin penceresi hep acik
		_toast_msg("%s %s · %s" % [SYM_SHIP, t.name, "hemen kalkar" if now else "yeşil pencerede"],
			"Kollu gemi %s için yola hazırlanıyor%s" % [t.name, ": hemen kalkacak." if now else ": yeşil (ucuz) pencerede kalkar."])
		_map_selected = "ship:%d" % ship_id
	else:
		_toast_msg("Gemi gönderilemedi")
	_map_key = ""


## Tankerin rotasi: bir dokunusla acilir/kapanir. Ilk rotada su getirilir.
## Is gemisini bir istasyona gonderir; orada kalip calisir.
func _send_worker(ship_id: int, station_id: int) -> void:
	var sh := sim.get_ship(ship_id)
	if sh != null:
		_set_route(sh, station_id, sh.deliver.duplicate(), sh.bring.duplicate(), sh.fast)


## Tasiyicinin manifesto listesinde bir kaynagi ac/kapat (docs/11 L4).
func _toggle_bring(ship_id: int, rid: String) -> void:
	var sh := sim.get_ship(ship_id)
	if sh == null:
		return
	var bring: Array = sh.bring.duplicate()
	if bring.has(rid):
		bring.erase(rid)
	else:
		bring.append(rid)
	_do({ "type": "set_manifest", "ship": ship_id, "on": sh.manifest, "bring": bring })
	_logi_dirty()


## "Gotur: yapi tasi": tasiyicida manifesto, is gemisinde gorev yerine kit.
func _toggle_deliver(ship_id: int) -> void:
	var sh := sim.get_ship(ship_id)
	if sh == null:
		return
	var deliver := {} if not sh.deliver.is_empty() else TANKER_DELIVER.duplicate()
	if sim.is_hauler(sh):
		_do({ "type": "set_manifest", "ship": ship_id, "on": sh.manifest, "deliver": deliver })
		_logi_dirty()
	else:
		_set_route(sh, sh.route, deliver, sh.bring.duplicate(), sh.fast)


func _toggle_fast(ship_id: int) -> void:
	var sh := sim.get_ship(ship_id)
	if sh != null:
		_do({ "type": "set_fast", "ship": ship_id, "fast": not sh.fast })
		_logi_dirty()


func _toggle_alloc(ship_id: int, station_id: int) -> void:
	var sh := sim.get_ship(ship_id)
	if sh == null:
		return
	if not _do({ "type": "allocate", "ship": ship_id, "to": station_id, "on": not sh.routes.has(station_id) }):
		_toast_msg("Tahsis değiştirilemedi")
	_logi_dirty()


func _toggle_manifest(ship_id: int) -> void:
	var sh := sim.get_ship(ship_id)
	if sh == null:
		return
	var on := not sh.manifest
	var a := { "type": "set_manifest", "ship": ship_id, "on": on }
	if on and sh.bring.is_empty() and sh.deliver.is_empty():
		a["bring"] = ["water"]
	_do(a)
	_logi_dirty()


func _toggle_auto_haul(ship_id: int) -> void:
	var sh := sim.get_ship(ship_id)
	if sh != null:
		_do({ "type": "auto_haul", "ship": ship_id, "on": not sh.auto })
		_logi_dirty()


func _logi_dirty() -> void:
	_map_key = ""
	_logi_key = ""


## Tasiyici dugmeleri (harita gemi paneli ve Lojistik ekrani ortak).
func _hauler_acts(sh: Sim.Ship, acts: Array) -> void:
	acts.append({ "text": "Otomatik (istasyon emirleri)", "call": _toggle_auto_haul.bind(sh.id), "toggled": sh.auto,
		"tag": "route" })
	if sh.auto:
		acts.append({ "text": "Hep hızlı", "call": _toggle_fast.bind(sh.id), "toggled": sh.fast, "tag": "fuel" })
		return
	for o in sim.outposts:
		acts.append({ "text": "↔ %s" % _station_name(o.station_id),
			"call": _toggle_alloc.bind(sh.id, o.station_id), "toggled": sh.routes.has(o.station_id), "tag": "route" })
	if sh.routes.is_empty():
		return
	acts.append({ "text": "Sabit manifesto", "call": _toggle_manifest.bind(sh.id), "toggled": sh.manifest, "tag": "cargo" })
	if sh.manifest:
		for rid in BRING_CHOICES:
			if (rid == "iron" or rid == "nickel") and sim.research_level("mad_metal") < 1:
				continue    # metal zinciri acilmadan gosterme
			if (rid == "pgm" or rid == "ree") and sim.research_level("kes_spec_pgm") < 1:
				continue
			acts.append({ "text": "Getir: %s" % _res_name(rid), "call": _toggle_bring.bind(sh.id, rid),
				"toggled": sh.bring.has(rid), "tag": "cargo" })
		acts.append({ "text": "Götür: yapı taşı", "call": _toggle_deliver.bind(sh.id),
			"toggled": not sh.deliver.is_empty(), "tag": "cargo" })
	acts.append({ "text": "Hep hızlı", "call": _toggle_fast.bind(sh.id), "toggled": sh.fast, "tag": "fuel" })


func _set_route(sh: Sim.Ship, route: int, deliver: Dictionary, bring: Array, fast: bool) -> void:
	if not _do({ "type": "set_route", "ship": sh.id, "route": route, "deliver": deliver,
			"bring": bring, "fast": fast }):
		_toast_msg("Rota değiştirilemedi")
	_map_key = ""


func _hurry(ship_id: int) -> void:
	if _do({ "type": "hurry", "ship": ship_id }):
		_toast_msg("Sıradaki kalkış pencere beklemeden, hızlı ve pahalı")
	_map_key = ""


## Harita cubugunun dugmeleri. Imza ayniysa dokunulmaz.
func _set_map_actions(acts: Array) -> void:
	var parts: Array[String] = []
	for a in acts:
		parts.append("%s/%s/%s" % [a.get("heading", a.get("text", "")), str(a.get("toggled", "")), str(a.get("disabled", ""))])
	var sig := _map_selected + "#" + "|".join(parts)
	if sig == _map_extra_sig:
		return
	_map_extra_sig = sig
	for c in _map_extra.get_children():
		_map_extra.remove_child(c)
		c.queue_free()
	var row: HFlowContainer = null
	for a in acts:
		# Baslik yeni bir grup acar: ustte yazi, altinda o grubun dugmeleri.
		if a.has("heading"):
			var h := _label(FONT_SMALL, C_TEXT)
			h.text = String(a["heading"])
			# Uzun baslik ("... · zaten yeşil pencerede") paneli ekrandan tasirmasin.
			h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_map_extra.add_child(h)
			row = null
			continue
		if row == null:
			row = _flow()
			_map_extra.add_child(row)
		var b := _flow_button(String(a["text"]), a["call"])
		b.disabled = bool(a.get("disabled", false))
		if a.has("toggled"):
			b.toggle_mode = true
			b.set_pressed_no_signal(bool(a["toggled"]))
		if bool(a.get("primary", false)):
			b.theme_type_variation = "PrimaryButton"
		row.add_child(b)
	_map_extra.visible = not acts.is_empty()


## Gemi dugumu: istasyondaysa onun yaninda, yoldaysa hattin uzerinde.
func _ship_node(sh: Sim.Ship, slots: Dictionary) -> Dictionary:
	var sd := sim.ship_def(sh)
	var n := { "label": "%s #%d" % [sd.short_name, sh.id], "sub": "", "state": "open", "kind": "ship" }
	if sh.state == Sim.ShipState.TRANSIT:
		n["at"] = sh.target if sh.from_station < 0 else _station_node(sh.from_station)
		n["to"] = sh.target if sh.at < 0 else _station_node(sh.at)
		var span := maxi(sh.arrive_tick - sh.depart_tick, 1)
		n["t"] = clampf(float(sim.tick - sh.depart_tick) / span, 0.0, 1.0)
		n["slot"] = 0
	else:
		var at := sh.target if sh.at < 0 else _station_node(sh.at)
		n["at"] = at
		n["slot"] = int(slots.get(at, 0))
		slots[at] = int(n["slot"]) + 1
	return n


func _station_node(id: int) -> String:
	if id == 0:
		return "station"
	var o := sim.get_station(id)
	return "station" if o == null else o.site


func _dest_name(sh: Sim.Ship) -> String:
	if sh.at < 0:
		var t := content.get_target(sh.target)
		return sh.target if t == null else t.name
	return _station_name(sh.at)


## Kollu gemi (docs/11 G11, G12): gorev, kolun calistigi yer, geri cagirma.
func _founder_lines(sh: Sim.Ship, lines: Array[String], acts: Array) -> void:
	var sd := sim.ship_def(sh)
	if sh.target != "":
		lines.append("Kurulum hedefi: %s · kit: %s" % [content.get_target(sh.target).name, _items_text(sh.deliver)])
		return
	if sh.at > 0 and sh.state != Sim.ShipState.TRANSIT:
		if sh.recall:
			lines.append("Şafak'a dönüyor.")
		else:
			lines.append("Robotik kol %s'da %d robot gibi çalışıyor." % [_station_name(sh.at), sd.robots])
			if sd.crew == 0:
				acts.append({ "text": "Şafak'a geri çağır", "call": _recall_ship.bind(sh.id) })
	elif _founder_idle(sh):
		lines.append("Haritada istasyonu olmayan bir adaya dokun: kol orada Çapa'yı çakar ve ilk modülleri kurar.")




## Surum ve yukseltme (docs/11 G14): gemi bir istasyonda ve gorevsizken
## bos kizaga cekilip turunun baska bir surumune gecer.
func _refit_lines(sh: Sim.Ship, lines: Array[String], acts: Array) -> void:
	var cls := content.get_ship(sh.def_id)
	if cls == null:
		return
	var cur := sim.ship_variant(sh)
	if not sh.refit.is_empty():
		acts.append({ "text": "Yükseltmeyi iptal et", "call": _cancel_ship.bind(sh.id) })
		return
	var opts := sim.ship_options(sh)
	# Baska govde: secenekler uyuyorsa korunur.
	for vv in cls.variants:
		var sv: ContentDb.ShipVariant = vv
		if sv.id == cur:
			continue
		var keep := opts.filter(func(o): return ContentDb.option_fits(sv, content.get_option(sh.def_id, String(o))))
		_refit_act(sh, sv.id, keep, "Yükselt: " + content.variant_title(sh.def_id, sv.id), acts)
	# Donanim secenegi tak/sok (ayni govde).
	for oo in cls.options:
		var so: ContentDb.ShipOption = oo
		var want := opts.duplicate()
		if want.has(so.id):
			want.erase(so.id)
		else:
			want.append(so.id)
		_refit_act(sh, cur, content.canon_opts(sh.def_id, want),
			("Sök: " if opts.has(so.id) else "Tak: ") + so.name, acts)


func _refit_act(sh: Sim.Ship, vid: String, opts: Array, label: String, acts: Array) -> void:
	if sim.refit_blocker(sh, vid, opts) != "":
		return
	var bill := sim.refit_cost(sh.def_id, sh.design, content.option_design(sh.def_id, vid, opts))
	acts.append({ "text": "%s (%s)" % [label, _items_text(bill) if not bill.is_empty() else "bedelsiz"],
		"call": _refit.bind(sh.id, vid, opts) })


func _refit(ship_id: int, variant_id: String, opts: Array = []) -> void:
	var sh := sim.get_ship(ship_id)
	if sh == null:
		return
	var slip := sim.get_station(sh.at).free_slipway() if sim.get_station(sh.at) != null else 0
	if _do({ "type": "refit_ship", "ship": ship_id, "slipway": slip, "variant": variant_id, "options": opts }):
		_toast_msg("Gemi kızakta", "Malzeme depoya gelince yükseltme başlar.")
	else:
		_toast_msg("Yükseltilemedi: " + sim.refit_blocker(sh, variant_id, opts))
	_map_key = ""


## Geminin tek satirlik durumu (denetci ve harita).
func _ship_status(sh: Sim.Ship) -> String:
	var sd := sim.ship_def(sh)
	match sh.state:
		Sim.ShipState.AWAITING:
			return "%s: %smalzeme bekliyor (%s)" % [sd.short_name,
				"yükseltme · " if not sh.refit.is_empty() else "", _items_text(sim.ship_bill(sh))]
		Sim.ShipState.BUILDING:
			var work := sim.ship_work(sh)
			return "%s: %s %%%d · %s" % [sd.short_name, "yükseltme" if not sh.refit.is_empty() else "inşa",
				_pct(sh.progress, work), _eta_text(work - sh.progress, true)]
		Sim.ShipState.READY:
			return "%s hazır — %s" % [sd.short_name,
				"haritada bir aday seç" if (sd.founds != "" or not sd.instruments.is_empty()) else "haritadan rota ver"]
		Sim.ShipState.TRANSIT:
			return "yolda · hedef: %s · varış %s" % [_dest_name(sh), _eta_short(sh.arrive_tick - sim.tick)]
	if sh.at < 0:
		var here := "%s yörüngesinde %s" % [_dest_name(sh),
			"araştırıyor" if sim.ship_anomaly(sh) != null else ("görevi bitti" if sim._survey_done(sh) else "bekliyor")]
		if not sh.recall:
			return here
		var why_back := _ship_stall_text(sh)
		return here + (" · dönüyor" if sim._survey_done(sh) else " · geri çağrıldı") + ("" if why_back == "" else ", " + why_back)
	if (not sd.instruments.is_empty() or sd.founds != "") and sd.crew == 0 and sh.target == "" and sh.at == 0 \
			and sh.state == Sim.ShipState.WAITING:
		return "%s: park yerinde · görev yok" % _station_name(0)
	var where := _station_name(sh.at)
	var line := "%s yörüngesinde bekliyor" % where
	if sh.at == 0 and sh.state == Sim.ShipState.WAITING and sd.crew == 0 and sim.ship_dest(sh) == -2:
		# Isi olmayan tasiyici da limani birakip park eder (docs/11 G9).
		line = "%s: park yerinde" % where
	elif sh.state == Sim.ShipState.DOCKING:
		line = "%s: iskele bekliyor" % where
	elif sh.state == Sim.ShipState.BERTHED:
		line = "%s: yanaşık, %s" % [where, "boşaltıyor" if sh.phase == Sim.ShipPhase.UNLOAD else "yüklüyor"]
	var why := _ship_stall_text(sh)
	return line if why == "" else line + " · " + why


func _ship_stall_text(sh: Sim.Ship) -> String:
	var sd := sim.ship_def(sh)
	match sh.stall:
		Sim.ShipStall.NO_ROUTE:
			return "rota yok"
		Sim.ShipStall.NO_WORK:
			return "taşınacak yük yok (kurallar)"
		Sim.ShipStall.NO_BERTH:
			return "Gemi Limanı dolu, yakında bekliyor" if _has_port(sh.at) else "Gemi Limanı yok (inşa et)"
		Sim.ShipStall.NO_SPACE:
			return "depoda yer yok, kargo gemide bekliyor"
		Sim.ShipStall.NO_FUEL:
			# Kalkista gercekten istenen: bu seferin (rotanin) yakiti. Hizliya
			# yetmeyen "hep hizli" gemi ucuz rotayla kalkar.
			var need := sim.ship_leg_fuel(sh, sim.ship_departs_fast(sh))
			return "yakıt yetmiyor (%s / %s %s)" % [_fmt(sh.fuel, sd.fuel), _fmt(need, sd.fuel), _res_name(sd.fuel)]
		Sim.ShipStall.WINDOW:
			var t := sim.ship_leg_target(sh)
			if t != null:
				return "yeşil pencere bekliyor (%s sonra)" % _span_text(t.ticks_to_green(sim.ship_leg_tick(sh)))
			return "pencere bekliyor"
	return ""


func _route_text(sh: Sim.Ship) -> String:
	if not sim.is_hauler(sh):
		return "görev yeri: %s" % _station_name(sh.route)
	if sh.routes.is_empty():
		return "tahsis: yok"
	var names: Array[String] = []
	for sid in sh.routes:
		names.append(_station_name(int(sid)))
	var how := ""
	if sh.manifest:
		var bring: Array[String] = []
		for rid in sh.bring:
			bring.append(_res_name(String(rid)))
		how = " · götür %s · getir %s" % [_items_text(sh.deliver), "—" if bring.is_empty() else ", ".join(bring)]
	return "tahsis: %s%s%s" % [", ".join(names), how, " · hep hızlı" if sh.fast else ""]


func _cargo_text(sh: Sim.Ship) -> String:
	var sd := sim.ship_def(sh)
	return "%s (%s/%s)" % [_items_text(sh.cargo), _short(content.order_payload(sh.cargo)), _short(sd.cargo_capacity)]


## "Yapı Elemanı 30, Su 120.0 kg" — bos ise "—".
func _items_text(items: Dictionary) -> String:
	var parts: Array[String] = []
	for rid in items.keys():
		if int(items[rid]) > 0:
			parts.append("%s %s" % [_res_name(String(rid)), _fmt(int(items[rid]), String(rid))])
	return "—" if parts.is_empty() else ", ".join(parts)


## Binde deger yuzde olarak: 86 -> "%8,6".
func _permille(p: int) -> String:
	return "%%%d,%d" % [p / 10, p % 10]


## Asteroit istasyonunun siparis satiri yerine: tanker trafigi.
func _outpost_line() -> String:
	var docked := 0
	var coming := 0
	for sh in sim.ships:
		if sh.route != _focus and sh.at != _focus:
			continue
		if sh.state == Sim.ShipState.TRANSIT:
			coming += 1
		elif sh.at == _focus:
			docked += 1
	var line := "%s %d/%d burada · %s %d yolda" % [SYM_DOCK, docked, st().berth_total(), SYM_SHIP, coming]
	if not st().orders.is_empty():
		var soon := -1
		for o in st().orders:
			if o.state == Sim.OrderState.TRANSIT and (soon < 0 or o.arrive_tick < soon):
				soon = o.arrive_tick
		line += "  ·  Şafak'tan %d kapsül" % st().orders.size()
		if soon > sim.tick:
			line += " (%s)" % _span_words(soon - sim.tick)
	var awaiting := st().awaiting_count()
	if awaiting > 0:
		line += "  ·  %s%d %s malzeme" % [SYM_BUILD, awaiting, SYM_WAIT]
	return line


## Takvim seridi: onumuzdeki iki periyot. Yesil = ucuz pencere; kirmizi
## koyulastikca Δv artar. Sol uc "simdi".
## Ucuz (yesil) pencerenin durumu: ne zaman acilir ya da kapanir.
func _window_text(t: ContentDb.NeaTarget, at := -1) -> String:
	if at < 0:
		at = sim.tick
	if t.is_green(at):
		return "Yeşil (ucuz) pencere açık · %s kaldı" % _span_text(t.green_left(at))
	return "Yeşil (ucuz) pencere %s %s sonra" % [SYM_WAIT, _span_text(t.ticks_to_green(at))]


## "4 gün 7 saat", "5 saat 20 dakika", "12 dakika".
func _span_words(ticks: int) -> String:
	ticks = maxi(ticks, 0)
	if ticks >= 1440:
		var h := (ticks % 1440) / 60
		return "%d gün" % (ticks / 1440) + ("" if h == 0 else " %d saat" % h)
	if ticks >= 60:
		var m := ticks % 60
		return "%d saat" % (ticks / 60) + ("" if m == 0 else " %d dakika" % m)
	return "%d dakika" % maxi(ticks, 1)


func _draw_strip() -> void:
	var t := content.get_target(_strip_target)
	if t == null:
		return
	var font := _strip.get_theme_default_font()
	var fs := FONT_SMALL - 5
	var w := _strip.size.x
	var bar_h := _strip.size.y - 30.0
	var n := 120
	var horizon := t.period * 2
	var cw := w / n
	for i in n:
		var at := sim.tick + horizon * i / n
		var col := C_WIN_GOOD
		if not t.is_green(at):
			var f := clampf(float(t.dv_at(at) - t.dv_min) / maxf(float(t.dv_span), 1.0), 0.0, 1.0)
			col = Color(0.62, 0.5, 0.22).lerp(C_WIN_BAD, f)
		_strip.draw_rect(Rect2(i * cw, 0.0, cw + 1.0, bar_h), col)
	_strip.draw_rect(Rect2(0.0, 0.0, 4.0, bar_h + 6.0), Color.WHITE)
	_strip.draw_string(font, Vector2(0.0, bar_h + 26.0), "şimdi", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, C_DIM)
	var mid := "+" + _span_text(horizon / 2)
	_strip.draw_string(font, Vector2(w * 0.5 - 50.0, bar_h + 26.0), mid, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, C_DIM)
	var end := "+" + _span_text(horizon)
	var ew := font.get_string_size(end, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_strip.draw_string(font, Vector2(w - ew, bar_h + 26.0), end, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, C_DIM)


# --------------------------------------------------------------- ana menu ---

## Oyun durur, acik paneller kapanir. Kosu varsa "Devam et" gorunur.
func _open_main_menu() -> void:
	if design:
		return
	_close_map()
	_close_ship()
	_on_speed_selected(0)
	_close_inspector()
	_show_start_choice(false)
	_menu_center.visible = true
	_ground.reset()
	_refresh_fullscreen()
	_continue_button.visible = _has_run and not sim.deorbited
	_continue_info.visible = _has_run or sim.deorbited
	_continue_info.text = "Oyun saati %s" % _clock_text(sim.tick)
	if sim.deorbited:
		_continue_info.text = "İstasyon yörüngeden düştü (%d km) · oyun saati %s.\nİtici ve yakıt irtifayı korur; yeni oyun başlat." % [
			content.scenario.deorbit_altitude / 1000, _clock_text(sim.tick)]
		_continue_info.add_theme_color_override("font_color", C_WARN)
	else:
		_continue_info.remove_theme_color_override("font_color")
	_main_menu.visible = true
	# Menuye sonradan donuldu ve harita henuz isinmadi: bu bekleyis de kullanilir.
	if _has_run and _boot == BOOT_NONE:
		_map_warm_begin()


## Tam ekrana gecer ya da cikar. Tarayici tam ekrani yalniz bir kullanici
## hareketiyle acar; dugmenin basilmasi o harekettir. Esc ile cikilinca
## pencere boyu degisir ve yazi yenilenir.
func _toggle_fullscreen() -> void:
	if _is_fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_refresh_fullscreen()


func _is_fullscreen() -> bool:
	var m := DisplayServer.window_get_mode()
	return m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func _refresh_fullscreen() -> void:
	if _fullscreen_button != null:
		_fullscreen_button.text = "Tam ekrandan çık" if _is_fullscreen() else "Tam ekran"


func _on_main_menu_pressed() -> void:
	_autosave()
	_open_main_menu()


## Kosu zaten yuklu ve duraklatilmis; menuyu kapatmak yeter. Acilistaki on
## yukleme surerken basildiysa menu kalir, cubuk ilerler; bitince kapanir.
func _on_continue_pressed() -> void:
	_map_warm_end(false)    # us hazir: harita isinmasi beklenmez, ilk acilista surer
	telemetry.stage_begin("devam", { "hazir": _boot == BOOT_NONE })
	if _boot != BOOT_NONE:
		_boot_wait = true
		_continue_button.disabled = true
		_continue_button.text = "Yükleniyor…"
		_boot_bar.visible = true
		return
	_finish_continue()


func _finish_continue() -> void:
	_main_menu.visible = false
	telemetry.stage("devam", "kapat")
	_trace_frames("devam", 5)


## Devam edilebilecek bir kosu varken once sorar: ana menuden yalnizca en
## yeni kosuya donulebilir, eskisi geri gelmez.
func _on_new_game_pressed() -> void:
	_show_start_choice(true)


func _on_start_chosen(start_id: String) -> void:
	if not _has_run:
		_launch_new_game(start_id)
		return
	_ask("Yeni oyun başlasın mı?",
		"Şu anki koşuya geri dönülemez.",
		"Yeni oyun", _launch_new_game.bind(start_id))


## Yer istasyonundan roket kalkar; bitince (ya da dokununca) yeni oyun baslar.
## Testlerde (persist kapali) beklemeden baslar.
func _launch_new_game(start_id: String) -> void:
	if not persist:
		_after_launch(start_id)
		return
	_menu_center.visible = false
	_ground.start_launch(_after_launch.bind(start_id))


func _after_launch(start_id: String) -> void:
	_menu_center.visible = true
	_ground.reset()
	_start_new_game(start_id)
	if tutorial and _tutorial != null:
		_tutorial.begin()


## Yeni kosu hemen kaydedilir: boylece bir sonraki acilista o yuklenir.
## start_id bos: senaryonun base_start'i (testler).
func _start_new_game(start_id := "") -> void:
	_new_run(start_id)
	# Yeni oyunda bilesen ve su kendiliginden ismarlanir (Depo'dan kapatilir).
	_do(_at({ "type": "auto_comp", "mode": "buy", "on": true }))
	_do(_at({ "type": "auto_water", "on": true }))
	_has_run = true
	_close_inspector()
	_sync_view(true)
	_refresh()
	_autosave(true)
	_main_menu.visible = false


# ------------------------------------------------------------------- kayit ---

## Degisiklik varsa siradaki otomatik kayit yerine yazar (force: her durumda).
## Tasarim taslagi yazilmaz: kayit hep gercek kosudur.
func _autosave(force := false) -> void:
	_autosave_left = AUTOSAVE_SECONDS
	if not persist or sim == null or (not force and _save_mark() == _saved_mark):
		return
	var err := SaveGame.write(SaveGame.next_auto_path(), SaveGame.capture(sim, replay))
	if err != "":
		push_warning("Otomatik kayit yazilamadi: " + err)
		return
	_saved_mark = _save_mark()


func _save_mark() -> String:
	return "%d:%d" % [sim.tick, replay.actions.size()] if sim != null else ""


## Asamali olcumu (telemetry.stage_*) sonraki n kare boyunca surdurur, sonra
## kapatir. "kare0": son isaretten ilk _process'e; "kareN": N. karenin tamami
## (islem + cizim). Ilk cizimin maliyeti (shader, ag/doku yukleme) burada cikar.
var _traces := {}                ## grup -> [siradaki kare, kare sayisi]

func _trace_frames(group: String, n: int) -> void:
	if telemetry.enabled:
		_traces[group] = [0, n]


func _trace_tick() -> void:
	for g in _traces.keys():
		var t: Array = _traces[g]
		telemetry.stage(g, "kare%d" % int(t[0]))
		t[0] = int(t[0]) + 1
		if int(t[0]) > int(t[1]):
			telemetry.stage_end(g)
			_traces.erase(g)


func _on_mesh_built(tag: String, ms: float) -> void:
	telemetry.part("ag", ms)
	telemetry.part("ag:" + tag, ms)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_autosave()


## Kayittan kosuyu kurar; oyun duraklatilmis gelir. announce: basari bildirimi.
## Hata ve "veri degismis" uyarisi her durumda gosterilir.
# --------------------------------------------------- acilista on yukleme ---
#
# Eski telefonda us sahnesini kurmak (aglar ~2 sn, birlestirme ~2 sn) ve ilk
# kez cizmek (~5 sn, shader derleme) acilisi 10 sn uzatiyordu: once menuden
# once, sonra "Devam et"te. Simdi menu hemen acilir; bu isler onun arkasinda
# kare basina kucuk dilimlerle yapilir, oyuncu menuye bakarken gecen sure
# kullanilir. Menu kilitlenmez: "Yeni oyun" on yuklemeyi iptal eder
# (_new_run), "Devam et" bitmeden basilirsa dilim buyur ve cubuk gorunur.

const BOOT_NONE := 0
const BOOT_MESH := 1      ## modul aglari uretilir (kare basina butce kadar)
const BOOT_BUILD := 2     ## sahne kurulur (tek kare)
const BOOT_MERGE := 3     ## tek aga birlestirme (BaseView, kare basina butce)
const BOOT_DRAW := 4      ## menunun arkasinda ilk cizim: shader ve GPU yuklemesi
const BOOT_BUDGET_MS := 45        ## oyuncu menudeyken kare basina
const BOOT_BUDGET_WAIT_MS := 80   ## "Devam et" basildi, bekliyor
var _boot := BOOT_NONE
var _boot_arts: Array = []
var _boot_i := 0
var _boot_frames := 0
var _boot_wait := false
var _boot_bar: ProgressBar


func _boot_start() -> void:
	var seen := {}
	for e in _layout_entries():
		var art := String(e.get("art", e["def"]))
		seen[art] = true
		if art.trim_suffix("@big") == "solar":
			seen[art + "@mast"] = true
			seen["solar_wing"] = true
	_boot_arts = seen.keys()
	_boot_i = 0
	_boot = BOOT_MESH
	view.defer_merge = true
	telemetry.stage_begin("onyukleme", { "ag": _boot_arts.size(), "modul": st().modules.size() })


func _boot_tick() -> void:
	_idle_t = 0.0    # bostayken kare tavani 10'a inmesin: yukleme yavaslar
	var budget := BOOT_BUDGET_WAIT_MS if _boot_wait else BOOT_BUDGET_MS
	view.merge_budget_ms = budget
	var done := 0.0
	match _boot:
		BOOT_MESH:
			var t0 := Time.get_ticks_msec()
			while _boot_i < _boot_arts.size() and Time.get_ticks_msec() - t0 < budget:
				ModuleArt.mesh_for(String(_boot_arts[_boot_i]))
				_boot_i += 1
			done = 0.35 * _boot_i / maxf(_boot_arts.size(), 1.0)
			if _boot_i >= _boot_arts.size():
				telemetry.stage("onyukleme", "ag")
				_boot = BOOT_BUILD
		BOOT_BUILD:
			_sync_view(true)
			view.defer_merge = false
			telemetry.stage("onyukleme", "kur")
			_boot = BOOT_MERGE
			done = 0.45
		BOOT_MERGE:
			var m := view.merge_progress()
			done = 0.45 + 0.35 * m
			if m >= 1.0:
				telemetry.stage("onyukleme", "birlestir")
				# Ilk cizim kat kat: ortam, Dunya, us, gemiler (BaseView.warm_stage).
				view.warm_stage(0)
				_boot_frames = 0
				_boot = BOOT_DRAW
		BOOT_DRAW:
			# Bu karelerde 3B acik (_process): menu ustunu orter.
			_boot_frames += 1
			done = 0.8 + 0.03 * _boot_frames
			if _boot_frames == 2:
				telemetry.stage("onyukleme", "cizim_ortam")
				view.warm_stage(1)
			elif _boot_frames == 3:
				telemetry.stage("onyukleme", "cizim_dunya")
				view.warm_stage(2)
			elif _boot_frames == 4:
				telemetry.stage("onyukleme", "cizim_us")
				view.warm_stage(3)
			elif _boot_frames == 5:
				telemetry.stage("onyukleme", "cizim_gemi")
			elif _boot_frames >= 7:
				telemetry.stage("onyukleme", "cizim_son")
				_boot_end()
				return
	_boot_bar.value = done


func _boot_end() -> void:
	var waited := _boot_wait
	_boot_reset()
	telemetry.stage_end("onyukleme")
	if waited:
		telemetry.stage("devam", "yukleme")
		_finish_continue()
	elif _main_menu.visible:
		_map_warm_begin()


# ------------------------------------------- yuksek cozunurluklu dokular ---

const HD_URL := "https://akinayan.de/dawn-hd/"    ## web'de sayfanin kendi sunucusu
const HD_DELAY := 4.0            ## acilis yukunun ustune binmesin


## Guclu cihazda gok ve Dunya seridi (16K) dokulari sunucudan iner (HdTex).
## Ana menudeki "HD görüntüler" ile acilip kapanir (varsayilan acik); dusuk
## grafikte indirilmez. DOE_HD: deneme icin yerel klasor ya da baska adres.
var hd_on := true
var _hd_check: CheckBox
var _hd_job: HdTex
var _hd_state := ""              ## "", "bekliyor", "indiriliyor", "yuklendi", "indirilemedi"
var _hd_count := 0


## Dokularin kaynagi; bos: bu calistirmada indirilmez (editor, testler).
func _hd_source() -> String:
	var src := OS.get_environment("DOE_HD")
	if src != "":
		return src
	if not persist or not (OS.has_feature("web") or OS.has_feature("template")):
		return ""
	if OS.has_feature("web"):
		return String(JavaScriptBridge.eval("location.origin", true)) + "/dawn-hd/"
	return HD_URL


func _hd_start() -> void:
	_hd_refresh()
	if hd_on:
		_hd_begin(HD_DELAY)


func _hd_begin(delay: float) -> void:
	var src := _hd_source()
	if src == "" or _hd_job != null or _hd_state == "yuklendi" or not HdTex.device_ok(low_gfx):
		return
	var hd := HdTex.new()
	_hd_job = hd
	_hd_state = "bekliyor"
	_hd_count = 0
	add_child(hd)
	hd.loaded.connect(func(name: String, tex: Texture2D) -> void:
		view.set_hd_tex(name, tex)
		_map.set_hd_tex(name, tex)
		_hd_count += 1
		_hd_refresh()
		telemetry.stage("hd", name))
	hd.finished.connect(func(ok: bool) -> void:
		_hd_state = "yuklendi" if ok else "indirilemedi"
		_hd_job = null
		_hd_refresh()
		telemetry.stage("hd", "bitti" if ok else "yarida")
		telemetry.stage_end("hd")
		hd.queue_free())
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		if not is_instance_valid(hd) or hd != _hd_job:
			return    # bu arada kapatildi
		_hd_state = "indiriliyor"
		_hd_refresh()
		telemetry.stage_begin("hd", {})
		hd.start(src))
	_hd_refresh()


func _set_hd(on: bool) -> void:
	hd_on = on
	if persist:
		_save_settings()
	if on:
		_hd_begin(0.0)
	else:
		if _hd_job != null:
			_hd_job.queue_free()
			_hd_job = null
			telemetry.stage("hd", "kapatildi")
			telemetry.stage_end("hd")
		_hd_state = ""
		for name: String in HdTex.NAMES:
			view.set_hd_tex(name, null)
			_map.set_hd_tex(name, null)
	_hd_refresh()


## Menudeki kutu: yalniz dokulari tasiyabilen cihazda gorunur, durumu yazar.
func _hd_refresh() -> void:
	if _hd_check == null:
		return
	_hd_check.visible = _hd_source() != "" and HdTex.device_ok(false)
	_hd_check.disabled = low_gfx
	_hd_check.set_pressed_no_signal(hd_on and not low_gfx)
	var note := ""
	match _hd_state if hd_on else "":
		"bekliyor", "indiriliyor":
			note = " · iniyor %d/%d" % [_hd_count, HdTex.NAMES.size()]
		"yuklendi":
			note = " · yüklendi"
		"indirilemedi":
			note = " · indirilemedi"
	_hd_check.text = "HD görüntüler" + note


# ------------------------------------------------------- harita isinmasi ---
#
# Haritanin golgelendiricileri ilk cizildikleri karede derlenir (MapView
# "Isinma"): eski telefonda acilista ~2,5 sn, Ay'a yaklasirken ~0,7 sn, kusaga
# uzaklasirken ~2,5 sn donma. Adimlar birer kare arayla, harita gercekten
# gorunurken cizdirilir. Iki yerde: us hazir olduktan sonra menunun arkasinda
# (oyuncu beklemez; "Devam et" isinmayi keser), kalani haritanin ilk
# acilisinda ilerleme cubuklu bir ortunun altinda.

var _mw_on := false
var _mw_i := 0                   ## siradaki adim
var _mw_mark := ""               ## cizimi suren adimin adi (olcum)
var _mw_cover: Control
var _mw_bar: ProgressBar


func _map_warm_begin() -> void:
	if _mw_on or _map.warmed or design:
		return
	_mw_on = true
	_mw_mark = ""
	telemetry.stage_begin("harita_isit", { "menude": not map_open, "adim": _mw_i })
	if map_open:
		if _mw_cover == null:
			_build_map_cover()
		_mw_cover.visible = true
	else:
		_map.epoch_jd = Ephem.jd_of(_start_date())
		_map.visible = true
		view.visible = false


func _map_warm_tick() -> void:
	_idle_t = 0.0
	if _mw_mark != "":
		telemetry.stage("harita_isit", _mw_mark)
	if _mw_i >= MapView.WARM_NAMES.size():
		_map_warm_end(true)
		return
	_mw_mark = _map.warm_step(_mw_i)
	_mw_i += 1
	if _mw_bar != null:
		_mw_bar.value = float(_mw_i) / MapView.WARM_NAMES.size()


## done degilse yarida kesildi: son adim cizilmemis olabilir, yeniden denenir.
func _map_warm_end(done: bool) -> void:
	if not _mw_on:
		return
	_mw_on = false
	if not done:
		_mw_i = maxi(_mw_i - 1, 0)
	_map.warm_end(done)
	telemetry.stage_end("harita_isit")
	if _mw_cover != null:
		_mw_cover.visible = false
	if not map_open:
		_map.visible = false
		view.visible = true


func _build_map_cover() -> void:
	var cover := ColorRect.new()
	cover.color = Color(0.0, 0.01, 0.03)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.add_child(center)
	var vb := _vbox(12)
	center.add_child(vb)
	var l := _label(FONT_BASE)
	l.text = "Harita hazırlanıyor…"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(l)
	_mw_bar = ProgressBar.new()
	_mw_bar.min_value = 0.0
	_mw_bar.max_value = 1.0
	_mw_bar.show_percentage = false
	_mw_bar.custom_minimum_size = Vector2(420, 14)
	vb.add_child(_mw_bar)
	_map.add_child(cover)
	_mw_cover = cover


## Yeni kosu (yeni oyun, baska kayit): hazirlanan sahne artik gecersiz.
func _boot_cancel() -> void:
	if _boot == BOOT_NONE:
		return
	_boot_reset()
	telemetry.stage("onyukleme", "iptal")
	telemetry.stage_end("onyukleme")
	telemetry.stage_end("devam")


func _boot_reset() -> void:
	_boot = BOOT_NONE
	_boot_wait = false
	_boot_arts = []
	view.defer_merge = false
	view.merge_budget_ms = BaseView.MERGE_BUDGET_MS
	view.warm_stage(3)
	if _continue_button != null:
		_continue_button.disabled = false
		_continue_button.text = "Devam et"
		_boot_bar.visible = false


func _load_from(path: String, announce := true, sync := true) -> void:
	telemetry.stage("acilis", "kayit_oncesi")
	var raw: Variant = SaveGame.read(path)
	telemetry.stage("acilis", "kayit_oku")
	var loaded := SaveGame.restore(content, _content_hash, raw)
	telemetry.stage("acilis", "kayit_kur")
	if loaded.error != "":
		_toast_msg("Kayıt yüklenemedi: " + loaded.error)
		return
	_new_run()
	sim = loaded.sim
	replay = loaded.replay
	for sh in sim.ships:
		_announced["ship:%d" % sh.id] = true
	for o in sim.outposts:
		_announced["outpost:%d" % o.station_id] = true
	_has_run = true
	_saved_mark = _save_mark()
	_close_inspector()
	telemetry.stage("acilis", "kayit_diger")
	if sync:
		_sync_view(true)
	telemetry.stage("acilis", "kayit_esitle")
	_refresh()
	telemetry.stage("acilis", "kayit_yenile")
	if loaded.content_changed:
		_toast_msg("Oyun verisi değişmiş — bu koşu skor için doğrulanamaz")
	elif announce:
		_toast_msg("Yüklendi (%s)" % _clock_text(sim.tick))


## Bu kaynaklarin hepsini satan ACIK tedarikcilerden en ucuzu (birim fiyat
## toplami). Esitlikte veri sirasi: once Dunya. Yoksa "". Elle siparis acildir:
## yuk gemisi degil kapsul gelir.
func _supplier_for(rids: Array) -> String:
	var best := ""
	var best_price := 0
	for sid in content.supplier_order:
		if content.is_freighter(sid) or not sim.is_supplier_open(sid):
			continue
		var s := content.get_supplier(sid)
		var price := 0
		var ok := true
		for rid in rids:
			if not s.sells(String(rid)):
				ok = false
				break
			price += int(s.prices[rid])
		if ok and (best == "" or price < best_price):
			best = sid
			best_price = price
	return best


func _block_supplier() -> String:
	return _supplier_for(content.block_order)


## Eksik malzemeyi ismarlanabilir bir sevkiyata cevirir.
##
## Iki tavana birden uyar: DEPO bosluguna ve ROKET kapasitesine. Oyuncuyu
## sigmayacak bir siparise birakmak, en bastaki elektroliz sasikinliginin
## aynisini uretirdi — kargo dokta kilitli kalir ve sebebi gorunmez.
##
## Yapi elemani agirdir: eksik cogu zaman tek kapsule sigmaz. Plan kapsul
## kapsul doner (her biri ayri siparis); krediye sigmayan kapsuller sondan
## atilir. Hicbiri sigmiyorsa ilk kapsul yine doner: dugme bedeli gosterir,
## kapali kalir.
func _plan_block_orders() -> Array:
	var sid := _block_supplier()
	var s := content.get_supplier(sid)
	if s == null:
		return []
	var want := st().shortfall()
	var items := {}
	for rid in content.block_order:
		var need := int(want.get(rid, 0))
		if need <= 0:
			continue
		var take := mini(need, _free_space(rid))
		if take > 0:
			items[rid] = take
	var caps: Array = sim.capsule_split(sid, items)
	var out: Array = []
	var spent := 0
	for c in caps:
		var cost := sim.order_cost(sid, c)
		if not out.is_empty() and spent + cost > sim.spendable():
			break
		out.append(c)
		spent += cost
	return out


## Planin kapsullerinin toplami: { kaynak -> miktar }.
func _plan_items(caps: Array) -> Dictionary:
	var items := {}
	for c in caps:
		for rid in (c as Dictionary).keys():
			items[rid] = int(items.get(rid, 0)) + int(c[rid])
	return items


## Planin bedeli: kapsullerin tek tek bedellerinin toplami (odenecek olan).
func _plan_cost(caps: Array, supplier_id: String) -> int:
	var cost := 0
	for c in caps:
		cost += sim.order_cost(supplier_id, c)
	return cost


## Kapsul hatti "kapsül", yuk gemisi "sefer" sayilir.
func _trips_text(n: int, supplier_id: String) -> String:
	return "%d %s" % [n, "sefer" if content.is_freighter(supplier_id) else "kapsül"]


func _plan_water_order() -> Dictionary:
	var s := content.get_supplier(_supplier_for(["water"]))
	if s == null or not s.sells("water"):
		return {}
	var take := _free_space("water")
	if take <= 0:
		return {}
	return _fit_payload({ "water": take }, s)


## Dunya'dan hazir yakit. Kilogrami sudan pahali VE kargo hacmi uc kat: sivi
## hidrojen seyrektir, roketin hacmini yer. Elektroliz zinciri kurmak bu yuzden
## bir yatirimdir — marjinal maliyeti dusurur, ama once sermaye ister.
func _plan_fuel_order() -> Dictionary:
	var s := content.get_supplier(_supplier_for(["propellant"]))
	if s == null or not s.sells("propellant"):
		return {}
	var take := _free_space("propellant")
	if take <= 0:
		return {}
	return _fit_payload({ "propellant": take }, s)


## Depoda su an bos olan yer: kapasite - stok - yoldaki siparisler.
func _free_space(rid: String) -> int:
	var incoming := 0
	for o in st().orders:
		incoming += int(o.items.get(rid, 0))
	return maxi(st().capacity_of(rid) - st().amount_of(rid) - incoming, 0)


## Sevkiyati roketin tasima kapasitesine sigdirir: once orantili kucultur,
## sonra artan hacmi sirayla doldurur.
func _fit_payload(items: Dictionary, s: ContentDb.SupplierDef) -> Dictionary:
	var most := sim.supplier_payload(s.id)
	if most <= 0:
		return items
	var total := content.order_launch(items)
	if total <= most:
		return items

	var scaled := {}
	for rid in items.keys():
		scaled[rid] = int(items[rid]) * most / total
	# Orantili kuculttukten sonra kalan bosluk sirayla doldurulur; boylece
	# tabana yuvarlamadan dogan kayip geri kazanilir.
	for rid in content.block_order + ["water"]:
		if not scaled.has(rid):
			continue
		var r := content.get_resource(rid)
		if r == null or r.launch() <= 0:
			continue
		var room := most - content.order_launch(scaled)
		var step := maxi(r.scale / maxi(r.launch(), 1), 1)
		while room > 0 and int(scaled[rid]) + step <= int(items[rid]):
			scaled[rid] = int(scaled[rid]) + step
			if content.order_launch(scaled) > most:
				scaled[rid] = int(scaled[rid]) - step
				break
			room = most - content.order_launch(scaled)
	var out := {}
	for rid in scaled.keys():
		if int(scaled[rid]) > 0:
			out[rid] = int(scaled[rid])
	return out



# --------------------------------------------------------------- yardimcilar ---

func _order_tooltip(items: Dictionary, cost: int, supplier_id: String, trips := 1) -> String:
	var s := content.get_supplier(supplier_id)
	var lines: Array[String] = ["kaynak: " + s.display_name]
	for rid in items.keys():
		var r := content.get_resource(String(rid))
		var line := "%s  %s" % [_res_name(String(rid)), _fmt(int(items[rid]), String(rid))]
		if r != null and r.unit != "kg":
			line += " · %s" % _kg(content.order_launch({ rid: int(items[rid]) }) * 1000)
		lines.append(line)
	var load := sim.supplier_payload(supplier_id)
	if load > 0:
		lines.append("yük %s · %s (biri %s taşır)" % [_kg(content.order_launch(items) * 1000),
			_trips_text(trips, supplier_id), _kg(load * 1000)])
	lines.append("yol %s · toplam %s ₢" % [_span_text(s.transit_ticks), _short(cost)])
	return "\n".join(lines)


## Ayrintilardaki kredi hatti satiri: kullanilan/limit, oran, odenen faiz.
## Alcak irtifa titremesi 0..1: shake_altitude'da baslar, deorbit_altitude'da
## tam. Zaman durunca (duraklat, tasarim, dusus) titreme de durur.
func _shake_strength() -> float:
	var here := st()
	if design or TICK_RATES[_speed] == 0 or sim.deorbited or here.site_kind() != "leo":
		return 0.0
	var s := content.scenario
	var span := s.shake_altitude - s.deorbit_altitude
	if span <= 0 or here.altitude >= s.shake_altitude:
		return 0.0
	return clampf(float(s.shake_altitude - here.altitude) / span, 0.0, 1.0)


## Duran moduller: sayi ve (ipucunda) hangileri, neden. Bos da olsa satir
## yer tutar.
func _refresh_stalled_line(here: Sim) -> void:
	var names: Array[String] = []
	var count := 0
	for g in _stalled_groups(here, true):
		names.append(String(g[2]))
		count += int(g[1])
	_stalled_line.text = " " if names.is_empty() else "%d modül durdu ›" % count
	_stalled_line.tooltip_text = "\n".join(names)
	_stalled_line.set_meta("uzun_bas", true)
	if _stalled_popup.visible:
		_refresh_stalled()


## Yorunge uyarilari (yalnizca LEO): kritik irtifa, itki yetmezligi, yakitsiz itici.
## Rozet bicimi: [kisa yazi, agir mi, aciklama, gidilecek yer].
func _orbit_flags(here: Sim) -> Array:
	var out: Array = []
	if here.site_kind() != "leo":
		return out
	var s := content.scenario
	var go := _open_info.bind("yorunge")
	if here.altitude < s.critical_altitude:
		out.append([SYM_DOWN + " İrtifa kritik", true, "İrtifa %d km. %d km'de istasyon yörüngeden düşer ve oyun biter.\n"
			% [here.altitude / 1000, s.deorbit_altitude / 1000] + "İtici ekle, iticilere yakıt sağla.", go])
	var have := 0
	var dry := false
	for m in here.modules:
		if m.is_built() and content.get_module(m.def_id).thrust_altitude > 0:
			have += 1
			if m.state == Sim.ModuleState.STALLED and m.stall_reason == Sim.StallReason.NO_FUEL:
				dry = true
	if here.thrust_per_tick < here.drag_per_tick:
		out.append([SYM_DOWN + " İtici yetmiyor", true, "Hava sürüklenmesi itkiden fazla: irtifa düşüyor. %d itici gerek, %d var."
			% [here.thrusters_needed(), have], go])
	if dry and here.altitude < here.target_altitude:
		out.append([SYM_DOWN + " İtici yakıtsız", true, "İticilerin yakıtı bitti: irtifa düşüyor. Yakıt siparişi ver ya da üret.", go])
	return out


## Uyari rozetlerini kurar (degismediyse dokunmaz).
func _set_status_chips(flags: Array) -> void:
	var names: Array[String] = []
	for f in flags:
		names.append(String(f[0]))
	_status_text = " · ".join(names)
	_warn_has = not flags.is_empty()
	_warn_bad = flags.any(func(f: Array) -> bool: return bool(f[1]))
	if _status_text == _status_sig:
		return
	_status_sig = _status_text
	_clear(_status)
	for f in flags:
		var b := Button.new()
		b.text = String(f[0])
		b.theme_type_variation = "ChipBad" if bool(f[1]) else "ChipWarn"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, TOUCH_HEIGHT - 34)
		b.tooltip_text = String(f[2])
		var title := String(f[0])
		var text := String(f[2])
		var go: Callable = f[3]
		b.pressed.connect(func() -> void: _show_help(title, text, "Göster ›", go))
		_status.add_child(b)


func _credit_line_text() -> String:
	var limit := sim.credit_limit()
	if limit <= 0:
		return ""
	var used := maxi(-sim.credits, 0)
	var text := "Kredi hattı: kullanılan %s / %s ₢ · faiz yıllık %%%d, günlük ödenir" % [
		_short(used), _short(limit), content.scenario.credit_annual_permille / 10]
	if sim.interest_total > 0:
		text += " · dün %s ₢ · toplam %s ₢" % [_short(sim.interest_last), _short(sim.interest_total)]
	return text


## Kisa para: "8100 ₢", "84k ₢", "1,2M ₢".
func _money_short(v: int) -> String:
	return "%s ₢" % _short(v)


## Insaat kasayi zorlayacaksa (Sim.build_burden heavy) once sorar; degilse
## hemen yapar. Kucuk ya da isletme gelirinin kaldirabilecegi harcama sorulmaz.
func _ask_if_heavy(what: String, bill: Dictionary, ok_text: String, go: Callable) -> void:
	var b := st().build_burden(bill)
	if not bool(b["heavy"]):
		go.call()
		return
	var after0 := int(b["after"])
	var net0 := int(b["net"])
	var short := "~%s alınacak · bakiye %s olur\n" % [_money_short(int(b["cash"])), _money_short(after0)]
	if net0 > 0:
		short += "Borç ~%d günde kapanır." % Fixed.div_ceil(-after0, net0)
	else:
		short += "%s Borç kendiliğinden kapanmaz." % SYM_WARN
	if -after0 > sim.credit_limit():
		short += "\n%s Kredi limiti aşılıyor." % SYM_WARN
	var lines: Array[String] = ["%s için yaklaşık %s ₢ yapı taşı alınacak." % [what, _exact(int(b["cash"]))]]
	var bal := "Bakiye %s ₢" % _exact(sim.credits)
	if int(b["queued"]) > 0:
		bal += " · sıradaki inşaatlar için %s ₢ daha alınacak" % _exact(int(b["queued"]))
	lines.append(bal + ".")
	var after := int(b["after"])
	var net := int(b["net"])
	var debt := -after
	if net > 0:
		lines.append("İşletme geliri günde %s ₢: borç yaklaşık %d günde kapanır." % [_exact(net), Fixed.div_ceil(debt, net)])
	elif net < 0:
		lines.append("İşletme günde %s ₢ zararda: borç kendiliğinden kapanmaz." % _exact(-net))
	else:
		lines.append("Henüz düzenli işletme geliri yok: borç kendiliğinden kapanmaz.")
	lines.append("Hepsi alınınca bakiye %s ₢, kredi faizi günde ~%s ₢." % [_exact(after),
		_exact(sim.daily_interest(debt * Fixed.TICKS_PER_DAY))])
	if debt > sim.credit_limit():
		lines.append("Kredi limitini aşıyor: inşaat para gelene dek malzeme bekler.")
	_ask("Büyük harcama", short, ok_text, go, "\n".join(lines))


## Kisa sayi (NumFmt): 9999'a dek oldugu gibi, ustunde "12,3k", "1,23M".
## Para, adet, puan ve is boyle yazilir.
func _short(value: int) -> String:
	return NumFmt.short(value)


## Tam sayi, binlik noktayla: yalniz satin alma onaylarinda.
func _exact(value: int) -> String:
	return NumFmt.exact(value)


func _module_status(m: Sim.StationModule) -> String:
	var d := content.get_module(m.def_id)
	if m.state == Sim.ModuleState.PLANNED:
		return "TASARI\n" + _cost_text(d)
	if m.state == Sim.ModuleState.AWAITING:
		# Neyin eksik oldugunu SOYLE. "Malzeme bekliyor" tek basina, oyuncuyu
		# neyi ismarlayacagini tahmin etmeye birakir.
		var missing: Array[String] = []
		for rid in d.cost.keys():
			var lack := int(d.cost[rid]) - st().amount_of(String(rid))
			if lack > 0:
				missing.append("%s %s" % [_res_name(String(rid)), _short(lack)])
		return "BEKLİYOR\n" + ("eksik: " + ", ".join(missing) if not missing.is_empty() else _cost_text(d))
	if m.state == Sim.ModuleState.BUILDING:
		return "inşa %%%d\n%s" % [_pct(m.build_progress, d.build_work),
			_eta_text(d.build_work - m.build_progress, d.complex)]

	# Durum satiri yalnizca bir sey ANLATIYORSA yazilir. Bir tankin "boşta"
	# olmasi haber degil; hucrede yer kaplamasin.
	var lines: Array[String] = []
	if m.state == Sim.ModuleState.STALLED:
		lines.append("DURDU · " + _stall_text_of(st(), m))
	elif d.has_process():
		if m.state == Sim.ModuleState.RUNNING:
			lines.append("çalışıyor" if m.pace >= 1000 else "çalışıyor · hız %%%d" % maxi(m.pace / 10, 1))
		else:
			lines.append("boşta")

	if d.has_process() and _o2_warning(m) != "":
		lines.append(_o2_warning(m))
	if d.has_process() and _input_warning(m.def_id, m) != "":
		lines.append(_input_warning(m.def_id, m))
	if d.power_solar > 0:
		lines.append("+%s" % _wh(d.power_solar if st().sunlit else 0))
	if d.battery_capacity > 0 and st().battery_capacity > 0:
		lines.append("şarj %d%%" % (st().battery_charge * 100 / st().battery_capacity))
	if d.heat_reject > 0:
		lines.append("-%s ısı" % _short(d.heat_reject))
	for rid in d.storage.keys():
		lines.append("%s %s" % [_res_name(String(rid)), _fmt(st().amount_of(String(rid)), String(rid))])

	# Hucre sabit boyutludur; tasan metin kirpilir. Kirpilmadan once kesmek
	# yarim satir gostermekten iyidir — ayrinti zaten arac ipucunda.
	if lines.size() > MAX_CELL_LINES:
		lines.resize(MAX_CELL_LINES)
		lines[MAX_CELL_LINES - 1] = lines[MAX_CELL_LINES - 1] + " …"
	return "\n".join(lines)


## Bir modulun insa faturasi, hucreye sigacak kisalikta.
func _cost_text(d: ContentDb.ModuleDef) -> String:
	return _cost_items_text(d.cost)


## Kisa fatura: "Y3 M2 E4" (yapi tasi bas harfi ve adedi).
func _cost_items_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for rid in content.block_order:
		if cost.has(rid):
			parts.append("%s%s" % [_res_name(rid).substr(0, 1), _short(int(cost[rid]))])
	return "bedava" if parts.is_empty() else " ".join(parts)


## Durma sebebi ve sorunlu malzeme: "girdi yok – Oksijen", "depo dolu – Hidrojen".
func _stall_text_of(here: Sim, m: Sim.StationModule) -> String:
	var t := _stall_text(m.stall_reason)
	var names: Array[String] = []
	for rid in here.stall_items(m):
		names.append(_res_abbr(rid))
	return t if names.is_empty() else "%s – %s" % [t, ", ".join(names)]


const RES_ABBR := { "water": "H₂O", "o2": "O₂", "propellant": "Yakıt",
	"carbon": "C", "iron": "Fe", "nickel": "Ni", "pgm": "PGM", "ree": "NTE" }


## Kisa malzeme adi (durma sebeplerinde): H₂O, O₂, H₂...; yoksa tam ad.
func _res_abbr(rid: String) -> String:
	return String(RES_ABBR.get(rid, _res_name(rid)))


## Duran moduller ayni tur, sebep ve malzemeyle tek satirda toplanir:
## [[ilk modul id, sayi, metin, sebep], ...] ("3× Su Elektrolizörü — girdi yok – H₂O").
func _stalled_groups(here: Sim, short: bool) -> Array:
	var groups: Array = []
	var index := {}
	for m in here.modules:
		if not _really_stalled(m):
			continue
		var d := content.get_module(m.def_id)
		var why := _stall_text_of(here, m)
		var k: String = m.def_id + "|" + why
		if index.has(k):
			(groups[int(index[k])] as Array)[1] += 1
			continue
		index[k] = groups.size()
		groups.append([m.id, 1, (d.short_name if short else d.display_name), why, m.stall_reason])
	var out: Array = []
	for g in groups:
		var n: int = g[1]
		out.append([g[0], n, "%s%s%s %s" % ["%d× " % n if n > 1 else "", g[2], ":" if short else " —", g[3]], g[4]])
	return out


## Disaridan oksijen isteyen modulun (Metan Unitesi) uyarisi; sorun yoksa bos.
func _o2_warning(m: Sim.StationModule) -> String:
	match st().o2_source_state(m):
		1: return "⚠ O₂ yetersiz: Yakıt Ünitesi ekle ya da kendi oksijenini aç"
		2: return "⚠ O₂ kaynağı yok: Yakıt Ünitesi kur ya da kendi oksijenini aç"
	return ""


## Zengin metin satiri (renkli parcalar): yazisi degismedikce yeniden dizilmez.
func _rich(size: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_color_override("default_color", C_TEXT)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	return r


## Ayni yazi yeniden atanmaz (bbcode cozumu ve dizim pahali); telemetri sayar.
func _set_rich(r: RichTextLabel, bb: String) -> void:
	if r.text == bb:
		telemetry.count("rt_skip")
		return
	telemetry.count("rt_set")
	r.text = bb


## Duz metni bbcode icine guvenle koyar.
static func _bb_esc(s: String) -> String:
	return s.replace("[", "[lb]")


static func _bb_col(s: String, c: Color) -> String:
	return "[color=#%s]%s[/color]" % [c.to_html(false), _bb_esc(s)]


## Kaynagi olmayan girdi uyarisi; sorun yoksa bos. m verilmezse kurulacak tip
## icin (kurmadan once), verilirse yalniz girdi yuzunden duruyorsa.
func _input_warning(mid: String, m: Sim.StationModule = null) -> String:
	if m != null and not (m.state == Sim.ModuleState.STALLED and m.stall_reason == Sim.StallReason.INPUT):
		return ""
	if m != null and _o2_warning(m) != "":
		return ""
	var miss := st().missing_inputs(mid, m)
	if miss.is_empty():
		return ""
	var names: Array[String] = []
	var tips: Array[String] = []
	for rid in miss:
		names.append(_res_name(rid))
		for s in sim.all_stations():
			if s != st() and s.amount_of(rid) > 0:
				tips.append("%s üssünde var, gemiyle getir" % _station_name(s.station_id))
				break
		if st().can_buy(rid):
			tips.append("satın al (Sipariş)")
		var maker := _maker_of(rid)
		if maker != "":
			tips.append("%s kur" % content.get_module(maker).display_name)
		if rid == "o2" and content.get_module(mid).process.option != null:
			tips.append(content.get_module(mid).process.option_name.to_lower() + " seçeneğini aç")
	var t := "⚠ Dikkat: %s bu üste yok" % ", ".join(names)
	if not tips.is_empty():
		t += ": " + " ya da ".join(tips)
	return t


## Bu istasyonda kurulabilen (kilidi acik), kaynagi ureten ilk modul tipi.
func _maker_of(rid: String) -> String:
	for mid in content.modules.keys():
		var d := content.get_module(String(mid))
		if d.tier == 1 and _fits_here(d.id) and st().module_unlocked(d.id) \
				and Sim.proc_makes(d.process, rid):
			return d.id
	return ""


## Durma sebebinin kisa karsiligi. Oyuncunun ekranda okuyup ne yapacagini
## anlayabilmesi gerekir; "DURDU" tek basina hata gibi gorunuyor.
func _stall_text(reason: int) -> String:
	match reason:
		Sim.StallReason.INPUT: return "girdi yok"
		Sim.StallReason.OUTPUT_FULL: return "depo dolu"
		Sim.StallReason.POWER: return "enerji yetmiyor"
		Sim.StallReason.HEAT: return "ısı atılamıyor"
		Sim.StallReason.BLACKOUT: return "karartma"
		Sim.StallReason.OVERHEAT: return "aşırı ısınma"
		Sim.StallReason.NO_FUEL: return "yakıt yok"
		Sim.StallReason.NO_BERTH: return "iskele dolu"
		Sim.StallReason.RESERVE: return "rezerv: depoda %10 kalır"
		_: return "bilinmiyor"


func _module_tooltip(d: ContentDb.ModuleDef, warn := false) -> String:
	var lines: Array[String] = []
	var miss: Array[String] = st().missing_inputs(d.id) if warn else ([] as Array[String])
	lines.append(d.display_name)
	if d.description != "":
		lines.append(d.description)
	lines.append("kurulum %s%s" % [_work_text(d.build_work, d.complex), " · basınçlı" if d.pressurized else ""])
	if d.maint_interval > 0:
		lines.append("bakım payı: bir robotun %s kadarı" % _share_text(float(st().maint_of(d.id)) / content.scenario.robot_rate))
	if d.robots > 0:
		lines.append("%d yerleşik robot" % d.robots)
	if d.robot_slots > 0:
		lines.append("%d robot yuvası" % d.robot_slots)
	if d.crew_capacity > 0:
		lines.append("%d kişilik kalıcı ekip" % d.crew_capacity)
	if d.has_process():
		var p := d.process
		for rid in p.inputs.keys():
			lines.append("girdi  %s %s%s" % [_res_name(String(rid)), _fmt(int(p.inputs[rid]), String(rid)),
				"  ⚠ bu üste yok" if miss.has(String(rid)) else ""])
		for rid in p.outputs.keys():
			lines.append("çıktı  %s %s" % [_res_name(String(rid)), _fmt(int(p.outputs[rid]), String(rid))])
		if p.credits_per_cycle > 0:
			lines.append("gelir  %s ₢ / çevrim" % _short(p.credits_per_cycle))
		lines.append("çevrim %d tick · %s · %s ısı/tick" % [
			p.cycle_ticks, _wh(p.energy_per_cycle), _short(p.heat_per_tick)])
		if p.fallback != null:
			lines.append("çıktı deposu dolunca: " + _recipe_line(d, p.fallback))
		if p.option != null:
			lines.append("%s seçeneği: %s" % [p.option_name, _recipe_line(d, p.option)])
	if d.needs_berth:
		lines.append("çevrim boyunca bir iskele tutar")
	if d.power_use > 0:
		lines.append("tüketim %s/tick" % _wh(d.power_use))
	if d.power_solar > 0:
		lines.append("üretim %s/tick (güneşte)" % _wh(d.power_solar))
	if d.heat_reject > 0:
		lines.append("ısı atımı %s/tick" % _short(d.heat_reject))
	if d.drag_area > 0:
		lines.append("sürükleme alanı %d" % d.drag_area)
	if not miss.is_empty():
		lines.append(_input_warning(d.id))
	return "\n".join(lines)


## Is miktari: "12.000 iş (karmaşık)".
func _work_text(work: int, complex: bool) -> String:
	if work <= 0:
		return "anında"
	return "%s iş%s" % [_short(work), " (karmaşık)" if complex else ""]


func _pct(done: int, total: int) -> int:
	return 100 if total <= 0 else clampi(done * 100 / total, 0, 100)


## Kalan isin bu istasyonun su anki is gucuyle tahmini suresi.
func _eta_text(work: int, complex: bool) -> String:
	var s := content.scenario
	var build: Array = st().staff_split(true)["build"]
	var rate := int(build[0]) * s.crew_rate / 1000
	rate += int(build[1]) * (s.robot_complex_rate if complex else s.robot_rate) / 1000
	if rate <= 0:
		return "işçi yok"
	return "≈ " + _span_text(maxi(work, 0) / rate + 1)


func _res_name(rid: String) -> String:
	var r := content.get_resource(rid)
	return rid if r == null else r.display_name


## Uretici modulun tarifi tek satir: "9 kg Su → 1 kg H₂ + 8 kg O₂ · 10 dk · 50 kWh".
## miss verilirse (bbcode) o girdiler kirmizi; brief: sure ve enerji yazilmaz.
func _recipe_line(d: ContentDb.ModuleDef, proc: ContentDb.ProcessDef = null,
		miss: Array = [], brief := false) -> String:
	var p := d.process if proc == null else proc
	var ins: Array[String] = []
	for rid in p.inputs.keys():
		var t := "%s %s" % [_fmt_short(int(p.inputs[rid]), String(rid)), _res_abbr(String(rid))]
		ins.append("[color=#%s]%s[/color]" % [C_DOT_BAD.to_html(false), t] if miss.has(String(rid)) else t)
	var outs: Array[String] = []
	for rid in p.outputs.keys():
		outs.append("%s %s" % [_fmt_short(int(p.outputs[rid]), String(rid)), _res_abbr(String(rid))])
	if p.refines != "":
		var parts: Array[String] = []
		for rid in p.refined():
			parts.append(_res_name(rid))
		outs.append("/".join(parts) + " (tenöre göre)")
	if p.credits_per_cycle > 0:
		outs.append("%s ₢" % _short(p.credits_per_cycle))
	var line := " + ".join(ins) if not ins.is_empty() else "—"
	line += " → " + (" + ".join(outs) if not outs.is_empty() else "—")
	if brief:
		return line
	var mins := p.cycle_ticks * 60 / Fixed.TICKS_PER_HOUR
	line += " · %s" % ("%d dk" % mins if mins < 60 else "%d sa" % (mins / 60) if mins % 60 == 0 else "%d sa %d dk" % [mins / 60, mins % 60])
	if p.energy_per_cycle > 0:
		line += " · %s%s" % [SYM_POWER, _wh(p.energy_per_cycle)]
	return line


## Wh/tick degerini guc olarak yazar (1 tick = 1 dakika, yani Wh/tick x 60 = W):
## "950 kW", "82,2 MW". Isi da ayni birimle gosterilir: radyator karsilastirmasi
## icin tek olcek.
func _kw(wh_per_tick: int) -> String:
	return NumFmt.short(wh_per_tick * 60, 1000, NumFmt.POWER)


## Iki guc degeri tek birimle: "82,2 / 93,2 MW".
func _kw_pair(a_wh_per_tick: int, b_wh_per_tick: int) -> String:
	return NumFmt.pair(a_wh_per_tick * 60, b_wh_per_tick * 60, 1000, NumFmt.POWER)


## Geminin kW cinsinden verilmis degeri.
func _kw_of(kw: int) -> String:
	return NumFmt.short(kw, 1, NumFmt.POWER)


## Kisa gosterim (eski ad; _fmt ile ayni).
func _fmt_short(value: int, rid: String) -> String:
	return _fmt(value, rid)


## Ic tamsayi degeri gosterim birimine cevirir (NumFmt, kayan nokta yok):
## kutle "850 kg", "12,3 t", "1,21 kt"; adet "462k".
func _fmt(value: int, rid: String) -> String:
	var r := content.get_resource(rid)
	if r == null or r.scale <= 1:
		return NumFmt.short(value)
	if r.unit == "kg":
		return NumFmt.short(value, r.scale, NumFmt.MASS)
	return "%s %s" % [NumFmt.short(value, r.scale), r.unit]


## Gram cinsinden kutle: "850 kg", "12,3 t".
func _kg(grams: int) -> String:
	return NumFmt.short(grams, 1000, NumFmt.MASS)


# ------------------------------------------------------------------ bilim ---
# docs/14, docs/05 "Tek bilim": iki sekme (Arastirma · Kesif). Arastirma tek
# agac ve tek siradir; enstitu de cekirdek de yoksa agac gri gorunur ve kutu
# "Laboratuvar yok" deyip kurma yollarini gosterir.

const SciTreeView := preload("res://game/sci_tree.gd")
const SCI_TAB_NAMES := { "A": "Araştırma", "K": "Keşif" }
const SCI_BUDGET_STEP := 100


func _build_science() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(0.02, 0.03, 0.06), Color(0.02, 0.03, 0.06), 0))
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.visible = false
	_ui.add_child(panel)
	_sci = panel
	_sci_ground = GroundSceneScript.new()
	_sci_ground.backdrop = true
	_sci_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_sci_ground)
	_sci_shade = ColorRect.new()
	_sci_shade.color = Color(0.02, 0.03, 0.06, 0.62)
	_sci_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_sci_shade)
	var vb := _vbox(12)
	panel.add_child(_margin(vb, 24, 28))
	var head := _hbox(12)
	vb.add_child(head)
	var title := _label(FONT_TITLE)
	title.text = "Bilim"
	head.add_child(title)
	_sci_status = _label(FONT_SMALL, C_DIM)
	_sci_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sci_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sci_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(_sci_status)
	var tabs := _hbox(10)
	vb.add_child(tabs)
	for p in SCI_TAB_NAMES.keys():
		var b := _button(SCI_TAB_NAMES[p], _set_sci_tab.bind(p))
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(b)
		_sci_tabs[p] = b
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_sci_scroll = scroll
	var page := _vbox(14)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	# Is gucu iki sekmede de durur; sayfayla kayar. Tamami akordeon:
	# bilim/gozlem cubugu, siparis ve kurma dugmeleri. Bilim ve taramanin kendi
	# eksikleri altindaki kutuda.
	# _sci_body her yenilemede bosaltildigi icin onun disinda durur.
	_sci_work = _add_work_view(page, scroll)
	_share_box = _vbox(8)
	(_sci_work["body"] as Control).add_child(_share_box)
	(_sci_work["body"] as Control).move_child(_share_box, 0)
	var notes := _card(page)
	_sci_notes_card = _card_of(notes)
	notes.add_child(_wrap_label("Bilim ve gözlem", FONT_SMALL, C_ACCENT))
	_sci_notes = _wrap_label("", FONT_SMALL, C_CAUTION)
	notes.add_child(_sci_notes)
	_sci_body = _vbox(14)
	_sci_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(_sci_body)
	_sci_detail = _panel()
	_sci_detail.visible = false
	vb.add_child(_sci_detail)
	var dvb := _vbox(8)
	_sci_detail.add_child(_margin(dvb, 20, 14))
	_sci_detail_label = RichTextLabel.new()
	_sci_detail_label.bbcode_enabled = true
	_sci_detail_label.fit_content = true
	_sci_detail_label.scroll_active = false
	_sci_detail_label.add_theme_font_size_override("normal_font_size", FONT_SMALL)
	_sci_detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dvb.add_child(_sci_detail_label)
	_sci_detail_actions = _flow()
	dvb.add_child(_sci_detail_actions)
	_sci_msg = _label(FONT_SMALL, C_ACCENT)
	_sci_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sci_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sci_msg.visible = false
	vb.add_child(_sci_msg)
	var row := _hbox(10)
	vb.add_child(row)
	row.add_child(_button("◂ İstasyon", _close_science))


## Dunya'dan yeni kapsul istendiyse Bilim > Arastirma arka planinda roket kalkar.
## Yalnizca gosterim: oyun durumuna dokunmaz. Gorunmezken kalkis harcanmaz.
func _watch_launches() -> void:
	if sim == null or _sci_ground == null:
		return
	var newest := 0
	for o in sim.orders:
		if (o as Sim.Order).supplier_id == content.supplier_order[0]:
			newest = maxi(newest, (o as Sim.Order).id)
	if newest <= _launch_seen:
		# Yeni oyun ya da yukleme: kimlikler bastan baslar.
		_launch_seen = mini(_launch_seen, newest) if newest > 0 else _launch_seen
		return
	_launch_seen = newest
	var now := Time.get_ticks_msec()
	if _sci_ground.is_visible_in_tree() and now - _launch_last_ms >= LAUNCH_GAP_MS:
		if _sci_ground.launch_backdrop():
			_launch_last_ms = now


func _open_science() -> void:
	if design or _sci_open:
		return
	_close_map()
	_close_ship()
	_close_inspector()
	_sci_open = true
	_sci.visible = true
	view.visible = false
	_view_bar.visible = false
	_sci_key = ""
	_refresh_science()


func _open_science_tab(place: String) -> void:
	_sci_tab = place if SCI_TAB_NAMES.has(place) else "A"
	_sci_selected = ""
	_close_map()
	_open_science()


func _close_science() -> void:
	if not _sci_open:
		return
	_sci_open = false
	_sci.visible = false
	view.visible = true
	_view_bar.visible = true


func _set_sci_tab(place: String) -> void:
	if place != _sci_tab:
		_sci_selected = ""
	_sci_tab = place
	_sci_key = ""
	_refresh_science()


func _select_sci(node_id: String) -> void:
	_sci_selected = "" if _sci_selected == node_id else node_id
	_sci_key = ""
	_refresh_science()


## Bilim dugmesinin isareti: puan verecek bir yer var ama siradaki isi yok.
func _science_idle() -> bool:
	if ((sim.institute_level > 0 and sim.institute_budget > 0) or sim.has_rd_core()) and not sim.research_active():
		return true
	for sh in sim.research_ships():
		if sim.ship_anomaly(sh) == null:
			return true
	return false


func _refresh_science() -> void:
	_refresh_share()
	_refresh_work_views()
	_sci_ground.visible = _sci_tab == "A"
	_sci_shade.visible = _sci_ground.visible
	if _staff_drag:
		return
	var ships: Array[String] = []
	for sh in sim.ships:
		if sim.is_research_ship(sh):
			ships.append("%d:%d:%s:%d:%s" % [sh.id, sh.state, sh.target, sh.at, sh.recall])
	# Agac yalniz bunlarla degisir; suren arastirmanin puani _sci_live ile yazilir.
	var tree_key := "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%d|%d|w%d" % [_sci_tab, _sci_selected, str(sim.research),
		str(sim.research_progress.keys().filter(func(id: String) -> bool: return sim.research_points(id) > 0)),
		str(sim.research_queue), sim.has_rd_core(), str(sim.rd_bonus_fields()),
		str(sim.anomalies_solved), sim.institute_level > 0,
		sim._first_researchable(),
		sim.observatory_count(), sim.known_anomalies().size(), int(_sci_avail_width() / 40.0)]
	var key := "%s|%d|%d|%d|%s|%d|%s|%s|%d|%s" % [tree_key,
		sim.institute_level, sim.institute_budget, sim.institute_upgrade_at, sim.institute_unpaid,
		sim.credits / 1000, str(sim.research_rate),
		",".join(ships), sim.orbit_points(), str(sim.anomaly_progress)] \
		+ ("|" + _sci_scan_key() if _sci_tab == "K" else "")
	var same_tree := _sci_key != "" and tree_key == _sci_tree_key
	if key == _sci_key or (same_tree and Time.get_ticks_msec() - _sci_built_ms < LIST_REBUILD_MS):
		if _sci_live_tick != sim.tick:
			_sci_live_tick = sim.tick
			for f in _sci_live + _sci_tree_live:
				f.call()
		return
	_sci_key = key
	_sci_tree_key = tree_key
	_sci_built_ms = Time.get_ticks_msec()
	_sci_live.clear()
	_sci_live_tick = sim.tick
	for p in _sci_tabs.keys():
		(_sci_tabs[p] as Button).set_pressed_no_signal(p == _sci_tab)
	_sci_status.text = "%s\n%s puan/sa · anomali %d/%d" % [_clock_text(sim.tick),
		_short(sim.research_rate), sim.anomalies_solved.size(), content.anomaly_order.size()]
	_hold_sci_tree()
	var tree: Control = _sci_tree if same_tree and _sci_tab != "K" and is_instance_valid(_sci_tree) else null
	if tree != null:
		_sci_body.remove_child(tree)
	_clear(_sci_body)
	_sci_tree = null
	if _sci_tab == "K":
		_sci_tree_live.clear()
		# Kesfin agaci yok: tarama, gozlemevleri, bulunan adaylar, anomaliler.
		_sci_discovery()
		_sci_refresh_detail()
		return
	var lab := _sci_lab_box()
	_sci_queue_box()
	if tree == null:
		var page := _sci_live.duplicate()
		_sci_live.clear()
		tree = _sci_tree_view()
		_sci_tree_live = _sci_live
		_sci_live = page
	else:
		for f in _sci_tree_live:
			f.call()
	_sci_body.add_child(tree)
	_sci_tree = tree
	_sci_tree_tab = _sci_tab
	if not lab:
		# Laboratuvar yok: agac gri, yine de dokunulup okunabilir.
		tree.modulate = Color(1, 1, 1, 0.42)
	_sci_refresh_detail()


var _sci_tree: Control                ## acik sekmenin agaci
var _sci_tree_tab := ""
var _sci_cards: Dictionary = {}       ## agactaki kartlar: arastirma id -> dugme
var _sci_hold_y := 0.0                ## agacin ekranda kalacagi yer
var _sci_hold := 0                    ## bu kadar kare daha yerinde tutulur


## Sira uzayip kisalinca agac ekranda yerinden oynamasin: yeniden kurulmadan
## once yeri alinir. Agac ekranda degilse (sayfanin basina bakiliyorsa) tutulmaz.
func _hold_sci_tree() -> void:
	if _sci_hold > 0:
		return
	if _sci_tree == null or not is_instance_valid(_sci_tree) or not _sci_tree.is_visible_in_tree() \
			or _sci_tree_tab != _sci_tab:
		return
	if not _sci_tree.get_global_rect().intersects(_sci_scroll.get_global_rect()):
		return
	_sci_hold_y = _sci_tree.global_position.y
	_sci_hold = 3
	if not RenderingServer.frame_pre_draw.is_connected(_keep_sci_tree):
		RenderingServer.frame_pre_draw.connect(_keep_sci_tree)


## Dizim bittikten sonra, cizimden hemen once: fark kadar kaydirir. Sayfa ayni
## karede elle de oynatilir, yoksa agac bir kare sicrardi.
func _keep_sci_tree() -> void:
	_sci_hold -= 1
	if _sci_hold <= 0:
		RenderingServer.frame_pre_draw.disconnect(_keep_sci_tree)
	if _sci_tree == null or not is_instance_valid(_sci_tree) or not _sci_tree.is_visible_in_tree():
		return
	var off := roundi(_sci_tree.global_position.y - _sci_hold_y)
	if off == 0:
		return
	var before := _sci_scroll.scroll_vertical
	_sci_scroll.scroll_vertical = before + off
	(_sci_scroll.get_child(0) as Control).position.y -= _sci_scroll.scroll_vertical - before


const SCI_CARD := Vector2(380, 128)
const SCI_GAP := Vector2(84, 18)


## Agac: soldan saga on kosul derinligi (sutun), sutunda kartlar ust ustedir.
## Kartin yeri ebeveynlerinin hizasina cekilir. Butun dugumler tek agactadir.
func _sci_tree_view() -> Control:
	var ids: Array[String] = []
	ids.assign(content.science_order)
	var shown := {}
	for nid in ids:
		shown[nid] = true
	# Hicbir bagi olmayanlar agacta yer kaplamasin: altta ayri izgara.
	var linked := {}
	for nid in shown.keys():
		for r in content.get_science(nid).requires:
			var rid := String(r["node"])
			if shown.has(rid):
				linked[nid] = true
				linked[rid] = true
	var alone: Array[String] = []
	for nid in ids:
		if not linked.has(nid):
			alone.append(nid)
			shown.erase(nid)
	# Derinlik: gosterilen on kosullarin en derini + 1.
	var depth := {}
	var order: Array = content.science_order
	for _pass in shown.size():
		var changed := false
		for nid in shown.keys():
			var dp := 0
			for r in content.get_science(nid).requires:
				var rid := String(r["node"])
				if shown.has(rid):
					dp = maxi(dp, int(depth.get(rid, 0)) + 1)
			if int(depth.get(nid, -1)) != dp:
				depth[nid] = dp
				changed = true
		if not changed:
			break
	var cols: Array = [[]]
	for nid in order:
		if not shown.has(nid):
			continue
		var c := int(depth[nid])
		while cols.size() <= c:
			cols.append([])
		(cols[c] as Array).append(nid)
	# Ilk sutun alan sirasinda; sonrakiler ebeveynlerinin ortalama y'sine gore.
	var fields: Array = content.science.fields.keys()
	(cols[0] as Array).sort_custom(func(x: String, y: String) -> bool:
		var fx := fields.find(content.get_science(x).field)
		var fy := fields.find(content.get_science(y).field)
		return fx < fy or (fx == fy and order.find(x) < order.find(y)))
	var ypos := {}
	var tree := SciTreeView.new()
	var cards := {}
	var height := 0.0
	var avail := _sci_avail_width()
	var vertical := cols.size() * (SCI_CARD.x + SCI_GAP.x) - SCI_GAP.x > avail
	if vertical:
		# Yatay sigmiyor (telefon): girintili liste. Yatay kaydirma olmaz.
		height = _sci_layout_list(tree, cols, depth, cards, avail)
	for c in (0 if vertical else cols.size()):
		var want := {}
		for nid in cols[c]:
			var sum := 0.0
			var cnt := 0
			for r in content.get_science(nid).requires:
				var rid := String(r["node"])
				if ypos.has(rid):
					sum += float(ypos[rid])
					cnt += 1
			want[nid] = sum / cnt if cnt > 0 else 0.0
		if c > 0:
			(cols[c] as Array).sort_custom(func(x: String, y: String) -> bool:
				return float(want[x]) < float(want[y]) or (float(want[x]) == float(want[y]) and order.find(x) < order.find(y)))
		var y := 0.0
		for nid in cols[c]:
			y = maxf(y, float(want[nid]) if c > 0 else y)
			ypos[nid] = y
			var card := _sci_card(nid)
			card.position = Vector2(c * (SCI_CARD.x + SCI_GAP.x), y)
			card.size = SCI_CARD
			tree.add_child(card)
			cards[nid] = card
			y += SCI_CARD.y + SCI_GAP.y
		height = maxf(height, y)
	# On kosul cizgileri: bitmis on kosuldan yesil, secili dugumunkiler turuncu.
	for nid in cards.keys():
		for r in content.get_science(nid).requires:
			var rid := String(r["node"])
			if not cards.has(rid) or (vertical and tree.list_parent.get(nid, "") != rid):
				continue
			var col := Color(C_DIM, 0.45)
			var w := 2.0
			if sim.research_level(rid) >= int(r["level"]):
				col = Color(C_OK, 0.65)
			if _sci_selected == nid or _sci_selected == rid:
				col = C_ACCENT
				w = 4.0
			tree.edges.append({ "from": cards[rid], "to": cards[nid], "color": col, "width": w })
	_sci_cards = cards
	tree.custom_minimum_size = Vector2(avail if vertical else cols.size() * (SCI_CARD.x + SCI_GAP.x) - SCI_GAP.x, height)
	var box := _vbox(10)
	if not cards.is_empty():
		var h := _label(FONT_SMALL, C_DIM)
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.text = "Araştırma ağacı"
		box.add_child(h)
		# Agac ekrana sigar (sigmazsa girintili liste olur); dikey kaydirma
		# disaridaki listenindir.
		tree.custom_minimum_size.y = height + 12
		box.add_child(tree)
	if not alone.is_empty():
		var h2 := _label(FONT_SMALL, C_DIM)
		h2.text = "İyileştirmeler"
		box.add_child(h2)
		var flow := _flow()
		box.add_child(flow)
		for nid in alone:
			var card := _sci_card(nid)
			card.custom_minimum_size = Vector2(avail, 72) if vertical else SCI_CARD
			if vertical:
				card.alignment = HORIZONTAL_ALIGNMENT_LEFT
			flow.add_child(card)
	return box


## Agactaki kart: ad ve durum.
func _sci_card(nid: String) -> Button:
	var b := _button(_sci_card_text(nid), _select_sci.bind(nid), SCI_CARD)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.clip_text = false
	b.toggle_mode = true
	b.set_pressed_no_signal(nid == _sci_selected)
	b.add_theme_font_size_override("font_size", FONT_SMALL)
	_sci_add_fill(b, nid)
	if _sci_receiving(nid):
		var fill: Control = b.get_node("SciFill")
		_sci_live.append(func() -> void:
			b.text = _sci_card_text(nid)
			fill.queue_redraw())
	if sim.research_done(nid):
		b.add_theme_color_override("font_color", C_OK)
	elif sim.is_queued(nid) and sim.research_blocker(nid) != "":
		# Sirada ama puan alamiyor: kirmizi, nedeni sirada ve ayrintida.
		b.add_theme_color_override("font_color", C_WARN)
	elif sim.is_queued(nid):
		# Arastirma sirasinda: acik turuncu yazi.
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, C_SCI_QUEUED)
	elif not sim.is_queued(nid) and sim.queue_blocker(nid) != "":
		b.add_theme_color_override("font_color", C_DIM)
	return b


const C_SCI_QUEUED := Color(1.0, 0.74, 0.45)
const C_SCI_FILL := Color(0.14, 0.33, 0.56, 0.95)   ## arastirma ilerlemesi: koyu bilim mavisi
const C_SCI := Color(0.55, 0.8, 1.0)                 ## arastirmayla acilacak modulun yazisi


## Kart zemini soldan saga arastirma yuzdesiyle dolar; biten dugum tam dolu.
## Dugmenin kendi zemini saydamlasir, zemini ve dolguyu arkadaki cizer.
func _sci_add_fill(b: Button, nid: String) -> void:
	# Secili (basili) kartin turuncu zemini dolguyu griye bogardi: secim
	# yalniz kenarlikla belli olur.
	for k in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb := _ui.get_theme_stylebox(k, "Button").duplicate() as StyleBoxFlat
		if sb == null:
			return
		sb.bg_color.a = 0.0
		b.add_theme_stylebox_override(k, sb)
	_add_fill_under(b, _sci_fill_frac.bind(nid))


## Kontrolun zeminine kart altligi ve ilerleme dolgusu cizer (bilim kartlari,
## insaat sirasi, tarama). frac 0..1 doner; tazelemek icin "SciFill".queue_redraw().
func _add_fill_under(c: Control, frac: Callable) -> Control:
	var base := _sci_base_style()
	var fill_box := base.duplicate() as StyleBoxFlat
	fill_box.bg_color = C_SCI_FILL
	fill_box.border_width_left = 0
	fill_box.border_width_right = 0
	fill_box.border_width_top = 0
	fill_box.border_width_bottom = 0
	var under := Control.new()
	under.name = "SciFill"
	under.show_behind_parent = true
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	under.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.add_child(under)
	under.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, under.size)
		under.draw_style_box(base, r)
		var f: float = frac.call()
		if f > 0.0:
			under.draw_style_box(fill_box, Rect2(r.position, Vector2(maxf(r.size.x * f, 12.0), r.size.y))))
	return under


## Yazinin zeminine ilerleme dolgusu; yaziya kart gibi ic bosluk verir.
func _fill_label(l: Label, frac: Callable) -> Control:
	var pad := StyleBoxEmpty.new()
	pad.content_margin_left = 14
	pad.content_margin_right = 14
	pad.content_margin_top = 8
	pad.content_margin_bottom = 8
	l.add_theme_stylebox_override("normal", pad)
	return _add_fill_under(l, frac)


## Temanin dugme zemini (bilim karti dolgusunun altligi).
var _sci_base_box: StyleBoxFlat


func _sci_base_style() -> StyleBoxFlat:
	if _sci_base_box == null:
		_sci_base_box = (_ui.get_theme_stylebox("normal", "Button") as StyleBoxFlat).duplicate()
	return _sci_base_box


## Dugumun arastirma orani 0..1: biten 1; surende suren seviyenin puani
## (yazidaki "0 / 600 puan" ile ayni).
func _sci_fill_frac(nid: String) -> float:
	if sim.research_done(nid):
		return 1.0
	var cost := sim.research_cost(nid)
	return 0.0 if cost <= 0 else clampf(float(_sci_points_now(nid)) / cost, 0.0, 1.0)


## Agacin sigacagi genislik (mantiksal piksel).
## Ekrandan olculur, sayfadan degil: sayfa agac kadar genisler, ekran bir an
## yan donunce genis kalan agac sayfayi, sayfa da agaci genis tutardi.
func _sci_avail_width() -> float:
	return maxf(_ui.get_rect().size.x - 100.0, 240.0)


const SCI_INDENT := 26.0              ## girintili listede bir derinlik (px)
const SCI_ROW_GAP := 12.0


## Dar ekran: girintili liste. Her kart en derin on kosulunun altinda bir girinti
## iceridedir, dirsek cizgi ikisini baglar. Diger on kosullar kartin altinda
## "+ ad" satiridir; dokununca o karta gider. Doner: toplam yukseklik.
func _sci_layout_list(tree: Control, cols: Array, depth: Dictionary, cards: Dictionary, avail: float) -> float:
	var parent := {}
	var kids := {}
	for col in cols:
		for nid in col:
			var best := ""
			for r in content.get_science(nid).requires:
				var rid := String(r["node"])
				if depth.has(rid) and (best == "" or int(depth[rid]) > int(depth[best])):
					best = rid
			if best != "":
				parent[nid] = best
				if not kids.has(best):
					kids[best] = []
				(kids[best] as Array).append(nid)
	var font := _ui.get_theme_font("font", "Button")
	var stack: Array = (cols[0] as Array).duplicate()
	stack.reverse()
	var y := 0.0
	while not stack.is_empty():
		var nid: String = stack.pop_back()
		var below: Array = (kids.get(nid, []) as Array).duplicate()
		below.reverse()
		stack.append_array(below)
		var x := int(depth[nid]) * SCI_INDENT if parent.has(nid) else 0.0
		var card := _sci_card(nid)
		var w := avail - x
		var h := maxf(font.get_multiline_string_size(card.text, HORIZONTAL_ALIGNMENT_LEFT, w - 44.0, FONT_SMALL).y + 26.0, 66.0)
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.custom_minimum_size = Vector2(0, h)
		card.position = Vector2(x, y)
		card.size = Vector2(w, h)
		tree.add_child(card)
		cards[nid] = card
		y += h
		for r in content.get_science(nid).requires:
			var rid := String(r["node"])
			if rid == parent.get(nid, "") or not depth.has(rid):
				continue
			var link := Button.new()
			link.theme_type_variation = "FoldButton"
			link.focus_mode = Control.FOCUS_NONE
			link.alignment = HORIZONTAL_ALIGNMENT_LEFT
			link.clip_text = true
			link.text = "+ %s ›" % _sci_card_name(rid)
			link.add_theme_font_size_override("font_size", FONT_SMALL)
			link.add_theme_color_override("font_color", C_OK if sim.research_level(rid) >= int(r["level"]) else C_DIM)
			link.pressed.connect(_sci_jump.bind(rid))
			link.position = Vector2(x + 16.0, y)
			link.size = Vector2(w - 16.0, 44.0)
			tree.add_child(link)
			y += 44.0
		y += SCI_ROW_GAP
	tree.set("list_parent", parent)
	return maxf(y - SCI_ROW_GAP, 0.0)


## Listedeki diger on kosul: onu secer ve ekrana getirir.
func _sci_jump(nid: String) -> void:
	_sci_selected = nid
	_sci_key = ""
	_refresh_science()
	# Agac yeniden kurulurken birkac kare yerinde tutulur (_hold_sci_tree).
	await get_tree().process_frame
	while _sci_hold > 0:
		await get_tree().process_frame
	if _sci_open and _sci_cards.has(nid) and is_instance_valid(_sci_cards[nid]):
		_sci_scroll.ensure_control_visible(_sci_cards[nid])


## Kartin adi: bitmis dugumde basta onay isareti (renk de yesil).
func _sci_card_name(nid: String) -> String:
	return ("✓ " if sim.research_done(nid) else "") + content.get_science(nid).name


func _sci_card_text(nid: String) -> String:
	var state := _sci_state_text(nid)
	return _sci_card_name(nid) + ("" if state == "" else "\n" + state)


## Kartin ikinci satiri: oyuncunun dilinde durum.
func _sci_state_text(nid: String) -> String:
	var n := content.get_science(nid)
	var lv := sim.research_level(nid)
	if sim.research_done(nid):
		return "" if n.kind == "K" else "Seviye %d/%d" % [lv, n.levels]
	var parts: Array[String] = []
	if n.kind == "A":
		parts.append("Seviye %d/%d" % [lv, n.levels])
	elif n.kind == "T":
		parts.append("Seviye %d" % lv)
	var pts := _sci_points_now(nid)
	if pts > 0:
		parts.append("%%%d" % _pct(pts, sim.research_cost(nid)))
	var q: Array = sim.research_queue
	if q.has(nid):
		parts.append("sırada %d." % (q.find(nid) + 1))
	elif sim.research_blocker(nid) == "anomaly":
		parts.append("(anomali çözülmeli)")
	elif not sim.research_prereqs_met(nid):
		pass    # gri renk yeter
	elif sim.queue_blocker(nid) != "":
		parts.append(("%s gerekli" % content.get_module(n.addon).short_name) if sim._lab_blocker(nid) == "addon"
			else "laboratuvar gerekli")
	elif pts == 0:
		parts.append("%s puan" % _short(sim.research_cost(nid)))
	return " · ".join(parts)


## Kutunun "?" metni (laboratuvar ya da arastirma gemisi).
var _sci_lab_help := ""


func _sci_lab_frame(host: Control, title: String) -> Array:
	var box := _vbox(8)
	host.add_child(box)
	var text := _label(FONT_SMALL)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_with_help(text, title, func() -> String: return _sci_lab_help))
	var acts := _flow()
	box.add_child(acts)
	return [text, acts]


## Arastirma puaninin iki kaynagi tek kutuda: Dunya enstitusu (kredi -> puan)
## ve yorunge ARGE cekirdekleri (otonomi + arastirmacilar). Ikisi de ayni siraya
## puan verir. Biri bile varsa true.
func _sci_lab_box() -> bool:
	var frame := _sci_lab_frame(_sci_body, "Araştırma puanı")
	var text: Label = frame[0]
	var acts: HFlowContainer = frame[1]
	var sc := content.science
	var has_inst := sim.institute_level > 0
	var has_core := sim.has_rd_core()
	var lines: Array[String] = []
	_sci_lab_help = "Araştırma puanı iki yerden gelir ve aynı sıraya gider.\n" \
		+ "Dünya'daki ARGE enstitüsü saatlik bütçeyi puana çevirir (%d ₢ = 1 puan). Kredi yetmezse o saat puan vermez; sırada araştırılabilecek bir şey yoksa bütçe harcanmaz.\n" % sc.credits_per_point \
		+ "Yörüngedeki ARGE çekirdeği kendi başına saatte %d puan üretir, çalışan her araştırmacı %d puan ekler (Büyük ve Dev çekirdekte araştırmacı başına %%10 ve %%20 fazla). Kaç kişinin çalışacağını üstteki iş gücü çubuğu belirler. Android robotlar araştırmasından sonra robotlar da araştırmacı olur.\n" % [
			sc.autonomy_per_hour, sc.crew_per_hour] \
		+ "Laboratuvarlar (✓ çekirdeğe basınçlı gövdeyle bağlı): çoğu araştırma kendi laboratuvarını ister; bağlı laboratuvar kendi alanındaki araştırmayı %%%d hızlandırır." % (sc.addon_bonus / 10)
	if not has_inst and not has_core:
		lines.append("Laboratuvar yok: Dünya'da ARGE enstitüsü ya da yörüngede ARGE çekirdeği kur.")
	if has_inst:
		lines.append("Enstitü (seviye %d) · %s ₢/sa → %s puan/sa" % [sim.institute_level,
			_short(sim.institute_budget), _short(sim.institute_budget / sc.credits_per_point)])
		if sim.institute_upgrade_at > 0:
			lines.append("Enstitü yükseltiliyor: %s kaldı." % _span_text(sim.institute_upgrade_at - sim.tick))
		acts.add_child(_flow_button("Bütçe −", _set_budget.bind(-SCI_BUDGET_STEP)))
		acts.add_child(_flow_button("Bütçe +", _set_budget.bind(SCI_BUDGET_STEP)))
		var nxt := sim.institute_next()
		if sim.institute_upgrade_at <= 0 and not nxt.is_empty():
			var ub := _flow_button("Yükselt · %s ₢ · %s" % [_short(int(nxt["upgrade_credits"])),
				_span_text(int(nxt["upgrade_ticks"]))], _upgrade_institute)
			ub.tooltip_text = "Seviye %d: bütçe tavanı %s ₢/saat" % [sim.institute_level + 1,
				_short(int(nxt["max_budget"]))]
			acts.add_child(ub)
	else:
		var b := _flow_button("Enstitü kur · %s ₢" % _short(sc.institute_found), _ask_found_institute)
		if not has_core:
			b.theme_type_variation = "PrimaryButton"
		acts.add_child(b)
	if has_core:
		lines.append("Yörünge · %s puan/sa" % _short(sim.orbit_points()))
		var addons: Array[String] = []
		for mid in content.module_order:
			var d := content.get_module(mid)
			if d.rd_addon.is_empty() or d.tier > 1:
				continue
			addons.append(("✓ " if sim.rd_addon_ready(mid) else "– ") + d.short_name)
		lines.append(" · ".join(addons))
	else:
		if has_inst:
			lines.append("Yörüngede ARGE çekirdeği yok: laboratuvar isteyen araştırmalar bekler.")
		var b := _flow_button("ARGE çekirdeği kur ▸", _sci_build_core)
		if not has_inst:
			b.theme_type_variation = "PrimaryButton"
		acts.add_child(b)
	if sim.institute_unpaid:
		lines.append(SYM_WARN + " Kredi yetmedi: enstitü puan vermiyor")
	if (has_inst or has_core) and not sim.research_active():
		lines.append(SYM_WARN + " Sırada araştırılacak yok")
	text.text = "\n".join(lines)
	return has_inst or has_core


## Kesif sekmesi: arastirma gemisinin durumu. Hedefte gemi varsa true.
func _sci_ship_box(host: Control) -> bool:
	var frame := _sci_lab_frame(host, "Araştırma gemisi")
	var text: Label = frame[0]
	var acts: HFlowContainer = frame[1]
	var mine: Array = []
	for sh in sim.ships:
		if sim.is_research_ship(sh):
			mine.append(sh)
	var here := sim.research_ships()
	if here.is_empty():
		if mine.is_empty():
			text.text = "Laboratuvar yok: araştırma gemisi yap."
			_sci_lab_help = "Hedefte bir araştırma gemisi yok.\nGemi adaylardaki anomalileri çözer; çözülen anomali araştırma ağacında bir araştırmanın kilidini açar. Gemi kızakta yapılır, aletleri inşada seçilir."
			if sim.ship_unlocked("research_ship"):
				var b := _flow_button("Kızağa git ▸", _sci_goto_slipway)
				b.theme_type_variation = "PrimaryButton"
				acts.add_child(b)
			else:
				_sci_lab_help += "\nÖnce gemi inşa lisansı alıp bir kızak kur."
		else:
			var sh: Sim.Ship = mine[0]
			text.text = "Araştırma gemisi hedefte değil: %s" % _ship_status(sh)
			_sci_lab_help = "Gemi hedefe varınca oradaki anomaliyi çözmeye başlar."
			var b := _flow_button("Haritada göster ▸", _sci_show_ship.bind(sh.id))
			b.theme_type_variation = "PrimaryButton"
			acts.add_child(b)
		return false
	var lines: Array[String] = []
	_sci_lab_help = "Araştırma gemisi hedefteki anomaliyi aletleriyle çözer; çözülen anomali araştırma ağacında bir araştırmanın kilidini açar."
	for s in here:
		var sh: Sim.Ship = s
		lines.append("Araştırma gemisi #%d · %s · %s" % [sh.id,
			content.get_target(sh.target).name, _ship_anomaly_text(sh)])
		acts.add_child(_flow_button("Gemi #%d ▸" % sh.id, _sci_show_ship.bind(sh.id)))
	text.text = "\n".join(lines)
	return true


## Gemi hedefte ne yapiyor: anomali cozuyor / anomali yok / alet yok / cozuldu.
func _ship_anomaly_text(sh: Sim.Ship) -> String:
	var a := content.anomaly_at(sh.target)
	if a == null:
		return "burada anomali yok"
	if sim.anomaly_solved(a.id):
		return "%s çözüldü — gemi Şafak'a dönüyor" % a.name
	if not sim.ship_def(sh).instruments.has(a.instrument):
		return "%s için %s gerekli, gemide yok" % [a.name, content.get_ship_part(a.instrument).name]
	return "%s çözülüyor: %d / %d saat" % [a.name, sim.anomaly_hours(a.id), a.hours]


## Kesif sekmesi: bilinen anomaliler, gereken alet, ilerleme, actigi dugumler.
func _sci_anomaly_list() -> void:
	var known := sim.known_anomalies()
	var card := _card(_sci_body, 12)
	card.add_child(_wrap_label("✦ Anomaliler (%d)" % known.size(), FONT_BASE))
	var lab := _sci_ship_box(card)
	if known.is_empty():
		card.add_child(_wrap_label("Henüz anomali bulunmadı.", FONT_SMALL, C_DIM))
	var box := _vbox(12)
	card.add_child(box)
	if not lab:
		box.modulate = Color(1, 1, 1, 0.42)
	for a in known:
		var an: ContentDb.AnomalyDef = a
		var t := content.anomaly_target(an)
		var opens: Array[String] = []
		for nid in content.anomaly_unlocks(an.id):
			opens.append(content.get_science(nid).name)
		var state := "✓ çözüldü"
		if not sim.anomaly_solved(an.id):
			state = "%s gerekli · %d / %d saat" % [content.get_ship_part(an.instrument).name,
				sim.anomaly_hours(an.id), an.hours]
		var item := _item_card(box)
		var done := sim.anomaly_solved(an.id)
		item.add_child(_wrap_label("✦ " + an.name, FONT_BASE, C_OK if done else C_TEXT))
		item.add_child(_wrap_label("Yeri: " + t.name, FONT_SMALL))
		item.add_child(_wrap_label(state, FONT_SMALL, C_OK if done else C_TEXT))
		if not opens.is_empty():
			item.add_child(_wrap_label("Açar: " + ", ".join(opens), FONT_SMALL, C_DIM))
		item.add_child(_target_button(t.id, an.description))
	var hidden := content.anomaly_order.size() - known.size()
	var foot := _label(FONT_SMALL, C_DIM)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.text = "Anomaliler de gözlemevleriyle bulunur: tarama yeni asteroit buldukça üzerindeki anomali de ortaya çıkar."
	foot.visible = hidden > 0
	card.add_child(foot)


func _target_button(target_id: String, tip := "Haritada göster") -> Button:
	var b := _flow_button("Haritada göster ▸", _sci_show_target.bind(target_id))
	b.add_theme_font_size_override("font_size", FONT_SMALL)
	b.custom_minimum_size = Vector2(0, TOUCH_HEIGHT - 24)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.tooltip_text = tip
	b.set_meta("uzun_bas", true)
	return b


## Kesif sekmesi: once asteroit taramasi, altinda gozlemevi kur ve sayisi,
## sonra bulunan asteroitler, en altta anomaliler.
func _sci_discovery() -> void:
	var card := _card(_sci_body, 12)
	card.add_child(_wrap_label("☄ Asteroit taraması", FONT_BASE))
	var scan := _label(FONT_SMALL)
	scan.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scan.text = _sci_scan_text()
	var fill := _fill_label(scan, func() -> float:
		return sim.asteroid_search_permille() / 1000.0 if sim.asteroid_search_blocker() == "" else 0.0)
	_sci_live.append(func() -> void:
		scan.text = _sci_scan_text()
		fill.queue_redraw())
	card.add_child(_with_help(scan, "Asteroit taraması",
		"Gözlemevleri gökyüzünü tarar ve adayları tek tek bulur. Taramaya Spektroskopi I: Su araştırması ve en az bir gözlemevi gerekir.\n"
		+ "Kadrosuz gözlemevi Dünya'dan kumandayla bir çalışan hızında tarar. Bir gözlemevinde 5 insan ya da robot çalışabilir; her çalışan taramayı hızlandırır. Tam kadrolu bir gözlemevi bir adayı %s içinde bulur, iki gözlemevi yarı sürede. Büyük ve Dev gözlemevine 10 ve 100 kat çalışan sığar, her biri %%10 ve %%20 daha verimlidir.\n" % _span_text(content.nea.search_ticks)
		+ "Kaç kişinin gözlem yapacağını üstteki çubuk belirler; bakımın payı önce ayrılır, inşaat çıkınca bir kısmı ona gider.\n"
		+ "Kaç aday bulunabileceğini keşif araştırmaları belirler (gözlem menzili, Spektroskopi II)."))
	var obs := _hbox(10)
	card.add_child(obs)
	var ol := _label(FONT_SMALL)
	ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ol.text = _sci_obs_text()
	obs.add_child(ol)
	var plus := _button("+", _build_open.bind("observatory"), Vector2(TOUCH_HEIGHT, TOUCH_HEIGHT - 8))
	plus.add_theme_font_size_override("font_size", FONT_TITLE)
	plus.size_flags_horizontal = Control.SIZE_SHRINK_END
	plus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plus.tooltip_text = "Gözlemevi kur: tasarım ekranını açar"
	if sim.observatory_count() == 0 and _sci_obs_pending() == 0:
		plus.theme_type_variation = "PrimaryButton"
	obs.add_child(plus)
	var found := sim.visible_targets()
	card.add_child(_soft_line())
	card.add_child(_wrap_label("Bulunan asteroitler (%d)" % found.size(), FONT_BASE))
	if found.is_empty():
		card.add_child(_wrap_label("Henüz asteroit bulunmadı.", FONT_SMALL, C_DIM))
	var list := _vbox(12)
	card.add_child(list)
	for t in found:
		var target: ContentDb.NeaTarget = t
		var item := _item_card(list)
		var lines := _sci_target_text(target).split("\n")
		item.add_child(_wrap_label(lines[0], FONT_BASE))
		item.add_child(_wrap_label(lines[1], FONT_SMALL))
		item.add_child(_target_button(target.id))
	_sci_anomaly_list()


## Kesif sekmesi yeniden kurulsun mu: tarama durumu, gozlemevleri, adaylar.
func _sci_scan_key() -> String:
	return "%s|%d|%d|%d|%s|%s" % [sim.asteroid_search_blocker(), sim.observatory_count(), sim.visible_targets().size(), _sci_obs_pending(),
		str(sim.research_queue), str(sim.research)]


## Is gucu dagilimi: laboratuvari ya da gozlemevi olan her istasyon icin
## (hicbirinde yoksa gosterilen istasyon) tek cubuk ve ne uretildigi.
func _refresh_share() -> void:
	var list: Array = []
	for stn in sim.all_stations():
		for m in (stn as Sim).modules:
			if m.is_built() and _is_staffed(m.def_id):
				list.append(stn)
				break
	if list.is_empty():
		list.append(st())
	var key := str(sim.get_instance_id())
	for stn in list:
		key += "|%d" % (stn as Sim).station_id
	if key != _share_key and not _staff_drag:
		_share_key = key
		_clear(_share_box)
		_share_paint.clear()
		for stn in list:
			_share_row(stn, list.size() > 1 or (stn as Sim).station_id != 0)
	for f in _share_paint:
		f.call()
	var notes: Array[String] = []
	for stn in list:
		var where := _station_name((stn as Sim).station_id) + ": " if list.size() > 1 else ""
		for w in _science_notes(stn, (stn as Sim).staff_split()):
			notes.append(SYM_WARN + " " + where + w)
	_sci_notes.text = "\n".join(notes)
	_sci_notes_card.visible = not notes.is_empty()


func _is_staffed(mid: String) -> bool:
	var d := content.get_module(mid)
	return d.researchers + d.observers > 0


## Binde kisi: 2000 -> "2", 1200 -> "1,2".
func _people(milli: int) -> String:
	var tenth := (milli + 50) / 100
	return str(tenth / 10) if tenth % 10 == 0 else "%d,%d" % [tenth / 10, tenth % 10]


func _who_text(who: Array) -> String:
	var parts: Array[String] = []
	if int(who[0]) > 0:
		parts.append("%s %s insan" % [SYM_CREW, _people(maxi(int(who[0]), 100))])
	if int(who[1]) > 0:
		parts.append("%s %s robot" % [SYM_ROBOT, _people(maxi(int(who[1]), 100))])
	return "kimse" if parts.is_empty() else " · ".join(parts)


## Bir istasyonun Bilim <-> Gozlem cubugu, altinda uretim ve eksikler.
func _share_row(here: Sim, named: bool) -> void:
	var head := _label(FONT_SMALL, C_DIM)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.text = "İş gücü dağılımı" + (" · " + _station_name(here.station_id) if named else "")
	_share_box.add_child(_with_help(head, "İş gücü dağılımı",
		"Çubuk, insan ve robotları bilim ile gözlem arasında paylaştırır: biri artınca öteki azalır.\n"
		+ "Bakım iş gücünün bir payını sürekli tutar. İnşaat çıkınca kalanın %%%d'ı kendiliğinden ona gider, iş bitince geri döner.\n" % (Sim.WORK_SHARE / 10)
		+ "Yeri ya da yapacak işi olmayanlar önce öteki işe, orada da yer yoksa inşaata geçer.\n"
		+ "Araştırma merkezi (ARGE çekirdeği) %d, gözlemevi %d çalışan alır; büyük boyları çok daha fazlasını, daha verimli.\n" % [
			content.get_module("rd_core").researchers, content.get_module("observatory").observers]
		+ "Robotlar gözlemde insan kadar iyidir; bilimde ancak Android robotlar araştırmasından sonra çalışır."))
	var names := _hbox(8)
	_share_box.add_child(names)
	var left := _label(FONT_SMALL)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(left)
	var right := _label(FONT_SMALL)
	names.add_child(right)
	var row := _hbox(8)
	_share_box.add_child(row)
	var small := Vector2(TOUCH_HEIGHT, TOUCH_HEIGHT)
	var to_sci := _button("◂", func() -> void: pass, small)
	to_sci.tooltip_text = "Bilime %10 daha"
	row.add_child(to_sci)
	# Cubugun degeri gozlemin yuzdesi: sola cekince bilim, saga cekince gozlem.
	var sl := HSlider.new()
	sl.min_value = 0
	sl.max_value = 100
	sl.step = 5
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.custom_minimum_size = Vector2(120, TOUCH_HEIGHT)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.16, 0.2, 0.28)
	track.set_corner_radius_all(4)
	track.content_margin_top = 5
	track.content_margin_bottom = 5
	for n in ["slider", "grabber_area", "grabber_area_highlight"]:
		sl.add_theme_stylebox_override(n, track)
	row.add_child(sl)
	var to_obs := _button("▸", func() -> void: pass, small)
	to_obs.tooltip_text = "Gözleme %10 daha"
	row.add_child(to_obs)
	var info := _label(FONT_SMALL)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_share_box.add_child(info)
	var warn := _wrap_label("", FONT_SMALL, C_CAUTION)
	_share_box.add_child(warn)
	# Android robotlar tek adimdaysa: arastirmayla acilir gorunumunde.
	var android := _flow_button("Android robotlar: robotlar da araştırmacı olur",
		_offer_research_for.bind("rob_android", "Robot araştırmacılar"))
	android.add_theme_font_size_override("font_size", FONT_SMALL)
	android.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_mark_research(android, true, "rob_android")
	_share_box.add_child(android)
	var paint := func() -> void:
		var sci := here.science_share / 10
		sl.set_value_no_signal(100 - sci)
		left.text = "%s Bilim %%%d" % [SYM_SCI, sci]
		right.text = "Gözlem %%%d ☄" % (100 - sci)
		to_sci.disabled = sci >= 100
		to_obs.disabled = sci <= 0
		var split := here.staff_split()
		info.text = _share_info(here, split)
		var bad := _share_warnings(split)
		warn.text = "\n".join(bad)
		warn.visible = not bad.is_empty()
		android.visible = int(split["labs"]) > 0 and here.robot_count() > 0 and here.android_level() <= 0 \
			and (sim.is_queued("rob_android") or ["", "no_lab", "addon"].has(sim.queue_blocker("rob_android")))
	var setv := func(sci: int) -> void:
		_do({ "type": "set_science_share", "station": here.station_id, "value": clampi(sci, 0, 100) * 10 })
		paint.call()
	sl.value_changed.connect(func(v: float) -> void: setv.call(100 - int(v)))
	sl.drag_started.connect(func() -> void: _staff_drag = true)
	sl.drag_ended.connect(func(_c: bool) -> void:
		_staff_drag = false
		_sci_key = "")
	to_sci.pressed.connect(func() -> void: setv.call(here.science_share / 10 + 10))
	to_obs.pressed.connect(func() -> void: setv.call(here.science_share / 10 - 10))
	_share_paint.append(paint)


## Bu ayarda kim nerede calisiyor ve ne uretiyor.
func _share_info(here: Sim, split: Dictionary) -> String:
	var lines: Array[String] = []
	if int(split["labs"]) > 0:
		lines.append("%s Bilim: %s → %s puan/sa" % [SYM_SCI, _who_text(split["sci"]),
			_short(here.station_points(split) if split["sci_on"] else 0)])
	if int(split["obs"]) > 0:
		lines.append("☄ Gözlem: %s → %s birim" % [_who_text(split["look"]),
			_people(here.station_observe(split) if split["obs_on"] else 0)])
	if int(split["maint"][0]) + int(split["maint"][1]) > 0:
		lines.append("%s Bakım: %s" % [SYM_FIX, _who_text(split["maint"])])
	if split["busy"]:
		lines.append("%s İnşaat: %s" % [SYM_BUILD, _who_text(split["build"])])
	elif int(split["build"][0]) + int(split["build"][1]) > 0:
		lines.append("%s İnşaat yok · boşta %s" % [SYM_BUILD, _who_text(split["build"])])
	else:
		lines.append("%s İnşaat yok" % SYM_BUILD)
	return "\n".join(lines)


## Is gucunun kendi eksigi: payini alacak yer yetmiyor.
func _share_warnings(split: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if int(split["sci_short"]) > 0:
		out.append(SYM_WARN + " Araştırma merkezi yetersiz: %s kişilik yer eksik" % _people(int(split["sci_short"])))
	if int(split["obs_short"]) > 0:
		out.append(SYM_WARN + " Gözlemevi yetersiz: %s kişilik yer eksik" % _people(int(split["obs_short"])))
	return out


## Bilim ve taramanin eksikleri: merkez ya da gozlemevi yok, calismiyor, isi
## yok. Kesif sekmesinde taramanin durumu asteroit kutusunda yazar.
func _science_notes(here: Sim, split: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var lab := false
	var obs := false
	for m in here.modules:
		if m.is_built():
			var d := content.get_module(m.def_id)
			lab = lab or d.researchers > 0
			obs = obs or d.observers > 0
	if int(split["labs"]) == 0:
		out.append("Araştırma merkezi çalışmıyor" if lab else "Araştırma merkezi yok")
	elif not split["sci_on"]:
		out.append("Sırada araştırma yok: bilim payı öteki işlerde")
	if int(split["obs"]) == 0:
		out.append("Gözlemevi çalışmıyor" if obs else "Gözlemevi yok")
	elif not split["obs_on"] and _sci_tab != "K":
		out.append(("Tarama için Spektroskopi I gerekli" if sim.asteroid_search_blocker() == "research"
			else "Bulunacak asteroit kalmadı") + ": gözlem payı öteki işlerde")
	return out


func _sci_scan_text() -> String:
	var found := sim.visible_targets().size()
	match sim.asteroid_search_blocker():
		"research":
			return "Tarama için Spektroskopi I: Su araştırılmalı (Araştırma sekmesi)."
		"done":
			return "Araştırmanın izin verdiği adayların hepsi bulundu (%d). Keşif araştırmaları yenilerini açar." % found
		"none":
			return "Gözlemevi yok: tarama için en az bir gözlemevi kur."
	return "Sıradaki aday aranıyor: %%%d · ~%s kaldı" % [sim.asteroid_search_permille() / 10,
		_span_text(maxi(sim.nea_search_eta(), 1))]


## Tum istasyonlarin gozlemevi ozeti: sayi, insaatta olanlar.
func _sci_obs_text() -> String:
	var pending := _sci_obs_pending()
	return "%s Gözlemevi: %d" % [_module_symbol("observatory"), sim.observatory_count()] \
		+ ("" if pending == 0 else " · %d inşaatta" % pending)


## Insaat sirasindaki (kurulmamis) gozlemevleri.
func _sci_obs_pending() -> int:
	var n := 0
	for stn in sim.all_stations():
		for m in (stn as Sim).modules:
			if not m.is_built() and content.get_module(m.def_id).observers > 0:
				n += 1
	return n


## Bulunan adayin satiri: ad, sinif, cap, bileşim; anomali ve istasyon isareti.
func _sci_target_text(t: ContentDb.NeaTarget) -> String:
	var comp := "su %%%d · karbon %%%d" % [t.water_permille / 10, t.carbon_permille / 10] if t.kind != "M" \
		else "demir %s · nikel %s" % [_pct_permille(t.iron_permille()), _pct_fine(t.nickel_permille)]
	var marks: Array[String] = []
	var an := content.anomaly_at(t.id)
	if an != null:
		marks.append("✦ anomali" + (" ✓" if sim.anomaly_solved(an.id) else ""))
	if sim.outpost_at(t.id) != null:
		marks.append("istasyon")
	return "☄ %s · %s-tipi · Ø %d m\n%s%s" % [t.name, t.kind, t.diameter_m, comp,
		"" if marks.is_empty() else " · " + " · ".join(marks)]


func _sci_show_target(target_id: String) -> void:
	_close_science()
	_open_map()
	_map_selected = target_id
	_map_key = ""
	_refresh_map()


## Arastirma sirasi: her satir dokunulunca o dugumu secer.
func _sci_queue_text(i: int, nid: String, active: bool, why: String) -> String:
	var prog := "%s / %s puan" % [_short(_sci_points_now(nid)), _short(sim.research_cost(nid))]
	var status := "sırada · " + prog
	if active:
		status = "▶ araştırılıyor · " + prog
	elif why != "":
		status = "✗ bekliyor: " + why
	return "%d. %s\n%s" % [i + 1, content.get_science(nid).name, status]


## Ekranda canli ilerleyen dugum: siradaki ilk arastirma ya da ilki bu saat
## bitecekse taşan puani alacak olan ikincisi.
func _sci_receiving(nid: String) -> bool:
	var first := sim.world()._first_researchable()
	return first != "" and (first == nid or _sci_next_researchable(first) == nid)


## Ilkinden sonra puan alacak arastirma: sirada, simdi puan alabilen ilk dugum.
func _sci_next_researchable(first: String) -> String:
	if first == "":
		return ""
	for q in sim.research_queue:
		var nid := String(q)
		if nid != first and sim.research_blocker(nid) == "":
			return nid
	return ""


## Ekrandaki ilerleme: puan sim'de surekli birikir.
func _sci_points_now(nid: String) -> int:
	return sim.research_points(nid)


func _sci_queue_box() -> void:
	var q: Array = sim.research_queue
	var h := _label(FONT_SMALL, C_DIM)
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.text = ("Araştırma sırası" if not q.is_empty() else "Sıra boş: ağaçtan bir araştırma seç, “Sıraya ekle”.")
	_sci_body.add_child(_with_help(h, "Araştırma sırası", "Puan yukarıdan aşağı, ilk uygun araştırmaya gider. "
		+ "▶ araştırılıyor · ✗ bekliyor (ön koşul ya da laboratuvar eksik). ▲ ▼ sırayı değiştirir, ✕ çıkarır."))
	if q.is_empty():
		return
	var list := _vbox(6)
	_sci_body.add_child(list)
	var active := sim.world()._first_researchable()
	for i in q.size():
		var nid := String(q[i])
		var why := _blocker_text(nid)
		var row := _hbox(6)
		list.add_child(row)
		var b := _button(_sci_queue_text(i, nid, nid == active, why), _select_sci.bind(nid),
			Vector2(0, TOUCH_HEIGHT + 30))
		_sci_add_fill(b, nid)
		if _sci_receiving(nid):
			var at := i
			var live_active := nid == active
			var fill: Control = b.get_node("SciFill")
			_sci_live.append(func() -> void:
				b.text = _sci_queue_text(at, nid, live_active, "")
				fill.queue_redraw())
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.clip_text = false
		b.toggle_mode = true
		b.set_pressed_no_signal(nid == _sci_selected)
		b.add_theme_font_size_override("font_size", FONT_SMALL)
		if why != "":
			b.add_theme_color_override("font_color", C_WARN)
		elif nid == active:
			b.add_theme_color_override("font_color", C_OK)
		row.add_child(b)
		var small := Vector2(TOUCH_HEIGHT * 2 / 3, TOUCH_HEIGHT + 30)
		var up := _button("▲", _queue_research.bind(nid, i - 1), small)
		up.disabled = i == 0
		up.tooltip_text = "Yukarı al"
		up.clip_text = false
		row.add_child(up)
		var down := _button("▼", _queue_research.bind(nid, i + 1), small)
		down.disabled = i == q.size() - 1
		down.tooltip_text = "Aşağı al"
		down.clip_text = false
		row.add_child(down)
		var rm := _button("✕", _unqueue_research.bind(nid), small)
		rm.tooltip_text = "Sıradan çıkar"
		rm.clip_text = false
		row.add_child(rm)


func _sci_refresh_detail() -> void:
	_clear(_sci_detail_actions)
	var n := content.get_science(_sci_selected)
	_sci_detail.visible = n != null
	if n == null:
		return
	var nid := n.id
	_sci_detail_label.text = _sci_detail_text(n)
	if _sci_receiving(nid):
		_sci_live.append(func() -> void: _sci_detail_label.text = _sci_detail_text(n))
	_sci_detail_buttons(nid)


## Ayrinti karti: full=false kisa (ad, ilerleme, etki, eksik kosul);
## full=true "?" kutusu icin hepsi, bbcode'suz.
func _sci_detail_text(n: ContentDb.ScienceNode, full := false) -> String:
	var nid := n.id
	var lv := sim.research_level(nid)
	if not full:
		return _sci_detail_short(n)
	var lines: Array[String] = ["%s · %s" % [n.name, String(content.science.fields.get(n.field, n.field))]]
	lines.append(n.description)
	match n.kind:
		"A":
			lines.append("%d seviyeli; şu an seviye %d. Her seviye bir öncekinden pahalı." % [n.levels, lv])
		"T":
			lines.append("Sınırsız seviye; şu an seviye %d. Her seviye %%%d daha pahalı." % [lv,
				content.science.repeat_growth / 10 - 100])
	if n.addon != "":
		lines.append("Laboratuvar: %s %s (bir ARGE çekirdeğine bağlı olmalı)" % [
			"✓" if sim.rd_addon_ready(n.addon) else "✗", content.get_module(n.addon).display_name])
	if not sim.research_done(nid):
		lines.append("İlerleme: %s / %s puan" % [_short(_sci_points_now(nid)),
			_short(sim.research_cost(nid))])
	var req: Array[String] = []
	for r in n.requires:
		var ok := sim.research_level(String(r["node"])) >= int(r["level"])
		var rn := content.get_science(String(r["node"]))
		req.append("%s %s%s" % ["✓" if ok else "✗", rn.name,
			"" if int(r["level"]) <= 1 or rn.kind == "K" else " (seviye %d)" % int(r["level"])])
	if n.requires_anomaly != "":
		var an := content.get_anomaly(n.requires_anomaly)
		req.append("%s %s anomalisi (araştırma gemisi, %s)" % [
			"✓" if sim.anomaly_solved(an.id) else "✗", an.name, content.get_ship_part(an.instrument).name])
	if not req.is_empty():
		lines.append("Gerekenler: " + ", ".join(req))
	var eff: Array[String] = []
	for e in n.effects:
		eff.append(_effect_text(e))
	if not eff.is_empty():
		lines.append(_SCI_GREEN % (("Etkisi: " if n.kind == "K" else "Her seviyede: ") + "; ".join(eff)))
	var opens: Array[String] = []
	for mid in content.module_order:
		if content.get_module(mid).requires_research == nid:
			opens.append(content.get_module(mid).display_name)
		elif content.get_module(mid).nea_research == nid and content.get_module(mid).tier == 1:
			opens.append(content.get_module(mid).display_name + " (madende)")
	for sid in content.ship_order:
		if content.get_ship(sid).requires_research == nid:
			opens.append(content.get_ship(sid).display_name)
	if not opens.is_empty():
		lines.append("Açtığı: " + ", ".join(opens))
	var why := _blocker_text(nid)
	if not sim.research_done(nid) and not sim.is_queued(nid) and sim.queue_blocker(nid) != "":
		lines.append("Sıraya alınamaz: " + _queue_blocker_text(nid))
	elif why != "":
		lines.append("Bekliyor: " + why)
	for i in lines.size():
		if lines[i].begins_with("\u0001"):
			lines[i] = lines[i].substr(1).replace("[color=#80e3a8]", "").replace("[/color]", "")
	return "\n".join(lines)


func _sci_detail_short(n: ContentDb.ScienceNode) -> String:
	var nid := n.id
	var lv := sim.research_level(nid)
	var lines: Array[String] = ["%s · %s%s" % [n.name, String(content.science.fields.get(n.field, n.field)),
		"" if n.kind == "K" or lv == 0 else " · sv %d" % lv]]
	if sim.research_done(nid):
		lines.append(SYM_OK + " tamamlandı")
	else:
		lines.append("%s / %s puan" % [_short(_sci_points_now(nid)), _short(sim.research_cost(nid))])
	var eff: Array[String] = []
	for e in n.effects:
		eff.append(_effect_text(e))
	if not eff.is_empty():
		lines.append(_SCI_GREEN % "; ".join(eff))
	var opens: Array[String] = []
	for mid in content.module_order:
		if content.get_module(mid).requires_research == nid:
			opens.append(content.get_module(mid).short_name)
		elif content.get_module(mid).nea_research == nid and content.get_module(mid).tier == 1:
			opens.append(content.get_module(mid).short_name + " (madende)")
	for sid in content.ship_order:
		if content.get_ship(sid).requires_research == nid:
			opens.append(content.get_ship(sid).short_name)
	if not opens.is_empty():
		lines.append("Açar: " + ", ".join(opens))
	var miss: Array[String] = []
	for r in n.requires:
		if sim.research_level(String(r["node"])) < int(r["level"]):
			miss.append(SYM_BAD + " " + content.get_science(String(r["node"])).name)
	if n.requires_anomaly != "" and not sim.anomaly_solved(n.requires_anomaly):
		miss.append("%s %s anomalisi" % [SYM_BAD, content.get_anomaly(n.requires_anomaly).name])
	if not miss.is_empty() and not sim.research_done(nid):
		lines.append(" · ".join(miss))
	elif not sim.research_done(nid):
		var why := _blocker_text(nid)
		if not sim.is_queued(nid) and sim.queue_blocker(nid) != "":
			lines.append(SYM_BAD + " " + _queue_blocker_text(nid))
		elif why != "":
			lines.append(SYM_WAIT + " " + why)
	for i in lines.size():
		if lines[i].begins_with("\u0001"):
			lines[i] = lines[i].substr(1)
		else:
			lines[i] = lines[i].replace("[", "[lb]")
	return "\n".join(lines)


## Ayrintida yesil satir (etkisi); \u0001 isareti bbcode kacisini atlatir.
const _SCI_GREEN := "\u0001[color=#80e3a8]%s[/color]"


func _sci_detail_buttons(nid: String) -> void:
	if not sim.research_done(nid):
		if sim.is_queued(nid):
			if sim.research_queue.find(nid) > 0:
				_sci_detail_actions.add_child(_flow_button("Öne al", _queue_research.bind(nid, 0)))
			_sci_detail_actions.add_child(_flow_button("Sıradan çıkar", _unqueue_research.bind(nid)))
		elif sim.queue_blocker(nid) != "":
			# Simdi puan alamayacak dugum siraya alinmaz; neden dugmede yazar.
			var b := _flow_button("Sıraya alınamaz", func() -> void: pass)
			b.disabled = true
			_sci_detail_actions.add_child(b)
		else:
			var b := _flow_button("Sıraya ekle", _queue_research.bind(nid, -1))
			b.theme_type_variation = "PrimaryButton"
			_sci_detail_actions.add_child(b)
	var n := content.get_science(nid)
	var more := _flow_button("Ayrıntı ?", func() -> void: _show_help(n.name, _sci_detail_text(n, true)))
	_sci_detail_actions.add_child(more)
	_sci_detail_actions.add_child(_flow_button("Kapat ×", _select_sci.bind(nid)))


func _blocker_text(nid: String) -> String:
	match sim.research_blocker(nid):
		"done":
			return ""
		"anomaly":
			var an := content.get_anomaly(content.get_science(nid).requires_anomaly)
			return "%s anomalisi çözülmeli (Keşif sekmesi)" % an.name
		"prereq":
			return "önce %s bitmeli" % _prereq_names(nid)
	return _lab_text(nid)


## Siraya alma engelinin metni (queue_blocker).
func _queue_blocker_text(nid: String) -> String:
	match sim.queue_blocker(nid):
		"done", "unknown":
			return ""
		"anomaly":
			var an := content.get_anomaly(content.get_science(nid).requires_anomaly)
			return "%s anomalisi çözülmeli" % an.name
		"prereq":
			return "önce %s sıraya alınmalı" % _prereq_names(nid)
	return _lab_text(nid)


func _prereq_names(nid: String) -> String:
	var names: Array[String] = []
	for rid in sim.missing_prereqs(nid):
		names.append(content.get_science(rid).name)
	return ", ".join(names)


## Laboratuvar engelinin metni (Sim._lab_blocker).
func _lab_text(nid: String) -> String:
	match sim._lab_blocker(nid):
		"no_lab":
			return "ARGE enstitüsü de çalışan ARGE çekirdeği de yok"
		"addon":
			return "%s yok ya da ARGE çekirdeğine basınçlı gövdeyle bağlı değil" % content.get_module(content.get_science(nid).addon).display_name
	return ""


func _effect_text(e: ContentDb.ScienceEffect) -> String:
	var who := "" if e.target == "*" else content.get_module(e.target).short_name + " "
	var pct := "%s%%%d" % ["+" if e.per_level > 0 else "−", absi(e.per_level) / 10]
	var cls := "" if e.target_class == "" else " (%s-tipi)" % e.target_class
	var text := ""
	match e.kind:
		"solar":
			text = "güneş paneli üretimi %s" % pct
		"battery":
			text = "batarya kapasitesi %s" % pct
		"radiator":
			text = "radyatör ısı atımı %s" % pct
		"energy":
			text = ("%senerjisi %s" % [who, pct]) if who != "" else "tüm modüllerin enerjisi %s" % pct
		"output":
			text = "%sçıktısı %s" % [who, pct]
		"refine_water":
			text = "%ssu verimi %s" % [who, pct]
		"robot_rate":
			text = "robot hızı (basit iş) +%d" % e.per_level
		"robot_complex_rate":
			text = "robot hızı (karmaşık iş) +%d" % e.per_level
		"build_work":
			text = "kurulum işi %s" % pct
		"maint_load":
			text = "%sbakım yükü %s" % [who, pct]
		"crew_supply":
			text = "ekibin O₂ ve su ihtiyacı %s" % pct
		"crew_wage":
			text = "ekip maaşı %s" % pct
		"ship_crew_wage":
			text = "gemi mürettebatı maaşı %s" % pct
		"ship_fuel":
			text = "gemi yakıtı %s" % pct
		"capsule_load":
			text = "kapsül yükü ×2"
		"nea_targets":
			text = "haritada +%d aday" % e.per_level
		"nea_m_targets":
			text = "haritada +%d M-tipi (metal) aday" % e.per_level
		_:
			text = e.kind
	return text + cls


## Cocuklari hemen soker (ayni karede yeniden kurulan liste eskisini gostermesin).
func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _ask_found_institute() -> void:
	var cost := content.science.institute_found
	_ask("ARGE enstitüsü kurulsun mu?",
		"Tek seferlik %s ₢." % _exact(cost),
		"Kur", _found_institute, "Enstitü her saat bütçesini harcayıp araştırma sırasına puan verir; sırada iş yoksa harcamaz.")


func _found_institute() -> void:
	if content.science.institute_found > sim.spendable():
		_toast_msg("Kredi yetmiyor")
		return
	if _do({ "type": "found_institute" }):
		_toast_msg(SYM_OK + " Enstitü kuruldu", "Ağaçtan bir araştırma seçip sıraya ekle.")
	_sci_key = ""


func _set_budget(delta: int) -> void:
	var b := clampi(sim.institute_budget + delta, 0, sim.institute_max_budget())
	_do({ "type": "institute_budget", "budget": b })
	_sci_key = ""


func _upgrade_institute() -> void:
	var nxt := sim.institute_next()
	if nxt.is_empty():
		return
	if int(nxt["upgrade_credits"]) > sim.spendable():
		_toast_msg("Kredi yetmiyor")
		return
	if _do({ "type": "upgrade_institute" }):
		_toast_msg("Enstitü yükseltiliyor — %s sürer" % _span_text(int(nxt["upgrade_ticks"])))
	_sci_key = ""


func _queue_research(nid: String, index: int) -> void:
	if not _do({ "type": "queue_research", "node": nid, "index": index }):
		_toast_msg("Sıraya eklenemedi")
	_sci_key = ""


func _unqueue_research(nid: String) -> void:
	_do({ "type": "unqueue_research", "node": nid })
	_sci_key = ""


## Yorunge laboratuvari yok: tasarim ekraninda cekirdegi isaretler.
func _sci_build_core() -> void:
	_build_open("rd_core")
	if design:
		_toast_msg("Çekirdeği gövdeye bitişik koy", "ARGE çekirdeğini basınçlı gövdeye bitişik koy; laboratuvar eklentileri de gövdeye.")


func _sci_goto_slipway() -> void:
	for stn in sim.all_stations():
		for m in stn.modules:
			if content.get_module(m.def_id).has_zone() and m.is_built():
				_close_science()
				_set_focus(stn.station_id)
				_open_inspector(m.id)
				_toast_msg("Kızakta Araştırma Gemisi seç; aletleri aç/kapat")
				return
	_toast_msg("Önce bir inşaat kızağı kur (Tasarım modu)")


func _sci_show_ship(ship_id: int) -> void:
	_close_science()
	_show_ship(ship_id)


func _idle_research_ship() -> Sim.Ship:
	for sh in sim.ships:
		if sim.is_research_ship(sh) and sh.target == "" and sh.at == 0 \
				and sh.state >= Sim.ShipState.READY and sh.state != Sim.ShipState.TRANSIT:
			return sh
	return null


func _launch_research(ship_id: int, target_id: String, fast: bool) -> void:
	var t := content.get_target(target_id)
	if _do({ "type": "launch", "ship": ship_id, "target": target_id, "fast": fast }):
		_toast_msg("%s %s · %s" % [SYM_SHIP, t.name, "hemen kalkar" if fast else "yeşil pencerede"],
			"Araştırma gemisi %s için yola hazırlanıyor%s" % [t.name, ": hemen kalkacak." if fast else ": yeşil (ucuz) pencerede kalkar."])
		_map_selected = "ship:%d" % ship_id
	else:
		_toast_msg("Gemi gönderilemedi")
	_map_key = ""


func _recall_ship(ship_id: int) -> void:
	var sh := sim.get_ship(ship_id)
	var flying := sh != null and sh.state == Sim.ShipState.TRANSIT
	if _do({ "type": "recall_ship", "ship": ship_id }):
		_toast_msg("Gemi geri dönüyor" if flying else "Gemi geri çağrıldı",
			"Yavaşlayıp Şafak'a yöneliyor." if flying else "Dönüş penceresinde kalkar.")
	_map_key = ""


func _instrument_names(ids: Array) -> String:
	var out: Array[String] = []
	for iid in ids:
		var i := content.get_ship_part(String(iid))
		if i != null:
			out.append(i.name)
	return "yok" if out.is_empty() else ", ".join(out)


# ---------------------------------------------------------------- tersane ---
# Bos kizakta "Gemi inşa et" ile acilir (docs/11 §2.4, G14): kamera kizak
# bolgesine doner. Altta gemi turleri ve secili turun surumleri; secilen
# surum kizakta gorunur. Sol ustte degerleri ve kilidi. Oyuncu gemi
# tasarlamaz: teknoloji acildikca yeni surumler gelir, var olan gemi gemi
# panelinden kizaga cekilip yukseltilir.

func _build_ship_bar() -> Control:
	_sd_bar = _panel()
	_sd_bar.visible = false
	var vb := _vbox(8)
	_sd_bar.add_child(_margin(vb, 20, 14))
	_sd_status = _label(FONT_SMALL)
	_sd_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_sd_status)
	_sd_type_row = _hbox(8)
	vb.add_child(_sd_type_row)
	for sid in content.ship_order:
		var cls := content.get_ship(sid)
		var b := _palette_tile(SHIP_TYPE_SYMBOLS.get(sid, "■"), cls.short_name, _sd_pick_type.bind(sid))
		b.tooltip_text = cls.description
		b.set_meta("uzun_bas", true)
		_sd_type_row.add_child(b)
		_sd_type_buttons[sid] = b
	_sd_variant_row = _hbox(8)
	vb.add_child(_sd_variant_row)
	var row := _hbox(8)
	vb.add_child(row)
	_sd_build = _button("İnşa et", _sd_build_ship)
	_sd_build.theme_type_variation = "PrimaryButton"
	_sd_build.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_sd_build)
	var close := _button("✕", _close_ship_designer, Vector2(TOUCH_HEIGHT, TOUCH_HEIGHT))
	close.tooltip_text = "Tersaneden çık"
	row.add_child(close)
	return _sd_bar


## Sol ust bilgi kutusu: surumun degerleri (docs/11 §2.4).
func _build_ship_info() -> void:
	_sd_info = _panel()
	_sd_info.visible = false
	_sd_info.custom_minimum_size = Vector2(STATS_WIDTH, 0)
	_fit_panels.append([_sd_info, STATS_WIDTH, 32])
	_sd_info.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_sd_info.position = Vector2(16, 16)
	_sd_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_sd_info)
	var box := _vbox(6)
	_sd_info.add_child(_margin(box, 22, 14))
	_sd_info_title = _label(FONT_BASE)
	_sd_info_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_sd_info_title)
	_sd_info_table = GridContainer.new()
	_sd_info_table.columns = 2
	_sd_info_table.add_theme_constant_override("h_separation", 14)
	_sd_info_table.add_theme_constant_override("v_separation", 2)
	box.add_child(_sd_info_table)


## Onizlemede parcaya dokunulur: bilgi kutusu parcanin degerlerini gosterir;
## ayni parcaya ya da bosluga dokunmak gemiye doner.
func _sd_select_part(index: int) -> void:
	_sd_part = index if index >= 0 and index < _sd_view_parts(_sd_design).size() else -1
	view.set_part_highlight(_sd_part)
	_sd_refresh()


func _sd_part_info(p: ContentDb.ShipPart) -> void:
	_sd_info_title.text = p.name
	_sd_info_title.add_theme_color_override("font_color", C_TEXT)
	var rows: Array = []
	if p.description != "":
		rows.append([["", p.description], C_TEXT])
	rows.append([["Boyut", "%d×%d hücre · %s" % [p.w, p.h, _tons(p.mass)]], C_TEXT])
	if p.thrust_mass > 0:
		rows.append([["İtki", "%s kaldırır · %s" % [_tons(p.thrust_mass), _res_name(p.fuel)]], C_TEXT])
	if p.fuel_capacity > 0:
		rows.append([["Yakıt", _kg(p.fuel_capacity)], C_TEXT])
	for c in HOLD_ORDER:
		if int(p.cargo.get(c, 0)) > 0:
			rows.append([["Kargo", "%s %s" % [CARGO_NAMES[c], _short(int(p.cargo[c]))]], C_TEXT])
	if p.power > 0 or p.power_use > 0:
		rows.append([["Enerji", ("%s üretim" % _kw_of(p.power)) if p.power > 0 else ("%s tüketim" % _kw_of(p.power_use))], C_TEXT])
	if p.battery > 0:
		rows.append([["Batarya", _kwh(p.battery * 1000)], C_TEXT])
	if p.heat_reject > 0:
		rows.append([["Isı atımı", _kw_of(p.heat_reject)], C_TEXT])
	if p.crew > 0:
		rows.append([["Kabin", "%d kişi" % p.crew], C_TEXT])
	if p.robots > 0:
		rows.append([["Robotik kol", "istasyon kurar · %d robot" % p.robots], C_TEXT])
	if not p.cost.is_empty():
		rows.append([["Fatura", _items_text(p.cost)], C_DIM])
	if p.build_work > 0:
		rows.append([["İnşa", _work_text(p.build_work, true)], C_DIM])
	_set_table(_sd_info_table, rows, 1)


func _sd_refresh_info(v: ContentDb.ShipDef, why: String) -> void:
	if _sd_part >= 0 and _sd_part < _sd_view_parts(_sd_design).size():
		var part := content.get_ship_part(String(_sd_view_parts(_sd_design)[_sd_part]["p"]))
		if part != null:
			_sd_part_info(part)
			return
	_sd_info_title.text = "%s · %s" % [v.short_name, "✓ kurulabilir" if why == "" else "✗ kilitli"]
	_sd_info_title.add_theme_color_override("font_color", C_OK if why == "" else C_WARN)
	var per := sim.def_fuel_for(v, 1000)
	var reach := 0.0 if per <= 0 else float(v.fuel_capacity) / per
	var rows: Array = []
	rows.append([["Kütle", "%s · dolu %s" % [_tons(v.mass), _tons(v.full_mass())]], C_TEXT])
	rows.append([["İtki", "%s kaldırır" % _tons(v.thrust_mass)], C_TEXT])
	rows.append([["Yakıt", "%s · ~%.1f km/s" % [_fmt(v.fuel_capacity, v.fuel if v.fuel != "" else "propellant"), reach]], C_TEXT])
	rows.append([["Enerji", "%s üretim · %s tüketim" % [_kw_of(v.power), _kw_of(v.power_use)]], C_TEXT])
	if v.battery > 0:
		rows.append([["Batarya", _kwh(v.battery * 1000)], C_TEXT])
	var cargo: Array[String] = []
	for c in ["liquid", "gas", "cryo", "solid", "general"]:
		if int(v.cargo_caps.get(c, 0)) > 0:
			cargo.append("%s %s" % [CARGO_NAMES[c], _short(int(v.cargo_caps[c]))])
	if not cargo.is_empty():
		rows.append([["Kargo", " · ".join(cargo)], C_TEXT])
	if v.crew > 0:
		rows.append([["Mürettebat", "%d kişi" % v.crew], C_TEXT])
	if v.founds != "":
		rows.append([["Robotik kol", "istasyon kurar · %d robot" % v.robots], C_TEXT])
	if not v.instruments.is_empty():
		rows.append([["Aletler", _instrument_names(v.instruments)], C_TEXT])
	rows.append([["Fatura", _items_text(v.cost)], C_DIM])
	rows.append([["İnşa", _work_text(v.build_work, true)], C_DIM])
	_set_table(_sd_info_table, rows, 1)


## Kisa ozet: kargo, yakit menzili, murettebat.
func _ship_summary(v: ContentDb.ShipDef) -> String:
	var bits: Array[String] = [_tons(v.mass)]
	if v.cargo_capacity > 0:
		bits.append("kargo %s" % _short(v.cargo_capacity))
	var per := sim.def_fuel_for(v, 1000)
	if per > 0:
		bits.append("~%.1f km/s" % (float(v.fuel_capacity) / per))
	if v.crew > 0:
		bits.append("%d kişi" % v.crew)
	return " · ".join(bits)


## Tersaneyi acar; def_id verilirse o tur secili gelir.
func _open_ship_designer(slipway_id: int, def_id := "") -> void:
	if design or _sd_slip != 0:
		return
	_close_ship()
	_close_inspector()
	_close_science()
	_close_builds()
	_sd_slip = slipway_id
	if def_id == "" or content.get_ship(def_id) == null:
		def_id = _sd_ship
	if def_id == "" or content.get_ship(def_id) == null:
		def_id = content.ship_order[0]
		for sid in content.ship_order:
			if sim.ship_unlocked(sid):
				def_id = sid
				break
	_sd_pick_type(def_id, false)
	_view_bar.visible = false
	_sd_bar.visible = true
	_sd_info.visible = true
	_top_ui.visible = false
	var zone := _sd_zone()
	view.top_down = true
	view.pitch = BaseView.PITCH_TOP
	view.reset_north()
	var mid := BaseView.zone_origin(zone) + Vector3(ContentDb.SHIP_GRID, 0, ContentDb.SHIP_GRID) * ModuleArt.SHIP_CELL * 0.5
	view.look_at_point(mid + Vector3(0, 0, 22), 105.0)
	view.pick_slip = slipway_id
	_sd_refresh()
	_sd_frame_later()


func _close_ship_designer() -> void:
	if _sd_slip == 0:
		return
	_sd_slip = 0
	_sd_part = -1
	view.pick_slip = 0
	view.set_part_highlight(-1)
	_sd_bar.visible = false
	_sd_info.visible = false
	_view_bar.visible = true
	_top_ui.visible = true
	view.top_down = false
	_ship_view_key = ""


func _sd_zone() -> Dictionary:
	for z in st().build_zones():
		if int(z["module"]) == _sd_slip:
			return z
	return {}


## Tur secilir: surum dugmeleri yeniden kurulur, en son acik surum secili gelir.
func _sd_pick_type(sid: String, refresh := true) -> void:
	_sd_ship = sid
	var cls := content.get_ship(sid)
	for c in _sd_variant_row.get_children():
		c.queue_free()
	_sd_variant_buttons.clear()
	_sd_option_buttons.clear()
	_sd_opts = []
	_sd_variant = (cls.variants[0] as ContentDb.ShipVariant).id
	for vv in cls.variants:
		var sv: ContentDb.ShipVariant = vv
		if sim.variant_unlocked(sid, sv.id):
			_sd_variant = sv.id
		var b := _button(sv.name, _sd_pick_variant.bind(sv.id))
		b.toggle_mode = true
		b.tooltip_text = sv.description
		b.set_meta("uzun_bas", true)
		b.add_theme_font_size_override("font_size", FONT_SMALL)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_sd_variant_row.add_child(b)
		_sd_variant_buttons[sv.id] = b
		if cls.variants.size() < 2:
			b.visible = false
	for oo in cls.options:
		var so: ContentDb.ShipOption = oo
		var b := _button("+ " + so.name, _sd_toggle_option.bind(so.id))
		b.toggle_mode = true
		b.tooltip_text = so.description
		b.set_meta("uzun_bas", true)
		b.add_theme_font_size_override("font_size", FONT_SMALL)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_sd_variant_row.add_child(b)
		_sd_option_buttons[so.id] = b
	if refresh:
		_sd_refresh()
		_sd_frame_later()


func _sd_pick_variant(vid: String) -> void:
	_sd_variant = vid
	var sv := content.get_variant(_sd_ship, vid)
	_sd_opts = _sd_opts.filter(func(o): return ContentDb.option_fits(sv, content.get_option(_sd_ship, String(o))))
	_sd_refresh()
	_sd_frame_later()


## Donanim secenegi ac/kapa (G15): kizaktaki onizleme ve degerler degisir.
func _sd_toggle_option(oid: String) -> void:
	var want := _sd_opts.duplicate()
	if want.has(oid):
		want.erase(oid)
	else:
		want.append(oid)
	_sd_opts = content.canon_opts(_sd_ship, want)
	_sd_refresh()
	_sd_frame_later()


func _on_ground_tapped(_p: Vector3) -> void:
	pass


## Arayuz yerlesimi oturunca cerceveler (kutu ve cubuk boyu ilk karede belli degil).
func _sd_frame_later() -> void:
	get_tree().create_timer(0.08).timeout.connect(_sd_frame)


## Gemiyi bilgi kutusu ile alt cubuk arasindaki bos alana sigdirir: kutunun
## altindaki ya da sagindaki alandan buyuk olani.
func _sd_frame() -> void:
	if _sd_slip == 0:
		return
	var zone := _sd_zone()
	if zone.is_empty():
		return
	var lo := Vector2i(ContentDb.SHIP_GRID, ContentDb.SHIP_GRID)
	var hi := Vector2i(0, 0)
	for e in _sd_design:
		var p := content.get_ship_part(String(e["p"]))
		if p == null:
			continue
		lo = Vector2i(mini(lo.x, int(e["x"])), mini(lo.y, int(e["y"])))
		hi = Vector2i(maxi(hi.x, int(e["x"]) + p.w), maxi(hi.y, int(e["y"]) + p.h))
	if hi.x <= lo.x:
		lo = Vector2i(0, 0)
		hi = Vector2i(ContentDb.SHIP_GRID, ContentDb.SHIP_GRID)
	lo -= Vector2i(1, 1)
	hi += Vector2i(1, 1)
	var o := BaseView.zone_origin(zone)
	var cell := ModuleArt.SHIP_CELL
	var box := Rect2(o.x + lo.x * cell, o.z + lo.y * cell, (hi.x - lo.x) * cell, (hi.y - lo.y) * cell)
	var screen := get_viewport().get_visible_rect().size
	var info := _sd_info.get_global_rect()
	var bar_top := _sd_bar.get_global_rect().position.y
	var below := Rect2(0, info.end.y, screen.x, maxf(bar_top - info.end.y, 1.0))
	var right := Rect2(info.end.x, 0, maxf(screen.x - info.end.x, 1.0), bar_top)
	if bar_top < screen.y * 0.3:
		return
	var fit_below := minf(below.size.x / box.size.x, below.size.y / box.size.y)
	var fit_right := minf(right.size.x / box.size.x, right.size.y / box.size.y)
	view.frame_box(box, below if fit_below >= fit_right else right, screen)


func _sd_build_ship() -> void:
	var sci := sim.design_research_unlock(_sd_ship, _sd_variant, _sd_opts)
	if sci != "":
		_offer_research_for(sci, content.design_def(content.option_design(_sd_ship, _sd_variant, _sd_opts)).short_name)
		return
	var action := { "type": "build_ship", "at": _focus, "slipway": _sd_slip, "ship": _sd_ship, "variant": _sd_variant,
		"options": _sd_opts.duplicate() }
	if _do(action):
		var v := content.design_def(_sd_design)
		_close_ship_designer()
		_toast_msg("%s %s kızakta" % [SYM_BUILD, v.short_name], "Malzeme depoya gelince inşa başlar.")
	else:
		_toast_msg("Gemi inşası başlatılamadı: " + sim.variant_blocker(_sd_ship, _sd_variant, _sd_opts))


func _sd_refresh() -> void:
	if _sd_slip == 0:
		return
	for sid in _sd_type_buttons.keys():
		var b: Button = _sd_type_buttons[sid]
		b.set_pressed_no_signal(sid == _sd_ship)
		var tsci := "" if sim.ship_unlocked(sid) else \
			sim.design_research_unlock(sid, (content.get_ship(sid).variants[0] as ContentDb.ShipVariant).id)
		b.modulate = Color(1, 1, 1, 1.0 if sim.ship_unlocked(sid) or tsci != "" else 0.45)
		var vname := ""
		if sid == _sd_ship and content.get_ship(sid).variants.size() > 1:
			vname = content.get_variant(sid, _sd_variant).name
		if tsci != "":
			vname = ("%s sürüyor" % SYM_WAIT) if sim.is_queued(tsci) else "araştır"
		(b.get_meta("sub") as Label).text = vname
		(b.get_meta("sub") as Label).add_theme_color_override("font_color", _sci_col(tsci) if tsci != "" else C_DIM)
		(b.get_meta("name") as Label).add_theme_color_override("font_color", _sci_col(tsci) if tsci != "" else Color(0.91, 0.93, 0.96))
	for vid in _sd_variant_buttons.keys():
		var b: Button = _sd_variant_buttons[vid]
		b.set_pressed_no_signal(vid == _sd_variant)
		var vsci := "" if sim.variant_unlocked(_sd_ship, vid) else sim.design_research_unlock(_sd_ship, vid)
		b.modulate = Color(1, 1, 1, 1.0 if sim.variant_unlocked(_sd_ship, vid) or vsci != "" else 0.45)
		_mark_research(b, vsci != "", vsci)
	var sv := content.get_variant(_sd_ship, _sd_variant)
	for oid in _sd_option_buttons.keys():
		var b: Button = _sd_option_buttons[oid]
		b.set_pressed_no_signal(_sd_opts.has(oid))
		b.visible = ContentDb.option_fits(sv, content.get_option(_sd_ship, oid))
		var osci := "" if sim.variant_unlocked(_sd_ship, _sd_variant, [oid]) else sim.design_research_unlock(_sd_ship, _sd_variant, [oid])
		b.modulate = Color(1, 1, 1, 1.0 if sim.variant_unlocked(_sd_ship, _sd_variant, [oid]) or osci != "" else 0.45)
		_mark_research(b, osci != "", osci)
	var design := content.option_design(_sd_ship, _sd_variant, _sd_opts)
	if design != _sd_design:
		_sd_part = -1
		view.set_part_highlight(-1)
	_sd_design = design
	var why := sim.variant_blocker(_sd_ship, _sd_variant, _sd_opts)
	var v := content.design_def(_sd_design)
	if why != "":
		_sd_status.text = "✗ " + why
		_sd_status.add_theme_color_override("font_color", C_WARN)
	else:
		_sd_status.text = "%s — %s" % [v.short_name, sv.description]
		_sd_status.add_theme_color_override("font_color", C_OK)
	_sd_refresh_info(v, why)
	# Tek arastirma eksikse dugme arastirmayi siraya almayi sorar.
	var sci := sim.design_research_unlock(_sd_ship, _sd_variant, _sd_opts) if why != "" else ""
	_sd_build.disabled = why != "" and sci == ""
	_sd_build.text = "İnşa et" if sci == "" else ("%s %s" % [SYM_WAIT, content.get_science(sci).name] \
		if sim.is_queued(sci) else "Araştır: %s" % content.get_science(sci).name)
	_sd_build.theme_type_variation = "" if sci != "" else "PrimaryButton"
	_mark_research(_sd_build, sci != "", sci)
	_ship_view_key = ""


const CARGO_NAMES := { "liquid": "sıvı", "gas": "gaz", "cryo": "kriyo", "solid": "katı", "general": "genel" }


## Kizaklardaki gemileri ve tasarimdaki taslagi 3D'ye verir (degisince).
func _sync_slip_ships() -> void:
	var list: Array = []
	var key := ""
	var zones := {}
	for z in st().build_zones():
		zones[int(z["module"])] = z
	for sh in sim.ships:
		if sh.slipway == 0 or sh.at != _focus or not zones.has(sh.slipway):
			continue
		if sh.slipway == _sd_slip:
			continue
		var look := BaseView.Look.OK if sh.state == Sim.ShipState.READY else BaseView.Look.BUILD
		list.append({ "zone": zones[sh.slipway], "design": _sd_view_parts(sim.ship_def(sh).design), "look": look,
			"info": { "ship": sh.id } })
		key += "%d:%d:%d;" % [sh.id, sh.slipway, look]
	# Limanlar: koridor her zaman, yanasik gemi varsa ucunda (docs/11 G9).
	# Oyuncu gemisi ve alici gemi (docs/11 §4.1) yanasirken, kenetliyken ve
	# ayrilirken limanda; yanasma ve ayrilma iticilerle oynar.
	var moving: Array = []                # [hucre, PortMotion, ilerleme]
	var seen := {}
	var berths: Array = st()._mods_of("berth").filter(func(m: Sim.StationModule) -> bool: return m.is_built())
	for m in berths:
		seen[m.id] = true
		var e := { "port": Vector2i(m.x, m.y), "up": st().is_mine(), "look": BaseView.Look.OK }
		var tag := "b"
		var motion := _player_port_motion(m.id)
		if motion.x >= 0.0:
			var w: Dictionary = _port_watch.get(m.id, _port_leaving.get(m.id, {}))
			e["design"] = w["design"]
			e["info"] = { "ship": int(w["ship"]) }
			e["glide"] = int(w.get("glide", 0))
			tag = "s%d" % int(w["ship"])
		else:
			motion = _buyer_motion(m.id)
			if motion.x >= 0.0:
				e["design"] = _sd_view_parts(content.scenario.buyer.design)
				e["far"] = true    # alici gemi bekleme yerinden degil, uzaktan gelir
				e["info"] = { "buyer": true }
			else:
				motion = _freight_motion(m.id)
				if motion.x >= 0.0:
					e["design"] = _sd_view_parts(content.scenario.buyer.design)
					e["far"] = true
					e["info"] = _freight_anim[m.id]["info"]
					tag = "f%d" % int(e["info"]["order"])
		if motion.x >= 0.0:
			e["motion"] = true
			# Kenetli gorunen gemi (kayit, odak) kapaklari acik gelir.
			e["hatch"] = 1.0 if int(motion.x) == BaseView.PortMotion.DOCKED else 0.0
			moving.append([e["port"], int(motion.x), motion.y])
		list.append(e)
		key += "p%d:%s;" % [m.id, tag if motion.x >= 0.0 else "-"]
	# Limani bekleyen ve uzaktan gelen gemiler (buyuk gemiler yalniz limana
	# yanasir): limanin yanasma baslangicinda beklerler.
	var holds: Array = []                 # [sira, ilerleme]
	var hold_cell := Vector2i(0, 0)
	var have_cell := false
	if not berths.is_empty():
		hold_cell = Vector2i(berths[0].x, berths[0].y)
		have_cell = true
	if not have_cell and not st().modules.is_empty():
		hold_cell = Vector2i(st().modules[0].x, st().modules[0].y)
	var now_t := st().tick + _tick_fraction()
	var inbound := float(content.scenario.dock_ticks * INBOUND_DOCKS)
	_hold_slot_of.clear()
	var hold_ids := {}
	key += _sync_parking(list)
	for sh in sim.ships:
		if sh.at != _focus or sh.slipway != 0 or _park.has(sh.id):
			continue
		var u := -1.0
		if sh.state == Sim.ShipState.DOCKING:
			u = 1.0
			_inbound_seen[sh.id] = { "done": true }
		elif sh.state == Sim.ShipState.TRANSIT and float(sh.arrive_tick) - now_t < inbound:
			u = 1.0 - (float(sh.arrive_tick) - now_t) / inbound
			# Akista uzaktan gelis gercek surede oynar (sim'in penceresi cok kisa).
			var ib: Dictionary = _inbound_seen.get(sh.id, {})
			if ib.is_empty() or ib.has("done"):
				ib = { "flow": _flow_mode() and _port_watch_ready, "fstart": _flow_clock }
				_inbound_seen[sh.id] = ib
			if bool(ib.get("flow", false)):
				u = clampf((_flow_clock - float(ib["fstart"])) / FLOW_INBOUND_SECONDS, 0.0, 1.0)
		if u < 0.0:
			continue
		hold_ids[sh.id] = true
		_hold_slot_of[sh.id] = holds.size()
		list.append({ "hold": hold_cell, "up": st().is_mine(), "look": BaseView.Look.OK,
			"design": _sd_view_parts(sim.ship_def(sh).design), "slot": holds.size(), "info": { "ship": sh.id } })
		key += "h%d;" % sh.id
		holds.append([holds.size(), u])
	for id in _inbound_seen.keys():
		if not hold_ids.has(id):
			_inbound_seen.erase(id)
	for id in _port_watch.keys():
		if not seen.has(id):
			_port_watch.erase(id)
	for id in _port_leaving.keys():
		if not seen.has(id):
			_port_leaving.erase(id)
	_port_watch_ready = true
	if _sd_slip != 0 and zones.has(_sd_slip):
		list.append({ "zone": zones[_sd_slip], "design": _sd_view_parts(_sd_design), "look": BaseView.Look.OK,
			"hatch": _sd_hatch })
		key += "d%d:%s" % [_sd_slip, ContentDb.design_key(ContentDb.canon_design(_sd_design))]
	key += str(_focus)
	if key != _ship_view_key:
		_ship_view_key = key
		view.show_ships(list)
	for mv in moving:
		view.set_port_ship_motion(mv[0], mv[1], mv[2])
	for h in holds:
		view.set_hold_ship_motion(h[0], h[1])
	for id in _park:
		var p: Dictionary = _park[id]
		if bool(p["leave"]):
			view.set_park_ship_motion(id, true, _anim_progress(p))
		else:
			view.set_park_ship_motion(id, false, _anim_progress(p) / PARK_SPAN if int(p["glide"]) > 0 else 1.0)


## Park yeri (yalniz goruntu): istasyonda bekleyen gemiler. Gemi id ->
## { slot, glide: suzulme no (0 = dogrudan yerinde), leave, start, flow, fstart }.
var _park: Dictionary = {}
var _park_serial := 0
const PARK_SPAN := 2.0                ## limandan park yerine suzulme (yanasma suresi biriminde)


## Bekleyen gemileri park yerine yazar; doner: sahne anahtarina eklenecek ozet.
## Limanin bosalmasini bekleyen gemi park etmisse yerinde bekler.
func _sync_parking(list: Array) -> String:
	var here := {}
	for sh in sim.ships:
		here[sh.id] = true
		var p: Dictionary = _park.get(sh.id, {})
		var known := not p.is_empty() and not bool(p["leave"])
		if sh.at == _focus and sh.slipway == 0 and (sh.state == Sim.ShipState.WAITING \
				or (known and sh.state == Sim.ShipState.DOCKING)):
			if not known:
				p = { "slot": _free_park_slot(), "glide": 0, "leave": false }
				p.merge(_anim_start())
				if _port_watch_ready:
					_park_serial += 1
					p["glide"] = _park_serial
				_park[sh.id] = p
		elif p.is_empty():
			continue
		elif sh.state == Sim.ShipState.TRANSIT and sh.at != _focus:
			if known:
				p["leave"] = true
				p["glide"] = 0
				p.merge(_anim_start(), true)
			if _anim_progress(p) >= BaseView.DEPART_SPAN:
				_park.erase(sh.id)
		else:
			_park.erase(sh.id)
	for id in _park.keys():
		if not here.has(id):
			_park.erase(id)
	var key := ""
	for id in _park:
		var p: Dictionary = _park[id]
		list.append({ "park": int(p["slot"]), "up": st().is_mine(), "look": BaseView.Look.OK, "glide": int(p["glide"]),
			"design": _sd_view_parts(sim.ship_def(sim.get_ship(id)).design), "info": { "ship": id } })
		key += "k%d:%d:%d;" % [id, int(p["slot"]), int(p["glide"])]
	return key if key == "" else key + str(view.layout_bounds())


func _free_park_slot() -> int:
	var used := _park.values().map(func(p: Dictionary) -> int: return int(p["slot"]))
	var n := 0
	while used.has(n):
		n += 1
	return n


## Uzaktan gelen gemi varistan bu kadar yanasma suresi once gorunur.
const INBOUND_DOCKS := 3
## Akista uzaktan gelis (2 km'den bekleme yerine) gercek saniye.
const FLOW_INBOUND_SECONDS := 3.0
## Uzaktan gelen gemi -> { flow, fstart } ya da { done } (akista gelis yanasmaya
## kesintisiz baglanir).
var _inbound_seen: Dictionary = {}
## Geri donen gemi -> donus manevrasi oynatildigi turn_tick (bir kez oynar).
var _turn_seen: Dictionary = {}
## Gemi ekrani geri cagirmadan bu kadar tick icinde aciksa manevra oynar.
const TURN_FRESH_TICKS := 6
## Limani bekleyen/gelen gemi -> sahnedeki sira (gemi ekrani kamerasi icin).
var _hold_slot_of: Dictionary = {}


## Istasyonda yapilmis Gemi Limani var mi?
func _has_port(station_id: int) -> bool:
	var s := sim.get_station(station_id)
	if s == null:
		return false
	for m in s.modules:
		if s.is_ship_berth(m.def_id) and m.is_built():
			return true
	return false


## Limandaki oyuncu gemisi: (BaseView.PortMotion, ilerleme 0..1), yoksa x = -1.
## Sim gemiyi aninda yanastirir ve kaldirir; burada yeni gelen gemi dock_ticks
## boyunca yaklasir, giden gemi ayni surede ayrilir. Izleme sifirlandiktan
## sonraki ilk esitlemede limanda olan gemi kenetli gorunur (kayit, odak).
func _player_port_motion(port: int) -> Vector2:
	var docked := st().ship_at_port(port)
	var w: Dictionary = _port_watch.get(port, {})
	if docked != null:
		if w.is_empty() or int(w["ship"]) != docked.id:
			w = { "ship": docked.id, "design": _sd_view_parts(sim.ship_def(docked).design) }
			w.merge(_anim_start() if _port_watch_ready else { "start": -1.0e9, "flow": false })
			if _port_watch_ready and _park.has(docked.id):
				_park_serial += 1
				w["glide"] = _park_serial    # park yerinden suzulerek yanasir
			# Akista yolda gorulen gemi gelisini bitirmeden yanasmaz: yanasma,
			# gelisin kalan kismindan sonra baslar (u < 0 = hala geliyor).
			var ib: Dictionary = _inbound_seen.get(docked.id, {})
			if bool(w["flow"]) and bool(ib.get("flow", false)):
				var left := 1.0 - clampf((_flow_clock - float(ib["fstart"])) / FLOW_INBOUND_SECONDS, 0.0, 1.0)
				w["fstart"] = _flow_clock + left * FLOW_INBOUND_SECONDS
			_port_watch[port] = w
			_port_leaving.erase(port)
		var u := _anim_progress(w)
		if bool(w.get("flow", false)) and u < 0.0:
			return Vector2(BaseView.PortMotion.APPROACH, maxf((_flow_clock - float(w["fstart"])) / FLOW_INBOUND_SECONDS, -1.0))
		if u < 1.0:
			return Vector2(BaseView.PortMotion.APPROACH, maxf(u, 0.0))
		return Vector2(BaseView.PortMotion.DOCKED, 0.0)
	if not w.is_empty():
		_port_watch.erase(port)
		var gone := sim.get_ship(int(w["ship"]))
		if gone == null or gone.at != _focus or gone.state != Sim.ShipState.WAITING:
			_port_leaving[port] = { "ship": w["ship"], "design": w["design"] }
			_port_leaving[port].merge(_anim_start())
		# Yoksa kalkmiyor, park ediyor: _sync_parking.
	var lv: Dictionary = _port_leaving.get(port, {})
	if not lv.is_empty():
		var v := _anim_progress(lv)
		if v < BaseView.DEPART_SPAN:
			return Vector2(BaseView.PortMotion.DEPART, maxf(v, 0.0))
		_port_leaving.erase(port)
	return Vector2(-1, 0)


## Alici gemi bu limanda mi: (BaseView.PortMotion, ilerleme 0..1), yoksa x = -1.
## Yanasma sim'in dock_ticks suresine bagli; satis bitince ayni surede ayrilir.
func _buyer_motion(port: int) -> Vector2:
	var s := st()
	var dt := float(maxi(content.scenario.dock_ticks, 1))
	var a: Dictionary = _buyer_anim.get(port, {})
	if s.buyer_port == port and (s.buyer_state == Sim.BuyerState.DOCKING or s.buyer_state == Sim.BuyerState.LOADING):
		if a.get("kind", "") != "in":
			# Akista ilk gorulen yanasma gercek surede oynar; yuklerken ilk
			# gorulen alici (kayit, odak) kenetli gelir.
			a = { "kind": "in", "flow": false }
			if s.buyer_state == Sim.BuyerState.DOCKING and _flow_mode() and _port_watch_ready:
				a.merge(_anim_start(), true)
			_buyer_anim[port] = a
		if not a["flow"]:
			# Izleme: sim'e bagli (yanasma buyer_tick - dock_ticks'te basladi).
			if s.buyer_state == Sim.BuyerState.LOADING:
				return Vector2(BaseView.PortMotion.DOCKED, 0.0)
			a["start"] = float(s.buyer_tick) - dt
		var u := _anim_progress(a)
		if u < 1.0:
			return Vector2(BaseView.PortMotion.APPROACH, clampf(u, 0.0, 1.0))
		return Vector2(BaseView.PortMotion.DOCKED, 0.0)
	if a.get("kind", "") == "in":
		a = {}
		if int(s.buyer_last.get("port", 0)) == port:
			a = { "kind": "out" }
			a.merge(_anim_start())
			_buyer_anim[port] = a
		else:
			_buyer_anim.erase(port)
	elif a.is_empty() and int(s.buyer_last.get("port", 0)) == port and s.buyer_port != port:
		a = { "kind": "out", "flow": false }
	if a.get("kind", "") == "out":
		if not a["flow"]:
			a["start"] = float(s.buyer_last.get("tick", 0))
		var v := _anim_progress(a)
		if v >= 0.0 and v < 1.0:
			return Vector2(BaseView.PortMotion.DEPART, v)
		_buyer_anim.erase(port)
	return Vector2(-1, 0)


## Yuk gemisi bu limanda mi (alici gemi gibi): siparis yanasirken, bosaltirken
## ve bitince ayrilirken. (BaseView.PortMotion, ilerleme 0..1), yoksa x = -1.
var _freight_anim: Dictionary = {}

func _freight_motion(port: int) -> Vector2:
	var o: Sim.Order = null
	for x in st().orders:
		if x.berth_module == port and content.is_freighter(x.supplier_id) \
				and (x.state == Sim.OrderState.DOCKING or x.state == Sim.OrderState.BERTHED):
			o = x
	var a: Dictionary = _freight_anim.get(port, {})
	if o != null and (a.get("kind", "") != "in" or int(a["info"]["order"]) != o.id):
		a = { "kind": "in", "flow": false, "start": float(o.dock_tick), "info":
			{ "order": o.id, "supplier": o.supplier_id, "items": o.items.duplicate(), "station": _focus } }
		if _flow_mode() and _port_watch_ready:
			a.merge(_anim_start(), true)
		_freight_anim[port] = a
	if a.is_empty():
		return Vector2(-1, 0)
	if a["kind"] == "in":
		var u := _anim_progress(a, content.scenario.capsule_dock_ticks)
		if u < 1.0 and (o != null or bool(a["flow"])):
			return Vector2(BaseView.PortMotion.APPROACH, clampf(u, 0.0, 1.0))
		if o != null:
			return Vector2(BaseView.PortMotion.DOCKED, 0.0)
		a["kind"] = "out"
		a.merge(_anim_start(), true)
	var v := _anim_progress(a)
	if v < 1.0:
		return Vector2(BaseView.PortMotion.DEPART, maxf(v, 0.0))
	_freight_anim.erase(port)
	return Vector2(-1, 0)


## Akis rejimi (docs: oyun hizi): 16x ve ustunde gemi yanasma/kalkisi sim
## suresini izlemez, sabit gercek surede oynar. Akista baslayan animasyon hiz
## dusse de akista biter; izlemede baslayan sim suresine bagli kalir.
const FLOW_MIN_RATE := 32.0
const FLOW_DOCK_SECONDS := 2.5        ## akista bir yanasma suresi (gercek sn)


func _flow_mode() -> bool:
	return TICK_RATES[_speed] >= FLOW_MIN_RATE


## Animasyonun baslangici: simdiki sim zamani, rejim, akis saati.
func _anim_start() -> Dictionary:
	return { "start": st().tick + _tick_fraction(), "flow": _flow_mode(), "fstart": _flow_clock }


## Animasyonun ilerlemesi (yanasma suresi biriminde: 1 = bir yanasma).
func _anim_progress(e: Dictionary, span := content.scenario.dock_ticks) -> float:
	if bool(e.get("flow", false)):
		return (_flow_clock - float(e.get("fstart", 0.0))) / FLOW_DOCK_SECONDS
	var dt := float(maxi(span, 1))
	return (st().tick + _tick_fraction() - float(e.get("start", 0.0))) / dt


func _sd_view_parts(d: Array) -> Array:
	var out: Array = []
	for e in d:
		var p := content.get_ship_part(String(e["p"]))
		if p == null:
			continue
		out.append({ "p": p.id, "x": int(e["x"]), "y": int(e["y"]), "w": p.w, "h": p.h })
	return out


# ------------------------------------------------------------ insaat sirasi ---
# Ust paneldeki kutucuk suren insaati gosterir; dokununca istasyonun insaat
# sirasi acilir. Kirmizi nokta: eksik yapi tasi (stokta ve sipariste yok).
# Yesil: tamam ya da siparisi verilmis. Sira ▲▼ ve "en one al" ile degisir.

func _build_builds() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.visible = false
	shade.gui_input.connect(func(e: InputEvent) -> void:
		_shade_tap(shade, e, _close_builds))
	_ui.add_child(shade)
	_builds = shade
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	var panel := _panel()
	panel.custom_minimum_size = Vector2(900, 0)
	panel.add_theme_stylebox_override("panel", _box(Color(C_PANEL, 0.94), Color(1, 1, 1, 0.1), 24))
	_fit_panels.append([panel, 900, 32])
	center.add_child(panel)
	var box := _vbox(14)
	panel.add_child(_margin(box, 16, 20))
	_builds_title = _label(FONT_TITLE)
	_builds_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_builds_title)
	var tabs := _hbox(8)
	box.add_child(tabs)
	_builds_tabs = []
	for i in 2:
		var tb := _button("İnşaat" if i == 0 else "Bakım", _set_builds_tab.bind(i))
		tb.toggle_mode = true
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(tb)
		_builds_tabs.append(tb)
	# Butun bolumler kaydirilir: ayrinti acilinca pencere ekrandan tasmaz.
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 760)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_fit_scrolls.append([scroll, 1000, 400])
	_builds_scroll = scroll
	box.add_child(scroll)
	var inner := _vbox(CARD_GAP)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	var sum_card := _card(inner)
	_builds_supply = _card_of(sum_card)
	var supply := _hbox(12)
	sum_card.add_child(supply)
	_builds_dot = _dot_button(_toggle_builds_total)
	supply.add_child(_builds_dot)
	_builds_summary = _label(FONT_SMALL)
	_builds_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_builds_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_builds_summary.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	supply.add_child(_builds_summary)
	supply.add_child(_help_btn("İnşaat sırası", "Modüller sırayla kurulur; yapı taşı (▦ yapı elemanı, ❂ mekanizma, ⌁ elektronik) depoya gelince inşaat başlar.\n"
		+ "%s malzeme tamam (yolda olanlar dahil) · %s eksik var: dokun, eksik listesi ve sipariş düğmesi açılır.\n" % [_swatch(C_OK), _swatch(C_DOT_BAD)]
		+ "⇈ ▲ ▼ sırayı değiştirir, × inşaatı kaldırır (yapı taşları depoya döner).\n"
		+ "%s inşa ediliyor · ➶ yapı taşı yolda · %s önündekileri bekliyor · ~₢ alınacak malzemenin bugünkü fiyatı." % [SYM_BUILD, SYM_WAIT]))
	var detail := _vbox(8)
	detail.visible = false
	sum_card.add_child(detail)
	_builds_detail = detail
	_builds_detail_text = _label(FONT_SMALL, C_DIM)
	_builds_detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_builds_detail_text)
	# Siparisin dokumu: kalem kalem adet, agirlik, mal ve tasima bedeli.
	_builds_bill = _info_grid(5)
	detail.add_child(_builds_bill)
	_builds_order = _button("Sipariş ver", _order_from_builds)
	_builds_order.theme_type_variation = "PrimaryButton"
	detail.add_child(_builds_order)
	_add_work_view(inner, scroll)
	_builds_list = _vbox(10)
	_builds_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_child(_builds_list)
	box.add_child(_button("Kapat ×", _close_builds))


## Is gucu bolumu (cam kutu): tek satirlik ozet, tamami akordeondur. Acilinca
## robot ve insan sayisi, arttir/azalt; yer yoksa ne gerektigini soyleyen
## satir; Yasam Birimi ve Robot Istasyonu kurma dugmeleri. scroll verilirse
## dugmeye gidilirken ortalanir.
func _add_work_view(box: VBoxContainer, scroll: ScrollContainer = null) -> Dictionary:
	var v := { "scroll": scroll, "rows": [] }
	var card := _card(box)
	v["root"] = _card_of(card)
	var body := _vbox(6)
	# Akordeon: kapali gelir; acik/kapali durumu bolumler arasinda ortak.
	var fh := _fold_head(card, func() -> void:
		_set_work_fold(not bool(_fold_open.get("isgucu", false))))
	v["toggle"] = fh[0]
	v["fold"] = fh[1]
	v["body"] = body
	card.add_child(body)
	for kind in ["robot", "crew"]:
		var row := _hbox(10)
		body.add_child(row)
		var l := _label(FONT_SMALL)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
		var minus := _button("−", _work_change.bind(kind, -1), Vector2(TOUCH_HEIGHT + 12, TOUCH_HEIGHT))
		var plus := _button("+", _work_change.bind(kind, 1), Vector2(TOUCH_HEIGHT + 12, TOUCH_HEIGHT))
		row.add_child(minus)
		row.add_child(plus)
		var hint := Button.new()
		hint.custom_minimum_size = Vector2(0, TOUCH_HEIGHT - 16)
		hint.flat = true
		hint.alignment = HORIZONTAL_ALIGNMENT_LEFT
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.add_theme_font_size_override("font_size", FONT_SMALL - 2)
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			hint.add_theme_color_override(k, C_CAUTION)
		hint.visible = false
		hint.pressed.connect(func() -> void:
			if String(hint.get_meta("mid", "")) != "":
				_point_to_build(String(hint.get_meta("mid")), v))
		body.add_child(hint)
		v["robot" if kind == "robot" else "crew"] = l
		v["rbtn" if kind == "robot" else "cbtn"] = [minus, plus]
		v["rhint" if kind == "robot" else "chint"] = hint
	for mid in content.module_order:
		if not WORK_MODS.has(mid):
			continue
		var row := _hbox(12)
		var l := _label(FONT_SMALL)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(l)
		var b := _plus_button(String(mid))
		row.add_child(b)
		body.add_child(row)
		(v["rows"] as Array).append([l, String(mid), b, row])
	_work_views.append(v)
	_refresh_work_fold(v)
	return v


func _set_work_fold(open: bool) -> void:
	_fold_open["isgucu"] = open
	for v in _work_views:
		_refresh_work_fold(v)
	if open:
		_refresh_work_views()
	if persist:
		_save_settings()


func _refresh_work_fold(v: Dictionary) -> void:
	var open := bool(_fold_open.get("isgucu", false))
	(v["body"] as Control).visible = open
	_paint_fold(v["toggle"], open, _work_level())
	(v["fold"] as Button).text = _work_summary()


## Is gucu kutusundaki en agir uyari: 2 yasam destegi yok, 1 yeni robot ya da
## insana yer yok ya da pay verilen yer yetmiyor, 0 uyari yok.
func _work_level() -> int:
	if sim == null:
		return 0
	var here := st()
	if here.crew > 0 and not here.crew_supplied:
		return 2
	if here.robots_built + here.robots_queued >= here.robot_slots() \
			or here.crew + here.crew_on_way() >= here.crew_capacity():
		return 1
	return 0 if _share_warnings(here.staff_split()).is_empty() else 1


## Is gucunun tek satirlik ozeti: calisan robot ve insan, sirada/yolda olanlar.
func _work_summary() -> String:
	if sim == null:
		return "İş gücü"
	var here := st()
	var t := "İş gücü: %s %d robot" % [SYM_ROBOT, here.robot_count()]
	if here.robots_queued > 0:
		t += " (+%d)" % here.robots_queued
	t += " · %s %d insan" % [SYM_CREW, here.crew_working()]
	if here.crew_on_way() > 0:
		t += " (+%d)" % here.crew_on_way()
	if here.crew > 0 and not here.crew_supplied:
		t += " · %s O₂/su yok" % SYM_WARN
	return t


## Gorunen is gucu bolumlerini yeniler (insaat, Bilim, Yorunge cagirir).
func _refresh_work_views() -> void:
	for v in _work_views:
		if (v["root"] as Control).is_visible_in_tree():
			_refresh_work_view(v)


func _refresh_work_view(v: Dictionary) -> void:
	_refresh_work_fold(v)
	if not (v["body"] as Control).visible:
		return
	var here := st()
	# Robotlar: calisan (yerlesik + uretilmis), uretilmis/yuva, sirada.
	var slots := here.robot_slots()
	var r := "%s Robot: %d çalışıyor" % [SYM_ROBOT, here.robot_count()]
	if slots > 0 or here.robots_built > 0:
		r += " · üretilen %d/%d yuva" % [here.robots_built, slots]
	if here.robots_queued > 0:
		r += " · %d sırada" % here.robots_queued
	(v["robot"] as Label).text = r
	var rb: Array = v["rbtn"]
	(rb[0] as Button).disabled = here.robots_queued <= 0 and here.robots_built <= 0
	(rb[0] as Button).tooltip_text = "Robot siparişini geri al" if here.robots_queued > 0 \
		else "Bir robotu sök (yapı taşları depoya döner)"
	(rb[1] as Button).disabled = here.robots_built + here.robots_queued >= slots
	(rb[1] as Button).tooltip_text = "Robot üret (%s)" % _items_text(content.scenario.robot_cost)
	var rmod := _work_module("robot_slots")
	var rh := ""
	if slots <= 0:
		rh = "Robot üretmek için %s gerekli ›" % _work_mod_name(rmod, "Robot İstasyonu")
	elif here.robots_built + here.robots_queued >= slots:
		rh = "Robot yuvaları dolu: yeni %s gerekli ›" % _work_mod_name(rmod, "Robot İstasyonu")
	_set_work_hint(v["rhint"], rh, rmod)
	# Insanlar: calisan (ekip + gemi murettebati), kalici ekip/yer, yolda.
	var cap := here.crew_capacity()
	var c := "%s İnsan: %d çalışıyor · kalıcı ekip %d/%d" % [SYM_CREW, here.crew_working(), here.crew, cap]
	if here.crew_on_way() > 0:
		c += " · %d yolda" % here.crew_on_way()
	if here.crew > 0 and not here.crew_supplied:
		c += " · %s O₂/su yok" % SYM_WARN
	(v["crew"] as Label).text = c
	var cost := content.scenario.crew_hire_credits
	var cb: Array = v["cbtn"]
	(cb[0] as Button).disabled = here.crew <= 0
	(cb[0] as Button).tooltip_text = "Bir kişiyi Dünya'ya gönder"
	(cb[1] as Button).disabled = here.crew + here.crew_on_way() >= cap or sim.spendable() < cost
	(cb[1] as Button).tooltip_text = "Ekip getir +1 (%s ₢, Dünya roketiyle gelir)" % _short(cost)
	var cmod := _work_module("crew_capacity")
	var ch := ""
	if cap <= 0:
		ch = "Kalıcı ekip için %s gerekli ›" % _work_mod_name(cmod, "Yaşam Birimi")
	elif here.crew + here.crew_on_way() >= cap:
		ch = "Yaşam yeri dolu: yeni %s gerekli ›" % _work_mod_name(cmod, "Yaşam Birimi")
	_set_work_hint(v["chint"], ch, cmod)
	# Akordeon satirlari: adet ve "+" (Imalat satirlari gibi).
	for e in v["rows"]:
		var mid: String = e[1]
		var d := content.get_module(mid)
		var shown := _family_shown(mid)
		(e[3] as Control).visible = shown
		if not shown:
			continue
		var n := _family_count(mid, here)
		(e[0] as Label).text = "%s %s  %s%s" % [_module_symbol(mid), d.display_name, n["text"],
			"" if int(n["pending"]) == 0 else "  +%d inşaatta" % n["pending"]]
		(e[0] as Label).add_theme_color_override("font_color", C_TEXT if int(n["built"]) + int(n["pending"]) > 0 else C_DIM)


func _set_work_hint(b: Button, text: String, mid: String) -> void:
	b.visible = text != ""
	b.text = text
	b.set_meta("mid", mid)


## Bu istasyonda kurulabilen, verilen alani (robot_slots / crew_capacity)
## olan ilk kucuk boy modul.
func _work_module(field: String) -> String:
	for mid in content.module_order:
		var d := content.get_module(mid)
		if d.tier == 1 and d.allowed_at(st().site_kind()) and int(d.get(field)) > 0:
			return d.id
	return ""


func _work_mod_name(mid: String, fallback: String) -> String:
	return fallback if mid == "" else content.get_module(mid).display_name


func _work_change(kind: String, delta: int) -> void:
	var here := st()
	if kind == "robot":
		if delta > 0:
			_build_robot()
		elif here.robots_queued > 0:
			_unqueue_robot()
		elif _do(_at({ "type": "scrap_robot" })):
			_toast_msg("%s Robot söküldü" % SYM_ROBOT, "Yapı taşları depoya döndü.")
	else:
		if delta > 0:
			_hire_crew()
		else:
			_dismiss_crew()
	_builds_key = ""
	if _builds.visible:
		_refresh_builds()
	_refresh_work_views()


## Bir modulun kurma dugmesini gosterir: ayni bolumdeki akordeon acilir,
## dugme kaydirma alaninin ortasina gelir ve buyuyup kuculerek (zoom) parlar.
func _point_to_build(mid: String, v: Dictionary) -> void:
	_set_work_fold(true)
	_refresh_work_view(v)
	for e in v["rows"]:
		if String(e[1]) == mid:
			_zoom_target = e[2]
			_zoom_scroll = v["scroll"]
	_zoom_to_target.call_deferred()


var _zoom_target: Control
var _zoom_scroll: ScrollContainer
var _zoom_tween: Tween


func _zoom_to_target() -> void:
	var t := _zoom_target
	if t == null or not is_instance_valid(t):
		return
	# Dizim bir kare sonra oturur: once kaydir, sonra buyut.
	await get_tree().process_frame
	if not is_instance_valid(t):
		return
	var sc := _zoom_scroll
	if sc != null and is_instance_valid(sc):
		# Dugme kaydirma alaninin ortasina gelsin (kenarda buyurken kirpilmasin).
		var top := t.global_position.y - sc.global_position.y + sc.scroll_vertical
		sc.scroll_vertical = int(top - (sc.size.y - t.size.y) / 2.0)
	if _zoom_tween != null and _zoom_tween.is_valid():
		_zoom_tween.kill()
	t.pivot_offset = t.size / 2.0
	t.scale = Vector2.ONE
	_zoom_tween = create_tween()
	for i in 3:
		_zoom_tween.tween_property(t, "scale", Vector2(1.3, 1.3), 0.22).set_trans(Tween.TRANS_SINE)
		_zoom_tween.parallel().tween_property(t, "modulate", Color(1.4, 1.25, 0.9), 0.22)
		_zoom_tween.tween_property(t, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_SINE)
		_zoom_tween.parallel().tween_property(t, "modulate", Color.WHITE, 0.22)
	t.grab_focus()


## Lojistik ekrani (docs/11 §3): istasyon kurallari, hat basina danisman,
## tasiyicilarin tahsisi. Bilgi penceresi gibi ortu + panel.
func _build_logistics() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.visible = false
	shade.gui_input.connect(func(e: InputEvent) -> void:
		_shade_tap(shade, e, _close_logistics))
	_ui.add_child(shade)
	_logi = shade
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	var panel := _panel()
	panel.custom_minimum_size = Vector2(1000, 0)
	_logi_panel = panel
	_fit_panels.append([panel, 1000, 32])
	center.add_child(panel)
	var box := _vbox(14)
	panel.add_child(_margin(box, 16, 20))
	var title := _label(FONT_TITLE)
	title.text = "Lojistik"
	_logi_title = title
	box.add_child(_with_help(title, "Lojistik", "Her istasyonda her malzeme grubunun kuralları var. Kartın “Kurallar ▾” düğmesi kural düğmelerini açar; açık kuralın çizgisi çubukta kendi renginde görünür, sürükleyerek yerini ayarlarsın.\n"
		+ "Turuncu, Dünya'dan satın al: stok çizginin altına inince tam kapsül ısmarlanır; Gemi Limanı kuruluysa büyük ve ucuz yük gemisi, depo yarıya inince gelir. Sığmıyorsa ya da kredi yetmiyorsa beklenir, "
		+ "%20'nin altında beklenmez.\n"
		+ "Yeşil, Dünya'ya sat: çizginin üstü alıcı gemiye satılır.\n"
		+ "Mavi, başka üsten iste: Şafak'ta madenlerden, madende Şafak'tan; stok çizginin altına inince getirilir.\n"
		+ "Mor, Şafak'a gönder: madende çizginin üstü Şafak'a gider.\n"
		+ "Otomatik taşıyıcılar istekleri en acilinden başlayarak taşır; dolu gitmeye değmeyen sefere çıkmaz."))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 760)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_fit_scrolls.append([scroll, 760, 660])
	_logi_scroll = scroll
	# Sekmeler listenin ustunde sabit durur: hangi istasyonun ayarlandigi hep
	# gorunur. Ayni anda tek istasyon.
	_logi_tabs = HFlowContainer.new()
	_logi_tabs.add_theme_constant_override("h_separation", 8)
	_logi_tabs.add_theme_constant_override("v_separation", 8)
	box.add_child(_logi_tabs)
	box.add_child(scroll)
	_logi_list = _vbox(CARD_GAP)
	_logi_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_logi_list)
	box.add_child(_button("Kapat ×", _close_logistics))


## tab: acilacak sekme; bos ise bakilan istasyon.
func _open_logistics(tab := "") -> void:
	if design:
		return
	_close_map()
	_close_ship()
	_close_inspector()
	_logi.visible = true
	_show_logi_tab(tab if tab != "" else "s%d" % _focus)


func _open_logistics_from_map() -> void:
	_open_logistics("ships")


func _show_logi_tab(tab: String) -> void:
	_logi_tab = tab
	_logi_key = ""
	_logi_scroll.scroll_vertical = 0
	_refresh_logistics()


## Sekmeler: [[anahtar, ad], ...].
func _logi_tab_list() -> Array:
	var out: Array = [["s0", "☀ " + _station_name(0)]]
	if sim.outposts.any(func(o: Sim) -> bool: return o.is_mine()):
		out.append(["all", "◆ Tüm madenler"])
	for o in sim.outposts:
		out.append(["s%d" % o.station_id, ("☼ " if o.is_power() else "◆ ") + _station_name(o.station_id)])
	out.append(["ships", SYM_SHIP + " Gemiler"])
	return out


## Safak mavi, madenler toprak sarisi, gemiler gri.
func _logi_color() -> Color:
	if _logi_tab == "ships":
		return C_DIM
	return C_SCI if _logi_tab == "s0" else C_CAUTION


func _build_logi_tabs() -> void:
	_clear(_logi_tabs)
	_logi_tab_buttons = {}
	var list := _logi_tab_list()
	if not list.any(func(e: Array) -> bool: return e[0] == _logi_tab):
		_logi_tab = "s0"
	var col := _logi_color()
	for e in list:
		var b := _button(String(e[1]), _show_logi_tab.bind(String(e[0])))
		b.add_theme_font_size_override("font_size", FONT_SMALL)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = false
		b.toggle_mode = true
		b.set_pressed_no_signal(e[0] == _logi_tab)
		if e[0] == _logi_tab:
			_logi_title.text = "Lojistik · " + String(e[1]).substr(2)
			b.add_theme_stylebox_override("pressed", _box(Color(col.darkened(0.72), 1.0), col, 16))
		b.set_meta("ad", e[1])
		_logi_tabs.add_child(b)
		_logi_tab_buttons[e[0]] = b
	_logi_title.add_theme_color_override("font_color", col)
	# Uzun, yazili liste: zemin opak, arkadaki harita yazilari okunmayi bozmasin.
	var frame := _box(Color(C_PANEL, 1.0), col, 24)
	frame.set_border_width_all(4)
	_logi_panel.add_theme_stylebox_override("panel", frame)


func _close_logistics() -> void:
	if _logi != null:
		_logi.visible = false


## Lojistikte uyari var mi (dugmede ●): tasinacak yuk icin gemi yok ya da
## Safak'ta bekleyen kapsul.
func _logistics_warn() -> bool:
	if sim.tick % 60 != 0 and _logi_warn_tick >= 0 and sim.tick - _logi_warn_tick < 60:
		return _logi_warn
	_logi_warn_tick = sim.tick
	_logi_warn = false
	for o in sim.outposts:
		if not (sim.haul_gaps(o.station_id)["no_ship"] as Array).is_empty() or not o.fluid_wait.is_empty() \
				or not o.comp_wait.is_empty():
			_logi_warn = true
	if not sim.mine_store_short().is_empty():
		_logi_warn = true
	return _logi_warn


## Yeni Lojistik ekrani (istasyon sinirlari): bkz. _refresh_logistics.
func _refresh_logistics() -> void:
	var parts: Array[String] = [_logi_tab]
	for stn in [sim] + sim.outposts:
		var o := stn as Sim
		parts.append("%d:%s:%s" % [o.station_id, str(o.limits.keys()), o.limits_own])
		for g in Sim.LIMIT_GROUP_ORDER:
			parts.append(str(_logi_rids(o, g)))
	parts.append(str(sim.outpost_limits.keys()))
	parts.append(str(sim.buyer_state == Sim.BuyerState.NONE))
	for sh in sim.ships:
		if sim.is_hauler(sh) and sh.state >= Sim.ShipState.READY:
			parts.append("%d:%s" % [sh.id, sh.auto])
	var key := "|".join(parts)
	if key != _logi_key:
		_logi_key = key
		_build_logi_list()
	_update_logi_list()


## Istasyonda deposu olan grup kaynaklari.
func _logi_rids(stn: Sim, g: String) -> Array[String]:
	var out: Array[String] = []
	var list: Array = [stn] if stn != null else _logi_shared_outposts()
	for rid in Sim.LIMIT_GROUPS[g]:
		for o in list:
			if (o as Sim).capacity_of(String(rid)) > 0:
				out.append(String(rid))
				break
	return out


const LOGI_GROUP_NAMES := { "water": "Su", "comp": "Bileşenler", "fuel": "Yakıtlar ve gazlar",
	"made": "İşlenmiş malzemeler" }


func _build_logi_list() -> void:
	_clear(_logi_list)
	_logi_rows = []
	_logi_notes = {}
	_logi_ships = []
	_logi_extras = {}
	_build_logi_tabs()
	if _logi_tab == "all":
		_logi_shared()
	elif _logi_tab == "ships":
		_logi_carriers()
	else:
		_logi_station(sim.get_station(int(_logi_tab.substr(1))))


func _logi_carriers() -> void:
	var any := false
	for sh in sim.ships:
		if not sim.is_hauler(sh) or sh.state < Sim.ShipState.READY:
			continue
		any = true
		var card := _card(_logi_list)
		var l := _label(FONT_SMALL)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_child(l)
		var cb := CheckBox.new()
		cb.text = "İstasyon emirlerini otomatik uygula"
		cb.add_theme_font_size_override("font_size", FONT_SMALL)
		cb.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
		cb.set_pressed_no_signal(sh.auto)
		var id: int = sh.id
		cb.toggled.connect(func(on: bool) -> void:
			_do({ "type": "auto_haul", "ship": id, "on": on })
			_logi_dirty())
		card.add_child(cb)
		_logi_ships.append([id, l])
	if not any:
		var l := _label(FONT_SMALL, C_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.text = "Taşıyıcı yok: kızakta tanker inşa et."
		_logi_list.add_child(l)


func _logi_station(stn: Sim) -> void:
	var sid := stn.station_id
	var home := sid == 0
	var head := _label(FONT_BASE)
	head.text = _station_name(sid)
	_logi_list.add_child(_with_help(head, _station_name(sid), LOGI_HOME_HELP if home else LOGI_OUTPOST_HELP))
	if not home:
		var own := CheckBox.new()
		own.text = "Bu istasyona ayrı sınır"
		own.add_theme_font_size_override("font_size", FONT_SMALL)
		own.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
		own.set_pressed_no_signal(stn.limits_own)
		own.toggled.connect(func(on: bool) -> void:
			_do({ "type": "own_limits", "station": sid, "on": on })
			_logi_key = "")
		_logi_list.add_child(own)
	if home or stn.limits_own:
		_logi_groups(stn, sid)
	else:
		_logi_list.add_child(_wrap_label("Bu güç üssü maden istasyonlarının ortak sınırlarını kullanıyor." if stn.is_power()
			else "Bu maden tüm madenlerin ortak sınırlarını kullanıyor.", FONT_SMALL, C_DIM))
		_logi_list.add_child(_logi_flow([{ "text": "Ortak sınırları ayarla ›", "call": _show_logi_tab.bind("all") }]))
	var note := _label(FONT_SMALL)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_logi_list.add_child(note)
	_logi_notes[sid] = note
	if home and sim.buyer_state == Sim.BuyerState.NONE:
		_logi_list.add_child(_logi_flow([{ "text": "Alıcı çağır", "call": _call_buyer }]))


const LOGI_HOME_HELP := "“Kurallar ▾” kural düğmelerini açar; açık kuralın çizgisi çubukta görünür ve sürüklenir.\n" \
	+ "Turuncu, Dünya'dan satın al: stok çizginin altına inince satın alınır (tam kapsül; liman varsa depo yarıya inince yük gemisi; %20'nin altında sığan kadar). " \
	+ "Yolda tüketilecek olan hesaba katılır: tüketim hızlıysa aynı anda birkaç kapsül yolda olur.\n" \
	+ "Mavi, Madenlerden iste: altına inince taşıyıcılar madenlerden getirir.\n" \
	+ "Yeşil, Dünya'ya sat: üstü alıcı gemiye satılır.\n" \
	+ "Mavi çizgi yeşilin üstüne konursa madenden gelenin fazlası Dünya'ya satılır. Satın almayı düşük tutarsan madenden gelene yer kalır."
const LOGI_OUTPOST_HELP := "“Kurallar ▾” kural düğmelerini açar; açık kuralın çizgisi çubukta görünür ve sürüklenir.\n" \
	+ "Mavi, Şafak'tan iste: stok çizginin altına inince Şafak'tan istenir (yakıt ve bileşen kapsülle gelir).\n" \
	+ "Mor, Şafak'a gönder: üstü Şafak'a gönderilir."
## Kural dugmeleri ve ozet yazilari: cizgi -> [Safak'ta, maden ve guc ussunde].
const LOGI_LINE_NAMES := { "buy": ["Dünya'dan satın al", "Şafak'tan iste"], "req": ["Madenlerden iste", ""],
	"sell": ["Dünya'ya sat", "Şafak'a gönder"] }
const LOGI_LINE_SHORT := { "buy": ["▼ satın al <", "▼ Şafak'tan iste <"], "req": ["● madenden iste <", ""],
	"sell": ["▲ sat >", "▲ Şafak'a gönder >"] }
const LOGI_LINE_ON := { "buy": 20, "req": 60, "sell": 80 }     ## acilan kuralin cizgisi (yuzde)
const LOGI_LINE_OFF := { "buy": 0, "req": 0, "sell": 100 }    ## kapali kuralin degeri


## Ortak sinirli maden istasyonlari (ayri ayari olmayanlar).
func _logi_shared_outposts() -> Array:
	var out: Array = []
	for o in sim.outposts:
		if not o.limits_own:
			out.append(o)
	return out


## "Maden istasyonlari (hepsi)": ortak sinirlar; seritler ortak ayarli
## istasyonlarin toplami.
func _logi_shared() -> void:
	var head := _label(FONT_BASE)
	head.text = "Maden istasyonları (hepsi)"
	_logi_list.add_child(_with_help(head, head.text,
		LOGI_OUTPOST_HELP + "\nAyrı sınırı olmayan tüm maden istasyonları bu ayarı kullanır; şeritler onların toplamıdır."))
	if _logi_shared_outposts().is_empty():
		var none := _label(FONT_SMALL, C_DIM)
		none.text = "Tüm maden istasyonlarının ayrı sınırı var."
		_logi_list.add_child(none)
		return
	_logi_groups(null, -1)


## Istasyonun (ya da stn null ise ortak ayarin) gruplari.
func _logi_groups(stn: Sim, sid: int) -> void:
	var L: Dictionary = sim.outpost_limits if stn == null else stn.limits
	var shown := false
	for g in Sim.LIMIT_GROUP_ORDER:
		var rids := _logi_rids(stn, g)
		if rids.is_empty():
			continue
		shown = true
		var card := _card(_logi_list)
		# Baslik; sagda kural dugmelerini acan dugme (kapaliyken kart yalniz
		# cubuk ve ozetten olusur).
		var id := _logi_tab + "|" + g
		var head := _hbox(10)
		var title := _label(FONT_SMALL, C_ACCENT)
		title.text = LOGI_GROUP_NAMES[g]
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		var open := _button("Kurallar ▾", _logi_toggle_open.bind(id), Vector2(0, TOUCH_HEIGHT - 28))
		open.size_flags_horizontal = Control.SIZE_SHRINK_END
		open.clip_text = false
		open.add_theme_font_size_override("font_size", FONT_SMALL)
		head.add_child(open)
		card.add_child(head)
		var extras: Array = [open]
		var common: Array[String] = []
		for rid in rids:
			if not L.has("r:" + rid):
				common.append(rid)
		if not common.is_empty():
			extras.append(_logi_bar(card, sid, g, common))
		for rid in rids:
			if L.has("r:" + rid):
				extras.append(_logi_bar(card, sid, "r:" + rid, [rid]))
		# Grupta birden cok kaynak varsa: tek kaynaga ayri sinir.
		if rids.size() > 1:
			var acts: Array = []
			for rid in rids:
				var own := L.has("r:" + rid)
				acts.append({ "text": ("%s: ortak sınıra dön" if own else "%s: ayrı sınır") % _res_abbr(rid),
					"call": _logi_own.bind(sid, rid, not own, g) })
			var split := _logi_flow(acts)
			card.add_child(split)
			extras.append(split)
		_logi_extras[id] = extras
	_logi_apply_open()
	if not shown:
		var none := _label(FONT_SMALL, C_DIM)
		none.text = "Deposu yok."
		_logi_list.add_child(none)


func _logi_flow(acts: Array) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	for a in acts:
		var b := _flow_button(String(a["text"]), a["call"])
		b.add_theme_font_size_override("font_size", FONT_SMALL)
		# Tek dugmelik satir tum genislige yayilmasin.
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.custom_minimum_size.x = 160
		b.disabled = bool(a.get("disabled", false))
		if a.has("toggled"):
			b.toggle_mode = true
			b.set_pressed_no_signal(bool(a["toggled"]))
		if bool(a.get("primary", false)):
			b.theme_type_variation = "PrimaryButton"
		flow.add_child(b)
	return flow


## Bir grubun (ya da tek kaynagin) cubugu, adlari, acik kurallarin ozeti ve
## kural dugmeleri. Dugme satirini dondurur: kart acilinca gorunur.
func _logi_bar(box: VBoxContainer, sid: int, key: String, rids: Array[String]) -> Control:
	var home := sid == 0
	var names := _label(FONT_SMALL)
	names.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(names)
	var bar = LimitBar.new()
	bar.show_req = home and not Sim.COMPONENTS.has(rids[0]) and not sim.outposts.is_empty()
	bar.show_buy = not home or rids.any(func(rid: String) -> bool: return _earth_sells(rid))
	if not home:
		# Dunya ile alisveris turuncu ve yesil; usler arasi mavi (gelen), mor (giden).
		bar.c_lo = LimitBar.C_REQ
		bar.c_hi = LimitBar.C_SEND
	var say: Dictionary = {}
	var tog: Dictionary = {}
	var lim := _label(FONT_SMALL - 2, C_DIM)
	var row: Array = [sid, key, rids, names, bar, lim, say, tog]
	bar.limits_changed.connect(func(lo: int, hi: int, req: int) -> void: _logi_set(row, lo, hi, req))
	box.add_child(bar)
	var says := HFlowContainer.new()
	says.add_theme_constant_override("h_separation", 22)
	says.add_theme_constant_override("v_separation", 2)
	box.add_child(says)
	var toggles := HFlowContainer.new()
	toggles.add_theme_constant_override("h_separation", 8)
	toggles.add_theme_constant_override("v_separation", 8)
	box.add_child(toggles)
	for line in LimitBar.LINES:
		if not bar.has_line(line):
			continue
		var col: Color = bar.color_of(line)
		var l := _label(FONT_SMALL - 2, col)
		says.add_child(l)
		say[line] = l
		var b := _flow_button("☐ " + String(LOGI_LINE_NAMES[line][0 if home else 1]), _logi_toggle.bind(row, line))
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.custom_minimum_size.y = TOUCH_HEIGHT - 16
		b.add_theme_font_size_override("font_size", FONT_SMALL)
		b.add_theme_color_override("font_color", C_DIM)
		b.add_theme_color_override("font_hover_color", C_DIM)
		# Kapaliyken de cerceve cizginin renginde (soluk): hangi kural hangi renk belli olsun.
		for st in ["normal", "hover"]:
			b.add_theme_stylebox_override(st, _box(Color(0.06, 0.09, 0.15, 0.86), Color(col, 0.5), 16))
		for st in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, _box(Color(col.darkened(0.72), 1.0), col, 16))
		for fc in ["font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(fc, col)
		toggles.add_child(b)
		tog[line] = b
	var none := _label(FONT_SMALL - 2, C_DIM)
	none.text = "kural yok"
	says.add_child(none)
	say["none"] = none
	lim.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(lim)
	_logi_rows.append(row)
	return toggles


## Kartin kural dugmelerini acar; aciksa kapatir. Ayni anda tek kart acik.
func _logi_toggle_open(id: String) -> void:
	_logi_open = "" if _logi_open == id else id
	_logi_apply_open()
	# Acilan dugmeler listenin gorunen kismina girsin. Yerlesim ancak bir tam
	# kare sonra belli: ilk process_frame basisla ayni karede gelebilir.
	if _logi_open == "" or not _logi_extras.has(id):
		return
	var last: Control = (_logi_extras[id] as Array).back()
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(last) and last.is_visible_in_tree():
		_logi_scroll.ensure_control_visible(last)


func _logi_apply_open() -> void:
	for id in _logi_extras.keys():
		var list: Array = _logi_extras[id]
		var on: bool = String(id) == _logi_open
		(list[0] as Button).text = "Kurallar ▴" if on else "Kurallar ▾"
		for i in range(1, list.size()):
			(list[i] as Control).visible = on


## Kural dugmesi: acilan kuralin cizgisi son yerinde (yoksa varsayilan yerde)
## belirir, acik bir alis/satis cizgisinin ustune binmez (10 puan ara);
## kapanan kuralin yeri bu oturumda hatirlanir.
func _logi_toggle(row: Array, line: String) -> void:
	var bar = row[4]
	var v := { "buy": bar.buy if bar.show_buy else 0, "req": bar.req, "sell": bar.sell }
	var mem := "%d|%s|%s" % [int(row[0]), String(row[1]), line]
	if bar.is_on(line):
		_logi_last[mem] = int(v[line])
		v[line] = LOGI_LINE_OFF[line]
	else:
		var d := int(_logi_last.get(mem, LOGI_LINE_ON[line]))
		match line:
			"buy":
				if bar.is_on("sell"):
					d = mini(d, int(v["sell"]) - 10)
				if bar.is_on("req"):
					d = mini(d, int(v["req"]))
				d = maxi(d, 1)
			"req":
				d = maxi(d, maxi(int(v["buy"]), 1))
			_:
				if int(v["buy"]) > 0:
					d = maxi(d, int(v["buy"]) + 10)
				d = mini(d, 99)
		v[line] = d
		v["sell"] = maxi(int(v["sell"]), int(v["buy"]))
	_logi_set(row, int(v["buy"]), int(v["sell"]), int(v["req"]))


## Cubugun ya da dugmenin verdigi sinirlari uygular.
func _logi_set(row: Array, lo: int, hi: int, req: int) -> void:
	var sid := int(row[0])
	var rids: Array[String] = row[2]
	var a := { "key": String(row[1]), "min": lo, "max": hi }
	if sid == 0 and not Sim.COMPONENTS.has(rids[0]):
		a["req"] = req
		if not row[4].show_buy:
			a["min"] = 0
	_do(_logi_limit_action(sid, a))
	_update_logi_list()


## Kaynagi satan bir hat var mi (kapali Ay hatti dahil)?
func _earth_sells(rid: String) -> bool:
	for sid in content.supplier_order:
		if content.get_supplier(sid).sells(rid):
			return true
	return false


## sid -1: ortak maden sinirlari (Safak'ta "shared" ile).
func _logi_limit_action(sid: int, a: Dictionary) -> Dictionary:
	a["type"] = "set_limit"
	if sid < 0:
		a["shared"] = true
	else:
		a["station"] = sid
	return a


## Sinirin gosterilen degeri; sid -1: ortak ayarli ilk istasyonunki.
func _logi_shown(sid: int, key: String, rid: String) -> Array:
	var stn: Sim = null
	if sid >= 0:
		stn = sim.get_station(sid)
	else:
		var list := _logi_shared_outposts()
		if not list.is_empty():
			stn = list[0]
	if stn == null:
		return [0, 100]
	return stn.limit_shown(rid) if key.begins_with("r:") else stn.group_shown(key)


func _logi_own(sid: int, rid: String, on: bool, g: String) -> void:
	if on:
		var v := _logi_shown(sid, g, rid)
		var a := { "key": "r:" + rid, "min": int(v[0]), "max": int(v[1]) }
		if sid == 0 and not Sim.COMPONENTS.has(rid):
			a["req"] = sim.req_pct(rid)
		_do(_logi_limit_action(sid, a))
	else:
		_do(_logi_limit_action(sid, { "key": "r:" + rid, "clear": true }))
	_logi_key = ""


func _update_logi_list() -> void:
	for r in _logi_rows:
		var sid := int(r[0])
		var list: Array = _logi_shared_outposts() if sid < 0 else [sim.get_station(sid)]
		if list.is_empty() or list[0] == null:
			continue
		var key: String = r[1]
		var rids: Array[String] = r[2]
		var bar = r[4]
		var rows: Array = []
		var parts: Array[String] = []
		for rid in rids:
			var cap := 0
			var amt := 0
			var inc := 0
			for o in list:
				var stn := o as Sim
				cap += stn.capacity_of(rid)
				amt += stn.amount_of(rid)
				inc += stn.incoming_of(rid) + sim.incoming(stn.station_id, rid)
			rows.append([cap, amt, inc])
			parts.append("%s %s / %s%s" % [_res_abbr(rid), _fmt_short(amt, rid), _fmt_short(cap, rid),
				"" if inc <= 0 else " +%s" % _fmt_short(inc, rid)])
		(r[3] as Label).text = "  ·  ".join(parts)
		var v := _logi_shown(sid, key, rids[0])
		var home := sid == 0
		bar.set_values(rows, int(v[0]), int(v[1]), sim.req_pct(rids[0]) if bar.show_req else 0)
		# Ozet: yalniz acik kurallar, cizgisinin renginde (isaret tutamagin bicimi).
		var say: Dictionary = r[6]
		var tog: Dictionary = r[7]
		var any := false
		for line in tog.keys():
			var on: bool = bar.is_on(line)
			any = any or on
			var l: Label = say[line]
			l.visible = on
			l.text = "%s %%%d" % [LOGI_LINE_SHORT[line][0 if home else 1], bar.value_of(line)]
			var b: Button = tog[line]
			b.set_pressed_no_signal(on)
			b.text = ("☑ " if on else "☐ ") + String(LOGI_LINE_NAMES[line][0 if home else 1])
		(say["none"] as Label).visible = not any
		var notes: Array[String] = []
		if home and bar.is_on("sell") and rids.has(ContentDb.THRUST_RESOURCE) and not sim.has_fuel_depot():
			notes.append("yakıt tankı yok: yakıt satılmaz")
		var wait := "" if list.size() != 1 else _dock_wait_text(list[0], rids)
		if wait != "":
			notes.append("● " + wait)
		(r[5] as Label).text = "\n".join(notes)
		(r[5] as Label).visible = not notes.is_empty()
		(r[5] as Label).add_theme_color_override("font_color", C_DIM if wait == "" else C_CAUTION)
	# Uyarisi olan istasyonun sekmesinde ●.
	for stn in [sim] + sim.outposts:
		var b: Button = _logi_tab_buttons.get("s%d" % (stn as Sim).station_id)
		if b != null:
			var bad := _dock_wait_text(stn) != "" \
				or _logi_note_lines(stn).any(func(l: String) -> bool: return l.begins_with("●"))
			b.text = String(b.get_meta("ad")) + (" ●" if bad else "")
	for sid in _logi_notes.keys():
		var note: Label = _logi_notes[sid]
		var stn := sim.get_station(int(sid))
		if stn == null:
			continue
		var lines := _logi_note_lines(stn)
		note.text = "\n".join(lines)
		note.visible = not lines.is_empty()
		note.mouse_filter = Control.MOUSE_FILTER_PASS
		note.tooltip_text = "Taşınacak yük var ama uygun otomatik gemi yok: bir tankerde “otomatik uygula”yı aç ya da kızakta uygun ambarlı tanker yap." \
			if lines.any(func(l: String) -> bool: return l.begins_with("● Otomatik")) else ""
		note.set_meta("uzun_bas", true)
		var warn := false
		for l in lines:
			if l.begins_with("●"):
				warn = true
		note.add_theme_color_override("font_color", C_WARN if warn else C_DIM)
	for e in _logi_ships:
		var sh := sim.get_ship(int(e[0]))
		if sh == null:
			continue
		(e[1] as Label).text = "%s #%d — %s\n%s" % [sim.ship_def(sh).display_name, sh.id, _ship_status(sh),
			"otomatik: en acil istasyona gider" if sh.auto else _route_text(sh)]


## Kenetlenme sirasi: siparis yolda degil, yanasacak yer bekliyor (yeni siparis
## de verilmez, cunku siradaki yuk stok sayilir). Tek bekleyen olagandir. rids
## bossa butun kaynaklar. Sira yoksa "".
func _dock_wait_text(stn: Sim, rids: Array[String] = []) -> String:
	var ships := 0
	var pods := 0
	for o in stn.orders:
		if o.state != Sim.OrderState.WAITING_BERTH \
				or not (rids.is_empty() or rids.any(func(rid: String) -> bool: return int(o.items.get(rid, 0)) > 0)):
			continue
		if content.is_freighter(o.supplier_id):
			ships += 1
		else:
			pods += 1
	if maxi(ships, pods) < 2:
		return ""
	var what := "%d gemi liman" % ships if ships >= 2 else "%d kapsül dok" % pods
	if stn.port_locked:
		return what + " sırası bekliyor: yanaşan yükünü indiremiyor, depo dolu"
	return what + " sırası bekliyor: %s ekle" % content.get_module("ship_port" if ships >= 2 else "docking").display_name


## Istasyonun alt satirlari: tasiyici eksigi, bekleyen kapsuller; Safak'ta
## otomatik alimlar ve alici gemi.
func _logi_note_lines(stn: Sim) -> Array[String]:
	var lines: Array[String] = []
	if stn.station_id == 0:
		var spent := sim.auto_spent()
		if spent > 0:
			lines.append("Son 30 günde otomatik alımlar: %s ₢" % _short(spent))
		lines.append(_buyer_text())
		var short := _mine_short_text()
		if short != "":
			lines.append("● " + short)
		return lines
	var gaps := sim.haul_gaps(stn.station_id)
	var no_ship: Array = gaps["no_ship"]
	if not no_ship.is_empty():
		var names: Array[String] = []
		for rid in no_ship:
			names.append(_res_abbr(String(rid)))
		lines.append("● Otomatik taşıyıcı yok: %s" % ", ".join(names))
	var wait := _fluid_wait_text(stn)
	if wait != "":
		lines.append("● " + wait)
	var cw := _comp_wait_text(stn)
	if cw != "":
		lines.append("● " + cw)
	return lines


## "Madenlerden gelen su icin depolar yetmiyor"; yoksa "".
func _mine_short_text() -> String:
	var names: Array[String] = []
	for rid in sim.mine_store_short():
		names.append(_res_name(rid).to_lower())
	return "" if names.is_empty() else "Madenlerden gelen %s için depolar yetmiyor." % ", ".join(names)


func _buyer_text() -> String:
	var b := content.scenario.buyer
	match sim.buyer_state:
		Sim.BuyerState.TRANSIT:
			return "Alıcı gemi Dünya'dan yolda: %s sonra varır." % _span_text(sim.buyer_tick - sim.tick)
		Sim.BuyerState.WAITING:
			return "● Alıcı gemi bekliyor: boş Gemi Limanı yok."
		Sim.BuyerState.DOCKING:
			return "Alıcı gemi limana yanaşıyor."
		Sim.BuyerState.LOADING:
			return "Alıcı gemi yükleniyor: %s sonra öder ve ayrılır (şimdiki değer %s ₢)." % [
				_span_text(sim.buyer_tick - sim.tick), _short(sim.plan_value(sim.buyer_plan()))]
	if not sim.has_port():
		return "● Gemi Limanı yok: alıcı gemi yanaşamaz, katı ürün satılamaz."
	var plan := sim.buyer_plan()
	if plan.is_empty():
		return "Alıcı gemi: satılacak mal yok. Bir üründe “Dünya'ya sat” kuralını aç (Kurallar ▾)."
	return "Alıcı gemi: satılacak mal %s ₢ değerinde; %s ₢ olunca kendiliğinden gelir." % [
		_short(sim.plan_value(plan)), _short(b.min_value)]


func _call_buyer() -> void:
	if _do({ "type": "call_buyer" }):
		_toast_msg("Alıcı gemi Dünya'dan yola çıktı")
	_logi_key = ""


## Duran moduller penceresi: bilgi kutusunun alt satirina dokununca acilir.
func _build_stalled() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.visible = false
	shade.gui_input.connect(func(e: InputEvent) -> void:
		_shade_tap(shade, e, _close_stalled))
	_ui.add_child(shade)
	_stalled_popup = shade
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	var panel := _panel()
	panel.custom_minimum_size = Vector2(760, 0)
	_fit_panels.append([panel, 760, 32])
	center.add_child(panel)
	var box := _vbox(12)
	panel.add_child(_margin(box, 28, 24))
	var title := _label(FONT_TITLE)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.text = "Duran modüller"
	box.add_child(title)
	var hint := _label(FONT_SMALL, C_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "Dokun: modülün incelemesi açılır."
	box.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 640)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_fit_scrolls.append([scroll, 640, 520])
	box.add_child(scroll)
	_stalled_list = _vbox(10)
	_stalled_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_stalled_list)
	box.add_child(_button("Kapat ×", _close_stalled))


func _open_stalled() -> void:
	_stalled_key = ""
	_stalled_popup.visible = true
	_refresh_stalled()


func _close_stalled() -> void:
	if _stalled_popup != null:
		_stalled_popup.visible = false


## Rezervde bekleyen (satis kolu, O2 tahliyesi) bilerek bekler: "durdu" sayilmaz.
func _really_stalled(m: Sim.StationModule) -> bool:
	return m.state == Sim.ModuleState.STALLED and m.stall_reason != Sim.StallReason.RESERVE


## Liste yalnizca duran moduller ya da sebepleri degisince kurulur.
func _refresh_stalled() -> void:
	var here := st()
	var rows := _stalled_groups(here, false)
	var key := str(rows)
	if key == _stalled_key:
		return
	_stalled_key = key
	for c in _stalled_list.get_children():
		_stalled_list.remove_child(c)
		c.queue_free()
	if rows.is_empty():
		var none := _label(FONT_SMALL, C_DIM)
		none.text = "Duran modül yok."
		_stalled_list.add_child(none)
		return
	for r in rows:
		var b := _button(String(r[2]), _on_stalled_row.bind(int(r[0])))
		b.clip_text = false
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_color_override("font_color", Color(0.91, 0.93, 0.96))
		_stalled_list.add_child(b)


func _on_stalled_row(module_id: int) -> void:
	_close_stalled()
	_open_inspector(module_id)


## Bilgi penceresi: sekmeli (Kasa, Guc ve Isi, Yorunge, Depo). Kredi, Guc,
## Isi satirlarina, saat satirina ya da depo cubuklarina dokununca o sekmede
## acilir.
func _build_info() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.visible = false
	shade.gui_input.connect(func(e: InputEvent) -> void:
		_shade_tap(shade, e, _close_info))
	_ui.add_child(shade)
	_info = shade
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	var panel := _panel()
	panel.custom_minimum_size = Vector2(900, 0)
	panel.add_theme_stylebox_override("panel", _box(Color(C_PANEL, 0.94), Color(1, 1, 1, 0.1), 24))
	_fit_panels.append([panel, 900, 32])
	center.add_child(panel)
	var box := _vbox(12)
	panel.add_child(_margin(box, 16, 20))
	# Sekmeler yazi genisliginde, satira sigdikca akar (telefonda iki satir).
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 8)
	tabs.add_theme_constant_override("v_separation", 8)
	box.add_child(tabs)
	for t in INFO_TABS:
		var b := _button(String(INFO_TAB_NAMES[t]), _show_info_tab.bind(t))
		b.add_theme_font_size_override("font_size", FONT_SMALL)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = false
		b.toggle_mode = true
		tabs.add_child(b)
		_info_tab_buttons[t] = b
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 1100)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_fit_scrolls.append([scroll, 1100, 420])
	box.add_child(scroll)
	_info_scroll = scroll
	var pages := _vbox(0)
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pages)
	for t in INFO_TABS:
		var page := _vbox(CARD_GAP)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.visible = false
		pages.add_child(page)
		_info_pages[t] = page
	_build_goal_page(_info_pages["hedef"])
	_build_cash_page(_info_pages["kasa"])
	_build_energy_page(_info_pages["enerji"])
	_build_orbit_page(_info_pages["yorunge"])
	_build_store_page(_info_pages["depo"])
	_add_quick(_info_pages["kasa"], "Ticaret ve lojistik modülleri", QUICK_KASA)
	_add_quick(_info_pages["yorunge"], "İrtifa modülleri", QUICK_ORBIT)
	# Depo kurma dugmeleri doluluk cubuklarinin saginda (_refresh_store_page).
	var supply := _card(_info_pages["depo"])
	supply.add_child(_supply_box)
	_info_pages["depo"].move_child(_card_of(supply), 0)
	_build_fuel_page(_info_pages["yakit"])
	_build_production_page()
	box.add_child(_button("Kapat ×", _close_info))


func _open_info(tab: String) -> void:
	if design:
		return
	_info.visible = true
	_show_info_tab(tab)


## Guc ussunde bos kalan sekmeler: orada yakit, maden ve imalat yok.
const POWER_HIDDEN_TABS := ["yakit", "maden", "uretim"]


func _show_info_tab(tab: String) -> void:
	var belt := st().is_power()
	if belt and POWER_HIDDEN_TABS.has(tab):
		tab = "yorunge"
	_info_tab = tab
	for t in INFO_TABS:
		(_info_pages[t] as Control).visible = t == tab
		(_info_tab_buttons[t] as Button).set_pressed_no_signal(t == tab)
		(_info_tab_buttons[t] as Button).visible = not (belt and POWER_HIDDEN_TABS.has(t))
	(_info_tab_buttons["yorunge"] as Button).text = String(INFO_TAB_NAMES["yorunge"]) if _focus == 0 \
		else ("Kuşak" if belt else "Asteroit")
	_info_scroll.scroll_vertical = 0
	_cash_key = ""
	for v in _store_views:
		v["key"] = ""
	_refresh_info()


func _close_info() -> void:
	if _info != null:
		_info.visible = false


func _refresh_info() -> void:
	if _info == null or not _info.visible:
		return
	var t0 := Time.get_ticks_usec()
	_refresh_info_body()
	telemetry.part("info:" + _info_tab, (Time.get_ticks_usec() - t0) / 1000.0)


func _refresh_info_body() -> void:
	match _info_tab:
		"hedef": _refresh_goal_page()
		"kasa": _refresh_cash()
		"enerji": _refresh_energy_page()
		"yorunge": _refresh_orbit_page()
		"depo": _refresh_store_page()
		"yakit":
			_refresh_production_page()
			_refresh_store_views()
		"maden", "uretim":
			_refresh_production_page()
			_refresh_store_views()
	_refresh_quick()


# --- "+" dugmeleri: tasarim ekraninda modulun menusunu acar, donuste ayni yere gelinir

var _quick_buttons: Array = []        ## [Button, taban modul id]
var _quick_counts := {}               ## taban id -> adet etiketi (Kasa/Guc/Yorunge satirlari)
var _return_to: Dictionary = {}       ## "+"dan girilen tasarimdan donulecek ekran; bos = us
var _scroll_back: Array = []          ## [[ScrollContainer, konum, kalan kare], ...]
var _accept_button: Button            ## tasarim cubugundaki ✓ (rehber isaretler)
var _menu_settle := 0                 ## menu bu kadar kare yeniden yerlestirilir (cubuk yeni acildi)
var _mark_base := ""                  ## menude isaretli modul ailesi ("+"dan gelen)
var _mark_frame: Panel
var _prod_rows: Array = []            ## [RichTextLabel, taban modul id, satir, cizgi] (Uretim sekmesi)
var _prod_heads: Array = []           ## [Label, [modul id...]]


## Sayfanin basina baslik ve her modul icin bir satir (ad, adet, "+") ekler.
func _add_quick(box: VBoxContainer, title: String, ids: Array) -> void:
	# Ozetin ve katli ayrintinin altinda: once en onemli bilgi, sonra eylem.
	box = _card(box)
	var head := _label(FONT_SMALL, C_ACCENT)
	head.text = title
	box.add_child(head)
	_prod_heads.append([head, ids, _card_of(box)])
	for base in ids:
		_add_quick_row(box, String(base), "%s %s" % [_module_symbol(String(base)), content.get_module(String(base)).display_name], C_TEXT)


## Satir: aciklama, altinda adet, sagda "+".
func _add_quick_row(box: Control, base: String, note: String, col := C_DIM, prefix := "") -> void:
	var row := _hbox(14)
	box.add_child(row)
	var text := _vbox(2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	var l := _wrap_label(note, FONT_SMALL, col)
	text.add_child(l)
	text.add_child(_count_line(base, _quick_counts, prefix))
	row.add_child(_plus_button(base))
	_prod_heads.append([l, [base], row])


## Kare "+" dugmesi: modulun butun boylari icin tektir.
func _plus_button(base: String) -> Button:
	var b := _button("+", _build_open.bind(base), Vector2(TOUCH_HEIGHT, TOUCH_HEIGHT - 8))
	b.add_theme_font_size_override("font_size", FONT_TITLE)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.tooltip_text = "%s kur: tasarım ekranını açar" % content.get_module(base).display_name
	_quick_buttons.append([b, base])
	return b


## Modulun butun boylari (docs/15), kucukten buyuge.
func _family(base: String) -> Array:
	return content.size_variants.get(base, [base])


## Ailenin adedi: { "text": "×3 · Büyük ×1", "built", "pending" }.
func _family_count(base: String, here: Sim) -> Dictionary:
	var by_tier := {}
	var built := 0
	var pending := 0
	for m in here.modules:
		if m.state == Sim.ModuleState.PLANNED or content.base_of(m.def_id) != base:
			continue
		if not m.is_built():
			pending += 1
			continue
		built += 1
		var t := content.get_module(m.def_id).tier
		by_tier[t] = int(by_tier.get(t, 0)) + 1
	var parts: Array[String] = []
	for t in range(1, TIER_TABS.size() + 1):
		if by_tier.has(t):
			parts.append("×%d" % by_tier[t] if t == 1 else "%s ×%d" % [TIER_TABS[t - 1], by_tier[t]])
	return { "text": "×0" if parts.is_empty() else " · ".join(parts), "built": built, "pending": pending }


## "+": tasarim ekranini acar, modulun menusunu acip satirini isaretler. Hicbir
## sey kendiliginden konmaz. Cikinca (✓ ya da ✗) bu ekrana donulur.
func _build_open(base: String) -> void:
	if design:
		return
	var back := _where_now()
	var here := st()
	if not content.get_module(base).allowed_at(here.site_kind()):
		here = sim
	var why := Sim.PlaceError.OK
	for mid in _family(base):
		why = here.quick_block(String(mid))
		if why == Sim.PlaceError.OK or why == Sim.PlaceError.LOCKED:
			break
	if why == Sim.PlaceError.MAX_INSTANCES or why == Sim.PlaceError.REQUIRES:
		_toast_msg("%s kurulamaz: %s" % [content.get_module(base).display_name, _quick_why(base, why)])
		return
	_close_info()
	_close_science()
	_close_builds()
	if here != st():
		_set_focus(0)
	_enter_design()
	_return_to = back
	_mark_base = base
	var gid := _group_of(base)
	_group_tier[gid] = _last_tier(base)
	_apply_group_tier(gid)
	_open_group_menu(gid)
	_menu_settle = 4


## Bu modulun en son kurulan boyu; hic yoksa kucuk.
func _last_tier(base: String) -> int:
	var newest := 0
	var tier := 1
	for m in st().modules:
		if m.id > newest and content.base_of(m.def_id) == base:
			newest = m.id
			tier = content.get_module(m.def_id).tier
	return tier


## Acik pencereler, sekmeleri ve kaydirma yerleri.
func _where_now() -> Dictionary:
	var out := { "focus": _focus }
	if _sci_open:
		out["sci"] = [_sci_tab, _sci_scroll.scroll_vertical]
	if _info.visible:
		out["info"] = [_info_tab, _info_scroll.scroll_vertical]
	if _builds.visible:
		out["builds"] = [_builds_tab, _builds_scroll.scroll_vertical]
	return out


## Tasarimdan cikinca "+"nin basildigi ekrana doner. Pencerenin boyu birkac
## karede oturur; kaydirma o yuzden _process'te birkac kez uygulanir.
func _go_back() -> void:
	var back := _return_to
	_return_to = {}
	if back.is_empty():
		return
	if int(back["focus"]) != _focus:
		_set_focus(int(back["focus"]))
	if back.has("sci"):
		_open_science_tab(back["sci"][0])
		_scroll_back.append([_sci_scroll, back["sci"][1], 4])
	if back.has("info"):
		_open_info(back["info"][0])
		_scroll_back.append([_info_scroll, back["info"][1], 4])
	if back.has("builds"):
		_open_builds()
		_set_builds_tab(back["builds"][0])
		_scroll_back.append([_builds_scroll, back["builds"][1], 4])


func _restore_scrolls() -> void:
	for e in _scroll_back:
		(e[0] as ScrollContainer).scroll_vertical = e[1]
		e[2] -= 1
	_scroll_back = _scroll_back.filter(func(e: Array) -> bool: return e[2] > 0)


## Menude "+"dan gelen modulun satirini kalin cerceveyle isaretler; boy sekmesi
## degisince o boydaki satira gecer.
func _place_mark() -> void:
	if _mark_frame == null:
		_mark_frame = Panel.new()
		_mark_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box := _box(Color(C_ACCENT, 0.14), C_ACCENT, 16)
		box.set_border_width_all(5)
		_mark_frame.add_theme_stylebox_override("panel", box)
	if _mark_frame.get_parent() != null:
		_mark_frame.get_parent().remove_child(_mark_frame)
	_menu_shade.add_child(_mark_frame)
	_mark_frame.visible = false
	if _mark_base == "" or _open_group == "":
		return
	for mid in _family(_mark_base):
		var b: Button = _palette_buttons.get(String(mid))
		if b != null and b.visible:
			_menu_shade.remove_child(_mark_frame)
			b.add_child(_mark_frame)
			_mark_frame.visible = true
			_mark_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			return


## Ailenin en az bir boyu bu istasyonun tasarim menusunde mi ("+" buna bakar)?
## Her yenilemede bastan sorulur, sonuc SAKLANMAZ: kilit sorgulari yalniz
## lisans, arastirma ve kilometre tasi listesine bakar (modul listesi taranmaz,
## Sim.has_built_anywhere), kilidi acilan modul ayni karede gorunur.
func _family_in_menu(base: String) -> bool:
	var here := st()
	return _family(base).any(func(mid: Variant) -> bool: return _menu_ok(String(mid), here))


## Bilgi penceresinin acik sayfasindaki dugmenin sayfasi mi?
func _on_info_page(c: Control) -> bool:
	var page: Control = _info_pages.get(_info_tab)
	return page != null and page.is_ancestor_of(c)


## Sayfadaki satir gorunur mu: modul tasarim menusunde var ya da (menude
## olmasa da) bu istasyonda duruyor; duran modulun adedi ve tarifi gorunsun.
func _family_shown(base: String) -> bool:
	if _family_in_menu(base):
		return true
	var here := st()
	return _family(base).any(func(mid: Variant) -> bool: return here.instance_count(String(mid)) > 0)


## Sayfadaki "+" gorunur mu: yalniz tasarim menusunde olan modul icin.
func _plus_shown(base: String, page: String) -> bool:
	return _family_in_menu(base) and _page_shown(base, page)


## Dugmenin bulundugu bilgi sayfasi ("" = sayfa disinda); bir kez bulunur.
func _quick_page(b: Button) -> String:
	if b.has_meta("page"):
		return String(b.get_meta("page"))
	var page := ""
	for t in INFO_TABS:
		if (_info_pages[t] as Control).is_ancestor_of(b):
			page = t
	b.set_meta("page", page)
	return page


## Tasarim menusunde olmayan modulun "+"si, bu istasyonda ne kurulabilen ne
## de duran modulun satiri gizlenir; adetler yazilir. Telefonda pahali oldugu
## icin yalniz acik sayfaninkiler.
func _refresh_quick() -> void:
	_refresh_counts(_quick_counts, st())
	for e in _quick_buttons:
		var b: Button = e[0]
		var page := _quick_page(b)
		if page != "" and (page != _info_tab or not _info.visible):
			continue
		var vis := _plus_shown(String(e[1]), page)
		if b.visible != vis:
			b.visible = vis
	for h in _prod_heads:
		if _on_info_page(h[2]):
			(h[2] as Control).visible = (h[1] as Array).any(func(mid: Variant) -> bool: return _page_shown(String(mid), _info_tab))


func _quick_why(mid: String, why: int) -> String:
	var d := content.get_module(mid)
	match why:
		Sim.PlaceError.MAX_INSTANCES:
			return "en fazla %d adet olabilir" % d.max_instances
		Sim.PlaceError.REQUIRES:
			var req := d.requires_module if d.requires_module != "" else String(d.site_requires.get(st().site_kind(), ""))
			return "önce %s gerekli" % content.get_module(req).display_name
		Sim.PlaceError.LOCKED:
			return _lock_reason(d)
	return ""


## Maden ve Imalat sekmeleri: modullerin tipleri, sayilari ve "+"; Maden altinda depolar.
func _build_production_page() -> void:
	for g in PRODUCTION_GROUPS:
		var ids: Array = []
		for mid in content.module_order:
			if content.get_module(mid).tier == 1 and (g[2] as Array).has(content.get_module(mid).category) and not FUEL_MODS.has(content.get_module(mid).base_id()) \
					and not WORK_MODS.has(content.get_module(mid).base_id()):
				ids.append(mid)
		if ids.is_empty():
			continue
		_add_prod_group(_info_pages[String(g[0])], String(g[1]), ids)
	_add_store_view(_info_pages["maden"], PROD_RIDS, "Depolar")["hide_empty"] = true


## Yakit ve O2 sekmesi: ayristirma/yakit modulleri, altinda ilgili depolar.
func _build_fuel_page(box: VBoxContainer) -> void:
	var ids: Array = []
	for mid in content.module_order:
		if FUEL_MODS.has(mid):
			ids.append(mid)
	_add_prod_group(box, "Su ayrıştırma ve yakıt", ids)
	_add_store_view(box, FUEL_RIDS, "Depolar")


## Uretim satirlari: basligi ve her modul icin ad, adet, tarif, "+".
func _add_prod_group(box: VBoxContainer, title: String, ids: Array) -> void:
	box = _card(box)
	var head := _label(FONT_SMALL, C_ACCENT)
	head.text = title
	box.add_child(head)
	_prod_heads.append([head, ids, _card_of(box)])
	for mid in ids:
		var row := _hbox(12)
		var l := _rich(FONT_SMALL)
		row.add_child(l)
		row.add_child(_plus_button(mid))
		var line := _soft_line()
		box.add_child(line)
		box.add_child(row)
		_prod_rows.append([l, mid, row, line])


func _refresh_production_page() -> void:
	var here := st()
	var first := {}
	for e in _prod_rows:
		# Yalniz acik sayfanin satirlari (Maden, Imalat, Yakit ayni listede).
		if not (_info_pages[_info_tab] as Control).is_ancestor_of(e[2]):
			continue
		var mid: String = e[1]
		var d := content.get_module(mid)
		var vis := _page_shown(mid, _info_tab)
		if (e[2] as Control).visible != vis:
			(e[2] as Control).visible = vis
		# Cizgi yalniz gorunen iki satirin arasinda.
		var group := (e[2] as Control).get_parent()
		(e[3] as Control).visible = vis and first.has(group)
		if not vis:
			continue
		first[group] = true
		var n := _family_count(mid, here)
		var built: int = n["built"]
		var pending: int = n["pending"]
		var rl: RichTextLabel = e[0]
		var head := "%s %s  %s" % [_module_symbol(mid), d.display_name, n["text"]]
		# Oksijen isteyen modul (Metan): kaynak yok/yetersizse satirda uyari;
		# girdi yuzunden duran kurulu modulde ya da kurmadan once kaynaksiz girdi.
		var warn := ""
		var miss: Array = []
		for m in here.modules:
			if content.base_of(m.def_id) == mid and m.is_built():
				warn = _o2_warning(m)
				if warn == "":
					warn = _input_warning(m.def_id, m)
					if warn != "":
						miss = here.missing_inputs(m.def_id, m)
				if warn != "":
					break
		if warn == "" and built + pending == 0 and d.has_process() and here.module_unlocked(mid):
			warn = _input_warning(mid)
			if warn != "":
				miss = here.missing_inputs(mid)
		var bb := _bb_col(head, C_TEXT if built + pending > 0 else C_DIM)
		if pending > 0:
			bb += "  " + _bb_col("+%d inşaatta" % pending, C_OK)
		if d.has_process():
			bb += "\n[font_size=%d][color=#%s]%s[/color][/font_size]" % [FONT_SMALL - 4, C_DIM.to_html(false),
				_recipe_line(d, null, miss, true)]
		if warn != "":
			bb += "\n" + _bb_col(warn, C_WARN)
		_set_rich(rl, bb)


# ------------------------------------------------------------------ hedef ---
# docs/05 karar 7-9: kazanma hedefleri (PGM, nikel, enerji). Olcu teslimatta
# son 12 ayda Dunya'ya satilan miktar, enerjide o an aktarilan guc. Bir kez
# ulasilan hedef ulasilmis kalir; hepsi dolunca zafer, skor gecen suredir.

const GOAL_POWER_UNITS: Array[String] = [" MW", " GW", " TW"]

var _goal_list: VBoxContainer
var _goal_rows: Array = []            ## [hedef, deger etiketi, cubuk]
var _goal_foot: Label
var _goal_line: Label                 ## bilgi kutusundaki ozet satiri
var _goals_world := 0                 ## hedefleri izlenen dunya (yeni oyun ve yukleme ayirt edilir)
var _goals_seen := 0                  ## penceresi gosterilmis hedef sayisi


func _build_goal_page(box: VBoxContainer) -> void:
	var card := _card(box, 12)
	var head := _label(FONT_BASE)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.text = "Dünya'ya teslimat · son 12 ay"
	card.add_child(_with_help(head, "Hedef", _goal_help))
	_goal_list = _vbox(14)
	card.add_child(_goal_list)
	_goal_foot = _wrap_label("", FONT_SMALL, C_DIM)
	card.add_child(_goal_foot)


func _goal_help() -> String:
	return "Amaç, Dünya'nın hammadde ve enerji ihtiyacını uzaydan karşılamak. Hedeflerin hepsi dolunca oyun kazanılır; skor geçen süredir, oyun sonra da sürer.\n" \
		+ "PGM ve Nikel: alıcı geminin son 12 ayda Dünya'ya götürdüğü miktar. Satış için Şafak'ta Gemi Limanı ve satış eşiği gerekir (Lojistik).\n" \
		+ "Enerji: Güneş Kuşağı'ndaki güç üslerinin Dünya'ya o an indirdiği güç. Üssü robotik kollu gemi kurar (Harita, Dünya ve Ay görünümü); Güneş Dizileri üretir, Aktarım Modülleri yollar. Güç kalıcıdır ve her gün gelir getirir.\n" \
		+ "Bir kez ulaşılan hedef ulaşılmış kalır."


func _goal_name(id: String) -> String:
	return "Enerji" if id == Sim.GOAL_ENERGY else _res_name(id)


## "320 / 400 t" ya da "0 / 20 TW". Deger hedefin biriminde gorunmeyecek kadar
## kucukse kendi birimiyle yazilir: "500 t / 3 Mt", "12 MW / 20 TW".
func _goal_amounts(id: String) -> String:
	var w := sim.world()
	var have := w.goal_value(id)
	var want := w.goal_target(id)
	var den := 1
	var units := GOAL_POWER_UNITS
	if id != Sim.GOAL_ENERGY:
		den = maxi(content.get_resource(id).scale, 1)
		units = NumFmt.MASS
	if have <= 0 or NumFmt.step(have, den, units.size()) == NumFmt.step(want, den, units.size()):
		return NumFmt.pair(have, want, den, units)
	return "%s / %s" % [NumFmt.short(have, den, units).strip_edges(), NumFmt.short(want, den, units).strip_edges()]


## Enerji satirinin alti: gelir ve zincirin darbogazi; us yokken nasil baslanacagi.
func _goal_energy_note() -> String:
	var w := sim.world()
	if not w.outposts.any(func(o: Sim) -> bool: return o.is_power()):
		if w.visible_power_sites().is_empty():
			return "Güç, Güneş Kuşağı'ndaki güç üssünden gelir. Önce araştır: Enerji ▸ %s." % content.get_science("enj_sps").name
		return "Güç, Güneş Kuşağı'ndaki güç üssünden gelir: haritada (Dünya ve Ay) yerine robotik kollu gemi gönder."
	var made := w.belt_made_mw()
	var cap := w.belt_cap_mw()
	var parts: Array[String] = ["Gelir %s ₢/gün" % _short(w.energy_income_per_day()), "verim %%%d" % (w.beam_eff() / 10)]
	if made > cap:
		parts.append("%s boşa gidiyor (aktarım yetmiyor)" % _mw(made - cap))
	elif made <= 0:
		parts.append("dizi yok")
	return " · ".join(parts)


## Oyunun basindan gecen sure (skor): "112 gün", "4 yıl 112 gün".
func _elapsed_text(ticks: int) -> String:
	var days := ticks / 1440
	return "%d gün" % days if days < 365 else "%d yıl %d gün" % [days / 365, days % 365]


func _refresh_goal_page() -> void:
	var w := sim.world()
	var ids := w.goal_ids()
	if _goal_rows.size() != ids.size():
		_clear(_goal_list)
		_goal_rows.clear()
		for id in ids:
			var row := _vbox(4)
			_goal_list.add_child(row)
			var head := _hbox(10)
			row.add_child(head)
			var name := _label(FONT_BASE)
			name.text = _goal_name(id)
			head.add_child(name)
			var val := _label(FONT_SMALL)
			val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			head.add_child(val)
			var bar := ProgressBar.new()
			bar.show_percentage = false
			bar.max_value = 1000
			bar.custom_minimum_size = Vector2(0, 14)
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(bar)
			var note: Label = null
			if id == Sim.GOAL_ENERGY:
				note = _wrap_label("", FONT_SMALL, C_DIM)
				row.add_child(note)
			_goal_rows.append([id, val, bar, note])
	for r in _goal_rows:
		var id: String = r[0]
		var val: Label = r[1]
		var bar: ProgressBar = r[2]
		if r[3] != null:
			(r[3] as Label).text = _goal_energy_note()
		var met := w.goal_met_tick(id)
		if met >= 0:
			val.text = "%s %s" % [SYM_OK, _date_of(met)]
			val.add_theme_color_override("font_color", C_OK)
			bar.value = 1000
		else:
			val.text = "%s · %s" % [_goal_amounts(id), _pct_fine(w.goal_permille(id))]
			val.remove_theme_color_override("font_color")
			bar.value = w.goal_permille(id)
	var won := w.won_tick()
	if won >= 0:
		_goal_foot.text = "Zafer: %s · süre %s." % [_date_of(won), _elapsed_text(won)]
	else:
		_goal_foot.text = "Hedeflerin hepsi dolunca zafer. Skor geçen süredir: şimdiye dek %s." % _elapsed_text(w.tick)


## Bilgi kutusundaki ozet: "◎ PGM %12 · Ni %3,1 · ⚡ %0 ›".
func _refresh_goal_line() -> void:
	var w := sim.world()
	var parts: Array[String] = []
	for id in w.goal_ids():
		var tag := SYM_POWER if id == Sim.GOAL_ENERGY else String(RES_ABBR.get(id, _res_name(id)))
		parts.append("%s %s" % [tag, SYM_OK if w.goal_met_tick(id) >= 0 else _pct_fine(w.goal_permille(id))])
	_goal_line.text = "◎ " + " · ".join(parts) + " ›"


## Yeni ulasilan hedefte pencere acar; hepsi dolduysa zafer penceresi.
func _watch_goals() -> void:
	var w := sim.world()
	var n := w.goals_met.size()
	if _goals_world != w.get_instance_id() or n <= _goals_seen:
		_goals_world = w.get_instance_id()
		_goals_seen = n
		return
	_goals_seen = n
	var last := ""
	var lines: Array[String] = []
	for id in w.goal_ids():
		var met := w.goal_met_tick(id)
		if met < 0:
			lines.append("%s · %s" % [_goal_name(id), _pct_fine(w.goal_permille(id))])
			continue
		lines.append("%s %s · %s" % [SYM_OK, _goal_name(id), _date_of(met)])
		if last == "" or met >= w.goal_met_tick(last):
			last = id
	var won := w.won_tick()
	if won >= 0:
		_show_help("◎ Zafer", "Hedeflerin hepsi doldu.\n\n%s\n\nSüre: [b]%s[/b]. Oyun sürer." % [
			"\n".join(lines), _elapsed_text(won)], "Hedef ▸", _open_info.bind("hedef"))
	else:
		_show_help("◎ %s hedefine ulaşıldı" % _goal_name(last), "%s\n\nGeçen süre: %s." % [
			"\n".join(lines), _elapsed_text(w.goal_met_tick(last))], "Hedef ▸", _open_info.bind("hedef"))


func _build_cash_page(box: VBoxContainer) -> void:
	_cash_balance = _label(FONT_BASE)
	_cash_balance.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card(box).add_child(_with_help(_cash_balance, "Kasa", _cash_help))
	box = _fold(_card(box), "kasa", "Gelir, gider ve kredi")
	_cash_line = _label(FONT_SMALL, C_DIM)
	_cash_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_cash_line)
	_cash_fixed = _label(FONT_SMALL)
	_cash_fixed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_cash_fixed)
	_cash_grid = _info_grid(3)
	box.add_child(_cash_grid)
	_cash_days = _label(FONT_SMALL, C_DIM)
	_cash_days.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_cash_days)


func _info_grid(cols: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 4)
	return g


## Tabloyu satirlarla doldurur: yapisi ayniysa etiketler yerinde guncellenir
## (her karede yeniden kurulmaz). rows: [[hucreler...], renk]. wrap_col
## sutunu genisler ve satira sarilir; digerleri dogal genislikte kalir
## (ilk sutun sola, sayilar saga yaslanir).
func _set_table(g: GridContainer, rows: Array, wrap_col := 0) -> void:
	var cols := g.columns
	if g.get_child_count() != rows.size() * cols:
		for c in g.get_children():
			g.remove_child(c)
			c.queue_free()
		for r in rows:
			for k in cols:
				var l := _label(FONT_SMALL)
				if k == wrap_col:
					l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				if k > 0 and wrap_col == 0:
					l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				g.add_child(l)
	var i := 0
	for r in rows:
		var cells: Array = r[0]
		var color: Color = r[1]
		for k in cols:
			var l: Label = g.get_child(i)
			# Degismeyen hucreye dokunulmaz: yazi ve tema atamasi yeniden dizim ister.
			var t := String(cells[k]) if k < cells.size() else ""
			if l.text != t:
				l.text = t
			if l.get_meta("col", Color.TRANSPARENT) != color:
				l.set_meta("col", color)
				l.add_theme_color_override("font_color", color)
			i += 1


# --- Guc ve isi sekmesi

func _build_energy_page(box: VBoxContainer) -> void:
	# Dort satir, her biri yazi + cubuk: anlik guc, tam yuk, pil, isi.
	var sum := _vbox(4)
	_energy_summary = _label(FONT_SMALL, C_DIM)
	_energy_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card(box).add_child(_with_help(sum, "Güç ve ısı", func() -> String: return _energy_help))
	sum.add_child(_energy_summary)
	for k in ["now", "max", "batt", "heat"]:
		if k == "batt" or k == "heat":
			# Elektrik, pil ve isi ayri kutularda.
			sum = _card(box, 4)
		var val := _label(FONT_SMALL)
		val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var pb := ProgressBar.new()
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0, 14)
		pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sum.add_child(val)
		sum.add_child(pb)
		_energy_bars[k] = [val, pb]
		# Kurma dugmesi ilgili kutunun son satiri.
		match k:
			"max":
				var card: Control = sum.get_parent().get_parent()
				_add_quick_row(card, "solar", "Güneşte elektrik üretir", C_DIM, "Panel  ")
				_energy_beam_row = _hbox(14)
				card.add_child(_energy_beam_row)
				_energy_beam = _wrap_label("", FONT_SMALL, C_TEXT)
				_energy_beam.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				_energy_beam.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				_energy_beam_row.add_child(_energy_beam)
				_energy_beam_go = _button("Kuşak ▸", _open_belt, Vector2(0, TOUCH_HEIGHT - 8))
				_energy_beam_go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				_energy_beam_go.size_flags_horizontal = Control.SIZE_SHRINK_END
				_energy_beam_go.clip_text = false
				_energy_beam_go.tooltip_text = "Güneş Kuşağı'ndaki güç üssüne geçer: diziler, aktarım, verim."
				_energy_beam_row.add_child(_energy_beam_go)
				_add_quick_row(card, "rectenna", "Güneş Kuşağı'ndan gölgede de güç alır", C_DIM, "Alıcı  ")
			"batt":
				_add_quick_row(sum, "battery", "Gölgede kullanılacak elektriği saklar", C_DIM, "Batarya  ")
			"heat":
				_add_quick_row(sum, "radiator", "Fazla ısıyı uzaya atar", C_DIM, "Radyatör  ")
	box = _fold(_card(box), "enerji", "Modül modül tüketim ve üretim")
	_energy_grid = _info_grid(4)
	box.add_child(_energy_grid)
	var note := _label(FONT_SMALL - 3, C_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.text = "Kurulu modüller, tam kapasite değerleri (süreçler çalışırken). Panel yalnızca güneşte üretir: yörüngenin %d/%d dakikası." % [
		Fixed.ORBIT_SUNLIT_TICKS, Fixed.ORBIT_TICKS]
	box.add_child(note)


func _kwh(wh: int) -> String:
	return NumFmt.short(wh, 1000, NumFmt.ENERGY)


## Wh cinsinden kucuk enerji: 1 kWh'in altinda Wh, ustunde kWh / MWh.
func _wh(wh: int) -> String:
	return "%d Wh" % wh if absi(wh) < 1000 else _kwh(wh)


## Ilk guc ussu (Gunes Kusagi); yoksa null.
func _belt_base() -> Sim:
	for o: Sim in sim.world().outposts:
		if o.is_power():
			return o
	return null


## Guc ve Isi'dan kusagin ekranina: guc ussune gecer, Kusak sekmesini acar.
func _open_belt() -> void:
	var o := _belt_base()
	if o == null:
		return
	_set_focus(o.station_id)
	_show_info_tab("yorunge")


## "Gunes Kusagi'ndan" satiri: alicilarin aldigi guc ve neden az oldugu.
func _refresh_energy_beam(here: Sim) -> void:
	var belt := _belt_base()
	var want := here.beam_need
	_energy_beam_row.visible = not here.is_power() and (belt != null or want > 0)
	if not _energy_beam_row.visible:
		return
	var share := sim.world().beam_share
	var text := "%s Güneş Kuşağı'ndan: %s" % [SYM_SUN, _kw(here.beam_power())]
	if want <= 0:
		text = "%s Güneş Kuşağı: alıcı yok. Güç Alıcısı kurulursa gölgede de güç gelir." % SYM_SUN
	elif belt == null:
		text += " · güç üssü yok"
	elif share <= 0:
		text += " · kuşak güç göndermiyor (dizi ve aktarım gerek)"
	elif share < 1000:
		text += " / %s · kuşak yetmiyor: alıcılar %%%d alıyor" % [_kw(want), share / 10]
	else:
		text += " · gölgede de kesintisiz"
	_energy_beam.text = text
	_energy_beam_go.visible = belt != null


func _refresh_energy_page() -> void:
	var here := st()
	var built: Array = here.modules.filter(func(m: Sim.StationModule) -> bool: return m.is_built())
	var cap := _capacity_stats(built)
	var beam: int = cap["beam"]
	var sun: int = cap["solar"]
	var lit := here.site_kind() != "leo"    # Safak disinda golge yok
	var orbit_avg: int = beam + (sun if lit else sun * Fixed.ORBIT_SUNLIT_TICKS / Fixed.ORBIT_TICKS)
	_refresh_energy_beam(here)
	var batt_pct := 0 if here.battery_capacity <= 0 else here.battery_charge * 100 / here.battery_capacity
	var p_ok: bool = cap["use"] <= orbit_avg
	var shade_need := _shade_need(here, cap)
	var b_ok: bool = shade_need <= int(cap["battery"])
	var h_ok: bool = cap["heat"] <= cap["reject"]
	var gen_now := here.power_generated
	if lit:
		_energy_summary.text = "Gölge yok: panel hep üretir"
	elif here.sunlit:
		_energy_summary.text = "Güneşte, panel üretiyor"
	else:
		_energy_summary.text = "Gölgede: panel üretmiyor, %s besliyor" % ("alıcı ve pil" if beam > 0 else "pil")
	_set_energy_bar("now", "%s Şimdi: tüketim %s / üretim %s" % [SYM_POWER, _kw(here.power_used), _kw(gen_now)],
		here.power_used, gen_now, here.power_used <= gen_now or here.battery_charge > 0)
	_set_energy_bar("max", "%s Tam yükte: tüketim %s / ort. üretim %s  %s" % [SYM_POWER, _kw(cap["use"]), _kw(orbit_avg),
		SYM_BAD + " yetmez" if not p_ok else (SYM_OK if b_ok else SYM_BAD + " pil yetmez")], cap["use"], orbit_avg, p_ok and b_ok)
	var shade_text := ""
	if shade_need > 0:
		shade_text = " · tam yükte gölge için %s gerek %s" % [_kwh(shade_need), SYM_OK if b_ok else SYM_BAD]
	_set_energy_bar("batt", "▮ Pil: %s / %s · %%%d%s" % [_kwh(here.battery_charge), _kwh(here.battery_capacity), batt_pct, shade_text],
		here.battery_charge, here.battery_capacity, batt_pct >= 20 and b_ok, true)
	_set_energy_bar("heat", "%s Isı: üretim %s / atım %s · tam yükte %s / %s %s" % [SYM_HEAT,
		_kw(here.heat_generated), _kw(here.heat_capacity), _kw(cap["heat"]), _kw(cap["reject"]),
		SYM_OK if h_ok else SYM_BAD], here.heat_generated, here.heat_capacity,
		h_ok and here.heat_generated <= here.heat_capacity)
	_energy_help = "Şimdi: tüketim %s · üretim %s · batarya %%%d (%s / %s)\nTam kapasite: tüketim %s · güneşte üretim %s · yörünge ortalaması %s%s%s\nIsı şimdi: üretim %s / atım %s · tam kapasitede %s / %s%s" % [
		_kw(here.power_used), _kw(here.power_generated), batt_pct, _kwh(here.battery_charge), _kwh(here.battery_capacity),
		_kw(cap["use"]), _kw(sun + beam), _kw(orbit_avg), "  ✗ yetmez" if cap["use"] > orbit_avg else "  ✓",
		"" if shade_need <= 0 else " · gölge için %s gerek, pil %s  %s" % [_kwh(shade_need), _kwh(cap["battery"]), "✓" if b_ok else "✗ yetmez"],
		_kw(here.heat_generated), _kw(here.heat_capacity), _kw(cap["heat"]), _kw(cap["reject"]),
		"  ✗ atılamaz" if cap["heat"] > cap["reject"] else "  ✓"]
	_energy_help += "\n\n\"Tam yükte\": bütün modüller aynı anda çalışırsa. Panel yalnızca güneşte üretir; gölgede batarya besler. " \
		+ "Güç Alıcısı Güneş Kuşağı'ndan gölgede de alır. " \
		+ "Pil, gölgedeki 35 dakikayı taşıyacak kadar büyük olmalı. " \
		+ "Enerji yetmezse enerji kullanan bütün modüller aynı oranda yavaşlar; hiçbiri tek başına durmaz. " \
		+ "Batarya gölgeyi taşımazsa modüller yalnızca güneşte çalışır. Isı atılamazsa modüller ısınıp yavaşlar."
	# Tip basina adet ve katki.
	var count := {}
	for m in built:
		count[m.def_id] = int(count.get(m.def_id, 0)) + 1
	var ids: Array = []
	for mid in content.module_order:
		if count.has(mid):
			ids.append(mid)
	var text := Color(0.91, 0.93, 0.96)
	var rows: Array = []
	var users: Array = []
	var gens: Array = []
	var batts: Array = []
	var rads: Array = []
	for mid in ids:
		var d := content.get_module(mid)
		var n: int = count[mid]
		var use := d.power_use + (d.process.energy_per_tick() if d.has_process() else 0)
		var heat := d.heat_out + (d.process.heat_per_tick if d.has_process() else 0)
		if use > 0 or heat > 0:
			users.append([[d.short_name, str(n), _kw(use * n), _kw(heat * n)], text, use * n])
		if d.power_solar > 0:
			gens.append([[d.short_name, str(n), _kw(d.power_solar * n),
				_kw(d.power_solar * n * (1 if lit else Fixed.ORBIT_SUNLIT_TICKS) / (1 if lit else Fixed.ORBIT_TICKS))], text])
		if d.power_beam > 0:
			var got := d.power_beam * n * sim.world().beam_share / 1000
			gens.append([[d.short_name, str(n), _kw(got), _kw(got)], text])
		if d.battery_capacity > 0:
			batts.append([[d.short_name, str(n), _kwh(d.battery_capacity * n), _kw(d.battery_rate * n)], text])
		if d.heat_reject > 0:
			rads.append([[d.short_name, str(n), "", _kw(d.heat_reject * n)], text])
	users.sort_custom(func(a: Array, b: Array) -> bool: return int(a[2]) > int(b[2]))
	rows.append([["Tüketim", "adet", "güç", "ısı"], C_ACCENT])
	rows.append_array(users if not users.is_empty() else [[["  yok", "", "", ""], C_DIM]])
	rows.append([["  toplam", "", _kw(cap["use"]), _kw(cap["heat"])], C_DIM])
	rows.append([["Üretim", "adet", "güneşte", "ortalama"], C_ACCENT])
	rows.append_array(gens if not gens.is_empty() else [[["  yok", "", "", ""], C_DIM]])
	rows.append([["Batarya", "adet", "kapasite", "şarj hızı"], C_ACCENT])
	rows.append_array(batts if not batts.is_empty() else [[["  yok", "", "", ""], C_DIM]])
	rows.append([["Radyatör", "adet", "", "ısı atımı"], C_ACCENT])
	rows.append_array(rads if not rads.is_empty() else [[["  yok", "", "", ""], C_DIM]])
	_set_table(_energy_grid, rows)


func _set_energy_bar(key: String, text: String, v: int, mx: int, ok: bool, fill_good := false) -> void:
	# Cubuk v/mx; asim kirmizi. Pilde dolu olmak iyidir (fill_good), digerlerinde kapasiteye yakinlik.
	var r: Array = _energy_bars[key]
	var l := r[0] as Label
	var pb := r[1] as ProgressBar
	if l.text != text:
		l.text = text
	var lc := Color(0.91, 0.93, 0.96) if ok else C_WARN
	if l.get_meta("col", Color.TRANSPARENT) != lc:
		l.set_meta("col", lc)
		l.add_theme_color_override("font_color", lc)
	pb.max_value = maxi(mx, 1)
	pb.value = mini(v, maxi(mx, 1)) if mx > 0 else (0 if v <= 0 else 1)
	var frac := float(v) / float(maxi(mx, 1)) if mx > 0 else (0.0 if v <= 0 else 2.0)
	var col := Color(0.4, 0.8, 0.5)
	if fill_good:
		col = Color(0.4, 0.8, 0.5) if frac >= 0.5 else (Color(0.95, 0.75, 0.3) if frac >= 0.2 else Color(0.95, 0.4, 0.35))
	else:
		col = Color(0.4, 0.8, 0.5) if frac <= 0.8 else (Color(0.95, 0.75, 0.3) if frac <= 1.0 else Color(0.95, 0.4, 0.35))
	if not ok and not fill_good:
		col = Color(0.95, 0.4, 0.35)
	elif not fill_good and frac > 1.0:
		col = Color(0.95, 0.75, 0.3)  # asim ama pil karsiliyor
	if pb.get_meta("col", Color.TRANSPARENT) == col:
		return
	pb.set_meta("col", col)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(4)
	pb.add_theme_stylebox_override("fill", sb)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.08)
	bg.set_corner_radius_all(4)
	pb.add_theme_stylebox_override("background", bg)


# --- Yorunge sekmesi

func _build_orbit_page(page: VBoxContainer) -> void:
	_build_rock_card(page)
	_build_belt_card(page)
	var box := _card(page)
	_orbit_cards = [_card_of(box)]
	_orbit_summary = _label(FONT_BASE)
	_orbit_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_with_help(_orbit_summary, "Yörünge", func() -> String: return _orbit_help))
	var row := _hbox(10)
	box.add_child(row)
	_orbit_down = _button("▼", _on_info_altitude.bind(-1))
	row.add_child(_orbit_down)
	_orbit_up = _button("▲", _on_info_altitude.bind(1))
	row.add_child(_orbit_up)
	var more := _card(page)
	_orbit_cards.append(_card_of(more))
	box = _fold(more, "yorunge", "Sürüklenme, itki ve yakıt")
	_orbit_grid = _info_grid(2)
	box.add_child(_orbit_grid)
	var note := _label(FONT_SMALL - 3, C_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.text = "Yukarısı sürüklenmeyi azaltır (her %d km'de yarıya), Dünya siparişini her 100 km'de %%%d pahalandırır. İticiler hedefe kadar yakar; hedef kontrol modülünden de ayarlanır." % [
		content.scenario.scale_height / 1000, content.scenario.price_permille_per_100km / 10]
	box.add_child(note)


var _orbit_cards: Array = []          ## yalniz Safak'ta gorunen yorunge kartlari
var _belt_card: Control               ## guc ussunde: uretim -> aktarim -> Dunya zinciri
var _belt_title: Label
var _belt_sum: Label
var _belt_grid: GridContainer
var _belt_note: Label

const BELT_HELP := "Güç üssü güneş ışığını toplar ve Dünya'ya aktarır. Burada gölge yok: diziler hep üretir.\n" \
	+ "Güneş Dizisi güç üretir. Aktarım Modülü onu Dünya'ya yollar; kapasitesini aşan üretim boşa gider.\n" \
	+ "Yolda kayıp büyüktür: yere inen güç, gönderilenin verim kadarıdır. Verimi Enerji bilim dalı artırır (Faz dizili verici, Doğrultucu anten).\n" \
	+ "Yere inen güç her gün gelir getirir ve Enerji hedefine sayılır. Güç büyüdükçe birim fiyat düşer, gelir yine de artar.\n" \
	+ "Üslerdeki Güç Alıcıları bu güçten gölgede de pay alır; önce onlar alır, kalanı Dünya'ya iner.\n" \
	+ "Yapı taşları Şafak'tan kapsülle gelir. Büyük boylar Robotik ve Malzeme araştırmalarıyla açılır."


## Guc ussunde Yorunge yerine: zincirin sayilari ve iki modulun kurma satiri.
func _build_belt_card(page: VBoxContainer) -> void:
	var box := _card(page)
	_belt_card = _card_of(box)
	_belt_title = _label(FONT_BASE)
	_belt_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_with_help(_belt_title, "Güç üssü", BELT_HELP))
	_belt_sum = _wrap_label("", FONT_SMALL, C_OK)
	box.add_child(_belt_sum)
	_belt_grid = _info_grid(2)
	box.add_child(_belt_grid)
	_belt_note = _wrap_label("", FONT_SMALL, C_CAUTION)
	box.add_child(_belt_note)
	_add_quick_row(box, "sps_array", "%s Güneş Dizisi: güneşten güç üretir" % _module_symbol("sps_array"), C_TEXT, "Dizi  ")
	_add_quick_row(box, "sps_beam", "%s Aktarım Modülü: gücü Dünya'ya yollar" % _module_symbol("sps_beam"), C_TEXT, "Aktarım  ")


func _refresh_belt_card(here: Sim) -> void:
	var t := content.get_target(here.site)
	_belt_title.text = "Güç üssü" if t == null else "%s · %s" % [t.name, t.sub]
	var made := here.made_mw()
	var cap := here.beam_mw
	var sent := here.sent_mw()
	var eff := sim.beam_eff()
	# Once uslerin alicilari alir, kalani Dunya'ya iner.
	var bases := mini(sim.beam_used_mw(), sent * eff / 1000)
	var down := sent * eff / 1000 - bases
	_belt_sum.text = "Dünya'ya inen %s · gelir %s ₢/gün" % [_mw(down), _short(sim.energy_income_per_day())]
	var rows: Array = [
		[["Dizilerin ürettiği", _mw(made)], C_TEXT],
		[["Aktarım kapasitesi", _mw(cap)], C_TEXT],
		[["Gönderilen", _mw(sent)], C_TEXT],
		[["Aktarım verimi", "%%%d" % (eff / 10)], C_TEXT],
	]
	if sim.beam_need_total() > 0:
		rows.append([["Üslerin alıcıları", _mw(bases)], C_TEXT])
	rows.append([["Dünya'ya inen", _mw(down)], C_OK])
	rows.append([["Fiyat (güç arttıkça düşer)", "%s ₢ / GW · gün" % _short(sim.energy_price())], C_DIM])
	_set_table(_belt_grid, rows)
	var note := ""
	if made <= 0 and cap <= 0:
		note = "Güneş Dizisi ve Aktarım Modülü kur: biri üretir, öteki Dünya'ya yollar."
	elif cap <= 0:
		note = "Aktarım Modülü yok: üretilen güç Dünya'ya gitmiyor."
	elif made <= 0:
		note = "Güneş Dizisi yok: aktarılacak güç üretilmiyor."
	elif made > cap:
		note = "%s boşa gidiyor: aktarım kapasitesi yetmiyor." % _mw(made - cap)
	elif cap > made:
		note = "Aktarımda %s boş kapasite var: daha çok dizi kurulabilir." % _mw(cap - made)
	_belt_note.text = note
	_belt_note.visible = note != ""
var _rock_card: Control               ## maden istasyonunda asteroidin karti
var _rock_title: Label
var _rock_size: Label
var _rock_spec: Control
var _rock_grid: GridContainer
var _rock_none: Label
var _rock_window: Label

const ROCK_HELP := "Asteroidin bileşimi: kazılan regolitin yüzde kaçı hangi maddedir. Rafineri ve ayırıcılar regolitten bu oranda ürün çıkarır; kalanı cüruftur, atılır.\nC tipi asteroit su ve karbon, M tipi metal zenginidir.\nPencere: gemi Şafak'a yeşil pencerede en az yakıtla döner."


## Maden istasyonunda Yorunge yerine: asteroidin tipi, bilesimi, urunleri.
func _build_rock_card(page: VBoxContainer) -> void:
	var box := _card(page)
	_rock_card = _card_of(box)
	_rock_title = _label(FONT_BASE)
	_rock_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_with_help(_rock_title, "Asteroit", ROCK_HELP))
	_rock_size = _wrap_label("", FONT_SMALL, C_DIM)
	box.add_child(_rock_size)
	_rock_spec = Control.new()
	_rock_spec.custom_minimum_size = Vector2(0, 26)
	_rock_spec.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rock_spec.draw.connect(func() -> void: _paint_spec(_rock_spec, content.get_target(st().site)))
	box.add_child(_rock_spec)
	_rock_grid = _info_grid(3)
	box.add_child(_rock_grid)
	_rock_none = _wrap_label("", FONT_SMALL, C_DIM)
	box.add_child(_rock_none)
	_rock_window = _wrap_label("", FONT_SMALL, C_TEXT)
	box.add_child(_rock_window)


func _refresh_rock_card(here: Sim) -> void:
	var t := content.get_target(here.site)
	if t == null:
		return
	_rock_title.text = "%s · %s-tipi asteroit" % [t.name, t.kind]
	_rock_size.text = _rock_size_text(t)
	_rock_spec.queue_redraw()
	var rows: Array = [[["İçinde", "oran", "ondan çıkan"], C_ACCENT]]
	var slag := 100    # yuvarlanmis oranlarla toplam 100 kalsin
	for e in [["Su", t.water_permille, "su, yakıt, oksijen", C_SPEC_WATER], ["Karbon", t.carbon_permille, "karbon", C_TEXT],
			["Demir", t.iron_permille(), "yapı elemanı, mekanizma", C_SPEC_METAL],
			["Nikel", t.nickel_permille, "elektronik, satış", C_SPEC_NICKEL], ["PGM", t.pgm_permille, "platin grubu", C_TEXT],
			["NTE", t.ree_permille, "nadir toprak", C_TEXT]]:
		var pm := int(e[1])
		slag -= roundi(pm / 10.0)
		if pm > 0:
			rows.append([[e[0], _pct_fine(pm), e[2]], e[3]])
	rows.append([["Cüruf", "%%%d" % slag, "atılır"], C_DIM])
	_set_table(_rock_grid, rows, 2)
	var none: Array[String] = []
	for rid in ROCK_ORES:
		if _rock_lacks(rid, here):
			none.append(_res_name(rid))
	_rock_none.text = "Burada çıkmaz: " + ", ".join(none)
	_rock_none.visible = not none.is_empty()
	# Donus bacaginin takvimi yarim periyot kayiktir (ship_leg_tick).
	_rock_window.text = "Şafak'a dönüş (%s): %s" % [_span_text(t.transit_eco), _window_text(t, sim.tick + t.period / 2)]


## Yalniz bazi asteroitlerde bulunan maddeler. Su ve karbon hepsinde vardir ya
## da gemiyle gelir; onlarin modulleri gizlenmez.
const ROCK_ORES: Array[String] = ["iron", "nickel", "pgm", "ree"]


## Istasyonun asteroidinden bu kaynak cikmaz (Safak'ta hep false). Kural
## cekirdekte: Sim.rock_lacks.
func _rock_lacks(rid: String, here: Sim) -> bool:
	return here.rock_lacks(rid)


## Bu asteroitte ise yaramayan modul: cikmayan maddeyi isler, uretir ya da
## yalniz cikmayanlari depolar. Burada kurulamaz, tasarim menusunde gorunmez
## (Sim.rock_useless, quick_block).
func _rock_useless(base: String, here: Sim) -> bool:
	return here.rock_useless(base)


## Modulun ilgilendigi (isledigi, ayirdigi, depoladigi) maddelerden bu
## asteroitten cikmayanlar: "Demir, PGM".
func _rock_missing(def_id: String, here: Sim) -> String:
	var d := content.get_module(def_id)
	var rids: Array = d.storage.keys()
	if d.process != null:
		rids = d.process.inputs.keys() + d.process.refined() + rids
	var names: Array[String] = []
	for rid in rids:
		if here.rock_lacks(String(rid)) and not names.has(_res_name(String(rid))):
			names.append(_res_name(String(rid)))
	return ", ".join(names)


## Maden ve Depo sayfalarinda gizlenen modul: ise yaramaz, kurulmamis ve
## stokta onunla ilgili madde de yok.
func _rock_hides(base: String, here: Sim) -> bool:
	if not _rock_useless(base, here):
		return false
	var n := _family_count(base, here)
	if int(n["built"]) > 0 or int(n["pending"]) > 0:
		return false
	var d := content.get_module(base)
	var rids: Array = d.storage.keys()
	if d.process != null:
		rids = rids + d.process.inputs.keys()
	return not rids.any(func(rid: Variant) -> bool:
		return _rock_lacks(String(rid), here) and here.amount_of(String(rid)) > 0)


## Depo cubugu gizlenen kaynak: cikmaz, stokta yok, onu tutan ozel modul yok.
func _rock_hides_rid(rid: String, here: Sim) -> bool:
	if not _rock_lacks(rid, here) or here.amount_of(rid) > 0:
		return false
	for m in here.modules:
		if m.state != Sim.ModuleState.PLANNED and content.get_module(m.def_id).storage.has(rid) \
				and _rock_useless(content.base_of(m.def_id), here):
			return false
	return true


## Bilgi sayfasindaki modul satiri gorunur mu.
func _page_shown(base: String, page: String) -> bool:
	return _family_shown(base) and not ((page == "maden" or page == "depo") and _rock_hides(base, st()))


func _on_info_altitude(step: int) -> void:
	var s := content.scenario
	var alt := st().target_altitude + step * s.setpoint_step
	if _do(_at({ "type": "set_altitude", "altitude": alt })):
		_refresh_orbit_page()


func _refresh_orbit_page() -> void:
	var here := st()
	var s := content.scenario
	var leo := here.site_kind() == "leo"
	for c in _orbit_cards:
		(c as Control).visible = leo
	_rock_card.visible = here.is_mine()
	_belt_card.visible = here.is_power()
	if here.is_power():
		_refresh_belt_card(here)
		return
	if not leo:
		_refresh_rock_card(here)
		return
	var tgt := here.target_altitude
	_orbit_summary.text = "İrtifa %d → %d km" % [here.altitude / 1000, tgt / 1000]
	_orbit_down.text = "▼ %d km" % ((tgt - s.setpoint_step) / 1000)
	_orbit_down.disabled = tgt <= s.setpoint_min
	_orbit_up.text = "▲ %d km" % ((tgt + s.setpoint_step) / 1000)
	_orbit_up.disabled = tgt >= s.setpoint_max
	var have := 0
	for m in here.modules:
		if m.is_built() and content.get_module(m.def_id).thrust_altitude > 0:
			have += 1
	var text := Color(0.91, 0.93, 0.96)
	var drag := here.drag_per_tick
	var thrust := here.thrust_per_tick
	var state := ""
	var state_color := C_OK
	var net := here.thrust_used - drag
	if here.altitude < tgt and net > 0:
		state = "YÜKSELİYOR · iticiler tam güç · %d m/dk · ~%s sonra hedefte" % [
			net, _duration_text((tgt - here.altitude) / net)]
	elif here.altitude > tgt and here.thrust_used < 0:
		state = "ALÇALIYOR · iticiler ters yönde · %d m/dk · ~%s sonra hedefte" % [
			-net, _duration_text((here.altitude - tgt) / maxi(-net, 1))]
	elif thrust >= drag and drag > 0:
		state = "hedefte · iticiler sürüklenmeyi karşılayacak kadar kısık (güç %%%d)" % mini(
			drag * 100 / maxi(thrust, 1), 100)
	elif drag > 0:
		var fall := drag - thrust
		var left := maxi(here.altitude - s.deorbit_altitude, 0)
		state = "İTİCİ YETMİYOR · irtifa %d m/dk düşüyor · en geç ~%s sonra %d km" % [
			fall, _duration_text(left / maxi(fall, 1)), s.deorbit_altitude / 1000]
		state_color = C_WARN
	var short_state := SYM_OK + " hedefte"
	if state.begins_with("YÜKSELİYOR"):
		short_state = "%s yükseliyor · ~%s" % [SYM_UP, _duration_text((tgt - here.altitude) / maxi(net, 1))]
	elif state.begins_with("ALÇALIYOR"):
		short_state = "%s alçalıyor · ~%s" % [SYM_DOWN, _duration_text((here.altitude - tgt) / maxi(-net, 1))]
	elif state.begins_with("İTİCİ"):
		short_state = SYM_BAD + " itici yetmiyor"
	elif drag <= 0:
		short_state = ""
	_orbit_summary.text += ("" if short_state == "" else " · " + short_state)
	_orbit_summary.add_theme_color_override("font_color", state_color if state_color == C_WARN else Color(0.91, 0.93, 0.96))
	_orbit_help = "%s\n\nİticiler istasyonu hedef irtifada tutar; hava sürüklenmesi irtifayı düşürür. " % state \
		+ "Yukarısı sürüklenmeyi azaltır (her %d km'de yarıya), Dünya siparişini her 100 km'de %%%d pahalandırır. " % [
		s.scale_height / 1000, s.price_permille_per_100km / 10] \
		+ "%d km altı kritik, %d km'de istasyon düşer." % [s.critical_altitude / 1000, s.deorbit_altitude / 1000]
	var pm := here.supplier_price_permille("earth")
	var rows: Array = [
		[["Durum", state], state_color],
		[["Hava yoğunluğu", "×%.2f (%d km'de ×1)" % [here.air_density / 1000.0, s.drag_ref_altitude / 1000]], text],
		[["Sürüklenme", "%d m/dk" % drag], text],
		[["İtki", "%d m/dk kullanılan · %d m/dk en çok" % [absi(here.thrust_used), thrust]], text],
		[["İtici", "%d var · %d gerek · biri %d m/dk" % [have, here.thrusters_needed(), here.thrust_unit()]],
			C_WARN if have < here.thrusters_needed() else text],
		[["İtki yakıtı", "%s · şimdi ~%s/gün · hedefte ~%s/gün" % [
			_fmt(here.amount_of(ContentDb.THRUST_RESOURCE), ContentDb.THRUST_RESOURCE),
			_fmt(here.thrust_fuel_now_per_day(), ContentDb.THRUST_RESOURCE),
			_fmt(here.thrust_fuel_per_day(), ContentDb.THRUST_RESOURCE)]], text],
		[["Dünya siparişi", "%s%%%d" % ["+" if pm >= 1000 else "−", absi(pm - 1000) / 10]], text],
		[["Güneş", "%s · %d dk sonra değişir" % ["güneşte" if here.sunlit else "GÖLGEDE", here.ticks_to_orbit_change()]], text],
		[["Kütle · alan", "%s · sürüklenme alanı %s" % [_tons(here.station_mass), _short(here.station_drag_area())]], text],
		[["Eşikler", "titreme %d km · kritik %d km · düşme %d km" % [
			s.shake_altitude / 1000, s.critical_altitude / 1000, s.deorbit_altitude / 1000]], C_DIM],
	]
	_set_table(_orbit_grid, rows, 1)


## "3 g 4 sa", "5 sa 20 dk", "12 dk".
func _duration_text(ticks: int) -> String:
	var d := ticks / Fixed.TICKS_PER_DAY
	var h := (ticks % Fixed.TICKS_PER_DAY) / 60
	if d > 0:
		return "%d g %d sa" % [d, h]
	if h > 0:
		return "%d sa %d dk" % [h, ticks % 60]
	return "%d dk" % ticks


# --- Depo sekmesi

func _build_store_page(box: VBoxContainer) -> void:
	# Alis, satis ve tasima sinirlari Lojistik ekraninda (istasyon basina).
	_comp_box = _card(box, 6)
	_comp_info = _label(FONT_SMALL - 2, C_WARN)
	_comp_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_comp_box.add_child(_comp_info)
	var lrow := _hbox(10)
	_comp_box.add_child(lrow)
	var lb := _button("Sınırlar: Lojistik ›", func() -> void:
		_close_info()
		_open_logistics())
	lb.add_theme_font_size_override("font_size", FONT_SMALL)
	lrow.add_child(lb)
	lrow.add_child(_help_btn("Sınırlar", "Alış, satış ve taşıma sınırları (en az / en çok) Lojistik ekranında, istasyon başına ayarlanır."))
	_store_bars = _add_store_view(box, [], "Doluluk")["box"]
	var main_view: Dictionary = _store_views[_store_views.size() - 1]
	_store_bar_rows = main_view["rows"]
	_store_counts = main_view["counts"]
	_store_grid = _info_grid(3)
	_fold(_card(box), "depolar", "Kurulu depolar").add_child(_store_grid)


func _refresh_store_page() -> void:
	var here := st()
	var count := {}
	for m in here.modules:
		if m.is_built() and not content.get_module(m.def_id).storage.is_empty():
			count[m.def_id] = int(count.get(m.def_id, 0)) + 1
	var text := Color(0.91, 0.93, 0.96)
	var rows: Array = [[["Depolar", "adet", "kapasite"], C_ACCENT]]
	for mid in content.module_order:
		if not count.has(mid):
			continue
		var d := content.get_module(mid)
		var n: int = count[mid]
		var parts: Array[String] = []
		for rid in content.resource_order:
			if d.storage.has(rid):
				parts.append("%s %s" % [_res_name(rid), _fmt_short(int(d.storage[rid]) * n, rid)])
		rows.append([[d.short_name, str(n), ", ".join(parts)], text])
	_set_table(_store_grid, rows, 2)
	var waits: Array[String] = []
	for t in [_comp_wait_text(here) if here != sim else "", _fluid_wait_text(here) if here != sim else ""]:
		if t != "":
			waits.append(t)
	_comp_info.text = "\n".join(waits)
	_comp_info.visible = not waits.is_empty()
	_refresh_store_views()


## Depo gorunumu ekler (bos kutu; ilk yenilemede kurulur). only: gosterilecek
## kaynaklar (bos: hepsi).
func _add_store_view(box: VBoxContainer, only: Array, title: String) -> Dictionary:
	var vb := _card(box)
	var v := { "box": vb, "host": box, "only": only, "title": title, "key": "",
		"rows": {}, "counts": {} }
	_store_views.append(v)
	return v


## Gorunur sayfadaki depo gorunumlerini yeniler.
func _refresh_store_views() -> void:
	var here := st()
	for v in _store_views:
		if (v["host"] as Control).is_visible_in_tree():
			_refresh_store_view(v, here)


## Doluluk cubuklari: ana ekrandaki gibi; yapi degisince kurulur. Ayni
## depoda duran kaynaklar bir grupta; grubun depo kurma dugmesi sagda dar bir
## sutunda (yalniz dugme genisliginde: cubuklara yer kalsin), depolarin adedi
## grubun en altinda tam genislikte bir satir.
## Suzulmus gorunumde yalniz istenen kaynaklar (depo dugmeleri ayni kurallarla).
func _refresh_store_view(v: Dictionary, here: Sim) -> void:
	var only: Array = v["only"]
	var groups: Array = []
	for g in _store_groups(here):
		var rids: Array = (g["rids"] as Array).filter(func(r: String) -> bool:
			return (only.is_empty() or only.has(r)) and not (bool(v.get("hide_empty", false))
				and here.capacity_of(r) <= 0 and here.amount_of(r) <= 0))
		if not rids.is_empty():
			groups.append({ "rids": rids, "mods": g["mods"] })
	var bars: VBoxContainer = v["box"]
	var rows: Dictionary = v["rows"]
	var counts: Dictionary = v["counts"]
	var key := str(groups) + here.site_kind()
	if key != String(v["key"]):
		v["key"] = key
		_quick_buttons = _quick_buttons.filter(func(e: Array) -> bool:
			return is_instance_valid(e[0]) and not bars.is_ancestor_of(e[0]))
		for c in bars.get_children():
			bars.remove_child(c)
			c.queue_free()
		rows.clear()
		counts.clear()
		v["caps"] = []
		var top := _hbox(12)
		bars.add_child(top)
		var head := _label(FONT_SMALL, C_ACCENT)
		head.text = String(v["title"])
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(head)
		_card_of(bars).visible = not groups.is_empty()
		for g in groups:
			if g != groups[0]:
				bars.add_child(_soft_line())
			var row := _hbox(12)
			bars.add_child(row)
			var col := _vbox(4)
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(col)
			for rid in g["rids"]:
				var val := _label(FONT_SMALL)
				val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				var pb := ProgressBar.new()
				pb.show_percentage = false
				pb.custom_minimum_size = Vector2(0, 14)
				col.add_child(val)
				col.add_child(pb)
				rows[rid] = [val, pb]
			var btns := _vbox(6)
			btns.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_child(btns)
			var mods: Array = g["mods"]
			for base in mods:
				var b := _plus_button(String(base))
				b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				btns.add_child(b)
				if mods.size() > 1:
					# Grupta iki depo tipi varsa hangi "+" hangisi belli
					# olsun; ad dugme genisliginde satira sarilir.
					var cap := _wrap_label(content.get_module(String(base)).short_name, FONT_SMALL - 4, C_DIM)
					cap.custom_minimum_size.x = b.custom_minimum_size.x
					cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
					cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
					btns.add_child(cap)
					(v["caps"] as Array).append([cap, String(base)])
			for base in mods:
				bars.add_child(_count_line(String(base), counts, content.get_module(String(base)).short_name + "  "))
	# Menude olmayan ve burada da durmayan deponun adet satiri (ve "+"si) yok.
	for base in counts.keys():
		(((counts[base] as Array)[0] as Control).get_parent() as Control).visible = _family_shown(String(base))
	for c in v.get("caps", []):
		(c[0] as Control).visible = _family_in_menu(String(c[1]))
	_refresh_counts(counts, here)
	for rid in rows.keys():
		var r: Array = rows[rid]
		var capv := here.capacity_of(rid)
		var amount := here.amount_of(rid)
		(r[0] as Label).text = "%s  %s / %s · %%%d" % [_res_name(rid), _fmt_short(amount, rid), _fmt_short(capv, rid),
			0 if capv <= 0 else amount * 100 / capv]
		var pb: ProgressBar = r[1]
		pb.max_value = maxi(capv, 1)
		pb.value = amount


## Adet satiri: "×3 · Büyük ×1", yanda yesil "+1 inşaatta".
func _count_line(base: String, counts: Dictionary, prefix := "") -> HFlowContainer:
	var cnt := HFlowContainer.new()
	cnt.add_theme_constant_override("h_separation", 10)
	cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nl := _label(FONT_SMALL - 4, C_DIM)
	var pl := _label(FONT_SMALL - 4, C_OK)
	cnt.add_child(nl)
	cnt.add_child(pl)
	counts[base] = [nl, pl, prefix]
	return cnt


func _refresh_counts(counts: Dictionary, here: Sim) -> void:
	for base in counts.keys():
		var c: Array = counts[base]
		if not (c[0] as Label).is_visible_in_tree():
			continue
		var n := _family_count(String(base), here)
		(c[0] as Label).text = String(c[2]) + String(n["text"])
		(c[1] as Label).text = "+%d inşaatta" % n["pending"]
		(c[1] as Label).visible = int(n["pending"]) > 0


## Depo sayfasinin gruplari: [{ "rids": [kaynak...], "mods": [taban depo...] }].
## Her kaynak, onu tutan en dar (en az cesit tutan) depoya baglanir; ayni
## depoya baglananlar bir grup olur. Bilesenler en ustte. Hicbir kaynagin en
## dar deposu olmayan depo ilk kaynaginin grubuna eklenir.
func _store_groups(here: Sim) -> Array:
	var kind := here.site_kind()
	var stores: Array = []
	for mid in content.module_order:
		var d := content.get_module(mid)
		if d.category == "storage" and d.tier == 1 and d.allowed_at(kind) and not _rock_hides(mid, here):
			stores.append(mid)
	var groups: Array = []
	var of_mod := {}
	var order: Array = []
	order.append_array(Sim.COMPONENTS)
	for rid in content.resource_order:
		if not order.has(rid):
			order.append(rid)
	var of_rid := {}
	for rid in order:
		if _rock_hides_rid(rid, here):
			continue
		var best := ""
		for mid in stores:
			var d := content.get_module(mid)
			if d.storage.has(rid) and (best == "" or d.storage.size() < content.get_module(best).storage.size()):
				best = mid
		if best == "" and here.capacity_of(rid) <= 0 and here.amount_of(rid) <= 0:
			continue
		if best != "" and of_mod.has(best):
			(groups[of_mod[best]]["rids"] as Array).append(rid)
			of_rid[rid] = of_mod[best]
			continue
		groups.append({ "rids": [rid], "mods": [] if best == "" else [best] })
		if best != "":
			of_mod[best] = groups.size() - 1
		of_rid[rid] = groups.size() - 1
	for mid in stores:
		if of_mod.has(mid):
			continue
		var d := content.get_module(mid)
		for rid in order:
			if d.storage.has(rid) and of_rid.has(rid):
				(groups[of_rid[rid]]["mods"] as Array).append(mid)
				of_mod[mid] = of_rid[rid]
				break
	return groups


## Asteroit istasyonunun Safak'ta bekleyen bilesen kapsulu; yoksa "".
func _comp_wait_text(here: Sim) -> String:
	if here.comp_wait.is_empty():
		return ""
	var short: Array[String] = []
	for rid in Sim.COMPONENTS:
		var need := int(here.comp_wait.get(rid, 0))
		var have := sim.amount_of(rid)
		if need > have:
			short.append("%s%s/%s" % [BLOCK_SYMBOLS.get(rid, _res_abbr(rid)), _short(have), _short(need)])
	return "%s Şafak'ta bileşen yok: %s ›" % [SYM_WAIT, " ".join(short)]


## Asteroit istasyonunun Safak'ta bekleyen yakit/gaz kapsulu; yoksa "".
func _fluid_wait_text(here: Sim) -> String:
	if here.fluid_wait.is_empty():
		return ""
	var parts: Array[String] = []
	for rid in Sim.FLUIDS:
		if here.fluid_wait.has(rid):
			parts.append("%s %s" % [_res_abbr(rid), _fmt_short(int(here.fluid_wait[rid]), rid)])
	return "%s Şafak'ta yakıt yok: %s ›" % [SYM_WAIT, " ".join(parts)]


const CASH_LABELS := {
	"order": "Diğer siparişler", "order_water": "Su siparişi", "order_comp": "Bileşen siparişi",
	"order_fuel": "Yakıt siparişi", "invest": "Yatırım", "license": "Lisans",
	"freight": "Diğer taşıma", "freight_water": "Su taşıması", "freight_comp": "Bileşen taşıması",
	"freight_fuel": "Yakıt taşıması",
	"institute": "Enstitü ve araştırma", "research": "Enstitü ve araştırma", "refund": "Kargo iadesi", "contract": "Gemi kiralama",
	"hire": "İşe alım", "interest": "Faiz", "wages": "Maaşlar",
}


func _cash_label(cat: String) -> String:
	if cat == "sale:energy":
		return "Satış: Enerji"
	if cat.begins_with("sale:"):
		var id := cat.substr(5)
		var d := content.get_module(id)
		if d != null:
			return "Satış: " + d.short_name
		return "Satış: " + _res_name(id)
	return String(CASH_LABELS.get(cat, cat))


## Eski kayitlarin "research" kalemi enstituyle tek kalemde.
func _fold_ledger(t: Dictionary) -> Dictionary:
	if t.has("research"):
		t["institute"] = int(t.get("institute", 0)) + int(t["research"])
		t.erase("research")
	return t


## Kasa penceresinin icerigi; yalnizca bakiye ya da defter degisince kurulur.
func _refresh_cash() -> void:
	var w := sim
	var today := _fold_ledger(w.ledger_totals(1))
	var week := _fold_ledger(w.ledger_totals())
	var hauled_today := w.haul_totals(1)
	var hauled := w.haul_totals()
	var key := "%d|%d|%s|%s|%s" % [w.credits, w.ledger_day, str(week), str(today), str(hauled)]
	if key == _cash_key:
		return
	_cash_key = key
	var net_week := 0
	for v in week.values():
		net_week += int(v)
	_cash_balance.text = "%s ₢ · 7 gün %s ₢ %s" % [_short(w.credits), _signed(net_week),
		SYM_OK if net_week >= 0 else SYM_WARN]
	if w.credits < 0:
		_cash_balance.add_theme_color_override("font_color", C_WARN)
	else:
		_cash_balance.remove_theme_color_override("font_color")
	_cash_line.text = _credit_line_text()
	var fixed: Array[String] = []
	var wages := w.wages_per_day()
	if wages > 0:
		fixed.append("maaşlar %s ₢" % _short(wages))
	var interest := w.interest_per_day()
	if interest > 0:
		fixed.append("faiz ~%s ₢" % _short(interest))
	if w.institute_level > 0 and w.institute_budget > 0:
		fixed.append("araştırma %s ₢" % _short(mini(w.institute_budget, w.institute_max_budget()) * 24))
	_cash_fixed.text = "Günlük sabit giderler: " + ("yok" if fixed.is_empty() else " · ".join(fixed))
	for c in _cash_grid.get_children():
		_cash_grid.remove_child(c)
		c.queue_free()
	var cats := week.keys()
	for k in today.keys():
		if not cats.has(k):
			cats.append(k)
	var incomes: Array = cats.filter(func(k: String) -> bool: return int(week.get(k, 0)) > 0)
	var costs: Array = cats.filter(func(k: String) -> bool: return int(week.get(k, 0)) <= 0)
	incomes.sort_custom(func(a: String, b: String) -> bool: return int(week[a]) > int(week[b]))
	costs.sort_custom(func(a: String, b: String) -> bool: return int(week.get(a, 0)) < int(week.get(b, 0)))
	_cash_row("", "Bugün", "Son 7 gün", C_DIM)
	var in_t := [0, 0]
	var out_t := [0, 0]
	_cash_row("Gelir", "", "", C_OK)
	for k in incomes:
		_cash_row("  " + _cash_label(k), _short(int(today.get(k, 0))), _short(int(week[k])), Color(0.91, 0.93, 0.96))
		in_t[0] += int(today.get(k, 0))
		in_t[1] += int(week[k])
	if incomes.is_empty():
		_cash_row("  henüz yok", "", "", C_DIM)
	_cash_row("Gider", "", "", C_WARN)
	for k in costs:
		_cash_row("  " + _cash_label(k), _short(-int(today.get(k, 0))), _short(-int(week.get(k, 0))), Color(0.91, 0.93, 0.96))
		# Tasima kaleminin altinda kac sefer ve kac kilo: bedelin neye gittigi.
		if int(hauled.get(k, 0)) > 0:
			_cash_row("      sefer · yük", _haul_text(hauled_today, k), _haul_text(hauled, k), C_DIM)
		out_t[0] -= int(today.get(k, 0))
		out_t[1] -= int(week.get(k, 0))
	if costs.is_empty():
		_cash_row("  henüz yok", "", "", C_DIM)
	_cash_row("Toplam gelir", _short(in_t[0]), _short(in_t[1]), C_OK)
	_cash_row("Toplam gider", _short(out_t[0]), _short(out_t[1]), C_WARN)
	var net0: int = in_t[0] - out_t[0]
	var net1: int = in_t[1] - out_t[1]
	_cash_row("Net", _signed(net0), _signed(net1), C_OK if net1 >= 0 else C_WARN)
	var days: Array[String] = []
	for i in range(w.ledger.size() - 1, -1, -1):
		var n := 0
		for v in (w.ledger[i] as Dictionary).values():
			n += int(v)
		days.append("%s %s" % ["bugün" if i == 0 else "T+%d" % (w.ledger_day - i), _signed(n)])
	_cash_days.text = "Günlük net: " + " · ".join(days)


## Tasima sayaci hucresi: "3 · 900 kg"; sefer yoksa bos.
func _haul_text(t: Dictionary, cat: String) -> String:
	var n := int(t.get(cat, 0))
	if n <= 0:
		return ""
	return "%d · %s" % [n, _kg(int(t.get(cat + ":kg", 0)) * 1000)]


## Kasa "?" aciklamasi (o anki degerlerle).
func _cash_help() -> String:
	var t := "Bakiye ve son 7 günün net kazancı (gelir − gider).\n\nHarcanabilir: %s ₢ (bakiye + kullanılmamış kredi)." % _short(sim.spendable())
	var line := _credit_line_text()
	if line != "":
		t += "\n" + line + ".\nEksi bakiye borçtur; faizi her gün ödenir."
	return t


func _signed(v: int) -> String:
	return ("+" if v > 0 else "") + _short(v)


func _cash_row(name: String, a: String, b: String, color: Color) -> void:
	var k := _label(FONT_SMALL, color)
	k.text = name
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cash_grid.add_child(k)
	for t in [a, b]:
		var v := _label(FONT_SMALL, color)
		v.text = t
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_cash_grid.add_child(v)


## Yuvarlak durum dugmeciği: yesil tamam, kirmizi eksik.
func _dot_button(cb: Callable) -> Button:
	var b := Button.new()
	b.text = "●"
	b.custom_minimum_size = Vector2(TOUCH_HEIGHT - 8, TOUCH_HEIGHT - 8)
	b.add_theme_font_size_override("font_size", FONT_TITLE)
	b.pressed.connect(cb)
	return b


func _set_dot(b: Button, ok: bool) -> void:
	var c := C_OK if ok else C_DOT_BAD
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, c)
	b.tooltip_text = "Yapı taşları depoda ya da yolda" if ok else "Eksik yapı taşı var — dokun, listeyi gör"


## Suren insaat: is havuzunun ilk isi; yoksa sirada ilk bekleyen.
func _refresh_build_box() -> void:
	var q := st().build_queue()
	var robots := st().robots_queued
	_build_box.visible = (not q.is_empty() or robots > 0) and not design
	if q.is_empty():
		if robots > 0:
			var rwarn := "" if st().shortfall().is_empty() else "  ●"
			_build_box.text = "%s Robot ×%d %s malzeme%s" % [SYM_BUILD, robots, SYM_WAIT, rwarn]
			_build_box.add_theme_color_override("font_color", C_WARN if rwarn != "" else Color(0.91, 0.93, 0.96))
		if _builds.visible:
			_refresh_builds()
		return
	var cur: Sim.StationModule = q[0]
	for m in q:
		if m.state == Sim.ModuleState.BUILDING:
			cur = m
			break
	var d := content.get_module(cur.def_id)
	var what := "%%%d" % _pct(cur.build_progress, d.build_work) if cur.state == Sim.ModuleState.BUILDING \
		else SYM_WAIT + " malzeme"
	var more := "" if q.size() < 2 else " · +%d" % (q.size() - 1)
	var warn := "" if st().shortfall().is_empty() else "  ●"
	_build_box.text = "⚒ %s %s%s%s" % [d.short_name, what, more, warn]
	_build_box.add_theme_color_override("font_color", C_WARN if warn != "" else Color(0.91, 0.93, 0.96))
	if _builds.visible:
		_refresh_builds()


func _open_builds() -> void:
	if design:
		return
	_builds_key = ""
	_builds_show_total = false
	_builds_open_row = 0
	_builds_tab = 0
	_builds.visible = true
	_refresh_builds()


## Insaat penceresini bakim sekmesinde acar (Isgucu satiri, uyari rozeti).
func _open_maint() -> void:
	_open_builds()
	if _builds.visible:
		_set_builds_tab(1)


func _close_builds() -> void:
	if _builds != null:
		_builds.visible = false


func _set_builds_tab(i: int) -> void:
	_builds_tab = i
	_builds_key = ""
	_refresh_builds()


func _toggle_builds_total() -> void:
	_builds_show_total = not _builds_show_total
	_builds_key = ""
	_refresh_builds()


func _toggle_build_row(module_id: int) -> void:
	_builds_open_row = 0 if _builds_open_row == module_id else module_id
	_builds_key = ""
	_refresh_builds()


func _move_build(module_id: int, to: int) -> void:
	_do(_at({ "type": "build_priority", "module": module_id, "to": to }))
	_builds_key = ""
	_refresh_builds()


func _order_from_builds() -> void:
	_on_order_pressed()
	_builds_key = ""
	_refresh_builds()


func _refresh_builds() -> void:
	var here := st()
	_refresh_work_views()
	for i in _builds_tabs.size():
		_builds_tabs[i].set_pressed_no_signal(i == _builds_tab)
	_builds_tabs[1].text = "Bakım " + _share_text(mini(here.maint_need_pm(), Sim.MAINT_SHARE_MAX))
	_builds_supply.visible = _builds_tab == 0
	if _builds_tab == 1:
		_builds_detail.visible = false
		_refresh_maint(here)
		return
	var q := here.build_queue()
	var needs := here.build_needs()
	var short := here.shortfall()
	var rows: Array[String] = []
	for m in q:
		rows.append("%d:%d" % [m.id, m.state])
	var key := "b|%s|%s|%s|%s|%d|%s|%d|%d" % [",".join(rows) + "|r%d" % here.robots_queued, str(needs), str(short), _builds_show_total,
		_builds_open_row, here.site_kind(), here.orders.size(), sim.target_altitude] + "|%d" % here.get_instance_id()
	for f in _builds_live.values():
		f.call()
	if key == _builds_key:
		return
	_builds_key = key
	_builds_title.text = "İnşaat sırası · %s" % _station_name(_focus)
	var ok := short.is_empty()
	_set_dot(_builds_dot, ok)
	_builds_summary.text = _builds_summary_text(here, q, needs, short)
	_builds_detail.visible = _builds_show_total
	if _builds_show_total:
		var pending := here.pending_bill()
		var lines: Array[String] = ["Sıranın toplam faturası: %s" % ("—" if pending.is_empty() else _items_text(pending))]
		if not ok:
			lines.append("Eksik: %s" % _items_text(short))
		var earth := here.site_kind() == "leo"
		var plan: Array = _plan_block_orders() if earth else []
		var sid := _block_supplier()
		var cost := _plan_cost(plan, sid)
		_builds_order.visible = earth and not ok
		_builds_order.disabled = plan.is_empty() or cost > sim.spendable()
		_builds_order.text = "Sipariş ver" if plan.is_empty() else "Sipariş ver · %s · %s" % [
			_trips_text(plan.size(), sid), _money_short(cost)]
		if not earth and not ok:
			lines.append("Yapı taşları Şafak'tan kapsülle gelir." if here.is_power()
				else "Asteroite yapı taşını tanker ya da iş gemisi götürür.")
		elif earth and not ok and plan.is_empty():
			lines.append("Sipariş verilemiyor: depoda yer yok.")
		elif earth and not ok and cost > sim.spendable():
			lines.append("Sipariş verilemiyor: kredi yetmiyor.")
		_fill_builds_bill(here.blocks_breakdown(_plan_items(plan), plan.size()) if not plan.is_empty() else {}, sid)
		_builds_detail_text.text = "\n".join(lines)
	# Degismeyen satirlar oldugu gibi kalir: bir siparis butun listeyi kurmaz.
	var old := _builds_rows
	_builds_rows = {}
	for m in q:
		var rk := _build_row_key(m, q, needs)
		if old.has(m.id) and old[m.id][0] == rk and is_instance_valid(old[m.id][1]) \
				and (old[m.id][1] as Node).get_parent() == _builds_list:
			_builds_rows[m.id] = old[m.id]
			_builds_list.remove_child(old[m.id][1])
		else:
			_builds_rows[m.id] = [rk, null]
			_builds_live.erase(m.id)
	for id in _builds_live.keys():
		if not _builds_rows.has(id):
			_builds_live.erase(id)
	_clear(_builds_list)
	if here.robots_queued > 0:
		# Robot siparisi sıranin en onunde (sim._step_builds).
		var rn: Dictionary = needs.get("robot", {})
		var miss: Dictionary = rn.get("missing", {})
		var coming: Dictionary = rn.get("coming", {})
		var rl := _label(FONT_SMALL, C_WARN if not miss.is_empty() else C_TEXT)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.text = "%s Robot ×%d · %s" % [SYM_ROBOT, here.robots_queued,
			"● eksik " + _blocks_short(miss) if not miss.is_empty()
			else ("%s yolda" % SYM_SHIP if not coming.is_empty() else SYM_OK + " depoda")]
		rl.tooltip_text = "Robotlar sıradaki modüllerden önce üretilir."
		rl.mouse_filter = Control.MOUSE_FILTER_PASS
		_builds_list.add_child(rl)
	if q.is_empty() and here.robots_queued == 0:
		var l := _label(FONT_SMALL, C_DIM)
		l.text = "Sırada inşaat yok."
		_builds_list.add_child(l)
	for i in q.size():
		var kept: Array = _builds_rows[q[i].id]
		if kept[1] != null:
			_builds_list.add_child(kept[1])
			continue
		_card(_builds_list).add_child(_build_row(q[i], i, q.size(), needs))
		kept[1] = _builds_list.get_child(-1)


var _builds_rows: Dictionary = {}     ## modul -> [satirin ozeti, listedeki kart]
var _builds_live: Dictionary = {}     ## modul -> suren insaatin satirini tazeler


func _build_row_key(m: Sim.StationModule, q: Array, needs: Dictionary) -> String:
	return "%d|%d|%d|%d|%s|%s|%s|%d|%d" % [st().get_instance_id(), q.find(m), q.size(), m.state,
		str(needs.get(m.id, {})), str(m.staged), _builds_open_row == m.id, sim.target_altitude,
		int(get_viewport().get_visible_rect().size.x)]


## Siparis dokumu tablosu: baslik + kalem basina bir satir + toplam.
## b: Sim.blocks_breakdown sonucu; bossa tablo gizlenir.
func _fill_builds_bill(b: Dictionary, supplier_id: String) -> void:
	_clear(_builds_bill)
	_builds_bill.visible = not b.is_empty()
	if b.is_empty():
		return
	var cells: Array = [["", "adet", "kg", "mal ₢", "taşıma ₢", C_DIM]]
	for row in b["rows"]:
		var rid := String(row["rid"])
		cells.append(["%s %s" % [BLOCK_SYMBOLS.get(rid, ""), _res_name(rid)], _short(int(row["amount"])),
			_exact(int(row["kg"])), _short(int(row["goods"])), _short(int(row["freight"])), C_TEXT])
	cells.append(["%s · %s" % [_trips_text(int(b["trips"]), supplier_id), _money_short(int(b["total"]))], "",
		_exact(int(b["kg"])), _short(int(b["goods"])), _short(int(b["freight"])), C_TEXT])
	for line in cells:
		for i in 5:
			var l := _label(FONT_SMALL, line[5])
			l.text = String(line[i])
			if i == 0:
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			else:
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_builds_bill.add_child(l)


## Insaat sirasinin ilk satiri: sira bos / eksik var (kim ismarlar) / yapi
## taslari yolda / hepsi depoda.
func _builds_summary_text(here: Sim, q: Array, needs: Dictionary, short: Dictionary) -> String:
	if q.is_empty() and here.robots_queued == 0:
		return "Sırada inşaat yok"
	var coming := 0
	for k in needs:
		if not ((needs[k] as Dictionary).get("coming", {}) as Dictionary).is_empty():
			coming += 1
	var way := " · ➶ %d inşaatın taşı yolda" % coming if coming > 0 else ""
	if not short.is_empty():
		var head := "Eksik %s" % _blocks_short(short)
		if here.site_kind() != "leo":
			return head + (" · Şafak'tan kapsülle gelecek" if here.is_power() else " · tankerle gelmeli") + way
		if here.auto_comp_buy:
			return head + " · otomatik ısmarlanacak" + way
		var b: Dictionary = here.blocks_breakdown(short)
		if b.is_empty():
			return head + way
		return head + " · %s · ~%s · sipariş ver (●'ye dokun)" % [
			_trips_text(int(b["trips"]), String(b["supplier"])), _money_short(int(b["total"]))] + way
	if coming > 0:
		return "➶ Yapı taşları yolda · %d inşaat bekliyor" % coming
	return "Yapı taşları depoda %s" % SYM_OK


## Binde pay, yuzde olarak: "%12", kucukse "%0,4".
func _share_text(pm: float) -> String:
	if pm <= 0.0:
		return "%0"
	return "%" + (str(roundi(pm / 10.0)) if pm >= 100.0 else ("%.1f" % maxf(pm / 10.0, 0.1)).replace(".", ","))


## Bakim sekmesi (docs/12 §5): is gucunun ne kadari bakima kilitli ve yuk hangi
## modullerden geliyor (cok yukten aza).
func _refresh_maint(here: Sim) -> void:
	var split := here.staff_split()
	var need := here.maint_need_pm()
	var count := {}
	for m in here.modules:
		if m.is_built() and content.get_module(m.def_id).maint_interval > 0:
			count[m.def_id] = int(count.get(m.def_id, 0)) + 1
	var key := "m|%d|%s|%d|%d|%s|%s" % [here.get_instance_id(), str(count), need, here.maint_load, str(split["maint"]), str(split["build"])]
	if key == _builds_key:
		return
	_builds_key = key
	_builds_rows = {}
	_builds_live = {}
	_builds_title.text = "Bakım · %s" % _station_name(_focus)
	_clear(_builds_list)
	var late := need > Sim.MAINT_SHARE_MAX
	var head := _label(FONT_BASE, C_WARN if late else C_TEXT)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.text = "Bakıma kilitli iş gücü: %s" % _share_text(mini(need, Sim.MAINT_SHARE_MAX))
	_builds_list.add_child(_with_help(head, "Bakım",
		"Her modül istasyonun bakım yükünü artırır. Bu yük iş gücünün bir payını sürekli meşgul eder; inşaat, bilim ve gözlem kalanla yapılır.\n"
		+ "Pay, modül eklenince ya da sökülünce ve iş gücü değişince yenilenir. Robot ve insan ekledikçe küçülür.\n"
		+ "Bakım en çok %%%d alır: yetişmezse modüller bozulmaz ama inşaat ve bilim çok yavaşlar." % (Sim.MAINT_SHARE_MAX / 10)))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	bar.max_value = 1000
	bar.value = mini(need, 1000)
	_builds_list.add_child(bar)
	var who := _label(FONT_SMALL, C_DIM)
	who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	who.text = "Bakımda: %s" % _who_text(split["maint"])
	if late:
		who.text += "\n%s Bakım yetişmiyor: robot ya da ekip ekle." % SYM_WARN
	_builds_list.add_child(who)
	var ids: Array = count.keys()
	var total := func(id: String) -> int: return here.maint_of(id) * int(count[id])
	ids.sort_custom(func(x: String, y: String) -> bool:
		var tx: int = total.call(x)
		var ty: int = total.call(y)
		return tx > ty or (tx == ty and x < y))
	for id in ids:
		var row := _hbox(8)
		var l := _label(FONT_SMALL)
		l.text = "%s %s ×%d" % [_module_symbol(id), content.get_module(id).display_name, int(count[id])]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		row.add_child(l)
		var r := _label(FONT_SMALL, C_DIM)
		r.text = _share_text(float(need) * int(total.call(id)) / maxi(here.maint_load, 1))
		row.add_child(r)
		_builds_list.add_child(row)


func _build_row(m: Sim.StationModule, i: int, total: int, needs: Dictionary) -> Control:
	var d := content.get_module(m.def_id)
	var row := _vbox(4)
	var line := _hbox(8)
	row.add_child(line)
	var need: Dictionary = needs.get(m.id, {})
	var missing: Dictionary = need.get("missing", {})
	var coming: Dictionary = need.get("coming", {})
	var dot := _dot_button(_toggle_build_row.bind(m.id))
	_set_dot(dot, missing.is_empty())
	dot.disabled = missing.is_empty()
	line.add_child(dot)
	var text := _label(FONT_SMALL)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var state := ""
	var tip := ""
	if m.state == Sim.ModuleState.BUILDING:
		state = "%s %%%d · %s" % [SYM_BUILD, _pct(m.build_progress, d.build_work),
			_eta_text(d.build_work - m.build_progress, d.complex)]
		tip = "İnşa ediliyor"
	elif not missing.is_empty():
		state = "● eksik " + _blocks_short(missing)
		tip = "Eksik yapı taşı: %s" % _items_text(missing)
	elif not coming.is_empty():
		state = SYM_SHIP + " yolda"
		tip = "Yapı taşı yolda: %s" % _items_text(coming)
	else:
		state = SYM_WAIT + " sırada"
		tip = "Malzeme hazır; önündeki modüller bekleniyor."
	if m.state == Sim.ModuleState.AWAITING:
		var left := _queue_value(m)
		if left > 0:
			state += " · ~%s" % _money_short(left)
			tip += "\nAlınacak malzemenin bugünkü fiyatı ~%s ₢" % _short(left)
	var head := "%d. %s %s\n" % [i + 1, _module_symbol(m.def_id), d.display_name]
	text.text = head + state
	text.tooltip_text = tip
	var fill := _fill_label(text, func() -> float:
		return 0.0 if d.build_work <= 0 else clampf(float(m.build_progress) / d.build_work, 0.0, 1.0))
	if m.state == Sim.ModuleState.BUILDING:
		_builds_live[m.id] = func() -> void:
			var now := head + "%s %%%d · %s" % [SYM_BUILD, _pct(m.build_progress, d.build_work),
				_eta_text(d.build_work - m.build_progress, d.complex)]
			if is_instance_valid(text) and text.text != now:
				text.text = now
				fill.queue_redraw()
	text.mouse_filter = Control.MOUSE_FILTER_PASS
	line.add_child(text)
	var small := Vector2(TOUCH_HEIGHT - 8, TOUCH_HEIGHT - 8)
	# Dar ekranda (buyuk yazi) sira dugmeleri metnin altina iner.
	var moves := line
	if get_viewport().get_visible_rect().size.x < NARROW_WIDTH:
		moves = _hbox(8)
		moves.alignment = BoxContainer.ALIGNMENT_END
		row.add_child(moves)
	var top := _button("⇈", _move_build.bind(m.id, 0), small)
	top.tooltip_text = "En öne al"
	top.disabled = i == 0
	moves.add_child(top)
	var up := _button("▲", _move_build.bind(m.id, i - 1), small)
	up.tooltip_text = "Yukarı"
	up.disabled = i == 0
	moves.add_child(up)
	var down := _button("▼", _move_build.bind(m.id, i + 1), small)
	down.tooltip_text = "Aşağı"
	down.disabled = i == total - 1
	moves.add_child(down)
	var cancel := _button("×", _ask_cancel_build.bind(m.id), small)
	cancel.tooltip_text = "İnşaatı kaldır (yapı taşları depoya döner)"
	cancel.add_theme_color_override("font_color", Color(1.0, 0.62, 0.56))
	cancel.add_theme_font_size_override("font_size", FONT_TITLE)
	moves.add_child(cancel)
	if _builds_open_row == m.id and not missing.is_empty():
		var detail := _label(FONT_SMALL, C_WARN)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.text = "Eksik: %s" % _items_text(missing) + (
			"\nYolda: %s" % _items_text(coming) if not coming.is_empty() else "")
		row.add_child(detail)
	return row


## Bekleyen modulun henuz alana tasinmamis yapi taslarinin bugunku fiyati.
func _queue_value(m: Sim.StationModule) -> int:
	return st().blocks_value(m.bill_left(content.get_module(m.def_id).cost))


## x'e basilinca onay sorar; yapi taslarinin depoya donecegini soyler.
func _ask_cancel_build(module_id: int) -> void:
	var m := st().get_module(module_id)
	if m == null:
		return
	var d := content.get_module(m.def_id)
	var back := "Ödenmiş yapı taşları depoya döner." if m.is_paid() else \
		("Alana taşınmış yapı taşları (%s) depoya döner." % _items_text(m.staged) if not m.staged.is_empty() else "Henüz yapı taşı harcanmadı.")
	var freed := st().blocks_value(st().shortfall_freed(module_id))
	if freed > 0:
		back += " Bunun için alınacak ~%s ₢'lik yapı taşı alınmaz." % _short(freed)
	var leaves := st().remove_filler(module_id)
	if leaves != "":
		back += " Ona bağlı modüller var: yerine %s kurulur." % content.get_module(leaves).display_name.to_lower()
	_ask("%s kaldırılsın mı?" % d.short_name, "Yapı taşları depoya döner." if m.is_paid() or not m.staged.is_empty() else "Henüz yapı taşı harcanmadı.",
		"Kaldır", _cancel_build.bind(module_id), back + " Depoda yer yoksa sığmayan kısım kaybolur.")


## Insaat sirasindan modulu kaldirir: alana tasinmis ya da odenmis yapi
## taslari depoya doner. Ussu bolecekse (ustune baska modul bagli) yerine
## dolgu parca (omurga, koridor) kurulur; dolgu parcanin kendisi kaldirilamaz.
func _cancel_build(module_id: int) -> void:
	var m := st().get_module(module_id)
	if m == null:
		return
	var name := content.get_module(m.def_id).display_name
	if _do(_at({ "type": "remove", "module": module_id })):
		_toast_msg("%s inşaat sırasından kaldırıldı" % name)
		_builds_key = ""
		_layout_key = ""
		_refresh_builds()
		return
	_toast_remove_error(st().remove_error(module_id), "Kaldırılamaz", "kaldır")


# ------------------------------------------------------------ baslik listesi ---
# Ust kutunun basligi (istasyon ya da gemi adi) dokununca acilir: butun
# istasyonlar ve gemiler. Birine dokunmak onun ekranina gecer.

func _refresh_title() -> void:
	if _title == null:
		return
	var name := _station_name(_focus)
	var icon := "base" if _focus == 0 else "outpost"
	if _ship_open != 0:
		var sh := sim.get_ship(_ship_open)
		if sh != null:
			name = _ship_label(sh)
			icon = Icons.ship(sh.def_id)
	_title.text = name + " ▾"
	_title.icon = Icons.tex(icon)


## Gemi adi listede ve baslikta: "Tanker #3", "Çekirdek #2" ("Gemisi" yazilmaz).
func _ship_label(sh: Sim.Ship) -> String:
	return "%s #%d" % [sim.ship_def(sh).short_name.replace(" Gemisi", ""), sh.id]


func _build_pick_menu() -> void:
	_pick_menu = _menu_panel()
	_menu_shade.add_child(_pick_menu)
	_pick_scroll = ScrollContainer.new()
	_pick_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_pick_menu.add_child(_pick_scroll)
	_pick_box = _vbox(6)
	_pick_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m := _margin(_pick_box, 12, 12)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pick_scroll.add_child(m)


func _toggle_pick_menu() -> void:
	if _pick_menu.visible:
		_close_pick_menu()
		return
	if design or _sd_slip != 0:
		return
	_close_group_menu()
	_close_speed_menu()
	_clear(_pick_box)
	var head := _label(FONT_SMALL, C_DIM)
	head.text = "İstasyonlar"
	_pick_box.add_child(head)
	var ids: Array[int] = [0]
	for o in sim.outposts:
		ids.append(o.station_id)
	for id in ids:
		var b := _pick_item(_station_name(id), _pick_station.bind(id), "base" if id == 0 else "outpost")
		b.set_pressed_no_signal(_ship_open == 0 and _focus == id)
		_pick_box.add_child(b)
	var head2 := _label(FONT_SMALL, C_DIM)
	head2.text = "Gemiler"
	_pick_box.add_child(head2)
	for sh in sim.ships:
		var sd := sim.ship_def(sh)
		var b := _pick_item(_ship_label(sh), _pick_ship.bind(sh.id), Icons.ship(sh.def_id))
		b.tooltip_text = "%s · %s" % [sd.display_name, _ship_where(sh)]
		b.set_pressed_no_signal(_ship_open == sh.id)
		_pick_box.add_child(b)
	if sim.ships.is_empty():
		var none := _label(FONT_SMALL, C_DIM)
		none.text = "Henüz gemi yok — gemi kızakta inşa edilir."
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_pick_box.add_child(none)
	_pick_menu.visible = true
	_menu_shade.visible = true
	_ui.move_child(_menu_shade, -1)
	_place_pick_menu()


## Listeyi basligin altina koyar; ekrana sigmazsa icinde kaydirilir.
func _place_pick_menu() -> void:
	var screen := _ui.get_rect().size
	var tr := _title.get_global_rect()
	var y := tr.end.y + 8.0
	var need := (_pick_box.get_parent() as Control).get_combined_minimum_size().y
	_pick_scroll.custom_minimum_size = Vector2(0, minf(need, maxf(160.0, screen.y - y - 24.0)))
	_pick_menu.reset_size()
	var w := _pick_menu.get_combined_minimum_size().x
	_pick_menu.position = Vector2(clampf(tr.position.x - 12.0, 16.0, maxf(16.0, screen.x - w - 16.0)), y)


func _pick_item(text: String, cb: Callable, icon := "") -> Button:
	var b := _button(text, cb)
	b.toggle_mode = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", FONT_SMALL)
	if icon != "":
		b.icon = Icons.tex(icon)
		b.add_theme_constant_override("icon_max_width", FONT_SMALL + 8)
		b.add_theme_constant_override("h_separation", 12)
	return b


func _close_pick_menu() -> void:
	if _pick_menu == null or not _pick_menu.visible:
		return
	_pick_menu.visible = false
	_menu_shade.visible = false


func _pick_station(id: int) -> void:
	_close_pick_menu()
	if _ship_open != 0:
		_close_ship()
	_set_focus(id)


func _pick_ship(ship_id: int) -> void:
	_close_pick_menu()
	_open_ship(ship_id)


## Listede geminin kisa yeri: "→ Çapa-1", "kızakta", "Şafak limanında".
func _ship_where(sh: Sim.Ship) -> String:
	if sh.slipway != 0:
		match sh.state:
			Sim.ShipState.AWAITING:
				return "kızakta, malzeme bekliyor"
			Sim.ShipState.BUILDING:
				return "kızakta, %%%d" % _pct(sh.progress, sim.ship_work(sh))
		return "kızakta, hazır"
	if sh.state == Sim.ShipState.TRANSIT:
		return "yolda → " + _dest_name(sh)
	if sh.at < 0:
		return _dest_name(sh)
	if sh.state == Sim.ShipState.BERTHED:
		return "%s limanında" % _station_name(sh.at)
	return "%s yörüngesinde" % _station_name(sh.at)


# ------------------------------------------------------------- gemi ekrani ---
# Kamera gemiye kilitli: gemi hareket ettikce kamera onunla gider, oyuncu
# surukleyerek gemiye bakis acisini degistirir. Limanda ya da kizaktaysa
# istasyon da gorunur (yanasma ve ayrilma manevrasi dahil); yoldaysa gemi bos
# uzayda, yaninda kayan tozla. Parcaya dokununca bilgisi ve o parcaya ait
# secenekler (istasyondaki modul denetcisi gibi) alttaki panelde.

## Parca grubu -> gemi ekraninda o parcada gorunen dugmeler (_ship_lines "tag").
const SHIP_PART_TAGS := {
	"structure": [], "propulsion": ["fuel"], "storage": ["cargo", "route"],
	"crew": ["crew"], "tool": ["science", "arm"], "power": [],
}
## Genel bakista gosterilmeyen (kalabalik) dugmeler: parcasina dokununca gorunur.
const SHIP_DETAIL_TAGS := ["cargo"]


func _build_ship_screen_bar() -> Control:
	_ship_panel = _panel()
	_ship_panel.visible = false
	var vb := _vbox(8)
	_ship_panel.add_child(_margin(vb, 20, 14))
	_ship_panel_title = _label(FONT_BASE)
	_ship_panel_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_ship_panel_title)
	_ship_panel_text = _label(FONT_SMALL, C_DIM)
	_ship_panel_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_ship_panel_text)
	_ship_panel_acts = _flow()
	vb.add_child(_ship_panel_acts)
	var row := _hbox(10)
	vb.add_child(row)
	_ship_back = _button("◂ İstasyon", _close_ship)
	row.add_child(_ship_back)
	_ship_whole = _button("◂ Gemi", _ship_select_part.bind(-1))
	_ship_whole.tooltip_text = "Parça seçimini kaldır: geminin genel durumu"
	row.add_child(_ship_whole)
	var map_b := _button("Harita ▸", _ship_to_map)
	map_b.tooltip_text = "Gemiyi delta-v haritasında göster"
	row.add_child(map_b)
	return _ship_panel


func _open_ship(ship_id: int) -> void:
	var sh := sim.get_ship(ship_id)
	if sh == null or design:
		return
	if _sd_slip != 0:
		_close_ship_designer()
	_close_map()
	_close_science()
	_close_logistics()
	_close_builds()
	_close_info()
	_close_stalled()
	_close_inspector()
	_close_pick_menu()
	var same := _ship_open == ship_id
	_ship_open = ship_id
	if not same:
		_ship_part = -1
		_ship_fit = 3
		_ship_was_space = false
	_ship_panel_sig = ""
	_view_bar.visible = false
	_ship_panel.visible = true
	_station_body.visible = false
	_details_button.visible = false
	_ship_line.visible = true
	_ship_info.visible = true
	_sync_head_credits()
	_ship_info_sig = ""
	view.enter_ship_mode()
	_refresh_title()
	_wake_view()    # harita ya da pencereden gelindiyse sahne once yetissin
	_ship_sync()
	_refresh_ship_panel()


func _close_ship() -> void:
	if _ship_open == 0:
		return
	_ship_open = 0
	_ship_part = -1
	_ship_panel.visible = false
	_view_bar.visible = true
	_station_body.visible = true
	_details_button.visible = true
	_ship_line.visible = false
	_ship_info.visible = false
	_sync_head_credits()
	view.exit_ship_mode()
	_refresh_title()
	_ship_back.text = "◂ İstasyon"
	_refresh()


func _ship_to_map() -> void:
	var id := _ship_open
	_close_ship()
	_show_ship(id)


func _on_ship_part_tapped(index: int) -> void:
	if _sd_slip != 0:
		_sd_select_part(-1 if index == _sd_part else index)
		return
	if _ship_open == 0:
		return
	_ship_select_part(-1 if index == _ship_part else index)


func _ship_select_part(index: int) -> void:
	_ship_part = index
	_ship_panel_sig = ""
	view.set_part_highlight(index)
	_refresh_ship_panel()


## Limanda bu gemiyi gosteren agiz (odaktaki istasyon; yanasan, kenetli ya
## da ayrilan), yoksa 0.
func _ship_port_here(ship_id: int) -> int:
	for port in _port_watch.keys():
		if int(_port_watch[port]["ship"]) == ship_id:
			return int(port)
	for port in _port_leaving.keys():
		if int(_port_leaving[port]["ship"]) == ship_id:
			return int(port)
	return 0


## Kameranin kilitlenecegi yeri her kare belirler. Gemi baska bir istasyona
## yanasinca ekran o istasyona gecer; yoldan gelip yanasan gemi yanasmayi
## bastan oynatir (istasyon gorunur).
func _ship_sync() -> void:
	if _ship_open == 0 or _ship_syncing:
		return
	var sh := sim.get_ship(_ship_open)
	if sh == null:
		_close_ship()
		_toast_msg("Gemi artık yok")
		return
	_ship_syncing = true
	var spec := {}
	if sh.slipway != 0 and sim.get_station(sh.at) != null:
		if sh.at != _focus:
			_set_focus(sh.at)
		spec = { "kind": "slip", "module": sh.slipway }
	else:
		var port := _ship_port_here(sh.id)
		if port == 0 and sh.state == Sim.ShipState.BERTHED and sh.berth != 0 and sim.get_station(sh.at) != null:
			if sh.at != _focus:
				_set_focus(sh.at)
			if _ship_was_space and _port_watch.has(sh.berth):
				# Az once yanasti: yanasma simdi baslasin.
				_port_watch[sh.berth].merge(_anim_start(), true)
				_sync_slip_ships()
			port = _ship_port_here(sh.id)
		if port == 0 and not _hold_slot_of.has(sh.id) and not _park.has(sh.id) and sh.at >= 0 and sh.at != _focus \
				and sim.get_station(sh.at) != null and sh.state != Sim.ShipState.TRANSIT:
			# Baska istasyonun yakininda bekleyen gemi: o istasyona gecilir,
			# bekleyen gemiler onun icin hesaplanir.
			_set_focus(sh.at)
			_sync_slip_ships()
			port = _ship_port_here(sh.id)
		if port != 0:
			var m := st().get_module(port)
			if m != null:
				spec = { "kind": "port", "cell": Vector2i(m.x, m.y) }
		elif _park.has(sh.id):
			spec = { "kind": "park", "ship": sh.id }
		elif _hold_slot_of.has(sh.id):
			# Limani bekleyen ya da yaklasan gemi: istasyonun yakininda.
			if sh.at != _focus:
				_set_focus(sh.at)
			spec = { "kind": "hold", "slot": int(_hold_slot_of[sh.id]) }
	var moving := sh.state == Sim.ShipState.TRANSIT
	if spec.is_empty() or not view.ship_focus(spec):
		var rock := {}
		var work := ""
		if sh.at != 0 and not moving:
			var tg := content.get_target(sh.target)
			if sh.at > 0 and sim.get_station(sh.at) != null:
				tg = content.get_target(sim.get_station(sh.at).site)
			if tg != null and not tg.power:
				rock = { "id": tg.id, "kind": tg.kind, "diameter": tg.diameter_m }
			var an := sim.ship_anomaly(sh)
			if an != null:
				work = "lander" if an.instrument == "lander" else "deck"
		view.ship_focus({ "kind": "space", "design": _sd_view_parts(sim.ship_def(sh).design),
			"moving": moving, "hatch": 1.0 if (sh.at < 0 and not moving) else 0.0, "ship": sh.id,
			"rock": rock, "work": work, "since": sh.arrive_tick })
		# Yolda geri cagrildi: donus manevrasi bir kez, az once olduysa oynar.
		if moving and sh.turn_tick >= 0 and int(_turn_seen.get(sh.id, -2)) != sh.turn_tick:
			_turn_seen[sh.id] = sh.turn_tick
			if sim.tick - sh.turn_tick <= TURN_FRESH_TICKS:
				view.play_turn()
	if view.in_space():
		view.set_sunlit(true)
	_ship_was_space = view.in_space()
	if _ship_panel.is_visible_in_tree():
		view.set_ship_frame(_stats_box.get_global_rect().end.y, _ship_panel.get_global_rect().position.y,
			_ui.get_rect().size.y)
	if _ship_fit > 0:
		_ship_fit -= 1
		if _ship_fit == 0:
			view.fit_ship()
	var parts := _sd_view_parts(sim.ship_def(sh).design)
	if _ship_part >= parts.size():
		_ship_part = -1
	view.set_part_highlight(_ship_part)
	_ship_syncing = false


## Alt panel: genel bakis ya da secili parca. Dugmeler imza degisince kurulur.
func _refresh_ship_panel() -> void:
	var sh := sim.get_ship(_ship_open)
	if sh == null:
		return
	var sd := sim.ship_def(sh)
	_refresh_title()
	_ship_line.text = _ship_status(sh)
	_refresh_ship_info(sh)
	_ship_back.text = "◂ " + _station_name(_focus)
	var lines: Array[String] = []
	var all_acts: Array = []
	_ship_lines(sh, lines, all_acts)
	# Durum, yakit ve ambar ustteki kutuda (cubuklu): altta tekrar edilmez.
	var dup := [_ship_status(sh), _fuel_line(sh), _hold_text(sh) if sd.cargo_capacity > 0 else ""]
	lines = lines.filter(func(l: String) -> bool: return not dup.has(l))
	var acts: Array = []
	var parts := _sd_view_parts(sd.design)
	var pid := String(parts[_ship_part]["p"]) if _ship_part >= 0 and _ship_part < parts.size() else ""
	var p := content.get_ship_part(pid) if pid != "" else null
	if p == null:
		_ship_panel_title.text = "%s #%d" % [sd.short_name, sh.id]
		for a in all_acts:
			if not SHIP_DETAIL_TAGS.has(String(a.get("tag", ""))):
				acts.append(a)
		_ship_panel_text.text = "\n".join(lines)
	else:
		_ship_panel_title.text = p.name
		var info: Array[String] = []
		_ship_part_lines(sh, p, info)
		var tags: Array = SHIP_PART_TAGS.get(p.category, [])
		for a in all_acts:
			if p.root or tags.has(String(a.get("tag", ""))):
				acts.append(a)
		_ship_panel_text.text = "\n".join(info)
	_ship_whole.visible = p != null
	_set_ship_actions(acts)


## Parcanin kendi degerleri ve gemideki karsiligi (yakit, yuk, murettebat...).
func _ship_part_lines(sh: Sim.Ship, p: ContentDb.ShipPart, lines: Array[String]) -> void:
	var sd := sim.ship_def(sh)
	if p.description != "":
		lines.append(p.description)
	var spec: Array[String] = []
	if p.mass > 0:
		spec.append("kütle %s" % _tons(p.mass))
	if p.power > 0:
		spec.append("üretim %s" % _kw_of(p.power))
	if p.power_use > 0:
		spec.append("tüketim %s" % _kw_of(p.power_use))
	if p.battery > 0:
		spec.append(_kwh(p.battery * 1000))
	if p.heat_reject > 0:
		spec.append("ısı atımı %s" % _kw_of(p.heat_reject))
	if not spec.is_empty():
		lines.append(" · ".join(spec))
	if p.thrust_mass > 0:
		lines.append("İtki: %s dolu kütleyi kaldırır · %s yakar" % [_tons(p.thrust_mass), _res_name(p.fuel)])
	if p.fuel_capacity > 0 or p.thrust_mass > 0:
		lines.append(_fuel_line(sh))
	if not p.cargo.is_empty():
		lines.append(_hold_text(sh))
	if p.crew > 0:
		lines.append("%d kişilik kabin · gemide toplam %d kişi" % [p.crew, sd.crew])
	if p.dock:
		lines.append("Kenetli: %s" % (_station_name(sh.at) + " limanı" if sh.state == Sim.ShipState.BERTHED
			else "değil"))
	if p.instrument and sh.at < 0 and sh.state != Sim.ShipState.TRANSIT:
		lines.append(_ship_anomaly_text(sh))


func _tons(grams: int) -> String:
	return NumFmt.short(grams, 1000000, NumFmt.TONS)


func _set_ship_actions(acts: Array) -> void:
	var parts: Array[String] = []
	for a in acts:
		parts.append("%s/%s/%s" % [a["text"], str(a.get("toggled", "")), str(a.get("disabled", ""))])
	var sig := "%d#%d#%s" % [_ship_open, _ship_part, "|".join(parts)]
	if sig == _ship_panel_sig:
		return
	_ship_panel_sig = sig
	_clear(_ship_panel_acts)
	for a in acts:
		var b := _flow_button(String(a["text"]), a["call"])
		b.disabled = bool(a.get("disabled", false))
		if a.has("toggled"):
			b.toggle_mode = true
			b.set_pressed_no_signal(bool(a["toggled"]))
		_ship_panel_acts.add_child(b)
	_ship_panel_acts.visible = not acts.is_empty()


## "yakıt deposu 1500/1500 kg" (itki yakıti disindaysa turu de).
## Yakitsiz gemi: Dunya'dan dogrudan bir kapsul yakit (yavas gelir).
func _ship_fuel_order_lines(sh: Sim.Ship, lines: Array[String], acts: Array) -> void:
	if sh.fuel_order > 0:
		lines.append("Dünya'dan %s yakıt geliyor · varış %s" % [_kg(sh.fuel_order),
			_eta_short(sh.fuel_order_tick - sim.tick)])
		return
	if not sim.can_order_ship_fuel(sh):
		return
	var cost := sim.ship_fuel_order_cost(sh)
	var a := { "text": "Acil yakıt ısmarla: %s · %s ₢ · %s" % [_kg(sim.ship_fuel_order_amount(sh)),
		_short(cost), _eta_short(sim.ship_fuel_order_ticks(sh))],
		"call": _order_ship_fuel.bind(sh.id), "tag": "fuel" }
	if cost > sim.spendable():
		a["disabled"] = true
	acts.append(a)


func _order_ship_fuel(ship_id: int) -> void:
	if _do({ "type": "order_ship_fuel", "ship": ship_id }):
		_toast_msg("Acil yakıt ısmarlandı", "Dünya'dan geminin yanına gelecek.")
	_map_key = ""


func _fuel_line(sh: Sim.Ship) -> String:
	var sd := sim.ship_def(sh)
	var kind := "" if sd.fuel == ContentDb.THRUST_RESOURCE else " (%s)" % _res_name(sd.fuel)
	return "yakıt deposu %s%s" % [NumFmt.pair(sh.fuel, sd.fuel_capacity, 1000, NumFmt.MASS, "/"), kind]


const HOLD_ORDER := ["liquid", "gas", "cryo", "solid", "general"]
const HOLD_NAMES := { "liquid": "su", "gas": "gaz", "cryo": "kriyo", "solid": "katı", "general": "genel" }


## "depo: su (0/4000) · katı (120/4000)" — sinif basina dolu/kapasite;
## doluysa sinif yerine yukun adi.
func _hold_text(sh: Sim.Ship) -> String:
	var sd := sim.ship_def(sh)
	var used := {}
	var names := {}
	for rid in sh.cargo.keys():
		var amount := int(sh.cargo[rid])
		var r := content.get_resource(String(rid))
		if amount <= 0 or r == null:
			continue
		var cls := r.cargo if sd.cargo_caps.has(r.cargo) else "general"
		used[cls] = int(used.get(cls, 0)) + Fixed.div_ceil(amount * r.payload, maxi(r.scale, 1))
		if not names.has(cls):
			names[cls] = []
		(names[cls] as Array).append(_res_name(String(rid)).to_lower())
	var parts: Array[String] = []
	for cls in HOLD_ORDER:
		if int(sd.cargo_caps.get(cls, 0)) <= 0:
			continue
		var label: String = ", ".join(names[cls]) if names.has(cls) else HOLD_NAMES[cls]
		parts.append("%s (%s/%s)" % [label, _short(int(used.get(cls, 0))), _short(int(sd.cargo_caps[cls]))])
	return "depo: " + " · ".join(parts)


## Gemi ust kutusu: yakit, yuk siniflari ve suren is; her biri yazi + cubuk.
## Satirlar imza (gemi, siniflar, is var mi) degisince kurulur, yoksa guncellenir.
func _refresh_ship_info(sh: Sim.Ship) -> void:
	var sd := sim.ship_def(sh)
	var rows: Array = []          # [yazi, oran 0..1 ya da -1]
	rows.append(["yakıt %s" % NumFmt.pair(sh.fuel, sd.fuel_capacity, 1000, NumFmt.MASS),
		float(sh.fuel) / maxf(sd.fuel_capacity, 1)])
	var used := {}
	var names := {}
	for rid in sh.cargo.keys():
		var amount := int(sh.cargo[rid])
		var r := content.get_resource(String(rid))
		if amount <= 0 or r == null:
			continue
		var cls := r.cargo if sd.cargo_caps.has(r.cargo) else "general"
		used[cls] = int(used.get(cls, 0)) + Fixed.div_ceil(amount * r.payload, maxi(r.scale, 1))
		if not names.has(cls):
			names[cls] = []
		(names[cls] as Array).append(_res_name(String(rid)).to_lower())
	for cls in HOLD_ORDER:
		var cap := int(sd.cargo_caps.get(cls, 0))
		if cap <= 0:
			continue
		var what: String = HOLD_NAMES[cls] + ("" if not names.has(cls) else ": " + ", ".join(names[cls]))
		rows.append(["%s %s / %s" % [what, _short(int(used.get(cls, 0))), _short(cap)], float(used.get(cls, 0)) / cap])
	var job := _ship_job(sh)
	if String(job[0]) != "":
		rows.append(job)
	var sig := "%d|%d" % [sh.id, rows.size()]
	for r in rows:
		sig += "|%s" % ("b" if float(r[1]) >= 0.0 else "-")
	if sig != _ship_info_sig:
		_ship_info_sig = sig
		_clear(_ship_info)
		for r in rows:
			var cell := _vbox(1)
			var l := _label(FONT_SMALL - 3, C_DIM)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cell.add_child(l)
			var pb := ProgressBar.new()
			pb.show_percentage = false
			pb.custom_minimum_size = Vector2(0, 7)
			pb.max_value = 1.0
			pb.step = 0.0
			pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(pb)
			_ship_info.add_child(cell)
	for i in rows.size():
		var cell := _ship_info.get_child(i)
		(cell.get_child(0) as Label).text = String(rows[i][0])
		var pb := cell.get_child(1) as ProgressBar
		pb.visible = float(rows[i][1]) >= 0.0
		pb.value = clampf(float(rows[i][1]), 0.0, 1.0)


## Geminin suren isi: [yazi, ilerleme 0..1 (-1 = cubuk yok)]. Yazi bossa is yok.
func _ship_job(sh: Sim.Ship) -> Array:
	match sh.state:
		Sim.ShipState.BUILDING:
			var work := maxi(sim.ship_work(sh), 1)
			return ["%s · kalan %s" % ["yükseltme" if not sh.refit.is_empty() else "inşa",
				_eta_text(work - sh.progress, true)], float(sh.progress) / work]
		Sim.ShipState.TRANSIT:
			var span := maxi(sh.arrive_tick - sh.depart_tick, 1)
			return ["yol → %s · kalan %s / %s" % [_dest_name(sh), _eta_short(sh.arrive_tick - sim.tick),
				_eta_short(span)], float(sim.tick - sh.depart_tick) / span]
	if sh.fuel_order > 0:
		return ["acil yakıt geliyor · kalan %s" % _eta_short(sh.fuel_order_tick - sim.tick), -1.0]
	var a := sim.ship_anomaly(sh)
	if a != null:
		var done := sim.anomaly_hours(a.id)
		return ["%s · kalan %s / %s" % [a.name, _eta_short((a.hours - done) * Fixed.TICKS_PER_HOUR),
			_eta_short(a.hours * Fixed.TICKS_PER_HOUR)], float(done) / maxf(a.hours, 1)]
	if sh.state == Sim.ShipState.BERTHED:
		return ["boşaltıyor" if sh.phase == Sim.ShipPhase.UNLOAD else "yüklüyor", -1.0]
	return ["", -1.0]


## Kisa sure: 45 dk, 15 sa, 2 g 6 sa.
func _eta_short(ticks: int) -> String:
	ticks = maxi(ticks, 0)
	if ticks < 60:
		return "%d dk" % ticks
	if ticks < 2880:
		return "%d sa" % roundi(ticks / 60.0)
	var h := roundi(ticks / 60.0)
	return "%d g %d sa" % [h / 24, h % 24]
