# IDLIX: Android, Android TV, iOS & macOS 🎬📺📱💻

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
| iOS              | Tampilan mobile (build sendiri)         | `com.idlix.idlix`  |

---

<a id="fitur-utama"></a>
## 🌟 Fitur Utama

### 📱 Mobile & 💻 macOS
* Lima tab: *Home*, *Movies*, *Series*, *Search*, dan *Library*.
* Banner utama, *Lanjutkan Menonton*, dan grid dengan filter genre/sorting.
* Player inline yang bisa diperbesar ke layar penuh.
* Ketuk dua kali untuk mundur/maju, geser vertikal untuk kecerahan & volume, dan geser timeline.
* **Picture-in-Picture** (Android).
* Unduhan untuk ditonton offline.
* **Kirim ke TV**: mengirim video ke [aplikasi uji Samsung TV](tizen_probe/README.md) di Wi-Fi yang sama.
* Tombol keyboard di macOS: spasi (putar/jeda), panah kiri/kanan (10 detik), `F` (layar penuh), `Esc` (keluar layar penuh).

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
├── android/  ios/  macos/   # Proyek per platform
├── test/                    # Pengujian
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

Hasilnya ada di `flutter_app/dist/`:

| File                   | Untuk                              |
|------------------------|------------------------------------|
| `com.idlix.mobile.apk` | Smartphone & tablet Android        |
| `com.idlix.tv.apk`     | Android TV / Google TV             |
| `com.idlix.macos.dmg`  | Mac, Apple Silicon dan Intel       |
| `SHA256SUMS.txt`       | Checksum                           |

Agar APK bisa memperbarui aplikasi yang sudah terpasang, keystore rilis yang sama harus diisi di `local.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). Tanpa itu, APK ditandatangani dengan kunci debug dan jangan dipublikasikan.

---

<a id="download-release"></a>
## Download Release

Lihat [halaman rilis](https://github.com/samdgea/idlix-androidtv/releases).

Di Mac, buka file `.dmg` lalu seret IDLIX ke Applications. Aplikasi ini belum disahkan oleh Apple, jadi macOS akan memblokirnya saat pertama dibuka. Buka **System Settings > Privacy & Security**, lalu pilih **Open Anyway**.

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
