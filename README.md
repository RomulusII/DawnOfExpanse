# Dawn of Expanse

Gerçek uzay kimyası ve delta-v ekonomisiyle kurulmuş, **deterministik bir tedarik zinciri
optimizasyon bulmacası**. Oyuncu Dünya yörüngesinde bir üretim zinciri kurar; skor, tam
otonom operasyona ulaşmak için geçen süredir.

- Konsept: [docs/00-konsept.md](docs/00-konsept.md)
- Çerçeve kararları: [docs/01-cerceve-kararlari.md](docs/01-cerceve-kararlari.md)
- Teknoloji ve mimari: [docs/02-teknoloji-ve-mimari.md](docs/02-teknoloji-ve-mimari.md)
- Şafak İstasyonu modül sistemi: [docs/03-safak-istasyonu.md](docs/03-safak-istasyonu.md)
- Kapsam revizyonu: [docs/04-kapsam-revizyonu.md](docs/04-kapsam-revizyonu.md)
- **Yol haritası ve kararlar (2026-10):** [docs/05-yol-haritasi.md](docs/05-yol-haritasi.md)
- Proje kararları ve 3D yörünge üssü: [docs/05-proje-kararlari-ve-3d-us.md](docs/05-proje-kararlari-ve-3d-us.md)
  — **önceki belgelerle çeliştiği yerde bu geçerlidir**
- Teknoloji, bilim ve araştırma (karar taslağı): [docs/06-teknoloji-bilim-ve-arastirma.md](docs/06-teknoloji-bilim-ve-arastirma.md)
- Bilim ağacı ve araştırma mekaniği: [docs/07-bilim-agaci.md](docs/07-bilim-agaci.md)
- Üs yerleşim kuralları: [docs/08-yerlesim-kurallari.md](docs/08-yerlesim-kurallari.md)
- Ay tedarik hattı ve harita: [docs/09-ay-hatti.md](docs/09-ay-hatti.md)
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

Ay hattı raporu — üç oyun günü boyunca su ekonomisi, Ay yatırımının geri dönüşü (docs/09):

```bash
"$GODOT" --headless --path . --script res://tools/moon_report.gd
```

Asteroit hattı raporu — adayların takvimi ve 30 günlük tanker seferi, net su (docs/10):

```bash
"$GODOT" --headless --path . --script res://tools/nea_report.gd
```

Sunum katmanı duman testi:

```bash
"$GODOT" --headless --path . --script res://tools/ui_smoke.gd
```

Web derlemesi (`build/web/`; Godot 4.7.2 web export şablonları kurulu olmalı). Thread
desteği kapalıdır, sunucuda COOP/COEP başlığı gerekmez:

```bash
GODOT="$GODOT" tools/build_web.sh
python -m http.server 8060 --directory build/web   # yerelde dene: http://localhost:8060
```

### Sürüm ve build numarası

Ana menünün altında görünür, ör. `Sürüm 0.1.0 · build 35 (81b7538) · 2026-12-07`.

- **Sürüm** `MAJOR.MINOR.PATCH`, `project.godot` içinde `config/version`, **elle**
  artırılır. 1.0'a kadar MAJOR 0 kalır. MINOR: oyuncunun göreceği yeni özellik ya da
  yol haritası adımı. PATCH: yalnızca düzeltme ve denge.
- **Build** = `git rev-list --count HEAD` (main'deki commit sayısı) + kısa commit kimliği.
  Kendiliğinden artar. `deploy.bat` ve `tools/build_web.sh` bunu export'tan hemen önce
  `build_info.json`'a yazar (git'e girmez); geliştirme ortamında doğrudan git'ten
  okunur ve satırın sonunda `geliştirme` yazar. Ayrıntı: `meta/build_info.gd`.

Ekran görüntüsü (`dolu` referans üssü kurar, `tasarim` tasarım modunu, `golge` gölge evresini, `nea` asteroit haritasını, `asteroit` asteroit istasyonunu gösterir):

```bash
"$GODOT" --path . --script res://tools/screenshot.gd -- ui.png dolu tasarim
```

## Mimari özeti

```
[4] meta/     seed, replay kaydı, skor doğrulama
[3] game/     3D yörünge üssü, tasarım modu, HUD      ← platforma bağlı TEK katman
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
istasyon — 400 km aşağıda Dünya ile **3D** görünür. Kamera güneyden kuzeye bakar;
kaydır, döndür, yakınlaş. **Tasarım modunda** kamera tepeye geçer: hücreye dokun, taslak
silik yeşil görünür; sökülecekler silik kırmızı; geri al/yinele; Kabul et ya da İptal.
Yan yana basınçlı modüller tünelle, diğerleri kafesle bağlanır. Yerleşim
sınıflara bağlıdır: basınçlı modüller tek gövde oluşturur, dış ekipman omurgaya
takılır, panel yalnızca panele eklenir ([docs/08](docs/08-yerlesim-kurallari.md)). Her modül ortak
güç/ısı/madde havuzunu paylaşır — elle kablolama yoktur.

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
