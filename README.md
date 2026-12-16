# face_api_flutter

Package Flutter untuk menghitung **descriptor wajah (128 angka desimal)** yang kompatibel dengan
[face-api.js](https://github.com/justadudewhohacks/face-api.js), langsung di perangkat, secara native
dan tanpa koneksi internet. Mendukung **Android** (ML Kit) dan **iOS** (Apple Vision).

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
- Offline: deteksi wajah dengan ML Kit, landmark dan recognition dengan TensorFlow Lite.
- Bobot model sama dengan face-api.js, dikonversi ke TFLite (sekitar 24 MB di `assets/tflite/`).
- API sederhana berbasis `Future`: `computeDescriptor(bytes)` mengembalikan `FaceDescriptor?`.
- Hasil berupa `List<double>` yang siap di-`jsonEncode` sebagai `encoding`.

## Cara Kerja

1. ML Kit mencari wajah. Kalau ada beberapa, yang terbesar dipakai.
2. Model landmark 68 titik berjalan di atas potongan wajah.
3. Wajah dipotong ulang dengan aturan alignment face-api.js v0.22.2.
4. Model recognition (ResNet) menghasilkan 128 angka.

### Seberapa sama dengan face-api.js

Model TFLite sama dengan versi face-api.js. Selisih yang tersisa terutama karena kotak wajah ML Kit
berbeda dari detektor SSD milik face-api.js. Pada dua foto uji, jarak Euclidean terhadap face-api.js
adalah **0,07** dan **0,15**. Dua foto belum cukup untuk menggambarkan semua kondisi, dan penerimaan
oleh FRISTA perlu diuji dengan foto baru (server menolak foto yang identik dengan kiriman sebelumnya).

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

**Persyaratan:** Flutter >= 3.22, Dart ^3.13.5, Android `minSdk` sesuai syarat `tflite_flutter` dan ML Kit, iOS 13 ke atas.

## Pengaturan Platform

### Android

Dua pengaturan **wajib** di aplikasi pemakai. Contohnya ada di `example/android/`.

1. Build release: tanpa aturan ini R8 merusak ML Kit (`NullPointerException`). Buat
   `android/app/proguard-rules.pro`:

   ```
   -keep class com.google.mlkit.** { *; }
   -keep class com.google.android.gms.internal.mlkit_** { *; }
   ```

2. Target JVM `tflite_flutter`. Di `android/build.gradle.kts`, sebelum blok
   `evaluationDependsOn`:

   ```kotlin
   subprojects {
       if (name == "tflite_flutter") {
           tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
               compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
           }
       }
   }
   ```

Jika foto diambil dari kamera, tambahkan juga `<uses-permission android:name="android.permission.CAMERA"/>`.

### iOS

Deteksi wajah memakai Apple Vision (kode native di `ios/`), sedangkan landmark dan descriptor
dihitung oleh TFLite seperti di Android. Tidak ada pengaturan tambahan selain izin kamera atau galeri
di `ios/Runner/Info.plist`:

```xml
<key>NSCameraUsageDescription</key>
<string>Kamera dipakai untuk mengambil foto wajah.</string>
<key>NSPhotoLibraryUsageDescription</key>
<string>Galeri dipakai untuk memilih foto wajah.</string>
```

Untuk menjalankan aplikasi contoh di iPhone, pilih Development Team Anda di Xcode
(`example/ios/Runner.xcworkspace`, target Runner, Signing & Capabilities). Pertama kali,
`pod install` mengunduh TensorFlow Lite dan bisa memakan waktu lama.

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
    } on FaceApiException catch (e) {
      print(e.message);
    }
  }
}
```

Catatan:
- Model dimuat saat pemakaian pertama. Untuk memuatnya lebih awal, panggil `await _face.initialize()`.
- Satu controller bisa dipakai berulang kali. Panggil `dispose()` saat sudah tidak dibutuhkan.
- Upgrade dari 0.1.0: hapus `FaceApiHost`, `network_security_config`, dan pemakaian `score`.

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
| `Future<void> initialize()` | Memuat model. Aman dipanggil berulang. |
| `Future<void> ready` | Sama dengan `initialize()`. |
| `Future<FaceDescriptor?> computeDescriptor(Uint8List bytes)` | Descriptor wajah terbesar, atau `null` jika tidak ada wajah. |
| `Future<void> dispose()` | Melepas model dan detektor. |

### `FaceDescriptor`

| Field | Tipe | Keterangan |
|-------|------|------------|
| `descriptor` | `List<double>` | 128 angka, dipakai sebagai `encoding` |
| `box` | `Rect` | Kotak wajah pada koordinat gambar |

### `FaceApiException`

Dilempar saat platform tidak didukung, model gagal dimuat, atau gambar gagal diproses.

## Aplikasi Contoh

Folder [`example/`](example) berisi aplikasi demo dengan `image_picker` (kamera dan galeri) yang
menampilkan foto, waktu proses, dan 128 angka encoding. Setelah itu, isi token Bearer dan
NIK/no. kartu, lalu tekan **Verifikasi ke FRISTA (match2)** untuk `POST /frista-api/face/match2`
(klien ada di `example/lib/frista_client.dart`).

```bash
cd example
flutter run
```

Konfigurasi Android (izin kamera, `proguard-rules.pro`, dan target JVM) sudah disiapkan di aplikasi contoh.

## Pemecahan Masalah

- **`NullPointerException` hanya di build release:** `proguard-rules.pro` belum dipasang.
- **Build gagal "Inconsistent JVM-target":** pasang pengaturan target JVM di atas.
- **Hasil selalu `null`:** wajah tidak terdeteksi. Pastikan wajah menghadap kamera dan cukup terang.
- **FRISTA menjawab "foto yang identik":** gunakan foto baru.
- **Encoding ditolak server:** pastikan panjangnya 128. Model embedding lain (mis. MobileFaceNet)
  tidak cocok dengan database FRISTA.

## Struktur Repo

```
flutter_face_api/
├── lib/src/                # controller, pipeline, alignment, model hasil
├── assets/tflite/          # landmark68.tflite, recognition.tflite
├── assets/face_api/        # face-api.js dan bobot asli (acuan konversi, tidak dibundel)
├── poc/                    # skrip konversi, verifikasi, dan aplikasi benchmark
├── example/                # aplikasi demo
└── test/
```

## Status

Diuji di emulator Android (`flutter analyze`, test, dan dua foto uji). Di iOS, diuji di iPhone
sungguhan: descriptor berhasil dihitung dan dicocokkan lewat FRISTA `match2`.

## Lisensi

[MIT](LICENSE). `face-api.js` dan bobot modelnya juga berlisensi MIT (lihat repo aslinya).
