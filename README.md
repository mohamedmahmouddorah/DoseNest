# DoseNest

DoseNest is a responsive Flutter medication companion with an Arabic/English
onboarding and Firebase email authentication flow. The welcome, registration,
sign-in, and password reset screens support light and dark themes.

## Firebase setup

1. Create a Firebase project and register each target app.
2. Enable **Authentication → Sign-in method → Email/Password**.
3. From the project root, run `dart pub global activate flutterfire_cli` and
   then `flutterfire configure`. This generates `lib/firebase_options.dart`.
4. Update `main.dart` to initialize with
   `DefaultFirebaseOptions.currentPlatform` from that generated file. For
   Android and iOS, FlutterFire also configures the native project files.
5. In Firebase Console, configure **Authentication → Templates → Password
   reset** (sender, subject, and branding). The app requests Firebase's reset
   email. For a fully custom HTML email design, use a trusted backend/Cloud
   Function with an email provider; the Firebase client SDK cannot send
   arbitrary email content.
6. To verify password-reset delivery, confirm the exact address exists under
   **Authentication → Users**, then check the inbox and spam folder. Firebase
   may return a success response for unknown addresses when email-enumeration
   protection is enabled; this prevents account discovery and does not mean an
   email was delivered.

Until Firebase is configured, the app still launches and previews its screens;
authentication actions display a setup message instead of pretending to
succeed. Never commit private service-account credentials or server keys.

## Run and test

```shell
flutter pub get
flutter test
```

### Mobile (recommended)

```shell
flutter run --dart-define=DOSE_NEST_APP_KEY=YOUR_APP_API_KEY
```

Mobile apps are not subject to browser CORS rules, so they can call the hosted
API directly.

### Flutter web

The hosted API currently does not return CORS headers, so a browser on
`localhost` cannot call it directly with the `X-API-KEY` header. Use the local
proxy:

```powershell
.\run_web.ps1
```

The script reads `dosenest.env` (git-ignored), starts `tool/api_proxy.dart` on
`http://localhost:8090`, then runs Flutter web on port `5911` with both
`DOSE_NEST_APP_KEY` and `DOSE_NEST_BASE_URL` set. Do not commit `dosenest.env`.

For a production web deployment, configure CORS on the API server instead of
using this local proxy.
