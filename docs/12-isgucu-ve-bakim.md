# İşgücü ve Bakım: İnsan, Robot, Kurulum

> Tarih: 2026-12-07. Ön koşul: `00-konsept.md` §7 (işgücü), `01-cerceve-kararlari.md` §4
> (iki işletme maliyeti profili, mikro-yönetim yok), `06`/`07` (otonomi araştırmaları),
> `11-gemi-lojistik-feni.md`. Yol haritasında docs/05 "İnsan yolu" maddesinin yerini alır
> ve gemi tasarımcısından **önce** gelir.

Bugün oyunda bakım yok, insan yok; bir modül dakikalar içinde kurulur. Bu belge
insanın oyundaki **iki işini** tanımlar: **bakım** ve **kurulum**.

---

## 1. Kararlar (2026-12-07)

| # | Konu | Karar |
|---|---|---|
| W1 | İnsanın işi | İnsan iki yerde gerekir: **bakım** ve **üs kurulumu**. Ar-Ge katkısı bilim ağacıyla gelir. |
| W2 | Kurulum | Robotlar üs kurabilir ama **çok yavaş**; insan kurulumu hızlandırır. **Büyük modüller** insansız çok uzun sürer. |
| W3 | Bakım | Her modül belli aralıkla bakım ister. **Bakım robotları** basit bakımı otomatik yapar; büyük modüller çok bakım ister ve onlarda insan büyük avantajdır. |
| W4 | Eğri | **Oyun ortası insan ister**, oyun sonu **yüksek zekâlı robotlar** (otonomi araştırması) insanı gereksiz kılar: "insanları kapı dışarı et" = tam otonom zafer (docs/05 D5b). |
| W5 | Gecikme | Deterministik: süre dolunca **bakım gerekli**; bir aralık daha geçerse **verim yarıya** iner; bir aralık daha geçerse **arıza**, modül durur ve onarım bakımdan pahalıdır. Oyuncu ne olacağını önceden görür. |
| W6 | Başlangıç | Şafak **yalnızca robotla** başlar. Yaşam birimi pahalı ama **erken** kurulabilir: insan getirmek oyuncunun ilk büyük kararlarından biri. |
| W7 | İnsan bedeli | Kişi başı **O₂ + su** tüketir, yaşam birimi **güç ve ısı** yükü getirir, maaş + Dünya rotasyonu **günlük kredi** olarak düşer. Asteroitte ayrıca **radyasyon sığınağı** şart. |
| W8 | Sıra | Yol haritasında **en başa**: işgücü ve bakım → gemi tasarımcısı → lojistik → Fe-Ni (docs/11). |

## 2. Model (taslak; sayılar ölçümle ayarlanır)

### 2.1 İş

Kurulum da bakım da **iş** ister (iş-saat). Her istasyonun bir **iş havuzu** vardır:
işçiler modüllere tek tek atanmaz (docs/01 §4: mikro-yönetim yok). Havuz her tick
önce **bakıma**, kalanı **kuruluma** gider. İstasyon başına tek anahtar: "kurulum öncelikli".

Her işin bir **zorluğu** vardır: **basit** ya da **karmaşık**.

| İşçi | Nereden | Basit iş | Karmaşık iş | Bedeli |
|---|---|---|---|---|
| Bakım robotu | Küçük modül; başta kontrol modülünde birkaç tane | tam hız | **çok yavaş** (≈ 1/5) | güç |
| İnsan | Yaşam birimi (kapasite) + ECLSS | hızlı (robotun birkaç katı) | hızlı | O₂, su, güç, ısı, günlük kredi |
| Yüksek zekâlı robot | Oyun sonu, otonomi araştırması | tam hız | tam hız | güç (insandan çok ucuz) |

Bilim ağacı gelene kadar yüksek zekâlı robot yoktur; yerine ileride bir tarih ya da
yatırım koşulu konabilir.

### 2.2 Modül değerleri

`modules.json`'a eklenir; `build_ticks` yerini kurulum işine bırakır:

| Alan | Anlamı |
|---|---|
| `build_work` | Kurulum işi (iş-saat) |
| `work_tier` | `basit` ya da `karmasik` (kurulum ve bakım için ortak) |
| `maint_interval` | Bakım aralığı (gün) |
| `maint_work` | Bir bakımın işi (iş-saat) |

İlk ayrım: kafes, kanat, küçük modüller ve depolar **basit**; süreç tesisleri (elektroliz,
yakıt ünitesi, rafineri, metan ünitesi, kompozit atölyesi, gelecekteki fırın), basınçlı
modüller, iskele ve kızak **karmaşık**. Büyük/karmaşık modülün hem kurulum işi hem bakım
işi büyüktür: robotla kurulumu günler, insanla saatler sürer.

### 2.3 Aşınma ve arıza (W5)

- Modül çalıştıkça aşınma sayacı ilerler. `maint_interval` dolunca **bakım gerekli**.
- Bir aralık daha bakımsız geçerse **verim %50** (süreç çevrimi iki kat uzar, güç ve
  depo modülleri yarı kapasite).
- Bir aralık daha geçerse **arıza**: modül durur (yeni durma nedeni). Onarım işi bakımın
  birkaç katıdır.
- Bakım bitince sayaç sıfırlanır. Her şey deterministiktir; rastgele arıza yok.

### 2.4 İnsan

- **Yaşam birimi** (basınçlı) kişi kapasitesi verir; **ECLSS** O₂ ve suyu kısmen geri kazanır.
- Kişi başı günlük O₂ ve su tüketimi istasyonun deposundan düşer; yoksa insanlar
  çalışmaz (ve tahliye edilir — ayrıntı uygulamada).
- İnsan Dünya'dan gelir (sipariş, Dünya kargosu gibi); günlük kredi gideri maaş + rotasyondur.
- **Asteroitte** insan için ayrıca **radyasyon sığınağı** gerekir (manyetosfer dışı);
  oraya mürettebat, gemi tasarımcısındaki **yaşam bölmeli** bir gemiyle gider (docs/11).

### 2.5 Kızak ve gemiler

Kızakta gemi inşası da aynı iş havuzundan beslenir: insansız üs gemiyi yavaş kurar.
Gemi bakımı ilk sürümde yok.

### 2.6 Arayüz

- Modül incelemesinde bakım çubuğu ve durum (bakım gerekli / verim düşük / arıza).
- İstasyon panelinde iş havuzu: günlük iş kapasitesi ↔ bakım talebi ↔ kurulum kuyruğu.
  "Bakım yükü %120: robotlar yetişmiyor" gibi uyarı; ileride danışman (docs/11 F9) önerir.

## 3. Etkiler

- **Denge baştan ölçülür:** kurulum dakikalardan saatlere/günlere çıkar; `tools/`
  raporları ve testler bu adımla birlikte güncellenir.
- **Bilim ağacı:** docs/07'deki `rob_vision` ("kazıcı insansız çalışır") bu modelle
  çelişir; otonomi araştırmaları **yüksek zekâlı robot** ve karmaşık iş hızı olarak
  yeniden yazılacak.
- **Zafer** (D5b): tam otonom üretim = insansız çalışan, bakımını kendi yapan üretim zinciri.
