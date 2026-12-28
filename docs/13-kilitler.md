# Kilitler: Modüller Sırayla Açılır

> Tarih: 2026-12-09. Durum: **uygulandı.** Ön koşul: `05-yol-haritasi.md` B5
> (`requires_anywhere`), `07-bilim-agaci.md` (taslak), `10-nea-asteroit.md`,
> `12-isgucu-ve-bakim.md`.

Oyunun başında her modül kurulabiliyordu: regolit yokken rafineri, karbon yokken
metan ünitesi. Oyuncu neyin ne işe yaradığını çözmeden paleti dolu buluyordu. Bu
belge modüllerin hangi sırayla açıldığını tanımlar.

---

## 1. Kararlar (2026-12-09)

| # | Konu | Karar |
|---|---|---|
| K1 | Başlangıç | Yalnızca su → elektroliz → yakıt zinciri ve onu ayakta tutan modüller açık. Robot istasyonu ve yaşam birimi de açık (docs/12 W6). |
| K2 | Kızak | Dünya'dan **gemi inşa lisansı** satın alınınca açılır (kredi). |
| K3 | Montaj tezgâhı + römorkör | Kızakla birlikte, aynı lisansla açılır: sanayi kademesi. |
| K4 | Sonraki adımlar | **Kilometre taşı**: "X bir kez kurulunca Y açılır". Kalıcıdır; X sökülse de Y açık kalır. |
| K5 | Palet | Kilidi **tek adımda** açılabilecek modül soluk görünür; daha uzaktakiler gizli. |
| K6 | Bilim | Şimdilik kilometre taşları; bilim ağacı gelince bazı kilitler araştırma koşuluna döner. Veri alanı aynı kalır. |

## 2. Açılma zinciri

| Aşama | Koşul | Açılır |
|---|---|---|
| 0 | Başlangıç | Kontrol, dok, omurga, depo, güneş paneli, batarya, radyatör, su/gaz/kriyo tankı, elektroliz, yakıt tesisi, O₂ tahliyesi ve satışı, itici, yakıt ikmal kolu, robot istasyonu, yaşam birimi; iş gemisi kontratı |
| 1 | Gemi inşa lisansı (30.000 ₢) | Kızak, montaj tezgâhı, römorkör |
| 2 | Bir kızak kurulunca | Çekirdek gemisi |
| 3 | İlk asteroit istasyonu kurulunca | Kazıcı, regolit silosu, sığınak, büyük su tankı, tanker |
| 4 | Bir kazıcı kurulunca | Rafineri |
| 5 | Bir rafineri kurulunca | Karbon silosu, metan ünitesi, kompozit atölyesi, karbon satışı |
| 6 | Bir metan ünitesi kurulunca | Metaloks tankı, tankerin Metan sürümü (docs/11 G14) |

Fe-Ni (docs/11 adım 3) bu zincire "ilk asteroit istasyonundan sonra" halkasıyla
eklenir.

## 3. Model

- **Veri:** modülde ve gemide `requires_license` (lisans id) ve `requires_anywhere`
  (kilometre taşı modülü). Lisanslar `scenario.json` → `licenses` (ad, açıklama,
  bedel).
- **Durum** (yalnızca dünyada, Şafak): `licenses` (alınan lisanslar) ve
  `ever_built` (en az bir kez kurulmuş modül tipleri). İlk asteroit istasyonu
  kuruluşta maden çekirdeğini getirir; kilometre taşı odur.
- **Liste kurulum anında yazılır, sorgu modül listesini taramaz (2026-12-28).**
  Bir modülü kurulu duruma geçiren her yer (başlangıç düzeni, işsiz modülün
  malzemesinin tamamlanması, inşaatın bitmesi) tipini o anda dünyanın listesine
  yazar (`Sim._mark_built`); asteroit istasyonu da dünyanın listesine yazar.
  `has_built_anywhere` yalnız bu listeye bakar: arayüz bu soruyu her karede,
  modül başına birkaç kez sorar ve eskiden "kurulmamış" yanıtı için bütün
  istasyonların bütün modülleri taranıyordu. Kayıt yüklenirken liste bir kez
  tamamlanır (eski ya da elle düzenlenmiş kayıt); oyun akışında tarama yoktur.
  Testler modülü elle kurulu yaparken `TestCase.build_now` kullanır (listeyi
  de yazar); `tests/test_unlock.gd` "isaret" aşaması bu kuralı denetler.
- **Eylem:** `buy_license {license}`. Yalnızca dünyada, bir kez, kredi yetiyorsa.
- **Yerleşim:** kilitli modül `PlaceError.LOCKED` alır. Yer (`sites`) ve istasyon
  içi ön koşullar (`requires_module`, `site_requires`) ayrıca denetlenir.
- **Tek adım** (`unlock_near`): eksik olan tek şey ya alınabilir bir lisans ya da
  kilidi zaten açık bir modülün kurulmasıdır.
- **Arayüz:**
  - Soluk modüle dokununca lisans varsa satın alma onayı açılır, yoksa koşul
    söylenir.
  - Dünya panelinde lisans düğmesi var.
  - Yeni açılan modül ve gemiler bir kez bildirilir.
  - Kızak denetçisinde tek adım uzaktaki gemi soluk, uzaktaki gizlidir.

## 4. Etkiler

- **Referans çözüm:** montaj tezgâhı başlangıçta kilitli olduğu için güney kolu
  düz omurga oldu; referans kütle 93 t → 91 t.
- **Römorkör geliri** artık lisans + tezgâh ister (`tools/balance_report.gd`).
- **Testler:** `tests/test_unlock.gd`: başlangıç, döngüsüz zincir, lisans, tek
  adım, kalıcılık, gemiler, kayıt. `tools/ui_smoke.gd`: soluk kızak, gizli
  rafineri, lisans onayı.
