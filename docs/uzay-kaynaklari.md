# Uzay görselleri: kaynaklar ve lisanslar

Oyundaki Dünya ve yıldız görüntüleri aşağıdaki kaynaklardan üretilir. Ham
dosyalar `art_src/space/` altında tutulur (git'e girmez); oyuna giren küçültülmüş
hâlleri `game/base3d/space/` altındadır ve `tools/make_space_tex.gd` ile yeniden
üretilir.

NASA görüntüleri kamu malıdır (NASA medya kullanım yönergeleri). Kaynak
gösterilir; NASA bu oyunu onaylamış ya da desteklemiş gibi gösterilmez.

| Oyundaki doku | Kaynak | Lisans |
|---|---|---|
| `earth_day.png` (gündüz) | NASA Earth Observatory, *Blue Marble: Next Generation* (topoğrafya + batimetri), Temmuz 2004, `world.topo.bathy.200407.3x5400x2700.jpg`. Reto Stöckli, NASA Earth Observatory. | Kamu malı |
| `earth_globe.png` (haritadaki Dünya küresi) | `earth_day.png` ve `earth_clouds.png` kaynaklarının birleşimi (bütün enlemler, 2048×1024) | Yukarıdaki iki satır: Kamu malı + CC BY 4.0 (Solar System Scope) |
| `earth_night.png` (gece ışıkları) | NASA Earth Observatory, *Earth at Night: Black Marble 2016* (gri tonlu), `BlackMarble_2016_3km_gray.jpg`. NASA Earth Observatory / Joshua Stevens, Suomi NPP VIIRS verisi (Miguel Román, NASA GSFC). | Kamu malı |
| `earth_clouds.png` (bulut) | Solar System Scope, *Earth Clouds 8K*, `8k_earth_clouds.jpg` (NASA verisine dayanır), https://www.solarsystemscope.com/textures/ | CC BY 4.0: "Solar System Scope" adı kaynak olarak gösterilmelidir |
| `moon_color.png` (Ay rengi, haritada büyük Ay) | NASA Scientific Visualization Studio, *CGI Moon Kit*, `lroc_color_poles_2k.tif` (LRO LROC WAC mozaiği), https://svs.gsfc.nasa.gov/4720. Ernie Wright, NASA/GSFC SVS. | Kamu malı |
| `moon_height.png` (Ay kabartması) | Aynı kit, `ldem_4_uint.tif` (LRO LOLA yükseklik verisi, 4 piksel/derece) | Kamu malı |
| `stars.png` (yıldızlar) | NASA Scientific Visualization Studio, *Deep Star Maps 2020*, `starmap_2020_4k.exr`, https://svs.gsfc.nasa.gov/4851 | Kamu malı |

## İşleme

- Dünya dokuları yalnız ±33,75° enlem şeridini taşır (4096×768; gece 2048×384):
  üs ekvator yörüngesinde, 400 km'den ufuk ~20° ötede, şeridin dışı görünmez.
- Yıldız haritası +90°…−22,5° enlemi kapsar (4096×1280); HDR kaynak ton
  eşlemeyle sRGB'ye çevrilir, gök zemini siyaha indirilir.
- Hepsi VRAM sıkıştırmalı içe aktarılır (masaüstü S3TC, mobil ETC2). Yıldızlar
  hiç küçültülerek görülmediği için mipmap'siz.
- Düşük grafikte bulut ve gece dokuları yüklenmez.
- Ay dokuları TIFF'tir (Godot okumaz): `tools/tif2png.py` PNG'ye çevirir
  (yükseklik 16 bit → 8 bit, 2243–41008 aralığı 0–255'e). Ay yalnız haritada
  Ay'a dokununca yüklenir; evre oyun tarihinden hesaplanır (`MapView.moon_phase`).

## Yüksek çözünürlüklü takım

Güçlü cihaz (masaüstü, düşük grafik kapalı, BC1/BC7 ve 16384'lük doku desteği)
açılıştan birkaç saniye sonra sunucudan dört doku indirir ve yerindekilerin
yerine koyar (`game/hd_tex.gd`); telefon hiç indirmez. Oyun paketine ve git'e
girmezler.

| Doku | Boy | Kaynak |
|---|---|---|
| Yıldızlar | 8192×2560, BC7 | aynı NASA seti, `starmap_2020_16k.exr` (443 MB) küçültülerek; 16K denendi, ayrıntı gereğinden fazlaydı |
| Gündüz şeridi | 16384×3072, BC7 | *Blue Marble: Next Generation*, `world.topo.bathy.200407.3x21600x10800.jpg` (27 MB) |
| Bulut şeridi | 8192×1536, BC7 | yukarıdaki `8k_earth_clouds.jpg` |
| Harita küresi | 4096×2048, BC1 | yukarıdaki gündüz (5400) + bulut |

Yakından bakılan yüzeyde ve bulut kenarında BC1'in 4×4 blokları görünür; o
yüzden BC7. Godot 16384 pikselden geniş resmi açamaz: gündüz şeridini önce
`tools/make_earth_band.ps1 -Dir <art_src/space>` keser (`earth_day_band_16k.png`).

Üretim: `godot --headless --path . --script res://tools/make_space_tex.gd -- hd <art_src/space> <çıktı>`.
Sunucuya yükleme: `tools/deploy/deploy_hd.ps1 -From <çıktı>` (adres `/dawn-hd/`,
dosyalar 4 MB'lık parçalar halinde; oyunun deploy'u bu klasöre dokunmaz).

**Sürüm:** her dokunun kendi sürümü `HdTex.VERSIONS` içindedir ve dosya adına
girer (`stars-v2-0.bin`). Bir dokuyu değiştirince sürümünü artır, yeniden üret,
yükle, oyunu deploy et: adres değiştiği için oyuncunun önbelleğindeki eskisi
kullanılmaz, yalnız o doku yeniden iner. Sunucudaki eski sürüm dosyaları elle silinir.

## Oyunda kaynak gösterimi

Ana menüde sürüm satırının altındaki kaynak satırı bu tabloyu özetler (`game/main.gd`, `_version_label` yanında).
