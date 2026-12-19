import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth/auth_service.dart';
import 'firebase_options.dart';
import 'localization/app_strings.dart';
import 'screens/auth_screens.dart';
import 'screens/box_setup_screen.dart';
import 'screens/home_screen.dart';
import 'screens/setup_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/track_screen.dart';
import 'screens/welcome_screen.dart';
import 'theme/app_theme.dart';
import 'utils/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final onboardingSeen = prefs.getBool('onboarding_seen') ?? false;
  final themeMode = _themeModeFromName(prefs.getString('theme_mode'));
  final locale = _localeFromCode(prefs.getString('locale_code'));
  await NotificationService.instance.init();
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
  runApp(
    MyApp(
      onboardingSeen: onboardingSeen,
      initialThemeMode: themeMode,
      initialLocale: locale,
    ),
  );
}

ThemeMode _themeModeFromName(String? value) {
  return switch (value) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

Locale? _localeFromCode(String? value) {
  return switch (value) {
    'en' => const Locale('en'),
    'ar' => const Locale('ar'),
    _ => null, // Follow system locale.
  };
}

class MyApp extends StatefulWidget {
  const MyApp({
    required this.onboardingSeen,
    required this.initialThemeMode,
    required this.initialLocale,
    super.key,
  });

  final bool onboardingSeen;
  final ThemeMode initialThemeMode;
  final Locale? initialLocale;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late ThemeMode _themeMode = widget.initialThemeMode;
  late Locale? _locale = widget.initialLocale;
  late bool _onboardingSeen = widget.onboardingSeen;

  Future<void> _setThemeMode(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    final prefs = await SharedPreferences.getInstance();
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString('theme_mode', value);
  }

  Future<void> _setLocale(Locale? locale) async {
    setState(() => _locale = locale);
    final prefs = await SharedPreferences.getInstance();
    if (locale == null) {
      await prefs.setString('locale_code', 'system');
    } else {
      await prefs.setString('locale_code', locale.languageCode);
    }
  }

  Future<void> _showWelcome(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final requireLoginAfterPasswordReset =
        prefs.getBool('require_login_after_password_reset') ?? false;
    final user = Firebase.apps.isEmpty
        ? null
        : FirebaseAuth.instance.currentUser;

    if (requireLoginAfterPasswordReset) {
      if (user != null) await AuthService.signOut();
      await prefs.remove('require_login_after_password_reset');
      if (!mounted) return;
    }
    if (!context.mounted) return;

    final authenticatedUser = Firebase.apps.isEmpty
        ? null
        : FirebaseAuth.instance.currentUser;
    if (authenticatedUser != null) {
      _showHome(authenticatedUser);
      return;
    }

    // First install: show onboarding (Welcome -> Setup). Otherwise go to auth.
    if (_onboardingSeen) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => LoginScreen(
            onRegister: _showRegister,
            onAuthenticated: _showHome,
          ),
        ),
      );
      return;
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => WelcomeScreen(onContinue: _showSetup),
      ),
    );
  }

  /// Onboarding step 2: "Enable Reminders" / Setup & Permissions.
  void _showSetup() {
    _navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => SetupScreen(onContinue: _showTrack),
      ),
    );
  }

  /// Onboarding step 3: medication tracking overview.
  void _showTrack() {
    _navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => TrackScreen(onGetStarted: _completeOnboarding),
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

  /// Last onboarding step: name the three seeded boxes once, locally.
  Future<void> _completeOnboarding() async {
    await _navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => BoxSetupScreen(onFinished: _finishOnboarding),
      ),
    );
  }

  Future<void> _finishOnboarding() async {
    await _markOnboardingSeen();
    if (!mounted) return;
    _showLogin(replace: true);
  }

  void _showHome(User user) {
    _navigatorKey.currentState!.pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => HomeScreen(
          user: user,
          onSignOut: _handleSignOut,
          themeMode: _themeMode,
          locale: _locale,
          onThemeModeChanged: _setThemeMode,
          onLocaleChanged: _setLocale,
        ),
      ),
      (_) => false,
    );
  }

  Future<void> _handleSignOut() async {
    try {
      await AuthService.signOut();
    } catch (_) {
      // Ignore sign-out errors here; auth screen will handle next attempt.
    }
    final nav = _navigatorKey.currentState;
    if (nav == null) return;
    nav.pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) =>
            LoginScreen(onRegister: _showRegister, onAuthenticated: _showHome),
      ),
      (_) => false,
    );
  }

  void _showLogin({bool replace = false}) {
    final route = MaterialPageRoute<void>(
      builder: (_) =>
          LoginScreen(onRegister: _showRegister, onAuthenticated: _showHome),
    );
    final nav = _navigatorKey.currentState;
    if (nav == null) return;
    if (replace) {
      nav.pushReplacement(route);
    } else {
      nav.push(route);
    }
  }

  void _showRegister() {
    _navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            RegisterScreen(onLogin: _showLogin, onAuthenticated: _showHome),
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
      localeResolutionCallback: (deviceLocale, supportedLocales) {
        if (_locale != null) return _locale;
        final code = deviceLocale?.languageCode;
        if (code == 'ar') return const Locale('ar');
        return const Locale('en');
      },
      localizationsDelegates: const [
        AppStringsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        final scale = mediaQuery.textScaler.scale(1.0).clamp(0.8, 1.2);
        return MediaQuery(
          data: mediaQuery.copyWith(textScaler: TextScaler.linear(scale)),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: SplashScreen(onFinished: (context) => _showWelcome(context)),
    );
  }
}
