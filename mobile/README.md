# College ERP mobile app

Install packages with `flutter pub get`, then run on Android with:

```sh
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

Set `API_BASE_URL` to the API host reachable from your chosen simulator or device. iOS and production builds should use HTTPS.

Students can scan a faculty member's 90-second attendance QR code from the Attendance screen. The app requests camera access for scanning.
