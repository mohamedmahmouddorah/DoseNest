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
flutter run
flutter test
```
