# Prototipler

Oyunun Godot kodundan bağımsız, tarayıcıda açılan tasarım prototipleri. Tek dosyalık HTML'lerdir;
çift tıklayıp tarayıcıda açmak yeterli (three.js ve fontlar CDN'den yüklenir, internet gerekir).

| Dosya | İçerik |
|---|---|
| [web/yorunge-ussu-3d.html](web/yorunge-ussu-3d.html) | 3D yörünge üssü: 400 km'de Dünya üstünde ızgaraya modül yerleştirme, tasarım modu (ekle/sil, geri al/yinele, kabul/iptal), güç ve ısı dengesi, elektroliz ve su siparişi simülasyonu, duraklat/hızlandır. |
| [web/teknoloji-grafigi.html](web/teknoloji-grafigi.html) | Teknoloji bağımlılık grafiği: gerçek teknolojiler, ön koşullar, alternatif yollar, sinerjiler ve kaynaklar. |

3D yörünge üssü Godot oyununa taşındı (`game/base3d/`, bkz. `docs/05-proje-kararlari-ve-3d-us.md`);
HTML sürümü tasarım referansı olarak kalıyor.

`.gdignore` dosyası Godot'un bu klasörü içe aktarmasını engeller.
