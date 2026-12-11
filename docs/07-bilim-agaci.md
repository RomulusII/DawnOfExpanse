# Bilim Ağacı — İlk Taslak

> Ön koşul: `06-teknoloji-bilim-ve-arastirma.md`, `prototypes/web/teknoloji-grafigi.html`.
> Tarih: 2026-12-06 · Durum: **Taslak.** Düğümler, kademeler ve ön koşullar
> tartışmaya açıktır; sayısal denge yoktur.

---

## 1. Okuma kuralları

**Yer** — düğümün nerede araştırıldığı:

| Kod | Yer | Ne harcar |
|---|---|---|
| **D** | Dünya ARGE enstitüsü | Enstitünün ARGE puanı (paradan) |
| **Y** | Yörünge ARGE çekirdeği + eklentileri | Yörünge puanı (mürettebat ya da otonomi) |
| **G** | Araştırma gemisi | Hedefte geçen süre + gerekli alet |

`D → Y` ya da `D → Y → G` aynı düğümün **sıralı aşamalarıdır** (docs/06 §5 olgunluk
zinciri). Her aşama kendi yerinde araştırılır; düğüm son aşama bitince açılır.

**Tür:**

- **K — Keşif:** bir kez araştırılır, bir şey açar.
- **A — Alt teknik:** az sayıda seviyesi olan bir geliştirme dalı (`A ×3` = 3 seviye).
- **T — Tekrarlanabilir:** sonu yok; her seviye daha pahalı, kazanç küçük.

**Kademe** I–IV: göreli maliyet. I ucuz ve erken, IV pahalı ve oyun sonu. Sayılar
dengede belirlenir.

**G düğümleri ve "sınıf başına":** Gemi araştırmasının bir kısmı bir asteroit
**sınıfı** için genel bilgi üretir (C, S, M tipi). "Sınıf başına" işaretli düğümler her
sınıf için ayrı ayrı yapılır; bir sınıfta öğrenilen diğerine geçmez. Ayrıca her gemi
ziyareti o hedefe özel **hedef bilgisi** üretir (bileşim, iç yapı); bu ağaçta değil,
haritada saklanır.

**"X edinilmiş":** teknoloji ağacındaki X düğümü kurulabilir durumda (bilinen, kontratı
imzalanmış, lisansı alınmış ya da araştırılmış).

---

## 2. Alanlar ve yörünge eklentileri

Her bilim düğümü bir **alana** aittir. Her alanın bir yörünge **eklentisi** vardır;
eklenti, ARGE çekirdeğine basınçlı gövde üzerinden bağlı olduğunda o alandaki Y araştırmalarına bonus
verir. Bazı Y düğümleri belirli bir eklentiyi **zorunlu** tutar (tablolarda yazılı).

| Alan | Kod | Yörünge eklentisi | Tür | Gerçek karşılığı |
|---|---|---|---|---|
| Malzeme ve imalat | `mal` | Malzeme laboratuvarı (levitasyon fırını) | basınçlı | Kibo ELF |
| Kimya ve proses | `kim` | Proses deney ünitesi | basınçlı | ISS Microgravity Science Glovebox |
| Enerji ve güç | `enj` | Güç test platformu | dış (kafes) | — |
| Isı ve akışkanlar | `isi` | Akışkan fiziği rafı | basınçlı | ISS Fluids Integrated Rack |
| İtki | `itk` | İtki laboratuvarı | dış (kafes) | — |
| Keşif ve madencilik | `kes`, `mad` | Gözlemevi | dış (kafes) | — |
| Yaşam bilimleri | `yas` | Biyoloji laboratuvarı | basınçlı | teknoloji ağacındaki `biolab` |
| Robotik, otonomi, elektronik | `rob` | Dış deney platformu | dış (kafes) | MISSE, Kibo dış platformu |

**Dış deney platformu** malzeme, panel ve elektronik **maruziyet** deneylerinin de
zorunlu eklentisidir (atomik oksijen, UV, radyasyon).

---

## 3. Düğümler

### 3.1 Malzeme ve imalat (`mal`)

| ID | Ad | Yer | Tür | Kad. | Ön koşul | Açtığı / etkisi |
|---|---|---|---|---|---|---|
| mal_simulant | Regolit simülantı ve karakterizasyon | D | K | I | — | Kimya, proses ve madencilik dallarının giriş kapısı |
| mal_sinter | Sinterleme parametreleri | D | A ×3 | I | mal_simulant | `sinter` yapı taşı kalitesi |
| mal_solid | Mikroyerçekiminde katılaştırma | Y | K | II | eklenti: Malzeme lab. | `metal3d` kalitesi; mal_am, mal_foam, mal_zblan kapısı |
| mal_am | Metal eklemeli imalat | Y | A: Hassasiyet ×3, Hız ×3 | II | mal_solid | `metal3d` parça kalitesi ve hızı |
| mal_vacweld | Vakumda kaynak ve soğuk kaynaşma | Y | K | II | — | `weld` güvenilirliği; mal_truss ve mal_hull kapısı |
| mal_feed | Yerel toz/tel standardı | D | K | II | mal_simulant + bir metal çıkarım keşfi (kim_mre, kim_mond, mad_magsep ya da `ffc`/`h2red` edinilmiş) | **`feedstock`** |
| mal_truss | Yörüngede kiriş yapımı | Y | A: Uzunluk ×2, Hız ×2 | II | mal_vacweld | `beams` verimi |
| mal_hull | Yerinde basınç gövdesi | D → Y | K | III | mal_vacweld, mal_feed | **`hull`** |
| mal_fiber | Silikat eriyikten elyaf | D → Y | K | III | kim_mre (D aşaması) | **`basalt`** |
| mal_exposure | Uzay ortamı maruziyeti | Y | A ×3 | II | eklenti: Dış deney platformu | Modül ömrü artar, bakım gideri düşer |
| mal_foam | Köpük metal | Y | K | III | mal_solid | Hafif yapı: gemi kuru kütlesi düşer |
| mal_zblan | ZBLAN fiber üretimi | Y | K | II | mal_solid | Yeni satış ürünü; `laser_comm` kapasitesi |

### 3.2 Kimya ve proses (`kim`)

| ID | Ad | Yer | Tür | Kad. | Ön koşul | Açtığı / etkisi |
|---|---|---|---|---|---|---|
| kim_electro | Elektrokimya temelleri | D | K | I | — | Elektrokimyasal dalların kapısı |
| kim_bubble | Mikroyerçekiminde gaz ayrıştırma | Y | K | II | kim_electro, eklenti: Proses ünitesi | `electrolysis` verimi; uzaydaki her elektroliz sürecinin kapısı |
| kim_catalyst | Katalizör geliştirme | D | T | I+ | kim_electro | `electrolysis` ve `sabatier` verimi |
| kim_mre | Ergimiş regolit elektrolizi | D → Y → G | K | III | kim_bubble, mal_simulant; G: deney yükü | **`mre`** |
| kim_mre_dist | Sıralı damıtma | Y | A ×3 | III | kim_mre | MRE'den ayrılabilen metaller: 1 Fe · 2 Si, Ti · 3 Al, Mg |
| kim_ffc_salt | Tuz geri kazanımı | D | A ×3 | II | `ffc` edinilmiş | FFC tuz ikmali azalır |
| kim_h2red | Hidrojen indirgeme verimi | D | A ×2 | I | `h2red` edinilmiş | Verim |
| kim_mond | Karbonil sürecinin uzay uyarlaması | D → Y | K | III | mal_simulant | **`mond`** |
| kim_des | Derin ötektik çözücü kimyası | D | K | II | mal_simulant | **`des`** |
| kim_pyro | Vakum termolizi | Y → G | K | IV | mal_simulant; G: deney yükü | **`pyrolysis`** |
| kim_pgm | PGM ayrıştırma | D | K | III | kim_mond ya da kim_mre | **`pgm`** |
| kim_ree | Nadir toprak ayrıştırma | D | K | III | kim_des ya da yas_biomining | **`ree`** |

### 3.3 Enerji ve güç (`enj`)

| ID | Ad | Yer | Tür | Kad. | Ön koşul | Açtığı / etkisi |
|---|---|---|---|---|---|---|
| enj_pv | Güneş hücresi verimi | D | T | II+ | — | Panel çıktısı (`pv_rd` buraya taşındı) |
| enj_pv_rad | Hücre radyasyon dayanımı | Y | A ×3 | II | eklenti: Dış deney platformu | Panel bozulması azalır |
| enj_battery | Batarya kimyası | D | A ×3 | I | — | Depolama yoğunluğu: gölge döngüsü |
| enj_rectenna | Rektenna verimi | D | A ×3 | I | — | Alıcı verimi: satılan enerji |
| enj_reactor | Uzay reaktörü işletimi | Y | A ×3 | II | `fission` edinilmiş | Güç yoğunluğu artar, radyatör yükü düşer |
| enj_mw | Megavat ölçekleme | D → Y | K | III | isi_twophase | **`power_mw`** |
| enj_beam_form | Hüzme biçimlendirme | D | A ×3 | II | `mw_beam` ya da `laser_beam` edinilmiş | İletim menzili |
| enj_beam_test | Yörüngede iletim testi | Y | K | II | enj_beam_form 1, eklenti: Güç test platformu | **`beam_relay`** |
| enj_beam_eff | İletim verimi | D | T | II+ | enj_beam_test | `beam_rd` buraya taşındı |
| enj_pv_fab | Yerinde güneş hücresi | D → Y | K | III | kim_mre_dist 2 | **`solar_fab`** |
| enj_sps | Modüler güneş uydusu mimarisi | D → Y | K | III | enj_beam_test, mal_truss 1 | **`sps_node`** |
| enj_swarm | Sürü güç koordinasyonu | D | K | IV | enj_sps, rob_swarm | **`sun_swarm`** |
| enj_giga | Gigavat şebeke entegrasyonu | D | K | IV | enj_swarm | **`giga_plant`** |

### 3.4 Isı ve akışkanlar (`isi`)

| ID | Ad | Yer | Tür | Kad. | Ön koşul | Açtığı / etkisi |
|---|---|---|---|---|---|---|
| isi_twophase | İki fazlı akış ve kaynama | Y | K | II | eklenti: Akışkan rafı | `adv_cooling` verimi; enj_mw ve isi_droplet kapısı |
| isi_heatpump | Yüksek sıcaklık ısı pompası | D | A ×3 | II | — | Radyatör kapasitesi |
| isi_droplet | Sıvı damla radyatörü | D → Y | K | IV | isi_twophase | **`droplet`** |
| isi_settle | Tankta sıvı yönetimi | Y | A ×3 | II | `cfm` edinilmiş | Kaynama kaybı azalır |
| isi_zbo | Sıfır kaynama depolama | Y | K | III | isi_settle 2 | **`propdepot`** (1/2) |
| isi_transfer | Yörüngede kriyojenik aktarım | Y | K | III | isi_settle 1 | **`propdepot`** (2/2); kriyojenik yakıt ikmali hizmeti |

### 3.5 İtki (`itk`)

| ID | Ad | Yer | Tür | Kad. | Ön koşul | Açtığı / etkisi |
|---|---|---|---|---|---|---|
| itk_hall | Hall itici geliştirme | D | A: Isp ×3, Ömür ×3 | II | `sep` edinilmiş | Elektrik itkili gemilerin menzili ve ömrü |
| itk_methane | Metan motorları | D | A ×2 | II | — | Sabatier metanı gemi yakıtı olur |
| itk_steam | Su buharı itki | D → Y | K | II | eklenti: İtki lab. (Y aşaması) | **`steam`** |
| itk_ntp | Nükleer termal itki | D → Y | K | IV | enj_reactor 1 | **`ntp`** |
| itk_md | Kütle sürücü | D → Y | K | IV | enj_mw, mal_truss 2 | **`massdriver`** |

### 3.6 Keşif ve madencilik (`kes`, `mad`)

| ID | Ad | Yer | Tür | Kad. | Ön koşul | Açtığı / etkisi |
|---|---|---|---|---|---|---|
| kes_survey | NEA tarama kapsamı | D | A ×3 | I | — | Haritada görünen hedef sayısı |
| kes_range | Spektroskopi menzili | Y | A ×3 | I | eklenti: Gözlemevi | Daha uzak hedefler incelenir |
| kes_res | Spektroskopi çözünürlüğü | Y | A ×3 | II | kes_range 1 | Daha küçük cisimler görülür |
| kes_sig_water | İmza: su ve uçucular | D | K | I | — | Uzaktan su tahmini |
| kes_sig_feni | İmza: Fe-Ni | D | K | I | — | Uzaktan metal tahmini |
| kes_sig_pgm | İmza: PGM | D → G | K | III | kes_sig_feni; G: spektrometre | Uzaktan PGM tahmini (yerinde kalibrasyonla) |
| kes_sig_ree | İmza: nadir toprak | D → G | K | III | kes_sig_feni; G: spektrometre | Uzaktan nadir toprak tahmini |
| kes_radar | İç yapı radarı | G | K, sınıf başına | II | G: radar | Yığın mı tek kaya mı: mad_bag kapısı |
| kes_mag | Manyetometri | G | K, sınıf başına | II | G: manyetometre | Metal asteroitler uzaktan ayırt edilir |
| kes_impact | Çarpma deneyi | G | K, sınıf başına | III | G: çarpıcı | Yüzey altı bileşim |
| mad_granular | Granüler akış ve toz | Y | K | II | mal_simulant | `comminution` verimi; mad_dig kapısı |
| mad_surface | Yüzey mekaniği | G | K, sınıf başına | II | G: iniş aracı | `anchor` güvenilirliği |
| mad_dig | Mikroyerçekiminde kazı | Y → G | K | II | mad_granular, mad_surface | **`regolith_dig`** |
| mad_magsep | Manyetik ayırma verimi | D | A ×2 | I | `magsep` edinilmiş | Verim |
| mad_thermal | Isıl uçucu çıkarma | D → G | K | II | mad_dig; G: deney yükü | **`thermal_vol`** |
| mad_bag | Torba yakalama dinamiği | D → G | K | III | kes_radar | **`bag`** |
| mad_optical | Işıkla parçalama | D → Y | K | III | mal_simulant | **`optical`** |
| mad_retrieve | Yörünge değiştirme | D | K | III | mad_bag ya da mad_surface | **`retrieve`** |

### 3.7 Yaşam bilimleri (`yas`)

| ID | Ad | Yer | Tür | Kad. | Ön koşul | Açtığı / etkisi |
|---|---|---|---|---|---|---|
| yas_physio | Uzun süreli fizyoloji | Y | A ×3 | II | `crew` edinilmiş | Rotasyon aralığı uzar, mürettebat gideri düşer |
| yas_eclss | Kapalı döngü yaşam desteği | D → Y | A ×3 | II | `eclss` edinilmiş | Su ve O₂ geri kazanımı; ikmal azalır |
| yas_plant | Mikroyerçekiminde bitki | Y | K | II | eklenti: Biyoloji lab. | **`food`** |
| yas_biomining | Mikrop–mineral etkileşimi | Y | K | II | mal_simulant, eklenti: Biyoloji lab. | **`bio`** |
| yas_strain | Mikrop suşu geliştirme | D | A: Hız ×2, Hedef (metal / nadir toprak) | II | yas_biomining | Biyomadencilik hızı ve seçiciliği |
| yas_deep_rad | Derin uzay radyasyonu | G | K | II | G: dozimetre | Mürettebatlı gemi görevleri; `shield` etkinliği |
| yas_pharma | Protein kristali ve ilaç | Y | K | II | — | Satılabilir ürün; `lab_rental` geliri |

### 3.8 Robotik, otonomi ve elektronik (`rob`)

| ID | Ad | Yer | Tür | Kad. | Ön koşul | Açtığı / etkisi |
|---|---|---|---|---|---|---|
| rob_radhard | Radyasyona dayanıklı elektronik | D → Y | A ×3 | II | Y: Dış deney platformu | Elektronik ömrü uzar; Dünya'dan elektronik gideri düşer |
| rob_compute | Uzay için işlem donanımı | D | A ×3 | II | — | `orbital_dc` watt başına işlem |
| rob_latency | Gecikmeye dayanıklı otonomi | D | A ×3 | II | `autonomy` edinilmiş | Gemiler uzak hedefte kendi başına çalışır |
| rob_dexterity | İnce manipülasyon | Y | A ×2 | II | `robot_arm` edinilmiş | `servicer` ve `weld` hızı |
| rob_vision | Yüzeyde görme ve navigasyon | G | K | II | G: iniş aracı | `anchor` ve `regolith_dig` insansız çalışır |
| rob_repair | Yerinde onarım | D → Y | K | III | rob_dexterity 1, mal_am 1 | **`selfrepair`** |
| rob_swarm | Sürü koordinasyonu | D | K | III | rob_latency 1 | **`swarm`**; enj_swarm kapısı |

**Toplam:** 80 düğüm.

---

## 4. Teknoloji ağacının edinme yolları

docs/06 §2'deki dört yol, prototipteki 95 düğüme şöyle dağılır (ilk atama). Beşinci
grup **operasyon**: kendi edinme yolu yoktur, ön koşulları kurulunca açılır.

| Edinme yolu | Düğümler |
|---|---|
| **Kontrat** | `launch`, `water_earth`, `electronics`, `salt`, `shuttle`, `reentry`, `teleop`, `lunar_water` |
| **Bilinen** | `docking`, `tug`, `sep`, `depot`, `electrolysis`, `sabatier`, `solar_pv`, `radiators`, `battery`, `rectenna`, `laser_comm`, `polymer3d`, `inflatable`, `survey`, `spectro`, `sample`, `eclss`, `crew`, `biolab`, `robot_arm`, `servicer`, `shield`, `comminution` |
| **Lisans** | `cryo`, `cfm`, `rfc`, `solar_conc`, `fission`, `mw_beam`, `laser_beam`, `adv_cooling`, `prospector`, `anchor`, `magsep`, `h2red`, `carbo`, `ffc`, `metal3d`, `weld`, `beams`, `sinter`, `autonomy` |
| **Bilim gerektirir** | `steam`, `ntp`, `propdepot`, `power_mw`, `droplet`, `beam_relay`, `sps_node`, `sun_swarm`, `giga_plant`, `massdriver`, `bag`, `retrieve`, `regolith_dig`, `optical`, `thermal_vol`, `mre`, `pyrolysis`, `des`, `bio`, `pgm`, `ree`, `mond`, `feedstock`, `basalt`, `solar_fab`, `hull`, `selfrepair`, `swarm`, `food` |
| **Operasyon** | `tanker`, `c_water`, `orbital_dc`, `hotel`, `tourism`, `lab_rental`, `refuel_service`, `compute_sale`, `power_sale_st`, `power_sale_earth`, `o2_market`, `pgm_export`, `kardashev`, `victory` |

`pv_rd` ve `beam_rd` teknoloji ağacından çıkar; bilim ağacında `enj_pv` ve
`enj_beam_eff` olur.

**Lisans düğümlerinin bilim karşılığı:** Lisanslı her teknoloji için bilim ağacında
otomatik bir "kendin geliştir" düğümü bulunur (yer D, kademe lisans fiyatına denk).
Ayrı ayrı tabloya yazılmadı.

---

## 5. Araştırma mekaniği — Karar (2026-12-06)

### 5.1 Dünya ARGE enstitüsü

- Dünya'da bir enstitü. **Seviyesi parayla artırılır**; her seviye kısa bir
  inşaat süresi ister ve **en yüksek bütçeyi** yükseltir.
- **Bütçe** sıfır ile en yüksek bütçe arasında ayarlanır; kısılıp açılabilir.
  ARGE puanı bütçeyle **doğrusal** artar (optimize eden oyuncu hesaplayabilsin).
- Para biterse bütçe otomatik kısılır ve uyarı çıkar. Araştırma listesi boşsa
  enstitü para harcamaz. Kısılan bütçe yarım kalan ilerlemeyi silmez.

### 5.2 Yörünge ARGE çekirdeği ve eklentileri

- Üste kurulan bir **ARGE çekirdeği** (basınçlı) yörünge puanı üretir; hızını
  mürettebat belirler, otonomi daha yavaş bir alternatiftir.
- **Eklentiler** (§2 tablosu) çekirdeğe **basınçlı gövde üzerinden** bağlıyken
  kendi alanına bonus verir (karar 2026-12-10; önceden bitişiklik şarttı ve
  çekirdeğin yanına yalnızca 3 eklenti sığıyordu). Basınçlı eklenti gövdenin
  parçasıysa, platform eklenti gövdenin bir basınçlı modülüne değiyorsa bağlıdır.
- Basınçlı eklentiler çekirdeğe tünelle, dış platformlar kafesle bağlanır
  (docs/08). Laboratuvarlar güç harcar ve ısı üretir.

### 5.3 Lisans alışverişi

- Rakiplerle lisans alınıp satılır. **Fiyat = araştırma maliyeti × sabit çarpan.**
  Stratejik önem puanı (yapay zekâ değerlendirmesi) şimdilik yok.
- Her rakibin seed'den gelen basit bir araştırma takvimi vardır; lisans yalnızca
  o bilimi bilen rakipten alınır.
- Satmak para getirir ama rakibi hızlandırır: stratejik bedel kendiliğinden doğar.
- Aday: bir bilimi bilen şirket sayısı arttıkça fiyat düşer.

### 5.4 İnşaat: römorkör, montaj limanı, inşaat kızağı

- **İnşaat gemisi = römorkör.** Mevcut `tug` modülü genişletilir; ayrı bir araç
  türü açılmaz. İlk römorkör Dünya'dan **kontratla**, standart model olarak gelir;
  sonra oyuncu kendi römorkörünü tasarlayabilir.
- Römorkörü tanımlayan değerler: **ambar kapasitesi**, **itki** (sefer süresi),
  **robot kol sayısı** (montaj hızı). **Her sefer yakıt yer.**
- **Montaj limanı:** ayrı, basınçsız bir modül. Römorkör burada yanaşır ve
  malzemeyi üssün ortak deposundan yükler (Dünya → docking → depo → montaj limanı).
- **İnşaat kızağı:** ayrı bir modül; üsse bağlı **bağlantı (mount) noktası**. Gemi
  kızağın dış yanında, üsse bağlı olarak inşa edilir — böylece gemiyi yörüngede
  tutmak için ayrı motor gerekmez.
  - İnşaat boyunca biten her gemi modülü üssün **sürükleme alanına ve kütlesine**
    eklenir: üs daha çok yakıt yakar (docs/08 §6).
  - Gemi bitince kızak bağlantıyı koparır, gemi kendi motoruyla ayrılır; üsteki ek
    yük kalkar.
  - Römorkör malzemeyi montaj limanından kızağa taşır; sefer süresi iki modül
    arasındaki ızgara mesafesine bağlıdır. Montaj limanını kızağa yakın koymak
    inşaatı hızlandırır.
  - **İnşaat bölgesi** (uygulandı, docs/08 §7): kızak üssün ucuna tek komşuyla
    takılır; önünde 9×9 hücrelik bölge ayrılır (2026-12-11; önce 11×20). Bölgeye üs modülü konamaz,
    birden çok kızak kurulabilir ama bölgeleri çakışamaz.
- **Gemi ızgarası = üs ızgarasının yarısı.** Bir üs hücresi 2×2 gemi hücresidir
  (Space Engineers'taki küçük/büyük ızgara gibi). Gemi parçaları (motor, tank, alet
  bölmesi, kol) istasyon modüllerinden küçüktür; aynı ızgarada gemi ya devasa ya da
  tek hücrelik olurdu. Tam yarı ölçek iki ızgarayı üst üste hizalar: bölge üs
  hücreleriyle (9×9 → 18×18 gemi hücresi), gemi küçük hücrelerle tanımlanır.
  Gemi parçalarının kendi sınıfları ve bağlantı tablosu olur; yerleşim mantığı
  (bağlanabilirlik, bir yanı boş kalması gereken motor ağzı, sökme kuralları)
  üstekiyle aynıdır ve kod paylaşılır. Henüz uygulanmadı.
- Kendi itkisi olacak büyük yapılar (otel istasyonu, güneş uydusu düğümü) üs
  dışındaki serbest inşaat alanlarında kurulur; römorkör oraya uzun seferler yapar.
- Gidip gelme, kargo ve kaynak animasyonları yalnızca sunum katmanındadır.
- Üs modüllerinin inşaatı şimdilik bugünkü gibi kalır.

---

## 6. Hâlâ açık

- [ ] Yer dağılımı dengeli mi? Y ve G düğümleri oyunun ortasına yığılıyor olabilir.
- [ ] Gemi aletleri listesi: spektrometre, radar, manyetometre, çarpıcı, iniş aracı,
      dozimetre, deney yükü, örnek kapsülü. Hepsi teknoloji ağacına cihaz olarak girmeli.
- [ ] "Sınıf başına" düğümler kaç sınıf için tekrar eder (C, S, M yeterli mi)?
- [ ] Tekrarlanabilir düğümlerin maliyet eğrisi.
- [ ] Bu ağacın görsel bir sürümü (teknoloji grafiği prototipi gibi).
