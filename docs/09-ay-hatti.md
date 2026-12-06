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
| su fiyatı (kg) | 200 | **60** | 120 kg'lık parti: Dünya 24.000 + 5.000, Ay 7.200 + 6.000 ₢. |
| `unlock.opens_tick` | — | 1440 | 1. oyun gününün sonu. |
| `unlock.invest_credits` | — | 60.000 | Parti başına ~16.000 ₢ tasarruf: ~4 su siparişinde kendini öder. |
| `unlock.late_step_*` | — | 1440 tick / 6.000 ₢ | Her geç kalınan oyun günü +%10. |

Bu sayılar ilk taslaktır; denge raporuna Ay senaryosu eklenince ayarlanır.

## 3. Simülasyon

- Eylem: `{ "type": "invest", "supplier": "moon" }`. Pencere açık değilse, hat zaten
  açıksa ya da para yetmiyorsa reddedilir.
- `Sim.unlocked`: yatırımla açılmış tedarikçiler; kayda girer (`to_dict`, sıralı dizi).
- `Sim.is_supplier_open(id)`, `Sim.invest_cost(id)` (pencere kapalıysa −1, açık hatta 0).
- Açılmamış tedarikçiye sipariş reddedilir.
- Test: `tests/test_economy.gd` → `ay_hatti` aşaması.

## 4. Harita ekranı (B6, `game/map_view.gd`)

- Düğümler: **Dünya** (yüzey, tedarikçi), **Şafak İstasyonu** (LEO, oyuncunun üssü), **Ay** (tedarikçi).
- Hatlar Δv ve yolculuk süresiyle etiketlenir. Kapalı hat soluk, penceresi açık hat vurgulu.
- Ay'a dokunmak bir panel açar: durum (pencereye kalan süre / yatırım bedeli / açık),
  "Yatırım yap" düğmesi, fiyatlar.
- İstasyon görünümündeki "Su Siparişi" açık hatlardan en ucuzunu seçer ve kaynağı
  düğmede yazar ("Su Siparişi · Ay"). Yapı taşları her zaman Dünya'dan gelir.
- Pencere açıldığında bir kez bildirim çıkar ve düğme "Harita ●" olur.
- Harita salt sunumdur: durumu Sim'den okur, yatırım `invest` eylemiyle kayda girer.
- Test: `tools/ui_smoke.gd` → `_check_map`; görüntü: `tools/screenshot.gd … harita`.
