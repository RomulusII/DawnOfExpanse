# Gemi Tasarımcısı, Lojistik ve Fe-Ni (M-tipi) Hattı

> Tarih: 2026-12-07. Ön koşul: `00-konsept.md` §3–§5 (halka 4, metal işleme),
> `07-bilim-agaci.md` §5.4 (kızak, yarım ızgara), `08-yerlesim-kurallari.md` §7 (inşaat bölgesi),
> `10-nea-asteroit.md` (çok istasyon, adaylar, takvim, tanker). Sıradaki halka:
> **M-tipi NEA — metal**. Kararlar oyuncunun gemiyi ve lojistiği kendisinin
> kurması üzerine kurulu: sabit gemi modelleri ve "getir/götür" düğmeleri yetmiyor.

---

## 1. Kararlar (2026-12-07)

| # | Konu | Karar |
|---|---|---|
| F1 | Asteroit | **Ayrı M-tipi adaylar.** Seed 2–3 metal asteroit daha üretir: su yok, Fe-Ni oranı yüksek, Δv ve yolculuk C-tipinden fazla (halka 4). |
| F2 | Teknik | **Manyetik + karbotermal.** Manyetik ayırıcı az enerjiyle ham Fe-Ni çıkarır; karbotermal fırın karbon + bol ısıyla onu metale indirger, yan ürün **O₂** verir ("her şey oksijen üretir", docs/00 §4). |
| F3 | Ürün | Metalden **yapı elemanı** ve **mekanizma**; ayrıca ham metal Şafak'ta **ucuza satılabilir**. Elektronik Dünya'dan gelmeye devam eder (PGM: 3. perde). Satış §4.1'deki alıcı gemiyle (2026-12-12). |
| F4 | Açılış | M-tipi adaylar haritada **kilitli** görünür; ilk asteroit istasyonu kurulunca açılır (B5). Önce su, sonra metal. |
| F5 | Gemi | **Oyuncu tasarlar.** Sıvı taşıyan gemide sıvı tankı, gaz taşıyanda gaz tankı, katı taşıyanda ambar: hangi parçadan çok varsa o yükü çok taşır. Sabit modeller yalnızca hazır tasarım örneğidir. |
| F6 | Tasarımcı | **Kızak bölgesinde yarım ızgara:** gemi hücresi istasyon hücresinin yarısıdır; gemi en çok 18×18 gemi hücresidir (kızak ve liman alanı 9×9 istasyon hücresi). İstasyon tasarım moduna benzer: parçalar ızgaraya tek tek konur, gemi dünyada görünür. (2026-12-11: ilk karar 22×40 idi.) |
| F7 | Tahsis | Hangi geminin hangi taşımaya ayrılacağına **oyuncu** karar verir. Bir gemi **birden çok üsse** tahsis edilebilir; yetmezse üssün depoları dolar ve **üretim durur** (sihirli taşıma yok). |
| F8 | Lojistik | **Lojistik ekranı, iki katman:** istasyon başına **kurallar** ("Şafak'ta karbon 500 kg altına düşmesin", "M-tipinden Fe-Ni'yi topla") ve **gemi tahsisi**; gemiler yükü ve kalkışı kurallara göre kendisi seçer. Bir gemiye **sabit manifesto** verilirse kuralları geçersiz kılar. İşleme yeri kısıtsızdır: hangi malzemenin nereye gideceğine oyuncu karar verir. |
| F9 | Danışman | Oyunun **kural tabanlı, deterministik** danışmanı **önerir, oyuncu onaylar**: hat başına uygun gemi, gereken sefer sıklığı, "bu tahsis yetmez, X günde depo dolar" uyarısı, bir yük için hangi parçalarla gemi tasarlanacağı. "Uygula" ile öneri tahsise dönüşür. Dış yapay zekâ yok. |
| F10 | Rotalar | Gemiler **hep Şafak üzerinden** uçar; asteroitler arası doğrudan hat yok. Birden çok üsse tahsisli gemi Şafak → A → Şafak → B → … döner. |
| F11 | Teslim | **Üç adımda**, her biri test edilip yayınlanır: (1) gemi tasarımcısı, (2) lojistik ekranı + danışman, (3) M-tipi adaylar ve Fe-Ni süreçleri. Bu üç adımdan **önce** işgücü ve bakım gelir (docs/12 W8); tasarımcıya yaşam bölmesi parçası eklenir. |

## 2. Adım 1 — Gemi tasarımcısı

> **2026-12-13 (G14):** Serbest tasarımcı kalktı. Oyuncu gemi tasarlamaz: kızakta
> **hazır türlerin sürümlerinden** birini seçer, var olan gemiyi kızağa çekip
> yükseltir. Parça sistemi içeride kalır (değerler ve görünüm parçalardan çıkar).
> Aşağıdaki tasarımcı anlatımı (G5, G7, G10, §2.4) tarihçe içindir; geçerli kurallar
> §2.6'da.

### 2.0 Kararlar (2026-12-11)

İlk sürüm (2026-12-10) gemiyi bir **parça listesiyle** tasarlıyordu ve gemi dünyada
görünmüyordu. Oyuncu bunu istemedi: gemi, istasyon gibi **parça parça ızgaraya
kurulmalı** ve görünmeli. Kararlar:

| # | Konu | Karar |
|---|---|---|
| G1 | Ölçek | Gemi hücresi = istasyon hücresinin **yarısı**. Gemi en çok **18×18** gemi hücresi. |
| G2 | Kızak | Kızağın inşaat bölgesi **9×9 istasyon hücresi** (= 18×18 gemi hücresi); eskiden 11×20. |
| G3 | Parçalar | Kokpit, omurga, motor (H₂/O₂ ya da metan), yakıt tankı, genel ambar (1×1), sıvı / gaz / kriyo tankı ve katı yük ambarı (2×2, 20 genel ambar kadar), mürettebat kabini, alet yuvası, kenetlenme halkası. |
| G4 | Zorunlu | Her gemide tam bir **kokpit**, en az bir **motor**, bir **yakıt tankı** ve bir **kenetlenme halkası**. Kabin zorunlu değil: kabinsiz gemi otonom uçar. |
| G5 | Değerler | Kütle, fatura, inşa işi, yakıt, kargo, itki ve menzil **parçalardan** hesaplanır; tasarım ekranında canlı görünür. Gemi kızakta modüller gibi işgücüyle kurulur. |
| G6 | Rol | Gemi türü parçalardan çıkar: kabin → iş gemisi (yuvasında kol varsa istasyon da kurar, G13); yuvada robotik kol → çekirdek gemisi; alet yuvası → araştırma gemisi; diğerleri → tanker (metan motorluysa metan tankeri). |
| G7 | Hazır tasarım | Bugünkü gemiler (çekirdek gemisi, tanker, metan tankeri, iş gemisi, araştırma gemisi) **hazır tasarım** olur; oyuncu kendi tasarımını adlandırıp kaydeder. |
| G8 | Eski kayıt | Eski kayıtlardaki gemiler **silinir**; dönüştürülmez. |
| G9 | Liman (adım 1b) | **Gemi Limanı** modülü: basınçsız, herhangi bir modüle bitişik kurulur; sabit **3 hücre** derin koridor; merkezinde **9×9** kilitli alan (yalnız tasarımda görünür, limanlar çakışmaz). Şafak'ta aşağı, asteroitte yukarı (uzaya) bakar. Limana bir gemi yanaşır; gemi geminin **kenetlenme halkasından** limanın ucuna bağlanır. Dünya'dan gelen kargo kapsülleri dok modülünü kullanmaya devam eder. Gemiler **yalnız limana** yanaşır (dok ağzına değil); asteroitte Çapa'nın ağzı küçük liman sayılır. Liman yoksa ya da doluysa gemi istasyonun yakınında bekler ve görünür; limanda işi bitmiş park eden gemi, limana ihtiyacı olan gemiye yer açar. **Şafak'ta işi olmayan gemi limanı tutmaz (2026-12-27):** çekirdek gemisi, araştırma gemisi ve taşıyacak yükü olmayan tanker yakıtını alır, limandan çıkar, park eder; iş çıkınca (hedef, rota, kurallara göre yük) yeniden yanaşıp yükler. Böylece limanlar Dünya'dan gelen yük gemilerine ve alıcıya açık kalır. Şafak'ta çalışan iş gemisi limanda kalır. Gelen gemi varıştan önce uzaktan görünür, bekleme yerine yavaşlayarak gelir, sonra yanaşır ve kapaklarını açar. |
| G10 | Alet yuvası (adım 1c, uygulandı 2026-12-11; **2026-12-13 kalktı, G14**) | Yuvadaki alet değiştirilebilir: sökülen alet yapı taşlarına ayrılır, bedeli **tam** geri gelir. Limandaysa yapı taşları istasyon deposundan gelir (eksik siparişe eklenir), değilse geminin ambarından. Değiştirme **sabit süre** (`ships.json` → `tool_swap_ticks`, 2 saat), işgücü istemez. Gemi bir istasyonda ve görevsiz olmalı (yolda, adayda, kızakta değişmez); yeni tasarım kurallara uymalı (örn. enerji). Malzeme bekleyen değişim iptal edilebilir; süren değişim kalkışı tutar. Gemi türü değişebilir (kolu sökülen çekirdek gemisi araştırma gemisi olur). |
| G11 | Robotik kol | (2026-12-11: çekirdek bölmesi kaldırıldı, kol 1a'ya alındı.) Alet yuvasına takılan **robotik kol** çekirdek bölmesinin yerini alır: kargosunda yeterli malzeme varsa her şeyi kurar, maden istasyonu dahil. Gemi bir istasyondayken kol o istasyonun işgücüne **4 robot** gibi katılır (değişimdeyken çalışmaz). |
| G12 | Asteroit kurulumu (adım 1c, uygulandı 2026-12-11) | Kol adaya varınca **Çapa**'yı çakar (kök: asteroide tutunur, güç ve ısı atımı, küçük depo; hazır gelir). Sonra **Kontrol** (2 robot, küçük depo; yalnız kol koyar), **Gemi Limanı** ve **Genel Ambar**'ı (büyük depo) onaylı tasarı olarak yerleştirir (`science.json` → `robotic_arm.layout`): yapı taşları ambardaki kitten ödenir, modüller **işgücüyle zamanla** kurulur (önce yalnız kol çalışır). Kalan malzeme ambara iner; gerisi oyuncunun. Gemi **kaybolmaz**: kurulum sürerken yeni istasyonun limanında durur, kolu çalışır. Kurulum bitince (ambar boş, kurulmamış modül yok, dönüş yakıtı var; 2026-12-27) kendiliğinden Şafak'a döner, yakıt alır, limanı boşaltıp park eder ve başka bir adaya yeniden gönderilebilir (tek yönlü değil; gidiş tek bacak yakıt ister, dönüş yakıtı sonra tankerle gelir). Eski kayıtlarda Madencilik Çekirdeği Çapa olur, yanına kurulu bir Genel Ambar konur (depo kırpılmasın). |
| G15 | Gövde + donanım seçeneği (2026-12-13) | Sürüm yalnız gövde (adı büyüklük/işlev); metan gibi değişiklikler türün donanım seçeneği, her gövdeye takılır; birleşimler yüklemede denetlenir. Kollu iş gemisi kalktı. §2.6. |
| G14 | Hazır türler ve yükseltme (2026-12-13) | Serbest tasarımcı, alet yuvası ve alet değiştirme kalktı: oyuna az şey katıyor, gereksiz ayrıntı yönetimi. Dört tür (çekirdek gemisi, tanker, iş gemisi, araştırma gemisi), her türün **sürümleri** (Mk1, Mk2…) araştırmayla açılır. Var olan gemi boş bir kızağa çekilip turunun başka sürümüne **yükseltilir**: fatura bedel farkı, iş yeni sürümün işinin %40'ı. Dozimetre, radar ve spektrometre tek parça oldu: **Bilim Güvertesi** (3×3). İniş aracı ve robotik kol ayrı parça (3×2, 3×3). Metan tankeri tankerin bir sürümü. Ayrıntı §2.6. |
| G13 | İş gemisi (uygulandı 2026-12-11) | Dünya'dan kontrat yok (docs/12 W10). İş gemisi kızakta yapılan hazır bir tasarım: kokpit, kabinler, **robotik kol**. Kabin önce gelir: kollu gemi kabinliyse tür yine iş gemisidir, kol ona istasyon kurmayı ekler. Kurduğu istasyon görev yeri olur; mürettebat ve kol orada çalışır. Kol kilitliyken (Spektroskopi I yok) hazır tasarım kolsuz, boş yuvayla gelir. |

Teslim sırası: **1a** ızgara tasarımcısı + türetilmiş değerler + hazır tasarımlar,
**1b** Gemi Limanı ve yanaşan geminin görüntüsü, **1c** alet yuvası, robotik kol ve
asteroit kurulumu. Her biri test edilip yayınlanır.

### 2.1 Kargo sınıfları

Her kaynağın bir **kargo sınıfı** vardır (`resources.json` → `cargo`). Özel tank yalnız
kendi sınıfını taşır; genel ambar her şeyi taşır. Yükleme önce sınıfın tankını, sonra
genel ambarı doldurur.

| Sınıf | Parça (2×2) | Kaynaklar |
|---|---|---|
| Sıvı | sıvı tankı | su |
| Gaz | gaz tankı | H₂, O₂ |
| Kriyo | kriyo tankı | itki yakıtı, metan yakıtı |
| Katı | katı yük ambarı | regolit, karbon, Fe-Ni, metal, PGM, nadir toprak, yapı taşları |

### 2.2 Parçalar ve kurallar (1a)

Katalog `data/ships.json` → `parts`; sayılar ölçümle ayarlanır.

| Parça | Boyut | Rolü |
|---|---|---|
| Kokpit | 1×1 | Geminin kökü; tam bir tane |
| Omurga | 1×1 | Bağlantı; hafif |
| Motor / Metan motoru | 1×1 | İtki; geminin yakıtını belirler (hepsi aynı yakıtı yakmalı). Ağzı güneye bakar, altındaki hücre boş kalmalı |
| Yakıt tankı | 1×1 | Geminin kendi yakıtı |
| Genel ambar | 1×1 | Her yükü taşır, az |
| Sıvı / gaz / kriyo tankı, katı yük ambarı | 2×2 | Kendi sınıfı, 20 genel ambar kadar |
| Mürettebat kabini | 1×1 | 3 kişi; yanaştığı istasyonun işgücüne katılır |
| Bilim Güvertesi | 3×3 | Dozimetre, radar ve spektrometre bir arada; araştırma gemisini yapar (2026-12-13, eski alet yuvası) |
| İniş aracı | 3×2 | Yüzey anomalileri için; Araştırma Gemisi Mk2'de (2026-12-13) |
| Robotik kol | 3×3 | İstasyon kurar, 4 robot (Spektroskopi I ister; 2026-12-13'ten beri ayrı parça) |
| Kenetlenme halkası | 1×1 | Limana bağlanma noktası |
| Güneş paneli | 2×1 | 8 kW enerji |
| Batarya | 1×1 | 40 kWh |
| Radyatör | 2×1 | 8 kW ısı atar (2026-12-12) |

**Robotik kol** (parça, Spektroskopi I ister): varınca kol asteroit istasyonunu kurar
(Çapa, sonra Kontrol ve Gemi Limanı zamanla; G12. Genel Ambar 2026-12-29'da kalktı, deposu Kontrol'de: docs/10 §2.1); gemi istasyonun
limanında kalır ve kolu orada 4 robot gibi çalışır (G11). Kurulum bitince gemi
Şafak'a döner.

**Park yeri (2026-12-27, yalnız görüntü):** istasyonda bekleyen (`WAITING`) gemiler
istasyonun limanlara en uzak kenarının dışında yan yana durur. Limandan park yerine
ve park yerinden limana süzülürler; yer ve süzülme `base_view.gd`'dedir, sim bilmez.
Kimin park edeceğini sim belirler (G9: Şafak'ta işi olmayan gemi `WAITING` olur).

**Enerji:** kokpit 3 kW, kabin 2 kW, Bilim Güvertesi 4 kW, iniş aracı 1 kW,
robotik kol 8 kW enerji harcar (2026-12-13; önce alet yuvası 2 kW + alet). Panellerin üretimi tüketimi
karşılamalı ("Enerji az"); batarya süreyi gösterir.

**Isı (2026-12-12):** harcanan enerjinin hepsi ısıya döner (üs ısı kuralıyla aynı,
docs/03 §4). Gövde kendiliğinden az ısı atar: kokpit, omurga, yakıt tankı, ambar,
kabin, halka ve batarya 1 kW; 2×2 tank ve katı ambar 4 kW; Bilim Güvertesi 3,
iniş aracı 2, robotik kol 1 kW; motor ve panel atmaz. Fazlası için **radyatör** (8 kW). Atılan ısı tüketimi karşılamalı
("Isı fazla"). Robotik kol (6 kW) ve kabinler bu yüzden radyatör ister: çekirdek,
iş ve araştırma gemisinin hazır tasarımlarında iki radyatör var.

**Denge (uyarı, kural değil):** kuru kütle merkezi motorların itki ekseninden
0,15 hücreden fazla yana kayarsa bilgi kutusunda "⚠ kütle merkezi itki ekseninin
… m sağında/solunda" yazar; eksendeyse "itki eksende ✓". `ShipDef.axis_offset`
(binde hücre).

**Bağlantılar (görünüm):** kenarı ortak her iki parça arasında bağlantı çizilir: iki
basınçlı parça (kokpit, kabin, halka) arasında basınçlı tünel, diğerlerinde düz ve
çapraz çubuklu kafes. İki gövdeli parça arasında bağlantı yok (gövde birleştirir).

Kurallar: parçalar 18×18 içinde, üst üste binmez, kenardan birbirine bağlı tek parça
oluşturur. Zorunlu parçalar G4. Motorlar dolu kütleyi (kuru + yakıt + kargo)
kaldırmalı.

### 2.3 Türetilen değerler

- **Kuru kütle, fatura, inşa işi, yakıt, kargo, itki, mürettebat** = parçaların toplamı.
- **Yakıt tüketimi** kütleyle orantılı, oranı motordan: `1 km/s yakıtı = kuru kütle ×
  motor oranı` (H₂/O₂ 4,5 kg/t, metan 5 kg/t).
- Tasarım ekranında bu değerler, eksik kural ve tam depoyla Δv canlı görünür.
- Gemi tasarımı kayda girer (`Ship.design`); eylem `build_ship` → `design`. Hazır
  tasarım modelin kendi tanımıdır (`ships.json` → `ships[].design`); modelin değerleri
  ondan türetilir.

### 2.4 Arayüz (1a)

- Boş kızağa dokunup **Gemi tasarla** → kamera tepeden kızağa döner, bölgede yarım
  ızgara görünür, gemi boş alana sığdırılır. **Sol üstte bilgi kutusu:** tür, kütle,
  itki, yakıt ve menzil, enerji, batarya, kargo, mürettebat, aletler, fatura, iş.
  Altta eksik kural ya da seçili parça, parça paleti ve düğmeler.
- **Parça paleti (2026-12-12):** üs tasarımındaki gibi gruplu: **Yapı** (kokpit, omurga,
  halka, kabin), **İtki** (motorlar, yakıt tankı), **Enerji** (panel, batarya), **Depo**
  (ambar ve tanklar), **Alet** (alet yuvası, her alet ayrı satır). Grup düğmesi kendi
  menüsünü açar; satırda sembol, ad, boyut ve fatura. Grup `ships.json` → parçanın
  `category` alanından (`main.gd` SHIP_PALETTE_GROUPS).
- Parça seçilir, hücreye dokunulur: konur. Konmuş parçaya dokunmak onu kaldırır.
- **Ayna (2026-12-12, açık başlar):** konan parçanın eşi kokpitin ekseninin öbür
  yanına da konur (sığıyor ve boşsa), kaldırılan parçanın eşi de kalkar; alet
  değişimi eşine de geçer. Eksendeki parça tektir. Hazır tasarımların hepsi
  simetrik: 2×2 parçalar çift (tankerde sıvı tankı ile katı ambar karşılıklı, kütleleri
  eşit), eksende 1×1 parçalar. Tanker bu yüzden iki panelle gelir.
- **Görünüm (2026-12-12):**
  - **Gövde kaplaması (2026-12-13, silindir):** ambar, tanklar, yakıt tankı, batarya
    ve omurga gidiş yönünde yatan **silindirlerle** kaplanır (`ModuleArt.ship_hull`).
    Her satırda yan yana kaplanan hücreler bir aralık; ardışık satırlarda aynı aralık
    tek silindir (`hull_blocks`). Yarıçap aralığın yarı genişliği; önü ve arkası kapalı,
    uçlarında koyu kuşak. Kokpit, kabin, halka, motor, panel, radyatör ve aletler
    dışarıda kalır. Kızakta silindir zemine değmesin diye gemi bir **beşiğin** üstünde
    yükseltilir. (Önce pahlı kutu gövde ve parça başına iki kanatlı kapak vardı.)
  - **Kapaklar:** silindirin alt yarısı sabit; üst yarısı tepeden ortadan bölünür, iki
    çeyrek (uç kapakları dahil) yanlardaki menteselerinden iki yana ~105° açılır.
    Tersanede açık (iç görünür), kızakta kapalı. Limana kenetlenen gemide (oyuncu ve
    alıcı) kapaklar ~1,6 sn'de açılır; ayrılırken önce kapanır (ayrılma süresinin ilk
    %12'si, gemi bekler), sonra gemi geri çekilir.
  - **Omurga:** kokpitin sütununda, kokpitten geriye dolu hücreler boyunca kalın kiriş.
  - **Parçalar:** yakıt tankı ve 2×2 tanklar eksen boyunca yatık silindir (2×2'de iki
    silindir); motorlar iri çanlı, itme çerçeveli; kokpit gövdeye yakın çapta.
  - **Renk:** gövde beyaz, yanlarda sınıf şeridi: iş gemisi turuncu, çekirdek altın,
    tanker mavi, araştırma yeşil, alıcı gemi kırmızı (`BaseView.ship_accent`).
- **Hazır tasarım** listesi ızgarayı doldurur; **Kaydet** tasarımı adlandırıp saklar.
- **İnşa et** gemiyi kızağa koyar; gemi inşa sürerken soluk, bitince tam görünür.
- Bilgi kutusunda ayrıca **Isı** (harcanan / atılan) ve **Denge** satırları (§2.2).

### 2.6 Hazır türler, sürümler ve yükseltme (G14, 2026-12-13)

`data/ships.json` → `ships[].variants[]`: `{id, name, description, requires_research?,
requires_anywhere?, design}`. Türün kendi kilidi (kızak, Spektroskopi I…) her sürümde
geçerli; sürüm buna kendi araştırmasını ekler. Değerler sürümün parçalarından türer.

| Tür | Sürüm | Kilit | Ne değişir |
|---|---|---|---|
| Çekirdek Gemisi | Mk1 | kızak + Spektroskopi I | Robotik kol, iki ambar, iki radyatör |
| Tanker | Küçük (mk1) | — | Sıvı tankı + katı ambar |
| Tanker | Büyük (mk2) | Karbon kompozit | İki sıvı tankı, iki katı ambar, dört motor (çift kargo) |
| İş Gemisi | (tek) | — | Kabinler, kolsuz |
| Araştırma Gemisi | (tek) | kızak | Bilim Güvertesi + iniş aracı, beş yakıt tankı |

**2026-12-13 (G15) — gövde + donanım seçeneği.** Sürüm artık yalnız **gövde**dir
(büyüklük ya da işlev) ve adı ona göredir: "Küçük Tanker", "Büyük Tanker"
(`variants[].title`; tek sürümlü tür türün adını taşır). Metan motoru ayrı
sürüm olmaktan çıktı: türün **donanım seçeneği** (`ships[].options[]`: `{id, name,
short, swap: {parça: yerine gelen parça}, requires_*}`). Seçenek gövdenin parçalarını
**aynı boyda** başka parçalarla değiştirir; her gövdeye takılabilir ("Büyük Tanker ·
metan"). Yeni bir yükseltme = yeni bir seçenek; tür ya da sürüm çoğalmaz.
Dengesiz birleşim (enerji, ısı, itki) oyuna giremez: yüklemede her gövde × seçenek
birleşimi `design_error` ile denetlenir, geçmeyen içerik hatasıdır. Eylemler
`build_ship`/`refit_ship` bir `options` listesi alır; gemi panelinde **Tak: / Sök:
<seçenek>** düğmeleri. Kollu iş gemisi kalktı (istasyonu çekirdek gemisi kurar); araştırma gemisi tek
sürüm, iniş aracıyla (iniş aracısız ucuz sürüm kurulmaya değmezdi);
eski kayıttaki kollu iş gemisi kolsuz iş gemisine, metan tankeri metanlı küçük
tankere döner.

- **Gemi türü** parçalardan çıkar: kabin → iş gemisi; robotik kol → çekirdek gemisi;
  Bilim Güvertesi ya da iniş aracı → araştırma gemisi; diğerleri → tanker.
- **Tersane (arayüz):** boş kızakta **Gemi inşa et ▸** → kamera kızağa döner; altta tür
  düğmeleri ve seçili türün sürüm düğmeleri, kızakta seçili sürüm görünür; sol üstte
  bilgi kutusu (kütle, itki, yakıt ve menzil, enerji, batarya, kargo, mürettebat, kol,
  aletler, fatura, iş). Kilitli sürüm soluk, nedeni üstte; **İnşa et** kapalı. Eylem
  `build_ship {at, slipway, ship, variant}`.
- **Yükseltme:** gemi bir istasyonda, görevsiz ve o istasyonda boş kızak varken gemi
  panelinde **Yükselt: <sürüm> (fatura)**. Eylem `refit_ship {ship, slipway, variant}`:
  gemi kızağa çekilir, yeni sürümün tasarımını alır; fatura **bedel farkı** (yalnız
  artılar), iş yeni sürümün inşa işinin `refit_work_permille` binde biri (400). Kızak
  önce malzeme bekler, sonra işgücüyle kurulur; bitince gemi kızaktan çıkar, kargosu
  varsa boşaltır. Yakıt türü değişirse eski yakıt istasyon deposuna döner.
  **Yükseltmeyi iptal et**: gemi eski tasarımına döner, ödenen fark depoya geri gelir.
  Kayıtta `Ship.refit = {design: eski}`; sürüm tasarımdan türer (`Sim.ship_variant`).
- **Eski kayıt:** metan tankeri tanker olur. Alet yuvalı eski tasarım en yakın sürüme
  çevrilir (kollu iş gemisi Mk2 Kollu, metan motorlu tanker Metan, iniş araçlı
  araştırma gemisi Mk2); kayıtlı oyuncu tasarımları ve süren alet değişimi düşer.

### 2.5 Gemi Limanı (1b)

- **Modül** `ship_port` (gemi inşa lisansı): kafes sınıfı, her modüle bitişik
  kurulur; basınçsız. Ortasında **9×9** hücrelik gemi alanı vardır (istasyon
  düzleminin altında): üs modüllerini engellemez, yalnız limanlar birbirinin alanına
  giremez (`PORT_OVERLAP`). Alan yalnız tasarım modunda mavi çerçeveyle görünür.
- **Yanaşma:** gemi önce boş limana, yoksa dok ağzına yanaşır. Siparişler (kargo
  kapsülleri) ve modüllerin iskele işleri limanı kullanmaz; iskele sayısı limanı
  saymaz. Limana yanaşan gemi işi bitince de **kalkana kadar limanda kalır**
  (dok ağzını bırakırdı). Liman sökülür ya da kapatılırsa gemi ayrılır.
- **Görünüm:** limandan Şafak'ta aşağı, asteroitte yukarı **3 hücrelik koridor**;
  gemi koridorun ucunda istasyon düzlemine paralel durur, kenetlenme halkası
  limanın tam altında (asteroitte üstünde, gemi ters). Denetçi limandaki gemiyi
  yazar.
- **Yanaşma ve ayrılma animasyonu (2026-12-12):** sim gemiyi limana anında yanaştırır;
  görünüm yeni gelen gemiyi `dock_ticks` boyunca kıçtan ve dışarıdan süzülerek getirir
  (yön iticileri püskürür), kalkan gemiyi aynı sürede geri çeker, yarım tur döndürür ve
  ana motorları yanarak uzaklaştırır. Alıcı gemi (§4.1) de aynı hareketi yapar. Kayıt
  yüklenince ya da istasyon değişince limandaki gemi animasyonsuz kenetli görünür.

### 2.7 Gemi ekranı (2026-12-13)

- **Giriş:** üst kutunun başlığı (istasyon ya da gemi adı ▾) dokununca açılır:
  bütün istasyonlar ve gemiler (yeri yanında). İstasyona dokunmak onun ekranına,
  gemiye dokunmak gemi ekranına geçer. Harita gemi panelinde de **Gemiye git ▸**.
- **Kamera gemiye kilitli:** hedef her kare geminin ortası; gemi hareket ettikçe
  kamera onunla gider, çevredeki nesneler kayar. Sürüklemek (ok tuşları) gemiye
  bakış açısını döndürür, kıstırma / teker yakınlaştırır; kaydırma yoktur. Gemi
  arayüzün boş bıraktığı bandın ortasında görünür.
- **Nerede:** kızakta ve limandaysa istasyonuyla birlikte (yanaşma ve ayrılma
  manevrası dahil, üs görünür). Yoldaysa ya da yörüngede bekliyorsa boş uzayda:
  yıldızlar, çok uzakta Dünya. Yoldayken yanından **toz kayar**: kameraya yakın
  olan parlak, uzun ve hızlı; uzaktaki silik, kısa ve yavaş (oyun hızına bağlı,
  duraklatınca durur). Yoldan gelip başka bir istasyona yanaşan gemide ekran o
  istasyona geçer ve yanaşma baştan oynar. Hedefte araştıran gemi kapaklarını açar.
- **Parçalar:** parçaya dokununca vurgulanır; alttaki panelde adı, açıklaması,
  değerleri (kütle, enerji, ısı, itki, kargo sınıfı) ve gemideki karşılığı (yakıt,
  yük, mürettebat, anomali) ile o parçaya ait seçenekler: motor ve yakıt tankı
  kalkış/hız, ambar ve tanklar tahsis ve manifesto, kabin görev yeri, bilim
  güvertesi ve iniş aracı araştırma, robotik kol kurulum; kokpit hepsini gösterir.
  Boş yere ya da aynı parçaya dokunmak genel bakışa döner (durum, rota, sürüm).

## 3. Adım 2 — Lojistik ekranı ve danışman (uygulandı 2026-12-12)

### 3.0 Kararlar (2026-12-12)

| # | Konu | Karar |
|---|---|---|
| L1 | Kurallar | İstasyon başına, kaynak başına **iki eşik**: *en az* (altına düşerse gemiler getirir) ve *en çok* (üstündeki fazlayı gemiler alıp götürür; 0 = hepsini topla). Belgedeki üç kural bunlarla ifade edilir: *en az tut* = en az; *topla* = asteroitte en çok 0; *gönder* = asteroitte en az. Gemi bir yönde yükü şöyle seçer: kaynakta en çoktan fazlası (itme) ya da hedefte en azdan eksiği (çekme; kaynak kendi en azının altına inmez); hedefte yer (ve en çoğu) oldukça. Yoldaki ve yüklenmiş kargo eksikten düşülür. Kuralı olmayan kaynak taşınmaz. |
| L2 | Tahsis | Taşıyıcı (tanker türleri; iş gemisi, kollu ve araştırma gemisi değil) bir ya da birden çok asteroit istasyonuna tahsis edilir. Asteroitten hep Şafak'a döner; Şafak'tan tahsisli istasyonlara **sırayla** gider, **işi olmayanı atlar**. Aynı fazlaya, oraya zaten giden gemilerin boş yeri yetiyorsa ikinci gemi gitmez. |
| L3 | Bekleme | Taşınacak yük yoksa gemi **Şafak'ta bekler** ("taşınacak yük yok"), iskeleyi tutmaz; kural yeni ihtiyaç doğurunca kalkar. Kalkış bugünkü pencere mantığıyla. |
| L4 | Manifesto | **Sabit manifesto** (götür: miktarlar, getir: kaynaklar) kuralların yerine geçer; tahsis ve sıra aynen işler. |
| L5 | Eski kayıt | Tek rotalı eski tanker: o istasyona tahsis + manifesto (eski götür/getir listeleri). Eski `set_route` eylemi de böyle çalışır. |
| L6 | Danışman | Hat (Şafak ↔ istasyon) başına, kural tabanlı ve deterministik: istasyonun **nominal** günlük üretiminden (kurulu, açık süreçler; durmalar sayılmaz) kuralların gerektirdiği taşıma; tahsisli filonun günlük kapasitesi (gidiş-dönüş süresi, gemi birden çok istasyona tahsisliyse payı); yetmezse "X içinde depo dolar / stok biter"; öneri: boştaki taşıyıcılar (**Uygula** onları tahsis eder), yine yetmezse kaç hazır tanker gerektiği ve yük için hangi kargo parçası. Kuralsız ama dolacak depolar da uyarılır. |

**Arayüz:** alt çubukta **Lojistik** (ilk asteroit istasyonuyla görünür; danışman bir
hatta yetmezlik görünce ●). Ekranda istasyon başına kurallar ("En az ▸ / En çok ▸"
kapasitenin %0/10/25/50/75/100'ü arasında döner; "+ Kural" deposu olan kaynakları
listeler: asteroitte "hepsini topla", Şafak'ta kapasitenin dörtte biri "en az" ile
başlar), asteroit başına danışman ve Uygula, en altta taşıyıcılar (tahsis, sabit
manifesto, hep hızlı). Haritadaki gemi paneli aynı düğmeleri gösterir.

### 3.1 Çerçeve (2026-12-07)

- **Kurallar** istasyon başınadır: *en az tut* (altına düşerse getir), *topla* (üretileni
  Şafak'a taşı), *gönder* (Şafak'tan buraya şu kadar götür).
- **Tahsis:** gemi → bir ya da birden çok üs. Gemi her turda kurallara bakıp yükünü
  seçer; kalkış bugünkü pencere mantığıyla. Sabit manifesto kuralların yerine geçer.
- **Yetmezlik gerçek:** taşınmayan ürün depoda kalır, depo dolunca üretim durur.
- **Danışman** her hat için gereken taşıma hızını üretim hızından hesaplar, tahsisli
  filonun kapasitesiyle karşılaştırır: yeterli / "X günde depo dolar" / önerilen gemi
  ve parça karışımı. "Uygula" öneriyi tahsise çevirir.

### 3.2 Lojistik v2: istasyon sınırları (uygulandı 2026-12-18)

Kural / tahsis / manifesto / danışman ekranı oyuncu için zordu; yerine:

- **L7** Her istasyon ayrı listede. Malzemeler gruplu: Su, Bileşenler, Fe-Ni tanesi (2026-12-29'a kadar "Regolit": regolit ve Fe-Ni; regolit artık taşınmaz, docs/10 §2.1), Yakıtlar ve gazlar (itki yakıtı, metan yakıtı, H₂, O₂), İşlenmiş malzemeler (karbon, metal, PGM, NTE). Grup başına iki çizgi: **en az** ve **en çok** (kapasitenin yüzdesi). Gruptaki tek bir malzemeye "ayrı sınır" konabilir; kaldırılınca grup sınırı geçer.
- **L8** Şafak: en azın altı **satın alınır**, en çoğun üstü alıcı gemiye **satılır**. Yakıtta en az aynı zamanda gemi **ikmal payıdır** (kapsül, satış ve sevkiyat bunun altına inmez; gemiler alabilir).
- **L9** Asteroit: en azın altı **Şafak'tan istenir** (yakıt, gaz ve bileşen kapsülle gelir, diğerleri tankerle), en çoğun üstü **Şafak'a gönderilir**.
- **L10** (2026-12-24) Şafak'ta üçüncü çizgi **madenden iste**: stok (yoldakilerle) altına inince otomatik taşıyıcılar madenlerden üst sınıra kadar getirir; satın alma çizgisinden aşağıda olamaz, 0 = kapalı. (2027-01-01, Akin: satış çizgisinin üstüne çıkabilir. Eskiden çıkamıyordu; madenden çekilen stok satış çizgisini hiç aşamadığı için maden malı Dünya'ya satılamıyordu. Üstündeyse taşıyıcılar bu çizgiye kadar getirir, satış çizgisini aşan kısım satılır.) **Satın alma** (su, yakıt, bileşen): stok + yoldaki kapsüller + madenden yola çıkmış gemiler çizginin altındaysa **tam kapsül**; sığmıyorsa ya da kredi yetmiyorsa beklenir. Stok + kapsüller %20'nin altındaysa (kritik) sığan kadar hemen alınır; uzaktaki gemi kritikte beklenmez. Asteroitlerin istediği satılmaz ve alınır. Otomatik alımlar son 30 gün için Şafak'ın satırında gösterilir.
- **L14** Varsayılanlar: Şafak'ta su iste %95 / al %80; yakıt al %5, iste kapalı; Şafak'ta yakıt deposu modülü yoksa yakıt satılmaz ve alım depoyu tam doldurur; oksijeni satan hat yok. Madende yakıt %50'nin altına inince Şafak'tan kapsülle %80'e doldurulur. Madende Yakıt ve Metan ünitesi `itk_nea_fuel` araştırmasını ister (`nea_research`); araştırma varsa %80'in üstü Şafak'a gider (Kriyo tanklı gemi gerekir).
- **L15** İlk maden suyu Şafak'a inince bir kez "Su üretimi başladı" penceresi (satın almayı düşür). Madenden gelen yük sığmıyorsa "Madenlerden gelen … için depolar yetmiyor".
- **L11** Tankerde "İstasyon emirlerini otomatik uygula": tahsis ve manifesto bırakılır; Şafak'ta her seferde en acil istasyon seçilir (asteroitte stok en azının yarısının altında ya da depo %90 dolu = acil). Acil değilse gemi en az yarı dolu (gidiş + dönüş yükü) kalkar. Başka gemilerin üstlendiği dönüş yükü düşülür.
- **L13** Maden istasyonlarının sınırları ortaktır ("Maden istasyonları (hepsi)", şeritler onların toplamı). Bir istasyonda "Bu istasyona ayrı sınır" açılınca ortak sınırlar kopyalanır ve oradan ayrı değiştirilir; kapatınca ortak sınıra döner. Madenlerin bileşen isteği varsayılan olarak **%90**dır; Şafak'ta otomatik bileşen alımı açıksa bu istek kendi alımına eklenir. Lojistik ekranı sekmelidir (Şafak / Tüm madenler / her maden / Gemiler), bakılan istasyonda açılır; çerçeve rengi istasyon türünü gösterir. Madende "Yörünge" sekmesinin yerinde "Asteroit" vardır; o asteroitten çıkmayan maddelerin modülleri Maden ve Depo sayfalarında gizlenir (kuruluysa ya da stok varsa görünür).
- **L16** (2027-01-01, Akin: "lojistik anlaşılması hala zor") **Kural düğmeleri.** Her çubuğun kuralları adıyla açılıp kapanan düğmelerdir; yalnız açık kuralın çizgisi çubukta görünür ve sürüklenir. Şafak: **Dünya'dan satın al** (turuncu), **Madenlerden iste** (mavi), **Dünya'ya sat** (yeşil). Maden ve güç üssü: **Şafak'tan iste** (mavi), **Şafak'a gönder** (mor). Renk her üste aynı anlamda: turuncu ve yeşil Dünya ile alışveriş, mavi başka üsten gelen, mor başka üsse giden. Düğmeler kalabalık etmesin diye gizlidir: kartın "Kurallar ▾" düğmesi açar (aynı anda tek kart), "ayrı sınır" düğmeleri de oradadır. Kapalıyken kartta çubuk ve açık kuralların renkli özeti kalır ("▼ satın al < %20"; hiçbiri açık değilse "kural yok"). Açılan kural son yerinde, yoksa varsayılan yerde belirir (iste/al %20, madenden iste %60, sat/gönder %80). Kapalı kuralın değeri eskisi gibi saklanır (alt 0, iste 0, üst 100): çekirdek değişmedi; sürükleme kuralı kapatmaz. Gruplar ve tek kaynağa ayrı sınır aynı kaldı. Şafak'a "Madenlere gönder" konmadı: o akışı madenin "Şafak'tan iste" kuralı yönetir, iki uçtan iki ayar olmasın.
- **L12** Taşınacak yük olup uygun otomatik gemi yoksa (kargo sınıfı) istasyonun altında ● uyarı; Lojistik düğmesinde ●.
- Sınır konmamış malzemede eski ayarlar (kural, otomatik su/bileşen/yakıt, satış eşiği) çalışmaya devam eder; ekran onları çizgi olarak gösterir. Sınırlar Depo sekmesinden kalktı (oradan Lojistik'e gidilir).

## 4. Adım 3 — M-tipi adaylar ve Fe-Ni (çerçeve)

- `scenario.json` → M-tipi aday aralıkları: Fe-Ni oranı, daha yüksek Δv, daha uzun yol;
  su ve karbon yok. Haritada C-tipi adayların yanında, ilk asteroit istasyonuna kadar kilitli.
- Süreç zinciri (işleme yeri kısıtsız; manyetik ayırıcı yalnızca M-tipinde):
  kazıcı → cevher → **manyetik ayırıcı** → ham Fe-Ni (+ cüruf) →
  **karbotermal fırın** (+ karbon, bol ısı) → metal + O₂ →
  **dökümhane** → yapı elemanı · **makine atölyesi** → mekanizma.
- Metal Şafak'ta ucuza satılır; O₂ yan ürünü yakıt üretiminde suyun yükünü azaltır.
- M-tipinde su yoktur: dönüş yakıtı gemide götürülür ya da gemiyle oraya taşınır.
- Denge `tools/feni_report.gd` ile ölçülür.

### 4.0 Kapsül ve yük gemisi (uygulandı 2026-12-26)

Amaç: az sayıda, büyük nakliye (büyük üste günde ~27 su kapsülü geliyordu).

- **Kapsül** yavaşladı: Dünya 30 dk → 2 sa, Ay 1,5 → 4 sa; kenetlenme 40 → 90 dk
  (`capsule_dock_ticks`, bütün siparişler). Alıcı ve oyuncu gemileri `dock_ticks` ile yanaşır.
- **Ağır kapsül** araştırması (`itk_capsule`, 2 seviye): yük 300 → 600 → 1200, kargo ücreti aynı.
- **Yük gemisi** (`earth_ship`, `moon_ship`; `needs_port`): Gemi Limanı kurulunca açılır (Ay'ınki
  ayrıca Ay kontratı ister), limana yanaşır. 6000 yük birimi, yol 4 / 8 sa. Su kg başına
  120 / 45 ₢ (kapsül 160 / 60).
- **Sipariş kuralı** (`Sim.trip_load`): gemi, depo alış çizgisinin altında VE yarısı boşken gelip
  üst sınıra kadar doldurur; depo geminin 1/6'sından (1 t su) küçükse gelmez, kapsül sürer.
  Gemi hizmet veriyorsa kapsül yalnız stok %20'nin altına inince ve gemi kapsülden sonra
  varacaksa çağrılır. Elle sipariş her zaman kapsüldür.
- **Su Tankı** 120 → 360 kg.

### 4.1 Katı ürün satışı: alıcı gemi (uygulandı 2026-12-12)

Oksijen ve yakıt satışı modülle, sürekli ve küçük partilerle sürer: oyunun başında
para akışını sağlar, depo dolunca üretimi durdurmaz, dokta neredeyse yer tutmaz.
Katı ürünler (karbon, Fe-Ni tanesi, metal, PGM, nadir toprak) ise **limandan** satılır;
ürün başına satış modülü yoktur (PGM ve Karbon Satış Modülleri kaldırıldı).

| # | Konu | Karar |
|---|---|---|
| S1 | Alıcı | Dünya'dan **yabancı bir alıcı gemi** gelir, Şafak'ın **Gemi Limanı**'na yanaşır, yükleme boyunca limanı tutar (tankerlerle aynı iskele için yarışır), malı alıp öder ve gider. Limansız Şafak'ta katı ürün satılmaz. Asteroit limanlarından satış yok. |
| S2 | Ne satılır | Şafak'ta ürün başına **satış eşiği**: stoğun eşiğin üstü satılır. Eşik konmayan ürün satılmaz. Lojistik ekranında "Sat ▸": satılmıyor → hepsi → kapasitenin %25 / %50 / %75'i üstü. |
| S3 | Ne zaman | Satılacak malın değeri `buyer.min_value`'ya ulaşınca alıcı **kendiliğinden** çağrılır; "Alıcı çağır" düğmesi beklemeden çağırır. Aynı anda tek alıcı. |
| S4 | Parti | Alıcının taşıma kapasitesi vardır; yük birimi başına en değerli üründen başlar, gemi dolunca keser. Ödeme yükleme bitince, o anki stok ve fiyatla. |
| S5 | Fiyat eğrisi | Ürün başına **pazar havuzu**: satılan miktar havuza eklenir, havuz saatte binde `recover_permille_per_hour` erir (yaklaşık bir günde yarıya). Fiyat = taban × derinlik / (derinlik + havuz); havuz derinliğe eşitken yarı fiyat. Bir partinin geliri partinin ortasındaki fiyattan hesaplanır. |

Sayılar `scenario.json` → `buyer`: yol 60 dk, yükleme 2 sa, kapasite 3000 yük birimi,
kendiliğinden çağrı 5.000 ₢. Taban fiyatlar (₢/kg): PGM 30.000, nadir toprak 4.000,
karbon 35, metal 15, Fe-Ni tanesi 8; derinlikler (kg): 10, 40, 1500, 3000, 5000.
Kasa defterinde "Satış: <ürün>". Testler: `tests/test_buyer.gd`.

Görüntü: alıcı gemi limanda görünür (`buyer.design`, yalnız görsel; dört katı ambarlı simetrik
dökme yük gemisi). Yanaşma süresince (`dock_ticks`) kıçtan ve dışarıdan süzülerek gelir,
yavaşlarken yön iticileri (RCS) püskürür; yükleme boyunca kenetli durur. Satıştan sonra
aynı sürede iticilerle geri çekilir, yarım tur döner ve ana motorları alev alarak uzaklaşır.
