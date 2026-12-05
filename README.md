# Dawn of Expanse

Gerçek uzay kimyası ve delta-v ekonomisiyle kurulmuş, **deterministik bir tedarik zinciri
optimizasyon bulmacası**. Oyuncu Dünya yörüngesinde bir üretim zinciri kurar; skor, tam
otonom operasyona ulaşmak için geçen süredir.

- Konsept: [docs/00-konsept.md](docs/00-konsept.md)
- Çerçeve kararları: [docs/01-cerceve-kararlari.md](docs/01-cerceve-kararlari.md)
- Teknoloji ve mimari: [docs/02-teknoloji-ve-mimari.md](docs/02-teknoloji-ve-mimari.md)
- Şafak İstasyonu modül sistemi: [docs/03-safak-istasyonu.md](docs/03-safak-istasyonu.md)
- Kapsam revizyonu: [docs/04-kapsam-revizyonu.md](docs/04-kapsam-revizyonu.md)
- **Yol haritası ve güncel kararlar:** [docs/05-yol-haritasi.md](docs/05-yol-haritasi.md)
- Tarayıcı prototipleri (3D yörünge üssü, teknoloji grafiği): [prototypes/](prototypes/README.md)

## Gereksinim

**Godot 4.7.2-stable** (GDScript sürümü, Mono değil). Sürüm determinizm gereği pinlidir.

```bash
winget install --id GodotEngine.GodotEngine
```

Kolaylık için kabuk değişkeni:

```bash
export GODOT="$LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"
```

## Komutlar

Oyunu çalıştır:

```bash
"$GODOT" --path .
```

Testleri koş (çıkış kodu 0 = hepsi geçti):

```bash
"$GODOT" --headless --path . --script res://tools/run_tests.gd
```

Denge raporu — farklı yapılandırmaların bitiş sürelerini karşılaştırır:

```bash
"$GODOT" --headless --path . --script res://tools/balance_report.gd
```

Sunum katmanı duman testi:

```bash
"$GODOT" --headless --path . --script res://tools/ui_smoke.gd
```

## Mimari özeti

```
[4] meta/     seed, replay kaydı, skor doğrulama
[3] game/     istasyon ızgarası, port düğmeleri, HUD  ← platforma bağlı TEK katman
[2] data/     modül tanımları, oranlar (JSON)         ← veri, kod değil
[1] core/     deterministik tick simülasyonu          ← motor tipi içermez, tamsayı aritmetik
```

İki kural pazarlığa kapalıdır:

1. **`core/` hiçbir motor tipi içermez.** Ne render, ne girdi, ne dosya IO, ne kayan nokta.
   `tests/test_core_purity.gd` bunu otomatik denetler.
2. **Aynı seed + aynı eylem listesi → bit-birebir aynı sonuç.** Skor = süre ve liderlik
   tablosu buna dayanır; sunucu skoru değil, replay'i doğrular.

## Şu anki durum

**Şafak İstasyonu** çalışıyor: alçak Dünya yörüngesinde, modül modül büyütülen bir
istasyon. Her modülün sınırlı portu vardır; bir porta basmak oraya takılabilecek
modülleri listeler. Fiziksel olarak bağlı her modül ortak güç/ısı/madde hattını paylaşır
— elle kablolama yoktur.

Modüller **malzeme yer**: üç yapı taşı (yapı elemanı, mekanizma, elektronik). Tasarlamak
bedava, kurmak pahalıdır — önce tasarlarsın, "İnşa Et" dersin, malzemeyi Dünya'dan
ısmarlarsın; sipariş transit süresi sonunda doka iner ve inşaat başlar.

Referans çözüm (~23 modül) 265 tick'te hedefi tutturur. Altı kısıt birden bağlayıcıdır:
oksijen fazlası, gölge döngüsü, atık ısı, enerji, yörünge sürüklemesi ve bütçe. Hiçbiri
süs değil — her birini tek başına eksiltmek koşuyu düşürür.

Bu hedef bir **ölçüm ölçütüdür**, oyun kuralı değil: perdeler arasında eşik yoktur,
sonraki aşama gerekli bileşen kurulunca başlar ve Şafak İstasyonu çalışmaya devam eder.
Tek zafer oyunun sonundadır ve 3. seviye kaynağa (PGM / nadir toprak) bağlanacak.

Ayrıntı: [docs/03-safak-istasyonu.md](docs/03-safak-istasyonu.md),
kapsam: [docs/04-kapsam-revizyonu.md](docs/04-kapsam-revizyonu.md).
