# IDLIX: Android, Android TV, iOS, macOS, Windows & Linux 🎬📺📱💻

<p align="center">
  <img src="https://cdn.abdilah.id/uploads/com.idlix.tv_and_com.idlix.mobile-preview.png">
</p>

<p align="center">
  <a href="https://saweria.co/everydaysammmy" target="_blank">
    <img src="https://img.shields.io/badge/☕_Buy_Me_a_Coffee-Saweria-faad14?style=for-the-badge" alt="Buy Me a Coffee (Saweria)" />
  </a>
</p>

> ☕ **Dukungan & Kontribusi:** Suka dengan proyek ini? Anda dapat mendukung pengembangan aplikasi ini melalui [**Saweria: Buy me a coffee**](https://saweria.co/everydaysammmy).

---

### 📑 Index
* [Fitur Utama](#fitur-utama)
* [Struktur Direktori](#struktur-direktori)
* [Panduan Build](#panduan-build)
* [Membuat File Rilis](#file-rilis)
* [Download Release](#download-release)
* [FAQ](#faq)
* [Keamanan & Lisensi](#keamanan-lisensi)

---

Aplikasi streaming film dan serial TV IDLIX, dibuat dengan **Flutter** dari satu basis kode:

| Versi            | Tampilan                                | ID aplikasi        |
|------------------|-----------------------------------------|--------------------|
| Android Mobile   | Layar sentuh, smartphone & tablet       | `com.idlix.mobile` |
| Android TV       | Remote D-pad, layar TV                  | `com.idlix.tv`     |
| macOS            | Tampilan mobile, dengan mouse & keyboard | `com.idlix.macos`  |
| Windows          | Tampilan mobile, dengan mouse & keyboard | -                 |
| Linux            | Tampilan mobile, dengan mouse & keyboard | `com.idlix.linux`  |
| iOS              | Tampilan mobile                         | `com.idlix.idlix`  |
| Samsung TV       | Aplikasi uji, memutar video dari ponsel | `IdlixProbe`       |

---

<a id="fitur-utama"></a>
## 🌟 Fitur Utama

### 📱 Mobile & 💻 Desktop
* Lima tab: *Home*, *Movies*, *Series*, *Search*, dan *Library*.
* Banner utama, *Lanjutkan Menonton*, dan grid dengan filter genre/sorting.
* Player inline yang bisa diperbesar ke layar penuh.
* Ketuk dua kali untuk mundur/maju, geser vertikal untuk kecerahan & volume, dan geser timeline.
* **Picture-in-Picture** (Android).
* Unduhan untuk ditonton offline.
* **Kirim ke TV**: mengirim video ke [aplikasi uji Samsung TV](tizen_probe/README.md) di Wi-Fi yang sama.
* Tombol keyboard di macOS, Windows, dan Linux: spasi (putar/jeda), panah kiri/kanan (10 detik), `F` (layar penuh), `Esc` (keluar layar penuh).

### 📺 Android TV
* Navigasi samping, banner utama, dan baris kategori yang dikendalikan dengan remote.
* *Lanjutkan Menonton* dengan progress bar.

### Semua versi
* Subtitle bawaan (Indonesia & English) dan pencarian subtitle lewat SubDL.
* Tampilan subtitle dan player yang bisa diatur.
* Pengaturan DNS dan API Key SubDL.
* Bahasa Indonesia dan English, mengikuti bahasa perangkat.

---

<a id="struktur-direktori"></a>
## 📁 Struktur Direktori

```
flutter_app/                 # Aplikasi untuk semua platform
├── lib/                     # Kode aplikasi (lihat flutter_app/README.md)
├── android/  ios/  macos/  windows/  linux/   # Proyek per platform
├── test/                    # Pengujian
├── integration_test/        # Pengujian player dan pemeriksaan keamanan di perangkat
└── tools/release.sh         # Membuat semua file rilis
tizen_probe/                 # Aplikasi uji untuk Samsung TV (Tizen)
PANDUAN_INSTALASI_TV.md      # Panduan pasang di Android TV untuk pengguna awam
```

---

<a id="panduan-build"></a>
## 🛠️ Panduan Build

Butuh Flutter 3.50 atau lebih baru dan JDK 17-21. Xcode hanya untuk iOS dan macOS.

```bash
cd flutter_app
flutter pub get
flutter test

flutter run --flavor mobile     # smartphone / tablet Android
flutter run --flavor tv         # Android TV
flutter run -d macos            # Mac
```

Untuk Windows dan Linux, jalankan `tools/desktop_video.sh` sekali lebih dulu. Skrip itu menambahkan pemutar video desktop ke `pubspec.yaml`; perubahannya jangan di-commit.

Memasang ke Android TV lewat ADB:

```bash
adb connect 192.168.x.x:5555
flutter run --flavor tv
```

> **Perangkat Xiaomi / MIUI / HyperOS**: aktifkan **Install via USB** di *Developer Options*, lalu tekan **Install / Allow** saat diminta di ponsel.

---

<a id="file-rilis"></a>
## 📦 Membuat File Rilis

Di Mac:

```bash
flutter_app/tools/release.sh
```

File Windows dan Linux dibuat dan diuji oleh [GitHub Actions](.github/workflows/desktop.yml) setiap kali `flutter_app/` di-push. Unduh dari bagian *Artifacts*.

Hasilnya ada di `flutter_app/dist/`:

| File                   | Untuk                              |
|------------------------|------------------------------------|
| `com.idlix.mobile.apk` | Smartphone & tablet Android        |
| `com.idlix.tv.apk`     | Android TV / Google TV             |
| `com.idlix.ios.ipa`    | iPhone & iPad, belum ditandatangani |
| `com.idlix.macos.dmg`  | Mac, Apple Silicon dan Intel       |
| `com.idlix.windows.zip` | Windows 64-bit                    |
| `com.idlix.linux.tar.gz` | Linux 64-bit (x64)               |
| `com.idlix.tizen.wgt`  | Aplikasi uji Samsung TV, belum ditandatangani |
| `SHA256SUMS.txt`       | Checksum, dibuat saat rilis        |

Agar APK bisa memperbarui aplikasi yang sudah terpasang, keystore rilis yang sama harus diisi di `local.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). Tanpa itu, APK ditandatangani dengan kunci debug dan jangan dipublikasikan.

---

<a id="download-release"></a>
## Download Release

Lihat [halaman rilis](https://github.com/samdgea/idlix-androidtv/releases).

**Mac:** buka file `.dmg` lalu seret IDLIX ke Applications. Aplikasi ini belum disahkan oleh Apple, jadi macOS akan memblokirnya saat pertama dibuka. Buka **System Settings > Privacy & Security**, lalu pilih **Open Anyway**.

**Windows:** ekstrak file `.zip`, lalu buka `idlix.exe`. Jika SmartScreen muncul, pilih **More info > Run anyway**. Butuh WebView2, yang sudah ada di Windows 11.

**Linux:** ekstrak file `.tar.gz`, lalu jalankan `idlix/idlix`. Butuh WebKitGTK 4.1 (`libwebkit2gtk-4.1-0` di Ubuntu dan Debian).

**iPhone & iPad:** file `.ipa` harus ditandatangani dengan Apple ID Anda sendiri, misalnya lewat AltStore atau Sideloadly.

**Samsung TV:** ini aplikasi uji. File `.wgt` harus ditandatangani dengan sertifikat Samsung Anda sendiri; lihat [panduannya](tizen_probe/README.md).

---

<a id="faq"></a>
## ❓ Frequently Asked Questions (FAQ)

<a id="faq-403"></a>
### ⚠️ Mengalami Error HTTP 403 (Forbidden)?
Dikarenakan Idlix sering mengubah Backend API Websitenya, untuk sementara menunggu untuk perbaikan aplikasi

---

<a id="keamanan-lisensi"></a>
## 🔒 Keamanan & Lisensi

* File sensitif seperti `local.properties`, keystore (`*.jks`), dan credential dilindungi di [`.gitignore`](.gitignore).
* Proyek ini dibuat untuk keperluan edukasi dan riset streaming HLS lintas platform.
