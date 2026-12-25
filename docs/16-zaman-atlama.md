# 16 — Zaman: tek formül, her hız (onaylandı 2026-12-25)

## 1. Kararlar

- **Tek hesap yöntemi.** Yavaş ve hızlı oyun aynı formülleri kullanır. Üretim
  tikten değil formülden çıkar; bir tık, hızın belirlediği kadar zamanın
  geçmesidir. Yavaş/hızlı sonuç sapması **sıfırdır**.
- **Gece/gündüz ortalamadır**, her hızda. Bataryanın geceye yetip yetmediği
  formülle bulunur. Ekranda gece/gündüz ve batarya yine gösterilir.
- **Önemli olayda oyun yavaşlar** (arıza, para bitti, yörünge düşüyor).
- **En yüksek hız 1 hafta/sn:** 1 yıl 52 sn, 200 yıl ~3 saat, 500 yıl ~7 saat.
- Dakika dakika hesap (`Sim.step()` içindeki üretim) geçiş bitince silinir.

## 2. Model (`core/flow.gd`)

1. **Hızlar.** Her kaynağın net hızı bir kez çıkarılır.
2. **Sıradaki olay.** Hızları değiştirecek ilk dakika formülle bulunur: depo
   dolar ya da boşalır, bakım eşiği geçilir, irtifa kuşağı ya da hedef gelir.
3. **Atla.** `miktar = başlangıç + hız × süre`; 1'e dönülür.

Eşitlik nereden gelir: miktarlar ince ölçekli tamsayıdır (yuvarlama yok); hızlar
yalnız eşiklere bakar, miktara değil; hiçbir eşik atlanmaz.
`tests/test_flow.gd` 1 haftalık tek adımla 10.080 dakikalık adımı karşılaştırır
(dakikalık koşuda hızlar her dakika baştan hesaplanır).

Kurallar:

| Durum | Hız |
|---|---|
| Depo dolu | Üretim tüketim kadar kısılır; atılabilen fazlalık uzaya gider |
| Depo boş | Tüketim gelen kadar; önce ekip, sonra iticiler, sonra modül sırası |
| Güç ya da ısı yetmiyor | Modül sırasıyla (önce kurulan önce alır), artan isteyene |
| Batarya geceye yetmiyor | Gece taşınabilen + gündüz üretilebilen kadar |
| Yakıt deposu dolu (Yakıt Ünitesi) | Boş kalan süre yalnız oksijene |
| İki süreç aynı kıt kaynağı itip çekiyor | İki durumun net hızı sıfırlayan karışımı |
| İrtifa | Hedefte itki = sürüklenme; uçarken 1 km'lik kuşaklarda sabit sürüklenme |

"Dolu" ve "boş", eşiğe bir dakikalık akıştan az kalmasıdır; depo bu yüzden
kapasitenin bir tutam altında durur, kütle kaybolmaz.

### Olaylar (`core/timeline.gd`, `core/post.gd`)

`Post` tek istasyonun işlerini, `Timeline` kasayı, bilimi ve gemileri taşır;
bütün istasyonlar aynı olay takviminde ilerler. Kuralları kopyalamaz: kararları `Sim`'in kendi işlevleri verir.

| Sürekli (hız × süre) | Kararın verildiği dakika |
|---|---|
| İnşaat ve bakım işi | İşin bittiği dakika |
| Araştırma, enstitü bütçesi, tarama | Puanın dolduğu dakika |
| Kasa, borç ve faiz birikimi | Gün başı (maaş, faiz) |
| İskelede bekleyen kargo (tüketim kadar iner) | Varış, yanaşma, boşalma |
| Stok | Alış çizgisi, kritik çizgi, tam kapsüle yer, satışa değecek miktar |

Stok çizgileri yalnız karar anında çizilir; iki karar arasında oynamaz. Yoksa
saatte bir eriyen pazar, sonucu adım boyuna bağlardı. Çizgiye takılmayan alım ve
satışlara gün başında da bakılır.

**Gemiler** varışta, yeşil pencere açılınca, yakıt gelince ve bekledikleri stok
çizgisi geçilince ele alınır. Bekleyen gemi yükü deponun %5'lik parçalarıyla
indirir; o sırada açılan yer üretime değil gemiye gider. Boştaki taşıyıcıya 6
saatte, takvime bağlı yakıt bekleyene saatte bir bakılır.

`tests/test_timeline.gd` hepsi birlikteyken tek adım, dakikalık adım, düzensiz
adım ve oyuncu emirli koşuyu birebir karşılaştırır.

## 3. Ölçüm

`tools/flow_report.gd`, 30 gün, geliştirme bilgisayarı, başsız:

| Üs | Formül | Dakika dakika |
|---|---|---|
| Normal başlangıç, 11 modül | 1 ms (15 hesap) | 9,7 sn |
| Asteroit madeni, 41 modül | 26 ms (20 hesap) | 35 sn |
| 61 modül, yakıtı bitip düşen | 100 ms (210 hesap) | 52 sn |

Bugünkü oyunla fark (geçişte bir kez görülür): çoğu depoda birkaç yüzde. Büyük
farkın iki yeri var. Az güçte üretim artar, çünkü yarım kalan çevrim beklemez.
Çevrimi depoya sığmayan üretim (kontrol modülünün 5.000'lik yakıt deposuna
7.000'lik çevrim) bugün hiç başlamaz, formülde tüketildiği kadar sürer.

**Olaylarla birlikte** (27 modül, sürekli su alıp yakıt satan üs): 30 gün
0,8 sn, yani 1 hafta ~0,2 sn (günde ~30 karar, ~20 hesap). Süreyi alıcı ve su kapsülü
seferleri belirler. Saniyede 1 hafta bilgisayarda döner, telefonda sınırda
olabilir; 4. aşamada ölçülür.

Bu üste yakıt satışı bugünkünden ~%15 düşük: bugün gecenin bir kısmı karartmada
geçer ve o sırada ödenmeyen taban yük üretime kalır. Formülde karartma olmaz.

## 4. Aşamalar

1. **Tek istasyon** (güç, ısı, üretim, depo, ekip yaşam desteği, aşınma,
   irtifa) ve eşitlik testi. **Bitti; oyun henüz kullanmıyor.**
2. **Olaylar.** İnşaat, bakım işi, araştırma, tarama, sipariş, alıcı, maaş, faiz.
   **Bitti; oyun henüz kullanmıyor.** Kesirler kayda girmiyor,
   4. aşamada eklenecek.
3. **Asteroit istasyonları ve gemiler.** Regolit tenörü yalnız gemi gelince
   değişir. **Bitti; oyun henüz kullanmıyor.** Şafak + 2 maden + 3 gemi: 1 hafta
   ~0,8 sn (günde ~70 karar). 4. aşamada hızlandırılmalı.
4. **Oyuna bağlama.** Formül `Sim`'in yerine geçer, dakika hesabı silinir; yeni
   hızlar, yavaşlama, "sıradaki olaya atla" düğmesi. Telefonda hız ölçülür.
5. **Süreleri uzatma.** Araştırma, inşaat ve yolculuk 200–500 yıla göre.

4'e kadar oyuncu bir fark görmez.

## 5. Riskler

- **Olay sayısı.** Filo ve sipariş büyüyünce haftada binlerce olay olabilir;
  o zaman hat başına ortalama akışa geçilir (yine her hızda aynı).
- **Geçiş sırasında kural iki yerde.** 4. aşama bitene kadar üretim kuralı
  değişirse ikisi de değişmeli.
