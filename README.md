# petos — masaüstünde gezen köpek Karamel 🐶

macOS için küçük bir masaüstü hayvanı. Karamel pencerelerin üstünde gezer, zıplar, tırmanır, top getirir, acıkınca mama kabına gider, gece yatağında uyur. Bütün çizimler (pixel art) ve sesler koddan üretilir; projede tek bir görsel ya da ses dosyası yok.

![Karamel](preview/karamel.gif)

## Özellikler

- **Pencerelerle etkileşim:** Açık pencerelerin üst kenarları Karamel için platform olur. Üstünde durduğu pencere taşınırsa onunla gider.
- **Oyun:** Top atınca kovalar, havada yakalar, getirip imlecin dibine bırakır. İmleci yanında hızlıca sallarsan kovalar.
- **Okşama:** İmleci yavaşça üstünde gezdirince kuyruk sallar, kalpler çıkar.
- **Bakım:** Açlık ve keyif zamanla değişir ve kaydedilir. Uygulama kapalıyken de Karamel acıkır.
- **Gün düzeni:** Gece yatağına gider, sabah gerinip esneyerek kalkar. Saatler ayarlardan değiştirilebilir.
- **Mola hatırlatıcısı:** Uzun süre ara vermeden çalışınca gelip mola vermeni söyler.
- **Bildirimler:** Bildirim gelince havlar. Görüşmedeyken (mikrofon kullanımdayken) sessiz kalır.
- **Çoklu ekran:** Bütün ekranlarda gezebilir. Ekran çıkarılınca eşyaları görünür bir yere taşınır.
- **Gizlilik:** Tam ekran uygulamalarda görünmez. İstersen ekran paylaşımında da gizlenir. Tek kısayolla gizlenip gösterilebilir.

Kullanım ayrıntıları için [dist/BENI-OKU.txt](dist/BENI-OKU.txt) dosyasına bak.

## Kurulum ve güncelleme

Terminal'i aç (Spotlight'ta "Terminal" yaz), şu satırı yapıştırıp Enter'a bas:

```bash
curl -fsSL https://raw.githubusercontent.com/erengulabigul/petos/main/install.sh | bash
```

Bu komut en son sürümü indirir, açıksa eski sürümü kapatır, Uygulamalar klasörüne kurar ve başlatır. Ayarlar ve Karamel'in durumu korunur. Güncellemek için aynı satırı tekrar çalıştırman yeterli. Terminal'den indirildiği için macOS'un "geliştirici doğrulanamadı" uyarısı çıkmaz.

İstersen [Sürümler](https://github.com/erengulabigul/petos/releases/latest) sayfasından DMG'yi indirip elle de kurabilirsin. Bu durumda ilk açılışta uyarı çıkar; ne yapacağın [dist/BENI-OKU.txt](dist/BENI-OKU.txt) dosyasında yazıyor.

## Gereksinimler

- macOS 13 (Ventura) veya daha yeni
- Derlemek için Xcode ya da Swift 5.9+ araç zinciri

## Derleme

```bash
swift build                    # geliştirme sürümü
swift run                      # doğrudan çalıştır (giriş öğesi ve paket özellikleri kapalı)
swift test                     # testler

./build-app.sh                 # build/petos.app
./build-app.sh --install       # /Applications'a kurar ve başlatır
./build-app.sh --dist          # dist/petos.dmg ve dist/petos.zip (Apple Silicon + Intel)
./build-app.sh --publish       # --dist + GitHub'da yeni sürüm yayınlar (install.sh bunu kurar)
```

Yeni sürüm yayınlamak için `VERSION` dosyasındaki numarayı artır (ör. `1.1.1`), commit'le ve `./build-app.sh --publish` çalıştır.

Sürüm numarası `VERSION` dosyasından okunur. Derleme numarası commit sayısıdır.

`build-app.sh --dist`, makinede bir "Developer ID Application" sertifikası varsa uygulamayı onunla imzalar. Kayıtlı bir notarytool profili de varsa notarize eder (betiğin başındaki açıklamaya bak). Sertifika yoksa ad-hoc imzalar; bu durumda kullanıcılar ilk açılışta Gatekeeper uyarısını görür.

## Geliştirme ipuçları

- `PETOS_HOUR=23 swift run` komutu saati değiştirir; gece ve sabah davranışını denemek için kullanılır.
- Geliştirme sürümünde dışarıdan tetikleyiciler vardır:
  ```bash
  # top at
  echo 'import Foundation; DistributedNotificationCenter.default().postNotificationName(.init("com.petos.debug.throwBall"), object: nil, deliverImmediately: true)' | swift -
  ```
  Aynı şekilde `com.petos.debug.hungry` Karamel'i acıktırır, `com.petos.debug.settings` ayarları açar. Bu tetikleyiciler yayın (release) sürümünde yoktur.

## Kod yapısı

| Dosya | İçerik |
|---|---|
| `main.swift` | Uygulama: menü, döngü, gizle/göster, ayarların uygulanması, sistem olayları |
| `World.swift` | Ekranları ve pencereleri okur, platformları hesaplar (hesap kısmı test edilebilir) |
| `Dog.swift` | Köpeğin durumu, ana döngüsü, platform takibi ve fiziği |
| `DogBrain.swift` | Karar verme, hedefler, zıplama/tırmanma ile yol bulma |
| `DogCare.swift` | Mama ve yatak |
| `DogInteraction.swift` | Fare, top, okşama, numaralar, bildirim ve mola |
| `Needs.swift` | Açlık/keyif (kalıcı), gün düzeni, Türkçe ekler |
| `Prefs.swift`, `SettingsWindow.swift` | Ayarlar ve ayarlar penceresi (SwiftUI) |
| `Sprites.swift` | İskelet (rig) tabanlı pixel-art köpek çizimi |
| `Bark.swift` | Sentezlenen köpek sesleri (formant sentezi) |
| `Ball.swift`, `Bed.swift`, `Bowl.swift` | Top, yatak, mama kabı |
| `HotKey.swift`, `SystemWatch.swift` | Genel kısayollar; mikrofon kullanımı ve sürüm bilgisi |
| `tools/IconGen.swift` | Uygulama ikonunu sprite'tan üretir |

**Pil tasarrufu.** Karamel uyurken, otururken ya da yatakta dinlenirken döngü 60 Hz'den 15 Hz'e iner. Pencere listesi de seyrek okunur. Görüntü yalnızca değiştiğinde yeniden çizilir. Bu yüzden Karamel boştayken CPU kullanımı yaklaşık %1'dir.

## Gizlilik

petos yalnızca pencerelerin konum ve boyutlarını okur; içeriklerini okumaz, Ekran Kaydı izni istemez. Mikrofon için yalnızca "şu an bir uygulama mikrofonu kullanıyor mu?" bilgisini sorar; ses kaydetmez, izin istemez. Hiçbir veri bilgisayarın dışına gönderilmez.
