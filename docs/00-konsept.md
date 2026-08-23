# Dawn of Expanse — Konsept Dökümü

> **Kod adı:** Dawn of Expanse *(çalışma adı — nihai isim sonra kararlaştırılacak)*
> **Durum:** Erken konsept / beyin fırtınası. Starfarer sonrası proje.
> **Tonal referans:** *The Expanse* — bu oyunun kurduğu ekonominin (yörünge üsleri, asteroid madenciliği, su/yakıt ekonomisi, Dünya-dışı sanayi) olgunlaşmış hâli. Oyun, o çağın **doğuş anını** anlatır: Dünya'dan dışarı ilk kırılgan adımlar.
> **Yapısal/tonal referanslar:** Offworld Trading Company, Factorio / Dyson Sphere ruhu.
>
> Bu belge şimdiye kadar konuşulanları toplar; kararlaşan noktalar ile açık kalan sorular ayrı işaretlenmiştir.

---

## 1. Temel Fikir

Süper gerçekçi, bugün erişilebilir teknolojilerden başlayan, tech tree'si olan bir **mobil üs kurma / üretim zinciri** oyunu. Oyuncu Dünya yörüngesinde bir üs kurar, kaynak çıkarımı ve işleme zincirini büyütür, otomasyona geçer ve **en kısa sürede tam otonom operasyona ulaşarak yüksek skor alır** (speedrun mantığı).

**Tür referansları (tonal/yapısal):** Offworld Trading Company, Factorio/Dyson Sphere ruhu, mobil ölçekte.

### Tasarımın çekirdek prensibi
Bilimsel gerçekçilik **bağımlılıklarda ve oranlarda** korunur, **mutlak zamanda değil**. Yani teknikler, yan ürünler ve "X için önce Y gerekir" ilişkileri gerçek kalır; saat/dakika ölçeği bir mobil oturuma (≈8–15 dk) sıkıştırılır.

---

## 2. Skor ve Oyun Döngüsü

- **Skor = süre.** Ne kadar kısa sürede tam otomasyona ulaşırsan o kadar yüksek skor.
- **Zafer koşulu:** Tüm üretim zincirinin insan müdahalesi olmadan kendi kendine dönmesi (belli bir çıktı/dakika eşiği). Oyuncunun işi kendini gereksiz kılmak — tematik olarak da uzay ekonomisinin gerçek yönü (insandan otonomiye).
- **Üç doğal perde:** Bootstrap → Metal çıkarımı → Otomasyon/endgame.

### Tekrar oynanabilirlik motoru
Speedrun oyununun uzun ömrü için gerekli. Seçenekler (henüz karar yok):
- **Rastgele başlangıç asteroidi** (farklı bileşim → farklı optimal yol).
- **Sabit senaryo + liderlik tablosu** (herkes aynı haritada en iyi zamanı kovalar).
- **Çoklu geçerli strateji** (insan-ağırlıklı hızlı ARGE vs robot-ağırlıklı düz otomasyon — ikisi de kazanabilmeli).

### Tek büyük risk
"Süre = skor" oyunlarında tehlike: oyuncunun tek optimal çözümü ezberleyip her turu aynı oynaması. Panzehir: değişkenlik + dallanan tech tree (tek çizgi değil).

---

## 3. Kaynak Katmanları (Harita / Delta-v Gradyanı)

Gerçek uzay ekonomisinde mesafe km ile değil **delta-v** ile ölçülür. Bu, oyunun harita/lojistik katmanı olur. Her yeni halkaya erişim, bir önceki halkanın yakıt altyapısını gerektirir → doğal "genişleyen ayak izi".

| Halka | Lokasyon | Delta-v / mesafe | Kaynak | Faz |
|-------|----------|------------------|--------|-----|
| 0 | Dünya yüzeyi | Pahalı fırlatma | Her şey (satın alma) | Bootstrap |
| 1 | LEO / yörünge üssü | — | Depolama, montaj | Erken |
| 2 | Ay | Yakın ama yerçekimi kuyusu var | Su buzu, regolith | Erken–orta (NPC tedarik, aşağı bkz.) |
| 3 | C-tipi NEA | Uzak ama kuyu yok | Su, karbon, uçucular | Orta |
| 4 | M/S-tipi NEA | Daha uzak | Metaller, PGM | Geç |
| 5 | Ana kuşak | Çok uzak | Bol metal (ör. Psyche) | Uç oyun |

**Merkez tasarım gerilimi:** "Yakın ama zor çıkarım" (Ay, kuyu var) vs "uzak ama kolay çıkarım" (asteroid, kuyu yok).

---

## 4. Kaynak Seviyeleri (Gerçek Zaman Çizelgesine Dayalı)

Gerçek sektör öngörüleri, hazır bir üç-perdelik ilerleme veriyor. Her kaynak bir öncekini gerektirir:

**1. Seviye — Su & Uçucu Maddeler (erken, hayatta kalma temeli)**
- Su → elektroliz → H₂ + O₂ (yakıt + yaşam desteği).
- Diğer uçucular: karbon (metan/plastik/imalat), azot (tampon gaz), helyum-3 (uzun vadeli/spekülatif).
- Kaynak: Dünya (başta) → Ay (NPC) → C-tipi asteroidler.
- *Gerçekçi mantık:* Su, yörüngede yakıta ve yaşam desteğine dönüştüğü için Dünya'ya taşımaktan çok daha değerli. İlk ticari kaynak muhtemelen Ay buzu, sonra C-tipi NEA.

**2. Seviye — Demir-Nikel & Yapı Malzemesi (orta)**
- Fe-Ni ayrıştırması için olgun teknikler var (Mond süreci vb.).
- Yapı malzemesi = uzayda inşaat, otomasyon altyapısı.

**3. Seviye — Platin Grubu Metaller (PGM) & Nadir Topraklar (geç, skor kaynağı)**
- En değerli ama en geç gelen; en hızlı büyüyen segment.
- Kompakt ve yüksek değerli → Dünya'ya ihraç edilen tek şey bu (gerisi yörüngede kalır).

### Kritik yan mekanik: her şey oksijen üretir
Metal işleme süreçlerinin neredeyse hepsi yan ürün olarak **oksijen** çıkarır (regolith ağırlıkça >%40 oksijen). Yani metal madenciliği aynı anda yakıt/yaşam desteği üretir → "oksijeni sat mı, üretimde mi kullan?" kararının temeli.

---

## 5. Metal İşleme Teknikleri (Tech Tree Malzemesi)

İşleme zincirinin gerçek teknik katmanları. Doğal bir teknoloji ağacı oluşturuyor:

| Katman | Yöntem | Gerektirdiği | Ürettiği |
|--------|--------|--------------|----------|
| Kaba ayrıştırma | Manyetik + mekanik | Az enerji | Fe-Ni, değerli toz, atık |
| Termal | Vakum ayrışma / karbotermal | Yüksek ısı (+karbon) | İndirgenmiş metal + O₂ |
| Elektrokimyasal (MRE) | Magma elektrolizi | Çok yüksek enerji (1600–1800°C) | Sıralı saf metaller + O₂ |
| Elektrokimyasal (MSE/FFC) | Tuz elektrolizi (~950°C) | Orta ısı + tuz stoğu | Metal alaşımı + O₂ |
| Kimyasal | DES çözücü | Çözücü stoğu (yerinde üretilebilir) | Seçici Fe-Ni |
| Biyolojik | Biomining | Zaman + biyokütle | Nadir toprak elementleri |

**Tasarım gerilimi (enerji–ısı–reaktif üçgeni):**
- MRE: reaktif istemez ama devasa enerji/ısı ister.
- MSE/FFC: düşük sıcaklık ama tükettiği tuzu Dünya'dan getir (pahalı lojistik) ya da yerinde üret.
- MRE'nin bonusu: ürünler oksit kararlılığına göre **sırayla** çıkarılabilir (Cr, Mn, Fe, Si, Ti, Al, Mg, Ca) → tek reaktörden seçici "damıtma" = üretim zinciri mekaniği.

---

## 6. Üs Fazları ve Operasyonlar

### Faz 1 — Dünya Yörüngesinde Bootstrap
Başta her şey Dünya'dan fırlatılır (pahalı ama garantili). İlk baskı: bu bağımlılıktan kurtulmak.

İlk operasyonlar (gerçekçi):
- Yakıt deposu (propellant depot) — Dünya'dan geleni biriktirir, transfer araçlarını doldurur.
- Prospeksiyon uyduları — hangi asteroidde ne var, spektroskopiyle tarama (gerçekte ilk adım budur).
- Küçük ölçekli su elektrolizi — ilk yakıt üretimi.
- Montaj/tersane — Dünya'dan parça gelir, yörüngede birleştirilir.
- Transfer aracı ("tanker") operasyonu — Ay'a/NEA'ya gidip dönen gemiler.

### Faz 2 — İlk Kaynak Çıkarımı
- Su/gaz çıkarma tesisi, montaj istasyonu, roket montajı.
- Gelen suyu yakıta çeviren istasyon.
- Dünya üstündeki merkezde ARGE ve satış ofisleri büyütülür.

### Faz 3 — 2. Seviye Madencilik & İşleme
- Metal madenciliği başlar.
- Purifikasyon merkezleri kurulur; ihtiyaçları karmaşıklaşır.
- Kararlar: Enerji → satın al mı, kendin mi üret? Oksijen → sat mı, üretimde mi kullan?
- PGM/yüksek değere ulaş → otomasyonla bitiş.

---

## 7. İşgücü Sistemi

**İnsan (astronot, kimyager, ARGE personeli):** Pahalı — yaşam desteği, oksijen tüketir, radyasyon riski, moral/rotasyon. Ama yaratıcı — ARGE hızını ve arıza çözümünü artırır.

**Robot:** Ucuz, oksijen yemez, 7/24 çalışır. Ama tanımlı işlerle sınırlı, ARGE üretemez.

**Doğal eğri:** Erken oyun insan-ağırlıklı → geç oyun otomasyona kayış. Bu, "kendini gereksiz kıl" zafer koşuluyla da örtüşür.

*(Gerçekçi not: uzayda trend otonom robot sürüleri yönünde — insan tutmak çok pahalı. Bu bir zayıflık değil, tasarım gerilimi olarak kullanılıyor.)*

---

## 8. Ay Mekaniği (KARARLAŞTI)

Ay bir **operasyonel katman değil, bir tedarik seçeneği** (NPC piyasa aktörü). Oyuncu Ay'da madencilik yapmaz, üs kurmaz, işgücü yönetmez → sıfır ek mikro-yönetim, ama dünya canlı hisseder.

**Melez açılış modeli (kararlaştı):**
1. **Tarih = fırsat penceresi açılır.** Belli bir noktada "Ay ticaret koridoru aktif" sinyali belirir (gerçek dünyada Ay ekonomisinin olgunlaşmasını temsil eder). Bu sadece kapının aralanması.
2. **Yatırım = kapıdan geçmek.** Tedarikçin olması için anlaşmayı imzalaman / altyapıya yatırım yapman gerekir (ARGE zamanı, kaynak veya bir kerelik bedel). Fırsat herkese açık ama değerlendirmek oyuncunun kararı.

**Rolü:** Ay, 1. seviye kaynakları (su/oksijen) Dünya'dan ucuza sunarak oyuncuyu 2. seviyeye (metal) daha hızlı geçmekte serbest bırakır. "Su derdini azalt, asıl işe odaklan." Speedrun mantığıyla uyumlu — doğru zamanda açmak bir optimizasyon kararı.

**Gerçekçi gerekçe:** Ay'ın yerçekimi kuyusu Dünya'nınkinin çok altında → oradan yörüngeye malzeme çıkarmak fizik olarak çok daha ucuz.

**Frenleme (oyunu bozmasın diye — seçenekler):**
- Kapasite/gecikme sınırı (acil ihtiyaçta yine kendi üretimin gerekir).
- Fiyat dalgalanması (piyasaya bağımlılık risk taşır).
- Sadece 1. seviye verir; asıl skor kaynağı metalleri vermez.

---

## 9. PGM Fiyat Çöküşü Mekaniği (Fikir)

Gerçekte devasa miktarda PGM piyasaya sürmek fiyatı çökertir. Oyuna "fiyat çöküşü" mekaniği eklenebilir: çok fazla PGM basarsan birim değeri düşer → oyuncuyu tek kaynağa yığılmak yerine çeşitlendirmeye zorlar.

---

## 10. Açık Sorular / Karar Bekleyenler

- [ ] **Ölçek:** Tek üs (derinlemesine, Oxygen Not Included ruhu) mu, çoklu üs + ticaret ağı (Factorio ruhu) mu? — mobil kısalığı düşünülünce muhtemelen tek/az üs.
- [ ] **Zaman akışı:** Gerçek zamanlı (refleks/dikkat) mı, tur-tabanlı / eylem-noktası (sakin ama zeki, satranç gibi) mı? Mobilde ikincisi daha rahat.
- [ ] **Skor:** Saf süre mi, süre + verimlilik (kaynak/bina) bileşimi mi? Saf süre temiz ama tek-çözüm riskini artırır.
- [ ] **Tekrar oynanabilirlik:** Rastgele asteroid mi, sabit senaryo + leaderboard mı?
- [ ] **Ay yatırımı türü:** Tek seferlik bedel mi, süregelen taahhüt mü? (Muhtemelen tek seferlik = daha yalın.)
- [ ] **Ay penceresi kapanır mı?** İstediğin an yatır (affedici) vs süre sonra pahalılaşır (baskı/canlı).
- [ ] **Ay kademeli mi?** Tek düğme mi, küçük mini-dal mı? (Kısa oyunda tek kademe muhtemelen yeter.)

---

## Özet Akış

```
Dünya yörüngesinde bootstrap
      ↓
Su/yakıt altyapısı (elektroliz, depot)
      ↓
[Ay anlaşması — opsiyonel hızlandırıcı: tarih açar + yatırım aktive eder]
      ↓
2. seviye metal madenciliği (Fe-Ni)
      ↓
Purifikasyon + enerji/oksijen kararları
      ↓
PGM / yüksek değer (fiyat çöküşü riski)
      ↓
Tam otomasyon = zafer.  Süre = skor.
```
