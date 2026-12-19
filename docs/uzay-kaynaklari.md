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
| `earth_night.png` (gece ışıkları) | NASA Earth Observatory, *Earth at Night: Black Marble 2016* (gri tonlu), `BlackMarble_2016_3km_gray.jpg`. NASA Earth Observatory / Joshua Stevens, Suomi NPP VIIRS verisi (Miguel Román, NASA GSFC). | Kamu malı |
| `earth_clouds.png` (bulut) | Solar System Scope, *Earth Clouds 8K*, `8k_earth_clouds.jpg` (NASA verisine dayanır), https://www.solarsystemscope.com/textures/ | CC BY 4.0: "Solar System Scope" adı kaynak olarak gösterilmelidir |
| `stars.png` (yıldızlar) | NASA Scientific Visualization Studio, *Deep Star Maps 2020*, `starmap_2020_4k.exr`, https://svs.gsfc.nasa.gov/4851 | Kamu malı |

## İşleme

- Dünya dokuları yalnız ±33,75° enlem şeridini taşır (4096×768; gece 2048×384):
  üs ekvator yörüngesinde, 400 km'den ufuk ~20° ötede, şeridin dışı görünmez.
- Yıldız haritası +90°…−22,5° enlemi kapsar (4096×1280); HDR kaynak ton
  eşlemeyle sRGB'ye çevrilir, gök zemini siyaha indirilir.
- Hepsi VRAM sıkıştırmalı içe aktarılır (masaüstü S3TC, mobil ETC2). Yıldızlar
  hiç küçültülerek görülmediği için mipmap'siz.
- Düşük grafikte bulut ve gece dokuları yüklenmez.

## Oyunda kaynak gösterimi

Ana menüde sürüm satırının altındaki kaynak satırı bu tabloyu özetler (`game/main.gd`, `_version_label` yanında).
