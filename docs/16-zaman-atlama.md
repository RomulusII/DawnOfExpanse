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

## 4. Aşamalar

1. **Tek istasyon** (güç, ısı, üretim, depo, ekip yaşam desteği, aşınma,
   irtifa) ve eşitlik testi. **Bitti; oyun henüz kullanmıyor.**
2. **Olaylar.** İnşaat, bakım işi, araştırma, tarama, sipariş, alıcı, maaş, faiz.
3. **Asteroit istasyonları ve gemiler.** Regolit tenörü yalnız gemi gelince
   değişir. Tankerin liman beklemesi de burada.
4. **Oyuna bağlama.** Formül `Sim`'in yerine geçer, dakika hesabı silinir; yeni
   hızlar, yavaşlama, "sıradaki olaya atla" düğmesi. Telefonda hız ölçülür.
5. **Süreleri uzatma.** Araştırma, inşaat ve yolculuk 200–500 yıla göre.

4'e kadar oyuncu bir fark görmez.

## 5. Riskler

- **Olay sayısı.** Filo ve sipariş büyüyünce haftada binlerce olay olabilir;
  o zaman hat başına ortalama akışa geçilir (yine her hızda aynı).
- **Geçiş sırasında kural iki yerde.** 4. aşama bitene kadar üretim kuralı
  değişirse ikisi de değişmeli.
