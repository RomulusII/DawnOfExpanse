# Üs Yerleşim Kuralları

> Ön koşul: `05-proje-kararlari-ve-3d-us.md` §2. Tarih: 2026-12-06
> Durum: **Karar, uygulandı** (gevşek komşuluk, kütle ve inşaat bölgesi aynı gün eklendi). docs/05'teki "üsse bitişik her boş hücreye modül konur"
> kuralını daraltır; çeliştiği yerde bu belge geçerlidir.

---

## 0. Neden

Üs içinde lojistik hattı olmadığı için (docs/05) her modül her yere kurulabiliyordu
ve üs karman çorman görünüyordu. Bu kurallar gerçek istasyonların düzenini taklit
eder: basınçlı modüller tek bir gövde oluşturur, dış ekipman gövdeden uzanan kafes
omurgaya takılır, paneller ve radyatörler omurganın uçlarından kanat olarak uzanır.

Port bütçesi yoktur. docs/05'teki "bitişik = bağlı" kuralı daralır: **yalnızca izinli
çiftler bağlanır**; izinsiz komşular yan yana durabilir ama aralarında bağlantı olmaz.

---

## 1. Modül sınıfları

Her modül `data/modules.json` içinde bir `class` taşır.

| Sınıf | Kod | Modüller |
|---|---|---|
| Basınçlı | `basincli` | kontrol, docking · ileride yaşam, ECLSS, airlock, sığınak, ARGE çekirdeği, basınçlı laboratuvarlar |
| Kafes / omurga | `kafes` | omurga (truss) |
| Ağır dış ekipman | `agir` | su/gaz/kriyo tankları, yakıt deposu, elektroliz, yakıt işleme, ambar, montaj tezgâhı, römorkör, inşaat kızağı |
| Küçük dış ekipman | `kucuk` | batarya, O₂ transferi, O₂ tahliyesi, itici |
| Kanat | `kanat` | güneş paneli, radyatör |
| Dış platform | `platform` | ileride itki laboratuvarı, gözlemevi, güç test platformu, dış deney platformu |

**Basınçlı = içinde insan çalışır.** Elektroliz ve yakıt işleme bu kararla basınçsız
(ağır) sınıfa geçti: robotla işleyen endüstriyel tesislerdir; mürettebatın
oksijenini ileride yaşam desteği sağlayacak.

`pressurized` alanı artık veride yazılmaz; sınıftan türetilir.

---

## 2. Bağlantı tablosu

Birbirine bağlanabilen sınıf çiftleri (`core/content.gd` → `PLACEMENT_LINKS`):

|   | basınçlı | kafes | ağır | küçük | kanat | platform |
|---|---|---|---|---|---|---|
| **basınçlı** | ✓ tünel | ✓ | ✗ | ✗ | ✗ | ✓ |
| **kafes** | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| **ağır** | ✗ | ✓ | ✓ | ✓ | ✗ | ✗ |
| **küçük** | ✗ | ✓ | ✓ | yalnızca batarya–batarya | ✗ | ✗ |
| **kanat** | ✗ | ✓ | ✗ | ✗ | aynı tür | ✗ |
| **platform** | ✓ | ✓ | ✗ | ✗ | ✗ | ✗ |

- Omurga her şeyle bağlanır; basınçlı gövde ile dış ekipman arasındaki geçiş odur.
- Ağır ekipman hafif ekipmana (kanatlara) bağlanmaz.
- Panele yalnızca panel, radyatöre yalnızca radyatör eklenir.
- Küçük ekipman birbirine bağlanmaz; tek istisna batarya: bataryalar yan yana dizilip
  batarya bankası olur (`core/content.gd` → `SAME_TYPE_LINKS`, 2026-12). İtici, tahliye
  ve O₂ transferi yine yalnızca kafese ya da ağır ekipmana takılır.
- Dış platformlar basınçlı modüle doğrudan takılabilir (Kibo'nun dış platformu gibi).

---

## 3. Yerleştirme kuralları

1. **Bağlantı.** Hücre boş olmalı ve yeni modül komşularından **en az birine
   bağlanabilmeli** (tablodaki izinli bir çift).
2. **Gevşek komşuluk.** İzinsiz komşu yan yana durabilir; aralarında tünel ya da
   kafes çizilmez, ortak hat da oradan geçmez. Böylece kompakt üs kurulabilir.
   *(İlk sürümde her komşunun izinli olması gerekiyordu — "kesin komşuluk". Üssü
   gereksiz büyüttüğü ve kompakt yerleşimi imkânsız kıldığı için aynı gün
   gevşetildi.)*
3. **Basınçlı gövde tektir.** Yeni basınçlı modül, var olan bir basınçlı modüle
   bitişik konur (basınçlı–basınçlı çifti her zaman bağlanır). Gövdenin kökü kontrol modülüdür.
4. **Bir yanı boş kalanlar.** İtici ve O₂ tahliyesi (dışarı püskürtür)
   `needs_free_side` taşır: en az bir yanları hep boş kalır. *(Docking de
   taşıyordu; 2026-12-10'da ağızları üste ve alta taşındı, gemi istasyon
   düzlemine dik yanaşır, bu yüzden dok her yere konabilir. docs/03.)*
   Böyle bir modülün son boş yanına modül konamaz; bu modüller de bütün yanları
   dolu bir hücreye konamaz.

## 4. Sökme kuralları

1. Kök modül sökülemez.
2. Üs ikiye bölünemez. Bütünlük **bağlantılar** üzerinden denetlenir: yalnızca
   izinsiz komşusuyla yan yana kalan modül kopmuş sayılır.
3. **Basınçlı gövde ikiye bölünemez** — üs omurga üzerinden bağlı kalsa bile.
4. Basınçsız bilim platformu basınçlı gövdeye bitişik kalır.

**Dolgu parça (2026-12-29).** 2–4. kuralı bozacak bir söküm artık reddedilmez:
modül sökülür, yerinde bir **dolgu parça** kalır ve komşuları tutar. Basınçsız
modülün yerinde **omurga**, basınçlı modülün yerinde **basınçlı koridor**
(`corridor`: ucuz, işlevsiz, basınçlı) kalır. Kuralı bozmayan sökümde bir şey
kalmaz.

- Reddedilen sökümler: kök, kızağında gemi olan kızak ve **dolgu parçanın
  kendisi** (omurga ya da koridor üssü tutuyorsa sökülemez; yerine konacak daha
  basit bir parça yok).
- Çok hücreli modülün alanında yalnız **gereken** hücrelere parça kalır: bütün
  hücreler dolu sayılır, sonra komşulara en uzak hücreden başlayarak, çıkınca
  hiçbir kuralı bozmayan hücreler boşaltılır.
- Parça modülün durumunu devralır: kurulu modülün yerinde hemen kurulu,
  inşaattakinin yerinde inşaatta, tasarının yerinde tasarı. Bedeli modülün
  iadesinden düşülür; iade yetmezse fark depodan alınır, depo da yetmezse
  parça elindeki payla malzeme bekler (yapı taşı yoktan var olmaz).
- **Kendiliğinden sökülme:** sökümden kalmış parça (`left`) tuttuğu şey de
  sökülünce gider, bedeli iade edilir. Yalnız o sökümün boşalttığı hücrelerin
  çevresine bakılır. Oyuncunun kendi koyduğu omurga ve koridor hiç
  kendiliğinden sökülmez.
- **Üstüne kurma:** omurganın ya da koridorun bulunduğu hücreye başka bir modül
  konabilir. Koşul: hücre boş olsaydı modül oraya konabilecekti ve değişimden
  sonra üs tek parça, basınçlı gövde tek parça, bilim platformları gövdeye
  bitişik. Alttaki parçanın bedeli iade edilir. Çok hücreli modül, alanındaki
  bütün dolgu parçaların yerine geçer; alanında dolgu olmayan bir modül varsa
  konamaz. Otomatik yerleştirme dolgu parçaların üstünü hedeflemez (elle).
- Dolgu parça içerikte `filler` ile işaretlenir; basınçlı ve basınçsız için
  birer tane olur, tek hücreli ve koşulsuzdur (`ContentDb.validate`).

---

## 5. Uygulama

| Yer | Ne |
|---|---|
| `data/modules.json` | `class`, `needs_free_side` |
| `core/content.gd` | `PLACEMENT_CLASSES`, `PLACEMENT_LINKS`, `can_link()`; geçersiz sınıf yükleme hatasıdır |
| `core/sim.gd` | `place_error()` → `PlaceError`, `remove_error()` → `RemoveError`; `can_place` / `can_remove` bunlara dayanır |
| `game/main.gd` | Tasarım modunda reddin sebebi oyuncuya yazılır |
| `game/base3d/base_view.gd` | Yalnızca bağlanan çiftlerin arasına tünel/kafes çizilir |
| `tests/slice_solution.gd` | Referans yerleşim kurallara göre yeniden düzenlendi |
| `tests/test_slice_solution.gd` | `yerlesim_kurallari`, `basincli_govde`, `kutle`, `insaat_bolgesi` aşamaları |

Referans yerleşim (kontrol merkezde, x doğuya, y güneye):

```
         x: -4     -3      -2      -1      0       1       2       3       4       5
y -2:            [Panel]                                [Rad]
y -1:            [Panel]                [Docking]       [Rad]
y  0:   [Itici][Omurga][Omurga][Omurga][KONTROL][Omurga][Omurga][Elektr][Yakit][Tahliye]
y  1:            [Panel]        [Bat]           [Montaj][Ambar] [Su]    [Gaz]   [Kriyo]
y  2:            [Panel]                        [Bat]
```

Aynı 22 modül, aynı siparişler: denge raporu değişmedi, referans çözüm yine
265 tick'te hedefi tutturuyor.

---

## 6. Kütle ve irtifa — Karar, uygulandı

Her modülün bir kuru kütlesi var (`mass`, mili-kg); üssün kütlesi kurulu modüllerin
toplamıdır. Sürükleme kuvveti alana, ondan doğan yavaşlama kütleye bağlıdır:

- İrtifa kaybı / tick = `sürükleme katsayısı × alan × referans kütle ÷ kütle`
- İtici kazancı / ateşleme = `itki × referans kütle ÷ kütle`

Referans kütle (`scenario.json` → `reference_mass`) referans üssün kütlesidir
(91 t; montaj tezgâhı lisansa bağlanınca yerine omurga geldi); bu yüzden tam kurulu referans üs eskisi gibi davranır. Kütle iki yönde aynı
oranda etki ettiği için **irtifayı korumanın yakıt bedeli kütleye değil sürükleme
alanına bağlıdır** (fizikte de böyle). Kütle şuralarda hissedilir: hafif üs hızlı
düşer (hata payı az), ağır üs yavaş düşer; ileride tek seferlik manevralar (enkazdan
kaçış, yörünge değiştirme) kütleyle orantılı yakıt yakacak.

Depodaki maddenin kütlesi şimdilik sayılmıyor (modüllerin yanında küçük).

Denge: referans çözüm yine 265 tick. İticisiz üs artık tick 231'de düşüyor (önce 261):
erken üs hafif olduğu için daha hızlı alçalıyor.

---

## 7. İnşaat kızağı ve inşaat bölgesi — Karar, uygulandı

Gemiler üsse bağlı olarak, inşaat kızağında (`slipway`, ağır sınıf) yapılır
(docs/07 §5.4). Kızağın önünde geniş bir boş alan gerekir:

1. **Kızak üssün ucundadır.** Kondu anda **tam bir** komşusu olmalı. Bölge bu
   komşunun **ters** yönüne bakar; yön modülde saklanır (`zone_dir`), sonradan
   kızağın yanlarına modül eklenmesi onu değiştirmez.
2. **Bölge:** kızağın hemen önünden başlar, bakış yönünde **20** hücre uzanır,
   ona dik yönde **11** hücre genişliğindedir (kızağa ortalı). Ölçü veride:
   `modules.json` → `build_zone: { width, length }`; en tek sayı olmalı.
3. **Bölgeye hiçbir üs modülü konamaz** (tasarı olanlar dahil).
4. Kızak, bölgesine bir modül düşüyorsa konamaz.
5. **Birden çok kızak** kurulabilir; bölgeleri **çakışamaz**.
6. Kızak sökülünce bölgesi boşalır. *(İleride: üzerinde gemi varken sökülemez.)*

Gemi ızgarası üs ızgarasının yarısıdır: bölge 18×18 gemi hücresidir (docs/11 G1–G2).

Hatalar: `IN_BUILD_ZONE`, `SLIPWAY_EDGE`, `ZONE_BLOCKED`, `ZONE_OVERLAP`
(`core/sim.gd` → `place_error`). Bölge sorguları: `build_zones()`,
`zone_owner_at()`, `zone_rect()`. 3D görünümde bölge zeminde yarı saydam turuncu
alan ve kesik çerçeve olarak çizilir; ızgara ve kamera sınırları bölgeyi de kapsar.

---

## 8. Hâlâ açık

- [ ] Kanat uzunluğuna üst sınır (yapısal) gerekli mi?
- [ ] Paneller ile radyatörler arasında yön kuralı (ör. paneller kuzey-güney,
      radyatörler doğu-batı) görüntüye katkı sağlar mı?
- [ ] Yaşam modülü gelince "yaşanabilir hacim" ve mürettebat erişimi bu gövde
      kuralının üstüne kurulacak.

---

## 9. Yeniden düzenleme — Karar, uygulandı (Akin, 2026-12-29)

Tasarım ekranındaki **⇄ Yeniden düzenle** düğmesi üssün (Şafak ya da bir
asteroit üssü) modüllerini kaydırarak derli toplu hale getirir.

**Nasıl çalışır.** Kök yerinde kalır; öteki bütün modüller boş bir üsse,
otomatik yerleştirmenin (`Sim.quick_spot`) seçtiği yerlere sırayla yeniden
konur (`core/rearrange.gd`). Sonuç bu yüzden elle de kurulabilecek bir üstür:
her adım olağan yerleşim kuralına uyar. Sıra: önce kurulu modüller, sonra
inşaatı bitmemişler; her grupta ARGE çekirdeği, basınçlı gövde, bilim
platformları, büyükten küçüğe öteki modüller, en sonda önünde alanı olanlar
(liman, kızak, kazıcı). Oyuncu kaydında (329 modül) beş sıra denendi; bu sıra
101 × 117 hücrelik kutuyu 54 × 48'e, doluluğu %13'ten %59'a getirdi (kimlik
sırası: %40). Bu ölçüm iki bölge kuralından (§10) öncedir; yerleşim artık
basınçlı gövde batıda, öteki modüller doğuda olacak biçimde çıkar.

**Kurallar.**

1. Düğme yalnız taslakta değişiklik yokken görünür. Düzenlenmiş taslağa modül
   eklenip çıkarılamaz: ya kabul edilir ya vazgeçilir (geri al da vazgeçmektir).
2. Taşıma bedelsiz ve anlıktır. Modül kimliğini ve durumunu (kurulu, inşaatta,
   malzeme bekleyen, tasarı) korur; depodaki mal, ekip, ayarlar değişmez.
3. Gemiler limana, kapsüller doka, inşaattaki gemi kızağa **kimlikle** bağlıdır:
   liman nereye giderse gemi de oraya gider.
4. Eldeki omurgalar yeniden kullanılır (önce kurulu olanlar; yerinde duran
   yerinde kalır). Yeni yerleşimde gerekmeyen omurgalar ve bütün koridorlar
   sökülür, bedelleri iade edilir. Yetmezse yeni omurga tasarı olarak eklenir
   ve olağan yoldan kurulur.
5. Kök ve oyuncunun kuramadığı (üsle birlikte gelen) modüller yerinde kalır.
6. Çalışan bir şeyi bozan yerleşim kabul edilmez: ARGE'ye bağlı çalışan her
   bilim modülü bağlı kalmalıdır (kurulular önce yerleştiği için kurulu gövde
   yarım modüllere dayanmaz). Tutmuyorsa üs olduğu gibi kalır.
7. Kilit, adet sınırı, ön modül gibi koşullar yeni kurulum içindir; zaten üste
   olan modül taşınırken sorulmaz (hazır yerleşimle gelen kilitli modül de taşınır).
8. **Küçük modülleri sök (Akin, 2026-12-29).** "Yeniden düzenleme bayağı iyi
   çalıştı. Bunu küçük modülleri sök ile kombine etsek? Yeniden düzenleye
   basınca bir checkbox olsun küçük modülleri sök, standart işaretli olabilir.
   Sonra başla ve vazgeç diye düğme…" Düğmeye basınca, sökülebilecek küçük
   modül varsa tasarım çubuğunda `☑ Küçük modülleri sök (N)` ile **Başla** ve
   **Vazgeç** çıkar; kutu her seferinde işaretli gelir. İşaretliyken aynı türün
   daha büyük boyu **kurulu** olan kurulu modüller (her türün en büyük kurulu
   boyu kalır; denetçideki "Küçükleri sök" düğmesinin kuralı, bütün türlere
   birden) plana hiç girmez; kabulde sökülür, bedelleri tam iade edilir.
   Kabule kadar hiçbir şey sökülmez; geri al hepsini geri getirir. İnşaatı
   bitmemiş küçük modül ve büyüğü henüz kurulmamış tür yerinde kalır. Sökülecek
   küçük yoksa ara adım çıkmaz, plan hemen başlar. Önizleme notu sökülecekleri
   tür tür yazar (en çok 5 tür, kalanı "ve N tür daha").
   Neden: telefonda (b273 günlüğü) düzenleme 32 sn, ardından denetçiden on kez
   "Küçükleri sök" ~2,5 dakika ve her basışta saniyelerce takılma, sonra ikinci
   düzenleme 18,5 sn sürmüştü. Aynı kayıtta (342 modül) kutuyla: 160 küçük
   sökülür, 177 modül kalır, plan PC'de 1,7 sn (kutusuz 2,6 sn).
   Bilinen sonuç: sökülenlerin kapasitesi de gider (depo, güç, ısı, mürettebat).
   Her boy bir öncekinin 10 katı olduğundan kayıp çoğu türde küçüktür, ama
   oyuncunun görmesi için not tür dökümünü verir.

**Uygulama.** Plan bir kopyada çıkarılır ve karelere bölünür (ilerleme çubuğu,
"Durdur"); 329 modül PC'de 4,5 sn. Plan taslağa tek eylem olarak girer:
`{ type: "rearrange", steps: [[id, x, y], ...] }` (id 0 = yeni omurga; küçükler
sökülüyorsa ayrıca `drop_small: true`, yoksa bu işaret hiç yazılmaz).
`Sim._do_rearrange` adımları sırayla uygular ve her adımda `_cell_error`'u,
sonunda üssün ve gövdenin bütünlüğünü, eksik modül kalmadığını ve bilim
bağlantılarını denetler; biri tutmazsa hiçbir şey değişmez. Modül listesinin
sırası korunur. Taslakta kayan modüller sarı görünür (`BaseView.Look.MOVE`,
aynı ağ tek MultiMesh: 329 modülde 6485 yerine 428 çizim çağrısı).

`drop_small` yokken dolgu parça dışındaki her modülün planda yeri olmalıdır;
varken yalnız `Sim.droppable_small()` listesindeki modüller eksik olabilir
(sökülen küçük bilim modülü bağlantısını "yitirmiş" sayılmaz).

Denetim: `tests/test_rearrange.gd` ("kucukler" dahil), `tools/ui_smoke.gd`
`_check_rearrange`, `_check_rearrange_small`.

---

## 10. İki bölge — Karar, uygulandı (Akin, 2026-12-29)

> "Oyun üssün gelişim planını iki bölge olarak kursun. Kontrol modülünün sağ
> tarafı basınçsız, sol tarafı basınçlı modüllere ayrılsın. Böylece üs daha çok
> bir yöne doğru büyür ama basınçlı modüller de hep birbirine yakın olur. Bir
> istisna basınçlı modüllere bağlanması gereken bilim modülleri olur."

**Neden.** Eski kural gövdeye kökün arkasında sabit 7 × 10 hücre ayırıyordu.
Oyuncunun 70 hücrelik gövdesi bunu doldurdu; ötesinde hiçbir kural gövdeyi
korumadığı ve her modül köke yakın durmaya çalıştığı için yeniden düzenlemeden
sonra gövde üç kola ayrıldı, üçünün de ucu basınçsız modüllerle kapandı (gövdenin
üs içinde ulaşabildiği boş hücre 6524'ten 494'e indi).

**Kural.** Kuzey yukarıdayken:

- Kökün (kontrol modülü) **sütunu ve batısı ("sol")** basınçlı gövdenindir.
- Kökün **doğusu ("sağ")** basınçsız modüllerindir.
- Bölgelerin ucu açıktır: gövdenin batısı, kuzeyi ve güneyi hiç kapanmaz.
- **İstisna:** basınçlı gövdeye bitişmek zorunda olan bilim platformları
  (basınçsız `rd_addon`: gözlemevi, maruziyet platformu) iki yana da konur.
- Modülün alanı da (liman gemi alanı, kızak bölgesi, büyük modül alanı) kendi
  tarafından taşmaz.
- Kural **otomatik yerleştirme** ve **yeniden düzenleme** içindir ve cezadır
  (`HULL_RESERVE_PENALTY`): başka hiç yer yoksa modül yine de konur. **Elle
  yerleştirme serbesttir.**
- Kökü basınçlı olmayan üste (asteroit) bölge yoktur; orada eski büyüme payı
  kuralı (`pressure_growth`, `GROWTH_MIN`) sürer.

**Uygulama.** `Sim.hull_reserve()` gövde tarafını, `Sim.work_side()` öteki tarafı
verir (dikdörtgen, açık kenarı `ZONE_FAR`). `_cell_static` yanlış taraftaki adayı
cezalandırır; iki bölgeli üste büyüme payı ölçülmez (`_cell_growth` 0 döner,
`_quick_spot` `pressure_growth` çağırmaz), o yüzden yer araması da ucuzlar:
342 modüllü kayıtta yeniden düzenleme planı PC'de 3,5 sn'den 2,6 sn'ye indi.
Eldeki en iyi yer yanlış taraftaysa (`QUICK_BAD_SCORE` altı) iki omurgalı yollar
da denenir: liman gemi alanı yakın çevreyi büyük modüllere kapatmış olabilir.
Tasarım ekranında gövde tarafı zeminde yeşil görünür (üssün çevresi kadarı).

**Ölçüm (oyuncu kaydı, 342 modül, yeniden düzenleme).** Gövde 26 modül / 70
hücre, 7 × 15'lik kutuda, batısı tümüyle açık; hiçbir modül yanlış tarafta
değil; üs kutusu 45 × 72 (eski kuralla 63 × 58).

**Yan düzeltme.** Bilim bağlantısı (`_core_body`, `_linked_to_core`) çok hücreli
modülün yalnız çıkış hücresinin komşularına bakıyordu: Büyük ARGE çekirdeğinin
öte hücresinden uzanan gövdedeki laboratuvar ve gövdeye öte hücresiyle değen
Büyük gözlemevi bağlı sayılmıyordu. Artık bütün hücrelerin komşuları sayılır.

**Bilinen sınır.** Elle ya da eski kuralla kurulmuş üs kendiliğinden taşınmaz;
"Yeniden düzenle" iki bölgeye göre dizer. İlk liman üs küçükken kurulursa gemi
alanı (9 × 9) basınçsız tarafın köke yakın kısmını kaplar; küçük modüller oraya
cezayla yine konur, büyük modüller iki omurgayla dışına taşınır.

Denetim: `tests/test_rearrange.gd` ("bolge", `_zone_bad`), `tests/test_unlock.gd`
("govde_payi"), `tests/test_science.gd` (çok hücreli bağlantı).
