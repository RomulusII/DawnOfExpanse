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
| N6 | Regolit | Kazıcı **regolit** çıkarır; **rafineri** onu **su** ve **karbona** ayırır (kalan cüruf atılır). Su ve karbon ayrı depolarda durur. Rafineri **iki istasyona da** kurulabilir (ham regolit de taşınabilir). |
| N7 | Karbon | **Metan yakıtı** (karbon + H₂ + bol O₂ → metan/sıvı oksijen) ve **kompozit yapı elemanı**. Ayrıca **ucuza satılabilir**. |
| N8 | Kompozit | Yalnızca **Yapı Elemanı** üretir (mekanizma ve elektronik metal/PGM ister: sonraki halkalar). Atölye ancak bir **rafineri kurulduktan sonra** kurulabilir (B5 kuralı; bilim ağacı gelince araya araştırma girer). |
| N9 | Teslim | Blok **tek seferde** yayınlanır. |

**Kapsam notu.** docs/07 §5.4'teki yarım ızgaralı **serbest gemi tasarımcısı** bu blokta
yoktur. Gemiler veride tanımlı **sabit modellerdir** (`data/ships.json`); kızakta inşa
edilir, inşaat boyunca üssün kütlesine ve sürüklemesine eklenir. Tasarımcı sonraki adımdır.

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
- Dönüş bacağı aynı takvime bağlıdır: varış penceresi kaçırılırsa gemi sonrakini bekler.

### 2.3 Regolit ve rafineri

- Kazıcı, istasyonun bulunduğu adayın bileşimiyle regolit üretir. Depodaki regolitin
  **tenörü** (su ve karbon, binde) ağırlıklı ortalamayla izlenir; gemiyle taşınan regolit
  tenörünü yanında götürür.
- Rafineri çevrimi: regolit girer, tenörüne göre su ve karbon çıkar, kalanı cüruftur.

### 2.4 Gemiler

`data/ships.json`. Durumlar: malzeme bekliyor → inşa ediliyor → hazır (kızakta) →
istasyonda (iskele bekliyor / yanaşık / pencere bekliyor) → yolda.

- **İnşa:** kızağın istasyonunun deposundan fatura ödenir; kızak başına bir gemi.
- **Çekirdek gemisi:** hedef aday seçilir; Şafak'ta yanaşıp yakıt ve başlangıç kiti alır,
  pencerede kalkar, varınca o adayda yeni istasyon kurar ve kendisi kök modül olur.
- **Tanker:** rota = bir asteroit istasyonu + "götür" (Şafak'tan: yapı taşları vb.) +
  "getir" (asteroitten: su, karbon, regolit). Her uçta yanaşır, boşaltır, yükler, yakıt
  alır (yakıt yetmezse bekler), sonra pencereyi bekler. Şafak'ta yükleme bitince
  iskeleyi bırakıp yörüngede bekler; asteroitte pencereye kadar yanaşık kalıp yüklemeyi
  sürdürür.
- **Metan tankeri:** metan yakıtı yakar; dünyada bir metan ünitesi kurulunca açılır.
- İskele **gerçek bir kıtlıktır**: tanker, ikmal kolu ve Dünya kargosu aynı iskeleleri paylaşır.

## 3. Veri

Sayılar ilk taslaktır; `tools/nea_report.gd` ile ayarlanır (§5).

## 4. Arayüz

- **Harita:** adaylar, asteroit istasyonları, yoldaki gemiler. Adaya dokununca alt panelde
  bileşim, Δv, yolculuk süreleri ve **takvim şeridi** (önümüzdeki iki periyot).
- Asteroit istasyonuna dokunmak onun ızgarasını açar (D11). Üst panel hangi istasyonda
  olunduğunu söyler.
- **Kızak denetçisi:** gemi inşa düğmeleri, ilerleme, hazır gemiye görev.
- **Gemi paneli:** rota, götür/getir, "hemen kalk".

## 5. Ölçülen denge

`tools/nea_report.gd` — yazılınca doldurulacak.
