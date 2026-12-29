# C-tipi Yakın Asteroit (NEA): Asteroit İstasyonu, Tanker, Takvim

> Tarih: 2026-12-07. Ön koşul: `00-konsept.md` §3–§6, `05-yol-haritasi.md` B3/B5/C,
> `06-teknoloji-bilim-ve-arastirma.md` §7 (pencereler), `07-bilim-agaci.md` §5.4 (kızak),
> `09-ay-hatti.md`. Ay'dan sonraki halka: **uzak ama kuyu yok** (docs/00 §3).

---

## 1. Kararlar (2026-12-07)

| # | Konu | Karar |
|---|---|---|
| N1 | Su nasıl gelir | Asteroitte **ayrı ızgaralı ikinci istasyon** madencilik yapar; iki istasyon arasında **inşa edilmiş tanker** taşır. Haritadaki hat yalnızca rotadır. |
| N2 | İlk modül | Şafak'ın **inşaat kızağında** "madencilik çekirdeği gemisi" inşa edilir, kendi yakıtıyla uçar, varınca yeni ızgaranın **kökü** olur. |
| N3 | Tanker | **Otomatik, pencereye göre:** oyuncu rotayı ve yükü bir kez ayarlar; tanker bir sonraki ucuz pencerede kalkar. Oyuncu tek seferlik "hemen kalk" (pahalı, hızlı) diyebilir. |
| N4 | Seed | Seed **2–3 C-tipi aday** üretir: bileşim (su, karbon), Δv, pencere periyodu, yolculuk süresi farklı. Oyuncu seçer (D7). |
| N5 | Takvim | **Tam takvim şeridi** (docs/06 §7): ucuz dönemler yeşil, pahalı kırmızı. Kalkışta ekonomik-yavaş ya da pahalı-hızlı. |
| N6 | Regolit | Kazıcı **regolit** çıkarır; **rafineri** onu **su** ve **karbona** ayırır (kalan cüruf atılır). Su ve karbon ayrı depolarda durur. ~~Rafineri **iki istasyona da** kurulabilir (ham regolit de taşınabilir).~~ 2026-12-29: regolit madende kalır, rafineri yalnız madende kurulur (§2.1). |
| N7 | Karbon | **Metan yakıtı** (karbon + H₂ + bol O₂ → metan/sıvı oksijen) ve **kompozit yapı elemanı**. Ayrıca **ucuza satılabilir**. |
| N8 | Kompozit | Yalnızca **Yapı Elemanı** üretir (mekanizma ve elektronik metal/PGM ister: sonraki halkalar). Atölye ancak bir **rafineri kurulduktan sonra** kurulabilir (B5 kuralı; bilim ağacı gelince araya araştırma girer). |
| N9 | Teslim | Blok **tek seferde** yayınlanır. |

**Kapsam notu.** docs/07 §5.4'teki yarım ızgaralı **serbest gemi tasarımcısı** bu blokta
yoktur. Gemiler veride tanımlı **sabit modellerdir** (`data/ships.json`); kızakta inşa
edilir, inşaat boyunca üssün kütlesine ve sürüklemesine eklenir. Tasarımcı sonraki adımdır
(docs/11).

## 2. Simülasyon modeli

### 2.1 Çok istasyon (B3)

- `Sim` dünyanın kendisidir ve **Şafak**'ı (istasyon 0) doğrudan taşır — mevcut her şey
  aynen çalışır. Asteroit istasyonları `Sim.outposts` içinde **alt simülasyonlardır**
  (`station_id` 1, 2, …), her birinin kendi ızgarası, deposu, gücü, ısısı ve iskelesi var.
- **Ortak:** kredi (alt istasyonun `credits`'i dünyaya yönlenir), tick, gemiler,
  tedarikçi kilitleri.
- İstasyona özgü eylemler `"station": id` alır (yoksa 0). Dünya eylemleri: gemi inşası,
  fırlatma, rota.
- **Asteroit istasyonunda:** sürükleme ve irtifa yok, gölge yok (sürekli güneş), Dünya'dan
  sipariş yok — malzeme ancak gemiyle gelir.
- Modüllerin `sites` alanı nerede kurulabileceklerini söyler (`leo`, `nea`). Kazıcı yalnızca
  asteroitte; itici, ikmal kolu, O₂ transfer, römorkör yalnızca LEO'da.
- **Asteroitten çıkmayan maddenin modülü o madende kurulmaz (Akin, 2026-12-29):** "Madenlerde o
  madenden çıkmayan hammaddelerle ilgili binalar kurulmasın, rafineriler, depolar vs. Yakıt
  depoları kurulmalı tabii ki." Kural (`Sim.rock_useless`): modül çıkmayan bir maddeyi işliyorsa
  (girdisi), yalnız çıkmayanları ayırıyorsa ya da yalnız çıkmayanları depoluyorsa o asteroitte
  `PlaceError.SITE` alır ve tasarım menüsünde görünmez. "Çıkmayan" yalnız bazı asteroitlerde
  bulunan maddeler için sorulur: Fe-Ni (ve ondan çıkan metal), PGM, nadir toprak; tenörü 0 ise
  çıkmıyordur. Su ve karbon her asteroitte vardır ya da gemiyle gelir; yakıt, oksijen ve yapı
  taşları gemiyle gelir: onların depoları ve üretimi her madende kurulur. Bugünkü veriyle
  C-tipinde kurulamayanlar: Ayırıcı, Karbonil, Metal Silo, Döküm, Makine, PGM ve Nadir Toprak
  rafinerisi, Elektronik (bütün boyları); M-tipinde hepsi kurulur. Önceden kurulu olan modül
  durur ve yeniden düzenlemede taşınır; hazır yerleşim sorulmaz. Aynı kural Maden ve Depo
  sayfalarındaki satırları da gizler (kurulu ya da stokta maddesi varsa satır kalır).
- **Madende fabrika yok, yalnız rafineri (Akin, 2026-12-29):** "Madenlerde fabrika da olmasın
  sadece rafineri olsun. Kayıtlı oyunda kurulu varsa kaldır, yerine omurga yerleştir." Yapı taşı
  üreten dört aile (Kompozit Atölyesi, Dökümhane, Makine Atölyesi, Elektronik Fabrikası; bütün
  boyları) yalnız Şafak'ta kurulur (`modules.json` → `"sites": ["leo"]`; madende
  `PlaceError.SITE`, menüde yok). Maden kazar ve ayırır; su, karbon, Fe-Ni, saf metal, PGM ve
  nadir toprak gemiyle Şafak'a gider, yapı taşı orada üretilir ve madene gemiyle döner. Madende
  kalanlar: kazıcı, bütün rafineriler (Karbonil dahil), yakıt üretimi (Yakıt Ünitesi, Metan),
  depolar. Kayıt yüklenirken madendeki fabrikanın yerine kurulu bir omurga konur
  (`Sim.retired_fill`; basınçlı olanın yerine, oyundaki sökmede olduğu gibi, basınçlı koridor).
  Bedeli iade edilmez.
- **Genel Ambar kalktı (Akin, 2026-12-29):** "Genel ambarı tamamen kaldıralım. Onun yerine
  kontrol modülü genel ambarın verdiği depo kapasitesini versin. Ekstra modüle gerek yok."
  Asteroit Kontrol Modülü artık yeni madenin ilk deposudur: kendi deposuna Genel Ambar'ınki
  eklendi (su, karbon, regolit, Fe-Ni, PGM, nadir toprak ve yapı taşları). Kol yalnız Kontrol ve
  Gemi Limanı'nı kurar. Kayıtta duran Genel Ambar aynı boydaki Ambar'a döner
  (`Sim.retired_twin`): yeri ve alanı aynı kalır, içindeki yapı taşları kaybolmaz. Genel
  Ambar'ın tuttuğu su, karbon ve regolit payı özel depolara sığmazsa gider (büyük boy Genel
  Ambar kurmuş madende stokun yüzde birkaçı).
- **Regolit madende kalır (Akin, 2026-12-29):** "Şafakta regolit ile ilgili her şeyi kaldırsak
  mı? Rafine etmeden regolit üsse gelemez gibi bir durum olur." Regolit **yerel kaynaktır**
  (`resources.json` → `"local": true`): çıkarıldığı istasyonda kalır, gemi taşımaz. Onu işleyen
  dört aile (Regolit Rafinerisi, Manyetik Ayırıcı, PGM ve Nadir Toprak Ayrıştırıcı; bütün
  boyları) ve Regolit Silosu yalnız madende kurulur (`"sites": ["nea"]`; Şafak'ta
  `PlaceError.SITE`, menüde yok). Şafak'a yalnız ürün gelir: su, karbon, Fe-Ni, saf metal,
  PGM, nadir toprak. Fe-Ni regolit sayılmaz (ayrılmış üründür); Karbonil Rafinerisi, karbon
  ve metal siloları iki yerde de kalır. Gerekçe: ham regolitin çoğu cüruftur (C-tipinde
  %80–90, M-tipinde %55–75), taşımak tuzak bir seçenekti. İçerik doğrulaması kuralı korur:
  yerel kaynağı işleyen ya da depolayan modül, o kaynağın üretilmediği yerde kurulabilir
  tanımlanırsa hata verir (`ContentDb.validate`).
  Gemide: taşıma planı, manifesto ("Getir" listesinde regolit yok), yükleme ve danışman
  regoliti atlar; regolite taşıma kuralı ya da sınır konamaz. Lojistikteki "Regolit" grubu
  "Fe-Ni tanesi" oldu (anahtarı `raw` kaldı, kayıttaki sınır Fe-Ni için geçerli). Gemi
  kargosundaki tenör alanları ve `_mix_grade` kalktı: regolit karışmaz, tenör hep adayın
  bileşimidir. Kayıt yüklenirken Şafak'ta kurulu regolit modülünün yerine omurga konur
  (`Sim.retired_fill`, bedeli iade edilmez); gemideki regolit, regolit emirleri, kuralları ve
  sınırları düşer; Şafak'ta deposu kalmayan regolit stoku ilk adımda silinir.
- **B5 — "X kurulunca Y kurulabilir":** `requires_anywhere`, dünyadaki herhangi bir
  istasyonda kurulu modülü arar (`requires_module` istasyon içidir).

### 2.2 Adaylar ve takvim

`scenario.json` → `nea` bloğu aralıkları verir; adaylar seed'den türetilir
(`ContentDb.nea_targets()`, ayrı bir DetRng akışı — sim'in RNG'sine dokunmaz).

- Aday: ad, su ve karbon oranı (binde), `dv_min`, `dv_span`, `period`, `phase`,
  `transit_eco`.
- **Δv(t)** üçgen dalga: pencere merkezinde `dv_min`, yarım periyotta `dv_min + dv_span`.
- **Yeşil pencere:** Δv ≤ `dv_min + dv_span / 5`. Otomatik kalkış yalnızca yeşilde.
- **Ekonomik kalkış:** yakıt = gemi `fuel_per_kms` × Δv(t), süre `transit_eco`.
- **Hızlı kalkış:** her an; yakıt Δv(t) + `fast_dv_extra` üzerinden, süre `transit_eco / 2`.
- **Dönüş bacağı** (asteroitten Şafak'a) aynı takvime bağlıdır ama penceresi gidişinkinden
  **yarım periyot kayıktır** (`Sim.ship_leg_tick`): yeşilde kalkan tanker varınca az bekler,
  bir sonraki gidiş penceresinde Şafak'tadır. Bir gidiş-dönüş ≈ bir periyot. (İlk ölçümde
  iki bacak aynı pencereyi bekliyordu; sefer iki periyot sürüyor, hat yakıtını ödemiyordu.)
- "Hep hızlı" rotada yakıt hızlıya yetmiyorsa gemi takılmaz, yeşilde ekonomik kalkar.
  "Hemen kalk" (tek seferlik) ise yakıt gelene kadar bekler.

### 2.3 Regolit ve rafineri

- Kazıcı, istasyonun bulunduğu adayın bileşimiyle regolit üretir. Depodaki regolitin
  **tenörü** (binde) adayın bileşimidir. 2026-12-29'a kadar regolit gemiyle taşınır, tenörü
  ağırlıklı ortalamayla karışırdı; artık regolit madende kalır (§2.1), karışma yoktur.
- Rafineri çevrimi: regolit girer, tenörüne göre su ve karbon çıkar, kalanı cüruftur.
  Deposu dolan çıktı **cürufla atılır**; rafineri ancak hiçbir çıktısına yer kalmayınca durur.
  (Yoksa dolu karbon silosu suyu da keserdi: ölçümde üretimin yarısı böyle kayboluyordu.)

### 2.4 Gemiler

`data/ships.json`. Durumlar: malzeme bekliyor → inşa ediliyor → hazır (kızakta) →
istasyonda (iskele bekliyor / yanaşık / pencere bekliyor) → yolda.

- **İnşa:** kızağın istasyonunun deposundan fatura ödenir; kızak başına bir gemi.
- **Çekirdek gemisi:** hedef aday seçilir; Şafak'ta yanaşıp yakıt ve başlangıç kiti alır,
  pencerede kalkar, varınca o adayda yeni istasyon kurar ve kendisi kök modül olur.
- **Tanker:** rota = bir asteroit istasyonu + "götür" (Şafak'tan: yapı taşları vb.) +
  "getir" (asteroitten: su, karbon; regolit 2026-12-29'dan beri taşınmaz). Her uçta yanaşır, boşaltır, yükler, yakıt
  alır (yakıt yetmezse bekler), sonra pencereyi bekler. Şafak'ta yükleme bitince
  iskeleyi bırakıp yörüngede bekler; asteroitte pencereye kadar yanaşık kalıp yüklemeyi
  sürdürür.
- **Metan tankeri:** metan yakıtı yakar; dünyada bir metan ünitesi kurulunca açılır.
- İskele **gerçek bir kıtlıktır**: tanker, ikmal kolu ve Dünya kargosu aynı iskeleleri paylaşır.
- Şafak'ta tanker kargo tamamen inmeden kalkmaz (yer açıldıkça boşaltır); ama istasyonda
  **deposu hiç olmayan** kaynak gemide kalır ve gemiyi tutmaz (karbon silosu yoksa karbon geri gider).

## 3. Veri

Sayılar `tools/nea_report.gd` ölçümüyle ayarlandı (§5).

| Ne | Değer |
|---|---|
| Adaylar (`scenario.json` → `nea`) | 3 aday; su 60–180‰, karbon 30–120‰, Δv min 3,8–5 km/s, periyot 4–7 gün, ekonomik yol 1,5–3 gün |
| Çekirdek gemisi | 30 yapı / 16 mekanizma / 12 elektronik, 240 tick; tank 1500 kg, 150 kg/(km/s); kargo 300 |
| Tanker | 24/10/6, 180 tick; tank 1500 kg, **80 kg/(km/s)**; kargo 4000 |
| Metan tankeri | 22/9/5; metan yakıtı, 90 kg/(km/s); metan ünitesi kurulunca |
| Madencilik çekirdeği (kök) | güneş 144 kW, ısı atımı 90 kW (bir kazıcı + bir rafineri yeter), 1 iskele, küçük depolar. G12'den beri yerini Çapa aldı; Çapa'nın ısı atımı 2026-12-12'de 180 kW'a çıktı (ısı kuralı, docs/03 §4) |
| Kazıcı | 20 kg regolit / 10 tick (yalnızca asteroitte) |
| Rafineri | 20 kg regolit / 10 tick → tenörde su + karbon (iki istasyonda da) |
| Büyük Su Tankı | 1000 kg su; 14 yapı / 3 mekanizma; 8 t, sürükleme alanı 4 |
| Karbon satışı | 2 kg → 70 ₢ (35 ₢/kg); **yalnızca Şafak'ta** (karbon tankerle gelir) |
| Kompozit atölyesi | 4 kg karbon → 1 yapı elemanı / 20 tick; rafineri kurulunca (B5) |

## 4. Arayüz

- **Harita:** adaylar, asteroit istasyonları, yoldaki gemiler. Adaya dokununca alt panelde
  bileşim, Δv, yolculuk süreleri ve **takvim şeridi** (önümüzdeki iki periyot).
- Asteroit istasyonuna dokunmak onun ızgarasını açar (D11). Üst panel hangi istasyonda
  olunduğunu söyler.
- **Kızak denetçisi:** gemi inşa düğmeleri, ilerleme, hazır gemiye görev.
- **Gemi paneli:** rota, götür/getir, "hemen kalk".

## 5. Ölçülen denge

`tools/nea_report.gd` (30 gün). Her adayda hazır bir asteroit istasyonu (kazıcı + rafineri
çiftleri, iki büyük su tankı, karbon silosu) ve tek tanker; Şafak bir kuyudur (gelen su ve
karbon sayılır, yakılan itki yakıtı yerine konur). **Net su** = getirilen su − yakıtın su
karşılığı (Şafak yakıtı sudan üretir: 1 kg yakıt = 9/7 kg su).

| Kurulum | Sefer (bacak) | Su/gün | Karbon/gün | Yakıt/gün | **Net su/gün** | İlk su |
|---|---|---|---|---|---|---|
| DG32 (su 86‰), 1 kazıcı, ekonomik | 10 | 197 kg | 58 kg | 166 kg | −16 kg | 9,1. gün |
| DG32, 3 kazıcı, ekonomik | 10 | 352 kg | 86 kg | 166 kg | **+139 kg** | 9,1. gün |
| DG32, 1 kazıcı, hep hızlı | 31 | 234 kg | 122 kg | 708 kg | −676 kg | 1,9. gün |
| PH42 (su 130‰), 1 kazıcı | 10 | 285 kg | 59 kg | 160 kg | +79 kg | 8,7. gün |
| PH42, 3 kazıcı | 10 | 397 kg | 90 kg | 160 kg | **+190 kg** | 8,7. gün |
| GG61 (Δv en düşük), 3 kazıcı | 11 | 441 kg | 96 kg | 168 kg | **+224 kg** | 7,5. gün |

**Okuma.**
- Tek kazıcılı bir asteroit tankerin yakıtını ancak öder; hat **büyüyünce** kârlıdır
  (3 kazıcıda günde ~140–220 kg net su ≈ Ay fiyatıyla 11–18 bin ₢/gün). Yatırım (çekirdek +
  tanker + 3 çift ≈ 75 bin ₢) birkaç günde döner. Dünya-yalnız ekonomi günde ~19 bin ₢.
- 3 kazıcıda darboğaz depodur: tanker yokken (≈4 gün) üretim iki büyük tankı aşar. Oyuncunun
  sonraki kararı: daha çok tank ya da ikinci tanker.
- "Hep hızlı" seferi 3 kat sıklaştırır ama yakıtı 4 kat yakar: acil durum aracıdır, rota değil.
- Seçim gerçek bir karardır: zengin su (PH42) mi, ucuz Δv (GG61) mi.
- İlk su 7,5–9 günde gelir (pencere + yol + dönüş penceresi); 64× hızda ~1,5 dakika.
