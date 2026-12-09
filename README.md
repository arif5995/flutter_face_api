# face_api_flutter

Wrapper Flutter untuk [face-api.js](https://github.com/justadudewhohacks/face-api.js).
Menghitung **descriptor wajah 128 float** dari sebuah gambar, offline, lewat WebView
tersembunyi. Format hasilnya sama dengan `detection.descriptor` di face-api.js, sehingga
cocok dipakai sebagai field `encoding` pada API BPJS FRISTA (lihat library PHPFrista).

Model (SSD MobileNet v1, Landmark 68, Face Recognition) dan `face-api.js` v0.22.2
sudah dibundel di `assets/` (sekitar 12 MB). Tidak perlu internet saat dipakai.

## Pasang

```yaml
dependencies:
  face_api_flutter:
    path: ../flutter_face_api
```

### Android
Engine menyajikan aset lewat server HTTP loopback (`127.0.0.1`), jadi Android perlu
mengizinkan cleartext ke localhost. Buat `android/app/src/main/res/xml/network_security_config.xml`:

```xml
<network-security-config>
  <domain-config cleartextTrafficPermitted="true">
    <domain includeSubdomains="false">127.0.0.1</domain>
  </domain-config>
</network-security-config>
```

lalu di `AndroidManifest.xml` pada tag `<application>`:
`android:networkSecurityConfig="@xml/network_security_config"`.
Minimal `minSdkVersion 21` (syarat `webview_flutter`).

### iOS
Di `Info.plist` tambahkan:

```xml
<key>NSAppTransportSecurity</key>
<dict><key>NSAllowsLocalNetworking</key><true/></dict>
```

## Pakai

```dart
final face = FaceApiController();

// 1. Pasang host di widget tree (tidak terlihat)
Stack(children: [ /* UI Anda */, FaceApiHost(controller: face) ]);

// 2. Hitung descriptor dari foto (mis. hasil image_picker / camera)
final bytes = await photo.readAsBytes();
final result = await face.computeDescriptor(bytes);   // null = wajah tidak terdeteksi
if (result == null) { /* minta foto ulang */ }

// 3. Kirim ke FRISTA, harus tepat 128 angka
final encoding = result!.descriptor;
```

Contoh memanggil `recognition2` (token didapat dari login lewat backend Anda):

```dart
final r = await http.post(
  Uri.parse('https://frista.bpjs-kesehatan.go.id/frista-api/face/recognition2'),
  headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
  body: jsonEncode({'encoding': encoding}),
);
```

Panggil `await face.dispose()` saat tidak dipakai lagi.

## Catatan
- `await face.ready` menunggu model selesai dimuat (beberapa detik pertama). `computeDescriptor` sudah menunggunya otomatis.
- Gambar diperkecil di sisi JS (`maxSize`, default 640 px) sebelum deteksi.
- Hanya satu wajah (yang paling yakin) yang diproses per gambar.
- Jangan simpan kredensial VClaim di aplikasi; sebaiknya login/proxy lewat backend.
- Lisensi face-api.js dan bobot modelnya: MIT (lihat repo asal).
