# face_api_flutter

Package Flutter yang membungkus [face-api.js](https://github.com/justadudewhohacks/face-api.js)
untuk menghitung **descriptor wajah (128 angka desimal)** dari sebuah foto, langsung di perangkat
dan tanpa koneksi internet.

Format hasilnya sama dengan `detection.descriptor` di face-api.js, sehingga dapat dipakai sebagai
field `encoding` pada API **BPJS Kesehatan FRISTA** (mis. `/face/recognition2`, `/face/match2`,
`/face/upload2`). Package ini hanya menghitung encoding. Pemanggilan API FRISTA dilakukan di luar package.

## Daftar Isi

- [Fitur](#fitur)
- [Cara Kerja](#cara-kerja)
- [Instalasi](#instalasi)
- [Pengaturan Platform](#pengaturan-platform)
- [Penggunaan](#penggunaan)
- [Contoh Mengirim ke FRISTA](#contoh-mengirim-ke-frista)
- [Referensi API](#referensi-api)
- [Aplikasi Contoh](#aplikasi-contoh)
- [Pemecahan Masalah](#pemecahan-masalah)
- [Struktur Repo](#struktur-repo)
- [Lisensi](#lisensi)

## Fitur

- Menghasilkan descriptor wajah 128 float dari gambar JPEG/PNG.
- Berjalan offline: `face-api.js` v0.22.2 dan model sudah dibundel di `assets/` (sekitar 13 MB).
- Model yang dipakai: SSD MobileNet v1 (deteksi), Face Landmark 68, dan Face Recognition (ResNet).
- API sederhana berbasis `Future`: `computeDescriptor(bytes)` mengembalikan `FaceDescriptor?`.
- Hasil berupa `List<double>` yang siap di-`jsonEncode` sebagai `encoding`.
- Gambar diperkecil otomatis sebelum deteksi agar lebih cepat dan hemat memori.

## Cara Kerja

1. Controller menjalankan server HTTP kecil di `127.0.0.1` (port acak) yang menyajikan aset
   `face-api.js` dan model dari bundel aplikasi.
2. Sebuah WebView tersembunyi membuka halaman tersebut dan memuat model.
3. Saat `computeDescriptor` dipanggil, gambar diteruskan ke WebView, lalu face-api.js mendeteksi
   satu wajah paling yakin dan menghitung descriptor-nya.
4. Hasilnya dikirim kembali ke Dart lewat JavaScript channel.

Server lokal dipakai karena WebView memblokir `fetch()` dari `file://`, padahal face-api.js
memuat bobot model dengan `fetch()`.

## Instalasi

Tambahkan ke `pubspec.yaml`:

```yaml
dependencies:
  face_api_flutter:
    git:
      url: https://github.com/arif5995/flutter_face_api.git
```

Atau dari folder lokal:

```yaml
dependencies:
  face_api_flutter:
    path: ../flutter_face_api
```

Lalu jalankan `flutter pub get`.

**Persyaratan:** Flutter >= 3.22, Dart ^3.13.5, Android `minSdk` 21 ke atas, iOS sesuai syarat `webview_flutter`.

## Pengaturan Platform

### Android

Karena aset disajikan lewat HTTP ke `127.0.0.1`, Android 9+ perlu diizinkan memakai cleartext
ke alamat itu.

1. Buat `android/app/src/main/res/xml/network_security_config.xml`:

   ```xml
   <?xml version="1.0" encoding="utf-8"?>
   <network-security-config>
     <domain-config cleartextTrafficPermitted="true">
       <domain includeSubdomains="false">127.0.0.1</domain>
     </domain-config>
   </network-security-config>
   ```

2. Pada tag `<application>` di `AndroidManifest.xml`, tambahkan:

   ```xml
   android:networkSecurityConfig="@xml/network_security_config"
   ```

Jika foto diambil dari kamera, tambahkan juga `<uses-permission android:name="android.permission.CAMERA"/>`.

### iOS

Tambahkan di `ios/Runner/Info.plist`:

```xml
<key>NSAppTransportSecurity</key>
<dict>
  <key>NSAllowsLocalNetworking</key>
  <true/>
</dict>
```

Jika memakai kamera atau galeri, tambahkan juga `NSCameraUsageDescription` dan
`NSPhotoLibraryUsageDescription`.

## Penggunaan

```dart
import 'package:face_api_flutter/face_api_flutter.dart';

class _MyPageState extends State<MyPage> {
  final _face = FaceApiController();

  @override
  void dispose() {
    _face.dispose();
    super.dispose();
  }

  Future<void> _proses(Uint8List fotoBytes) async {
    try {
      final hasil = await _face.computeDescriptor(fotoBytes);

      if (hasil == null) {
        // Wajah tidak terdeteksi, minta pengguna mengambil foto ulang.
        return;
      }

      final List<double> encoding = hasil.descriptor; // tepat 128 angka
      print('Skor deteksi: ${hasil.score}');
    } on FaceApiException catch (e) {
      print(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // ... UI Anda ...

        // Wajib: WebView tersembunyi yang menjalankan face-api.js.
        // Biarkan tetap ada selama computeDescriptor dipakai.
        Positioned(left: 0, bottom: 0, child: FaceApiHost(controller: _face)),
      ],
    );
  }
}
```

Catatan:
- `FaceApiHost` harus berada di widget tree selama controller dipakai.
- Pemuatan model memerlukan beberapa detik pertama kali. `computeDescriptor` menunggu otomatis.
  Untuk menampilkan status, gunakan `await _face.ready`.
- Satu controller bisa dipakai berulang kali. Panggil `dispose()` saat sudah tidak dibutuhkan.

## Contoh Mengirim ke FRISTA

Login dan penyimpanan token sebaiknya dilakukan lewat backend Anda sendiri agar kredensial
VClaim tidak tertanam di aplikasi.

```dart
import 'dart:convert';
import 'package:http/http.dart' as http;

/// Verifikasi wajah terhadap NIK (16 digit) atau no. kartu BPJS (13 digit).
Future<Map<String, dynamic>?> verify(String token, String id, List<double> encoding) async {
  final r = await http.post(
    Uri.parse('https://frista.bpjs-kesehatan.go.id/frista-api/face/match2'),
    headers: {
      'Accept': '*/*',
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    },
    body: jsonEncode({'id': id, 'encoding': encoding}),
  );
  return jsonDecode(r.body) as Map<String, dynamic>?;
}
```

Respons `match2` berisi `status` (`true`/`false`), `message`, dan `data`. Saat cocok, `data` memuat
`match_id`, `nama`, `nik`, `nokartu`, dan `score`. Saat tidak cocok, `data.distance` tersedia.

Endpoint lain yang memakai encoding: `recognition2` (kirim `{"encoding": [...]}` saja, tanpa ID).
Untuk `upload2`, kirim `{"id": "...", "kanal": "fktl" | "fktp", "encoding": [...]}`.

> Hati-hati: `upload` dan `upload2` mendaftarkan data biometrik ke server BPJS. Gunakan hanya untuk
> peserta yang memang berhak dan dengan foto yang benar.

## Referensi API

### `FaceApiController`

| Anggota | Keterangan |
|---------|------------|
| `Future<void> initialize()` | Menyalakan server lokal dan memuat halaman. Dipanggil otomatis oleh `FaceApiHost`; aman dipanggil berulang. |
| `Future<void> ready` | Selesai ketika model sudah dimuat. Berisi error (`FaceApiException`) jika gagal. |
| `Future<FaceDescriptor?> computeDescriptor(Uint8List bytes, {double minConfidence = 0.5, int maxSize = 640, Duration timeout = const Duration(seconds: 30)})` | Mendeteksi wajah paling yakin dan mengembalikan descriptor-nya, atau `null` jika tidak ada wajah. |
| `Future<void> dispose()` | Menghentikan server lokal dan menggagalkan permintaan yang masih berjalan. |
| `WebViewController webViewController` | Controller WebView, dipakai oleh `FaceApiHost`. |

Parameter `computeDescriptor`:
- `minConfidence`: ambang keyakinan detektor (0 sampai 1). Naikkan untuk mengurangi salah deteksi.
- `maxSize`: sisi terpanjang gambar (piksel) setelah diperkecil sebelum deteksi.
- `timeout`: batas waktu; jika lewat akan melempar `FaceApiException`.

### `FaceApiHost`

Widget tak terlihat (1x1 piksel, transparan) yang menampung WebView. Wajib diberi `controller`.

### `FaceDescriptor`

| Field | Tipe | Keterangan |
|-------|------|------------|
| `descriptor` | `List<double>` | 128 angka, dipakai sebagai `encoding` |
| `score` | `double` | Skor keyakinan deteksi (0 sampai 1) |
| `box` | `Rect` | Kotak wajah pada koordinat gambar asli |

### `FaceApiException`

Dilempar saat engine gagal dimulai, model gagal dimuat, gambar tidak terbaca, atau waktu habis.
Pesannya ada di `message`.

## Aplikasi Contoh

Folder [`example/`](example) berisi aplikasi demo dengan `image_picker` (kamera dan galeri) yang
menampilkan foto, skor deteksi, waktu proses, dan 128 angka encoding. Setelah itu, isi token Bearer dan
NIK/no. kartu, lalu tekan **Verifikasi ke FRISTA (match2)** untuk `POST /frista-api/face/match2`
(klien ada di `example/lib/frista_client.dart`).

```bash
cd example
flutter run
```

Konfigurasi Android (izin kamera dan `network_security_config`) serta iOS (`Info.plist`)
sudah disiapkan di aplikasi contoh.

## Pemecahan Masalah

- **Tetap "Memuat model..." (Android):** periksa `network_security_config` dan atribut
  `android:networkSecurityConfig` di `AndroidManifest.xml`. Tanpa itu, Android memblokir
  HTTP ke `127.0.0.1`.
- **Hasil selalu `null`:** wajah tidak terdeteksi. Pastikan wajah menghadap kamera, cukup terang,
  dan tidak terlalu kecil. Coba turunkan `minConfidence`.
- **`FaceApiException: Waktu habis`:** perangkat lambat atau gambar terlalu besar. Perkecil
  `maxSize` atau perbesar `timeout`.
- **Encoding ditolak server:** pastikan panjangnya tepat 128 dan berasal dari package ini.
  Model embedding lain (mis. MobileFaceNet) menghasilkan ruang vektor berbeda dan tidak cocok
  dengan database FRISTA.
- **Wajah bukan manusia:** detektor dilatih pada wajah manusia, sehingga objek lain umumnya tidak terdeteksi.

## Struktur Repo

```
flutter_face_api/
├── lib/
│   ├── face_api_flutter.dart        # export publik
│   └── src/
│       ├── face_api_controller.dart # API utama
│       ├── face_api_host.dart       # widget WebView tersembunyi
│       ├── face_descriptor.dart     # model hasil dan exception
│       └── asset_server.dart        # server HTTP loopback
├── assets/face_api/                 # index.html, face-api.min.js, models/
├── example/                         # aplikasi demo
└── test/
```

## Status

Package lolos `flutter analyze` dan aplikasi contoh berhasil dibuild sebagai debug APK.
Pengujian di perangkat Android/iOS sungguhan belum dilakukan, jadi laporkan jika menemukan masalah.

## Lisensi

[MIT](LICENSE). `face-api.js` dan bobot modelnya juga berlisensi MIT (lihat repo aslinya).
