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

**K1'in korunan kısmı:** Serbest 2D yerleştirme hâlâ yok. Modül, basılan portun yönündeki
komşu hücreye **kendiliğinden** oturur. Oyuncu hiçbir şey sürüklemez.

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

## 3. Port ve Bağlantı Kuralları

> **ÇELİŞKİ — bkz. `05-proje-kararlari-ve-3d-us.md` §4.** Projede "yan yana modüller
> kendiliğinden tünel/kafesle bağlanır" kararı alındı; 3D görünüm buna uyar. Aşağıdaki
> port/ağaç kuralı Akin'in seçimine kadar simülasyonda yürürlükte. Modül artık porta
> basarak değil, **tasarım modunda bir hücreye dokunarak** takılır; ebeveyn, o yöne boş
> portu olan komşudan kendiliğinden seçilir.

- Her modül tanımının bir **`port_count`** değeri vardır (1–4). Yön taşımaz.
- Yön taşımamasının nedeni: gerçek modüller döner. Portları mutlak yönlere sabitlemek,
  tek portlu bir modülün yalnızca tek yönden takılabilmesi demek olurdu.
- Bağlantı bir **ağaçtır**: her modülün tam bir ebeveyni vardır. Bitişiklik tek başına
  bağlantı sayılmaz — böylece kazara oluşan halkalar port bütçesini bozmaz.
- **Sökme:** kök modül sökülemez; üzerine başka modül takılmış modül de sökülemez.
  Önce uç modüller kaldırılır. İstasyon hiçbir zaman parçalanamaz.
- **Uç modülleri** (panel, batarya, radyatör, tank, tahliye, itici) **doğrusaldır**:
  2 portları vardır ama yalnızca geldikleri yönün karşısına uzarlar — yana dallanmazlar.
  Aynı tipten en fazla `max_chain` (şu an 4) tanesi arka arkaya dizilebilir.
  *(2026-08-30'da değişti; önceden 1 portluydular ve hiç uzamıyorlardı.)*
- **Omurga (truss)** 4 port verir. İstasyonun büyümesi omurgaya bağlıdır — tıpkı ISS'te
  olduğu gibi, yapının çoğu omurgadır.

---

## 4. LEO Mekanikleri

Üssü "uzayda bir fabrika"dan "alçak yörüngede bir istasyon"a dönüştüren üç şey:

**Gölge döngüsü.** Yörünge 90 tick; bunun 55'i güneşte, 35'i Dünya gölgesinde.
1 tick = 1 dakika olduğu için bu gerçek LEO periyoduna birebir oturur. Gölgede panel
üretimi sıfırdır, istasyon bataryadan yaşar. Panel sayısı tek başına yetmez — **enerji
bir hesap değil, bir ritimdir.**

**Atık ısı.** Vakumda ısı yalnızca ışımayla atılır. Elektrolizör tek başına 1200 ısı/tick
üretir; radyatör yüzeyi yetmezse süreç durur. Isı, enerjinin ikiz kısıtıdır.

**Sürükleme ve reboost.** İstasyon irtifa kaybeder ve **büyüdükçe daha hızlı kaybeder**
(panel ve radyatör alanı sürüklemeye eklenir). İticiler bunu telafi eder ama bunun için
itki yakıtı yakar — yani **ürettiğin şey aynı zamanda tükettiğin şeydir.** Zafer, irtifa
eşiğinin üstünde olmayı gerektirir: yörüngeden düşen bir istasyon başarılı sayılmaz.

---

## 5. Modül Listesi

| Modül | Port | Rolü |
|---|---|---|
| Kontrol Modülü | 4 | Kök. Küçük iç tankları var. Oyun bununla başlar. |
| Yapısal Omurga | 4 | Port genişletici. Büyümenin ön koşulu. |
| Docking Modülü | 2 | Dünya sevkiyatı (su). Azami 4 adet — bootstrap bağı. |
| Güneş Paneli | 1 | 2500 Wh/tick, yalnızca güneşte. Yüksek sürükleme. |
| Batarya Modülü | 1 | Gölge dönemini karşılar. |
| Radyatör Paneli | 1 | 1200 ısı/tick atar. |
| Su / Gaz / Kriyo Tankı | 1 | Ortak envanterin kapasitesi. |
| Su Elektrolizörü | 2 | 9 kg su → 1 kg H₂ + 8 kg O₂. Çok ısı üretir. |
| Yakıt İşleme Ünitesi | 2 | 1 H₂ + 6 O₂ → 7 kg itki yakıtı. |
| Oksijen Tahliyesi | 1 | Fazla O₂ için geçici çözüm. |
| İtici Bloğu | 1 | Reboost; yakıt yakar. |
| Montaj Tezgâhı | 2 | Eşzamanlı inşaat sayısını artırır. |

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
kredi harcar, transit süresi sonunda doka iner, oradan ortak stoğa boşalır.

Üç tavan birden vardır:

- **Para** — sabit bütçe. Referans koşu 130.000 ₢'nin 110.400'ünü harcar.
- **Depo** — sığmayan kargo dokta bekler ve o **liman kilitlenir**; arkadaki
  siparişler de inemez. Depo kapasitesi bir sayı değil, zamanlama problemidir.
- **Roket** — bir sevkiyatın taşıma kapasitesi sınırlıdır (`max_payload`).
  "Hepsini bir kerede ısmarla" bir strateji değil, reddedilen bir istektir.
  Parti bölmek bu yüzden bir kayıp değil, zorunluluktur.

Sabit kargo ücreti (sevkiyat başına 5.000 ₢) büyük parti ısmarlamayı ödüllendirir;
roket kapasitesi bunu sınırlar. İkisi birlikte gerçek bir lojistik kararı üretir.

---

## 7. Ölçülen Denge

`tools/balance_report.gd` çıktısı. Her satır referans çözümden tek bir modül eksiltir:

| Yapılandırma | Skor | İlk engel |
|---|---|---|
| **Referans çözüm (~23 modül)** | **265 tick** | — kazanır |
| Tahliyesiz | — | O₂ tıkandı (tick 172) |
| Bataryasız | — | Karartma (tick 176) |
| Tek radyatör | — | Isı atılamadı (tick 176) |
| İticisiz | — | İrtifa düşük (tick 262) |
| Üç panel | — | Karartma (tick 258) |
| Kapasite aşan sipariş | — | Sipariş reddedildi, hiçbir modül kurulamadı |

Altı kısıtın **hepsi bağlayıcı**: hiçbiri süs değil, hiçbirinin fazlası ödüllendirilmiyor.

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
