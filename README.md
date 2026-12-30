# Pano

Pano, macOS menü çubuğunda çalışan yerel bir pano geçmişi uygulamasıdır. Kopyaladıklarını ekranın altındaki kartlarda görür, arar ve kullandığın uygulamaya geri yapıştırırsın.

![Pano’nun koyu renkli geçmiş paneli](docs/pano.png)

## Kurulum

Pano, macOS 14 ve üzerindeki Apple Silicon ve Intel Mac’lerde çalışır.

- [GitHub sürümleri](https://github.com/metealpkarvan/pano/releases) sayfasındaki ZIP arşivini aç ve Pano’yu **Uygulamalar** klasörüne taşı. Hazır paket yerel olarak imzalanmıştır. Apple Developer ID imzası ve noter onayı bulunmadığından Gatekeeper, indirilen paketi engelleyebilir.
- Kaynak koddan kurmak için Xcode Command Line Tools yüklü bir Mac’te depo dizininden şu komutları çalıştır:

```sh
./build.sh
open .build/Pano.app
```

Derleme çıktısı `.build/Pano.app` yolundadır. Uygulama menü çubuğunda görünür. Pano’yu güncellerken uygulamadan çıkıp yeni paketi aynı konuma taşıyabilirsin.

## Kullanım

| İşlem | Kısayol veya konum |
| --- | --- |
| Geçmişi aç | **⌘⇧V** veya menü çubuğundaki Pano simgesi |
| Ara | **⌘F**. Arama sözcükleri içerik, dosya adı ve kaynak uygulamayla eşleşir. |
| Türe göre filtrele | Panelin sağ üstündeki filtre düğmesi |
| Kartlar arasında gezin | **← →**, **Home** veya **End** |
| Bir kartı yapıştır | Karta tıkla ya da seçip **Enter**’a bas |
| Kartı sistem panosuna al | **⌘C** veya kart menüsündeki **Panoya al** |
| Kartı sabitle veya sil | Kartın sağ tık menüsü |
| Tüm geçmişi sil | Sağ üstteki çöp kutusu. Onay, sabitlenenleri de kapsar. |
| Kaydı duraklat veya sürdür | Panelin sağ üstündeki duraklatma düğmesi |

**Güncel** rozeti sistem panosuyla eşleşen kartı gösterir. Uygulama metin ve zengin metin, bağlantı, görsel, video, PDF ve dosya gibi pano türlerini saklar. Finder dosyaları mümkün olduğunda arşive kopyalanır. Bir dosya kaynak konuma bağlıysa panelde bir uyarı simgesi görünür.

### Önizleme ve yapıştırma

- Kopyalama sonrası açılan önizlemeyi hemen kapatmak için panelin dışına tıkla. Aynı tıklama arkadaki uygulamada da çalışır.
- **Ayarlar** penceresini paneldeki dişliden veya menü çubuğu simgesinin sağ tık menüsünden açabilirsin. Ekran önizlemesini ve fiziksel Touch Bar önizlemesini ayrı ayrı açıp kapatabilirsin. Süre **1–15 saniye** arasında seçilebilir ve varsayılan süre **2 saniyedir**. İmleç ekran panelinin üzerindeyken panel açık kalır.
- **⌘V ile geçmişten seçim yap** açıksa ⌘V üç saniyeliğine kart seçmene olanak verir. Bir kart seçtiğinde yalnızca o öğe yapıştırılır. Süre dolduğunda veya ikinci kez ⌘V’ye bastığında güncel içerik yapıştırılır. **Esc** bekleyen işlemi iptal eder. Bu ayarı kapattığında ⌘V doğrudan yapıştırır.
- Otomatik yapıştırma için panelde **Yapıştırma izni** üzerinden Erişilebilirlik iznini ver. macOS, ⌘V paneli için Giriş İzleme izni de isteyebilir. Uygulama menülerindeki Yapıştır komutu macOS’un varsayılan davranışını kullanır.
- Fiziksel Touch Bar önizlemesi macOS’un sürüme bağlı bir sistem arayüzünü kullanır. Ekran paneli Touch Bar donanımı bulunmayan Mac’lerde de çalışır.

## Geçmiş ve gizlilik

Arşiv `~/Library/Application Support/Pano/History` altında, ayarlar macOS kullanıcı tercihlerinde saklanır. Pano’nun kullanım akışı için ağ bağlantısı, hesap veya bulut depolama gerekmez. Kaynak uygulamanın gizli, geçici veya otomatik üretilmiş olarak işaretlediği öğeler arşivlenmez. İçerik ve biçim desteği, kaynak uygulamanın panoya sunduğu ve hedef uygulamanın kabul ettiği türlere bağlıdır.

**Ayarlar → Otomatik sil** bölümünde **Kapalı**, **1 saat**, **3 saat**, **12 saat** veya **1 gün** seçebilirsin. Varsayılan **Kapalı** ayarıdır. Seçilen süre kopyalama anından hesaplanır ve sabitlenenler dahil mevcut geçmişe uygulanır.

## Geliştirme

Uygulama SwiftUI ve AppKit ile yazılmıştır. Derleme üçüncü taraf paket gerektirmez. Geçici bir arşiv ve ayrı bir test panosu kullanan regresyon testleri şunlarla çalıştırılır:

```sh
./Tests/run.sh
```

GitHub Actions arşiv testlerini çalıştırır, uygulamayı derler ve paketin her iki mimariyi içerdiğini doğrular.
