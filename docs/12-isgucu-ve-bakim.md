# İşgücü ve Bakım: İnsan, Robot, Kurulum

> Tarih: 2026-12-07. Ön koşul: `00-konsept.md` §7 (işgücü), `01-cerceve-kararlari.md` §4
> (iki işletme maliyeti profili, mikro-yönetim yok), `06`/`07` (otonomi araştırmaları),
> `11-gemi-lojistik-feni.md`. Yol haritasında docs/05 "İnsan yolu" maddesinin yerini alır
> ve gemi tasarımcısından **önce** gelir.

Bugün oyunda bakım yok, insan yok; bir modül dakikalar içinde kurulur. Bu belge
insanın oyundaki **iki işini** tanımlar: **bakım** ve **kurulum**. Ağır işi **derin uzay
iş gemisi** ve mürettebatı yapar; üslerde küçük kapasiteli robotlar çalışır.

---

## 1. Kararlar (2026-12-07)

| # | Konu | Karar |
|---|---|---|
| W1 | İnsanın işi | İnsan iki yerde gerekir: **bakım** ve **üs kurulumu**. Ar-Ge katkısı bilim ağacıyla gelir. |
| W2 | Kurulum | Robotlar üs kurabilir ama **çok yavaş**; insan kurulumu hızlandırır. **Büyük modüller** insansız çok uzun sürer. |
| W3 | Bakım | Her modül belli aralıkla bakım ister. **Bakım robotları** basit bakımı otomatik yapar; büyük modüller çok bakım ister ve onlarda insan büyük avantajdır. |
| W4 | Eğri | **Oyun ortası insan ister**, oyun sonu **yüksek zekâlı robotlar** (otonomi araştırması) insanı gereksiz kılar: "insanları kapı dışarı et" = tam otonom zafer (docs/05 D5b). |
| W5 | Gecikme | **2026-12-27'de kalktı, bkz. §5.** Eski kural: deterministik: süre dolunca **bakım gerekli**; bir aralık daha geçerse **verim yarıya** iner; bir aralık daha geçerse **arıza**, modül durur ve onarım bakımdan pahalıdır. Oyuncu ne olacağını önceden görür. |
| W6 | Başlangıç | Şafak **yalnızca robotla** başlar. Yeni oyunda üç başlangıç seçilir (`scenario.json` → `starts`, karar 2026-12-10): **Kolay** yakıt üretimi dahil kurulu bir üs (dolu yakıt ve su, robot istasyonunda 4 robot); **Normal** kontrol, dok, robot istasyonu (2 robot), bir panel, bir batarya, bir radyatör, itici ve dolu yakıt deposu; **Zor** yalnızca kontrol ve dok. Yaşam birimi pahalı ama **erken** kurulabilir: insan getirmek oyuncunun ilk büyük kararlarından biri. |
| W7 | İnsan bedeli | Kişi başı **O₂ + su** tüketir, yaşam birimi **güç ve ısı** yükü getirir, maaş + Dünya rotasyonu **günlük kredi** olarak düşer. Asteroitte ayrıca **radyasyon sığınağı** şart. |
| W8 | Sıra | Yol haritasında **en başa**: işgücü ve bakım → gemi tasarımcısı → lojistik → Fe-Ni (docs/11). |
| W9 | İş gemisi | **Derin uzay iş gemisi:** kalkanlı, yaşam destekli, mürettebatlı ağır inşaat gemisi. Üsleri asıl o kurar. Oyuncu gemiyi bir üsse **gönderir** (takvim ve yakıtla, tanker gibi); yanaşıkken mürettebatı o üsün **kurulumunu ve ağır modüllerin bakımını** hızla yapar. Büyük modüller onu bekler; bakım turunu planlamak oyuncunun işidir. |
| W10 | İlk iş gemisi | ~~Dünya'dan kontratla gelir~~ — **kaldırıldı (2026-12-10):** kontrat çok pahalıydı ve kullanılmıyordu; erken işgücü robottur. İş gemisini oyuncu kızakta inşa eder, gemi tasarımcısı gelince kendi tasarımıyla. |
| W11 | Üs robotları | Üste **robot istasyonu** modülü kurulur (birkaç robot barındırır, güç yer); robotlar orada mekanizma + elektronikle inşa edilir. **Robot siparişi (2026-12-11):** "Robot üret" boş yuva oldukça açıktır; yapı taşları depoda yoksa robot sıraya girer (eylem `queue_robot`, kayıtta `robots_queued`), faturası bekleyen faturaya ve eksik listesine eklenir, sipariş düğmesi ısmarlar. Sıradaki robot inşaat sırasının en önündedir: malzemesi modüllere verilmeden ayrılır, gelince üretilir (yoksa mekanizma ve elektronik depoda hiç bir arada durmaz). Her robot **küçük** kurulum ve bakım kapasitesi ekler; karmaşık işte çok yavaştır. |
| W12 | İnsan nerede | **Her yerde:** iş gemisinin mürettebatı gezer; ayrıca herhangi bir üsse **yaşam birimi** (asteroitte + **radyasyon sığınağı**) kurulup kalıcı ekip konabilir. Kalkan gemide hazırdır; üste kalıcı ekip daha pahalıdır ama gemiyi beklemez. |

## 2. Model (taslak; sayılar ölçümle ayarlanır)

### 2.1 İş

Kurulum da bakım da **iş** ister (iş-saat). Her istasyonun bir **iş havuzu** vardır:
işçiler modüllere tek tek atanmaz (docs/01 §4: mikro-yönetim yok). Havuz her tick
önce **bakıma**, kalanı **kuruluma** gider. İstasyon başına tek anahtar: "kurulum öncelikli".

Her işin bir **zorluğu** vardır: **basit** ya da **karmaşık**.

| İşçi | Nereden | Basit iş | Karmaşık iş | Bedeli |
|---|---|---|---|---|
| Bakım robotu | Robot istasyonunda inşa edilir (W11); başta kontrol modülünde birkaç tane | tam hız, küçük kapasite | **çok yavaş** (≈ 1/5) | güç; inşası mekanizma + elektronik |
| İnsan (iş gemisi) | Yanaşık iş gemisinin mürettebatı (W9) | hızlı (robotun birkaç katı) | hızlı | gemide O₂, su, güç; günlük kredi |
| İnsan (kalıcı ekip) | Üsteki yaşam birimi (kapasite) + ECLSS (W12) | hızlı | hızlı | O₂, su, güç, ısı, günlük kredi |
| Yüksek zekâlı robot | Oyun sonu, otonomi araştırması | tam hız | tam hız | güç (insandan çok ucuz) |

Bilim ağacı gelene kadar yüksek zekâlı robot yoktur; yerine ileride bir tarih ya da
yatırım koşulu konabilir.

### 2.2 Modül değerleri

`modules.json`'a eklenir; `build_ticks` yerini kurulum işine bırakır:

| Alan | Anlamı |
|---|---|
| `build_work` | Kurulum işi (iş-saat) |
| `work_tier` | `basit` ya da `karmasik` (kurulum ve bakım için ortak) |
| `maint_interval` | Bakım aralığı (gün) |
| `maint_work` | Bir bakımın işi (iş-saat) |

İlk ayrım (2026-12-10'da değişti): **ilk seviyede yalnızca kızak karmaşık.** Kontrol,
iskele, kafes, kanatlar, depolar, elektroliz, yakıt işleme, yakıt deposu, römorkör,
montaj ünitesi, robot istasyonu ve yaşam birimi **basit**; hepsi insansız, robotlarla
birkaç saatte kurulur. Yaşam birimi robotlarla kurulabilmeli ki insan getirilebilsin
(kurulum 4.000 iş, bakım 10 günde bir 1.000 iş). Sonraki seviyeler karmaşık: asteroit
zinciri (madencilik çekirdeği, kazıcı, rafineri, metan ünitesi, kompozit atölyesi), ARGE
çekirdeği ve basınçlı laboratuvarlar; bunlar zaten insansız işe yaramaz.

> **2026-12-10:** Elektroliz (3.000 iş), yakıt işleme (3.000), yakıt deposu (2.400),
> iskele (3.000), römorkör (4.000) ve montaj ünitesi (3.600) basit yapıldı; bakımları
> basit kuralına geçti (10 günde bir, iş = kurulum/4). İleride elektroliz ve yakıt
> işlemenin **büyük sürümleri** gelecek (örneğin 4 hücre, ~×20 kapasite); karmaşık iş
> olan onlar olacak. Büyük/karmaşık modülün hem kurulum işi hem bakım
işi büyüktür: robotla kurulumu günler, insanla saatler sürer.

### 2.3 Aşınma ve arıza (W5) — kalktı, bkz. §5

- Modül çalıştıkça aşınma sayacı ilerler. `maint_interval` dolunca **bakım gerekli**.
- Bir aralık daha bakımsız geçerse **verim %50** (süreç çevrimi iki kat uzar, güç ve
  depo modülleri yarı kapasite).
- Bir aralık daha geçerse **arıza**: modül durur (yeni durma nedeni). Onarım işi bakımın
  birkaç katıdır.
- Bakım bitince sayaç sıfırlanır. Her şey deterministiktir; rastgele arıza yok.

### 2.4 İnsan

- **İş gemisi** (W9, W10): kalkan, yaşam desteği, mürettebat kabini, robot kolları ve
  ambar taşır. Bir üsse gönderilir (Şafak üzerinden, pencereye göre); yanaşınca
  mürettebatın işi o üsün havuzuna katılır, ayrılınca çekilir. O₂ ve suyunu yanaştığı
  üsten ikmal eder. Kızakta inşa edilir (Dünya kontratı 2026-12-10'da kalktı). Çekirdek
  gemisi (docs/10) yeni üsün kökünü kurar; büyük modülleri iş gemisi gelip kurar.
- **Yaşam birimi** (basınçlı) kişi kapasitesi verir; **ECLSS** O₂ ve suyu kısmen geri kazanır.
- Kişi başı günlük O₂ ve su tüketimi istasyonun deposundan düşer; yoksa insanlar
  çalışmaz (ve tahliye edilir — ayrıntı uygulamada).
- İnsan Dünya'dan gelir (sipariş, Dünya kargosu gibi); günlük kredi gideri maaş + rotasyondur.
- **Asteroitte** kalıcı ekip için ayrıca **radyasyon sığınağı** gerekir (manyetosfer dışı);
  iş gemisinin kalkanı kendindedir. Gemi tasarımcısı (docs/11) kalkan, yaşam bölmesi ve
  robot kolu parçalarını içerir: oyuncu kendi iş gemisini de tasarlar.

### 2.5 Kızak ve gemiler

Kızakta gemi inşası da aynı iş havuzundan beslenir: insansız üs gemiyi yavaş kurar.
Gemi bakımı ilk sürümde yok.

### 2.6 Arayüz

- Modül incelemesinde bakım çubuğu ve durum (bakım gerekli / verim düşük / arıza).
- İstasyon panelinde iş havuzu: günlük iş kapasitesi ↔ bakım talebi ↔ kurulum kuyruğu.
  "Bakım yükü %120: robotlar yetişmiyor" gibi uyarı; ileride danışman (docs/11 F9) önerir.
- **İnşaat sırası (2026-12-10):** üst panelde bir kutucuk süren inşaatı gösterir
  (modül adı ve %; sırada başka modül varsa "+n sırada"; eksik yapı taşı varsa ●).
  Dokununca istasyonun inşaat sırası açılır:
  - satır başına modül, durum (inşa %, eksik yapı taşı, yapı taşı yolda) ve sıra
    düğmeleri ⇈ (en öne al) ▲ ▼. Sürükle-bırak yerine düğme seçildi: telefonda
    kaydırmayla çakışmaz, yanlış dokunuşa dayanıklıdır;
  - satırdaki kırmızı nokta o modülün eksik yapı taşlarını açar;
  - listenin üstündeki nokta yeşilse bütün yapı taşları stokta ya da siparişte,
    kırmızıysa eksik var; dokununca toplam eksik ve **Sipariş ver** düğmesi görünür
    (yalnızca Dünya yörüngesinde; asteroitte yapı taşını gemi götürür).
  - Sıra çekirdekte durur (`build_order`, kayda girer; eylem `build_priority`).
    Malzeme ve işgücü önce sıradaki öndeki modüle gider: öndeki modülün beklediği
    yapı taşı arkadakilere verilmez. Eksik hesabı (`build_needs`) stoku ve
    siparişleri sırayla öndekilere ayırır.

## 3. Etkiler

- **Denge baştan ölçülür:** kurulum dakikalardan saatlere/günlere çıkar; `tools/`
  raporları ve testler bu adımla birlikte güncellenir.
- **Bilim ağacı:** docs/07'deki `rob_vision` ("kazıcı insansız çalışır") bu modelle
  çelişir; otonomi araştırmaları **yüksek zekâlı robot** ve karmaşık iş hızı olarak
  yeniden yazılacak.
- **Zafer** (D5b): tam otonom üretim = insansız çalışan, bakımını kendi yapan üretim zinciri.

## 4. Uygulama (2026-12-07)

Durum: **uygulandı** (kayıt sürümü 2; eski kayıtlar açılmaz). Sayılar
`data/scenario.json` → `workforce`, `data/modules.json` ve `data/ships.json` içindedir.

| Değer | Sayı |
|---|---|
| Robot hızı (basit / karmaşık iş) | 10 / 2 iş/tick |
| İnsan hızı (kişi başı) | 30 iş/tick |
| Robot üretimi | 2 mech + 2 elec; robot istasyonu başına 4 yuva |
| Hazır robotlar | kontrol 2, montaj 3, maden çekirdeği 2 |
| Ekip | getirme 4.000 ₢/kişi, maaş 1.000 ₢/gün, saatte 35 O₂ + 100 su |
| Bakım aralığı | karmaşık 10.080 tick (iş = kurulum/2), basit 14.400 (iş = kurulum/4), kafes yok |
| Arıza onarımı | bakım işi × 3 |
| İş gemisi | 6 kişi, kızakta 90.000 iş |

- **İş havuzu** her tick: önce bakım (en gecikmiş önce), sonra kurulum (modüller, sonra
  kızaktaki gemiler); "Öncelik: kurulum" sırayı çevirir. Robotlar basit işi, insanlar
  karmaşık işi önce alır. Robotların kendi bataryası var; karartmada da çalışırlar.
- **Durum:** bakım vakti (aşınma ≥ aralık) → verim yarıda (≥ 2×: güneş/radyatör yarı,
  süreç iki tickte bir) → arıza (≥ 3×: modül durur, onarım pahalı).
- **İş gemisi:** filoda mürettebatlı gemi yoksa Dünya'dan kiralanır, 30 tickte gelir.
  Görev istasyonunda kalır, kurulum ve bakım yapar. Asteroitler arasında Şafak üzerinden
  gider. Görevden alma yalnızca Şafak'ta, boş ambarla olur.
- **Yaşam birimi** 4 kişilik; asteroitte sığınak ister. İlk basınçlı modül her yere
  bağlanabilir.

**Denge ölçümü** (referans yerleşim, dilim çözümü):

- Yalnızca robotla her şey ~5.200 tickte kurulur; bu sürede itici yoksa istasyon
  yörüngeden düşer. (2026-12-10: düşme artık gerçek: iticisiz istasyon ~3 günde
  200 km'ye iner ve koşu biter, docs/03 §4. İlk seviye modülleri basit olduğu için
  itici robotlarla erken kurulabilir.)
- İş gemisi kiralanınca her şey 262. tickte biter, yakıt hedefi 459. tickte gelir.

İlk büyük karar budur: önce itici mi, yoksa iş gemisi mi?

Testler: `tests/test_work.gd` (robot hızı, iş gemisi, bakım, robot üretimi, kalıcı ekip,
maaş, Şafak üzerinden rota, sığınak, inşaat sırası, kayıt).

## 5. Bakım tek değerdir (2026-12-27)

Modüller tek tek aşınmaz, bakım sırası ve arıza yoktur. Kurulu her modül istasyonun
**bakım yükünü** `maint_work / maint_interval` (iş/dakika) kadar artırır; kapalı modül de
sayılır. Yük yalnızca modül eklenince, sökülünce ya da bakım araştırması bitince
yeniden toplanır (`Sim.maint_load`).

- **Kilitli pay** = yük / iş gücü (robot 10, insan 30 iş/dakika). İnsan ve robot aynı
  oranda kilitlenir. İnşaat, bilim ve gözlem kalanı paylaşır; inşaat varken kalanın
  %60'ı inşaatındır.
- **Tavan %90** (`MAINT_SHARE_MAX`): yetişmeyen bakım modülü bozmaz, her şeyi yavaşlatır.
  Kalan %10 robot istasyonu kurup durumdan çıkmaya yeter.
- `mal_exposure` yükü seviye başına %10, `kes_radar` kazıcınınkini %25 azaltır.
- "Öncelik: bakım / kurulum" anahtarı kalktı.
- Ekranda: İşgücü satırında ✚ pay (dokununca Bakım sekmesi: yük hangi modüllerden).
