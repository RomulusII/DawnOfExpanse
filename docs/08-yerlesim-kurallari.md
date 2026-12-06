# Üs Yerleşim Kuralları

> Ön koşul: `05-proje-kararlari-ve-3d-us.md` §2. Tarih: 2026-12-06
> Durum: **Karar, uygulandı.** docs/05'teki "üsse bitişik her boş hücreye modül konur"
> kuralını daraltır; çeliştiği yerde bu belge geçerlidir.

---

## 0. Neden

Üs içinde lojistik hattı olmadığı için (docs/05) her modül her yere kurulabiliyordu
ve üs karman çorman görünüyordu. Bu kurallar gerçek istasyonların düzenini taklit
eder: basınçlı modüller tek bir gövde oluşturur, dış ekipman gövdeden uzanan kafes
omurgaya takılır, paneller ve radyatörler omurganın uçlarından kanat olarak uzanır.

Bitişik = bağlı kuralı (docs/05) sürer; port bütçesi yoktur.

---

## 1. Modül sınıfları

Her modül `data/modules.json` içinde bir `class` taşır.

| Sınıf | Kod | Modüller |
|---|---|---|
| Basınçlı | `basincli` | kontrol, docking · ileride yaşam, ECLSS, airlock, sığınak, ARGE çekirdeği, basınçlı laboratuvarlar |
| Kafes / omurga | `kafes` | omurga (truss) |
| Ağır dış ekipman | `agir` | su/gaz/kriyo tankları, yakıt deposu, elektroliz, yakıt işleme, ambar, montaj tezgâhı, römorkör |
| Küçük dış ekipman | `kucuk` | batarya, O₂ transferi, O₂ tahliyesi, itici |
| Kanat | `kanat` | güneş paneli, radyatör |
| Dış platform | `platform` | ileride itki laboratuvarı, gözlemevi, güç test platformu, dış deney platformu |

**Basınçlı = içinde insan çalışır.** Elektroliz ve yakıt işleme bu kararla basınçsız
(ağır) sınıfa geçti: robotla işleyen endüstriyel tesislerdir; mürettebatın
oksijenini ileride yaşam desteği sağlayacak.

`pressurized` alanı artık veride yazılmaz; sınıftan türetilir.

---

## 2. Bağlantı tablosu

Yan yana gelebilen sınıf çiftleri (`core/content.gd` → `PLACEMENT_LINKS`):

|   | basınçlı | kafes | ağır | küçük | kanat | platform |
|---|---|---|---|---|---|---|
| **basınçlı** | ✓ tünel | ✓ | ✗ | ✗ | ✗ | ✓ |
| **kafes** | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| **ağır** | ✗ | ✓ | ✓ | ✓ | ✗ | ✗ |
| **küçük** | ✗ | ✓ | ✓ | ✗ | ✗ | ✗ |
| **kanat** | ✗ | ✓ | ✗ | ✗ | aynı tür | ✗ |
| **platform** | ✓ | ✓ | ✗ | ✗ | ✗ | ✗ |

- Omurga her şeyle bağlanır; basınçlı gövde ile dış ekipman arasındaki geçiş odur.
- Ağır ekipman hafif ekipmana (kanatlara) bağlanmaz.
- Panele yalnızca panel, radyatöre yalnızca radyatör eklenir.
- Dış platformlar basınçlı modüle doğrudan takılabilir (Kibo'nun dış platformu gibi).

---

## 3. Yerleştirme kuralları

1. **Kesin komşuluk.** Yeni modülün yanına düşen **her** komşuyla çifti tabloda izinli
   olmalı. Tek bir izinsiz komşu yerleştirmeyi reddeder.
2. **Bitişiklik.** Hücre boş ve en az bir modüle bitişik olmalı (docs/05).
3. **Basınçlı gövde tektir.** Yeni basınçlı modül, var olan bir basınçlı modüle
   bitişik konur. Gövdenin kökü kontrol modülüdür.
4. **Bir yanı boş kalanlar.** Docking (araç yanaşır), itici ve O₂ tahliyesi
   (dışarı püskürtür) `needs_free_side` taşır: en az bir yanları hep boş kalır.
   Böyle bir modülün son boş yanına modül konamaz; bu modüller de bütün yanları
   dolu bir hücreye konamaz.

## 4. Sökme kuralları

1. Kök modül sökülemez.
2. Üs ikiye bölünemez.
3. **Basınçlı gövde ikiye bölünemez.** Ortadaki basınçlı modül, uçtakiler
   sökülmeden sökülemez — üs omurga üzerinden bağlı kalsa bile.

Sökme bir komşuluğu yalnızca kaldırdığı için yeni bir kural ihlali doğuramaz.

---

## 5. Uygulama

| Yer | Ne |
|---|---|
| `data/modules.json` | `class`, `needs_free_side` |
| `core/content.gd` | `PLACEMENT_CLASSES`, `PLACEMENT_LINKS`, `can_link()`; geçersiz sınıf yükleme hatasıdır |
| `core/sim.gd` | `place_error()` → `PlaceError`, `remove_error()` → `RemoveError`; `can_place` / `can_remove` bunlara dayanır |
| `game/main.gd` | Tasarım modunda reddin sebebi oyuncuya yazılır |
| `tests/slice_solution.gd` | Referans yerleşim kurallara göre yeniden düzenlendi |
| `tests/test_slice_solution.gd` | `yerlesim_kurallari`, `basincli_govde` aşamaları |

Referans yerleşim (kontrol merkezde, x doğuya, y güneye):

```
         x: -4     -3      -2      -1      0       1       2       3       4       5
y -2:            [Panel]                                [Rad]
y -1:            [Panel]                [Docking]       [Rad]
y  0:   [Itici][Omurga][Omurga][Omurga][KONTROL][Omurga][Omurga][Elektr][Yakit][Tahliye]
y  1:            [Panel]        [Bat]           [Montaj][Ambar] [Su]    [Gaz]   [Kriyo]
y  2:            [Panel]                        [Bat]
```

Aynı 22 modül, aynı siparişler: denge raporu değişmedi, referans çözüm yine
265 tick'te hedefi tutturuyor.

---

## 6. Hâlâ açık

- [ ] Kanat uzunluğuna üst sınır (yapısal) gerekli mi?
- [ ] Paneller ile radyatörler arasında yön kuralı (ör. paneller kuzey-güney,
      radyatörler doğu-batı) görüntüye katkı sağlar mı?
- [ ] Yaşam modülü gelince "yaşanabilir hacim" ve mürettebat erişimi bu gövde
      kuralının üstüne kurulacak.
