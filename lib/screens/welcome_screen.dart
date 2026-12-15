import 'package:flutter/material.dart';

import '../localization/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({
    required this.onContinue,
    required this.onToggleTheme,
    required this.onToggleLocale,
    super.key,
  });

  final VoidCallback onContinue;
  final VoidCallback onToggleTheme;
  final VoidCallback onToggleLocale;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Scaffold(
      body: AuthBackground(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 700;
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight > 44
                      ? constraints.maxHeight - 44
                      : 0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Align(
                          alignment: AlignmentDirectional.topEnd,
                          child: DisplayOptions(
                            onToggleTheme: onToggleTheme,
                            onToggleLocale: onToggleLocale,
                          ),
                        ),
                        SizedBox(height: compact ? 20 : 36),
                        BrandMark(size: compact ? 140 : 168),
                        const SizedBox(height: 28),
                        Text(
                          strings.text('welcome'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          strings.text('welcomeBody'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                                height: 1.5,
                              ),
                        ),
                        SizedBox(height: compact ? 32 : 44),
                        PrimaryButton(
                          label: strings.text('continueAction'),
                          onPressed: onContinue,
                          icon: Icons.arrow_forward_rounded,
                        ),
                        const SizedBox(height: 24),
                        const _PageDots(count: 3, active: 0),
                        SizedBox(height: compact ? 16 : 28),
                        Text(
                          strings.text('tagline'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.active});

  final int count;
  final int active;

  @override
  Widget build(BuildContext context) {
    final on = AppTheme.teal;
    final off = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (index) {
        final selected = index == active;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          margin: const EdgeInsets.symmetric(horizontal: 5),
          width: selected ? 26 : 9,
          height: 9,
          decoration: BoxDecoration(
            color: selected ? on : off.withValues(alpha: .35),
            borderRadius: BorderRadius.circular(8),
          ),
        );
      }),
    );
  }
}
