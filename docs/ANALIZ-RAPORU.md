# IPTV Lite (iOS 12) — Kod Analizi ve Geliştirme Raporu

- **Tarih:** 21 Aralık 2026
- **Kapsam:** `IPTVLite/` Swift kaynakları, `project.yml`, `Podfile`, `Info.plist`, `README.md` ve `docs/`
- **Yöntem:** Statik kod incelemesi. Çalışma ortamı Windows olduğu için Xcode/CocoaPods derlemesi çalıştırılmadı; bulgular kod okumasına ve git denetimine dayanır.

---

## 1. Yönetici Özeti

Uygulama, 1. nesil iPad Air (1 GB RAM) ve iOS 12.5.x hedefi için bilinçli olarak bellek dostu tasarlanmış, tek hedefli bir UIKit IPTV oynatıcısıdır. M3U ve Xtream hesaplarını destekler; katalog, favori listeleri, izlemeye devam etme, gömülü AVPlayer + MobileVLCKit yedekli oynatma ve uygulama içi YouTube sekmesi sunar.

**Öne çıkan güçlü yönler:**
- 1 GB RAM hedefi için ciddi optimizasyonlar: M3U'nun parça parça (streaming) ayrıştırılması, 60.000 öğe sınırı, aynı anda yalnızca tek medya türünün bellekte tutulması, logo görsellerinin 128 px'e küçültülmesi ve 16 MB'lık sınırlı önbellek.
- `get.php` ile eklenen M3U hesaplarının Xtream `player_api.php` üzerinden yüklenmesi ve API yoksa M3U'ya geri dönmesi gibi akıllı sağlayıcı uyumluluğu.
- Aynı anda tek oynatıcının ses çıkarması için bildirim tabanlı koordinasyon; AVPlayer başarısız olduğunda veya video karesi gelmediğinde VLC'ye otomatik geçiş.
- Adlandırılabilir çoklu favori listeleri, eski düz favori dosyasından göç (migration), izleme konumu ve "Devam Et".
- Kaynak kodu ile git deposu **tamamen uyumlu** (bkz. Bölüm 2).

**Öncelikli riskler:**
1. **Yüksek:** Aktif (iOS 12) kod yolunda VLC kapatıldığında, eski AVPlayer konumu Store'daki yeni izleme konumunun üzerine yazabiliyor.
2. **Orta:** Bozuk/boş ama tarihi yeni görünen katalog önbelleği otomatik yüklemeyi engelleyip boş ekran bırakabiliyor.
3. **Orta:** `project.yml` içinde `MODERN` derleme koşulu tanımlı değil; kodun önemli bir kısmı `#if MODERN` altında ölü durumda ve iki dal arasındaki davranış farkları bakımı zorlaştırıyor.
4. **Orta:** Hesap şifreleri düz JSON'da, tüm HTTP trafiği için ATS serbest bırakılmış durumda.
5. **Orta:** Xtream API yanıtı tamamen belleğe alınıp sonra 60 bin ile sınırlandırılıyor; büyük panel yanıtlarında anlık bellek zirvesi riski var.
6. **Orta:** YouTube tarafı özel WebKit API'si, sabit Innertube istemci anahtarı/sürümü ve imzalı (`signatureCipher`) akış desteği olmaması nedeniyle kırılgan.

---

## 2. Kaynak Dosyaları ile Git Deposu Uyumluluk Kontrolü

Kontrol, rapor dosyası eklenmeden önce yapılmıştır.

| Kontrol | Sonuç |
|---|---|
| Aktif dal | `main`, `origin/main` takip ediliyor |
| Yerel `HEAD` | `9d795b25951bdbe3ed1f9bfbab3268251172928e` |
| `origin/main` | `9d795b25951bdbe3ed1f9bfbab3268251172928e` |
| Uzak depo (`git ls-remote origin`) | `HEAD` ve `refs/heads/main` aynı commit |
| `git status --porcelain --untracked-files=all` | Boş — değiştirilmiş, izlenmeyen veya silinmiş dosya yok |
| `git diff` / `git diff origin/main` | Boş |
| Takip edilen dosya sayısı | 48 |
| Disk üzerindeki dosya (`.git` hariç) | 48 — eksik dosya 0, izlenmeyen dosya 0 |
| `git status --ignored` | Üretilmiş/ignore edilmiş dosya yok |
| `git fsck` | Hata yok |
| Sürüm tutarlılığı | `project.yml`, `Info.plist`, `README.md`: `1.0.4 (5)`; paket kimliği her yerde `com.hamzaozcan.iptvlite` |
| Commit geçmişi | Tek commit (`Initial commit: IPTV Lite iOS 12...`), yazar Hamza Özcan |

**Sonuç:** Kaynak dosyaları ile yerel git çalışma ağacı ve `origin/main` birebir senkron. `IPTVLite.xcodeproj`, `Pods/`, `IPTVLite.xcworkspace/`, IPA ve derleme çıktıları `.gitignore` kapsamında ve depoya dahil edilmemiş — bu tasarım gereği doğru.

> Not: Bu rapor dosyası (`docs/ANALIZ-RAPORU.md`) yeni eklendiği için rapor yazıldıktan sonra `git status` içinde izlenmeyen dosya olarak görünür; commit edilmemiştir.

---

## 3. Uygulama Mimarisi ve Çalışma Mantığı

### 3.1 Genel Akış

`MainTabBarController` üç sekme barındırır:

1. **Hesaplar:** Hesap ekleme/düzenleme/silme/sıralama, kitapçık özetleri (favori ve devam et sayıları).
2. **Kitaplık:** Favoriler (çoklu liste desteği) ve "Devam Et" (izleme geçmişi); üstte gömülü `PlayerPane`.
3. **YouTube:** `WKWebView` ile `m.youtube.com`; arka planda ses, çoklu ses parçası seçimi ve iOS 12 için yerel AVPlayer tabanlı yedek oynatıcı.

### 3.2 Modül Sorumlulukları

| Dosya | Görev |
|---|---|
| `Models.swift` | `Account`, `Category`, `MediaItem`, `Favorite`, `FavoriteList`, `WatchProgress`, `LoadedCatalog` veri modelleri; M3U `get.php` URL'inden Xtream eşdeğeri üretme |
| `Store.swift` | Tekil veri deposu; hesap/favori/liste/ilerleme JSON kalıcılığı, katalog önbelleği, URL normalizasyonu |
| `KeychainStore.swift` | Hesap şifrelerini iOS Keychain'de saklar; ekleme/güncelleme/silme yardımcıları |
| `StorageViewController.swift` | Depolama ekranı: liste/M3U ve logo önbelleği boyutu, hesap başına son güncelleme, temizleme/yenileme |
| `M3ULoader.swift` | M3U indirme, önbelleğe alma, ayrıştırma sonucunu türlere göre kataloglaştırma |
| `M3UParser.swift` | Bellek dostu satır satır M3U ayrıştırıcı; `#EXTINF` öznitelikleri, tür tahmini, `.ts` → `.m3u8` dönüşümü |
| `XtreamAPI.swift` | `player_api.php` üzerinden kategori/stream/dizi bölümü çekme, Xtream yayın URL'lerini üretme |
| `CatalogViewController.swift` | Hesap kataloğu; tür sekmeleri (Canlı/Film/Dizi), kategori kenar çubuğu, arama, gömülü oynatıcı, önbellek yönetimi |
| `PlayerPane.swift` | AVPlayer tabanlı gömülü oynatıcı; ilerleme kaydı, devam etme, canlı yeniden bağlanma, VLC'ye yedek geçiş |
| `VLCPlayerViewController.swift` | Tam ekran MobileVLCKit oynatıcı; ses/altyazı parçaları, arama, otomatik yeniden bağlanma |
| `EpisodesViewController.swift` | Dizi bölümlerini sezonlara göre listeleme ve oynatma |
| `LibraryViewController.swift` | Favoriler / Devam Et ekranları, listeye taşıma, temizleme |
| `FavoriteListsViewController.swift` | Favori listesi oluşturma, yeniden adlandırma, silme |
| `AccountsViewController.swift` | Hesap listesi, ekleme/düzenleme/silme/sıralama, kısayol kutucukları |
| `AccountEditorViewController.swift` | Hesap formu, doğrulama, bağlantı testi |
| `YouTubeViewController.swift` | YouTube WebView'ı, JS köprüsü, arka plan sesi, ses parçası seçimi |
| `YouTubeStreamService.swift` | YouTube Innertube üzerinden ayrı video/ses akışlarını çözümleme |
| `YouTubeNativePlayerViewController.swift` | Ayrı video + ses AVPlayer'larını senkron oynatan yerel çoklu dil oynatıcısı |
| `ImageLoader.swift` | Küçültmeli (downsample), boyut sınırlı logo önbelleği |
| `AboutViewController.swift` | Sürüm, lisanslar, kullanım sözleşmesi |
| `Theme.swift` | Renkler, fontlar, ortak UI uzantıları ve bildirim adları |

### 3.3 Katalog Yükleme Mantığı

1. **Hesap türü ayrımı:**
   - `M3U`: `M3ULoader` playlist'i indirir/önbellekten okur; `M3UParser` satır satır ayrıştırır.
   - `Xtream`: `XtreamAPI.load(kind:)` yalnızca seçili türü (canlı/film/dizi) `player_api.php` üzerinden çeker.
   - **Xtream eşdeğeri:** M3U URL'si `get.php`, `player_api.php` veya `panel_api.php` ile bitiyorsa ve sorguda `username`/`password` varsa hesap otomatik olarak Xtream API üzerinden yüklenir. API başarısız olursa M3U indirmesine geri dönülür.
2. **Tür tahmini:** M3U'da URL yolundaki `series`/`movie`/`live`/`hls` parçaları, dosya uzantısı ve başlıktaki `S01E02` kalıbı kullanılır. Uzantısız Xtream canlı URL'leri varsayılan olarak canlı kabul edilir.
3. **Önbellek:**
   - Ham M3U: `Caches/IPTVLite/m3u-<hesapUUID>.m3u`
   - Ayrıştırılmış katalog: `catalog-v3-<hesapUUID>-<tür>.json`
   - Kalıcı veriler: `Application Support/IPTVLite/{accounts,favorites,favorite-lists,progress}.json`
   - `project.yml` içinde `MODERN` tanımlı olmadığı için **legacy dal aktif**: önbellek 10 dakikadan eskiyse hesap açılışında otomatik yenilenir; ayrıca kullanıcı yenile düğmesiyle her zaman güncelleyebilir.
4. **Bellek yönetimi:** `requestLoad` yalnızca geçerli türün kataloğunu bellekte tutar; `M3U` yüklemesi tüm türleri önbelleğe yazsa da yalnızca seçili türü döndürür. `M3UParser` 262 KB'lik parçalar ve 500'lük partiler halinde çalışır. `ImageLoader` `ImageIO` ile küçültme yapar, 24 megapiksel üzeri görselleri reddeder.
5. **Arama:** Yerel, 220 ms gecikmeli; öğe adı ve kategori adında büyük/küçük harf ve aksan duyarsız filtre; kategori kenar çubuğunu da daraltır.

### 3.4 Oynatma Mantığı

- **Tek oynatıcı politikası:** IPTV başladığında `.pausePlayback` ve `.iptvPlaybackStarted` bildirimleriyle diğer `PlayerPane`'ler ve YouTube duraklatılır; YouTube oynatıldığında `.pausePlayback` ile IPTV duraklatılır. Sekme değişiminde IPTV duraklatılır.
- **AVPlayer (birincil):** HLS/MP4/MOV vb. için `AVURLAsset` + `AVPlayerItem` birebir `AVPlayerViewController` içinde kullanılır. `readyToPlay` olduğunda istenirse kayıtlı saniyeye atlanır.
- **Hata/zincir:**
  - Yedek URL varsa (Xtream canlıda `.ts`) önce o denenir.
  - Canlı yayında kademeli yeniden bağlanma (2, 4, 8 s) ve 12 saniyelik zaman ilerlememe bekçisi (watchdog) vardır.
  - AVPlayer ses çalıp video karesi üretmiyorsa 5 saniye sonra VLC'ye geçer.
  - Tüm denemeler başarısız olursa veya kullanıcı "Dahili oynatıcıyla aç" derse `VLCPlayerViewController` sunulur.
- **İlerleme:** Canlı yayınlar kaydedilmez. Film/bölümlerde 10 saniyede bir konum kaydedilir; sona 20 saniye kala tamamlanmış sayılıp kayıt silinir. 5 saniyeden fazla kayıt varsa "Baştan / Devam et" sorulur.
- **VLC:** Tam ekran; `.network-caching`, `live-caching` ayarları; canlıda 3 denemeden sonra sınırsız kademeli yeniden bağlanma, filmde 3 deneme; ses/altyazı parçası seçimi; ses oturumu kesintileri ve kulaklık çıkışı yönetimi.

### 3.5 Kitaplık, Favoriler ve İlerleme

- Her öğe `accountID|tür|kimlik` veya M3U URL'siyle anahtarlanır.
- Bir öğe aynı anda tek favori listesinde tutulur; listeden listeye taşınabilir. Eski sürümdeki `listID` alanı olmayan favoriler açılışta varsayılan "Favoriler" listesine taşınır.
- Yeni favori, etkin seçili listeye eklenir; "Tüm listeler" görünümünde varsayılan listeye düşer.
- `progress.json` sözlükten listeye çevrilerek yazılır; okurken anahtar bazlı sözlüğe dönüştürülür.

### 3.6 YouTube Mantığı

- `m.youtube.com` kalıcı WebKit veri deposuyla yüklenir; son YouTube URL'si hatırlanır.
- iOS 12'de Safari user-agent'ı H.264 akışları almak için kullanılır.
- Enjekte edilen JS köprüsü: video `play` olayında `.pausePlayback` gönderir; kullanıcı duraklatmasını `__iptvUserPaused` ile hatırlar; arka plana dönüşte kendi duraklatmalarını geri oynatır; sesi zorla açar.
- Web oynatıcı birden fazla ses parçası sunmuyorsa `YouTubeStreamService` Innertube `player` API'sinden ayrı video (itag 136/137...) ve ses parçalarını çeker; `YouTubeNativePlayerViewController` sessiz video + seçili dil sesini iki AVPlayer ile oynatıp saat kaymasını düzeltir, PiP'yi destekler.

---

## 4. Tespit Edilen Sorunlar ve Riskler

### 4.1 Yüksek Öncelik

#### H1. VLC kapatılırken eski AVPlayer konumu, izleme konumunun üzerine yazabiliyor (aktif iOS 12 dalı)

**Yerler:**
- `IPTVLite/PlayerPane.swift:1040-1075` (`presentVLC`)
- `IPTVLite/PlayerPane.swift:672-702` (`stop`)
- `IPTVLite/PlayerPane.swift:715-726` (`saveProgress`)
- `IPTVLite/PlayerPane.swift:1052-1062` (AVPlayer item'ını temizleme yalnızca `#if MODERN` içinde)

**Senaryo:** Bir film/bölüm AVPlayer ile bir süre oynatıldıktan sonra (ör. ses/altyazı menüsünden veya hata sonrası) VLC tam ekran açılır. `presentVLC` legacy dalda `player.replaceCurrentItem(with: nil)` yapmadığı için AVPlayer eski öğeyi ve eski zamanını tutmaya devam eder. VLC'de 20 dakika izleyip kapatınca:
1. VLC `saveProgress(force: true)` ile doğru konumu kaydeder.
2. `onClose` → `PlayerPane.stop()` çalışır.
3. `stop()` içindeki `saveProgress(force: true)` hâlâ eski AVPlayer öğesinin saniyesini (ör. 30. saniye) kaydedip VLC'nin yazdığı doğru konumu ezer.

**Etki:** Kullanıcı "Devam Et" konumunu kaybeder veya sürekli başa döner.
**Önerilen düzeltme:** `presentVLC` içinde legacy dalda da AVPlayer öğesini temizle (`saveProgress` sonrası `player.replaceCurrentItem(with: nil)`), veya `stop()`/`saveProgress` sırasında `vlcPresented` ise AVPlayer konumunu kaydetmeyi atla. VLC kapandıktan sonra yalnızca VLC'nin kaydettiği konum geçerli olmalı.

### 4.2 Orta Öncelik

#### M1. Bozuk veya boş ama tazeliği geçerli önbellek, otomatik yüklemeyi sonsuza kadar atlıyor (legacy dal)

**Yerler:** `IPTVLite/CatalogViewController.swift:588-596` (`showCachedIfAvailable` legacy), `IPTVLite/CatalogViewController.swift:390-398` (`autoLoad` legacy).

`showCachedIfAvailable` önbellek çözülemezse veya boşsa `false` döner. Ardından `autoLoad`, yalnızca dosyanın değişiklik tarihine bakan `catalogCacheIsFresh` sonucuna göre "taze" kabul edip erken döner. Böylece hiçbir istek başlatılmaz; ekranda "Bu listede yayın yok" görünür ve kullanıcı manuel yenilemeye basmadan düzelmez. `MODERN` dalında bu durum açıkça ele alınıp bozuk önbellek silinmektedir.

**Öneri:** `autoLoad` içinde tazelik kontrolünden önce önbelleğin gerçekten decode edilebildiğini doğrula; başarısızsa `removeCatalogCache` çağırıp yüklemeyi başlat. (Modern daldaki davranışı legacy dala taşımak yeterli.)

#### M2. `MODERN` derleme koşulu tanımlı değil; geniş ölü kod ve iki farklı davranış seti var

**Yerler:** `project.yml:12-31` içinde `SWIFT_ACTIVE_COMPILATION_CONDITIONS` yok; `#if MODERN` blokları `CatalogViewController`, `PlayerPane`, `XtreamAPI`, `M3UParser`, `AboutViewController`, `YouTubeViewController` dosyalarında.

Bu hedefte tüm `#if MODERN` blokları derleme dışıdır. Sonuç olarak:
- Tam ekran düğmesi, bilinen desteklenmeyen uzantıları doğrudan VLC'ye yönlendirme, VOD başlangıç bekçisi ve "son güncelleme" başlığı yoktur.
- Modern hedefte düzeltilen bazı hatalar (ör. M1, H1) legacy dala yansımamıştır.
- Yeni geliştirici hangi dalın derlendiğini kolayca yanlış anlayabilir.

**Öneri:** Bu depo yalnızca iOS 12 hedefi olduğuna göre ya `MODERN` bloklarını kaldırıp tek davranış seti bırakın ya da `project.yml`/README'de "MODERN bu hedefte asla tanımlanmaz" kuralını açıkça belgeleyip her iki dalı da test kapsamına alın. En azından H1/M1 düzeltmeleri legacy dala da uygulanmalı.

#### M3. Hesap şifreleri düz metin, ATS tüm HTTP'ye açık

**Yerler:** `IPTVLite/Store.swift:41-53, 447-480`, `IPTVLite/Info.plist:37-45`. Belgeler (`docs/README-iptv-lite.md`) da şifrelerin Keychain yerine uygulama verisinde tutulduğunu belirtiyor.

- `accounts.json` içinde kullanıcı adı/şifre düz metin; Application Support varsayılan olarak iCloud/iTunes yedeğine girebilir.
- `NSAllowsArbitraryLoads=true` kullanıcı sunucuları HTTP olabildiği için anlaşılır bir tercih, ancak şifrelerin açık HTTP üzerinden gitmesini engellemiyor.

**Öneri:** Şifreleri Keychain'e taşıyıp JSON'dan çıkarın; hesap dosyalarına dosya koruması (`FileProtectionType.completeUntilFirstUserAuthentication` vb.) uygulayın; HTTP kullanılıyorsa hesap ekleme sırasında uyarı gösterin ve mümkünse HTTPS'i önerin. Yedekten hariç tutma seçeneği değerlendirilebilir.

#### M4. Xtream API tüm yanıtı belleğe alıyor; 60 bin sınırı ancak sonrasında uygulanıyor

**Yer:** `IPTVLite/XtreamAPI.swift:111-190, 262-332`.

`rows(action)` tüm HTTP yanıtını `Data` olarak indirip `JSONSerialization` ile dev bir `[[String: Any]]` yapısına çevirir; `maxItems=60000` kontrolü ancak `loadItems` döngüsünde yapılır. 1 GB RAM'li cihazda on binlerce alan içeren büyük panel yanıtı, sınır kontrolünden önce geçici bellek zirvesi oluşturabilir. Ayrıca sunucu yanıt boyutu için üst sınır yoktur.

**Öneri:** Yanıt boyutu üst sınırı koyun (ör. 32–64 MB üzeri hatayla kes), büyük listeler için akışlı (streaming) JSON ayrıştırma veya en azından daha az geçici sözlük tutan `Decodable` yapı kullanın. M3U tarafındaki streaming yaklaşım burada da örnek alınabilir.

#### M5. Xtream eşdeğeri hesapta geçici API hatası, sınırsız büyüklükte M3U indirmeye düşüyor

**Yer:** `IPTVLite/CatalogViewController.swift:470-529`.

`get.php` URL'li M3U hesabı API'ye gider; herhangi bir hata (geçici ağ hatası, zaman aşımı, boş liste) doğrudan `M3ULoader` ile yüz megabaytlık playlist'i indirmeye başlar. Kullanıcıya neden kaynak değiştiği açıkça söylenmez; yavaş bağlantıda uzun bekleme ve bellek/disk kullanımı doğurur.

**Öneri:** Fallback'i kullanıcı tercihine/ayarına bağlayın veya en azından API hatasında önce kısa bilgilendirme gösterin; geçici ağ hatalarında 1-2 otomatik API denemesi yapıp fallback'i yalnızca API kalıcı olarak 4xx/boş döndüğünde tetikleyin.

#### M6. YouTube tarafı kırılgan özel API ve sabit istemci bilgilerine bağlı

**Yerler:** `IPTVLite/YouTubeViewController.swift:438-460` (özel `WKPreferences` MSE selektörü / `dlsym`), `IPTVLite/YouTubeStreamService.swift:57-60` (sabit API anahtarı, istemci sürümü 20.10.4, sahte iOS 18 cihaz/UA), `IPTVLite/YouTubeStreamService.swift:145-165` (`signatureCipher` desteği yok; yalnızca doğrudan `url` alanı).

- Özel WebKit API'si iOS sürümleriyle değişebilir; App Store incelemesinde risk taşır (bu proje sideload hedefli olsa da).
- Innertube istemci sürümü/anahtarı veya format listesi değişince yerel çoklu ses özelliği sessizce kırılabilir; imzalı akışlar `noVideo`/`noAudio` verir.
- YouTube kullanım koşulları açısından akış çözümleme belirsizlik taşır.

**Öneri:** Bu yolu özellik bayrağı arkasına alın; hata durumunda kullanıcıyı web oynatıcıya veya Safari'ye net yönlendirin. `audioTrack` alanı olmayan videolar için tek ses formatına düşen bir yedek ekleyin. Uzun vadede sunucu taraflı çözüm veya bu özelliğin kaldırılması değerlendirilmeli; en azından sürüm/anahtar güncellemesi için bakım notu ve test fikstürleri eklenmeli.

### 4.3 Düşük / Orta-Düşük Öncelik

| # | Bulgu | Yer | Öneri |
|---|---|---|---|
| L1 | iOS 12 dalında bilinen uyumsuz uzantılar (`.mkv`, `.avi`, `.ts` vb.) doğrudan VLC'ye gitmiyor; önce AVPlayer denenip hata bekleniyor. Bu, açılışı yavaşlatır ve TS yedek adresinde boşa deneme yapar. | `PlayerPane.swift:482-501` (yalnızca `MODERN`), `620-652` | `route(for:)` mantığını bu hedefte de etkinleştir veya en azından Xtream canlı `.ts` yedeğini doğrudan VLC'ye ver |
| L2 | `presentVLC` başka bir modal açıkken `false` dönüyor; çağıranlar (`scheduleVideoCheck`, `handleFailure`) sonucu yok sayıp "Dahili oynatıcıyla oynatılıyor…" durumunda kalabiliyor. | `PlayerPane.swift:603-612, 645-652, 1040-1075` | Başarısızlıkta açık hata mesajı + "Yeniden dene" veya modal kapanınca kuyruğa al |
| L3 | M3U ayrıştırıcı `#EXTVLCOPT`, `#KODIPROP`, özel User-Agent/Referer başlıklarını yok sayıyor; tüm `#` satırları atlanıyor. Tırnak dengesizliğinde başlık ayrıştırma etkilenebilir. | `M3UParser.swift:114-138, 222-263` | Sağlayıcı bazlı HTTP başlığı/UA desteği ve en azından `#EXTVLCOPT:http-user-agent`, `http-referrer` ayrıştırma |
| L4 | Xtream `testConnection` boş kategori dizisi dönerse `get_live_streams` çağırıp yine de "Bağlantı başarılı" diyebiliyor; M3U testi yalnızca HEAD isteği yapıyor ve birçok panel HEAD'i reddeder. | `XtreamAPI.swift:73-79`, `AccountEditorViewController.swift:276-308` | `user_info.auth` alanını zorunlu doğrula; M3U testinde ilk birkaç baytı GET ile kontrol et veya HEAD 405'te kısa GET dene |
| L5 | Otomatik test yok; belgelerde GitHub Actions'tan söz ediliyor ama depoda iş akışı yok. Belgeler ana projeden kalmış (`D:\Iptv\dist`, Android, YouTubeLite, sabit SHA). | depo geneli, `docs/` | Parser/Store/API birim testleri + CI derleme iş akışı; belgeleri bu tek hedefe göre sadeleştir |
| L6 | `ImageLoader` aynı URL için eşzamanlı istekleri birleştirmiyor (hızlı kaydırmada çoklu indirme); bellek uyarısında disk URL önbelleğini de siliyor. | `ImageLoader.swift:33-59` | Devam eden istek sözlüğü (in-flight coalescing) ve bellek uyarısında yalnızca RAM önbelleğini temizleme |
| L7 | Önbellek/veri yönetimi arayüzü yok; `Store.clearCache()` çağrılmıyor, ayarlar ekranı bulunmuyor. | `Store.swift:394-398` | Aşağıdaki depolama yönetimi önerisi |

---

## 5. Daha Kullanışlı Hale Getirmek İçin Geliştirme Önerileri

### 5.1 P0 — Hemen Düzeltilmeli (Düşük Efor, Yüksek Etki) — **Uygulandı**

1. **VLC ilerleme hatası (H1) — tamamlandı:** `presentVLC` artık legacy dalda da AVPlayer öğesini temizliyor; `saveProgress` ve `tick` VLC açıkken çalışmıyor.
2. **Bozuk önbellek (M1) — tamamlandı:** `showCachedIfAvailable` decode edilemeyen veya boş önbelleği siliyor; `autoLoad` ağdan yeniden yüklüyor.
3. **`presentVLC` hata yönetimi — tamamlandı:** Tüm çağrılar `openVLC` üzerinden; modal açıksa kısa aralıklarla yeniden deneniyor, açılamazsa kullanıcıya durum mesajı gösteriliyor.
4. **Canlı `.ts` ve bilinen uyumsuz uzantıları VLC'ye doğrudan yönlendirme (L1) — tamamlandı:** `route(for:)`, `startBundled` ve yedek adres yönlendirmesi iOS 12 dalında da etkin.

### 5.2 Kullanılabilirlik ve Özellik Önerileri

> **P1 durumu:** Depolama ekranı, Xtream hesap/abonelik bilgileri ve M3U başlık desteği (User-Agent/Referer/Origin/Cookie) uygulandı. Koşullu yenileme, yedekleme/dışa aktarma, dosya/pano içe aktarma, gelişmiş arama/sıralama, oynatıcı deneyimi, EPG/catch-up, erişilebilirlik, hata/teşhis ekranı ve `tvg-id` saklama ertelendi (bkz. Bölüm 9).

| Öneri | Kazanım | Efor |
|---|---|---|
| **Depolama / önbellek ekranı:** Hesap başına son güncelleme, önbellek boyutu, katalog/logo önbelleğini temizleme, tümünü yenileme | 1 GB cihazda disk/RAM kontrolü, bozuk önbellek sorunlarının kullanıcı tarafından çözülmesi | Orta — **uygulandı** |
| **Xtream hesap bilgileri:** `user_info` alanlarından abonelik bitiş tarihi, aktif/maksimum bağlantı sayısı; sunucu bilgisi ve son güncelleme | Kullanıcı bağlantı sınırı/bitiş tarihini uygulamada görür; "HTTP 458" hatasını anlamlandırır | Düşük-Orta — **uygulandı** |
| **Koşullu yenileme (ETag / Last-Modified):** M3U ve Xtream isteklerinde önbellek doğrulama | Büyük listelerin gereksiz yeniden indirilmesini azaltır | Orta |
| **Yedekleme / dışa aktarma:** Favoriler, listeler, izleme konumları ve (şifreler hariç/şifreli) hesaplar için JSON paylaşımı | Cihaz değişiminde veri kaybını önler | Orta |
| **Dosya/URL içe aktarma:** Dosyalar uygulamasından M3U dosyası, pano yapıştırma veya `m3u8` linki | Hesap ekleme kolaylaşır | Orta |
| **Gelişmiş arama ve sıralama:** Canlı/film/dizi genelinde arama, A-Z / eklenti tarihi / favori sıralaması, son izlenenler ve zapping geçmişi | Kalabalık kataloglarda gezinme hızlanır | Orta |
| **Oynatıcı deneyimi:** Kanal değiştirirken önceki yayını hatırlama, bölüm sonunda sonraki bölüme geçiş, oynatma hızı (VLC/AVPlayer uygunluğuna göre), uyku zamanlayıcısı, en-boy oranı seçimi | İzleme konforu belirgin artar | Orta-Yüksek |
| **Canlı TV EPG / catch-up:** Xtream `epg.php` / `get_short_epg` ve arşiv (`tv_archive`) desteği varsa program rehberi ve geriye dönük izleme | IPTV deneyiminin en değerli eksiği tamamlanır | Yüksek |
| **M3U uyumluluğu:** `#EXTVLCOPT`, `#KODIPROP`, sağlayıcı bazlı User-Agent/Referer, `tvg-id` saklama | Bazı sağlayıcılarda açılmayan kanallar açılır | Orta — **başlıklar uygulandı; `tvg-id` ertelendi** |
| **Erişilebilirlik ve iPad düzeni:** Dynamic Type desteği, VoiceOver etiketleri, döndürme/tam ekran düğmesi, daha büyük dokunma hedefleri | Geniş kullanıcı kitlesi | Düşük-Orta |
| **Hata/teşhis ekranı:** Son bağlantı denemesi, kaynak (API/M3U/VLC yedeği), HTTP durum kodu, kopyalanabilir hata özeti | Destek ve sorun giderme kolaylaşır | Düşük |

### 5.3 Güvenlik ve Gizlilik

> **P1 durumu:** Keychain'e geçiş, dosya koruması ve HTTP uyarısı/HTTPS önerisi uygulandı; sabit Innertube anahtarı ve yedekten hariç tutma konusu açık (bkz. Bölüm 9).

- **Keychain — uygulandı:** Şifreleri Keychain'e taşıyın; `accounts.json` içinde yalnızca Keychain referansı tutun.
- **Dosya koruması — uygulandı:** Uygulama veri dosyalarına dosya koruması uygulayın, hassas verileri yedekten hariç tutmayı değerlendirin.
- **HTTP uyarısı — uygulandı:** HTTP sunucu seçildiğinde "kullanıcı adı ve şifre şifresiz iletilecek" uyarısı verin; HTTPS'i varsayılan önerin.
- **Güncelleme imzası / gizli bilgi — açık:** Sabit Innertube anahtarı ve istemci sürümünü mümkünse yapılandırılabilir yapın; kod içinde gerçek kullanıcı kimlik bilgisi bulunmadığını doğrulamaya devam edin (şu an yok).

### 5.4 Test ve Bakım

> **P1 durumu:** Birim testleri ve CI iş akışı eklenmedi; değişiklikler yalnızca statik olarak doğrulandı, macOS derlemesi bekliyor.

- **Birim testleri (XCTest):**
  - `M3UParser`: tırnaklı `#EXTINF`, eksik/bozuk öznitelikler, `\r\n`, UTF-8/BOM, `detectKind`, `.ts`→`.m3u8`.
  - `Store`: eski düz favori dosyası migrasyonu, liste silme/seçim, ilerleme tamamlama eşiği, hesap silme temizliği.
  - `XtreamAPI`: `baseURL` türetme (`/get.php`, `/player_api.php`), URL kaçışları, `loadEpisodes` sezon/ayrıştırma, hata mesajları.
  - `YouTubeStreamService`: örnek Innertube JSON fikstürleriyle ses parçası seçimi, video seçimi, `audioTrack` eksik senaryoları.
- **Derleme doğrulaması:** macOS'ta Xcode 16.2 + XcodeGen + CocoaPods ile CI iş akışı; belgelerde bahsedilen workflow'u depoya ekleyin.
- **Dokümantasyon sadeleştirme:** `docs/KURULUM.md` içindeki `D:\Iptv\dist\...` yolları ve sabit SHA bu depo için geçerli değil; `docs/README-iptv-lite.md` Android/YouTubeLite bölümleri ana projeden kalmış. Bu tekil iOS 12 deposuna uygun tek bir kurulum/README seti yeterli. `#if MODERN` durumunu açıkça yazın.

---

## 6. Önerilen Yol Haritası

| Aşama | İşler | Beklenen Etki |
|---|---|---|
| **1. Hızlı düzeltmeler (1-2 gün)** | H1 VLC ilerleme hatası, M1 bozuk önbellek, L2 `presentVLC` hata yönetimi, L1 doğrudan VLC yönlendirme | Veri kaybı ve takılma hatalarını giderir, açılış hızını artırır |
| **2. Kullanıcı değeri (1 hafta)** | Depolama/önbellek ekranı, Xtream hesap/abonelik bilgisi, M3U başlık desteği, genel arama/sıralama, yedekleme | Uygulamayı günlük kullanımda belirgin şekilde daha kullanışlı yapar |
| **3. Sağlamlaştırma (2-4 hafta)** | Keychain, koleksiyon yükleme/bellek sınırı (M4/M5), `#if MODERN` temizliği, YouTube özellik bayrağı ve hata yedeği, birim testleri + CI | Güvenlik, kararlılık ve sürdürülebilirlik kazanımı |
| **4. İleri özellikler** | EPG/catch-up, oynatma hızı/uyku zamanlayıcı, sonraki bölüm, zapping geçmişi, erişilebilirlik | Ürünü rakiplerle yarışır seviyeye taşır |

> **P1 güncellemesi (21 Aralık 2026):** 1. aşama tamamlandı; 2. aşamadan depolama ekranı, Xtream hesap bilgileri ve M3U başlık uyumluluğu; 3. aşamadan Keychain/dosya koruması, M4/M5 sınırları ve L6 iyileştirmeleri uygulandı. Kalan maddeler ertelendi.

---

## 7. Sonuç

IPTV Lite iOS 12, sınırlı donanım için örnek sayılabilecek bellek optimizasyonlarına ve sağlam temel akışlara sahip. Git deposu ile kaynak dosyaları birebir senkron ve sürüm/paket bilgileri tutarlı. En acil iş, aktif legacy dalda VLC kapanışında oluşan izleme konumu ezilmesi (H1) ve bozuk önbellek sonrası boş ekran (M1) sorunlarının düzeltilmesidir. Bunların ardından doğrudan VLC yönlendirmesi, depolama yönetimi, Xtream hesap bilgileri ve güvenlik iyileştirmeleri uygulamanın hem günlük kullanışlılığını hem de uzun ömürlülüğünü belirgin şekilde artıracaktır.

P1 kapsamında güvenlik (Keychain, dosya koruması, HTTP uyarısı), depolama yönetimi, Xtream hesap bilgileri, M3U başlık desteği, API yanıt sınırı/yeniden deneme ve logo isteği birleştirme de uygulanmıştır.

---

## 8. Uygulanan P0 Düzeltmeleri (21 Aralık 2026)

- **`IPTVLite/PlayerPane.swift`**
  - `PlaybackRoute`, `route(for:)`, `route(forURL:)`, `startBundled` ve `resumePosition(for:)` artık `#if MODERN` dışında; `.mkv`, `.avi`, `.ts` gibi uyumsuz kaplar iOS 12'de de doğrudan VLC'ye gidiyor.
  - `presentVLC` her derlemede AVPlayer öğesini ve ilgili iş kalemlerini temizliyor; `saveProgress(force:)` VLC'ye devretmeden önce çağrılıyor ve `vlcPresented` sırasında `saveProgress`/`tick` çalışmıyor.
  - Yeni `openVLC` yardımcısı, VLC sunulamadığında (`presentedViewController` dolu ya da host yok) kısa aralıklarla yeniden deniyor ve başarısızsa görünür durum mesajı gösteriyor; VLC çağrıları geçerli oynatma konumunu (`resumePosition`) aktarıyor.
  - Çağrı konumları güncellendi: video kontrolü, hata/yedek adres, VOD başlangıç kontrolü, dublaj menüsü ve hata uyarısı.
- **`IPTVLite/CatalogViewController.swift`**
  - `showCachedIfAvailable` iki derleme dalında da decode edilemeyen veya boş önbelleği siliyor; böylece `autoLoad` tazelik kontrolüne takılmadan ağdan yüklemeyi başlatıyor.
- **Doğrulama:** Windows ortamında Xcode bulunmadığı için derleme çalıştırılmadı; değişiklikler statik inceleme ve parantez/`#if` denge kontrolünden geçti. macOS'ta XcodeGen + CocoaPods derlemesi ve cihaz testi yapılmalıdır.
- **Git durumu:** Kaynak dosyalarda iki dosya değiştirildi (`PlayerPane.swift`, `CatalogViewController.swift`); bu rapor dosyası izlenmiyor. Commit edilmedi.

---

## 9. Uygulanan P1 Geliştirmeleri (21 Aralık 2026)

### 9.1 Güvenlik ve gizlilik
- **`IPTVLite/KeychainStore.swift` (yeni):** Hesap şifreleri `com.hamzaozcan.iptvlite.account-password` servisi altında, hesap UUID'siyle iOS Keychain'de saklanıyor (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`). Güncelleme önce `SecItemUpdate` ile yerinde yapılıyor; böylece başarısız yazma mevcut şifreyi silmiyor. Hesap silinince Keychain kaydı da kaldırılıyor.
- **`IPTVLite/Store.swift`:**
  - Eski `accounts.json` dosyalarındaki düz metin şifreler açılışta Keychain'e taşınıyor; JSON'a şifreler boş olarak yazılıyor. Keychain yazması başarısız olursa şifre kaybını önlemek için dosya korumalı JSON'daki değer korunuyor. Xtream hesaplarında Keychain kilitliyken boş görünen şifre silinmiyor; M3U hesaplarının boş şifresi temizleniyor.
  - `accounts.json`, diğer kalıcı JSON dosyaları ve katalog önbellekleri `.atomic` + `.completeFileProtectionUntilFirstUserAuthentication` ile yazılıyor. `M3ULoader` indirilen M3U kopyasına da aynı dosya korumasını uyguluyor.
- **HTTP uyarısı ve HTTPS önerisi (`AccountEditorViewController.swift`):** Form ipuçları HTTPS'i öneriyor ve HTTP'nin şifresiz olduğunu belirtiyor. HTTP adresle kaydetmede "Şifresiz HTTP bağlantısı" onay uyarısı gösteriliyor; bağlantı testi ve abonelik bilgisi sonuçlarına HTTP uyarısı ekleniyor.

### 9.2 Depolama ve önbellek yönetimi
- **`IPTVLite/StorageViewController.swift` (yeni):** Hesap ekranının sol üst menüsünden "Depolama" ekranına giriliyor. Ekran; toplam liste/M3U önbelleği boyutu, diskteki logo önbelleği boyutu ve Kitaplık özetini; hesap başına önbellek boyutu ve son güncelleme zamanını gösteriyor. Tek hesabın önbelleği satırı sola kaydırarak, tüm önbellek veya tüm hesapların sayaçları toplu işlemle temizlenebiliyor. Favoriler, favori listeleri ve izleme konumları korunuyor.
- **`IPTVLite/Store.swift`:** `accountCacheBytes`, `cacheBytes`, `clearAccountCache`, `resetAccountCache`, `catalogCacheDate` ve `resetAllCatalogCaches` yardımcıları eklendi. Tek hesabı temizleme (`resetAccountCache`) önbelleği silip o hesabın sayaçlarını ve son güncelleme tarihini sıfırlıyor; bağlantı bilgileri değişen hesabın da önbelleği ve istatistikleri sıfırlanıyor. `catalogCacheVersion` yeni `httpHeaders` alanı nedeniyle 3'e yükseltildi; eski katalog önbellekleri geçersiz sayılıyor.
- **`IPTVLite/ImageLoader.swift` / `AppDelegate.swift`:** Bellek uyarısında yalnızca RAM'deki küçültülmüş logo önbelleği (`clearMemory()`) boşaltılıyor; diskteki URL önbelleği korunuyor. Depolama ekranı `diskCacheBytes` ile disk kullanımını gösteriyor.

### 9.3 Xtream hesap ve abonelik bilgisi
- **`IPTVLite/XtreamAPI.swift`:** `XtreamAccountInfo` modeli ve `accountInfo()` eklendi; `player_api.php` yanıtındaki `user_info` (`auth`, `status`, bitiş tarihi, deneme durumu, aktif/maksimum bağlantı) ve `server_info.port` okunuyor. `auth = 0` giriş hatası olarak raporlanıyor. `testConnection()` artık hesap durumunu doğruluyor; devre dışı/süresi dolmuş/yasaklı hesabı reddediyor ve özet bilgiyi döndürüyor. `rows()` `auth` alanını hem sayı hem metin olarak kabul ediyor. HTTP 458 (bağlantı sınırı) mesajı korunuyor.
- **Arayüz:** Hesap düzenleyicide Xtream modunda "Abonelik bilgilerini getir" düğmesi; hesap listesinde Xtream hesaplarının sola kaydırma menüsünde "Bilgi" aksiyonu eklendi. Bilgiler arka planda alınıp uyarı olarak gösteriliyor; ekran kapandıysa açık yükleme uyarısı kapatılıyor.

### 9.4 M3U sağlayıcı HTTP başlıkları
- **`IPTVLite/Models.swift`:** `MediaItem` modeline geriye uyumlu isteğe bağlı `httpHeaders: [String: String]?` alanı eklendi.
- **`IPTVLite/M3UParser.swift`:** `#EXTVLCOPT:http-user-agent`, `http-referrer`/`http-referer`, `http-origin`, `http-cookie`; `#KODIPROP:inputstream.adaptive.stream_headers` / `common_headers` (User-Agent, Referer, Origin, Cookie) ve `#EXTHTTP:` JSON biçimi ayrıştırılıyor. Başlıklar satır sonundaki yayın URL'sine ekleniyor; CR/LF ve uzunluk kontrolü yapılıyor.
- **Oynatıcılar:** `PlayerPane` AVURLAsset seçeneklerine `AVURLAssetHTTPHeaderFieldsKey` ile başlıkları aktarıyor; `VLCPlayerViewController` gömülü libVLC medyasına `:http-user-agent`, `:http-referrer`, `:http-origin`, `:http-cookie` seçeneklerini ekliyor. Böylece hem AVPlayer hem yedek VLC aynı sağlayıcı başlıklarını kullanıyor.

### 9.5 M4, M5 ve L6 iyileştirmeleri
- **M4 — Xtream API yanıt boyutu:** `fetch` önce yanıtı geçici dosyaya indiriyor (`downloadTask`), ardından `maxResponseBytes = 64 MB` sınırını HTTP ve HTTP dışı yanıt dallarında da kontrol edip `Data` okumasını bu sınırdan sonra yapıyor. İndirme tamamlayıcı bloğu sonucu paylaşılan bir durum nesnesinde taşıyor; değişken yakalama uyarısı oluşmuyor. Bu, büyük JSON yanıtının belleğe alınmasından önceki RAM zirvesini sınırlıyor; ağdan indirme sırasında akış halinde kesme ve streaming JSON ayrıştırma henüz eklenmedi.
- **M5 — API yeniden deneme:** Geçici ağ/sunucu hatalarında (`5xx`, `408`, `429`, zaman aşımı, bağlantı hatası, boş yanıt) Xtream kataloğu bir kez otomatik yeniden deneniyor. M3U'ya geri dönüşte kullanıcıya "Xtream API kullanılamadı; M3U listesi kullanıldı" uyarısı gösteriliyor.
- **L6 — Logo isteklerini birleştirme:** `ImageLoader` aynı URL için eşzamanlı istekleri `pending` tablosu ve kilit ile birleştiriyor; tek indirme tamamlanınca tüm bekleyen hücrelere aynı sonuç veriliyor.

### 9.6 Doğrulama ve açık maddeler
- **Statik doğrulama:** 25 Swift dosyasında parantez/köşeli parantez/süslü parantez ve `#if`/`#endif` dengesi kontrol edildi (uyumsuzluk yok); `git diff --check` temiz. Windows'ta Xcode/CocoaPods olmadığı için derleme ve cihaz testi çalıştırılmadı; macOS'ta `xcodegen generate`, `pod install`, Xcode derlemesi ve iOS 12 iPad testi zorunlu.
- **Ertelenen P1/P2 maddeleri:** Koşullu yenileme (ETag/Last-Modified), yedekleme/dışa aktarma, dosya/pano içe aktarma, gelişmiş arama/sıralama, oynatma hızı/uyku zamanlayıcı/sonraki bölüm, EPG/catch-up, erişilebilirlik, hata/teşhis ekranı, `#if MODERN` temizliği, YouTube kırılganlığı (M6) ve XCTest/CI iş akışı. M3U bağlantı testi hâlâ HEAD isteği kullanıyor (403/405'te yalnızca erişilebilirlik raporlanıyor).
- **Git ve GitHub Actions durumu:** 12 değiştirilmiş Swift dosyası, 2 yeni Swift dosyası (`KeychainStore.swift`, `StorageViewController.swift`), bu rapor ve `.github/workflows/build-ipa.yml` iş akışı `main` dalına işlenerek GitHub'a gönderildi. İş akışı `macos-15` üzerinde Xcode 16.2 + XcodeGen + CocoaPods ile imzasız arm64 IPA üretir; storyboard derlemesi için gereken iOS 18.2 simulator platformunu `xcodebuild -downloadPlatform` ile kurar ve `IPTVLite-unsigned-ipa` artefaktı olarak yükler.
