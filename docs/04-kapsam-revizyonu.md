# Kapsam Revizyonu — Kısa Koşudan Uzun Kampanyaya

> Ön koşul: `01-cerceve-kararlari.md`, `03-safak-istasyonu.md`
> Durum: **K3 ve K4 kararlarını değiştirir.** Gerekçesi §1'de.
> Tarih: 2026-08-30

---

## 1. Neyi Değiştiriyoruz

`01-cerceve-kararlari.md` iki kararı "kilitli" olarak işaretlemişti:

**Eski K3 —** Tasarım hedefi: mobil dikey ekran, tek elle oynanabilir, **8–15 dk oturum**.

**Eski K4 —** Her koşu bağımsız ve 8–15 dk. Koşular arası kalıcı ilerleme yok.
Derinlik içerikten değil, optimize etmekten gelir.

> **GÜNCELLENDİ — bkz. `05-proje-kararlari-ve-3d-us.md` §1.** Tam oyun ilk kez oynayan için
> 10–20 saat, optimize koşu en az ~2 saat. Fazlar sert aşama değil; üs sonuna kadar merkezde.

**Yeni K3 —** Oturum uzunluğu **birkaç saat**. Şafak İstasyonu'nu hedef seviyeye getirmek
oyunun tamamı değil, **birinci fazıdır**. Oyunu defalarca oynamış, planı kafasında olan
bir oyuncu hızlı modda yarım saatte bitirebilir; ilk kez oynayan bunu yapamaz.

**Yeni K4 —** Oyuncu tek istasyonda kalmaz. Şafak İstasyonu belli olgunluğa ulaştıktan
sonra başka istasyonlar ve madenler kurar; gelen ham kaynağı işlemek için Şafak'ı daha da
büyütür. Kapsam: **madencilik + basit lojistik ile verimli işleyen bir sistem kurmak.**
Biraz ticaret, biraz bilim, ağırlık madencilikte.

### Neden değişti

Çerçeve belgesi Factorio satırında "saatlerce süren oturum"u, ONI satırında "onlarca
saatlik kapsam"ı açıkça **almadıklarımız** sütununa yazmıştı. Ancak oyunun kendi konsept
dökümü (§3 Kaynak Katmanları, §4 Kaynak Seviyeleri, §6 Üs Fazları) altı halkalı bir
delta-v gradyanı, üç seviyeli bir kaynak zinciri ve üç fazlı bir üs gelişimi tarif
ediyor. Bu içerik 8–15 dakikaya sığmaz.

İlk dikey dilim bunu sayısal olarak gösterdi: **tek bir fazın** — su → elektroliz → yakıt —
referans çözümü 265 tick, yani 23 modül ve dört sevkiyat. Konsept dökümündeki diğer beş
halka ve iki kaynak seviyesi hâlâ dokunulmamış durumda. Kısa oturum kilidi korunsaydı
oyunun anlattığı hikâyenin çoğu asla oynanmayacaktı.

Karar: **belge oyuna değil, oyun konsepte uyduruldu.**

### Ne kaybedilmedi

- **Determinizm.** Aynı seed + aynı eylem listesi → bit-birebir aynı sonuç. Uzun koşu
  bunu zorlaştırmaz; headless çekirdek üç saatlik bir replay'i de doğrular.
- **Replay ile skor doğrulama.** `02-teknoloji-ve-mimari.md` §6 aynen geçerli.
- **Tamsayı aritmetiği ve saf çekirdek.** `core/` hâlâ motor tipi içermez.
- **Oran ve darboğaz bulmacası.** Oyunun çekirdek hazzı değişmedi, sadece daha uzun sürüyor.
- **Modül montajı (K1, docs/03).** Port tabanlı büyüme aynen kalıyor.

---

## 2. Zorunlu Sonuçlar

Bunlar tercih değil, yukarıdaki iki değişikliğin doğrudan sonucudur.

### 2.1 Zafer koşulu taşınır

> **DÜZELTİLDİ — bkz. `05-yol-haritasi.md` D5.** Perdeler arasında eşik veya kilometre
> taşı yoktur; sonraki aşama gerekli bileşen kurulunca başlar. Aşağıdaki "faz hedefleri
> zinciri" modeli geçersizdir.

Mevcut zafer koşulu — *40.000 birim/saat itki yakıtı, 90 tick kesintisiz, irtifa ≥ 390 km* —
**zafer olmaktan çıkar, 1. faz kilometre taşı olur.**

Gerçek zafer 3. seviye kaynağa bağlanır: saatte belli miktar PGM / nadir toprak, ya da
buna karşılık gelen kredi hedefi. Kesin eşik balanstan gelecek.

`01-cerceve-kararlari.md` §3.3'teki tanım biçimi korunur:
*sıfır oyuncu eylemiyle, N tick boyunca kesintisiz sürdürülen ≥ X birim/dk hedef çıktı.*
Değişen X ve N değil, **hangi kaynağın ölçüldüğü**.

**Kod etkisi:** `data/scenario.json` içindeki `victory` bloğu faz başına tanımlanmalı;
tek bir global zafer yerine **faz hedefleri zinciri** gerekir.

### 2.2 Kayıt / yükleme zorunlu hâle gelir

Birkaç saatlik oturum tek oturuşta bitmez. Şu an oyunun kaydı yok; sadece replay dışa
aktarılabiliyor.

İki seçenek var ve **replay tabanlı olan tercih edilmeli**: kayıt dosyası simülasyon
durumunun anlık görüntüsü değil, o ana kadarki **eylem listesi** olsun. Yükleme = replay'i
headless yeniden koşturmak. Determinizm bunu zaten garanti ediyor, ve böylece kayıt
formatı ile skor doğrulama formatı aynı şey olur — iki ayrı serileştirme bakımı yok.

Riski: koşu uzadıkça yükleme süresi uzar. Ölçülmeli; gerekirse periyodik anlık görüntü
(checkpoint) + aradaki eylemler biçiminde melez çözüm.

### 2.3 Mobil hedef sorgulanmalı — KISMEN KARARLAŞTI

> **docs/05:** Hedef telefonda akıcı 30+ fps 3D üs görünümü. Arayüz şimdilik dikey
> ekrana göre; yön (dikey/yatay) kararı hâlâ açık.

> **KARAR — bkz. `05-yol-haritasi.md` D1:** mobil birincil.

Eski K3 iki şey söylüyordu: oturum uzunluğu **ve** mobil dikey ekran / tek el. Bu
revizyon birincisini değiştiriyor, ama ikincisi birinciye dayanıyordu.

Birkaç saatlik, çok istasyonlu, madencilik ağırlıklı bir oyun tek elle dikey ekranda
oynanmaz. Üç yol var:

| Yol | Sonucu |
|---|---|
| Masaüstü birincil hedef olur | UI kısıtları kalkar, dokunmatik sonradan uyarlanır |
| Mobil kalır ama tablet/yatay | Dikey ekran ve tek el kısıtı düşer, dokunmatik kalır |
| Mobil dikey korunur | Çok istasyonlu katman ciddi biçimde sadeleşmek zorunda |

Bu karar verilmeden yeni UI işine girilmemeli. Mevcut arayüz dikey ekran varsayımıyla
yazıldı (`game/main.gd`: `TOUCH_HEIGHT`, tek sütun yerleşim).

### 2.4 Zaman ölçeği yeniden hesaplanmalı

Şu an 1 tick = 1 oyun-dakikası, gerçek zamanda 1x hızda 1 tick ≈ 1 saniye.
265 tick = 4,4 oyun-saati ≈ 4,5 gerçek dakika.

Birkaç saatlik oturum bu ölçekle on binlerce tick demek. Karar gerekir: tick süresi mi
büyüyecek (1 tick = 1 saat), yoksa hız çarpanları mı artacak (şu an 1x/4x)? İkincisi daha
güvenli — tick anlamını değiştirmek bütün oranları bozar.

**Kod etkisi:** `Fixed.TICKS_PER_HOUR` ve buna bağlı zafer penceresi.

> **Karar (docs/05):** tick anlamı değişmedi; hızlar duraklat / 1× / 2× / 4×
> (2 / 4 / 8 tick/sn). Daha yüksek çarpan gerekirse ayrıca ele alınır.

### 2.5 Delta-v katmanı artık zorunlu

"Başka istasyonlar ve madenler" konsept dökümü §3'teki halka tablosunun kendisidir.
Tek istasyon varsayımı düşünce delta-v bir kenar maliyeti olarak sisteme girmeli:
her hat için yakıt + gecikme. Bu, römorkör/tanker mekaniğinin gerçek evi.

### 2.6 Bugünkü denge sayıları geçici sayılmalı

`tools/balance_report.gd` çıktısındaki her sayı 265 tick'lik referans koşuya göre
ayarlandı. Uzun kampanyada bunların hepsi yeniden ölçülmeli. Özellikle:

- Römorkör görev süresi (40 tick) ve ödülü (10.000) — kısa koşuda tek görev bile bitmiyor
- Yakıt ikmal kolu marjı — ince marj ancak uzun koşuda anlam kazanır
- O2 satışı (70 kredi/çevrim) — sembolik kalması bilinçliydi, öyle kalabilir

---

## 3. Üç Perde (güncellenmiş)

> **docs/05:** Perdeler sert aşamalar değildir. Üs büyüdükçe sonraki operasyonlar kademeli
> açılır; aşağıdaki tablo içerik sırasını anlatır, kilitli sahneleri değil.

Konsept dökümü §2'deki üç perde korunuyor, süreleri değişiyor:

| Perde | İçerik | Durum |
|---|---|---|
| 1 — Bootstrap | Şafak İstasyonu: su → elektroliz → yakıt, LEO mekanikleri | **Çalışıyor** |
| 2 — Kaynak çıkarımı | Ay/NEA'ya transfer araçları, su ve Fe-Ni getirme | Sıradaki |
| 3 — Otomasyon / uç oyun | Rafineri, PGM, tam otonom operasyon = zafer | Tasarlanmadı |

Şafak İstasyonu her perdede büyümeye devam eder: 2. perdede gelen ham kaynağı işleyen
tesis, 3. perdede rafineri ve ihracat limanı olur.

---

## 4. Belge Bakımı — Güncellenmesi Gerekenler

- `01-cerceve-kararlari.md` §2 K3 ve K4: bu belgeye atıf düşülmeli ("bkz. docs/04").
- `03-safak-istasyonu.md` §3: *"Uç modülleri (panel, batarya, radyatör, tank, tahliye,
  itici) 1 portludur"* satırı **artık yanlış**. 2026-08-30'da bu modüller 2 porta çıkarıldı
  ve `linear` + `max_chain: 4` kuralı geldi: geldikleri yönün karşısına uzarlar, yana
  dallanmazlar, aynı tipten en fazla dört tanesi arka arkaya dizilir.
- `03-safak-istasyonu.md` §7 "Ölçülen Denge": batarya `battery_rate` 4.000 → 8.000 ve
  radyatör `heat_reject` 1.200 → 2.000 değişti; tablo yeniden ölçülmeli.
- `README.md` "Şu anki durum": 1. fazın **zafer** değil **kilometre taşı** olduğu
  netleşmeli.

---

## 5. Açık Sorular

> Güncel durum için bkz. `05-yol-haritasi.md` §1 ve §5; ikisi çelişirse
> `05-proje-kararlari-ve-3d-us.md` geçerlidir.

- [x] **Mobil mi masaüstü mü?** → telefon hedefi (30+ fps), yön açık — docs/05
- [ ] Zafer eşiği hangi kaynak, hangi miktar? (saatte 1M kredi? 100k PGM?)
- [x] Kayıt: saf replay mi, checkpoint melezi mi? (§2.2) → eylem listesi + durum, bkz. `05-yol-haritasi.md` §3
- [x] Hız çarpanları → duraklat / 1× / 2× / 4× — docs/05
- [ ] Leaderboard uzun koşuda ne anlama geliyor? Tek skor mu, faz başına skor mu?
- [x] Seed neyi değiştirir? → harita üretimi — docs/05
- [ ] Çok istasyon: her istasyon ayrı ızgara mı, tek ızgarada uzak bölgeler mi?
