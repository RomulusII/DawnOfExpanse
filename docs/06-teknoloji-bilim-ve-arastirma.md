# Teknoloji, Bilim ve Araştırma

> Ön koşul: `05-proje-kararlari-ve-3d-us.md`, `05-yol-haritasi.md`,
> `prototypes/web/teknoloji-grafigi.html`. Tarih: 2026-12-06
> Durum: **Karar taslağı.** Her bölüm **Karar** (Akin'le kararlaştırıldı) ya da
> **Öneri** (konuşuldu, henüz onaylanmadı) diye işaretlidir. Önceki belgelerle
> çeliştiği yerde, Karar olarak işaretli satırlar geçerlidir.

---

## 1. İki ayrı ağaç — Karar

Teknoloji grafiği prototipi aslında bir **teknoloji ağacıdır**, bilim ağacı değil:
cihazlar ve yapılar başka cihazlara, yapılara ve operasyonlara imkân sağlar.
Bilinmesi gereken şeyler ayrı bir ağaçta toplanır.

| Ağaç | Sorduğu soru | Düğümleri | Kaynağı |
|---|---|---|---|
| **Teknoloji ağacı** | *Neyi kurabilirim?* | Modüller, cihazlar, yapılar, operasyonlar, gelir dalları | `teknoloji-grafigi.html` (95 düğüm) |
| **Bilim ağacı** | *Neyi bilmem ya da neyi daha iyi yapmam gerekir?* | Keşifler, alt teknikler, verim geliştirmeleri | Yeni; teknoloji ağacından türetilir |

Teknoloji ağacı **inşa ön koşulu** olarak kullanılır: ön koşulları kurulu değilse bir
şey kurulamaz (yol haritası B5). Ön koşul grupları prototipteki gibi kalır: zorunlu
gruplar VE ile, bir gruptaki seçenekler VEYA ile bağlanır; sinerjiler ön koşul
değil, güçlendirmedir.

Prototipteki "Güneş hücresi verim ARGE'si" ve "İletim verimi ARGE'si" düğümleri
teknoloji ağacından çıkar, bilim ağacına taşınır.

---

## 2. Edinme yolları — Karar

Teknoloji ağacındaki her düğüm, ön koşulları sağlandıktan sonra nasıl edinileceğini
söyleyen bir **edinme yolu** taşır.

| Edinme yolu | Örnek | Nasıl çalışır |
|---|---|---|
| **Bilinen** | Uzayda kaynak, güneş paneli, robotik kol | Ön koşullar varsa doğrudan sipariş edilir ve kurulur. |
| **Kontrat** | Dünya'dan elektronik, fırlatma, Dünya'dan su ikmali | Bilim değil, ticaret. Bir tedarikçiyle imzalanır; fiyat hacimle, yenilemeyle ya da pazarlıkla düşebilir. |
| **Lisans** | FFC Cambridge, Mond süreci, Sabatier | Başkasının bildiği bir şey: lisans satın alınır **ya da** bilim ağacında kendin araştırırsın. |
| **Bilim gerektirir** | MRE sıralı damıtma, optik madencilik, sıvı damla radyatörü | Bilim ağacında bir keşfe bağlıdır; satın alınamaz. |

**Lisans** süre skorlu bir oyunda "parayla zaman satın al" kararını doğurur. Rakipler
burada devreye girebilir (bkz. §9).

Sonraki iş: 95 düğümün her birine edinme yolu atamak.

---

## 3. Bilim ağacının yapısı — Öneri

Üç düğüm türü:

1. **Keşif:** Bir kez araştırılır; teknoloji ağacında bir düğümü açar
   (ör. *mikroyerçekiminde gaz/metal ayrıştırma* → uzayda MRE).
2. **Alt teknik:** Bir temel tekniğin dalları; her dalın az sayıda (1–3) seviyesi
   vardır. Düz 1–5 seviyeler yerine bu tercih edilir: "+%10 verim" tırmanışı yerine
   gerçek bir seçim yaratır.
3. **Tekrarlanabilir geliştirme:** Sonu yok, her seviye daha pahalı, kazanç küçük ama
   birikir (güneş hücresi verimi, iletim verimi).

### Örnek dal: uzaktan spektroskopi

```
Temel spektroskopi            (kontrat/lisansla giriş seviyesi satın alınır)
├─ Menzil 1–3                 daha uzak hedefler incelenebilir
├─ Çözünürlük 1–3             daha küçük cisimler görülebilir
└─ Element imzaları
   ├─ Su / uçucular
   ├─ Fe-Ni
   ├─ PGM
   └─ Nadir toprak
```

Seed asteroit bileşimini belirlediği için hangi dalın değerli olduğu koşudan koşuya
değişir: PGM arayan oyuncuyla su arayan oyuncu farklı dalları açar. Bu, "tek optimal
yol ezberlenmesin" hedefine (docs/00 §3) hizmet eder.

---

## 4. Araştırma yerleri — Karar (içerik listeleri Öneri)

Kural: **Yerçekimi altında yapılabilen her şey Dünya'da; uzay ortamının kendisini ya
da belirli bir gök cismini gerektiren her şey yukarıda araştırılır.** Bilim ağacındaki
her düğüm hangi yerde araştırılabileceğini taşır.

### 4.1 Dünya ARGE merkezi — Karar

- Klasik model: merkez kurulur, **büyüklüğüne göre sürekli para harcar ve ARGE puanı
  üretir.** Oyuncu bir araştırma listesi seçer, merkez onu sırayla araştırır.
- Oksijen ve yaşam desteği istemez; parayla ölçeklenir.
- Asıl gerilim: para binaya mı gitsin, ARGE'ye mi? (docs/05 "yatırım sırası")

Araştırma alanları (Öneri):

- Radyasyona dayanıklı elektronik, çip tasarımı
- Güneş hücresi verimi (rekor hücreler gerçekte de yerde üretilir)
- Lazer diyot ve rektenna verimi, güç elektroniği
- Elektroliz ve tuz kimyası, DES çözücüleri, katalizörler (yer simülantlarıyla)
- Roket motoru tasarımı: metan, nükleer termal (yer testleri)
- Otonomi yazılımı, robotik, süreç modelleme
- Yaşam desteği kimyası: CO₂ tutma, su geri kazanımı

### 4.2 Yörünge laboratuvarı — Karar

Mikroyerçekimi, vakum, radyasyon ve uzun süreli insan etkileri gerektiren araştırma.
Hızını **mürettebat** belirler; otonomi daha yavaş bir alternatiftir. Böylece
insan/robot gerilimi (docs/01 §4) anlamını korur: bazı dallar insanı yörüngeye
çıkarmayı gerektirir.

Araştırma alanları (Öneri):

| Araştırma | Neden uzayda? | Açtığı / geliştirdiği |
|---|---|---|
| Mikroyerçekiminde elektroliz | Kabarcıklar yükselmez; gaz ile sıvı ayrışmaz | PEM verimi, uzayda MRE/FFC, santrifüj reaktör |
| İki fazlı akış, kaynama | Isı transferi yerçekimsiz farklı işler | Gelişmiş ısı atımı, sıvı damla radyatörü |
| Kriyojenik sıvı yönetimi | Sıvı tankta bir yere oturmaz | Kaynamasız depolama, yakıt aktarımı |
| Kapsız metal katılaştırma | Konveksiyon yok, alaşım homojen | Metal 3B baskı kalitesi, köpük metal |
| ZBLAN fiber, kristal büyütme | Yerde kristalleşme kusuru oluşur | Lazer iletişim, satılabilir ürün |
| Biyomadencilik mikropları | ISS'teki BioRock deneyi bakterilerle nadir toprak çıkardı | Biyomadencilik |
| Malzeme maruziyeti | Atomik oksijen, UV, radyasyon (MISSE deneyleri) | Modül ömrü, panel bozulması |
| Granüler akış, toz davranışı | Regolit yerçekimsiz akmaz, yapışır | Kırma ve eleme, mikroyerçekimi kazı |
| İnsan fizyolojisi | Kemik kaybı, radyasyon dozu | Mürettebat rotasyon süresi ve maliyeti |
| Bitki yetiştirme | | Yerinde gıda |
| Büyük yapı dinamiği | Uzun kirişler titreşir | Yörüngede kiriş, büyük güneş dizileri |
| Yörüngede güç iletimi testi | Gerçek mesafe ve koşul | Mikrodalga / lazer iletim |

### 4.3 Araştırma gemisi — Karar

Belirli bir gök cismini yerinde inceleyen araç (§6). Seed burada devreye girer:
**her hedefin verisi o hedefe özeldir.** Gemi iki tür sonuç üretir:

- **Genel bilim:** bir cisim sınıfı hakkında bilgi (ör. "C-tipi yüzey mekaniği"),
  bilim ağacına puan.
- **Hedef bilgisi:** o cismin kesin bileşimi, iç yapısı, en iyi işleme yöntemi.

Araştırma alanları (Öneri):

| Araştırma | Gerçek karşılığı | Oyundaki etkisi |
|---|---|---|
| Yakın spektroskopi | Hayabusa2, OSIRIS-REx | Kesin bileşim; uzaktan tahminin belirsizliği kalkar |
| İç yapı radarı | | Yığın mı tek kaya mı → torbayla yakalama mı, tutunma mı |
| Yüzey mekaniği | Bennu'nun yüzeyi beklenenden çok gevşek çıktı | Tutunma ve kazı yöntemi |
| Çarpma testi | DART, Hayabusa2 çarpıcısı | Yüzey altı malzeme |
| Uçucu madde ölçümü | | C-tipi su verimi |
| Manyetometri | Psyche | Metal asteroit tespiti |
| Derin uzay radyasyonu | LEO manyetosferin koruması altında | Mürettebat ve kalkan ihtiyacı |
| Örnek dönüşü | | İşleme reçetesi: bu cisim hangi yöntemle en iyi işlenir |

---

## 5. Olgunluk zinciri — Öneri

Gerçek teknoloji olgunlaşması şu sırayla işler: **laboratuvar → ilgili ortam →
gerçek operasyon ortamı.** Bu kural olarak kullanılabilir; böylece önemli teknolojiler
iki ya da üç araştırma yerini birlikte gerektirir ve hiçbir yer boş kalmaz.

Örnek, MRE:

1. **Dünya:** simülant regolitle elektroliz
2. **Yörünge:** mikroyerçekiminde gaz ve metal ayrıştırma
3. **Gemi:** gerçek asteroit malzemesiyle deneme

Prototipteki olgunluk etiketleri buna eşlenir:

| Prototip etiketi | Gerektirdiği araştırma |
|---|---|
| Uçtu / kullanımda | Yok (bilinen, kontrat ya da lisans) |
| Gösterildi / prototip | Bir yer (çoğunlukla Dünya ya da yörünge) |
| Laboratuvar / konsept | Dünya + yörünge |
| Spekülatif | Dünya + yörünge + gemi |

---

## 6. Araştırma gemisi — Karar (ayrıntılar Öneri)

**Karar:** Gemi, üzerine alet takılan bir **platformdur** ve oyuncu onu **tasarlar**.

### 6.1 Gemi = motoru olan küçük istasyon (Öneri)

Gemi yeni bir sistem değil; yol haritası B3'teki "her istasyon ayrı ızgara" yapısının
bir örneğidir. Aynı tasarım modu (taslak, kabul/iptal, geri al/yinele,
`Sim.clone()`) ve aynı ortak güç/ısı/madde havuzu kullanılır. Mobilde sade kalması
için ızgara küçüktür (ör. 3×5) ya da tek omurga + yan bölmeler biçimindedir.

İstasyondan farkı: parçaların **kütlesi** vardır ve kütle roket denklemi üzerinden
menzili belirler. Logaritma çekirdekte tamsayı/sabit nokta olarak hesaplanır
(`core/fixed.gd`); kayan nokta yasağı korunur.

| Parça türü | Örnekler | Etkisi |
|---|---|---|
| Omurga / gövde | | Taşıyıcı yapı |
| İtki | Kimyasal, Hall/iyon, su buharı, nükleer termal | Isp ve itki kuvveti |
| Yakıt tankı | | Yakıt kütlesi → delta-v |
| Güç | Panel, fisyon | Aletleri ve elektrik itkiyi besler |
| Radyatör | | Isı sınırı |
| İletişim | Anten, lazer | Veri hızı: ölçümlerin eve akış hızı |
| **Alet bölmeleri** | Spektrometre, radar, çarpıcı, iniş aracı, örnek kapsülü | Neyin araştırılabileceğini belirler |

Tasarım ekranında dört sayı: **delta-v, güç dengesi, ısı dengesi, veri hızı.** Her
alet dengeyi bozar; daha çok alet = daha ağır gemi = daha az menzil.

Aletler teknoloji ağacının cihazlarıdır ve aynı edinme yollarına tabidir (§2).

### 6.2 Yakıt bağlantısı (Öneri)

Gemi yakıtını Şafak İstasyonu'nun yakıt deposundan alır. Mevcut yakıt üretim zinciri
böylece doğal bir müşteri bulur.

---

## 7. Fırlatma pencereleri — Öneri

**Fizik.** Bir hedefe ucuz gidiş, Dünya ile hedef doğru konuma geldiğinde açılır ve her
**sinodik periyotta** tekrarlanır. Seed her hedefin yörüngesini üretir; periyot ve en
ucuz delta-v bundan hesaplanır. Pencereler yalnızca seed ve tick'in fonksiyonudur:
deterministik, replay uyumlu.

**Zaman sıkıştırma.** Gerçek periyotlar yıllardır. docs/00 kuralı geçerlidir:
gerçekçilik oranlarda korunur, mutlak zamanda değil. Hedefler arası oranlar gerçek
kalır; bir oyun boyunca her hedefin birkaç penceresi olur. Kaçırmak can acıtır ama
oyunu bitirmez.

**Oyuncunun gördüğü.** Her hedef için bir **takvim şeridi**: ucuz dönemler yeşil,
pahalı dönemler kırmızı. Kalkışta tek seçim: **ekonomik ve yavaş** ya da **pahalı ve
hızlı**. Skor süre olduğu için yakıtla zaman satın alma kararı her seferinde
anlamlıdır.

**Kurallar:**

1. **İtki türü pencereyi değiştirir.** Kimyasal itki hızlı ama pencereye bağlı; elektrik
   itki pencereye daha az duyarlı ama yavaş. Gemi tasarımında motor seçimi böylece
   gerçek bir karar olur.
2. **Dönüşün de penceresi var.** Gemi vardığında dönüş penceresine kadar hedefte
   kalır; bu süre **araştırma süresidir**.
3. **Rakipler aynı pencereleri kullanır.** İyi bir pencerede aynı hedef için yarış
   çıkabilir.
4. **Yakın hedefler.** Ay'a ve Dünya yörüngesindeki istasyonlar arası geçişlerin
   pencereleri sık ve kısadır; bulmaca değil, küçük bir bekleme.

---

## 8. Anomaliler — Öneri

Gerçekçi kalır; seed şu tür özel cisimler üretebilir:

- Metal açısından alışılmadık zengin bir asteroit
- Sönmüş kuyruklu yıldız çekirdeği (bol uçucu, organik madde)
- İkili asteroit
- Yakın zamanda parçalanmış aktif bir asteroit
- Güneş Sistemi'nden bir kez geçen yıldızlararası cisim → **tek seferlik pencere**

Anomaliler hem değerli kaynak hem nadir bilim fırsatıdır.

---

## 9. Hâlâ açık

- [ ] ARGE merkezi nasıl büyür: kademeli seviye satın alma mı, laboratuvar modülleri
      eklemek mi?
- [ ] Yörünge laboratuvarı ana üsse eklenen bir modül mü, ayrı bir istasyon mu?
- [ ] Aynı anda kaç araştırma yürür? Mürettebata / laboratuvara bağlı mı?
- [ ] Rakipler lisans satar mı? Oyuncu kendi keşfini rakiplere satabilir mi?
- [ ] Kontrat fiyatı nasıl düşer: hacim, süre, pazarlık mekaniği?
- [ ] Gemi nerede yapılır: Dünya'dan sipariş mi, üsteki montaj tezgâhında mı?
- [ ] Gemi ızgarası: küçük ızgara mı, omurga + yan bölmeler mi?
- [ ] Dönüşte veri: ölçümler anlık mı gelir (veri hızıyla), yoksa bazıları ancak
      örnek dönüşüyle mi?
- [ ] İlk sürümün kapsamı: 2. perde için kaç teknoloji ve bilim düğümü?

---

## 10. Önceki belgelerle ilişkisi

| Belge | Değişen |
|---|---|
| docs/01 §4 | "Robot ARGE üretmez" inceltilir: Dünya merkezi paradan puan üretir; yörüngede mürettebat hızlı, otonomi yavaş araştırır. |
| docs/05-yol-haritasi §4 C | "Basit tech tree" maddesi bu belgedeki iki ağaçla değiştirilir. |
| docs/05-yol-haritasi §4 B3 | Çok istasyon altyapısı araştırma gemisini de kapsar. |
| teknoloji-grafigi.html | Teknoloji ağacının kaynağı olarak kalır; ARGE düğümleri bilim ağacına taşınır, her düğüme edinme yolu eklenecek. |
