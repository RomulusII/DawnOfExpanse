# Ay Tedarik Hattı ve Harita

> Tarih: 2026-12-06. Ön koşul: `00-konsept.md` §8 (Ay mekaniği), `05-yol-haritasi.md` D2, D5, D8–D12.
> Çok istasyon bloğunun (B3–B6) ilk somut adımı.

---

## 1. Kararlar

| # | Konu | Karar |
|---|---|---|
| H1 | Ay'ın rolü | **NPC tedarikçi**, üs değil (docs/00 §8). Oyuncu Ay'da madencilik yapmaz, üs kurmaz. |
| H2 | Sıra | Ay için ikinci oyuncu ızgarası (B3) gerekmez. Sıra **B4 → B5 → B6**; B3 asteroit madenine kadar bekler. |
| H3 | Açılma | **Tarih + tek seferlik yatırım.** Pencere belli bir tick'te açılır; oyuncu bedeli öder, hat açılır. Ek modül ya da mikro yönetim yok. |
| H4 | Gecikme | Pencere açıldıktan sonra geçen her `late_step_ticks` için bedel `late_step_credits` artar: geç kalan daha pahalı öder (D8). |
| H5 | Ay ne satar | Yalnızca **su** (konsept: "su derdini azalt, asıl işe odaklan"). Yakıt satmaz: oyuncunun üretim zincirini anlamsızlaştırırdı. |
| H6 | Mobil geçiş | Haritada istasyona dokunmak ızgarasını açar; köşedeki "Harita" düğmesi geri götürür (D11). |

## 2. Veri (`data/scenario.json` → `suppliers`)

Ay ikinci tedarikçidir; ilk tedarikçi (Dünya) baştan açık olmalıdır (içerik denetimi).

| Alan | Dünya | Ay | Not |
|---|---|---|---|
| `delta_v` (m/s) | 9400 | 4000 | Haritada gösterilir; yalnızca bilgi. NPC'nin yakıt bedeli fiyata yansır. |
| `transit_ticks` | 30 | 90 | Ay'dan gelen sevkiyat üç kat uzun sürer. |
| `cargo_fee` | 5000 | 6000 | |
| su fiyatı (kg) | **160** | **60** | 120 kg'lık parti: Dünya 19.200 + 5.000, Ay 7.200 + 6.000 ₢. |
| `unlock.opens_tick` | — | 1440 | 1. oyun gününün sonu. |
| `unlock.invest_credits` | — | 50.000 | Parti başına ~11.000 ₢ tasarruf: ~5 su siparişinde, ~0,9 oyun gününde kendini öder. |
| `unlock.late_step_*` | — | 1440 tick / 5.000 ₢ | Her geç kalınan oyun günü +%10. |

Sayılar `tools/moon_report.gd` ile ayarlandı (§5).

## 3. Simülasyon

- Eylem: `{ "type": "invest", "supplier": "moon" }`. Pencere açık değilse, hat zaten
  açıksa ya da para yetmiyorsa reddedilir.
- `Sim.unlocked`: yatırımla açılmış tedarikçiler; kayda girer (`to_dict`, sıralı dizi).
- `Sim.is_supplier_open(id)`, `Sim.invest_cost(id)` (pencere kapalıysa −1, açık hatta 0).
- Açılmamış tedarikçiye sipariş reddedilir.
- Test: `tests/test_economy.gd` → `ay_hatti` aşaması.

## 4. Harita ekranı (B6, `game/map_view.gd`)

- **Tek 3D model, tek gök hesabı (2026-12-27).** Harita tek 3D sahnedir; Şafak
  ekranı ve harita bütün yer ve yönleri `game/ephem.gd`'den alır (oyun tarihi,
  JPL Kepler ögeleri). Güneş iki ekranda da aynı yıldızların önündedir.
  - **Yıldızlar ve Güneş sabittir**, gezegenler döner. Yıldızlar yalnız oyuncu
    kamerayı çevirince kayar. Şafak ekranında tersi: üs merkezde ve hareketsiz,
    gök döner (yörünge + yıl içindeki kayma).
  - **Titreme olmaz:** her ekran baktığı cismi merkeze alır; haritada sahnenin
    birimi kameraya göre ölçeklenir. Dünya'nın çevresindekiler Dünya'ya göre
    hesaplanır, 150 milyon km'lik sayılar ekrana çıkmadan çıkarılır.
  - **Yakınlık:** kameranın merkeze uzaklığıdır; dört durak (Dünya, Dünya ve Ay,
    asteroit kuşağı, Güneş sistemi) arasında süreklidir. Ay ile kuşak arasında
    merkez Dünya'dan Güneş'e kayar. Uzaklıklar gerçektir (eski karekök
    sıkıştırması kalktı), gezegen boyları abartılıdır. Ay seçilince kamera ufkuna
    kadar iner.
  - **Hareket:** tek parmak / sol tuş çevirir, iki parmak yakınlaştırır ve
    kaydırır (sağ tuş kaydırır), K başlangıç bakışına döner.
  - Hızlı oyunda (≥ 32 dk/sn) Şafak halkada sabit durur, Dünya yavaşça döner.
  - Yazılar, simgeler ve hatlar üstte 2D çizilir; üst üste binen küçük etiket
    atlanır. Kuşak tek çizim çağrısıdır (`game/map3d/belt.gdshader`).
  - Bilerek gerçekten ayrılan: Güneş'in Şafak'ın yörünge düzlemine eğimi sabittir
    (güç ve ısı hesabı bunu varsayar); asteroit adaylarının yeri oyunun
    takvimindendir (gerçek yörünge değil, zaman kararıyla birlikte ele alınacak).
  - Harita salt sunumdur, simülasyona dokunmaz.
- **Ay kontratı** Dünya seviyesinde Ay görünmediği için ayrı bir düğmedir
  ("Ay kontratı — 50.000 ₢", pencere açıkken). Onaylanınca hat açılır ve harita
  Ay'ı gösterecek kadar uzaklaşır. Kapalı hat haritada çizilmez.
- **Asteroit ara** (eylem `search_asteroids`): Spektroskopi I bitince harita,
  kontrol modülü ve gözlemevi incelemesinde açılır; `nea.search_ticks` (12 sa)
  sürer. Bitene kadar aday asteroitler görünmez; bitince bildirim çıkar ve
  harita kuşak seviyesine geçer. Kayıt `asteroids_found`, `asteroid_search_end`
  tutar (eski kayıtlarda adaylar bulunmuş sayılır).
- Hatlar Δv ve yolculuk süresiyle etiketlenir (Ay seviyesinde Ay hattı, kuşakta
  aday hatları). Kapalı hat soluk, penceresi açık hat vurgulu.
- İstasyon görünümündeki "Su Siparişi" açık hatlardan en ucuzunu seçer ve kaynağı
  düğmede yazar ("Su Siparişi · Ay"). Yapı taşları her zaman Dünya'dan gelir.
- **Otomatik su siparişi (2026-12-10):** dokun ya da bir su tankının incelemesinde
  "Otomatik su" açılır (istasyon ayarı, kayda girer; eylem `auto_water`). Su
  (depodaki + yoldaki) satın alma çizgisinin (varsayılan %80) altına inince tam
  kapsül ısmarlanır (kural: docs/11 L10). Her açık hat için miktar roketin taşıma sınırına ve krediye göre
  kısılır; kilogram başına toplam bedeli (kargo ücreti dahil) en ucuz olan seçilir.
  Bu yüzden küçük siparişte kargo ücreti düşük Dünya, büyük siparişte Ay kazanır.
  Tam kapsül sığmıyorsa ya da kredi yetmiyorsa beklenir; stok %20'nin altındaysa
  sığan ve kredinin yettiği kadar alınır.
  Yalnızca Dünya yörüngesinde (asteroite sipariş gelmez).
- Pencere açıldığında bir kez bildirim çıkar ve düğme "Harita ●" olur.
- Harita salt sunumdur: durumu Sim'den okur, yatırım `invest` eylemiyle kayda girer.
- Test: `tools/ui_smoke.gd` → `_check_map`, `tests/test_nea.gd` (arama); görüntü:
  `tools/screenshot.gd … harita` (kontrat düğmesi) ya da `harita=ay|kusak|sistem`.

## 5. Ölçülen denge (`tools/moon_report.gd`, 2026-12-06)

Referans istasyon + bir yakıt ikmal kolu, üç oyun günü. Su, temkinli bir oyuncu gibi
ısmarlanır: yol boyunca beklenen tüketimin yarısı sayılır, parti varışta tanka sığmalı.

**İlk taslakta (Dünya suyu 200 ₢/kg) Dünya suyuyla yakıt satmak zarardı:** ikmal kolu
günde 164.160 ₢ getirirken su 174.000 ₢ tutuyordu (suyun ~%23'ü iticinin yaktığı yakıta
gider). Kasa 1440. tick'te ~21.000 ₢'ye eriyor, 60.000 ₢'lik Ay yatırımına hiç
ulaşılamıyordu. Ay hattı ulaşılmaz bir ödüldü.

Ayar: Dünya suyu **200 → 160 ₢/kg**, yatırım **60.000 → 50.000 ₢**, gecikme **6.000 → 5.000 ₢/gün**.

| Yapılandırma | 1. gün | 2. gün | 3. gün | Su/gün | Elektroliz susuz | Geri ödeme |
|---|---|---|---|---|---|---|
| Yalnız Dünya | 64.600 | 107.760 | 126.720 | 145.200 | 143 tick | — |
| Ay, pencere açılınca | 64.600 | 112.760 | 197.720 | 79.200 | 456 tick | +1235 tick |
| Ay, 1 gün geç (55.000 ₢) | 64.600 | 107.760 | 137.720 | 79.200 | 326 tick | +1355 tick |
| Ay + 2. su tankı | 39.400 | 87.560 | 172.520 | 79.200 | 0 | +1133 tick |

- Dünya'yla istasyon günde ~+19.000 ₢ kazanır: yavaş ama ayakta.
- Ay hattı su faturasını günde ~66.000 ₢ düşürür; erken yatırım ~0,9 günde kendini öder.
- Ay'ın 90 tick'lik yolu tampon ister: tek su tankıyla elektroliz günde yüzlerce tick
  susuz bekler (kriyo tankı satışı sürdürür). İkinci su tankı bunu sıfırlar — Ay'a
  geçen oyuncu için anlamlı bir sonraki yatırım.

**Dok kilidi:** tek dok varken tanka sığmayan bir parti iskeleyi tutar; ikmal kolu
yanaşamaz, satış durur, yakıt tankı dolar, elektroliz durur ve su hiç azalmaz. Kilit
kendiliğinden çözülmez. Çıkış: liman kilitliyken sipariş satırının altında
**"Kargoyu iade et — X ₢ geri"** düğmesi çıkar (onay ister). İade yalnızca **inmemiş
malın** bedelinin yarısını verir, kargo ücreti yanar (`Sim.return_refund`); inmiş mal
sayılsaydı fazla ısmarlayıp çoğunu indirdikten sonra iade etmek kazandırırdı.
