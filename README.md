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
      # Engine native masih di branch ini. Hapus baris `ref` setelah di-merge ke main.
      ref: feat/native-pipeline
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

### Langkah singkat

1. Pasang package ([Instalasi](#instalasi)) lalu ikuti [Pengaturan Platform](#pengaturan-platform): dua pengaturan untuk Android, izin kamera di `Info.plist` untuk iOS.
2. Tambahkan package untuk mengambil foto dan mengirim data: `flutter pub add image_picker http`.
3. Buat satu `FaceApiController`.
4. Ambil foto, lalu panggil `computeDescriptor(bytes)`.
5. Kirim `hasil.descriptor` sebagai `encoding` ke FRISTA.
6. Panggil `dispose()` saat halaman ditutup.

### Inti pemakaian

```dart
final face = FaceApiController();

final hasil = await face.computeDescriptor(fotoBytes); // Uint8List JPEG/PNG
if (hasil != null) {
  final List<double> encoding = hasil.descriptor; // tepat 128 angka
}

await face.dispose();
```

### Contoh halaman lengkap

Salin ke `lib/main.dart`. Token dan NIK di sini diberikan saat menjalankan aplikasi, hanya untuk
percobaan:

```bash
flutter run --release --dart-define=FRISTA_TOKEN=<token> --dart-define=PESERTA_ID=<nik_atau_no_kartu>
```

```dart
import 'dart:convert';

import 'package:face_api_flutter/face_api_flutter.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

const token = String.fromEnvironment('FRISTA_TOKEN');
const pesertaId = String.fromEnvironment('PESERTA_ID');

void main() => runApp(const MaterialApp(home: VerifikasiPage()));

class VerifikasiPage extends StatefulWidget {
  const VerifikasiPage({super.key});

  @override
  State<VerifikasiPage> createState() => _VerifikasiPageState();
}

class _VerifikasiPageState extends State<VerifikasiPage> {
  final _face = FaceApiController();
  String _status = 'Tekan tombol untuk mengambil foto.';
  bool _sibuk = false;

  @override
  void initState() {
    super.initState();
    // Muat model lebih awal supaya foto pertama tidak lambat.
    _face.initialize().catchError((Object e) => _tampil('$e'));
  }

  @override
  void dispose() {
    _face.dispose();
    super.dispose();
  }

  void _tampil(String teks) {
    if (mounted) setState(() => _status = teks);
  }

  Future<void> _verifikasi() async {
    // Selalu pakai foto baru: FRISTA menolak foto yang identik dengan kiriman sebelumnya.
    final foto = await ImagePicker().pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 1280,
      imageQuality: 90,
    );
    if (foto == null || !mounted) return;

    setState(() => _sibuk = true);
    try {
      final hasil = await _face.computeDescriptor(await foto.readAsBytes());
      if (hasil == null) {
        _tampil('Wajah tidak terdeteksi. Ambil foto ulang.');
        return;
      }

      final r = await http.post(
        Uri.parse('https://frista.bpjs-kesehatan.go.id/frista-api/face/match2'),
        headers: {
          'Accept': '*/*',
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'id': pesertaId, 'encoding': hasil.descriptor}),
      );
      if (r.statusCode != 200) {
        _tampil('Gagal: HTTP ${r.statusCode}');
        return;
      }
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      _tampil('${body['status'] == true ? 'Cocok' : 'Tidak cocok'}: ${body['message']}');
    } on FaceApiException catch (e) {
      _tampil(e.message);
    } catch (e) {
      _tampil('Gagal menghubungi server: $e');
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verifikasi Wajah')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_sibuk) const CircularProgressIndicator(),
            Padding(padding: const EdgeInsets.all(16), child: Text(_status, textAlign: TextAlign.center)),
            FilledButton(onPressed: _sibuk ? null : _verifikasi, child: const Text('Ambil foto')),
          ],
        ),
      ),
    );
  }
}
```

Catatan:
- Tanpa `initialize()`, model dimuat saat `computeDescriptor` pertama.
- Satu controller bisa dipakai berulang kali. Jangan buat controller baru untuk tiap foto.
- Jangan menanam token atau kredensial di aplikasi rilis. Ambil token lewat backend Anda.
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
