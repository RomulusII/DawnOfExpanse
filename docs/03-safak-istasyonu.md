# Şafak İstasyonu — Modül Sistemi

> Ön koşul: `01-cerceve-kararlari.md`, `02-teknoloji-ve-mimari.md`
> Durum: Çalışıyor. Bu belge **K1 kararını değiştirir** — gerekçesi §1'de.

---

## 1. K1 Değişikliği: Akış Grafiğinden Modül Montajına

**Eski K1:** "Oyuncu tesisleri bir düğüm grafına yerleştirir ve aralarındaki kaynak
akışlarını bağlar."

**Yeni K1:** Oyuncu bir yörünge istasyonunu **modül modül büyütür**. Her modülün sınırlı
sayıda portu vardır; bir porta basmak oraya takılabilecek modüllerin listesini açar.
Fiziksel olarak bağlı her modül **ortak hattı** paylaşır.

**Neden değişti:** İlk dikey dilim teslim edilirken şu not düşülmüştü — *"11 düğümlü
referans çözümde bile elle kablolama yorucu."* Düğüm sayısı arttıkça bu, dokunmatik
hedefte taşınamaz hâle geliyordu. Porta basmak, kablo sürüklemekten kat kat iyi.

**Ne kaybedilmedi:** Oksijen fazlası gerilimi aynen duruyor. Ortak hatta O₂ birikir,
tank kapasitesi dolar, elektrolizör geri basınçla durur. Aynı karar, sıfır kablo.

**K1'in korunan kısmı:** Oyuncu hiçbir şey sürüklemez ve kablo çekmez. *(2026-12-04:
yerleştirme artık tasarım modunda bitişik bir hücreye dokunarak yapılır, port yok — §3.)*

---

## 2. Ortak Hat Modeli

Gerçek istasyonlar tek güç barası, tek atmosfer, tek sıvı hattı üzerinden çalışır.
Simülasyon bunu birebir alır:

| Hat | Nasıl çalışır |
|---|---|
| **Güç** | Panel üretir (yalnızca güneşteyken), batarya tamponlar, her modül çeker. Bütçe yetmezse süreçler modül id sırasında durur. |
| **Isı** | Her modül ve her süreç ısı üretir; yalnızca radyatör atar. Bütçe yetmezse süreç durur. |
| **Madde** | İstasyon genelinde **tek envanter**. Kapasite = kurulu tankların toplamı. Kapasite dolarsa üretim durur. |

Bunun sonucu: modül bağlamak bir *yönlendirme* kararı değil, bir *oran* kararıdır.
"Hangi modülden kaç tane" sorusu, "neyi nereye bağlayayım" sorusunun yerini alır.

---

## 3. Yerleşim ve Bağlantı Kuralları

> **DEĞİŞTİ (2026-12-04) — bkz. `05-proje-kararlari-ve-3d-us.md`.** Port bütçesi,
> doğrusal kollar, zincir sınırı ve bağlantı ağacı kaldırıldı. Akin'in kararı:
> prototipteki gibi **bitişik = bağlı**.

- Modül, üssün herhangi bir modülüne **bitişik** (kuzey/güney/doğu/batı) her boş hücreye
  konabilir. Tasarım modunda hücreye dokunmak yeter.
- Bitişik her modül kendiliğinden bağlıdır: iki basınçlı modül arasında tünel, diğerlerinde
  kafes. Bağlantının oyun etkisi yoktur — her şey ortak havuzu paylaşır.
- **Sökme:** kök modül sökülemez. Sökülünce üssü ikiye bölecek modülün yerinde
  omurga (basınçlıysa basınçlı koridor) kalır ve komşuları tutar; üstüne başka
  modül kurulabilir (2026-12-29, docs/08 §4). İstasyon hiçbir zaman parçalanamaz.
- **Omurga (truss)** artık port genişletici değil, ucuz bir kafes elemandır: üssü uzatır,
  modülleri birbirinden uzak tutar.
- Eski `attach` eylemi (komşu + yön) hâlâ kabul edilir ve aynı hücreye `place` demektir;
  eski replay'ler geçerli kalır. Denge raporu değişmedi (referans çözüm 265 tick).

---

## 4. LEO Mekanikleri

Üssü "uzayda bir fabrika"dan "alçak yörüngede bir istasyon"a dönüştüren üç şey:

**Gölge döngüsü.** Yörünge 90 tick; bunun 55'i güneşte, 35'i Dünya gölgesinde.
1 tick = 1 dakika olduğu için bu gerçek LEO periyoduna birebir oturur. Gölgede panel
üretimi sıfırdır, istasyon bataryadan yaşar. Panel sayısı tek başına yetmez — **enerji
bir hesap değil, bir ritimdir.**

**Atık ısı.** Vakumda ısı yalnızca ışımayla atılır; radyatör yüzeyi yetmezse süreç durur.
Isı, enerjinin ikiz kısıtıdır.

**Isı kuralı (2026-12-12).** Harcanan elektriğin hepsi sonunda ısıya döner; yalnızca
kimyasal olarak depolanan pay döndürülmez. `modules.json`'daki ısı sayıları bu kurala göre
bir kez hesaplandı (oyun her tick hesaplamaz, sayılar elle yazılıdır):
- Modülün taban ısısı (`heat_out`) = taban tüketimi (`power_use`). Batarya ayrık: şarj
  kaybı (30/tick).
- Sürecin ısısı (`heat_per_tick`) = sürecin tick başına enerjisi; istisnalar:
  - **Elektroliz** 1030: 9 kg suyun H₂ + O₂'ye ayrılması 39,7 kWh'ı (yanma ısısı) gazlarda
    depolar; 50 kWh'lık çevrimin 10,3 kWh'ı ısıdır.
  - **Yakıt işleme** 440: elektriğin (250) üstüne, sıvılaştırılan H₂ ve O₂'den çekilen
    duyulur ve gizli ısı (çevrimde ~1,9 kWh) da atılır.
  - **Metan ünitesi** 730: C + 2H₂ → CH₄ tepkimesi ısı verir (çevrimde ~1,3 kWh).
- Radyatör kapasitesi aynı anda 2000'den 3000'e, Çapa'nınki 1500'den 3000'e çıkarıldı;
  eski yerleşimler aynı radyatör sayısıyla çalışır. Asteroitte beşten fazla
  kazıcı + rafineri çiftinde bir radyatör fazladan gerekebilir.

**Sürükleme ve reboost.** İstasyon irtifa kaybeder ve **büyüdükçe daha hızlı kaybeder**
(panel ve radyatör alanı sürüklemeye eklenir). İticiler bunu telafi eder ama bunun için
itki yakıtı yakar — yani **ürettiğin şey aynı zamanda tükettiğin şeydir.** Zafer, irtifa
eşiğinin üstünde olmayı gerektirir: yörüngeden düşen bir istasyon başarılı sayılmaz.

**İrtifa ve yörüngeden düşme (2026-12-10).** Ayarlar `scenario.json` `orbit`.
- **Hava yoğunluğu** her 40 km'de yarıya iner; 410 km'de 1×. Sürükleme = alan ×
  `drag_factor_milli` (320) / 1000 × yoğunluk, kütleyle ölçeklenir (eskiden 3000:
  sonucu olmadığı için çok hızlıydı). İticisiz başlangıç istasyonu ~3 günde düşer;
  referans istasyonda tek itici hedefte ~%6 güçte çalışır.
- **İtici yakıtı yalnız kullanılan itkiyle yanar (2026-12-10).** Hedefin altındayken
  iticiler tam güç yukarı, üstündeyken tam güç ters yönde ateşlenir (alçalış artık
  yalnız sürüklenmeye bırakılmaz). Hedefteyken her tick tam sürüklenme kadar itki
  verir: irtifa sabit kalır, yakıt itkiyle orantılı yanar (kesir `thrust_fuel_milli`
  ile birikir; sürüklenme yoksa hiç yanmaz). Bilgi penceresinin Yörünge sekmesi
  durumu (YÜKSELİYOR / ALÇALIYOR / hedefte, güç %) ve "şimdi ~/gün · hedefte ~/gün"
  yakıtını gösterir.
- **Uyarılar:** itki sürüklemeye yetmezse "İTİCİ YETMİYOR · n itici gerek (m var)";
  yakıtsız itici; 300 km altında "İRTİFA KRİTİK". Ayrıntılarda yörünge satırı (hedef,
  sürükleme, itki, gereken itici, Dünya fiyatı). Tek iticinin sınırı toplam alan
  ~1250'dir; itici sayısı sınırsız, hepsi birlikte ateşlenir.
- **Titreme:** 350 km'nin altında istasyon (gövde, bağlantılar, gemiler) görselde
  titrer; irtifa düştükçe genliği ve sıklığı artar (`orbit.shake_altitude`).
  Duraklatınca, tasarım kipinde ve asteroitte titremez. Yalnızca görsel.
- **Hazır yakıt** düğmesi alt panelden kontrol modülü, kriyojenik tank ve yakıt
  ikmal kolunun incelemesine taşındı (2026-12-10).
- **Düşme:** 200 km'de istasyon yörüngeden düşer, koşu biter (zaman durur, ana menü
  "Yeni oyun" ister; kayıtta `deorbited`).
- **Hedef irtifa:** kontrol modülünün incelemesinde ▼/▲ ile 350–600 km, 10 km adım
  (eylem `set_altitude`). İticiler hedefe varana dek tam güç yakar. Yukarısı sürüklemeyi azaltır;
  Dünya siparişi (`altitude_priced`) 410 km'den her 100 km için %20 pahalanır, aşağısı
  ucuzlar. Fiyat hedef irtifaya bağlıdır; sipariş verildiği andaki çarpanı saklar
  (iade onunla hesaplanır). Ay hattı etkilenmez.

---

## 5. Modül Listesi

`data/modules.json`'dan (2026-12-06). Sınıf, yerleşim kuralını belirler (docs/08):
hangi komşuya bağlanabileceği sınıf çiftleriyle tanımlıdır; port bütçesi yoktur.
Fatura: yapı elemanı / mekanizma / elektronik.

| Modül | Sınıf | Rolü ve ana sayılar | Fatura |
|---|---|---|---|
| Kontrol Modülü | basınçlı | Kök, başta kurulu, tek. 200 Wh/tick yük. Küçük iç tanklar (su 5 kg, O₂ 5, H₂ 2, yakıt 5) ve yapı taşı ambarı (80/40/40). | — |
| Docking Modülü | basınçlı | Başta bir tane kurulu; **sayı sınırı yok** (istasyon çok büyüyebilir). **2 iskele:** üstte (zenit) ve altta (nadir) birer kenetlenme ağzı; aynı anda iki taşıt bağlanır; Dünya'dan gelen gemi boşsa alttaki (Dünya'ya bakan) ağza, dışarıdan (Ay) gelen boşsa üstteki ağza yanaşır. Gemi istasyon düzlemine dik yanaşır, hiçbir modüle çarpmaz; bu yüzden boş yan istemez. Sipariş buraya iner, satış modülleri de buraya yanaşır. Depo doluysa yalnızca kargonun bağlı olduğu ağız kilitlenir. (2026-12-10) | 10/3/3 |
| Yapısal Omurga | kafes | Üssü uzatır; kanatları, küçük ve ağır modülleri taşır. | 8/–/– |
| Yük Ambarı | ağır | Yapı taşı deposu (150/80/80). Büyük parti siparişin ön koşulu. | 8/1/– |
| Güneş Paneli Dizisi | kanat | 2500 Wh/tick, yalnızca güneşte. Yüksek sürükleme. Yalnızca omurgaya ya da panele bağlanır. | 6/–/2 |
| Batarya Modülü | küçük | 120 kWh; tick başına en çok 8 kWh şarj/deşarj. Bataryaya da bağlanır (batarya bankası). | 4/–/3 |
| Radyatör Paneli | kanat | 3000 ısı/tick atar (2026-12-12'ye dek 2000). Yalnızca omurgaya ya da radyatöre bağlanır. | 8/1/– |
| Su Tankı | ağır | Su 120 kg. | 6/1/– |
| Gaz Tankı | ağır | O₂ 16 kg, H₂ 10 kg. Dolarsa elektroliz geri basınçla durur. | 6/2/1 |
| Kriyojenik Tank | ağır | Yakıt 200 kg; soğutma sürekli 100 Wh/tick yer. | 8/3/2 |
| Su Elektrolizörü | ağır | 9 kg su → 1 kg H₂ + 8 kg O₂ / 10 tick; 50 kWh/çevrim. Enerjinin çoğu H₂/O₂'de depolanır; ısı 1030/tick. H₂ deposu dolunca durur. İncelemedeki **"Fazla H₂ atılsın"** seçeneği (istasyon geneli, bütün elektrolizörler; varsayılan kapalı, `vent_excess`) açılırsa durmaz, yalnız depoda yer kalmayan H₂'yi atar (`vent_outputs`). O₂ H₂'den hızlı tükeniyorsa gerekir. O₂ deposu dolunca her durumda durur. | 8/6/4 |
| Yakıt İşleme Ünitesi | ağır | 1 H₂ + 6 O₂ → 7 kg yakıt / 10 tick. Fazla O₂ kalır. | 8/6/4 |
| Oksijen Tahliyesi | küçük | 2 kg O₂ / 10 tick uzaya; bedava ama boşa. Bir yanı boş kalmalı. O₂ deposunun yarısının altına inmez (`reserve_permille` 500); rezervde beklemek "durdu" sayılmaz. | 2/1/– |
| Oksijen Transfer Modülü | küçük | 2 kg O₂ / 10 tick tankere satar, 70 ₢; enerji ister. Sembolik gelir. | 3/2/1 |
| İtici Bloğu | küçük | Reboost: yakıt yakarak irtifayı korur. Bir yanı boş kalmalı. | 4/6/2 |
| Yakıt İkmal Kolu | ağır | 3 kg yakıt / 10 tick satar, 1140 ₢. İskele ister. Asıl gelir kaynağı. Yakıtın %10'unu depoda bırakır (`reserve_permille`; römorkör de), itici aç kalmasın. | 4/3/2 |
| Montaj Tezgâhı | ağır | 3 yerleşik robot: istasyonun işgücüne katılır, kurulum ve bakımı hızlandırır (docs/12); tezgâh arızalı ya da kapalıysa robotları çalışmaz. 150 Wh/tick, 150 ısı/tick. Römorkörün ön koşulu. Gemi inşa lisansıyla açılır (docs/13). (2026-12-13'e dek "+1 eşzamanlı inşaat" yazıyordu; o mekanik işgücü sistemiyle kalktı.) | 10/5/5 |
| Yörünge Römorkörü | ağır | Görev başına 15 kg yakıt, 40 tick, 10.000 ₢. Tezgâh gerekir, iskele ister. | 12/10/6 |
| İnşaat Kızağı | ağır | Ucunda 9×9 hücrelik inşaat bölgesi ayırır (docs/08 §7, docs/11 G2). | 14/6/2 |

**Henüz yok (insan yolu):** Yaşam birimi, yaşam desteği (ECLSS), airlock, radyasyon
sığınağı. Bunlar birlikte konsept dökümü §7'deki insan/robot gerilimini oluşturacak:
dört modül ve sürekli O₂ maliyeti karşılığında ARGE hızı.

**Henüz yok (diğer):** CMG, robotik kol, anten, rafineri.

---

## 6. İnşa Ekonomisi

Modüllerin bedava olması ekonominin en zayıf yeriydi. Konsept dökümünün bütün yayı
"her şey Dünya'dan fırlatılır → yerinde üretim" üzerine kuruludur; modüller malzeme
yemiyorsa o yayın karşılığı yoktur.

### Üç yapı taşı

Üçü, üç farklı **üretim zorluğuna** karşılık gelir ve konsept dökümündeki üç kaynak
seviyesiyle birebir örtüşür:

| Yapı taşı | Ne yapar | Yerinde üretmek | Kaynak seviyesi |
|---|---|---|---|
| **Yapı elemanı** | Omurga, çerçeve, tank iskeleti | En kolay — dökme metal | 2. seviye (Fe-Ni) |
| **Mekanizma** | Pompa, kompresör, valf, türbin | Orta — alaşım, rafineri şart | 2. seviye ileri |
| **Elektronik** | Aviyonik, sensör, dönüştürücü | En zor — PGM + nadir toprak | **3. seviye** |

Sonuç: yapıyı erken yerinde üretirsin, elektroniği uzun süre Dünya'dan alırsın.
Göbek bağı tasarım zorlamadan, doğru yerde, doğru sırada kopar.

### Yaşam döngüsü

```
TASARI ──"İnşa Et"──> BEKLİYOR ──malzeme geldi──> İNŞAAT ──> ÇALIŞIYOR
```

> **docs/05:** "TASARI" artık ayrı tasarım modunun taslağıdır; "Kabul et" hem taslağı
> uygular hem de eski "İnşa Et"i yapar.

Tasarlamak bedavadır, kurmak pahalıdır. **Kısmi tedarik**: her modül *kendi* faturası
karşılandığında başlar — aksi hâlde tek eksik elektronik bütün tasarımı dondururdu.

Sökülen modülün faturası **tam iade** edilir. Skor süre olduğu için bedel zaten
zamandır; malzemeden ayrıca kesmek "kur, sök, yeniden kur" denemelerini cezalandırır
ve speedrun oyununda tam istenmeyen şey odur.

### Sipariş → transit → dok

Dünya'dan **hammadde ısmarlanamaz** — yalnızca su ve yapı taşları satılır. Sipariş
kredi harcar, transit süresi sonunda doka varır, oradan ortak stoğa boşalır.

**Yanaşma (2026-12-10):** Gemi doka varınca iskeleyi tutar ve **yanaşır**
(`dock_ticks`, 40 tick = 40 oyun dakikası; sipariş durumu `DOCKING`). Kargo ancak
kenetlenme bitince aktarılır. Yanaşma animasyonu (yaklaşma, hizalama, son
yaklaşma) gerçek zamana değil oyun saatine bağlıdır; kenetlenme anı her oyun
hızında kargonun aktarıldığı tick'e denk gelir. Ayrılma kendi saatiyle oynar.
Alt panel "n yanaşıyor" gösterir.

Üç tavan birden vardır:

- **Para** — bütçe artı **kredi hattı** (2026-12-10): bakiye 1.000.000 ₢'ye kadar
  eksiye iner, esnek hesap gibi; ayrı bir işlem gerekmez. Borcun faizi yıllık %100:
  her dakikanın borcu birikir, gün sonunda günlük faiz (ortalama borç × %100 / 365)
  tahsil edilir. Limiti aşan harcama yapılmaz; maaş ve faiz limiti aşabilir.
  Ayarlar `scenario.json` `credit_line`.
  **Kasa sekmesi** (bilgi penceresi, docs/05): üst kutudaki Kredi satırına dokununca açılır: bakiye ve
  harcanabilir para, kredi hattı, günlük sabit giderler (maaş, faiz, araştırma),
  bugün ve son 7 günün kategori bazında gelir/gideri ve günlük net. Kaynağı sim'in
  kasa defteri (`ledger`, dünya kökünde, 7 gün, kayda girer). Kredi hattı ayrıntısı
  artık bilgi kutusunda değil. Eskiden:
  sabit bütçe. Referans koşu 195.000 ₢'nin 100.800'ünü harcar (2026-12: bütçe 130.000'den %50 arttı; Dünya suyu 200 → 160 ₢/kg, docs/09 §5).
- **Depo** — sığmayan kargo dokta bekler ve o **liman kilitlenir**; arkadaki
  siparişler de inemez. Depo kapasitesi bir sayı değil, zamanlama problemidir.
- **Roket** — bir sevkiyatın taşıma kapasitesi sınırlıdır (`max_payload`).
  "Hepsini bir kerede ısmarla" bir strateji değil, reddedilen bir istektir.
  Parti bölmek bu yüzden bir kayıp değil, zorunluluktur.

Sabit kargo ücreti (sevkiyat başına 5.000 ₢) büyük parti ısmarlamayı ödüllendirir;
roket kapasitesi bunu sınırlar. İkisi birlikte gerçek bir lojistik kararı üretir.

---

## 7. Ölçülen Denge

`tools/balance_report.gd` çıktısı (2026-12-06). Ölçüt: yakıt hedefi — 40 kg/saat,
90 tick kesintisiz, irtifa ≥ 390 km. Bu bir oyun kuralı değil, ölçüm aracıdır
(`tests/fuel_goal.gd`, docs/05 A1). İlk yedi satır referans çözümden bir şey eksiltir;
sonraki üçü bir şey ekler ya da değiştirir.

| Yapılandırma | Skor | İlk engel | Kalan kredi |
|---|---|---|---|
| **Referans çözüm** | **265 tick** | — hedefe ulaşır | 94.200 |
| Tahliyesiz | — | O₂ tıkandı (tick 172) | 94.200 |
| Bataryasız | — | Karartma (tick 176) | 94.200 |
| Tek radyatör | 265 tick | — hedefe ulaşır (ısı 1940/2000) | 94.200 |
| İticisiz | — | İrtifa düşük (tick 231) | 94.200 |
| Üç panel | — | Karartma (tick 258) | 94.200 |
| Kapasite aşan sipariş | — | Sipariş reddedildi; taban ısısıyla aşırı ısınma (tick 90) | 195.000 |
| O₂ satışı (tahliye yerine transfer) | — | O₂ tıkandı (tick 132) | 97.560 |
| + Yakıt ikmal kolu | 265 tick | — hedefe ulaşır | 88.080 |
| + Römorkör | 265 tick | — hedefe ulaşır | 78.600 |

> 2026-12-12: radyatör 3000'e çıktı; tek radyatörde ısı 2070/3000, sınırda değil
> (ısı kuralı, §4). Aşağıdaki paragraf eski sayılarla yazıldı.

**Beş kısıt bağlayıcı, ısı sınırda.** Radyatör yüzeyi 4000'den 2000'e inince istasyon
hâlâ hedefe ulaşıyor ama payı yalnızca 60 birim: yeni bir ısı kaynağı (ikmal kolu,
römorkör) bu yerleşimi aşar. Tek radyatör böylece sıkışık ama geçerli bir alternatif;
ikinci radyatör ancak istasyon büyüyünce gerekli hâle gelir.

**O₂ satışı tahliyenin yerini tutmuyor:** aynı yerleşimde transfer modülü O₂'yi
yetiştiremiyor ve zincir tick 132'de tıkanıyor. Nedeni (enerji, gölge) henüz
incelenmedi.

Uzun vadeli ekonomi (gelir, su faturası, Ay hattı) ayrı ölçülür: `tools/moon_report.gd`,
docs/09 §5.

Raporun ilk **ortaya çıkan** kısıtı bildirdiğine dikkat: yalnızca bitiş durumuna bakmak
yanıltır, çünkü süreçler durunca ısı da düşer ve aşırı ısınmadan ölen bir koşu sonunda
serin görünür.

---

## 8. Sıradaki Adaylar

- **O₂ tahliyesi yerine satış/kullanım** — gerçek "sat mı, kullan mı" kararı
- **İnsan yolu** — yaşam birimi + ECLSS + airlock + sığınak, ARGE hızı karşılığında
- **Delta-v katmanı** — Ay ve NEA'ya giden transfer araçları (konsept dökümü §3)
- **Rafineri ve 2. seviye metal** (Fe-Ni) — yapı taşlarını yerinde üretmenin ön koşulu
- **Ay tedarikçisi** — konsept dökümü §8: tarih pencereyi açar, yatırım kapıdan geçirir
- ~~**Görünüm** — modüller şu an renkli kutular~~ → 3D yörünge üssü, docs/05
- ~~**Yakınlaştırma**~~ → 3D kamerada kaydır/döndür/yakınlaş, docs/05
