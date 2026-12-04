# Dawn of Expanse — Çerçeve Kararları

> Bu belge `UzayMadenciligi_KonseptDokumu.md` üzerine alınan **bağlayıcı** kararları tutar.
> Konsept dökümü "ne anlatıyoruz"u, bu belge "ne inşa ediyoruz"u tanımlar.
> Tarih: 2026-08-23 · Durum: Çerçeve kilitli, teknoloji kararı bekliyor.

---

## 1. Tür Tanımı (kilitli)

**Dawn of Expanse, uzamsal bir fabrika oyunu değildir.**
Gerçek uzay kimyası ve delta-v ekonomisiyle kurulmuş, **deterministik bir tedarik zinciri
optimizasyon bulmacasıdır.**

Konsept dökümünün çekirdek prensibi ("gerçekçilik bağımlılıklarda ve oranlarda korunur,
mutlak zamanda değil") bunu zaten gerektiriyordu: oyunun konusu **akış grafiği ve oranlar**,
yerleşim/lojistik değil.

Referansların nasıl kullanıldığı:

| Referans | Ne alıyoruz | Ne almıyoruz |
|---|---|---|
| Factorio / DSP | Üretim zinciri, oran/verim baskısı, otomasyon hedefi | Bant döşeme, uzamsal yerleşim, saatlerce süren oturum |
| Offworld Trading Company | Fiyat baskısı (PGM çöküşü), süre baskısı | Tam borsa simülasyonu, çok oyunculu rekabet |
| Opus Magnum / Shapez | Çözüm kalitesinin ölçülmesi, optimize etme hazzı | Elle tasarlanmış seviye koleksiyonu |
| Oxygen Not Included | Sistem içi bağımlılık hissi (oksijen/enerji dengesi) | Derin tekil üs simülasyonu, onlarca saatlik kapsam |

---

## 2. Kilitlenen Dört Karar

### K1 — Çekirdek etkileşim: Düğüm / akış grafiği
Oyuncu tesisleri bir **düğüm grafına** yerleştirir ve aralarındaki kaynak akışlarını bağlar.
Uzamsal ızgara, alan kısıtı, bant döşeme **yoktur**.

- Düğüm = bir tesis/süreç (elektrolizör, MRE reaktörü, tanker operasyonu, depo…).
- Kenar = bir kaynak akışı (su, H₂, O₂, Fe-Ni, enerji, PGM…).
- Bulmaca = doğru süreçleri seçmek, oranları tutturmak, darboğazı bulmak.
- Delta-v bir harita değil, graf üzerinde bir **kenar maliyetidir** (yakıt + gecikme).

### K2 — Zaman akışı: Deterministik tick simülasyonu + hız kontrolü
> **DEĞİŞTİ — bkz. `05-proje-kararlari-ve-3d-us.md`.** Hızlar **duraklat / 1× / 2× / 4×**;
> duraklatmak skor saatini de durdurur. Oyundan çıkınca zaman durur (çevrimdışı ilerleme yok).
Sabit tick'li simülasyon; oyuncu **duraklat / 1x / 4x** ile kontrol eder.
Refleks gerektirmez, tur tabanlı da değildir — "kur, akışı izle, darboğazı düzelt".

### K3 — Ortam: Mobil tasarım hedefi, masaüstünde geliştirme
> **DEĞİŞTİ — bkz. `04-kapsam-revizyonu.md`.** Oturum uzunluğu 8–15 dk değil, birkaç
> saattir. Mobil dikey ekran hedefi de bu yüzden yeniden açıldı (docs/04 §2.3).
- **Tasarım hedefi:** mobil dikey ekran, tek elle oynanabilir, **8–15 dk** oturum.
- **Geliştirme/ilk çalışan sürüm:** masaüstü (hızlı iterasyon, cihaz derdi yok).
- **Yayın:** tek kod tabanından sonradan iOS/Android paketleme.
- Sonuç: UI kararları baştan dikey-ekran ve dokunmatik kısıtlarına uyar; masaüstü sadece
  geliştirme ortamıdır, ayrı bir tasarım hedefi değildir.

### K4 — Kapsam: Tek koşu speedrun + seed'ler
> **DEĞİŞTİ — bkz. `04-kapsam-revizyonu.md`.** Oyuncu tek istasyonda kalmaz; Şafak
> İstasyonu 1. fazdır, sonra başka istasyonlar ve madenler gelir.
- Her koşu bağımsız ve 8–15 dk.
- Koşular arası **kalıcı ilerleme yok** (meta tech tree yok, roguelite yok).
- Tekrar oynanabilirlik: **rastgele/haftalık seed** + liderlik tablosu.
- Derinlik içerikten değil, **optimize etmekten** gelir.

---

## 3. Kararlardan Doğan Zorunluluklar

Bunlar tercih değil, yukarıdaki kararların teknik sonucudur:

1. **Determinizm zorunlu.** Skor = süre + leaderboard olduğu için simülasyon çekirdeği
   platformlar arası bit-birebir aynı sonucu vermek zorunda.
   - Kayan nokta (float) **yasak** → tamsayı / fixed-point aritmetik.
   - RNG seed'li ve simülasyon içinden çağrılan tek bir akış olmalı.
   - Skor doğrulaması için **girdi kaydı (replay log)** tutulur; sunucu replay'i yeniden
     koşturarak skoru doğrulayabilir.

2. **Simülasyon çekirdeği UI'dan tamamen ayrık ve headless çalışabilir olmalı.**
   - Çekirdek hiçbir motor/render/UI tipine bağımlı olmaz.
   - Amaç: binlerce koşuyu otomatik simüle edip denge (balans) taraması yapabilmek.
   - Bu, projenin en büyük riskinin (denge iterasyonu) doğrudan panzehiri.

3. **Zafer koşulu ölçülebilir tanımlanmalı.**
   - Taslak tanım: *sıfır oyuncu eylemiyle, N tick boyunca kesintisiz sürdürülen
     ≥ X birim/dk hedef çıktı.*
   - X ve N balanstan gelecek; ama tanım bu biçimde sabit.

---

## 4. Kapsam Sınırları (bilinçli olarak yapmıyoruz)

- **Ay:** operasyonel katman değil, NPC tedarik seçeneği. (Konsept dökümünde zaten kararlaştı.)
- **PGM fiyat çöküşü:** hafif bir fiyat/arz eğrisi. Tam piyasa simülasyonu yok.
- **İşgücü (insan/robot):** iki ayrı yönetim sistemi değil; aynı grafın düğümleri üzerinde
  iki farklı **işletme maliyeti profili** (insan: O₂+yaşam desteği tüketir, ARGE hızlandırır;
  robot: enerji tüketir, ARGE üretmez). Mikro-yönetim şişmesine izin verilmez.
- Çok oyunculu eşzamanlı oynanış yok (leaderboard asenkron rekabettir).

---

## 5. Sıradaki Faz — Açık Kalanlar

**Teknoloji (bir sonraki karar):**
- [ ] Motor / çatı ve programlama dili
- [ ] Simülasyon çekirdeği ile UI katmanı arasındaki sınır
- [ ] Test ve balans-tarama altyapısı
- [ ] Leaderboard: v1'de yerel mi, sunuculu mu

**Tasarım (teknolojiden sonra):**
- [ ] Zafer eşiği X ve N değerleri
- [x] Seed'in neyi değiştirdiği → **harita üretimi** (aynı seed = aynı harita), bkz. docs/05
- [ ] Tick süresi ve oyun-içi zaman ölçeği (1 tick = kaç saniye oyun zamanı)
- [ ] İlk dikey dilim için hangi süreçler (muhtemelen: su → elektroliz → yakıt → Fe-Ni)
