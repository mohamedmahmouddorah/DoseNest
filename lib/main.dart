import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';
import 'localization/app_strings.dart';
import 'screens/auth_screens.dart';
import 'screens/setup_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/track_screen.dart';
import 'screens/welcome_screen.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final onboardingSeen = prefs.getBool('onboarding_seen') ?? false;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } on FirebaseException {
    // The app remains usable for setup and previews until platform Firebase
    // configuration is supplied.
  } on UnsupportedError {
    // Firebase web requires generated options from FlutterFire CLI.
  }
  runApp(MyApp(onboardingSeen: onboardingSeen));
}

class MyApp extends StatefulWidget {
  const MyApp({required this.onboardingSeen, super.key});

  final bool onboardingSeen;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  ThemeMode _themeMode = ThemeMode.dark;
  Locale _locale = const Locale('en');
  late bool _onboardingSeen = widget.onboardingSeen;

  void _toggleTheme() {
    setState(() {
      _themeMode = _themeMode == ThemeMode.dark
          ? ThemeMode.light
          : ThemeMode.dark;
    });
  }

  void _toggleLocale() {
    setState(() {
      _locale = _locale.languageCode == 'en'
          ? const Locale('ar')
          : const Locale('en');
    });
  }

  void _showWelcome(BuildContext context) {
    final user = Firebase.apps.isEmpty
        ? null
        : FirebaseAuth.instance.currentUser;
    if (user != null) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => AccountScreen(user: user)),
      );
      return;
    }

    // First install: show onboarding (Welcome -> Setup). Otherwise go to auth.
    if (_onboardingSeen) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => LoginScreen(
            onRegister: _showRegister,
            onToggleTheme: _toggleTheme,
            onToggleLocale: _toggleLocale,
          ),
        ),
      );
      return;
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => WelcomeScreen(
          onContinue: _showSetup,
          onToggleTheme: _toggleTheme,
          onToggleLocale: _toggleLocale,
        ),
      ),
    );
  }

  /// Onboarding step 2: "Enable Reminders" / Setup & Permissions.
  void _showSetup() {
    _navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => SetupScreen(
          onContinue: _showTrack,
          onToggleTheme: _toggleTheme,
          onToggleLocale: _toggleLocale,
        ),
      ),
    );
  }

  /// Onboarding step 3: medication tracking overview.
  void _showTrack() {
    _navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => TrackScreen(
          onGetStarted: _completeOnboarding,
          onToggleTheme: _toggleTheme,
          onToggleLocale: _toggleLocale,
        ),
      ),
    );
  }

  /// Mark onboarding as seen so it only appears on the first install/open.
  Future<void> _markOnboardingSeen() async {
    if (_onboardingSeen) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_seen', true);
    _onboardingSeen = true;
  }

  Future<void> _completeOnboarding() async {
    await _markOnboardingSeen();
    _showLogin();
  }

  void _showLogin() {
    _navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => LoginScreen(
          onRegister: _showRegister,
          onToggleTheme: _toggleTheme,
          onToggleLocale: _toggleLocale,
        ),
      ),
    );
  }

  void _showRegister() {
    _navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => RegisterScreen(
          onLogin: _showLogin,
          onToggleTheme: _toggleTheme,
          onToggleLocale: _toggleLocale,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'DoseNest',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: _themeMode,
      locale: _locale,
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: const [
        AppStringsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: SplashScreen(
        onFinished: (context) => _showWelcome(context),
        onToggleTheme: _toggleTheme,
        onToggleLocale: _toggleLocale,
      ),
    );
  }
}
