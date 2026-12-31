# Bilim: Laboratuvarlar, Araştırma Gemisi ve Bilim Ekranı

> Tarih: 2026-12-10. Durum: **Uygulandı (2026-12-10)**; ayrıntılar §10. Ön koşul:
> `06-teknoloji-bilim-ve-arastirma.md` (yerler, olgunluk zinciri, gemi),
> `07-bilim-agaci.md` (80 düğümlük taslak, §5 mekanik), `12-isgucu-ve-bakim.md`
> (ekip), `13-kilitler.md` (K6: bazı kilitler araştırmaya döner).

> **Değişiklik (2026-12-31, "Tek bilim"):** Dünya ve Yörünge ayrımı kalktı.
> Tek puan havuzu, tek sıra, tek ağaç var: enstitü de çekirdekler de aynı sıraya
> puan verir; düğümün yeri yoktur, yalnız (varsa) istediği laboratuvar vardır.
> Aşağıda "D", "Y", "aşama", "yer başına kuyruk", "Dünya/Yörünge sekmesi" geçen
> her yer bu kuralla okunur. Güncel kural: `05-proje-kararlari-ve-3d-us.md`,
> "Tek bilim" başlığı.

docs/07 80 düğümlük bir taslak. Çoğu henüz oyunda olmayan teknolojilere bağlı (MRE,
FFC, kütle sürücü…). Bu belge ilk oynanabilir sürümü tanımlar:

- iki araştırma ağacı (Dünya, Yörünge) ve anomali çözen araştırma gemisi,
- bugünkü oyun sistemlerine **gerçekten etki eden** 26 düğüm,
- bilim ekranı.

Kalan düğümler, ilgili teknolojiler oyuna girdikçe aynı veri biçimiyle eklenir.

---

## 1. Kararlar (2026-12-10)

| # | Konu | Karar |
|---|---|---|
| S1 | Başlangıç | **Hiç laboratuvar yok.** Bilim ekranı açılır ama ağaç gri. |
| S2 | Ekran düzeni | **Yerlere göre tablar:** Dünya · Yörünge · Gemi. Çok aşamalı düğüm her tabda kendi aşamasıyla görünür. |
| S3 | Lab yokken | O tabın **tüm ağacı gri**, üstte "Laboratuvar yok" mesajı ve kurma düğmesi. |
| S4 | Dünya enstitüsü | **Krediyle kurulur.** Seviyesi parayla artar, bütçe ayarlanır (docs/07 §5.1). |
| S5 | Kapsam | **Hepsi birden:** Dünya enstitüsü, yörünge ARGE çekirdeği + 8 eklenti, araştırma gemisi ve aletleri. |
| S6 | Kilitlerle bağ | Bazı modüller araştırmaya bağlanır (docs/13 K6): metan ünitesi ve metan tankeri, kompozit atölyesi. |
| S7 | Araştırma gemisi | **Yalnızca anomali çözer**, kendi ağacı yok. Adaylardaki anomaliler doğru aletle çözülünce Dünya/Yörünge ağacındaki özel düğümlerin kilidini açar (§2.3). Gemi sekmesi anomali listesidir. |

## 2. Araştırma yerleri

### 2.1 Dünya ARGE enstitüsü (D)

- **Kuruluş:** Dünya panelinden ya da bilim ekranından, 40.000 ₢.
- **Bütçe:** Seviye 1–3, her seviyenin en yüksek bütçesi var. Bütçe 0 ile bu değer
  arasında ayarlanır. Her saat (60 tick) bütçe düşülür ve **D puanı = bütçe / 10**
  eklenir: doğrusal, hesaplanabilir.

  | Seviye | En yüksek bütçe | Yükseltme bedeli | Yükseltme süresi |
  |---|---|---|---|
  | 1 | 500 ₢/saat | (kuruluş) | — |
  | 2 | 1.200 ₢/saat | 50.000 ₢ | 1 gün |
  | 3 | 2.500 ₢/saat | 100.000 ₢ | 2 gün |

- **Kesinti ve boşta kalma:**
  - Kredi bütçeye yetmezse bütçe o saat ödenmez, puan gelmez ve uyarı çıkar.
    İlerleme silinmez.
  - Kuyruk boşsa enstitü para harcamaz.

### 2.2 Yörünge ARGE çekirdeği (Y)

- **Modül `rd_core`:** basınçlı, karmaşık iş. Başlangıçta kurulabilir (yaşam birimi
  gibi). Asteroitte de kurulabilir.
- **Puan:** Her çalışan çekirdek **saatte 15 puan (otonomi) + istasyondaki kalıcı
  ekip başına 60 puan** üretir. Ekip kurulum ve bakım havuzundan ayrı sayılır
  (docs/12): yaşam birimindeki kişi hem bakıma koşar hem labda çalışır. Bu bir
  sadeleştirme; ileride ayrılabilir.
  - Güç ister, ısı üretir.
  - Bozuksa (docs/12 arıza) puan üretmez.
- **Eklentiler:** 8 modül, çekirdeğe **basınçlı gövdeyle bağlı** kurulunca sayılır (docs/07 §2;
  2026-12-10'a kadar bitişiklik şarttı).
  - Kendi alanının düğümlerine **%50 ek puan** verir.
  - Bazı düğümler eklentiyi **zorunlu** tutar.
  - Zorunluluk dünya genelinde aranır: herhangi bir istasyonda bağlı eklentisi
    olan bir çekirdek yeter.

| Eklenti | Alan | Tür | Zorunlu tuttuğu düğümler |
|---|---|---|---|
| Malzeme laboratuvarı | mal | basınçlı | mal_composite (Y) |
| Proses deney ünitesi | kim | basınçlı | kim_bubble |
| Güç test platformu | enj | dış (kafes) | enj_bus |
| Akışkan fiziği rafı | isi | basınçlı | isi_twophase |
| İtki laboratuvarı | itk | dış (kafes) | itk_engine |
| Gözlemevi | kes, mad | dış (kafes) | kes_range |
| Biyoloji laboratuvarı | yas | basınçlı | yas_physio, yas_eclss (Y) |
| Dış deney platformu | rob + maruziyet | dış (kafes) | mal_exposure, enj_pv_rad |

### 2.3 Araştırma gemisi ve anomaliler

> **Değişiklik (2026-12-10, S7):** İlk sürümde geminin kendi puan havuzu ve G
> aşamaları vardı. Gereksiz karmaşıklıktı: gemi artık **yalnızca anomali çözer**,
> kendi ağacı yoktur. Çözülen anomali Dünya ya da Yörünge ağacındaki bir düğümün
> kilidini açar (`requires_anomaly`). Aşağıdaki "G puanı" anlatımının yerine bu
> kural geçerlidir; ayrıntı §10.

- **Anomali:** bazı adayların üstünde durur (seed'den türetilen aday listesinde
  sabit sıra). Her anomali bir alet ve bir süre ister:

  | Anomali | Alet | Süre | Açtığı düğüm |
  |---|---|---|---|
  | Beklenmedik su izi | Bilim Güvertesi | 24 sa | kes_volatiles (D) |
  | Düşük yoğunluk | Bilim Güvertesi | 36 sa | kes_radar (Y, gözlemevi) |
  | Akışkan yüzey | İniş aracı | 48 sa | mad_surface (D), mad_dig (Y) |
  | Radyasyon zirvesi | Bilim Güvertesi | 30 sa | yas_deep_rad (Y, biyoloji lab.) |

  (2026-12-13, docs/11 G14: spektrometre, radar ve dozimetre tek parça oldu:
  **Bilim Güvertesi**, her araştırma gemisinde var. İniş aracı ayrı parça, yalnız
  Araştırma Gemisi Mk2'de.)

  Dördüncü anomali ilk üç adayın dışında: NEA taraması ya da spektroskopi menzili
  onu haritada gösterir.
- **Çözüm:** doğru aletli gemi adayda her saat bir saat ilerletir; süre dolunca
  anomali çözülür ve ilerlemesi kalıcıdır. Yanlış aletli gemi bir şey yapmaz.

Eski plan (yerine yukarıdaki geçti):

- **İnşa:** Kızakta inşa edilir; kızak kurulunca açılır. Gemi tasarımcısı (docs/11
  adım 1) gelene kadar sabit bir gövdedir. İnşa sırasında **aletler** seçilir.
- **Aletler:** her biri fatura ve kütle ekler; kütle yakıt tüketimini artırır.

  | Alet | Gerçek karşılığı | Açtığı araştırma |
  |---|---|---|
  | Spektrometre | Hayabusa2 NIRS3 | kes_volatiles |
  | Radar | — | kes_radar |
  | İniş aracı | MASCOT | mad_surface, mad_dig (G) |
  | Dozimetre | — | yas_deep_rad |

- **Görev:** Gemi haritadan bir adaya gönderilir (çekirdek gemisi gibi). Vardığında
  oyuncu geri çağırana kadar kalır. Orada **alet başına saatte 30 G puanı** üretir.
  - Bu puan yalnızca o aleti ve o adayın sınıfını isteyen düğümlere gider.
  - Bugün bütün adaylar C-tipi; "sınıf başına" düğümler şimdilik yalnızca C için var.
- **Dönüş:** Gemi dönüş penceresiyle Şafak'a döner, yakıt alır, yeniden gönderilir.
- **Ertelenenler:** Hedef bilgisi (kesin bileşim, iç yapı) sonraki adımda gelecek.
  Bugün adayların bileşimi zaten biliniyor.

## 3. Araştırma mekaniği

- **Puan havuzları:** D (dünya), Y (dünya, bütün çekirdeklerin toplamı). Gemi
  puan üretmez, anomali çözer (§2.3).
- **Kuyruklar:** Her yerin kendi kuyruğu var. Puan kuyruktaki **ilk araştırılabilir**
  aşamaya gider. Koşulu eksik olan (eklenti yok, önceki aşama bitmedi) atlanır ve
  sırada **kırmızı**, nedeniyle bekler.
- **Sıraya alma** (karar 2026-12-10): şu an puan alamayacak düğüm sıraya alınmaz
  (laboratuvar/eklenti yok, anomali çözülmedi); düğme kapalıdır, nedeni ayrıntıda
  yazar. Ön koşulu eksik düğüm, eksik ön koşulları zaten sıradaysa alınır
  ("önce X, sonra Y" planı).
- **Aşamalar:** Çok aşamalı düğümün aşamaları sırayla gelir (D → Y). Düğüm son
  aşama bitince açılır.
- **Düğüm türleri:**
  - **K (keşif):** bir kez araştırılır.
  - **A (alt teknik):** birkaç seviyesi var; seviye n'nin bedeli taban × n.
  - **T (tekrarlanabilir):** sonu yok; bedel her seviyede %50 artar.
- **Taban bedeller (puan):** kademe I 200 · II 600 · III 1.500 · IV 4.000.
- **Etkiler:** tamsayı binde oranlarla (‰) hesaplanır, çekirdekte kayan nokta
  kullanılmaz. Etki türleri:
  - modül çıktısı, enerjisi, kapasitesi;
  - robot hızı, bakım yükü, kurulum işi;
  - ekip tüketimi ve maaşı, gemi yakıtı;
  - haritadaki aday sayısı;
  - kilit açma (`requires_research`).

## 4. Düğümler (ilk sürüm, 26)

Yer sütunu: D = Dünya, Y = Yörünge. Ok, aşama sırasını gösterir. Son beş düğüm
(S7 değişikliği) önce bir anomalinin çözülmesini ister.

| ID | Ad | Yer | Tür | Kad. | Ön koşul / gereken | Etkisi |
|---|---|---|---|---|---|---|
| mal_simulant | Regolit simülantı | D | K | I | — | Kimya ve madencilik dallarının kapısı |
| kim_electro | Elektrokimya temelleri | D | A ×3 | I | — | Elektroliz enerjisi −%5/sv |
| kim_catalyst | Katalizör geliştirme | D | T | I | kim_electro | Yakıt tesisi enerjisi −%3/sv |
| enj_pv | Güneş hücresi verimi | D | T | II | — | Panel çıktısı +%4/sv |
| enj_battery | Batarya kimyası | D | A ×3 | I | — | Batarya kapasitesi +%10/sv |
| isi_heatpump | Isı pompası | D | A ×3 | II | — | Radyatör kapasitesi +%8/sv |
| kes_survey | NEA tarama kapsamı | D | A ×2 | I | — | Haritada +1 aday/sv |
| itk_methane | Metan motorları | D | K | II | mal_simulant | **Açar:** metan ünitesi, metan tankeri |
| itk_nea_fuel | Asteroitte yakıt üretimi | D | K | II | kes_spec_water | **Açar:** madende Yakıt ve Metan üniteleri |
| rob_autonomy | Gecikmeye dayanıklı otonomi | D | A ×3 | II | — | Robotun karmaşık iş hızı +1/sv |
| mal_composite | Karbon kompozit | D → Y | K | II | mal_simulant; Y: Malzeme lab. | **Açar:** kompozit atölyesi |
| yas_eclss | Kapalı döngü yaşam desteği | D → Y | A ×3 | II | Y: Biyoloji lab. | Ekip O₂ ve su tüketimi −%15/sv |
| kim_bubble | Mikroyerçekiminde gaz ayrıştırma | Y | K | II | kim_electro; Proses ünitesi | Elektroliz enerjisi −%15 (§10) |
| isi_twophase | İki fazlı akış ve kaynama | Y | K | II | Akışkan rafı | Radyatör kapasitesi +%15 |
| enj_bus | Güç dağıtımı | Y | A ×2 | II | Güç test platformu | Tüm modüllerin güç tüketimi −%5/sv |
| mal_exposure | Uzay ortamı maruziyeti | Y | A ×3 | II | Dış deney platformu | Bakım yükü −%10/sv |
| enj_pv_rad | Hücre radyasyon dayanımı | Y | A ×2 | II | Dış deney platformu | Panel çıktısı +%3/sv |
| mal_vacweld | Vakumda kaynak | Y | K | II | — | Kurulum işi −%10 |
| rob_dexterity | İnce manipülasyon | Y | A ×2 | II | — | Robotun basit iş hızı +2/sv |
| itk_engine | Motor verimi | Y | A ×3 | II | İtki lab. | Gemi yakıt tüketimi −%5/sv |
| kes_range | Spektroskopi menzili | Y | A ×2 | I | Gözlemevi | Haritada +1 aday/sv |
| yas_physio | Uzun süreli fizyoloji | Y | A ×3 | II | Biyoloji lab. | Ekip günlük maaşı −%10/sv |
| mad_dig | Mikroyerçekiminde kazı | Y | K | II | mal_simulant; anomali: Akışkan yüzey | Kazıcı enerjisi −%25 |
| mad_surface | Yüzey mekaniği (C-tipi) | D | K | II | anomali: Akışkan yüzey | Kazıcı çıktısı +%20 |
| kes_volatiles | Uçucu madde ölçümü (C-tipi) | D | K | II | anomali: Beklenmedik su izi | Rafinerinin su verimi +%10 |
| kes_radar | İç yapı radarı (C-tipi) | Y | K | II | Gözlemevi; anomali: Düşük yoğunluk | Kazıcının bakım yükü −%25 |
| yas_deep_rad | Derin uzay radyasyonu | Y | K | II | Biyoloji lab.; anomali: Radyasyon zirvesi | İş gemisi mürettebat maaşı −%20 |

Her eklentinin en az bir düğümü var. Her yerin en az bir kilit açan ya da güçlü
düğümü var:

- D: itk_methane;
- Y: mal_composite, kim_bubble;
- anomaliler: mad_surface, kes_volatiles.

## 5. Bilim ekranı

- **Giriş:** üst çubukta **Bilim** düğmesi (Harita'nın yanında). Bir araştırma
  bitince düğme işaretlenir (Harita ● gibi).
- **Tablar:** **Dünya · Yörünge · Gemi.**
- **Durum şeridi:** her tabın üstünde o yerin durumu:
  - Dünya: seviye, bütçe kaydırıcısı, puan/saat, yükseltme düğmesi.
  - Yörünge: çekirdek sayısı, bitişik eklentiler, puan/saat.
  - Gemi: ağaç yok; hedefteki gemiler ve ne yaptıkları, **bilinen anomaliler**
    (aday, gereken alet, ilerleme, açtığı düğümler). Anomaliye dokunmak haritada
    adayı açar.
- **Lab yokken (S3):** tabın tüm ağacı gri. Şeritte "Laboratuvar yok" ve tek bir
  çıkış düğmesi:
  - Dünya: "Enstitü kur — 40.000 ₢";
  - Yörünge: "ARGE çekirdeği ekle" (tasarım modunu açar, araç seçili);
  - Gemi: "Kızakta araştırma gemisi inşa et" (kızak yoksa kızağın kilidini
    söyler).
- **Sıra (tabın üstünde):** numaralı dikey liste, yukarıdan aşağı puan alır.
  Her satırda ad, durum (*▶ araştırılıyor · sırada · ✗ bekliyor: neden*) ve
  ilerleme `110 / 600 puan`; ▲ ▼ ✕ düğmeleriyle sıra değişir ya da çıkar.
- **Ağaç:** soldan sağa ön koşul derinliği; sütunda kartlar üst üste, kart
  ebeveyninin hizasına çekilir. Ön koşul bağları kartların arkasında eğri okla
  çizilir (bitmiş ön koşuldan yeşil, seçili kartın bağları turuncu). Başka
  sekmede araştırılan ön koşullar soluk kart olarak görünür; dokununca o
  sekmeye geçer. Hiç bağı olmayan düğümler altta "İyileştirmeler"
  ızgarasındadır. Ağaç ekrana sığmazsa (telefon, 2026-12-27)
  **girintili liste** olur: kart en derin ön koşulunun altında bir girinti içeridedir,
  diğer ön koşullar altında "+ ad ›" satırıdır (dokununca o karta gider). Yatay
  kaydırma yoktur (`game/sci_tree.gd`).
- **Kart:** ad ve tek satır durum, oyuncunun dilinde: *Seviye 1/3 · %40 ·
  sırada 2. · Gözlemevi gerekli · (anomali çözülmeli) · önce Dünya'da*. Ön
  koşulu bitmemiş kart yalnızca gridir; bitmiş kartın adının başında ✓ vardır
  ve kart yeşildir (ayrıca "tamamlandı" yazmaz).
- **Kart ayrıntısı:** karta dokununca açılır; açıklama, nerede araştırılır,
  ilerleme, "Gerekenler", etkisi (yeşil), açtığı modüller, "Sıraya ekle / Sıradan
  çıkar" düğmeleri.
- **Bildirim:** "Araştırma tamamlandı: Elektroliz verimi (seviye 2)" gibi.

## 6. Veri ve çekirdek

- **`data/science.json`:**
  - Düğümler: id, ad, alan, tür, kademe, seviye sayısı, aşamalar
    `[{yer, eklenti?, alet?, sınıf?}]`, ön koşullar `[{düğüm, seviye}]`, etkiler.
  - Eklenti ↔ alan eşlemesi.
  - Enstitü seviyeleri, puan oranları, alet tanımları.
- **Modüller:** `rd_core` ve 8 eklenti `data/modules.json`'a; eklentilerde
  `rd_addon: alan`. Kilitli modüllerde `requires_research`.
- **Gemiler:** `research_ship` `data/ships.json`'a; aletler gemi kaydında
  `instruments` olarak.
- **Durum** (dünya, kayda girer):
  - `institute_level`, `institute_budget`, yükseltme bitiş tick'i;
  - `points` (D, Y), `queues` (yer → aşama listesi);
  - `research` (düğüm → tamamlanan seviye, sürdürülen aşama ve ilerleme);
  - gemide `instruments` ve G ilerlemesi.
- **Eylemler:**
  - `found_institute`, `institute_budget {budget}`, `upgrade_institute`;
  - `queue_research {node, place, index}`, `unqueue_research`;
  - `build_ship` alet listesi alır.
- **Etkiler:** tek bir `effect_permille(tür, hedef)` sorgusuyla, ilgili hesap
  noktasında uygulanır: çevrim çıktısı, güç, kapasite, yakıt, iş hızı, bakım.
  Deterministik; replay ve kayıt testleri bunu kapsar.

## 7. 3D ve arayüz parçaları

- **3D modeller:**
  - ARGE çekirdeği: kubbeli laboratuvar gövdesi.
  - 8 eklenti: basınçlılar raf/kubbe modülleri, dışlar kafes üstünde platformlar.
  - Araştırma gemisi: aletler görünür bölmeler olarak.
- **Palet:** "Bilim" grubu (kategori `science`).
- **Harita:** Araştırma gemisi paneli; "Görev: aday X", "Geri çağır".

## 8. Testler

`tests/test_science.gd`:

- enstitü kuruluş, bütçe, kesinti;
- puan → kuyruk → seviye;
- çok aşamalı düğüm (D → Y);
- eklenti zorunluluğu ve bonusu;
- anomali: doğru alet, süre, kilit açma;
- etkilerin gerçekten uygulanması (panel, elektroliz, yakıt);
- `requires_research` kilidi;
- kayıt ve determinizm.

`tools/ui_smoke.gd`: gri ağaç, enstitü kur düğmesi, kuyruğa ekle.

## 9. Hâlâ açık

- [ ] Sayılar ilk değerler: puan oranları, bedeller, enstitü fiyatları oynanışla
      ayarlanacak.
- [ ] Ekibin labda mı inşaatta mı çalışacağı şimdilik ayrı sayılıyor (§2.2).
- [ ] Hedef bilgisi (adayın kesin bileşimi) ve "uzaktan tahmin" belirsizliği.
- [ ] Rakiplerle lisans alışverişi (docs/07 §5.3): sonraki adım.
- [ ] Araştırma gemisi tasarımcıya taşınınca aletler parça olur (docs/11).
- [ ] docs/07'deki diğer 54 düğüm, ilgili teknolojiler geldikçe eklenecek.
- [ ] Araştırma gemisinin 3D modeli (bugün gemiler yalnızca trafik olarak çizilir).

## 10. Uygulama notları (2026-12-10)

Plandan ayrılan ya da plana eklenen noktalar:

- **kim_bubble:** "elektroliz çıktısı +%10" kütle korunumunu bozardı (aynı sudan
  daha çok H₂ ve O₂). Yerine **elektroliz enerjisi −%15** oldu.
- **Kuyruk:**
  - Düğüm, sürdürülen aşamasının yerinin kuyruğuna girer. Aşama bitince sonraki
    aşamanın yerinin kuyruğunun sonuna kendiliğinden geçer.
  - A düğümü son seviyesine kadar kuyrukta kalır; T her seviyeden sonra çıkar
    (sonsuz düğüm kuyruğu tutmasın).
  - Artan puan sıradaki araştırılabilir düğüme geçer.
  - Ön koşulu eksik düğüm de kuyruğa girebilir; ön koşul bitene kadar atlanır.
  - Sıra değişikliği sıra listesindeki ▲ ▼ düğmeleriyle ya da ayrıntıdaki "Öne al".
- **Enstitü:** bütçe kaydırıcı yerine "Bütçe −/+" (100 ₢ adım). Kuruluşta bütçe
  tavandadır.
- **Yörünge:** ekip puanı istasyon başına sayılır (çekirdek sayısıyla çarpılmaz);
  yaşam desteği karşılanmayan ekip puan vermez. Arızalı (bakımı iki aralık geçmiş)
  çekirdek ve eklenti sayılmaz; yıpranmış çekirdek otonomi puanının yarısını verir.
- **Gemi (S7, 2026-12-10):** kendi ağacı ve puanı kaldırıldı; yalnızca anomali
  çözer (§2.3). Durum: `anomalies_solved`, `anomaly_progress` (saat).
  - Aletler inşada kızak denetçisinde aç/kapa düğmeleriyle seçilir; fatura ve kütle
    alet başına artar (`ship_cost_with`, `ship_mass_with`).
  - Gemi geri çağrıldıktan sonra dönüş penceresini beklerken de anomaliyi çözer.
    Kalkmadan geri çağrılan gemi görevini bırakır.
  - Anomali çözülünce gemi kendiliğinden dönüşe geçer, Şafak'ta yakıt alıp park
    eder (2026-12-27). Anomalisi olmayan adadaki gemi geri çağrılana kadar kalır.
  - Araştırma gemisi adayda istasyon kurulmasını engellemez.
- **Haritadaki adaylar:** seed'den `count + extra` (3 + 4) aday türetilir; ilk
  `count` tanesi görünür, kes_survey ve kes_range her seviyede bir tane daha açar.
  Üzerinde istasyon ya da gemi olan aday hep görünür.
- **Etki önbelleği:** etkiler araştırma değişince bir kez toplanır ve kayda girmez;
  araştırma yokken sıcak döngüler hiç sorgu yapmaz.
- **Bildirim:** biten araştırma "Araştırma tamamlandı: …" olarak duyurulur; Bilim
  düğmesi bir lab boşta kalınca (kuyruğunda araştırılabilir iş yokken ya da
  hedefteki gemi çözecek anomali bulamazken) ● alır. Çözülen anomali de duyurulur.

---

## Spektroskopi omurgası (2026-12-10)

Yörünge araştırmasının keşif omurgası spektroskopidir (Gözlemevi eklentisiyle,
yer Y). Üç basamak, her biri bir kaynak seviyesinin kapısıdır:

| Basamak | Düğüm | Kad. | Açtığı |
|---|---|---|---|
| I | `kes_spec_water` Spektroskopi I: su ve uçucular | I | Haritada adayların su/karbon oranı; robotik kol, yani Çekirdek Gemisi (`requires_research`); maden üssü teknolojileri |
| II | Spektroskopi II: Fe-Ni (B aşaması) | II | M-tipi adaylar; Fe-Ni rafineri teknolojileri → yapı elemanı ve mekanizma üretimi |
| III | Spektroskopi III: PGM ve nadir toprak (C aşaması) | III | PGM ve nadir toprak ayrıştırma → elektronik üretimi, PGM satışı |

**A aşaması (yapıldı).** Spektroskopi I'e bağlı: Güç dağıtımı (`enj_bus`), Uzay
ortamı maruziyeti (`mal_exposure`), Mikroyerçekiminde kazı (`mad_dig`), Uçucu madde
ölçümü (`kes_volatiles`, ayrıca anomali), Spektroskopi menzili (`kes_range`).
Çekirdek gemisi kızak + Spektroskopi I ister; kızakta düğme "Çekirdek Gemisi ·
Spektroskopi I gerekir" diye soluk görünür. Spektroskopi I olmadan haritada
bileşim "bilinmiyor" yazar.

**Su nasıl çıkar?** Yakın asteroitlerde serbest buz neredeyse yoktur; su killerde
kristal suyu olarak bağlıdır. Regolit ısıtılır, buhar yoğuşturulur — Regolit
Rafinerisi bunu yapar. Ayrı bir "buzdan su" teknolojisi yoktur.

**B aşaması (yapıldı).** Seed'den C-tiplerinden sonra, ayrı RNG akışıyla 2
M-tipi aday türetilir (`nea.m_count`; Fe-Ni %25–45, su %0–3, karbon %0,5–3).
Spektroskopi II (`kes_spec_feni`, kad. II, gözlemevi; Spektroskopi I ister)
etkisi `nea_m_targets` +2 ile onları haritada gösterir. Regolit üçüncü bir
tenör taşır (`grade_metal`, gemi kargosunda da).

| Düğüm | Kad. | Yer | Açtığı modül (ayrıca kilometre taşı) |
|---|---|---|---|
| `mad_magsep` Manyetik ayırma | II | Y gözlemevi | Manyetik Ayırıcı (kazıcı kurulmuşsa): regolit 20 t → Fe-Ni tanesi (metal tenörü kadar) |
| `kim_mond` Karbonil süreci (Mond) | III | Y proses lab. | Karbonil Rafinerisi (ayırıcı kurulmuşsa): 10 t Fe-Ni + 0,5 t karbon → 9 t Saf Metal |
| `mal_casting` Döküm ve eklemeli imalat | III | Y malzeme lab. | Dökümhane (karbonil kurulmuşsa): 3 t metal → 1 yapı elemanı |
| `rob_machining` Hassas işleme | III | Y maruziyet platformu | Makine Atölyesi (karbonil kurulmuşsa): 2 t metal → 1 mekanizma |

Metal Silosu (Fe-Ni + metal) ayırıcıyla açılır. Tanker "Getir: Fe-Ni Tanesi /
Saf Metal" seçeneklerini manyetik ayırma araştırılınca gösterir. Rafineri
metal tenörünü görmez; ayırıcı su ve karbonu görmez (ikisi aynı regoliti ayrı
ayrı işler, kalan cüruftur).

**C aşaması (yapıldı).** M-tipi adaylar binde 1–4 PGM ve 3–10 nadir toprak izi
taşır (oyun için abartılı; ayrı RNG akışı, `nea.pgm_permille` / `ree_permille`).
Regolit iki tenör daha taşır (`grade_pgm`, `grade_ree`; 2026-12-29'dan beri yalnız
istasyonda: regolit gemiyle taşınmaz, docs/10 §2.1).
Spektroskopi III olmadan haritada yalnızca "Spektroskopi III gerekir" yazar.

| Düğüm | Kad. | Yer | İster | Açtığı modül (ayrıca kilometre taşı) |
|---|---|---|---|---|
| `kes_spec_pgm` Spektroskopi III | III | Y gözlemevi | Spektroskopi II | haritada PGM/nadir toprak izi |
| `kim_pgm` PGM ayrıştırma | III | Y proses lab. | Spek. III + Karbonil | PGM Ayrıştırıcı (karbonil kurulmuşsa): 20 kg regolit + 0,2 kg karbon → PGM. PGM Şafak'ta alıcı gemiye satılır (taban 30.000 ₢/kg, docs/11 §4.1; ilk sürümde PGM Satış Modülü vardı, 2026-12-12 kaldırıldı) |
| `kim_ree` Nadir toprak ayrıştırma | III | Y proses lab. | Spek. III + Manyetik ayırma | Nadir Toprak Ayrıştırıcı (ayırıcı kurulmuşsa): 20 kg regolit + 0,5 kg su → nadir toprak |
| `enj_circuits` Devre ve yarı iletken üretimi | IV | Y güç lab. | PGM + nadir toprak ayrıştırma | Elektronik Fabrikası (PGM ayrıştırıcı kurulmuşsa): 1 kg metal + 20 g PGM + 100 g nadir toprak → 1 elektronik / 60 dk |

Metal Silosu ve Asteroit Kontrol Modülü PGM ve nadir toprak da depolar. Tanker
"Getir: PGM / Nadir Toprak" seçeneklerini Spektroskopi III ile gösterir.
Böylece üç yapı taşının üçü de yerinde üretilebilir: yapı elemanı (kompozit
ya da döküm), mekanizma (makine atölyesi), elektronik (fabrika).