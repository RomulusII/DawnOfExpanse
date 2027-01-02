# Proje Kararları ve 3D Yörünge Üssü

> Ön koşul: `01`–`04`. Tarih: 2026-12-04
> Durum: **Bu belge önceki belgelerle çeliştiği her yerde geçerlidir.**

---

## 0. Öncelik kuralı

Akin (2026-12-04): *"Burada verdiğimiz kararlar var olan kararlarla çelişiyorsa
buradakiler geçerli olacak."* Proje sohbetinde ve tasarım iş parçacıklarında
alınan kararlar, repodaki eski belgelerin önüne geçer. Çelişen eski satırlara bu
belgeye atıf düşülmüştür.

---

## 1. Oyun tasarımı kararları

| Konu | Karar | Değiştirdiği |
|---|---|---|
| Oyun uzunluğu | İlk kez oynayan için tam oyun **10–20 saat**; optimize edilmiş koşu en az **~2 saat** (oyuncular daha hızlı yol bulabilir). Skor hâlâ süredir. | docs/04 §1 "birkaç saat / yarım saat" |
| Fazlar | Fazlar **sert aşamalar değildir**. Yörünge üssü büyüdükçe sonraki operasyonlar kademeli açılır; onlar da ilerisinin zeminini hazırlar. **Üs sonuna kadar merkezdedir** ve büyümeye devam eder. | docs/04 §2.1 "faz hedefleri zinciri", §3 "Üç Perde" |
| Çevrimdışı ilerleme | Yok. Oyuncu oyundan çıkınca zaman durur. | — (yeni) |
| Zaman akışı | Gerçek zamanlı; **duraklat / 1× / 2× / 4×**. Duraklatmak **skor saatini de durdurur** ("şimdilik"; planlarken saatin işlemesi seçeneği ilginç bulundu, açık). | docs/01 K2 "duraklat / 1x / 4x", docs/04 §2.4 |
| Tekrar oynanabilirlik | **Seed tabanlı harita üretimi**: aynı seed = aynı harita; rastgele seed farklı harita. Skorlu/liderlik koşuları sabit seed kullanabilir. | docs/01 §5, docs/04 §5 "Seed neyi değiştirir?" |
| Üs içi lojistik | Bina başına bağlantı/lojistik hattı **yok** (Factorio değil). Üsteki her bileşen **ortak kaynak havuzundan** çeker ve ona besler. | docs/03 §2 ile uyumlu, pekiştirir |
| Çekirdek zorluk | **Yatırım sırası.** Modüller pahalı yapı taşı ister; sonra ham madde çıkarılır, yapı taşı sentezlenir; her adım büyük yatırım + teknoloji. Her hedefe birden çok yol; bazı yollar başkalarını açar ya da kârlı kılar — büyük bir "labirent". Mikro yönetim bazen başka türlü ulaşılamayan sonuçları mümkün kılmalı. | — (yeni) |
| Rakipler | Rakip yapay zekâ şirketleri **zorunlu**; hız/yol ayarları dengenin kalbi. | — (yeni) |
| Piyasa | Fiyatlar otomatik, oyuncu belirlemez; dalgalanır. Rakipler bir sektöre yatırım yaptıkça fiyat düşer. Eğilim: seed toplam talep eğrisini (+olayları) sabitler; fiyat talep ile toplam arzdan (oyuncu + rakipler) doğar. | docs/01 §4 "hafif fiyat eğrisi" genişler |
| Gelir dalları | Enerji (iletim + Dyson sürüsü benzeri yapı; Dünya'ya ucuz/yüksek kapasite, istasyonlara pahalı/düşük kapasite; aday hedef: Kardashev I), yakıt deposu hizmeti, ayrı otel istasyonu (turizm), yörünge veri merkezi, kapasite kiralama. | — (yeni) |

## 2. 3D yörünge üssü kararları

| Konu | Karar |
|---|---|
| Yerleşim | Tek düzlem, **2D ızgara**; kat yok, bütün bağlantılar yatay yayılır. |
| Bağlantılar | Yan yana iki **basınçlı** modül kendiliğinden **tünelle**, diğerleri **kafesle (truss)** bağlanır. |
| Yerleştirme kuralı | (Akin, 2026-12-04) Prototipteki gibi **bitişik = bağlı**: üsse bitişik her boş hücreye modül konur; port bütçesi, düz kol ve ağaç kuralı yok. Üs ikiye bölünmedikçe her modül (kök hariç) sökülebilir. *(2026-12-06: sınıf kuralları ve kesin komşuluk eklendi, bkz. docs/08.)* |
| Kamera | Üssün **güneyinde**, aşağı eğik, **kuzeye** bakar. Kaydırma + döndürme; döndürülen açı **korunur**, pusulaya dokununca yeniden güneyden kuzeye bakar. |
| Görünüm | Olabildiğince gerçekçi: altta Dünya, gerçek donanıma benzeyen modüller. |
| Tasarım modu | Ayrı mod; kamera **90° tepeye** geçer. Eklenen taslaklar **silik yeşil**, sökülecekler **silik açık kırmızı**. **Kabul et / İptal** ile çıkılır; **geri al / yinele** var. |
| HUD | **Tam kapasitede** ısı üretimi ve radyatör atımı (radyatörler yetiyor mu?) ve depolama kapasiteleri. |
| Performans | Telefonda akıcı **30+ fps**, görünür kalite kaybı olmadan. |

---

## 3. Godot'daki uygulama

Tarayıcı prototipi (`prototypes/web/yorunge-ussu-3d.html`) HTML gömülerek değil,
Godot 3D'ye **yeniden yazılarak** taşındı. Simülasyonda iki değişiklik var: taslak
denemek için `Sim.clone()`, ve port kuralları yerine bitişiklik kuralı (`place` eylemi,
`can_place`, `can_remove`). Denge raporu değişmedi.

```
game/main.gd                  sahne kökü: sim döngüsü, HUD, tedarik, tasarım modu
game/base3d/base_view.gd      Dünya, ışık, kamera, girdi, modül/bağlantı çizimi
game/base3d/module_art.gd     prosedürel modül ağları + malzemeler (önbellekli)
game/base3d/ship_traffic.gd   sipariş gemileri: geliş, yanaşma, bekleme, ayrılış (yalnızca görsel)
game/base3d/earth_backdrop.gdshader   400 km aşağıda Dünya, atmosfer, yıldızlar
game/base3d/env_sky.gdshader  yansıma/ortam ışığı için sade gök
```

- **Katman kuralı korunur:** `base_view.gd` simülasyonu bilmez; ona verilen yerleşim
  listesini çizer ve dokunulan hücreyi bildirir. Hangi modülün nereye takılabileceğine
  yalnızca `core/sim.gd` karar verir.
- **Tasarım modu kopya üzerinde çalışır.** Girişte `Sim.clone()` alınır; her taslak
  eylemi bu kopyaya uygulanır. Geçerli hücreler, taslak ve "neden olmaz" mesajları
  kopyadan okunur. **Kabul et** = eylemler gerçek koşuya sırasıyla uygulanır + `commit`
  (eski "İnşa Et"): modüller malzeme kuyruğuna girer. **İptal** gerçek koşuya ve
  replay'e hiçbir şey yazmaz. Simülasyon tasarım modunda da işler (oyuncu isterse
  duraklatır).
- **Modül görünümleri.** Sim modülü → donanım karşılığı: Kontrol (bağlantı düğümü),
  Docking (boş kenetlenme ağzı; gemiyi `ship_traffic.gd` getirir), Omurga (kafes düğüm), Ambar (dış kargo taşıyıcı),
  Panel (güneşe dönük kanatlar), Batarya (ORU dizisi), Radyatör, Su/Gaz/Kriyo tankı,
  Elektroliz, Yakıt İşleme, Tahliye, O₂ Transfer, İtici, İkmal Kolu, Römorkör, Montaj.
  `data/modules.json` içine `pressurized` alanı eklendi (tünel mi kafes mi). *(2026-12-06: yerini `class` aldı; basınç sınıftan türetilir, bkz. docs/08.)*
- **Sipariş gemileri** (2026-12-07). Sipariş indiğinde dokta bir gemi belirir: uzaktan,
  yandan ve yukarıdan gelir, yavaşlayarak dok ekseni üzerindeki bekleme noktasına
  oturur, RCS ile hizalanır, son yaklaşmada hızı neredeyse sıfıra inerek kenetlenir,
  en az 4 sn bekler, geri çekilir, döner ve ana motorla uzaklaşır. Su/yakıt siparişi
  gümüş **tanker**, diğerleri turuncu **kargo** gemisiyle gelir. Tamamen görseldir:
  sim kargoyu çoğu zaman tek tick'te yanaştırıp boşaltır; `main.gd` yolda gördüğü
  siparişin inişini yakalayıp gemiyi başlatır. **Liman kilitliyken** (kargo dokta
  bekliyor) gemi ayrılmaz; iade ya da boşaltma sonrası kalkar. Bir dokta en fazla iki
  gemi sıra bekler (hızlı oyunda yığılmasın). Gemi hızı oyun hızıyla (√, en çok 4×)
  ölçeklenir, duraklatınca durur. Dok modülü ağzını **boş bir yana** çevirir (önce
  kuzey). Kare kare kontrol: `tools/ship_shots.gd`.
- **İnşaattaki modül** (malzeme bekliyor / inşa ediliyor) yarı saydam mavi hayalet
  olarak çizilir; bittiğinde gerçek görünüme geçer.
- **Gölge evresi:** simülasyon gölgeye girince güneş ışığı yumuşakça söner, Dünya'nın
  gece yüzü ve şehir ışıkları görünür. Enerji ritmi ekrandan okunur.
- **Isı birimi:** HUD'da güç ve ısı kW olarak gösterilir (Wh/tick × 60 / 1000;
  1 tick = 1 dk). Isı değerleri aynı ölçekle okunur ki radyatör karşılaştırması tek
  birimde olsun.

### Performans önlemleri (telefon 30+ fps hedefi)

- Kalıcı modüller ve bağlantılar yerleşim her değiştiğinde **tek ağa, malzeme başına
  tek yüzeye** birleştirilir. 24 modüllük referans üs: kare başına ~90 çizim çağrısı
  (çoğu arayüz), birleştirme öncesi ~355.
- Dünya her karede gürültü üretmez: önceden üretilmiş iki dikişsiz doku birkaç ölçekte
  örneklenir. Dünya gök (sky) shader'ı değil, kameraya bağlı uzak bir levhadır — gök
  değişseydi yansıma küp haritası her karede yeniden hesaplanırdı.
- Yansıma göğü yalnızca gölge/güneş geçişinde güncellenir.
- **Her ayrı malzeme türü (shader) web'de 6 program derletir (2026-12-28 ölçümü).**
  Godot yeni bir shader'ı ilk çizimde, ana iş parçacığında derler: 4 varsayılan
  sürüm (renk, derinlik, ikisinin çoklu-örnek halleri) + kullanılan özelleşmeler;
  her biri ~90 KB kaynak. Telefonda (Redmi Note 8 Pro) bir shader ≈ 0,9 sn donma.
  Oyun başında 28 program (4 malzeme türü + gök), haritanın ilk açılışında 16+,
  tasarıma ilk girişte 6 program derlenir. Kural: **malzeme özelliği oyun
  sırasında açılıp kapatılmaz** (anahtar değişir, yeni shader derlenir; eski
  shader kullanıcısı kalmayınca silinir ve geri dönünce yeniden derlenir).
  Pencere ve şerit parlaması bu yüzden hep açıktır, gece yalnız gücü değişir
  (`ModuleArt._std`, `BaseView._apply_daylight`): eskiden her gece başında ve
  akış hızına her geçişte 6 program derleniyordu. Ölçüm: tarayıcıda
  `WebGL2RenderingContext.prototype.linkProgram` sayılarak.
- Güneş gölgesi tek kademeli ortografik, 220 m mesafe.
- **Örtülü sahne çizilmez (2026-12-27):** ana menü, Bilim ekranı ve ekran
  genişliğinin %80'ini tutan pencere (Bilgi, Lojistik, İnşaat; telefonda hep
  böyle) açıkken 3B sahne çizilmez (`disable_3d`), arka plan siyahtır. Geniş
  ekranda sahne pencerenin yanlarından göründüğü için çizilmeye devam eder.
  1 gün/s ve üstünde pencere açıkken boşta kare tavanı (10 fps) uygulanmaz:
  her kare hesaba süre verir.
- **Görünmeyen sahne eşitlenmez (2026-12-27):** harita, Bilim, ana menü ya da
  ekranı kaplayan pencere açıkken `_sync_view` çalışmaz (telefonda karede 8–9 ms
  idi). Sahne yeniden görüneceği karede yetişir (`_wake_view`); arada 2 oyun
  saatinden çok geçtiyse gemi animasyonları baştan alınır, sahne kayıt
  yüklemedeki gibi bugünkü haliyle görünür.
- **Hesabın kare payı:** kare başına 14 ms; 1 gün/s ve üstünde 30 ms; 1 hafta/s'de
  60 ms (`SIM_BUDGET_*`). Pay yalnız cihaz oyun saatine yetişemediğinde dolar:
  o zaman kare hızı düşer, oyun saati hızlanır, sonuç değişmez. Kareyi hesap
  uzatıyorsa düşük grafik kendiliğinden açılmaz.
- **Ağlar ekran kartından geri okunmaz (2026-12-27):** birleştirme (modül,
  istasyon, gemi) dizileri ağın bellekteki kopyasından alır
  (`ModuleArt.CpuMesh`, `cpu_of`). Eskiden her parça ekleme ve her birleştirme
  yüzeyi `surface_get_arrays` ile ekran kartından okunuyordu; web'de bu her
  seferinde tarayıcıyı bekletir. Oyuncunun 199 modüllü kaydında açılışta ~7350
  okuma, yeni bir gemi modelinde ~150 okuma vardı; şimdi yalnız motorun ilkel
  gövdeleri (kutu, silindir…) birer kez okunur (~350). Kopyalar ~10 MB bellek
  tutar. Geometri üçgen üçgen aynıdır. `tools/ui_smoke.gd` kopyasız ağ
  okunmadığını doğrular.
- **Yer araması tek oturumda yapılır (2026-12-28):** otomatik yerleştirme
  (`Sim.quick_spot`) ve tasarımdaki konabilir hücreler (`Sim.placeable_cells`)
  üssün kenarındaki boş hücreleri tarar (oyuncunun 202 modüllü üssünde 230
  hücre). Eskiden her hücre için kızak bölgeleri, büyük modül alanları ve liman
  alanları baştan listelenir, gövdenin büyüme payı her aday için yeniden
  ölçülürdü: iş üs büyüdükçe karesiyle artıyordu. Kurallar değişmedi, hesap
  değişti:
  1. Alan listeleri ve hücre tabloları arama başında bir kez kurulur
     (`Sim.ScanCache`); geçici ekleme / geri alma ve gerçek yerleştirme onları
     günceller, başka her eylem baştan kurdurur, zaman ilerleyince atılır.
  2. Büyüme payı yalnız hâlâ kazanabilecek aday için ölçülür
     (`Sim._pick_best`): adaylar ucuz puana göre sıralanır; pahalı terim
     basınçsız modülde hep ≤ 0 olduğundan ucuz puanı eldeki en iyinin altında
     kalanlar hiç ölçülmez (Ambar'da 162 adaydan 1'i).
  3. Çok hücreli modülün "hangi yönde sığar" sorusu hücre başına bir kez
     sorulur (`Sim._multicell_probe`).
  4. Omurgayla uzatma aramasında eldeki seçimi geçemeyecek adaylar atlanır.
  Seçilen yer aynıdır: `tests/test_quick.gd` hızlı yolu, her şeyi her hücrede
  yeniden hesaplayan referans yolla (`Sim._scan_off`) karşılaştırır; ayrıca
  oyuncunun iki kaydında (3 istasyon × bütün modül türleri + 36 adımlık dizi)
  eski kodla satır satır aynı çıktı alındı. Ölçüm (PC, aynı kayıt, yerleştirme
  başına toplam): Ambar 583 → 91 ms, Devasa boylar ~3000 → ~130 ms, Büyük
  Radyatör 3960 → 215 ms (arama payı 442 → 26, ~1770 → ~40, 3414 → 129 ms).
  Kalan süre çoğunlukla sahnenin yeniden kurulması (`show_layout` 25–30 ms),
  konabilir hücre işaretleri (15–38 ms) ve arayüzdür (15 ms). Telefon PC'nin
  4–8 katı sürer; telefonda yeni süre ÖLÇÜLMEDİ.
  Kural: yeni bir yerleşim kuralı bir liste gerektiriyorsa `_scan_add` /
  `_scan_drop` ve testteki `_cache_matches` birlikte güncellenir; puana pozitif
  olabilen pahalı bir terim eklenirse budama o modül için kapatılır
  (`_best_cell` basınçlı modülde zaten hepsini ölçer).
- **Tasarım taslağı (2026-12-28):** taslak her değişiklikte "gerçek üssün
  kopyası + bütün işlemler" olarak baştan kurulur; işlemler artık tek arama
  oturumunda uygulanır (işlem başına 2 → 0,9 ms; kalanı `_recalc_station`,
  60 işlemde 134 → 61 ms). Gerçek koşu taslak kurulalı beri değişmediyse (oyun
  duraklatılmış) yalnız yeni işlem eklenir (`_extend_draft`). Tasarımda görünüm
  anahtarı her karede bütün modüllerin yazısından kurulmaz; taslak sayacı
  (`_draft_rev`) kullanılır.
- **Taslak modül sahneye eklenir, sahne baştan kurulmaz (2026-12-28):**
  tasarımda yeni girdi listesi ekrandakinin aynısı + yalnız yeni taslak
  modüllerse `show_layout` yalnız onları, dört yanlarındaki bağlantıları ve
  dirsekleri çizer (`BaseView._add_to_layout`; 202 modülde 20 → 0,5 ms). Başka
  her değişiklikte (söküm, geri al, görünüş değişimi, yeni modülün hücresi
  sökülecek bir modülün hücresiyse) eskisi gibi baştan kurulur. Dirseğin
  görünüşü artık o kenar hücresine gelen bağlantıların en kalıcısıdır (eskiden
  ilk rastlanan): kalıcı dirsek, yanına taslak konunca taslak görünüşe dönmez.
  Denetim: `tools/ui_smoke.gd` her eklemeden sonra sahnenin özetini
  (`layout_signature`) baştan kurulanla karşılaştırır.
- **Konabilir hücreler yalnız yeni modülün çevresinde yeniden denetlenir
  (2026-12-28):** `Sim.placeable_next` önceki yanıtı alır; o günden beri yalnız
  modül EKLENDİYSE (yerleşim özeti öncekinin devamıysa) yeni modüllerin etki
  alanının (hücreleri + bölge / alan / gemi alanı, çevresinde aracın erimi
  kadar pay) dışındaki hücrelerin yanıtını korur. Dayanağı: `_cell_error`
  yalnız yakın çevreye bakar; tek genel koşul "üste basınçlı modül var mı"dır,
  ilk basınçlı modülde hepsi baştan hesaplanır. Sonuç `placeable_cells` ile
  aynı kümedir (`tests/test_quick.gd` "artimli_hucreler": büyüyen üs, asteroit
  ve uzak etki sahneleri; iki oyuncu kaydında 22 400 karşılaştırma, fark yok).
  202 modülde 15–37 → 4–14 ms (en pahalısı dört hücreli boylar). Menü
  sayıları, fatura ve girdi listesi modülü kimlikten sözlükle arar
  (`_draft_diff`): menü sayıları 8 → 4, üst çubuk 8 → 3, girdi listesi 5 → 2 ms.
  Toplam (PC, 202 modül, yerleştirme başına ortalama): 126 → 52 ms; aramanın
  dışında kalan 89 → 13,5 ms. Kalan sürenin çoğu yer aramasının kendisi
  (tek hücreli 23–30 ms, omurgalı arama 110–140 ms).
- **Izgara anahtarı tam sayı (2026-12-28):** hücre anahtarı `"x:y"` dizesi
  yerine `y * KEY_ROW + x` (`Sim._key`); komşu hücre toplamayla bulunur
  (doğu +1, batı −1, güney +KEY_ROW, kuzey −KEY_ROW) ve anahtar sırası (y, x)
  sırasıdır. Yer aramasının süresi kuralda değil, her ızgara sorgusunda kurulan
  dizede ve yön adından fark üreten çağrılardaydı: `neighbors_of` 7,8 → ~1 µs.
  Aynı turda: hücreden bağımsız ön koşul (`quick_block`) aday başına değil
  arama başına bir kez sorulur; `_cell_error` ve `_cell_static` komşuları bir
  kez gezer; sınır hücreleri sayı sıralamasıyla dizilir; büyüme payı anahtarlar
  üzerinden yayılır; bağlanma kuralı sınıf çifti tablosundan okunur
  (`ContentDb.can_link`). Sonuç değişmez: eski kodun ürettiği döküm (iki oyuncu
  kaydı, her istasyon × her tip için kural kodları, seçilen yer, büyüme payı,
  36 adımlık dizi) bayt bayt aynı; `tests/test_quick.gd` "izgara" aşaması her
  sorguyu yön listesi ve `module_at` ile yazılmış dolaysız tanımla
  karşılaştırır. PC, 202 modül, yerleştirme başına ortalama: toplam 52 → 24 ms,
  yer araması 38 → 11 ms (omurgasız 17–66 → 4–17, omurgalı 110–143 → 41–53),
  konabilir hücreler 6 → 2 ms. Kayıttaki `_grid` yüklenirken okunmaz
  (modüllerden yeniden kurulur); eski kayıtlar açılır.
- **Otomatik yerleştirme büyük boyları merkeze yakın koyar (2026-12-28):**
  yer puanındaki "kökten uzaklaştıkça artı puan" terimi kızak ve kazıcı uca
  gitsin diye yazılmıştı; çok hücreli boylar (2, 3, 4) boylarını aynı alanda
  (`footprint`) tuttuğu için ödülü onlar da alıyordu. Aynı tipe bitişme
  ödülüyle birleşince her yeni büyük modül öncekinin kökten en uzak ucuna
  takılıyor, üs çapraz bir zincir halinde uzuyordu (oyuncu kaydı: 329 modül,
  100 × 116 hücre). Artık ödül yalnız önünde alanı olan tek hücreli modüllere
  (kızak, kazıcı) ve limana işler; çok hücreli boylar da küçükler gibi merkeze
  çekilir. Aynı 72 modüllük dizi: 45 × 83 hücre, doluluk %16 → 35 × 37, %46.
  Kural değişmedi (elle her yere konur), kurulu modüller yerinde kalır.
  Denetim: `tests/test_quick.gd` "derli_toplu".
- **Söküm kural bozmaz: dolgu parça (Akin, 2026-12-29):** üssü ikiye bölecek,
  basınçlı gövdeyi bölecek ya da bilim platformunu gövdeden koparacak söküm
  reddedilmez; modülün yerinde omurga, basınçlı modülün yerinde yeni **basınçlı
  koridor** kalır. Omurganın ve koridorun üstüne, kurallar tutuyorsa, başka
  modül kurulur. Ayrıntı ve sınırlar docs/08 §4. Seçilen varsayımlar: parça
  yalnız gerektiğinde kalır; bedeli iadeden (yetmezse depodan) düşülür; tuttuğu
  şey sökülünce kendiliğinden gider; omurga ve koridorun kendisi üssü tutuyorsa
  sökülemez. Tasarım ekranında sökülen modül kırmızı, yerinde kalan parça
  tasarı renginde görünür; kalan parça sayaca ve faturaya girmez; söküm
  düğmesiyle sökülmüş modülün hücresine dokunmak sökümü geri alır. Bilinen
  eksik: konabilir hücre vurgusu üstüne kurulabilir dolgu parçaları göstermez.
  Denetim: `tests/test_filler.gd` (her modülü sökme ve her dolgu parçanın
  üstüne her tipi kurma taraması, yapı taşı korunumu), `tools/ui_smoke.gd`
  `_check_fillers`.
- **Yeniden düzenle + küçük modülleri sök (Akin, 2026-12-29):** düğmeye
  basınca sökülebilecek küçük modül varsa `☑ Küçük modülleri sök (N)` kutusu
  (işaretli gelir) ile Başla / Vazgeç çıkar; işaretliyken her türün en büyük
  kurulu boyu dışındaki kurulu modüller plana girmez, kabulde sökülür ve bedeli
  iade edilir. Kural, uygulama ve ölçümler: docs/08 §9 madde 8.
- **Asteroitten çıkmayan maddenin modülü o madende kurulmaz (Akin,
  2026-12-29):** C-tipi madende Fe-Ni, PGM ve nadir toprak modülleri (ayırıcı,
  karbonil, metal silosu, döküm, makine, PGM / nadir toprak rafinerisi,
  elektronik) kurulamaz ve tasarım menüsünde görünmez; yakıt, su, oksijen,
  karbon ve regolit depoları her madende kurulur. Kural çekirdekte
  (`Sim.rock_useless`, `quick_block` → `SITE`); ayrıntı docs/10 §2.1.
- **Kısa sayı: ekranda dört basamaktan uzun sayı yok (Akin, 2026-12-29):**
  "Büyük sayılar: bunları k, M gibi birimlerle küçültelim. 4 basamaktan büyük
  sayı olmayacak şekilde kompakt hale getirelim. 10.000 yerine 10k." Kural tek
  yerdedir (`game/numfmt.gd`, `NumFmt`; `tests/test_numfmt.gd`): 9999'a dek sayı
  olduğu gibi, binlik nokta olmadan yazılır; üstünde üç anlamlı basamak ve bir
  ek (10.000 → 10k, 12.345 → 12,3k, 1.234.567 → 1,23M). Aşağı yuvarlanır:
  ekranda eldekinden fazlası görünmez. Para, adet, puan ve iş `k / M / Mr / Tr`
  alır. Kütle, güç ve enerji birimin büyüğüyle yazılır (kg → t → kt → Mt; kW →
  MW → GW; kWh → MWh → GWh): "10t" on ton, "10m" on metre diye okunacağından
  bunlarda harf eki yok. Üst çubuktaki güç ve ısı çifti tek birimle yazılır
  ("82,2 / 93,2 MW"). Ondalık ayırıcı virgül. Tam sayı (binlik noktayla,
  `_exact`) yalnız satın alma onaylarında kalır: büyük harcama ayrıntısı,
  lisans, yatırım, kontrat, enstitü, kargo iadesi. İrtifa, hız, süre, yüzde ve
  modül / kişi / robot sayıları değişmedi. `main.gd`'de sayı yazan her yer
  `_short`, `_fmt`, `_kg`, `_tons`, `_kw`, `_kw_pair`, `_kwh`, `_wh` üzerinden
  geçer; yeni bir sayı yazılırken de bunlar kullanılır.
- **Madende fabrika yok; Genel Ambar kalktı (Akin, 2026-12-29):** yapı taşı
  fabrikaları (kompozit, döküm, makine, elektronik) yalnız Şafak'ta kurulur;
  maden kazar ve ayırır. Genel Ambar modülü kalktı, deposu Asteroit Kontrol
  Modülü'ne geçti. Kayıtta madendeki fabrikanın yerine omurga konur, Genel Ambar
  aynı boydaki Ambar'a döner. Ayrıntı: docs/10 §2.1.
- **Regolit madende kalır (Akin, 2026-12-29):** "Rafine etmeden regolit üsse
  gelemez gibi bir durum olur." Regolit yerel kaynaktır (`"local": true`): gemi
  taşımaz. Regolit Rafinerisi, Manyetik Ayırıcı, PGM ve Nadir Toprak
  Ayrıştırıcı ile Regolit Silosu yalnız madende kurulur; Karbonil ve ürün
  depoları iki yerde de kalır. Böylece iş bölümü tamamlandı: maden kazar ve
  ayırır, Şafak üretir ve satar. Kayıtta Şafak'taki regolit modülünün yerine
  omurga konur. Ayrıntı: docs/10 §2.1.
- **Kapalı bilgi kutusunda kredi görünür (Akin, 2026-12-30):** kutu kapalıyken
  (⊞) adın yanında kredi durur, dokununca Kasa açılır. Başka satır yoktur:
  inşaat kutucuğu ve "n modül durdu" satırı ilk denemede eklenmişti, Akin
  istemedi ("o kadar önemli değil onlar"). Sorunları uyarı rozetleri söyler.
  Yeni oyun kutu açık başlar: öğretici Kredi ve Güç satırlarına dokundurarak
  ilerliyor. Aynı işte borç satırındaki çift ₢ işareti düzeldi. Üretimde işgücü
  kuralı (docs/12) ertelendi: "oyun fazla karmaşık oldu… UI kolay anlaşılır
  hale gelmeli"; önce oyunun özü ve sadeleştirme.
- **Plan sürerken oyun boşta sayılmaz (Akin'in onayı, 2026-12-29):** telefon
  günlüğünde (b277) 222 modüllük Şafak'ın planı 14,8 sn sürdü; oyun durmuşken
  2 sn dokunulmayınca kare tavanı 10'a iniyor, plana karede 24 ms kalıyordu
  (sürenin dörtte biri). Yeniden düzenleme planı ya da sahnenin sessiz
  yenilenmesi sürerken tavan inmez (`main._working`), planın kare payı 24 → 60 ms.
- **Tasarım menüsü: "Sadece en büyük modüller" (Akin, 2026-12-29):** grup
  menüsünün başında işaretli gelen kalıcı bir kutu; işaretliyken boy sekmeleri
  gizlenir, her türün açık en büyük boyu (boyu yanında yazar) ve üstündeki tek
  araştırmalık boy listelenir, küçükleri listelenmez; işaretsizken eskisi gibi
  sekmeler. Kural: docs/15 S8. Aynı işte: boş taslakta "Fatura —" yazısı
  gizlenir (dar ekranda "Yeniden düzenle" düğmesinin yanında harf harf alt
  alta kırılıp çubuğu uzatıyordu) ve testler oyuncunun ayar dosyasına yazmaz
  (`_save_settings` `persist` kapalıyken çalışmaz).
- **Büyük boy için küçüğünü kurmak gerekmez (Akin, 2026-12-29):** boy
  basamaklarının kilidinden "bir alt basamak bir kez kurulmuş olmalı" şartı
  kalktı; basamak yalnız kendi bilim düğümüyle açılır, tabanının lisansı ve
  kilometre taşı (örn. Kazıcı için Çapa) büyük boyda da aranır (docs/15 S4,
  `meta/content_loader.gd` `_add_size_tiers`).
- **Toplu değişiklikten sonra kare hızı (2026-12-29):** yeniden düzenleme
  kabul edilince telefonda üs dakikalarca 2–3 kare/sn kalıyor, oyunu yeniden
  yükleyince düzeliyordu. Günlük (b271, 347 modül): kabulden sonra birleşik ağ
  geçersiz kalıyor, 3339 parça ayrı çiziliyor (çizim çağrısı 150–330 → 2100–3500,
  düğüm 2465 → 5858); yeni ağ kare başına 4 ms ile hazırlanıyor, iş telefonda
  2,5 sn olduğundan ~630 kare, yani 4–5 dakika sürüyor (günlük 145 sn sonra
  bitmeden kapanmış). İki değişiklik (`game/base3d/base_view.gd`):
  1. **Sessiz yenileme** (b273'te yalnız yeniden düzenleme kabulünde):
     ayrı çizilecek parça `LOOSE_MANY`'yi (200) geçiyorsa hiçbiri ayrı çizilmez;
     ekrandaki sahne (sarı önizleme) kalır, yenisi gizli kurulur, birleşik ağı
     kare başına 80 ms ile hazırlanır ve bitince tek seferde yerine geçer. O
     sırada bildirim "⇄ Üs yeniden kuruluyor… %N" gösterir. PC'de aynı kayıtta
     kabulden sonra çizim çağrısı 3304 → 430, düğüm 5544 → 2079.
  2. **Uyarlanan pay** (her toplu değişiklikte, örn. büyük üste söküm): ayrı
     parça 200'ü geçtiğinde birleştirme son karenin yarısı kadar pay alır
     (4–200 ms); kare zaten yavaşken sabit 4 ms işi karelere değil dakikalara
     yayıyordu. PC'de eski yol 95 kare / 1,4 sn, yenisi 14–18 kare / 1,0 sn.
  Açılışta payı `main` yönetmeye devam eder.
  **Telefon ölçümü (b273 günlüğü, 2026-12-29):** kabulden sonra çizim çağrısı
  300'ü geçmedi, yeni görüntü iki düzenlemede de ~2–2,5 sn'de hazır, sonra
  15–18 kare/sn. Plan 345 modülde 32 sn (eski kuralla 347 modülde 52 sn), 239
  modülde 18,5 sn. Aynı günlükte denetçiden "Küçükleri sök" (tasarım dışı)
  hâlâ pahalıydı: 43 modüllük söküm 7 sn boyunca 4053 çizim çağrısı ve
  ~1,5 kare/sn; on basış ~2,5 dakika.
  **Sessiz yenileme her toplu değişiklikte (Akin'in onayı, 2026-12-29):**
  `quiet_merge` işareti kalktı; tasarım dışında ayrı çizilecek parça 200'ü
  geçen her yerleşim değişikliğinde (söküm, "Küçükleri sök", yeniden düzenleme
  kabulü) eski sahne ekranda kalır, yenisi hazır olunca yerine geçer. Bedeli:
  sökülen modül o ~2 sn boyunca görünmeye devam eder; bu yüzden bildirimin
  üstünde ayrı bir satır "⇄ Üs yeniden kuruluyor… %N" yazar (bildirimi ezmez).
  Yerleşim eski ağa geri dönerse (aynı modül aynı yere) eski ağ hemen gösterilir.
  Arada gelen yeni değişiklik işi baştan başlatır; sahne 6 sn'den uzun
  tutulduysa (`HOLD_MAX_MS`) sonraki değişiklikte bırakılır ve parçalar eskisi
  gibi ayrı çizilir (birleştirme hiç bitmezse eski görüntü sonsuza dek
  kalmasın). PC'de 342 modüllü kayıtta 43 modüllük söküm: çizim çağrısı en çok
  523, ayrı parça 0, 0,8 sn. Telefonda henüz ölçülmedi. Açık kalan: küçük
  eklemelerde ağın tamamı yine baştan birleşir; kalıcı çözüm ağı parçalara
  bölmek (yalnız değişen parça yeniden birleşir).
- **Üs iki bölgedir (Akin, 2026-12-29):** kontrol modülünün solu (sütunu ve
  batısı) basınçlı gövdeye, sağı (doğusu) basınçsız modüllere ayrılır; istisna
  gövdeye bağlanması gereken bilim platformları. Otomatik yerleştirme ve
  "Yeniden düzenle" buna göre dizer, elle yerleştirme serbest. Eski sabit
  7 × 10 gövde alanının yerini aldı: oyuncunun gövdesi onu doldurunca çevresi
  kapanıyordu. Asteroit üslerinde (kök basınçlı değil) bölge yok. Kurallar ve
  ölçüm docs/08 §10. Aynı işte bulunan eski hata: çok hücreli çekirdeğin öte
  hücresinden uzanan gövdedeki bilim modülü bağlı sayılmıyordu, düzeltildi.
- **Yeniden düzenle düğmesi (Akin, 2026-12-29):** tasarım ekranında üssü ve
  madenleri modülleri kaydırarak derli toplu hale getirir; kayanlar sarı
  görünür, gereksiz omurgalar sökülür, gemiler limanıyla birlikte gider.
  Düğme yalnız boş taslakta görünür; düzenlenmiş taslak ya kabul edilir ya
  reddedilir. Kurallar ve uygulama docs/08 §9. Seçilen varsayımlar: kök
  yerinde kalır; taşıma bedelsiz ve anlık; yeni omurga gerekirse olağan yoldan
  kurulur; çalışan bilim bağlantısını bozan yerleşim kabul edilmez. Bilinen
  sınır: plan telefonda ölçülmedi (PC'de 329 modül 4,5 sn; çubuk ilerler,
  durdurulabilir).
- **Konabilir hücre yanıtı tip başına saklanır (2026-12-28):** menüden bir
  tipe dokunmak aracı değiştirip aynı karede yerleştirir; tek yanıt saklanınca
  her tip değişiminde hepsi baştan hesaplanıyordu. `main._valid_states` son 12
  tipin yanıtını tutar; `placeable_next` araya giren her modülün etki alanını
  ayrı dikdörtgen olarak yeniden denetler (hepsini saran tek dikdörtgen dağınık
  modüllerde neredeyse bütün üstü). Kazanç küçük: 240 modülde tipe dönüşte tek
  hücreli tipte 3,0 → 2,2 ms, iki hücrelide 10 → 7 ms.
- **Donmalar kayda geçer (2026-12-28):** sekme görünürken 2 sn'yi aşan kare
  eskiden "sekme arka plandaydı" sayılıp atılıyordu; tasarım ekranındaki
  donmalar bu yüzden telemetride yoktu. Şimdi sayfa görünürlüğünün son
  değiştiği an tutulur (`window.__doeVis`): kare içinde değişmediyse kare
  ölçüme girer ve `spike` satırı `freeze: true` ile yazılır. 0,5 sn'yi aşan
  kareler ayrı kotadan yazılır ve o pencerede ölçülen parçaların en kötüsünü
  taşır (`parts_max`: `tasarim:yer`, `tasarim:taslak`, `tasarim:sahne`,
  `tasarim:hucre`). Tarayıcı çizimi kendiliğinden yavaşlatırsa (pencere örtülü)
  bu da donma görünür; bölümleri küçük olur.
- **Ölçülmedi:** gerçek telefonda fps. Sunucuda yazılımsal OpenGL (llvmpipe) ile
  çalıştı; telefonda ölçüm sıradaki iş.

### Kontroller

| | Dokunmatik | Masaüstü |
|---|---|---|
| Kaydır | tek parmak sürükle | sol tık sürükle · WASD / oklar |
| Döndür | iki parmak çevir | sağ tık sürükle · Q / E |
| Yakınlaş | iki parmak çimdik | tekerlek |
| Kuzeye dön | pusula (K) | pusula (K) |
| Geri al / yinele | düğmeler | Ctrl+Z / Ctrl+Y |
| Duraklat | II | Boşluk |

---

## 4. Açık kalanlar

- Telefonda gerçek fps ölçümü; gerekirse çözünürlük ölçekleme (prototipte uyarlanabilir
  piksel oranı vardı).
- Yaşam modülü (prototipte vardı, simülasyonda henüz yok — insan yolu, docs/03 §5).
- Anten modülü (prototipte vardı, simülasyonda yok).
- Kayıt/yükleme (docs/04 §2.2) ve "çevrimdışı ilerleme yok" kuralının kayıtla birlikte
  uygulanması.


## Arayüz ölçeği (2026-12-10)

Yazılar mobilde çok küçüktü (1080 mantıksal genişlikte 30 px ≈ 390 px'lik telefonda
11 px). Kök pencerenin `content_scale_factor`'ı tüm 2B arayüzü (yazı, düğme, panel)
birlikte büyütür; 3B görünüm etkilenmez. Ana menüde "Yazı boyutu" A−/A+ ile
%100–%250; cihazda `user://ayarlar.cfg`'de saklanır (kayda/tekrara girmez).
Varsayılan 2×, ama mantıksal genişlik 600'ün altına inmesin diye dar telefonda
1,75×. Dar ekranda (mantıksal < 760) alt çubuk 2×2 düğmeye, inşaat listesinin sıra
düğmeleri metnin altına iner; sabit genişlikli paneller ekrana sığacak kadar daralır.
Bilgi kutusunun en altında "N modül durdu" için hep yer tutan bir satır vardır
(gelip gidince üstteki yazılar kaymaz). Satıra dokununca "Duran modüller"
penceresi açılır: modül ve durma sebebi; satıra dokununca o modülün incelemesi.

## Bilgi penceresi (2026-12-10)

Bilgi kutusundaki ayrıntılar sekmeli bir pencereye taşındı; kutuda depo çubukları
kalır. Hangi sekmenin açılacağı dokunulan yere bağlı:

- **Kasa** — Kredi satırı. Bakiye, kredi hattı, sabit giderler, 7 günlük döküm.
- **Güç ve Isı** — Güç ya da Isı satırı. Şimdiki ve tam kapasite güç/ısı dengesi;
  modül tipine göre adet, güç tüketimi ve ısı; üreticiler (güneşte/ortalama),
  bataryalar (kapasite, şarj hızı), radyatörler (atım).
- **Yörünge** — saat satırı. İrtifa ve hedef (▼/▲ ile ayarlanır), durum (itki
  yeterli mi, değilse düşüşe kalan süre), hava yoğunluğu, sürüklenme, itki,
  itici sayısı, itki yakıtı stoğu ve günlük tüketimi, Dünya fiyat farkı, gölge,
  kütle ve sürüklenme alanı, eşikler.
- **Depo** — depo çubukları. Depo modülü tipine göre adet ve kapasite, kaynak
  başına doluluk çubukları. Aynı depoda duran kaynaklar bir gruptur: çubuklar
  solda, depo kurma "+"sı sağda yalnız düğme genişliğinde bir sütunda; deponun
  adedi ("Ambar ×3 · Büyük ×4") grubun en altında tam genişlikte ayrı bir
  satırdır (2026-12-28: adet "+"nın altındayken sütunu genişletip çubukları
  sıkıştırıyordu). Grupta iki depo tipi varsa (asteroitte Ambar ve Genel Ambar)
  her "+"nın altında kısa adı yazar.

**"+" düğmeleri tasarım menüsüyle aynı kurala bakar (2026-12-28).** Sayfalardaki
"+" yalnız o istasyonun tasarım menüsünde bulunan modülde görünür: kilidi açık,
tek araştırmayla açılan ya da açılmasına tek adım kalan (menüde soluk). Menüde
olmayan modülün (ön koşul modülü hiç kurulmamış ve o da kilitli: Karbonil'den
önce Dökümhane, Makine Atölyesi, PGM Ayrıştırıcı; PGM'den önce Elektronik
Fabrikası) ne satırı ne "+"sı vardır; istasyonda duran modülün satırı (adet,
tarif) her durumda kalır. Kural tek yerdedir (`_menu_ok`); menü ve sayfalar onu
kullanır. Sorgu her yenilemede baştan yapılır, sonucu saklanmaz: kilidi açılan
modül aynı karede görünür. Bu ucuzdur, çünkü kilit sorguları yalnız lisans,
araştırma ve kilometre taşı listesine bakar; modül listesi taranmaz (docs/13,
2026-12-28).

## Oyunun amacı, kazanma ölçütü ve ekonomi (Akin, 2026-12-31)

Bu bölüm karar kaydıdır; **hiçbiri henüz kodda değil.** Çeliştiği yerde
`05-yol-haritasi.md` D5b'nin ("tam otonom 3. seviye operasyon") ve bu belgenin
§1 "Gelir dalları" satırının önüne geçer. D6 (tek skor = süre) aynen kalır.

**Amaç (Akin):** *"Oyunun amacı bağımsızlık değil. Dünyanın enerji ve hammadde
ihtiyaçlarını çok büyük ölçekte, insana ihtiyaç duymadan sağlamak, çok büyük bir
endüstriyel imparatorluk kurmak."* Kazanma belli üretim sayılarına ulaşmaktır,
skor süredir: *"Beklersen elbette her şey daha kolay ama o zaman kötü skor elde
edersin."* Kaybetmek zordur; üssün irtifa kaybedip düşmesi gerekir. Oynanmış
oyunların ortalaması ve en iyi skorla, bulunulan yıla göre karşılaştırma
gösterilebilir. Kayıtlardaki para ve bilim fazlası tasarım kusuru değil denge
işidir; denge testlerle kurulacak.

### Kararlar

1. **Kazanma ölçütü üç hedeftir: PGM, nikel, enerji.** Demir, alüminyum ve
   nadir toprak hedef değildir. Gerekçe: Dünya'ya yalnız kilosu pahalı olan
   iner, bir de enerji. Demir ve alüminyum Dünya'da bol (demir kaynağı 260
   milyar ton; alüminyumun darboğazı cevher değil elektrik), nadir toprak
   asteroitte fakir. Dökme malzeme uzayda kalır ve yapıya dönüşür.
2. **Enerji GEO'daki güneş uydularıyla başlar.** Uydu mevcut üç mamulden
   (Yapı Elemanı, Mekanizma, Elektronik) yapılır; yeni hammadde yok. Yerdeki
   alıcılar ve aktarma uyduları mekanik değildir: bir istatistik satırı ya da
   statik görsel. Merkür üssü ve kızakla fırlatılan Dyson sürüsü sonraki
   aşamadır (kazanma sonrasının açık uçlu hedefi olabilir; docs/07'deki
   `enj_sps` → `enj_swarm` → `enj_giga` sırasıyla uyumlu). L1 gölgeliği kapsam
   dışı: enerji değil iklim hedefi.
3. **Şafak alçak yörüngede kalır; taşıma mekaniği yok.** Yakıt, komponent,
   bilim ve insanlar orada; insanın en rahat yaşadığı yer (ISS'te yıllık doz
   110–230 mSv, derin uzayda kalkansız 400–1.100 mSv). Gölgedeki güç ihtiyacını
   ilk GEO güneş uyduları karşılar. Pil erken oyunun kısıtıdır, uydular geldikçe
   önemini yitirir; dev pil eklenmez. Madenler zaten sürekli güneştedir.
4. **Metaller: Demir ve Nikel.** Fe-Ni Tanesi ve Saf Metal kalkar. Manyetik
   Ayırıcı ile Karbonil Rafinerisi tek **Metal Rafinerisi** olur: regoliti alır,
   asteroidin metal tenörüne göre demir ve nikel verir (kabaca %90 / %10; sayı
   testten). Kobalt yok. Akin: *"Önce regolit rafine edilsin, demir nikel kobalt
   ayrılsın (kobalt hiç olmasa da olur) sonra kim ne kullanıyorsa onu
   kullansın."* Yapı Elemanı ve Mekanizma demirden yapılır; Elektronik nikel,
   PGM ve nadir toprak kullanır (nadir toprak bu yüzden oyunda kalır). Dünya'ya
   nikel satılır; demir de satılabilir ama ucuzdur, fazlasını tutmaya gerek
   yoktur. Ham karışımı tüketiciye girdi yapan tarif reddedildi ("çok kafa
   karıştırıcı").
5. **Gelir rolleri.**
   - *Yakıt:* günlük satışı sınırlı; sınırın üstünde fiyat düşer, toplam kazanç
     pek değişmez. Erken oyunda anlamlı gelir; üs büyüdükçe kendi ihtiyacımıza
     gider.
   - *Nikel ve enerji:* kalıcı gelir; ikisi de büyük organizasyon ister. Başta
     çok kârlı, toplam satış arttıkça fiyat düşer ama hep kârlı kalır.
   - *Demir:* büyük modüllerin komponentlerine girer; ölçek ekonomisinin yapı
     taşı.
   - *Komponent satışı kârlı olmaz.* Ama kendi komponentini üretmeden büyük
     ekonomi kurmak çok zor olmalı.
   - *Kaldıraç:* Dünya'dan sipariş pahalı, satış ucuz; çünkü uzaya ağırlık
     çıkarmak pahalı.
6. **Ağırlık ve sipariş gösterimi.** Yapı elemanı ağır, mekanizma orta,
   elektronik hafif olur; kapsüle az yapı elemanı, çok elektronik sığar. Böylece
   ilk zorlanan yapı elemanı üretimidir. Bunu oyuncuya metin değil sayı söyler:
   sipariş içeriği **yeni popup açmadan** İnşaat sırasında ve Kasa'da kilo,
   kapsül sayısı ve taşıma bedeliyle görünür (otomatik sipariş kullanan oyuncu
   Kasa'daki gider satırından görür). Bugünkü veri ayırt etmiyor: kargo hacmi
   3 / 5 / 2, kapsül 300 hacim + 5.000 ₢. Örnek (yapı 100 kg, mekanizma 20 kg,
   elektronik 5 kg ile):

   ```
   Sipariş · 5 kapsül · 39.000 ₢
   Yapı Elemanı  10 adet · 1.000 kg · mal 1.000 · taşıma 20.000
   Mekanizma     10 adet ·   200 kg · mal 4.000 · taşıma  4.000
   Elektronik    10 adet ·    50 kg · mal 9.000 · taşıma  1.000
   ```

7. **Zafer için üç hedefin üçü de dolmalı** (Akin: "Üçü de olsun hadi"). Tek
   hedef enerji seçeneği konuşuldu, seçilmedi: amacın hammadde yarısı
   ölçülmeden kalırdı.
8. **Hedef ekranı.** Tek "Hedef" ekranında üç satır. Ölçüm metallerde son 12
   ayda Dünya'ya satılan miktar, enerjide o an aktarılan güç. Her hedef dolunca
   ara başarı penceresi (yıl, ortalama, en iyi); üçü dolunca zafer ekranı ve
   "Devam et". Bugün yalnız kredi kaydediliyor; teslim edilen kütle tutulmuyor,
   eklenecek. **Bitiş sırası karar değildir:** hedef sayılarının ve dengenin
   doğal sonucudur; sayılar veride durur, sırayı değiştirmek için oynanır.

   ```
   DÜNYA'YA TESLİMAT · son 12 ay            Yıl 2047

   PGM             ▓▓▓▓▓▓▓▓░░   320 / 400 t        %80
   Nikel           ▓▓▓▓░░░░░░   1,2 / 3 Mt         %40
   Enerji          ░░░░░░░░░░   0 / 20.000 GW      %0

   Bu yılda ortalama oyun: %35 · en iyi: %62
   ```
9. **Enerjide zafer 20.000 GW; Kardashev 1 sonraya.** 20.000 GW insanlığın
   bugünkü tüm enerji tüketimidir (~19.000 GW; 592 EJ/yıl), yaklaşık 10.000
   uydu. İlk öneri 570 GW idi; Akin: "çok az". Kardashev 1 (Sagan tanımı
   10¹⁶ W = 10.000.000 GW, bugünün ~500 katı) zafer sonrasının ufkudur; Merkür
   ve Dyson sürüsü o aşamaya aittir. Zafer ekranında sıradaki basamak olarak
   görünür (insanlık bugün 0,73). §1 "Gelir dalları"ndaki "aday hedef:
   Kardashev I" böyle netleşti.
10. **PGM asteroitte kendi element adıyla görünür.** Her asteroide altı platin
    grubu elementinden biri düşer (platin, paladyum, rodyum, rutenyum, iridyum,
    osmiyum); keşifte "Platin (PGM) ‰3" yazar. Rafineri, depo ve satış aynı:
    hangi element olursa olsun PGM çıkar. Ad yalnız görünüştür. Altın,
    germanyum gibi diğer demir-seven elementler **eklenmez** (yalnız satılan
    ikinci bir mal yeni karar getirmez). Uranyum kaynağı da yok: asteroitte
    milyarda 8, Dünya kabuğunun ~200'de biri.

### Açık kalanlar

- **Hedef sayıları** (PGM ve nikel öneri; testlerle kesinleşecek): 2050
  tüketiminde sabit, PGM %100 ≈ 400 t/yıl, nikel %50 ≈ 3 milyon t/yıl. Enerji
  20.000 GW (karar 9). Dayanak: PGM maden üretimi ~400 t/yıl; nikel 2024'te 3,7
  milyon t. Bugünkü PGM tenörü (binde 1–4) gerçeğin ~100 katı; bu tenörle PGM
  hedefi üç Dev modülle biter. Yılda 3 milyon ton nikel, %10 nikel oranıyla
  ~27 milyon ton demir yan ürünü demektir; 20.000 GW'lık uyduların yapısına
  birkaç yılda yeter.
- **Güneş dizisinin ve aktarım modülünün bedeli:** yer tutucu sayılarla kondu
  (bkz. "Güneş Kuşağı: güç üssü"); denge testlerinde kesinleşir. Dayanak:
  ESA'ya göre uydu başına ~2 GW ve binlerce ton.
- **Satış fiyatı sayıları:** yakıtın günlük sınırı, nikel ve enerjinin taban
  fiyatı. Bugünkü kural birkaç ton satınca fiyatı yarıya indiriyor; milyon
  tonluk hedefte çöker.

### Önerilen uygulama sırası

1. Ağırlıklar ve sipariş gösterimi. **Yapıldı (2026-12-31), aşağıda.**
2. Demir, Nikel ve Metal Rafinerisi. **Yapıldı (2026-12-31), aşağıda.**
3. Dünya'ya teslimat sayacı ve hedef ekranı. **Yapıldı (2026-12-31), aşağıda.**
4. Güneş uydusu. **Yapıldı (2026-12-31); 2027-01-01'de yerini Güneş Kuşağı güç
   üssü aldı, ikisi de aşağıda.**
5. Denge testleri.

### Adım 1 yapıldı: ağırlıklar ve sipariş gösterimi (2026-12-31)

**Sayılar (varsayılan; denge testlerinde değişebilir).** Kalkış ağırlığı
`data/resources.json` içinde `launch_kg`: yapı elemanı 20 kg, mekanizma 4 kg,
elektronik 1 kg. Karar 6'daki örnek oranı (100 : 20 : 5) korundu, beşte birine
ölçeklendi; kapsül 300 kg ve su ekonomisi yerinde kalsın diye. Bir kapsüle 15
yapı elemanı, 75 mekanizma ya da 300 elektronik sığar. Örnek oranla (yapı 100 kg)
kapsüle 3 yapı elemanı sığardı; açılış üssünün 122 yapı elemanı 41 kapsül,
yalnız taşıması 205.000 ₢ ederdi (başlangıç kredisi 195.000).

**Ağırlık ayrı, hacim ayrı.** `launch_kg` yalnız Dünya'dan kalkan kapsülü ve
Dünya yük gemisini sınırlar. Gemi ambarı, alıcı gemi ve Şafak'tan madene giden
kapsül eski hacimle (`payload` 3 / 5 / 2) dolar; maden lojistiği değişmedi.
Tarif kütleleri (3 kg metal → 1 yapı elemanı) Demir/Nikel adımına bırakıldı.

**Sipariş.** Eksik çoğu zaman tek kapsüle sığmaz. "Sipariş" düğmesi artık
gereken bütün kapsülleri ısmarlar (`Sim.capsule_split`): her kapsül ayrı
sipariştir, karışık yüklenir (elektronik son kapsüle kalmaz), iskeleye sırayla
yanaşır. Depoya sığmayan ve krediye yetmeyen kısım ısmarlanmaz.

**Gösterim (yeni popup yok).**

- İnşaat sırası özeti: `Eksik ▦122 ❂21 ⌁21 · 9 kapsül · ~84,5k ₢`.
- ● açılınca döküm tablosu (ısmarlanacak olan): kalem başına adet, kg, mal ₢,
  taşıma ₢; altında toplam. Taşıma bedeli kalemlere ağırlık payıyla yazılır.
  Düğme: `Sipariş ver · 4 kapsül · 51,3k ₢`.
- Kasa: mal ve taşıma ayrı gider satırı (`Bileşen siparişi` / `Bileşen
  taşıması`, su ve yakıtta da); taşıma satırının altında `sefer · yük`
  (`4 · 905 kg`). Otomatik sipariş kullanan oyuncu buradan görür. Bileşen
  taşıması bileşen siparişi gibi yatırımdır, günlük işletme gelirine girmez.

**Ölçüm (referans çözüm, `tests/slice_solution.gd`).** Aynı 122 / 37 / 36 yapı
taşı artık 3 değil 9 kapsülle gelir: bileşen malı 59.400 ₢, taşıması 45.000 ₢
(önce 15.000). Yakıt hedefine varış 1.257 → 1.705 tick; harcama 151.249 →
181.123 ₢ (bütçe 195.000, kalan ~14.000). Açılış daha pahalı ve daha yavaş;
bu istenen yöndür ama pay dar, başlangıç kredisi denge testlerinde ele alınır.

### Adım 2 yapıldı: Demir, Nikel ve Metal Rafinerisi (2026-12-31)

**Ne kalktı, ne geldi.** Fe-Ni Tanesi ve Saf Metal kaynakları, Manyetik Ayırıcı
ve Karbonil Rafinerisi modülleri, "Manyetik ayırma" ile "Karbonil arıtma"
araştırmaları kalktı. Yerlerine `iron` (Demir) ve `nickel` (Nikel) kaynakları,
tek **Metal Rafinerisi** (`metal_refinery`, yalnız madende) ve tek araştırma
**Metal rafinasyonu** (`mad_metal`, Spektroskopi II'den sonra) geldi. Zincir bir
adım kısaldı:

```
önce : kazıcı → Manyetik Ayırıcı → Fe-Ni → (gemi) → Karbonil → Saf Metal → dökümhane
şimdi: kazıcı → Metal Rafinerisi → Demir + Nikel → (gemi) → dökümhane / elektronik / satış
```

**Demir ve nikel payı.** Rafineri regolitin metalini adayın tenörüyle ikiye
ayırır. Metalin binde 60–140'ı nikeldir (`scenario.json` `nickel_share_permille`),
kalanı demir; pay adaydan adaya değişir, kartta ve haritada ayrı satır olarak
görünür ("Demir %23 · Nikel %3,1"). Karbon girdisi yok (M-tipinde karbon az;
ikinci bir rafineri şartı olurdu).

**Kim neyi kullanır.** Ham karışım hiçbir tüketiciye girmez (karar 4).

| Mamul | Tarif | Yer |
|---|---|---|
| Yapı Elemanı | 20 kg demir (Dökümhane) ya da 20 kg karbon (Kompozit Atölyesi) | Şafak |
| Mekanizma | 4 kg demir (Makine Atölyesi) | Şafak |
| Elektronik | 0,88 kg nikel + 0,02 kg PGM + 0,1 kg nadir toprak | Şafak |

Tarifin kütlesi yapı taşının kalkış ağırlığıdır (20 / 4 / 1 kg; Adım 1).
Önceki tarifler 3 kg ve 2 kg metal, 4 kg karbondu. Kompozit de 20 kg'a çıktı;
yoksa bir C-tipi maden hattı M-tipi demir hattından çok yapı elemanı verir,
demir "ölçeğin yapı taşı" (karar 5) olamazdı. Bugünkü sayılarla bir kazıcı
hattı günde 2.880 kg regolit işler: M-tipinde 620–1.220 kg demir (31–61 yapı
elemanı) ve 43–180 kg nikel, C-tipinde 86–346 kg karbon (4–17 yapı elemanı).
Bir Dökümhane günde 72 yapı elemanı basar: bir maden hattı onu yarı yarıya
besler.

**Satış (yer tutucu; denge adımında).** Nikel 120 ₢/kg (derinlik 1.000 kg),
demir 2 ₢/kg (derinlik 5.000 kg). Eski Saf Metal 15, Fe-Ni 8 ₢/kg idi; bir
maden hattının metal geliri yaklaşık aynı kaldı ama artık nikelden gelir.

**Lojistik.** "Fe-Ni tanesi" sınır grubu kalktı; demir ve nikel "İşlenmiş
malzemeler" grubundadır (dört grup kaldı).

**Eski kayıt.** Yüklenir: madendeki Ayırıcı ve Karbonil Metal Rafinerisi olur,
Şafak'taki Karbonil omurgaya döner (orada kurulamaz), depodaki Fe-Ni ve Saf
Metal demire eklenir, iki eski araştırmadan biri bitmişse Metal rafinasyonu
bitmiş sayılır (`Sim.RETIRED_TWINS`, `RETIRED_RESOURCES`, `RETIRED_SCIENCE`).

**Harita (aynı gün).** Asteroit adayları artık kuşağın içinde (2,2–3,2 AU) ve
kuşak noktalarıyla aynı Kepler bağıntısıyla döner: tur 3–6 yıl. Önce Güneş'in
çevresini kalkış penceresinin periyoduyla (4–7 gün) dolanıyorlardı. Pencere
oyun kuralı olarak aynı kaldı; haritada yazı ve hat rengiyle görünür, adayın
haritadaki yeriyle bağlı değildir.

### Adım 3 yapıldı: Dünya'ya teslimat sayacı ve hedef ekranı (2026-12-31)

**Sayaç.** Alıcı geminin Şafak'tan götürdüğü her kaynak sayılır
(`Sim._buyer_sell` → `_note_delivery`). Kaynak başına 13 ay kutusu tutulur
(bir ay = 365 gün / 12 = 43.800 tick); `delivered_year(kaynak)` son 12 ayın
kayan toplamıdır: en eski ayın, süren ayın geçen kısmı kadarı pencereden çıkmış
sayılır. Oyun boyu toplam da tutulur (`delivered_total`). Yakıt hattından
satılan akışkanlar sayılmaz; hedeflerde zaten yoklar.

**Hedefler.** Sayılar `data/scenario.json` içinde `goals` altında durur:
PGM 400 t/yıl, nikel 3 Mt/yıl, enerji 20.000 GW (ilk ikisi öneri; denge
testlerinde kesinleşir). `Sim.goal_ids / goal_target / goal_value /
goal_permille / goal_met_tick / won_tick`. Enerjinin ölçüsü Dünya'ya o an
aktarılan güçtür; güneş uydusu (adım 4) gelene kadar 0'dır.

**Varsayılanlar (karar değil, değiştirilebilir).**

- Ulaşılan hedef ulaşılmış kalır: 12 aylık teslimat sonradan düşse de geri
  alınmaz. Zafer anı son hedefin dolduğu andır; skor o ana kadar geçen süredir.
- Hedefe ancak satış anında ulaşılır (sayaç yalnız o zaman artar).
- Kazanınca oyun durmaz; pencere kapanır, oyun sürer.

**Ekran.** Bilgi penceresinin ilk sekmesi "Hedef": üç satır (ad, çubuk,
"130 / 400 t · %33"), ulaşılan hedefte ✓ ve tarih; altta geçen süre. Bilgi
kutusunda kredinin üstünde tek satır özet ("◎ PGM %33 · Ni %40 · ⚡ %0 ›"),
dokununca Hedef sekmesi. Yeni ulaşılan hedefte pencere açılır ("PGM hedefine
ulaşıldı", üç hedefin durumu, geçen süre); üçü dolunca "Zafer" penceresi.
Hızlı ileri sarma hedefe ulaşılınca durur. Kayıt yüklenince ve yeni oyunda
pencere açılmaz.

**Yapılmadı.** "Bu yılda ortalama oyun / en iyi" satırı: oyunlar arası
istatistik kaynağı yok. Pazar derinliği (nikel 1.000 kg, PGM 10 kg) hedeflerin
çok altında; fiyat ve hedef dengesi adım 5'in işi.

### Adım 4 yapıldı: güneş uydusu (2026-12-31)

> Bu bölümdeki hat, sayaç ve fiyat birimi 2027-01-01'de kaldırıldı; geçerli
> kural bir sonraki bölümdedir ("Güneş Kuşağı: güç üssü"). Bilim düğümü
> `enj_sps` ve gelirin gün başında yatması aynı kaldı.

**Modül.** "Güneş Uydusu Hattı" (`sps_yard`, yalnız Şafak, İmalat): 6 yapı
elemanı + 3 mekanizma + 2 elektronik → 2 saatte GEO'da 1 MW (karar 2: yalnız üç
mamul). Girdi oranı bir Dökümhane, bir Makine Atölyesi ve bir Elektronik
Fabrikasının günlük çıktısıdır (72 / 36 / 24); bir hat günde 12 MW ekler. Uydu
ayrı bir nesne değildir, depoya girmez: hattın her çevrimi `Sim.geo_mw`
sayacını artırır ve güç kalıcıdır (`ProcessDef.launch_mw`, `Flow.launched`).
Boylar: Büyük 10 MW, Dev 100 MW, Devasa 1.000 MW/çevrim (aile `uydu`; kilitler
`rob_truss`, `rob_swarm`, `mal_beam_fab`). 20.000 GW ≈ 12 milyon ton yapı
elemanı; tek Devasa hat yılda ~4.400 GW ekler.

**Bilim.** Yeni düğüm `enj_sps` "Güneş enerjisi uydusu" (enerji, III. kademe,
Güç laboratuvarı; ön koşul İnce film güneş hücresi ve Modüler kafes montajı).

**Gelir.** Gün başında yatar: güç × günlük fiyat (`sale:energy`, Kasa'da
"Satış: Enerji"). Fiyat ₢/MW·gün: `taban + (ilk − taban) × yarı / (yarı + MW)`;
`data/scenario.json` `energy`: ilk 60, taban 6, yarı 2.000 MW. Güç arttıkça
fiyat düşer ama gelir hep artar (karar 5). Sayılar öneridir.

**Hedef.** Enerji hedefinin ölçüsü `geo_mw` (birim MW; hedef 20.000.000 MW).
Hedefe gün başında bakılır. Hedef sekmesinde değer kendi birimiyle yazılır
("12 MW / 20 TW"), altında gelir ve hatların günlük hızı.

**Yapılmadı.**

- Karar 3'ün ikinci yarısı: "gölgedeki güç ihtiyacını ilk GEO uyduları
  karşılar". Güç hesabı, Güç ve Isı sayfası ve bilgi kutusu gece/gündüz
  varsayımını sekiz ayrı yerde kullanıyor; ayrı bir iş.
- GEO'ya taşıma için yakıt girdisi yok (karar 2: yeni girdi yok).
- Uydunun 3B görüntüsü ya da haritada işareti yok; yalnız Hedef satırı.

### Güneş Kuşağı: güç üssü (Akin, 2027-01-01)

**Neden.** Adım 4'ün hattı yavandı: görünmeyen uydu üretirken Şafak'ın bütün
bileşenlerini sessizce yiyor, başka inşaata bir şey bırakmıyordu; enerjinin
kendi yeri, ekranı ve kararı yoktu. Akin: "maden üssü gibi görsel hale
getirsek? Yeni bir şey yok, sadece enerji ile ilgili modüllerin eklenebildiği,
kendi lojistik kuralları kendi ekranları olan bir üs."

**Üs tipi.** `Sim.BaseType { HOME, MINE, POWER }`. Tip yerden türer
(`base_type()`, `is_home()`, `is_mine()`, `is_power()`), kayda girmez.
`site_kind()` modül tanımlarındaki adı verir: "leo" / "nea" / "power"
(`ModuleDef.sites`). "Şafak değilse asteroittir" varsayan yerler tipe bakar:
kaya, tenör ve liman yönü `is_mine()`; gölgesizlik "leo değil".

**Yer.** `data/scenario.json` `power_sites`; şimdilik tek yer: GEO ("Güneş
Kuşağı", jeosenkron yörünge). Yer, asteroit adaylarıyla aynı sınıftandır
(`NeaTarget.power`): Δv 3,9 km/s, yol 5 sa 20 dk, pencere hep açık, güneş
katsayısı 1,0, kök `belt_core`; `enj_sps` araştırılınca haritada (Dünya ve Ay
görünümü) belirir. Başka yörünge (L1, Merkür, Güneş çevresi) yeni bir satırdır:
katsayı (`sun_permille`), yol ve görüntü (`view_km`) değişir, kural aynı kalır.

**Kurulum.** Maden üssü gibi: robotik kollu gemi gider, Kuşak Çekirdeği'ni
açar, Şafak'a döner. Gemi limanı kurulmaz: taşınacak mal yok, limanın 9×9 gemi
alanı da büyük dizilere yer bırakmıyordu. Yapı taşları Şafak'tan kapsülle
kendiliğinden gelir (maden üsleriyle aynı kural); bedeli depodan büyük olan
modül kapsül kapsül ödenir. Üste insan, yakıt, maden ve imalat yok.

**Modüller (yalnız güç üssünde).**

- Kuşak Çekirdeği (`belt_core`): kök; kendi paneli, radyatörü, 2 robotu ve
  küçük bir deposu var.
- Güneş Dizisi (`sps_array`): 1 GW; 60 yapı elemanı, 15 mekanizma, 25 elektronik.
- Aktarım Modülü (`sps_beam`): 10 GW kapasite; 30 / 20 / 50.
- Boylar (aile `kusak`; kapasite ×10, bedel ×7): Büyük, Dev, Devasa. Devasa
  dizi 1 TW, Devasa aktarım 10 TW. Kilitler `rob_truss`, `rob_swarm`,
  `mal_beam_fab`.
- Omurga, ambar, panel, radyatör, robot istasyonu ve kapsül iskelesi de kurulur.

Dizinin ve aktarımın gücü istasyonun Wh/tick güç hattına girmez; MW olarak ayrı
toplanır (`Sim.array_mw`, `Sim.beam_mw`).

**Zincir.** Üretilen = diziler × güneş katsayısı. Gönderilen = üretilenle
aktarım kapasitesinin küçüğü; fazlası boşa gider. Dünya'ya inen = gönderilen ×
verim. Verimin tabanı %30 (`energy.eff_permille`). Enerji dalındaki iki yeni
düğüm artırır: "Faz dizili verici" (`enj_beam`) ve "Doğrultucu anten"
(`enj_rectenna`), üçer seviye, seviye başına +10 puan; en çok %90 (etki türü
`beam`).

**Gelir ve hedef.** İkisinin de ölçüsü Dünya'ya inen güçtür
(`Sim.earth_mw()`). Fiyatın birimi ₢ / GW·gün oldu (ilk 12.000, taban 300,
yarı 5 GW); eğri aynı. Sayılar yer tutucudur, adım 5'te dengelenir.

**Ekranlar.** Harita: altın güneş simgesi ve halka; dokununca yol bilgisi ve
"Çekirdek gemisi gönder". Üs: kaya yok; Dünya bütün küre olarak üssün arkasında
durur (35.786 km; üs jeosenkron olduğu için Dünya dönmez), gölge yok. Bilgi
penceresinde "Yörünge" sekmesi "Kuşak" olur: zincirin sayıları, boşa giden güç
ve iki modülün kurma satırı. Yakıt, Maden ve İmalat sekmeleri gizlenir. Hedef
sekmesinde Enerji satırının altında gelir, verim ve darboğaz yazar.

**Kaldırılan.** Güneş Uydusu Hattı (`sps_yard`), `ProcessDef.launch_mw`,
`Flow.launched`, `Sim.geo_mw`. Eski kayıttaki hat ve sayaç yüklenmez.

**Güç Alıcısı (2027-01-01).** Üsler kuşaktan gölgesiz güç alır. Modül
`rectenna` (Şafak'ta ve maden üssünde; güç üssünde kurulmaz), kilidi `enj_sps`,
boyları `sanayi` ailesinden. `ModuleDef.power_beam` (Wh/dk): alıcının tam
gücü, 600 kW.

- *Paylaşım:* kuşaktan inen güç (`Sim.belt_out_mw`: gönderilen × verim) önce
  alıcılara, kalanı Dünya'ya gider (`earth_mw = belt_out_mw - beam_used_mw`;
  üslerin çektiği MW'a yukarı yuvarlanır). Kuşak yetmezse bütün alıcılar aynı
  oranda az alır: `Sim.beam_share` (binde, yalnız dünyada, kayda girer).
- *Güç hesabı:* alıcının gücü gece gündüz sabittir (`Flow._beam`). Şafak'ta
  gölgede yük önce alıcıdan, yetmeyeni bataryadan karşılanır; alıcısı yeten
  istasyon bataryasız da kararmaz. Maden üssünde panele eklenir.
- *Güncelleme:* pay başka istasyonun modüllerine bağlıdır (dizi, aktarım, verim
  bilimi, öteki alıcılar). Çizelge her karardan sonra payı yeniden hesaplar
  (`Timeline._beam`); değiştiyse alıcısı olan istasyonların akışı yenilenir.
  Adım boyu sonucu değiştirmez (test_belt "alici").
- *Ekran:* Güç ve Isı sayfasında "Güneş Kuşağı'ndan" satırı (gelen güç, kuşak
  yetmiyorsa oranı), "Kuşak ▸" düğmesi (güç üssünün Kuşak sekmesine geçer) ve
  alıcı kurma satırı. Kuşak tablosunda "Üslerin alıcıları" satırı.

**Yapılmadı.**

- Başka yörüngelerde güç üssü (veri yolu hazır, yer eklenmedi).
- Denge: dizi, aktarım ve alıcı bedelleri, fiyat, 20 TW'a giden süre.

## Tek bilim: Dünya ve Yörünge ayrımı kalktı (Akin, 2026-12-31)

**Neden.** Araştırmanın yeri düğüme yapışıktı: 50 düğümün 13'ü yalnız Dünya'da,
28'i yalnız yörüngede, 9'u önce Dünya sonra yörüngede araştırılıyordu ve oyuncu
hiçbirinde yeri seçmiyordu. Ayrım karar verdirmiyor, yalnız takip yükü
getiriyordu: iki sıra, yere göre sekmeler, sıra değiştiren iki aşamalı düğümler,
ayrı dengelenecek iki hız.

**Kural.**

- **Tek puan, tek sıra, tek ağaç.** Dünya ARGE enstitüsü (kredi → puan) ve
  yörünge ARGE çekirdekleri (otonomi + araştırmacılar) aynı sıraya puan verir.
  Puan sıradaki ilk araştırılabilir düğüme gider.
- **Laboratuvar şartı düğümde kalır** (`science.json` `addon`). 50 düğümün 32'si
  bir laboratuvar ister; laboratuvar bir ARGE çekirdeğine bağlı olmalıdır.
  Üs kurmakla bilimin bağı budur. Kalan 18 düğüme herhangi bir puan kaynağı
  yeter (yalnız enstitü de olur).
- **Aşama yok.** İki aşamalı 9 düğüm tek düğüm oldu: bedelleri yarıya indi
  (her aşama tam bedel istiyordu), şartları yörünge aşamasının laboratuvarı.
- **Laboratuvar bonusu** (%50) düğümün alanında bağlı laboratuvar varsa toplam
  puana uygulanır; önce yalnız yörünge puanına uygulanıyordu.
- **Enstitü** sırada araştırılabilecek bir şey olduğu sürece bütçesini harcar;
  önce yalnız Dünya düğümleri için harcıyordu. Kredi artık her araştırmayı
  hızlandırır; tavanı enstitü seviyesidir (500 / 1.200 / 2.500 ₢/sa →
  50 / 120 / 250 puan/sa). Çekirdek 15, araştırmacı başına 60 puan/sa verir.

**Ekran.** Bilim ekranında iki sekme kaldı: Araştırma ve Keşif. Araştırma
sekmesinde tek kaynak kutusu (enstitü satırı, yörünge satırı, laboratuvarlar),
tek sıra ve bütün düğümlerin ağacı var; başka sekmenin ön koşulunu gösteren
"gölge" kartlar kalktı. Üst satır tek hız yazar. İş gücü bölümü iki sekmede de
durur.

**Kod.** `Sim.research_queue` tek dizi, `research_rate` tek sayı;
`research_stage` ve `ScienceStage` kalktı; `ScienceNode.addon`,
`Sim._lab_blocker`, `Sim.has_research_source`. Zaman çizelgesi tek araştırma
yürütür (`Timeline._study`).

**Eski kayıt.** Yüklenir: iki sıra tek sıraya eklenir (önce Dünya'nınki), aşama
sayacı okunmaz, süren seviyenin puanı kalır.

**Denge.** "Bilimler çok çabuk bitiyor" sorunu artık tek yerden ayarlanır
(`tier_cost`, enstitü tavanı, çekirdek puanı). Bu adımda sayılar değişmedi;
denge adımına bırakıldı.

## Enerji yetmeyince herkes aynı oranda kısılır (Akin, 2027-01-02)

**Sorun.** Güç yetmediğinde pay modül sırasıyla dağıtılıyordu (önce kurulan önce
alır): sona kalan modül tamamen duruyordu. Duran çoğu kez birkaç kW harcayan
Yakıt Deposu (satış) oluyordu; gelir kesiliyor, oyun borca giriyordu. Ekran da
yanıltıyordu: "Tam yükte ✓" yalnız ortalama panel üretimine bakıyor, pilin
gölgeyi (35 dk) taşıyıp taşımadığına bakmıyordu.

**Karar.** Güç ya da ısı bütçesi isteği karşılamıyorsa enerji (ısı) kullanan
bütün süreçler aynı oranda kısılır; hiçbiri sıra yüzünden durmaz. Hesap yine
yörünge ortalamasıdır, olay sayısı değişmez.

**Kod.** `Flow._levels` 2. adım: `_share(bütçe, istek)` oranı (`SHARE_ONE`
üzerinden, aşağı yuvarlanır); artan kırıntı 4. adımda eskisi gibi dağıtılır.
`Flow._show_procs`: güç/ısı kısıntısında aynı tipin modülleri eşit hızda
görünür. Arayüz: `_shade_need`, `_power_cause`; "Tam yükte" satırı ve pil satırı
gölge ihtiyacını gösterir, "Enerji az" rozeti nedeni ve çareyi söyler.

**Dokunulmayan.** Karartma (taban yük gece ya da gündüz karşılanmıyorsa bütün
süreçler durur) o gün aynı kaldı; aynı gün aşağıdaki kararla değişti.

## Enerji gerçekten bitmiyorsa üretim durmaz (Akin, 2027-01-02)

**İlke (Akin).** "Gerçekten enerji bitmiyorsa, üretimin de durmaması gerek."
Kısıntı tam yüke göre değil, modüllerin o an gerçekten istediği güce göre
hesaplanır (girdisi olmayan, çıkışı dolu, kapalı modül sayılmaz); "tam yük"
yalnız uyarı satırlarında geçer.

**Sorun.** Tek istisna karartmaydı: batarya gölgede taban yükü taşıyamıyorsa
(örnek: panel var, batarya yok) bütün süreçler yörüngenin tamamında, güneşli
kısımda da duruyordu.

**Karar.** Batarya gölgede taban yükü taşımıyorsa süreçler yalnız güneşte
çalışır: ortalama hız en çok 55/90 olur, gecenin açığı gündüze yazılmaz.
Bütün süreçlerin durması (karartma) yalnız üretim taban yükü gündüz de
karşılamadığında olur. Uyarı metni (Akin): "Gölgede batarya yetersiz kalıyor.
Batarya ekle."

**Kod.** `Flow._power_budget`: taban yükten artan gündüz ve gece ayrı hesaplanır
(`day_left`, `night_left`); `Flow.shade_dark` / `Sim.shade_dark` gece açığını
söyler, `brownout` yalnız `day_left < 0` iken doğrudur. Arayüz: "Karartma"
rozeti iki durumda da çıkar, açıklaması duruma göre değişir; `shade_dark` iken
"Enerji az" rozeti ayrıca gösterilmez.

## Dünya'dan alım varıştaki stoğa bakar (Akin, 2027-01-02)

**Sorun.** Su, yakıt ve gaz alımı yalnız depoya bakıyordu: yoldaki kapsül depoda
sayılıyor, tam kapsül sığmadan yenisi çıkmıyordu. Tek su tankı (365 kg) ve dört
elektrolizde (3,6 kg/dk) sipariş depo 70 kg'a inince çıkıyor, kapsül 210
dakikada (120 yol + 90 yanaşma) geliyordu: 274 dakikalık döngünün 190 dakikası
susuz.

**Karar.** Kural "kapsül vardığında depoda ne olacak" diye bakar: depodaki +
yoldaki − yol boyunca tüketilecek olan. Bu, alış çizgisinin altındaysa üst sınıra
kadar istenir; böylece aynı anda birkaç kapsül yolda olur. Tüketim, akışın o
andaki gerçek hızıdır (tam kapasite değil): tüketim durunca kural eski hâline
döner, fazla sipariş birikmez. Satış süreçleri (Yakıt Deposu, O₂ Aktarımı)
tüketim sayılmaz: satmak için Dünya'dan alınmaz. Tek sipariş depodan büyük olmaz.

**Kod.** `Flow.use_rates()`, `Sim.use_rate` (kayda girer), `Sim._buy_burn`,
`Sim._buy_want` ve `buy_lines`; hızı `Post._note_use` yazar (karardan ve
çizgilerden önce; modüller değiştiyse eski hız kalır).

**Bilinen yan etki.** Tüketim aniden durursa yoldaki kapsüller dolu depoya gelir
ve iskelede bekler (en çok yol süresince tüketilecek kadar). Çok tüketen
istasyonda iki ağızlı dok yetmeyebilir; çare ikinci dok ya da Gemi Limanı.
