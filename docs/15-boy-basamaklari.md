# 15 — Boy basamakları (Büyük, Dev, Devasa)

Oyun sonunun astronomik ölçeğine milyonlarca küçük modülle ulaşılamaz. Modüllerin
büyük boyları bilimle açılır.

## 1. Kurallar

- **S1** Boylar veriden türetilir: `modules.json` içinde bir modülün `"sizes"`
  alanı onu bir aileye bağlar. `size_tiers.families` her basamağın kapladığı
  kareyi (`size`) ve kilidini açan bilim düğümünü (`research`) verir. Yükleyici
  `<id>_2`, `<id>_3`, `<id>_4` modüllerini üretir. Adları "Büyük", "Dev" ve
  "Devasa"dır.
- **S2** Her basamakta:
  - kapasite ×10 (depo, güç, ısı, süreç girdi ve çıktısı, kredi, ekip ve robot yeri);
  - bedel, kütle, kurulum işi ve bakım işi ×7;
  - sürüklenme alanı kaplanan alanla (size²) büyür;
  - çevrim süresi ve bakım aralığı aynı kalır.
- **S3** Basamakların kapladığı alan: 1×1, 2×2, 3×3, 5×5. Kazıcı 4×4'ten
  başlar ve 6×6, 8×8 olur. Büyük boy **çok hücrelidir**: alanın her hücresi
  modülündür. Alan boşsa ve bir kenarı üsse değiyorsa konur (basınçlıysa
  basınçlı gövdeye). Alanın çevresindeki her hücreye modül bağlanabilir;
  tüneller kenar hücrelerinin hizasından girer. Kazıcının alanı ise kazı
  sahasıdır: tek komşuyla uca konur, alana modül konamaz.
- **S4** Bir basamağın kilidi kendi bilim düğümüdür; ayrıca tabanının kilitleri
  (lisans, kilometre taşı) büyük boyda da geçerlidir. Bir alt basamağın
  kurulmuş olması **aranmaz** (Akin, 2026-12-29: "Büyük versiyonu kurmak için
  küçük versiyondan modül kurulu olma şartını kaldıralım. Bu çok kafa
  karıştırıcı ve gereksiz."). Önceki kural: bilim düğümü + bir alt basamağın
  bir kez kurulmuş olması.
- **S5** Büyük boy, tabanının bilim etkilerini alır. Örneğin elektroliz verimi
  Dev elektrolizörü de etkiler.
- **S6** "Küçükleri sök": bir büyük modül kurulunca istasyondaki aynı ailenin
  küçük boyları sökülür ve bedelleri iade edilir. Üssü tutan küçüğün yerinde
  dolgu parça kalır (2026-12-29, docs/08 §4). Kurulu büyük modülde düğme sökümü hemen yapar. Kurulmamış büyük
  modülde açılıp kapanan bir işarettir ve söküm modül bitince yapılır.
  Bütün türlerin küçükleri bir kerede, "Yeniden düzenle"deki kutuyla da
  sökülebilir (docs/08 §9 madde 8); orada dolgu parça kalmaz, çünkü üs zaten
  baştan dizilir.
- **S8** Tasarım menüsü (Akin, 2026-12-29): "bir checkbox olsun: sadece en
  büyük modüller. Bu seçili ise (default seçili) üstte modül buttonları
  görünmesin, kurulabilen en büyük modül listelensin, yanında büyüklüğü de
  yazılsın. Büyük versiyonu olan modülün daha küçüğü listelenmesin, tek bilim
  ile kilitli olan modül listelenmeye devam etsin, bu büyük versiyonlar için
  de geçerli."
  - Kutu **"Sadece en büyük modüller"** grup menüsünün başındadır, işaretli
    gelir, bütün gruplarda aynı ayardır ve kalıcıdır (`ayarlar.cfg`,
    `tasarim/en_buyukler`). Yalnız grupta birden çok boy göründüğünde çıkar
    (boy sekmelerinin göründüğü durum); oyunun başında menü eskisi gibidir.
  - İşaretliyken boy sekmeleri yoktur. Her türün kilidi açık **en büyük**
    boyu listelenir, adının yanında boyu yazar ("Ambar  Büyük"); daha küçük
    boyları listelenmez. Onun üstündeki, tek araştırmayla açılan boy bilim
    renginde ve şişe işaretiyle listede kalır; dokununca bugünkü gibi
    araştırmayı sıraya almayı sorar (Ambar Büyük açık, Dev tek bilim uzakta:
    ikisi de listede). Büyük boyu açılmamış türün yanında "Küçük" yazar.
  - Listeden çıkan bir küçük boy seçiliyse seçim türün listelenen boyuna geçer
    (menüde olmayan bir modül elde kalmaz). Bilgi sayfalarındaki "+" türün
    listelenen satırını işaretler.
  - İşaretsizken eskisi gibi: boy sekmeleri, her sekmede o boyun modülleri.
    Küçük boy kurmak isteyen kutuyu kaldırır.
- **S7** Basamak sayıları:

  | Tür | Basamak |
  |---|---|
  | Depo ve tank | 4 |
  | Üretici, arıtma, kazıcı, radyatör, batarya, yaşam, robot istasyonu, itici | 3 |
  | Güneş paneli | 2 |

  Güneş panelinin üçüncü basamağı ayrı bir üretim biçimidir: Dyson sürüsü,
  sonra eklenecek.

## 2. Bilim ağacı

| Düğüm | Açtığı basamaklar | Gerçek dünyadaki engel |
|---|---|---|
| Modüler kafes montajı (rob, T2) | Büyük: depo, üretim, robot istasyonu, itici | Fırlatıcının çapı; uzayda kiriş birleştirme |
| Kompozit basınç kabı (mal, T2) | Büyük tank | Tank kütlesi |
| Şişirilebilir gövde (mal, T2) | Büyük yaşam birimi, Büyük elektronik fabrikası | Basınçlı hacmin fırlatıcıyla sınırlı olması |
| İnce film güneş hücresi (enj, T2) | Büyük güneş paneli | Panelin metrekare başına kütlesi |
| Sabitleme ve kapalı kazı (mad, T2) | Büyük kazıcı | Sıfır çekimde tepki ve toz |
| Kaynamalı soğutma (mevcut) | Büyük radyatör | Radyatör alanı |
| Güç dağıtımı (mevcut) | Büyük batarya | Uzun hatlarda kayıp |
| Otonom montaj sürüsü (rob, T3) | Dev: depo, robot istasyonu, itici, kazıcı (8×8) | İnsan onayı ve çakışma |
| Süreç yoğunlaştırma (kim, T3) | Dev üretim ve arıtma | Büyük ölçekte ısı ve kütle aktarımı |
| Sıfır buharlaşmalı depo (isi, T3) | Dev tank | Kriyojenik kaynama |
| Damlacık radyatör (isi, T3) | Dev radyatör | Panel kütlesi |
| Süperiletken güç hattı (enj, T3) | Dev batarya | Akım kaybı |
| Regolit zırh (yas, T3) | Dev yaşam birimi | Radyasyon kalkanının kütlesi |
| Yerinde kiriş üretimi (mal, T4) | Devasa depo ve tank (5×5) | İskeleti Dünya'dan taşımak |

## 3. Açık konular

- Gemiler de ölçekle büyüyecek (tanker ve kargo kapasitesi).
- Alıcı gemi ve fiyatlar büyük üretimi kaldıracak biçimde ölçeklenmeli.
- Büyük boyların her biri için ayrı model. Şimdilik tabanın modeli alana
  ölçeklenir.
