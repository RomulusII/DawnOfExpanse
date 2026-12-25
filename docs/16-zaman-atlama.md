# 16 — Zaman atlama (plan, 2026-12-25; henüz onaylanmadı, kod yok)

## 1. Neden

Oyun 200–500 oyun yılı sürecek. Bugün `Sim.step()` her oyun dakikasını tek tek
işler; en yüksek hız 768× = saniyede 128 dakika.

| Süre | Dakika | 768× ile gerçek süre |
|---|---|---|
| 1 yıl | 525.600 | ~1,1 saat |
| 200 yıl | 105 milyon | ~9,5 gün |
| 500 yıl | 263 milyon | ~24 gün |

Ölçüm (geliştirme bilgisayarı, başsız): 2 modülle 0,16 ms/dakika, yapay
eklenmiş 62 modülle 2,3 ms/dakika. 62 modülle bir yılın hesabı ~20 dakika eder:
hızı artırmak yetmez, dakika başına hesaptan çıkmak gerekir.

**İlke:** 1 dakika ya da 1000 dakika geçmesi yalnız çarpanı değiştirir. Maliyet
geçen süreyle değil, **olay sayısıyla** büyür.

## 2. Model: akış + olay

1. **Akış hesabı.** İstasyon için saatlik hızlar bir kez çıkarılır: her kaynağın
   net artışı, para, puan, tarama, yakıt, aşınma. Bir hesap kabaca bir dakikalık
   adım kadar tutar.
2. **Sıradaki olay.** Hızlar sabitken ilk ne değişir: depo dolar ya da boşalır,
   modül ya da araştırma biter, gemi ya da sipariş varır, ay başı, ekip gelir.
3. **Atla.** Bütün miktarlar `hız × süre` ile ilerler; olay işlenir; 1'e dönülür.

Tekrarlayan küçük şeyler olay sayılmaz, ortalamaya girer:

| Bugün | Atlamada |
|---|---|
| Gece/gündüz (90 dk) | Güneş payı 55/90; batarya geceye yetmiyorsa eksik kısım kadar üretim düşer |
| Üretim çevrimi (10 dk) | Sürekli hız |
| Ekibin saatlik O₂/su tüketimi, günlük maaş ve faiz | Sürekli hız |
| İtici ve sürüklenme | Yakıt akışı; yakıt biterse düşüş olay olur |
| Bakım (modül başına 10 günde bir) | İş gücünün bakıma giden payı; yetmezse gecikme ve arıza olay olur |
| Alıcı, otomatik sipariş | Ortalama akış ve ortalama fiyat |
| Gemi seferleri | Önce tek tek olay; filo büyüyünce hat başına ortalama akış |

İş gücü kuralı (docs/05, tek çubuk) buna uygundur: paylar yalnız olayda değişir.

## 3. İki kip

- **Dakika kipi (bugünkü kod):** düşük hızlar, animasyonlar. Doğruluğun ölçüsü.
- **Atlama kipi:** yüksek hızlar.

Geçişte yarım kalan çevrimler korunur. Aynı başlangıç ve aynı eylemler atlama
kipinde de hep aynı sonucu verir (tamsayı, küsurat biriktirilir). İki kipin
sonucu birebir aynı olmaz; hedef 30 günde stok ve parada en çok %2 fark.

## 4. Aşamalar

1. **Ölçü.** Aynı üssü iki kipte koşturup farkı ve süreyi yazan araç; örnek
   üsler: küçük, dolu, asteroitli, borçlu, yakıtı biten.
2. **Tek istasyon akışı.** Enerji, ısı, üretim, depo sınırları, ekip, itici.
   Yalnız testte çalışır, oyunda görünmez.
3. **Olaylar.** İnşaat, bakım, araştırma, tarama, sipariş, alıcı, maaş, faiz.
4. **Asteroit istasyonları ve gemiler.**
5. **Oyuna bağlama.** Yeni hızlar: 1 gün/sn, 1 ay/sn, 1 yıl/sn. Önemli olayda
   yavaşlama, "sıradaki olaya atla" düğmesi.
6. **Süreleri uzatma.** Araştırma, inşaat ve yolculuk süreleri 200–500 yıla göre
   yeniden dengelenir.

Her aşama ayrı yayınlanır; 5'e kadar oyuncu bir fark görmez.

## 5. Riskler

- **En zor kısım kısıtlı durum:** enerji, ısı ya da girdi yetmeyince kimin
  çalışacağı bugün modül sırasıyla belirleniyor; akış hesabı aynı sırayı izler.
- **Titreşim:** depo dolu/boş sınırında çok sık olay. Sınırdaki kaynak "gelen
  kadar çıkar" sayılır.
- **Kural iki yerde:** her yeni mekanik iki kipte de yazılmalı; 1. aşamadaki araç
  farkı yakalar. Bu yüzden yeni içerikten önce yapılmalı.

## 6. Karar bekleyenler (öneriyle)

1. Yüksek hızda %2'ye kadar sapma kabul mü? **Öneri: evet.**
2. Önemli olayda (arıza, para bitti, yörünge düşüyor, araştırma sırası boş) oyun
   kendiliğinden yavaşlasın mı? **Öneri: evet, ayarlardan kapatılabilir.**
3. En yüksek hız? **Öneri: 1 yıl/sn** (200 yıl kesintisiz ~3,5 dakika).
