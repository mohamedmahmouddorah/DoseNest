import 'package:flutter/material.dart';

import '../localization/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';

/// Second onboarding page: "Enable Reminders" / Setup & Permissions.
class SetupScreen extends StatelessWidget {
  const SetupScreen({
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
                        _ReminderArt(size: compact ? 140 : 168),
                        const SizedBox(height: 28),
                        Text(
                          strings.text('setupTitle'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          strings.text('setupBody'),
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
                        const _PageDots(count: 3, active: 1),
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

/// Bell illustration with the "reminders enabled" check badge.
class _ReminderArt extends StatelessWidget {
  const _ReminderArt({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppTheme.teal.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(size * .27),
        border: Border.all(color: AppTheme.teal.withValues(alpha: .3)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.teal.withValues(alpha: .18),
            blurRadius: size * .3,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            Icons.notifications_active_rounded,
            size: size * .44,
            color: AppTheme.aqua,
          ),
          Positioned(
            top: size * .17,
            right: size * .17,
            child: Container(
              width: size * .25,
              height: size * .25,
              decoration: BoxDecoration(
                color: AppTheme.teal,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
              ),
              child: Icon(Icons.check_rounded, size: size * .15, color: Colors.white),
            ),
          ),
        ],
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
