# Yol Haritası ve Karar Özeti

> Ön koşul: `00`–`04` belgeleri. Bu belge onların **güncel özetidir**; çelişki varsa bu geçerlidir.
> Tarih: 2026-10-08

---

## 1. Bu Turda Kesinleşen Kararlar

| # | Konu | Karar |
|---|---|---|
| D1 | Platform | **Mobil birincil.** Masaüstü geliştirme ortamı. Çok istasyonlu, uzun kampanya UI'ı buna göre tasarlanır. (docs/04 §2.3 kapandı) |
| D2 | Çok istasyon | **Her istasyon ayrı ızgara.** İstasyonlar arası bağlantı delta-v haritasında bir hat: yakıt + gecikme. |
| D3 | Zaman ölçeği | 1 tick = 1 oyun dakikası **sabit kalır**. Uzun kampanya için **hız çarpanları artar**. |
| D4 | Kayıt | Açık — bkz. §3. |
| D5 | Perde geçişi | **Perdeler arasında eşik yok.** Bir sonraki aşama, onu mümkün kılan bileşen kurulunca başlar (ör. transfer aracı kurulunca Ay/NEA hattı açılır). Kurulan istasyon yok olmaz, çalışmaya devam eder; yanına yenileri eklenir. |
| D5b | Zafer | **Tek zafer, oyunun en sonunda:** 3. seviye kaynağa bağlı tam otonom operasyon. Ara perdelerde zafer/kilometre taşı eşiği yoktur. |
| D6 | Skor | **Tek skor**: oyunun başından zafere kadar geçen süre. |
| D7 | Seed | Seed **asteroid bileşimini** değiştirir (aday; ayrıntı 2. perdede). |
| D8 | Ay | Yatırım **tek seferlik**; fırsat penceresi açıldıktan sonra geç kalan **daha pahalı** öder. |
| D9 | Hızlar (2026-12) | Duraklat / **1× (gerçek zamanın 10 katı, saniyede 1/6 tick)** / 12× / 24× / 48× / 192× / 768× (saniyede 0/⅙/2/4/8/32/128 tick). 1×'te bir yörünge turu 9 dakika; yıldızlar, Güneş ve Dünya gerçek yörünge hızında döner (2026-12-19; önceki 1× = şimdiki 12×). |
| D10 | İlk varış noktası (2026-12) | Şafak'tan sonra haritadaki ilk hedef **Ay**. |
| D11 | Mobil geçiş (2026-12) | Haritada istasyona dokunmak ızgarasını açar; köşedeki "Harita" düğmesi geri götürür. Ekranda her an tek görünüm. |
| D12 | Sıra (2026-12) | B1, sonra Ay hattı: **B4 → B5 → B6** (Ay NPC tedarikçi; B3 asteroit madenine kadar bekler). Ayrıntı: docs/09. |

### D5'in düzelttiği şey

docs/04 §2.1, Şafak İstasyonu'nun yakıt hedefini (40.000/saat, 90 tick, ≥390 km) "1. faz
kilometre taşı" ve "faz hedefleri zinciri" olarak tarif ediyordu. **Bu yanlıştı.** Perde,
oyuncunun geçmesi gereken bir sınav değil; oyunun anlatı bölümleridir. `data/scenario.json`
içindeki `victory` bloğu bu yanlış modeli kodluyordu; 2026-12'de kaldırıldı (§4 A1).
Sim'de zafer durumu yok; yalnızca tarafsız bir istatistik kaldı (`Sim.produced`: son tick'te
hangi kaynaktan ne kadar üretildi).

Yakıt hedefinin tek meşru kullanımı **ölçüm aracı** olarak kalmasıdır: denge raporu ve
referans çözüm testi "bu yapılandırma ne kadar sürede şu üretime ulaşıyor?" sorusunu
sormaya devam edebilir. Bu bir oyun kuralı değil, bir test ölçütüdür: `tests/fuel_goal.gd`
(`FuelGoal`, eski kuralla birebir aynı hesap; denge raporu sayıları değişmedi).

---

## 2. Kesinleşmiş Çerçeve (önceki belgelerden)

- **Tür:** deterministik tedarik zinciri optimizasyon bulmacası; uzamsal fabrika değil.
- **Etkileşim:** port tabanlı modül montajı, ortak güç/ısı/madde hattı (docs/03).
- **Zaman:** sabit tick, duraklat + hız çarpanları.
- **Kapsam:** birkaç saatlik kampanya; madencilik ağırlıklı, biraz ticaret, biraz bilim (docs/04).
- **Ay:** operasyonel katman değil, NPC tedarikçi.
- **İşgücü:** iki işletme maliyeti profili (insan / robot), ayrı yönetim sistemi değil.
- **Ekonomi:** üç yapı taşı (yapı elemanı / mekanizma / elektronik), tasarla → sipariş → transit → dok → inşa.
- **Teknik:** Godot 4.7.2 + GDScript, saf tamsayı çekirdek, replay ile skor doğrulama, v1 yerel leaderboard.
- **Kapsam dışı:** çok oyunculu, tam borsa simülasyonu.

---

## 3. Kayıt: Saf Replay mi, Checkpoint mi? — KARARLAŞTI (2026-12-06)

**Saf replay:** kayıt dosyası yalnızca `seed + [(tick, eylem), ...]`. Yüklemek = simülasyonu
tick 0'dan o ana kadar headless yeniden koşturmak.

- **+** Dosya çok küçük; kayıt formatı ile skor doğrulama formatı aynı şey.
- **+** Kayıt ile gerçek oyun asla ayrışamaz.
- **−** Yükleme süresi oyun uzadıkça uzar. Kaba ölçüm (2026-10-08): bugünkü küçük
  istasyonda ~1.500 tick/sn. Birkaç saatlik kampanya on binlerce tick ve çok daha büyük
  bir sim demek → yükleme onlarca saniyeye çıkabilir.
- **−** Oyun güncellemesinde bir oran değişirse eski kayıt **farklı bir oyuna** dönüşür.
  Kayıtlar oyun sürümüne bağlanmalı.

**Checkpoint melezi:** belli aralıklarla simülasyon durumunun anlık görüntüsü + sonrasındaki
eylemler. Yükleme anında; ama durum serileştirmesinin bakımı gerekir.

**Öneri:** Skorun kaynağı her zaman eylem listesi olsun (doğrulama için şart). Hızlı
yükleme için yanına checkpoint eklenir — ama ancak yükleme süresi ölçülüp sorun olduğu
görüldüğünde.

> **KARAR (2026-12-06): ikisi birden, ayrı işler için.** Kayıt dosyası hem eylem listesini
> hem kayıt anındaki durumu taşır (`meta/save_game.gd`):
>
> ```
> { format, saved_unix, saved_at, tick,
>   replay: { scenario_id, seed, content_hash, verifiable, actions: [...] },
>   state:  Sim.to_dict() }
> ```
>
> - **Yükleme durumdan yapılır**, anında. Ölçüm beklenmedi: 2–8 tick/sn ile birkaç saatlik
>   kampanya ~40 bin tick, saf replay bugünkü küçük istasyonda bile ~30 sn sürerdi.
> - **Skor eylem listesinden doğrulanır.** Durum yalnızca bir kısayoldur.
> - **Durum listesi tek yerde:** `Sim.to_dict()`. `clone()` ve `fingerprint()` de bunun
>   üzerine kurulu; kayıt, kopya ve parmak izi birbirinden ayrışamaz.
> - **Bakım riski testle kilitli** (`tests/test_save.gd`): Sim'in her durum değişkeni kayda
>   girmeli (yeni alan unutulursa test kırılır); JSON gidiş-dönüşü aynı parmak izini ve
>   aynı yolu vermeli; eylem listesi tick 0'dan koşturulunca kayıttaki durumu üretmeli.
> - **İçerik özeti:** `data/*.json` SHA-256 özeti replay'e yazılır. Kayıt farklı içerikle
>   yüklenirse durum yine yüklenir ama koşu `verifiable = false` olur (skor tablosuna girmez).
>   Kayıttaki bir modül tipi içerikte yoksa ya da `Sim.STATE_VERSION` tutmazsa reddedilir.
> - **Güvenli yazma:** önce `.tmp`, sonra yerine taşıma; yazma yarıda kesilirse eski kayıt kalır.
> - **Yerler:** `user://saves/` → masaüstünde `%APPDATA%\Dawn of Expanse\saves\`
>   (`project.godot` özel kullanıcı klasörü). `manuel.json` + dönüşümlü `oto-1..3.json`.
>   Web'de tarayıcı deposu; oradaki kayıp riski kabul edildi.
> - **Ne zaman (2026-12, yalnızca otomatik):** elle Kaydet/Yükle yok. 5 dakikada bir;
>   tasarım modundan çıkarken; ana menüye dönerken; yeni oyun başlarken; uygulama arka plana
>   geçince, odak kaybedince ve kapatılırken. Değişiklik yoksa yazılmaz. Tasarım taslağı yazılmaz.
> - **Açılış ve ana menü:** oyun açılırken en yeni kayıt hemen yüklenir (duraklatılmış);
>   üstünde ana menü açılır: "Devam et" (kayıt varsa) ve "Yeni oyun" (koşu varken onay sorar).
>   İzleme çubuğundaki "Ana menü" kaydedip menüye döner. Eski `manuel.json` varsa yine en
>   yeni kayıt adayıdır.

---

## 4. Yapılacaklar

> Güncellendi: 2026-12-11. `[x]` yapıldı, `[~]` kısmen, `[ ]` açık.

### A. Hemen — yanlış modelin temizliği
- [x] **A1** `scenario.json` `victory` bloğunu oyun kuralından çıkar; yakıt hedefini test/denge ölçütü olarak `tests/`/`tools/` içine taşı. HUD'daki hedef göstergesi kalkar.
- [x] **A2** docs/03 §5 modül tablosu: 19 modülün tamamı, sınıf ve fatura sütunlarıyla; port anlatımı kalktı.
- [x] **A3** docs/03 §7 denge tablosu güncel rapordan; tek radyatör ve O₂ satışı gözlemleri yazıldı.

### B. Altyapı — 2. perdenin ön koşulu
- [x] **B1** Hız çarpanları (16x / 64x).
- [x] **B2** Kayıt/yükleme (§3).
- [x] **B3** Sim'de birden fazla istasyon (her biri ayrı ızgara): Şafak + asteroit istasyonları, aralarında inşa edilmiş gemiler (docs/10).
- [x] **B4** Delta-v haritası: Dünya, istasyon ve Ay; hatlar Δv ve yolculuk süresiyle etiketli (docs/09). Oyuncu istasyonları arası hat (`SimEdge.delay`) B3 ile gelir.
- [x] **B5** Açılan aşamalar: Ay hattı tarih + tek seferlik yatırımla açılır (docs/09 H3). "X kuruldu → Y kurulabilir": `requires_anywhere` (rafineri → kompozit atölyesi, metan ünitesi → metan tankeri; docs/10).
- [x] **B6** Mobil dikey ekranda harita ↔ istasyon geçişi: "Harita" düğmesi, istasyona dokununca geri dönüş.
- [x] **B7** Harita, Güneş sistemi modeli (2026-12-11, docs/09 §4): dört yakınlık seviyesi (Dünya · Dünya ve Ay · asteroit kuşağı · Güneş sistemi), − / + ile; seviyeler oyunun aşamasıyla açılır. Gezegenler oyun tarihine göre yerinde, Ay gerçek oranlarla. Ay kontratı haritada düğme. Asteroitler ancak "Asteroit ara" taramasıyla bulunur (Spektroskopi I).

### C. 2. perde — kaynak çıkarımı
- [x] Ay tedarikçisi (pencere + tek seferlik, gecikince pahalılaşan yatırım). docs/09.
- [x] C-tipi NEA: seed 3 aday üretir (bileşim, Δv takvimi); kızakta çekirdek gemisi, asteroitte regolit → su + karbon, tanker hattı, metan yakıtı, kompozit yapı elemanı (docs/10).
- [x] **İşgücü ve bakım** (docs/12, uygulandı 2026-12-07): kurulum ve bakım iş ister; robot yavaş ve karmaşık işte zayıf, insan hızlı ama O₂/su/güç/kredi yer; bakımsız modül önce yarı verime düşer, sonra arızalanır. Şafak robotla başlar, yaşam birimi erken alınabilir. Ağır işi kalkanlı, mürettebatlı **derin uzay iş gemisi** yapar; üslerde robot istasyonu küçük kapasite verir.
- [x] **Robot siparişi** (2026-12-11, docs/12 W11): "Robot üret" yapı taşları yokken de açık; robot sıraya girer, ihtiyacı eksik yapı taşı listesine ve faturaya eklenir, malzeme gelince modüllerden önce üretilir.
- [x] **Kilitler** (docs/13, uygulandı 2026-12-09): başta yalnızca su → elektroliz → yakıt zinciri açık; kızak, montaj tezgâhı ve römorkör Dünya'dan gemi inşa lisansıyla; asteroit modülleri ilk asteroit istasyonuyla, rafineri bir kazıcı kurulunca, metan zinciri rafineriyle açılır. Tek adım uzaktaki modül soluk, ötesi gizli. Bilim ağacı gelince bazı kilitler araştırmaya döner.
- [x] **Başlangıç seçimi** (2026-12-10): yeni oyunda Kolay / Normal / Zor (`scenario.json` → `starts`, docs/12 W6); iş gemisi kontratı kaldırıldı.
- [x] **Gemi tasarımcısı** (docs/11 adım 1):
  - [x] **1a** Kızakta 18×18 yarım hücre ızgara; parçalardan kütle, fatura, yakıt, kargo, itki, menzil, enerji; hazır tasarımlar; robotik kol, güneş paneli ve batarya; parça bağlantıları; bilgi kutusu.
  - [x] **1b** Gemi Limanı: yanaşan gemi koridorun ucunda görünür.
  - [x] **1c / G10** (2026-12-11) Alet yuvasında alet değiştirme: sökülen alet yapı taşlarına ayrılır, bedeli tam geri gelir; limandaysa yapı taşları istasyon deposundan (eksik siparişe eklenir), değilse gemi ambarından; sabit süre. Harita gemi panelinde "Alet: …" / "Aleti sök".
  - [x] **1c / G12** (2026-12-11) Asteroit kurulumu: Madencilik Çekirdeği Çapa, Kontrol ve Genel Ambar'a bölündü. Kol Çapa'yı çakar; Kontrol, Gemi Limanı ve Genel Ambar'ı yerleştirip işgücüyle zamanla kurar; kalan malzeme ambara iner. Gemi limanda kalır, kolu çalışır; geri çağrılıp başka adaya gönderilebilir.
  - [x] **1c / G13** (2026-12-11) İş gemisi hazır tasarımına robotik kol (kabin önce: tür iş gemisi, kol istasyon kurmayı ekler).
- [x] **Lojistik ekranı + danışman** (docs/11 adım 2, 2026-12-12): istasyon kuralları (en az / en çok), gemi tahsisi (birden çok üs, sırayla, işi olmayan atlanır, hep Şafak üzerinden), yük yoksa Şafak'ta bekleme, sabit manifesto; danışman gereken taşımayı filoyla karşılaştırır, "X içinde depo dolar" der, Uygula boştaki gemileri tahsis eder; tahsis yetmezse depo dolar, üretim durur.
- [x] **Fe-Ni / M-tipi NEA** (docs/14 B aşaması, 2026-12-10): Spektroskopi II ile 2 M-tipi aday; manyetik ayırıcı → karbonil rafinerisi (Mond; docs/11'deki karbotermal fırının yerine) → dökümhane (yapı elemanı) ve makine atölyesi (mekanizma). Ham metal Şafak'ta alıcı gemiye ucuza satılır (2026-12-12).
- [x] **Katı ürün satışı** (docs/11 §4.1, 2026-12-12): Dünya'dan alıcı gemi Şafak'ın Gemi Limanı'na yanaşır, satış eşiğinin üstünü alır; değer yetince kendiliğinden gelir. Satış arttıkça fiyat düşer, günler içinde toparlanır. PGM ve Karbon Satış Modülleri kaldırıldı; oksijen ve yakıt satışı modülle sürer.
- [ ] İnsan yolu: yaşam birimi, ECLSS, airlock, sığınak ↔ ARGE hızı. (Bakım ve kurulum kısmı docs/12'ye taşındı; Ar-Ge kısmı bilim ağacıyla.)
- [x] **Bilim** (docs/14, uygulandı 2026-12-10): Dünya enstitüsü (D puanı), yörünge ARGE çekirdeği + eklentiler (Y puanı), araştırma gemisi anomalileri çözer; yerlere göre bilim ekranı (sıralı liste, bağlı ağaç, dakika dakika ilerleme). Spektroskopi omurgası A, B ve C aşamaları yapıldı.
- [ ] Bilim, kalanlar (docs/14 §9): rakiplerle lisans alışverişi (docs/07 §5.3); docs/07'deki diğer düğümler, teknolojileri geldikçe; hedef bilgisi (adayın kesin bileşimi, uzaktan tahmin belirsizliği).

### D. 3. perde — uç oyun
- [ ] MRE/MSE, sıralı metal çıkarımı.
- [x] PGM / nadir toprak → elektronik üretimi (docs/14 C aşaması): PGM ve nadir toprak ayrıştırıcı, elektronik fabrikası; üç yapı taşı da yerinde üretilebilir.
- [x] İhracat + hafif PGM fiyat eğrisi: katı ürünler alıcı gemiyle satılır, satış arttıkça fiyat düşer (docs/11 §4.1, 2026-12-12).
- [ ] **Zafer koşulu** (tek, oyunun sonu): tam otonom 3. seviye üretim. Eşik balanstan.

### E. Sunum
- [x] Modül siluetleri: 3D istasyon görünümü, her modül kendi modeliyle.
- [x] Yakınlaştırma / kaydırma: 3D görünümde parmak ve fare tekeriyle; haritada dört seviye.
- [ ] Araştırma ve tanker gemilerinin yolculukta 3D görünümü (bugün yalnız trafik olarak çizilir).

### F. Denge
- [ ] Bilim sayıları ilk değerler: puan oranları, bedeller, enstitü fiyatları oynanışla ayarlanacak (docs/14 §9).
- [x] Ekibin labda mı inşaatta mı çalışacağı: tahsisle karar verildi (2026-12-21, aşağıda).
- [ ] Robot siparişi sıradayken mekanizma/elektronik isteyen modüller bekler; oynanışta sorun olursa öncelik oyuncuya bırakılabilir.

---

## 5. Hâlâ Açık

- [x] Kayıt: saf replay mi, checkpoint melezi mi? → ikisi birden (§3)
- [ ] Zafer eşiği: hangi 3. seviye kaynak, ne miktar, kaç tick?
- [x] Hız çarpanlarının üst sınırı. → 64× (D9)
- [ ] Seed asteroid bileşiminden başka neyi değiştirir?

**Sipariş bilgi kutusunda (2026-12-10).** Sipariş Ver ve Su Siparişi düğmeleri
alt panelden üstteki bilgi kutusuna, "N modül durdu" satırının hemen üstüne
taşındı. Altlarında ısmarlanacak yapı taşları (Yapı Elemanı · Mekanizma ·
Elektronik, stok/fatura), onun altında sipariş durumu (yolda, dokta, iskele,
liman kilidi) ve gerekirse iade düğmesi. Ayrıntılar (▾) kapalıyken de görünür.
Alt panelde yalnız Tasarım, Harita, Bilim ve Menü kaldı.

**Tahsis ve büyüme yönü (2026-12-21).** Gözlemevi ve ARGE çekirdeğine insan
(gözlemevine robot da) − / çubuk / + ile tahsis edilir. Tahsis edilen yalnız
orada çalışır, inşaat ve bakıma katılmaz; varsayılan 0. Kadrosuz gözlemevi
Dünya'dan kumandayla bir çalışan hızında tarar. Gözlemevi 5, çekirdek 4
koltuk; Büyük ve Dev boyları 10 ve 100 kat koltuk, çalışan başına %10 ve %20
fazla verim. Android robotlar ileride bir araştırmayla tahsisli robotları
güçlendirecek.

**Tek çubuk (2026-12-25, yukarıdaki tek tek tahsisin yerine).** İstasyon başına
tek ayar: Bilim ↔ Gözlem payı (başlangıç yarı yarıya, `set_science_share`).
İnşaat ve bakım ayar değildir: iş varken iş gücünün %60'ı ona gider
(`WORK_SHARE`), bitince döner. Hesap binde kişiyle yapılır (1,2 kişi). Yeri ya
da yapacak işi olmayan (araştırma sırası boş, tarama bitti) önce öteki işe, sonra
inşaata geçer. Robot bilimde ancak Android araştırmasıyla çalışır. Yörünge puanı
her dakika birikir, saat başında dağıtılır. Paylar yalnız olaylarda değişir;
zaman atlamaya uygundur.

Uzun vadeli yön: çalışan sayısı yüzlere, binlere çıkacak. Asteroitler onar
onar işlenecek ve tamamen otomatikleşecek. Bir noktadan sonra asteroide üs
kurmak yerine maden gemileri kullanılacak: keşfedilmiş asteroitlere kendiliğinden
gidip madeni çıkaracak, işleyecek, rafine edecek ve ürünü gereken yere
iletecek. Bu yüzden gözlemevleri ve bilim merkezleri çok büyüyecek. İleri
teknolojilerin bedeli katlanarak artacak (kademe bedeli bugün kabaca ×3).
