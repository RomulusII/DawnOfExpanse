# 16 — Zaman: tek formül, her hız (onaylandı 2026-12-25)

## 1. Kararlar

- **Tek hesap yöntemi.** Yavaş ve hızlı oyun aynı formülleri kullanır. Üretim
  tikten değil formülden çıkar; bir tık, hızın belirlediği kadar zamanın
  geçmesidir. Yavaş/hızlı sonuç sapması **sıfırdır**.
- **Gece/gündüz ortalamadır**, her hızda. Bataryanın geceye yetip yetmediği
  formülle bulunur. Ekranda gece/gündüz ve batarya yine gösterilir.
- **Önemli olayda oyun yavaşlar** (arıza, para bitti, yörünge düşüyor).
- **En yüksek hız 1 hafta/sn:** 1 yıl 52 sn, 200 yıl ~3 saat, 500 yıl ~7 saat.
- Dakika dakika hesap **silindi** (4. aşama). `Sim.advance(dakika)` tek yoldur;
  `Sim.step()` yalnız testler ve araçlar içindir (durum elle değişebilir).

## 2. Model (`core/flow.gd`)

1. **Hızlar.** Her kaynağın net hızı bir kez çıkarılır.
2. **Sıradaki olay.** Hızları değiştirecek ilk dakika formülle bulunur: depo
   dolar ya da boşalır, irtifa kuşağı ya da hedef gelir.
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
| İnşaat işi | İşin bittiği dakika |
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

Boştaki taşıyıcı limanda değil park yerinde bekler (docs/11 G9), yani stok
çizgisi beklemez: istasyonun her kararında değil yalnız 6 saatte bir sorulur.
Limanda kalsaydı her stok değişiminde bütün yük planı yeniden hesaplanırdı
(oyuncu kaydında günlük hesabın yarıdan fazlası; 2026-12-27'de ölçüldü).
`transfer_plan` verecek malı ya da yeri olmayan kaynağı kurallara bakmadan atlar.

`tests/test_timeline.gd` hepsi birlikteyken tek adım, dakikalık adım, düzensiz
adım ve oyuncu emirli koşuyu birebir karşılaştırır.

### Oyuna bağlantı

- `Sim._line` çizelgeyi tutar; oyuncu emri (`apply_action`) onu işaretler, fark
  sonraki dakikada alınır (`Timeline.absorb`).
- Kayda `line` adıyla kesirler ve bekleyen çizgiler girer: yüklenen koşu hiç
  durmamış koşuyla birebir aynı sürer (`test_timeline`, "kayit").
- Göstergeleri `Flow.show()` doldurur: modül hızı (`pace`, binde), durma nedeni,
  güç, ısı, itki. Gece/gündüz ve batarya yörünge konumuna göre çizilir.
- **Kare bütçesi** (`SIM_BUDGET_USEC`): cihaz yetişemezse oyun saati yavaşlar,
  sonuç değişmez.
- **Yavaşlama:** arıza, kasa eksiye düştü, kredi doldu, irtifa düşüyor, ekip
  susuz/oksijensiz → hız 48×'e iner. Aynı uyarı 5 gün sönük kalmadan yeniden
  yavaşlatmaz.
- **Sıradaki olay:** biten inşaat ya da araştırma, gemi varışı, yeni asteroit,
  çözülen anomali ya da bir uyarıya kadar ileri sarar (en çok 60 gün).

## 3. Ölçüm

`tools/time_report.gd`, geliştirme bilgisayarı, başsız, bir oyun haftası:

| Üs | Süre |
|---|---|
| Başlangıç üsleri | 4–20 ms |
| 27 modül, sürekli alım satım | ~150 ms |
| 130+ modül, sürekli alım satım | ~360 ms (önce ~880) |
| 27 modül + 2 maden + 3 gemi | ~360 ms |

**Telefonda** (build 239, 121–139 modül): 1 hafta/sn seçiliyken 0,3–0,6 gün/sn,
7–19 kare/sn. Bunun üzerine art arda aynı modüller tek süreç sayıldı
(`Proc.mods`; sırayla dağıtımla aynı sonuç), aşınma toplu yazıldı, yalnız
sipariş ve stok değişen kararda modüllere bakılmaz oldu. Kare bütçesi olay
süresini ölçerek kaç olay işleneceğini seçer. Yeni ölçüm bekleniyor.

Build 244'te telefonda 0,1–0,45 gün/sn ölçüldü (170 modül, 1 maden, 3 gemi): bir
oyun günü ~1 sn işlemci, kare başına 14 ms bütçe karenin dörtte biri. Bunun
üzerine nakliye seyreltildi (docs/11 §4.0) ve tekrarlanan taramalar azaltıldı
(`Sim._mods_of`, `_first_tasks`); 166 modül + 1 maden + 2 gemilik test üssünün
günü bilgisayarda 97 → 46 ms.

Dakika dakika hesapta 11 modüllük üssün haftası ~2,3 sn idi. Telefondaki süre
telemetriden okunur (`speed` ve kare başına `sim` süresi).

## 4. Aşamalar

1. **Tek istasyon** (güç, ısı, üretim, depo, ekip yaşam desteği, aşınma,
   irtifa) ve eşitlik testi. **Bitti.**
2. **Olaylar.** İnşaat, araştırma, tarama, sipariş, alıcı, maaş, faiz.
   **Bitti.**
3. **Asteroit istasyonları ve gemiler.** Regolit tenörü yalnız gemi gelince
   değişir. **Bitti.**
4. **Oyuna bağlama.** Formül `Sim`'in yerine geçti, dakika hesabı silindi; yeni
   hızlar (6 saat, 1 gün, 1 hafta / sn), yavaşlama, "sıradaki olay". **Bitti;**
   telefonda büyük üs hedefin gerisinde. Küçük kapsül seferleri
   yük gemisiyle birleşti (docs/11 §4.0).
5. **Süreleri uzatma.** Araştırma, inşaat ve yolculuk 200–500 yıla göre.


## 5. Riskler

- **Olay sayısı.** Filo ve sipariş büyüyünce haftada binlerce olay olabilir;
  o zaman hat başına ortalama akışa geçilir (yine her hızda aynı).
