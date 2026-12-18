import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../localization/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';

/// Main app screen shown after sign-in (Design: endapp / screen 5).
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.user,
    required this.onSignOut,
    required this.themeMode,
    required this.locale,
    required this.onThemeModeChanged,
    required this.onLocaleChanged,
    super.key,
  });

  final User user;
  final Future<void> Function() onSignOut;
  final ThemeMode themeMode;
  final Locale? locale;
  final Future<void> Function(ThemeMode mode) onThemeModeChanged;
  final Future<void> Function(Locale? locale) onLocaleChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final name = widget.user.displayName?.trim();
    final greetingName = (name != null && name.isNotEmpty)
        ? name.split(' ').first
        : strings.text('friend');
    final displayName =
        (name != null && name.isNotEmpty) ? name : strings.text('friend');

    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: _tabIndex,
          children: [
            _DashboardTab(
              greetingName: greetingName,
              onAddMedicine: () =>
                  showAppMessage(context, strings.text('comingSoon')),
              onHistory: () =>
                  showAppMessage(context, strings.text('comingSoon')),
            ),
            _PlaceholderTab(
              icon: Icons.calendar_month_rounded,
              title: strings.text('schedule'),
              message: strings.text('comingSoon'),
            ),
            _PlaceholderTab(
              icon: Icons.inventory_2_outlined,
              title: strings.text('pillbox'),
              message: strings.text('comingSoon'),
            ),
            _ProfileTab(
              name: displayName,
              email: widget.user.email ?? '',
              themeMode: widget.themeMode,
              locale: widget.locale,
              onThemeModeChanged: widget.onThemeModeChanged,
              onLocaleChanged: widget.onLocaleChanged,
              onSignOut: () {
                widget.onSignOut();
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (index) => setState(() => _tabIndex = index),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: strings.text('home'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.calendar_month_outlined),
            selectedIcon: const Icon(Icons.calendar_month_rounded),
            label: strings.text('schedule'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.inventory_2_outlined),
            selectedIcon: const Icon(Icons.inventory_2_rounded),
            label: strings.text('pillbox'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline_rounded),
            selectedIcon: const Icon(Icons.person_rounded),
            label: strings.text('profile'),
          ),
        ],
      ),
    );
  }
}

class _DashboardTab extends StatelessWidget {
  const _DashboardTab({
    required this.greetingName,
    required this.onAddMedicine,
    required this.onHistory,
  });

  final String greetingName;
  final VoidCallback onAddMedicine;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Row(
          children: [
            const BrandMark(size: 46, compact: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${strings.text('hello')}, $greetingName',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    strings.text('homeSubtitle'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.muted(context),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => showAppMessage(context, strings.text('comingSoon')),
              icon: Icon(
                Icons.notifications_none_rounded,
                color: AppColors.foreground(context),
              ),
              tooltip: strings.text('nextDose'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _NextDoseCard(strings: strings),
        const SizedBox(height: 20),
        _SectionHeader(title: strings.text('todaySchedule')),
        const SizedBox(height: 12),
        _DoseTile(
          name: strings.text('sampleMed1'),
          time: '08:00 AM',
          dose: strings.text('sampleDose1'),
          status: _DoseStatus.done,
        ),
        const SizedBox(height: 10),
        _DoseTile(
          name: strings.text('sampleMed2'),
          time: '02:00 PM',
          dose: strings.text('sampleDose2'),
          status: _DoseStatus.next,
        ),
        const SizedBox(height: 10),
        _DoseTile(
          name: strings.text('sampleMed3'),
          time: '09:00 PM',
          dose: strings.text('sampleDose3'),
          status: _DoseStatus.upcoming,
        ),
        const SizedBox(height: 20),
        _SectionHeader(title: strings.text('quickActions')),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _QuickAction(
                icon: Icons.add_circle_outline_rounded,
                label: strings.text('addMedicine'),
                onTap: onAddMedicine,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _QuickAction(
                icon: Icons.history_rounded,
                label: strings.text('history'),
                onTap: onHistory,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _NextDoseCard extends StatelessWidget {
  const _NextDoseCard({required this.strings});
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.teal, Color(0xFF0C8F95)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.teal.withValues(alpha: .28),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  strings.text('nextDose'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
              const Spacer(),
              const Icon(Icons.medication_rounded, color: Colors.white),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            strings.text('sampleMed2'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${strings.text('sampleDose2')} • 02:00 PM',
            style: TextStyle(
              color: Colors.white.withValues(alpha: .9),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.access_time_rounded,
                  size: 16, color: Colors.white.withValues(alpha: .9)),
              const SizedBox(width: 6),
              Text(
                strings.text('nextDoseHint'),
                style: TextStyle(color: Colors.white.withValues(alpha: .9)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context)
          .textTheme
          .titleMedium
          ?.copyWith(fontWeight: FontWeight.w800),
    );
  }
}

enum _DoseStatus { done, next, upcoming }

class _DoseTile extends StatelessWidget {
  const _DoseTile({
    required this.name,
    required this.time,
    required this.dose,
    required this.status,
  });

  final String name;
  final String time;
  final String dose;
  final _DoseStatus status;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final (label, color) = switch (status) {
      _DoseStatus.done => (strings.text('done'), AppColors.success),
      _DoseStatus.next => (strings.text('next'), AppColors.teal),
      _DoseStatus.upcoming => (strings.text('upcoming'), AppColors.warning),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.medication_rounded, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '$dose • $time',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.muted(context)),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface(context),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border(context)),
          ),
          child: Row(
            children: [
              Icon(icon, color: AppColors.teal),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaceholderTab extends StatelessWidget {
  const _PlaceholderTab({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: AppColors.teal),
            const SizedBox(height: 14),
            Text(
              title,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: AppColors.muted(context)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileTab extends StatefulWidget {
  const _ProfileTab({
    required this.name,
    required this.email,
    required this.themeMode,
    required this.locale,
    required this.onThemeModeChanged,
    required this.onLocaleChanged,
    required this.onSignOut,
  });

  final String name;
  final String email;
  final ThemeMode themeMode;
  final Locale? locale;
  final Future<void> Function(ThemeMode mode) onThemeModeChanged;
  final Future<void> Function(Locale? locale) onLocaleChanged;
  final VoidCallback onSignOut;

  @override
  State<_ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<_ProfileTab> {
  late ThemeMode _themeMode = widget.themeMode;
  late String _localeCode = widget.locale?.languageCode ?? 'system';

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 8),
        const Center(child: BrandMark(size: 88)),
        const SizedBox(height: 16),
        Text(
          widget.name,
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          widget.email,
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: AppColors.muted(context)),
        ),
        const SizedBox(height: 28),
        Text(
          strings.text('settings'),
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        _SettingsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SettingLabel(
                icon: Icons.brightness_6_rounded,
                label: strings.text('appearance'),
              ),
              const SizedBox(height: 10),
              SegmentedButton<ThemeMode>(
                segments: [
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text(strings.text('systemDefault')),
                    icon: const Icon(Icons.phone_iphone_rounded),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    label: Text(strings.text('light')),
                    icon: const Icon(Icons.light_mode_rounded),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    label: Text(strings.text('dark')),
                    icon: const Icon(Icons.dark_mode_rounded),
                  ),
                ],
                selected: {_themeMode},
                onSelectionChanged: (value) {
                  final mode = value.first;
                  setState(() => _themeMode = mode);
                  widget.onThemeModeChanged(mode);
                },
                showSelectedIcon: false,
              ),
              const SizedBox(height: 18),
              _SettingLabel(
                icon: Icons.language_rounded,
                label: strings.text('languageLabel'),
              ),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(
                    value: 'system',
                    label: Text(strings.text('systemDefault')),
                    icon: const Icon(Icons.settings_suggest_rounded),
                  ),
                  ButtonSegment(
                    value: 'en',
                    label: Text(strings.text('english')),
                  ),
                  ButtonSegment(
                    value: 'ar',
                    label: Text(strings.text('arabic')),
                  ),
                ],
                selected: {_localeCode},
                onSelectionChanged: (value) {
                  final code = value.first;
                  setState(() => _localeCode = code);
                  widget.onLocaleChanged(code == 'system' ? null : Locale(code));
                },
                showSelectedIcon: false,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        PrimaryButton(
          label: strings.text('signOut'),
          icon: Icons.logout_rounded,
          onPressed: widget.onSignOut,
        ),
      ],
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: child,
    );
  }
}

class _SettingLabel extends StatelessWidget {
  const _SettingLabel({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.teal),
        const SizedBox(width: 8),
        Text(
          label,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}
