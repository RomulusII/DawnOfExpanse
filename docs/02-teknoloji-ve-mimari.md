# Dawn of Expanse — Teknoloji ve Mimari Kararları

> Ön koşul: `01-cerceve-kararlari.md` (K1–K4 kilitli).
> Tarih: 2026-08-23 · Durum: Teknoloji kilitli, ilk dikey dilim bekliyor.

---

## 1. Karar: Godot 4 + GDScript

**Sabitlenen sürüm:** **Godot 4.7.2-stable** (`ed1daf0bf`). Determinizm gerektiren bir
projede motor sürümünü kazara yükseltmek skorları geçersiz kılabilir; yükseltme bilinçli
bir karar olmalı ve ardından determinizm testleri yeniden yeşile alınmalıdır.

**Neden:**
- `GraphEdit` / `GraphNode` düğüm-graf UI'ını hazır veriyor (K1'in tam karşılığı).
- Tek projeden masaüstü + iOS + Android + web export (K3'ü doğrudan karşılar).
- Ses, animasyon, sahne yönetimi ve mağaza paketleme yerleşik.
- Ücretsiz, açık kaynak, lisans riski yok.

**Bilinen zayıflıklar (kabul edildi):**
- GDScript yavaş → çok büyük balans taramaları uzun sürer. Panzehir: çekirdek saf ve
  headless olduğu için taramalar paralel süreçlere bölünebilir.
- `GraphEdit` bir *editör* kontrolüdür; oyun estetiği için ciddi temalama gerekir ve
  ileride yerini özel bir çizime bırakabilir. Bu yüzden sunum katmanı çekirdekten ayrık
  tutulur — değiştirmek [3]'ü etkiler, [1] ve [2]'yi etkilemez.

---

## 2. Katman Mimarisi

```
[4] meta/     seed, replay kaydı, skor doğrulama, leaderboard
                    ↓ okur
[3] game/     GraphEdit tabanlı editör, HUD, animasyon, ses   ← tek platforma bağlı katman
                    ↓ komut gönderir / durum okur
[2] data/     süreç tanımları, tarifler, oranlar, tech tree   ← JSON verisi, kod değil
                    ↓ besler
[1] core/     deterministik tick simülasyonu, tamsayı aritmetik, headless
```

**Katman kuralları (ihlal = derleme değil, test hatası sayılır):**

| Katman | İzin verilen | Yasak |
|---|---|---|
| `core/` | Saf GDScript, `RefCounted`, `int`, `Dictionary`, `Array` | `Node`, sahne, render, input, dosya IO, `randf`, `Time`, `float` |
| `data/` | JSON | Mantık (logic) |
| `game/` | Her şey | `core/` içindeki durumu **doğrudan yazmak** (yalnızca komut gönderir) |
| `meta/` | `core/` çalıştırmak, dosya IO | Simülasyon mantığı |

`core/` içinde hiçbir motor tipi geçmediğini doğrulayan bir **otomatik test** yazılır
(kaynak taraması). Bu kural elle korunamayacak kadar kritik.

---

## 3. Determinizm Kuralları (pazarlık yok)

1. **Float yasak.** Tüm miktarlar tamsayıdır. Ölçek sabitleri tek yerde tanımlanır:
   - Kütle: `1 kg = 1000` birim (mili-kg)
   - Enerji, zaman, para için aynı biçimde ayrık ölçekler
   - Bölme her zaman tabana yuvarlar (`int` bölme), kural tek bir yardımcı fonksiyonda toplanır.
2. **Tek RNG akışı.** Seed'li, `core/rng.gd` içinde, deterministik algoritma (motorun
   `RandomNumberGenerator`'ına güvenilmez — kendi PCG/xorshift'imiz yazılır).
3. **Sabit tick.** Simülasyon `delta` görmez. Gerçek zaman yalnızca sunum katmanında,
   tick'ler arası görsel interpolasyon için kullanılır.
4. **Sözlük sırası.** Simülasyon içinde `Dictionary` üzerinde sıraya bağlı iterasyon yapılmaz;
   deterministik sıra gerektiğinde sıralı `Array` kullanılır.
5. **Replay = gerçek kayıt.** Bir koşu `(seed, [(tick, eylem, parametreler), ...])` ile
   tam olarak yeniden üretilebilir olmalı. Buna dayanan bir test: aynı replay iki kez
   koşturulduğunda bit-birebir aynı son durum.

---

## 4. Klasör Yapısı

```
res://
  core/                 # [1] saf simülasyon — motor tipi yok
    fixed.gd            #     ölçek sabitleri + güvenli tamsayı aritmetiği
    rng.gd              #     seed'li deterministik RNG
    sim.gd              #     tick döngüsü, ana durum
    graph.gd            #     düğüm/kenar veri yapısı ve akış çözümü
    processes.gd        #     süreç yürütme (data/ tanımlarını çalıştırır)
  data/                 # [2] balans verisi — JSON
    resources.json      #     kaynak türleri (su, H2, O2, Fe-Ni, PGM, enerji…)
    processes.json      #     süreç tarifleri: girdi/çıktı oranları, enerji, ısı
    techs.json          #     tech tree
    scenario.json       #     başlangıç koşulları, zafer eşiği
  game/                 # [3] sunum
    graph_view/         #     GraphEdit tabanlı editör
    ui/                 #     HUD, hız kontrolü, kaynak paneli
    main.tscn
  meta/                 # [4]
    content_loader.gd   #     JSON okur, ContentDb kurar (dosya IO core/ disinda)
    replay.gd           #     kosu kaydi + yeniden kosturma
    save_game.gd        #     oyun kaydi: eylem listesi + anlik durum (user://saves/)
  tests/                # test paketi (harici bagimlilik yok)
    test_case.gd        #     minik test tabani
    slice_solution.gd   #     dilimin referans cozumu, replay bicimde
    test_*.gd
  tools/                # headless araclar
    run_tests.gd        #     test kosucusu
    balance_report.gd   #     denge taramasi
    moon_report.gd      #     Ay hatti: uc gunluk su ekonomisi
    nea_report.gd       #     asteroit hatti: adaylar, tanker seferi, net su
    ui_smoke.gd         #     sunum katmani duman testi
docs/
```

---

## 5. Test ve Balans Altyapısı

- **Birim/entegrasyon testi:** projeye ait minik koşucu (`tools/run_tests.gd`), harici
  eklenti yok. Gerekçe: proje ilk günden sıfır bağımlılıkla `godot --headless` altında
  koşabilmeli. GUT ilerde eklenebilir; test tabanı buna göre ince tutuldu.
- **Aşama (stage) mekaniği:** GDScript çalışma-zamanı hatası yalnızca içinde oluştuğu
  fonksiyonu yarıda keser ve çağırana bildirmez — bu yüzden çökmüş bir test sessizce
  "geçti" görünebilir. Her test bölümü bittiğinde `stage_done()` çağırır; koşucu beklenen
  aşamaların hepsinin gerçekleştiğini doğrular.
- **Zorunlu test seti (ilk günden):**
  1. `core/` motor tipi içermiyor (kaynak taraması).
  2. Aynı seed + aynı eylem listesi → bit-birebir aynı son durum.
  3. Kütle/enerji korunumu: hiçbir süreç yoktan kaynak üretmiyor veya kaybetmiyor.
  4. Her `data/` dosyası şemaya uyuyor (yükleme anında doğrulama).
- **Balans taraması:** `tools/` altında headless script — verilen strateji profillerini
  N koşu boyunca simüle edip bitiş sürelerini raporlar. Amaç: "tek optimal çözüm" riskini
  (konsept dökümü §2'deki tek büyük risk) sayısal olarak ölçmek.

---

## 6. Leaderboard

- **v1: yerel.** Skorlar ve replay'ler cihazda tutulur. Sunucu yok.
- **v2: sunuculu.** Sunucu gönderilen skoru kabul etmez; **replay'i headless yeniden
  koşturup** doğrular. Bu, determinizm kuralının asıl varlık sebebi ve mimariyi baştan
  buna göre kurduğumuz için sonradan eklemek maliyetsiz.

---

## 7. İlk Dikey Dilim — Durum: TAMAMLANDI

`su → elektroliz → H₂ + O₂ → yakıt deposu` zinciri kuruldu. Amacı oyunu göstermek değil,
**mimarinin dört katmanının uçtan uca çalıştığını kanıtlamak** ve determinizm testlerini
ilk günden yeşile almaktı; ikisi de sağlandı.

**Dilimin merkez tasarım gerilimi (kasıtlı):** elektroliz stokiyometri gereği 8:1 O₂/H₂
verir, LOX/LH₂ motorları 6:1 ister. Fazla oksijenin gideceği bir yer yoksa tampon dolar,
**geri basınç** elektrolizörleri durdurur ve zincir kilitlenir. Oyuncunun keşfetmesi
gereken şey budur — ve bu, konsept dökümü §4'teki "oksijeni sat mı, üretimde mi kullan?"
kararının en küçük hâli.

**Ölçülen değerler** (`tools/balance_report.gd`):

| Yapılandırma | Skor (tick) | Enerji | Sonuç |
|---|---|---|---|
| Referans çözüm | **183** | 10500/12500 | kazanır |
| Tahliyesiz | — | 0/12500 | O₂ geri basıncı, tam kilitlenme |
| Referans + 2 fazla panel | 183 | 10500/17500 | kazanır, fazlalık skoru iyileştirmez |
| Referans − 1 panel | — | 5500/10000 | enerji açığı, çözülemez |

Enerji ve oksijen **ikisi de bağlayıcı kısıt**: ne fazlası ödüllendiriliyor ne eksiği
affediliyor. Bir dikey dilimden beklenen budur.

**Sıradaki adaylar:**
- O₂ tahliyesi yerine **satış/kullanım** seçeneği (gerçek "sat mı, kullan mı" kararı)
- Delta-v gecikmesi: `SimEdge.delay` alanı hazır, henüz kullanılmıyor
- Seed'in neyi değiştireceği (asteroid bileşimi / başlangıç stoğu / fiyatlar)
- Tech tree ve 2. seviye (Fe-Ni) süreçleri
- Bağlantı kurma ergonomisi: düğüm sayısı arttıkça elle kablolama yorucu hâle geliyor —
  otomatik yönlendirme veya toplu bağlama gerekecek
