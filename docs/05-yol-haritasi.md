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

### D5'in düzelttiği şey

docs/04 §2.1, Şafak İstasyonu'nun yakıt hedefini (40.000/saat, 90 tick, ≥390 km) "1. faz
kilometre taşı" ve "faz hedefleri zinciri" olarak tarif ediyordu. **Bu yanlıştı.** Perde,
oyuncunun geçmesi gereken bir sınav değil; oyunun anlatı bölümleridir. Şu an
`data/scenario.json` içindeki `victory` bloğu da bu yanlış modeli kodluyor — kaldırılmalı
(bkz. §4 A1).

Yakıt hedefinin tek meşru kullanımı **ölçüm aracı** olarak kalmasıdır: denge raporu ve
referans çözüm testi "bu yapılandırma ne kadar sürede şu üretime ulaşıyor?" sorusunu
sormaya devam edebilir. Bu bir oyun kuralı değil, bir test ölçütüdür ve `tests/`/`tools/`
içinde yaşamalıdır, `data/scenario.json` içinde değil.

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

## 3. Kayıt: Saf Replay mi, Checkpoint mi? (açık)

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

---

## 4. Yapılacaklar

### A. Hemen — yanlış modelin temizliği
- [ ] **A1** `scenario.json` `victory` bloğunu oyun kuralından çıkar; yakıt hedefini test/denge ölçütü olarak `tests/`/`tools/` içine taşı. HUD'daki hedef göstergesi kalkar.
- [ ] **A2** docs/03 §5 modül tablosu: `tug`, `fuel_depot`, `o2_transfer`, `warehouse` eksik; uç modülleri hâlâ "1 port".
- [ ] **A3** docs/03 §7 denge tablosu güncel değil (ör. "tek radyatör" artık kazanıyor).

### B. Altyapı — 2. perdenin ön koşulu
- [ ] **B1** Hız çarpanları (16x / 64x).
- [ ] **B2** Kayıt/yükleme (§3).
- [ ] **B3** Sim'de birden fazla istasyon (her biri ayrı ızgara).
- [ ] **B4** Delta-v haritası: istasyonlar arası hat, yakıt + gecikme (`SimEdge.delay` hazır).
- [ ] **B5** Bileşenle açılan aşamalar: "X kuruldu → Y kurulabilir" kuralı.
- [ ] **B6** Mobil dikey ekranda harita ↔ istasyon ızgarası geçişi.

### C. 2. perde — kaynak çıkarımı
- [ ] Ay tedarikçisi (pencere + tek seferlik, gecikince pahalılaşan yatırım).
- [ ] C-tipi NEA: su ve uçucular. Seed asteroid bileşimini belirler.
- [ ] Fe-Ni madenciliği ve ilk rafineri → yapı elemanının yerinde üretimi.
- [ ] İnsan yolu: yaşam birimi, ECLSS, airlock, sığınak ↔ ARGE hızı.
- [ ] Teknoloji ağacı + bilim ağacı, ARGE merkezleri, araştırma gemisi (bkz. docs/06).

### D. 3. perde — uç oyun
- [ ] MRE/MSE, sıralı metal çıkarımı.
- [ ] PGM / nadir toprak → elektronik üretimi.
- [ ] İhracat + hafif PGM fiyat eğrisi.
- [ ] **Zafer koşulu** (tek, oyunun sonu): tam otonom 3. seviye üretim. Eşik balanstan.

### E. Sunum
- [ ] Modül siluetleri (şu an renkli kutular).
- [ ] Yakınlaştırma / kaydırma.

---

## 5. Hâlâ Açık

- [ ] Kayıt: saf replay mi, checkpoint melezi mi? (§3)
- [ ] Zafer eşiği: hangi 3. seviye kaynak, ne miktar, kaç tick?
- [ ] Hız çarpanlarının üst sınırı.
- [ ] Seed asteroid bileşiminden başka neyi değiştirir?
