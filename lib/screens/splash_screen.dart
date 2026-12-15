import 'dart:async';

import 'package:flutter/material.dart';

import '../localization/app_strings.dart';
import '../widgets/auth_widgets.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({
    required this.onFinished,
    required this.onToggleTheme,
    required this.onToggleLocale,
    super.key,
  });

  final void Function(BuildContext) onFinished;
  final VoidCallback onToggleTheme;
  final VoidCallback onToggleLocale;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) widget.onFinished(context);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Scaffold(
      body: AuthBackground(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.topEnd,
                child: DisplayOptions(
                  onToggleTheme: widget.onToggleTheme,
                  onToggleLocale: widget.onToggleLocale,
                ),
              ),
              const Spacer(),
              const BrandMark(size: 112),
              const SizedBox(height: 22),
              Text(
                strings.text('appName'),
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.8,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                strings.text('tagline'),
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Theme.of(context).colorScheme.secondary,
                ),
              ),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }
}
