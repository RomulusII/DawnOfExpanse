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
| F3 | Ürün | Metalden **yapı elemanı** ve **mekanizma**; ayrıca ham metal Şafak'ta **ucuza satılabilir**. Elektronik Dünya'dan gelmeye devam eder (PGM: 3. perde). |
| F4 | Açılış | M-tipi adaylar haritada **kilitli** görünür; ilk asteroit istasyonu kurulunca açılır (B5). Önce su, sonra metal. |
| F5 | Gemi | **Oyuncu tasarlar.** Sıvı taşıyan gemide sıvı tankı, gaz taşıyanda gaz tankı, katı taşıyanda ambar: hangi parçadan çok varsa o yükü çok taşır. Sabit modeller yalnızca hazır tasarım örneğidir. |
| F6 | Tasarımcı | **Kızak bölgesinde yarım ızgara** (docs/07 §5.4): gemi 22×40 gemi hücrelik bölgede parça parça kurulur; istasyon tasarım moduyla aynı kod ve dokunuşlar. Tasarım kaydedilir, tekrar inşa edilir. |
| F7 | Tahsis | Hangi geminin hangi taşımaya ayrılacağına **oyuncu** karar verir. Bir gemi **birden çok üsse** tahsis edilebilir; yetmezse üssün depoları dolar ve **üretim durur** (sihirli taşıma yok). |
| F8 | Lojistik | **Lojistik ekranı, iki katman:** istasyon başına **kurallar** ("Şafak'ta karbon 500 kg altına düşmesin", "M-tipinden Fe-Ni'yi topla") ve **gemi tahsisi**; gemiler yükü ve kalkışı kurallara göre kendisi seçer. Bir gemiye **sabit manifesto** verilirse kuralları geçersiz kılar. İşleme yeri kısıtsızdır: hangi malzemenin nereye gideceğine oyuncu karar verir. |
| F9 | Danışman | Oyunun **kural tabanlı, deterministik** danışmanı **önerir, oyuncu onaylar**: hat başına uygun gemi, gereken sefer sıklığı, "bu tahsis yetmez, X günde depo dolar" uyarısı, bir yük için hangi parçalarla gemi tasarlanacağı. "Uygula" ile öneri tahsise dönüşür. Dış yapay zekâ yok. |
| F10 | Rotalar | Gemiler **hep Şafak üzerinden** uçar; asteroitler arası doğrudan hat yok. Birden çok üsse tahsisli gemi Şafak → A → Şafak → B → … döner. |
| F11 | Teslim | **Üç adımda**, her biri test edilip yayınlanır: (1) gemi tasarımcısı, (2) lojistik ekranı + danışman, (3) M-tipi adaylar ve Fe-Ni süreçleri. Bu üç adımdan **önce** işgücü ve bakım gelir (docs/12 W8); tasarımcıya yaşam bölmesi parçası eklenir. |

## 2. Adım 1 — Gemi tasarımcısı

### 2.0 Uygulanan ilk sürüm: liste tasarımı (2026-12-10)

Izgara ve kargo sınıfları (aşağıdaki taslak) henüz yok. Bugünkü sürüm:

- Kızakta bir modele dokununca **Gemi tasarımı** penceresi açılır. Model (Tanker,
  İş Gemisi…) gemi rolünü belirler; üstüne `ships.json` → `parts` parçaları − / + ile
  eklenir (her biri en çok 8). Aletli gemide aletler de burada seçilir.
- Parçalar: **Ek yakıt tankı** (+500 kg yakıt, 0,6 t), **Kargo bölmesi** (+1000 birim,
  1 t), **Ek motor** (motor sınırı +10 t, 0,8 t). Her parça faturaya, işe ve kütleye eklenir.
- Yakıt kütleyle orantılı yanar (`ShipDef.fuel_for`): ağır tasarım daha çok yakar.
- **Motor sınırı:** modelin motorları, tüm aletleriyle dolu modelin %110'unu
  kaldırır. Dolu kütle (kuru + yakıt + kargo) bunu aşarsa tasarım onaylanmaz
  ("Motor az"); ek motor gerekir. Sim de reddeder (`build_ship` → `parts`).
- Pencerenin altında fatura, inşa işi, kuru/dolu kütle, motor sınırı, yakıt
  (1 km/s başına ve tam depoyla Δv) ve kargo canlı güncellenir.
- Gemi `parts` taşır (kayıtta); bütün kurallar `Sim.ship_def(sh)` türetilmiş
  tanımını okur (`ContentDb.ship_variant`).

Aşağısı sonraki adımların taslağıdır.

Sayılar ve parça listesi uygularken netleşir; denge `tools/` ölçümüyle ayarlanır.

### 2.1 Kargo sınıfları

Her kaynağın bir **kargo sınıfı** olur (`resources.json` → `cargo`). Bir gemi bir
kaynağı ancak o sınıfın parçası varsa taşır; kapasite o sınıftaki parçaların toplamıdır.

| Sınıf | Parça | Kaynaklar |
|---|---|---|
| Sıvı | sıvı tankı | su |
| Gaz | gaz tankı | H₂, O₂ |
| Kriyo | kriyo tankı | itki yakıtı, metan yakıtı |
| Katı | ambar | regolit, karbon, (Fe-Ni, metal), yapı elemanı, mekanizma, elektronik |

Bugünkü tek `cargo_capacity` sayısı yerini sınıf başına kapasiteye bırakır. Gemi
deposu hâlâ tek sözlüktür (`Ship.cargo`); yükleme sınıf kapasitesine bakar.

### 2.2 Parçalar

Gemi parçaları istasyon modüllerinden küçüktür ve **kendi kataloğundadır**
(`data/ship_parts.json`). Her parçanın kütlesi, maliyeti, inşaat süresi ve bağlantı
yanları vardır; yerleşim kuralları istasyonunkiyle aynıdır, kod paylaşılır.

| Parça | Rolü |
|---|---|
| Kokpit / kontrol | Her geminin kökü, tam bir tane |
| Omurga | Bağlantı; kütlesi az |
| Motor (H₂/O₂ ya da metan) | İtki; geminin yaktığı yakıtı belirler. Ağzının önü boş kalmalı |
| Yakıt tankı | Geminin kendi yakıtı (Δv bütçesi) |
| Sıvı / gaz / kriyo tankı, ambar | Kargo, §2.1 |
| Çekirdek bölmesi | Gemiyi tek yönlü yapar: varınca yeni istasyonun kökü olur (bugünkü çekirdek gemisi) |

### 2.3 Türetilen değerler

- **Kuru kütle** = parçaların kütlesi. **Maliyet ve inşaat süresi** = parçaların toplamı.
- **Yakıt tüketimi** kütleye bağlıdır: ağır gemi aynı Δv için daha çok yakar. Yüklü
  gidiş boş dönüşten pahalıdır. (Bugünkü sabit `fuel_per_kms` bu hesabın sonucu olur.)
- Tasarım ekranında kapasite, kütle, dolu/boş Δv ve tahmini sefer yakıtı **canlı**
  görünür.
- Tasarım dünyaya kaydedilir (eylem olarak; replay aynen oynar), adlandırılır ve
  kızakta tekrar inşa edilir. Bugünkü üç model (çekirdek gemisi, tanker, metan
  tankeri) **hazır tasarım** olarak gelir.

### 2.4 Bu adımda değişmeyen

Rota, tahsis ve "getir/götür" bugünkü gibi kalır (adım 2'de lojistik ekranına
taşınır). Kayıtlar ve eski replay'ler çalışmaya devam eder: hazır tasarımlar bugünkü
modellerle aynı değerleri verir.

## 3. Adım 2 — Lojistik ekranı ve danışman (çerçeve)

- **Kurallar** istasyon başınadır: *en az tut* (altına düşerse getir), *topla* (üretileni
  Şafak'a taşı), *gönder* (Şafak'tan buraya şu kadar götür).
- **Tahsis:** gemi → bir ya da birden çok üs. Gemi her turda kurallara bakıp yükünü
  seçer; kalkış bugünkü pencere mantığıyla. Sabit manifesto kuralların yerine geçer.
- **Yetmezlik gerçek:** taşınmayan ürün depoda kalır, depo dolunca üretim durur.
- **Danışman** her hat için gereken taşıma hızını üretim hızından hesaplar, tahsisli
  filonun kapasitesiyle karşılaştırır: yeterli / "X günde depo dolar" / önerilen gemi
  ve parça karışımı. "Uygula" öneriyi tahsise çevirir.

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
