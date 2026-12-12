# IPTV Lite — iOS 12 (iPad Air 1. nesil)

Bu depo, **IPTV Lite** uygulamasının **iOS 12** hedefinin kaynaklarıdır. 1. nesil iPad Air (A7) ve iOS 12.5.x için hazırlanmış, yerel UIKit + AVPlayer + gömülü MobileVLCKit kullanan hafif bir IPTV oynatıcıdır.

- Paket kimliği: `com.hamzaozcan.iptvlite`
- Sürüm: `1.0.4 (5)`
- Minimum iOS: **12.0**, yalnızca **iPad**
- Oynatıcı: AVPlayer (HLS/MP4) + yedek olarak gömülü **MobileVLCKit 3.7.5** (MKV/AVI/TS vb.)

## Köken

Ana `iptv-lite` projesindeki `IPTVLite/` klasöründen ayrıştırılmıştır. Ana projede IPTVLite / IPTVLiteModern / YouTubeLite hedefleri tek `project.yml` içinde tanımlıdır; bu depoda yalnızca iOS 12 `IPTVLite` hedefi tutulur. `project.yml` ve `Podfile` bu tek hedefe göre uyarlanmıştır.

## Yapı

```
.
├─ project.yml              # XcodeGen tanımı (yalnızca IPTVLite hedefi, iOS 12)
├─ Podfile                  # MobileVLCKit bağımlılığı
├─ IPTVLite/                # Swift kaynakları, Info.plist, storyboard, Assets
├─ tools/make-icons.ps1     # Simge üretimi
└─ docs/                    # Ana projeden alınan kurulum/README belgeleri
```

## Derleme (macOS)

```bash
brew install xcodegen cocoapods
xcodegen generate --spec project.yml
pod install
open IPTVLite.xcworkspace
```

Xcode'da **IPTVLite** target'ını seçip çalıştırın. Komut satırından imzasız IPA için `xcodebuild -workspace IPTVLite.xcworkspace -scheme IPTVLite -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO build`.

> iOS 12 hedefi için **Xcode 16.2** önerilir; Xcode 16.4 ile açılışta `BKSProcessErrorDomain bootstrap-failed` hatası bildirilmiştir.

## Lisans / Telif

© 2026 Hamza Özcan — hamzaozcan75@hotmail.com. Ayrıntılar: `docs/README-iptv-lite.md` ve `docs/KURULUM.md`.
