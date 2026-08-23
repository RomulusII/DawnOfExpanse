# Dawn of Expanse

Gerçek uzay kimyası ve delta-v ekonomisiyle kurulmuş, **deterministik bir tedarik zinciri
optimizasyon bulmacası**. Oyuncu Dünya yörüngesinde bir üretim zinciri kurar; skor, tam
otonom operasyona ulaşmak için geçen süredir.

- Konsept: [docs/00-konsept.md](docs/00-konsept.md)
- Çerçeve kararları: [docs/01-cerceve-kararlari.md](docs/01-cerceve-kararlari.md)
- Teknoloji ve mimari: [docs/02-teknoloji-ve-mimari.md](docs/02-teknoloji-ve-mimari.md)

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
[3] game/     GraphEdit tabanlı editör, HUD          ← platforma bağlı TEK katman
[2] data/     süreç tanımları, oranlar (JSON)        ← veri, kod değil
[1] core/     deterministik tick simülasyonu         ← motor tipi içermez, tamsayı aritmetik
```

İki kural pazarlığa kapalıdır:

1. **`core/` hiçbir motor tipi içermez.** Ne render, ne girdi, ne dosya IO, ne kayan nokta.
   `tests/test_core_purity.gd` bunu otomatik denetler.
2. **Aynı seed + aynı eylem listesi → bit-birebir aynı sonuç.** Skor = süre ve liderlik
   tablosu buna dayanır; sunucu skoru değil, replay'i doğrular.

## Şu anki durum

İlk dikey dilim çalışıyor: `su → elektroliz → H₂ + O₂ → yakıt deposu`.
Referans çözüm 183 tick'te kazanır; oksijen tahliyesi olmadan zincir geri basınçla
kilitlenir. Ayrıntı için [docs/02](docs/02-teknoloji-ve-mimari.md) §7.
