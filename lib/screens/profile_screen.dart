import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_models.dart';
import '../auth/auth_service.dart';
import '../localization/app_strings.dart';
import '../theme/app_colors.dart';
import '../utils/app_tap_guard.dart';
import '../utils/box_preferences.dart';
import '../utils/formatters.dart';
import '../utils/notification_service.dart';
import '../utils/profile_preferences.dart';
import '../widgets/app_ui.dart';
import '../widgets/auth_widgets.dart';

/// User profile, medical/emergency card, smart box management, preferences,
/// notifications, and account controls for DoseNest.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    required this.userKey,
    required this.name,
    required this.email,
    required this.themeMode,
    required this.locale,
    required this.boxLabels,
    required this.onThemeModeChanged,
    required this.onLocaleChanged,
    required this.onDisplayNameChanged,
    required this.onBoxLabelsChanged,
    required this.onSignOut,
    required this.onRemindersChanged,
    this.boxes = const <MedicineBox>[],
    this.assignments = const <Assignment>[],
    this.doseLogs = const <DoseLog>[],
    this.device,
    this.onUpdateDisplayName,
    this.onSendPasswordReset,
    super.key,
  });

  static const String appVersion = '1.0.0';

  final String userKey;
  final String name;
  final String email;
  final ThemeMode themeMode;
  final Locale? locale;
  final Map<int, String> boxLabels;
  final List<MedicineBox> boxes;
  final List<Assignment> assignments;
  final List<DoseLog> doseLogs;
  final DeviceStatus? device;
  final Future<void> Function(ThemeMode mode) onThemeModeChanged;
  final Future<void> Function(Locale? locale) onLocaleChanged;
  final ValueChanged<String> onDisplayNameChanged;
  final Future<void> Function(Map<int, String> labels) onBoxLabelsChanged;
  final Future<void> Function() onSignOut;
  final VoidCallback onRemindersChanged;

  /// Injectable for widget tests.
  final Future<void> Function(String name)? onUpdateDisplayName;
  final Future<void> Function(String email)? onSendPasswordReset;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with WidgetsBindingObserver {
  late ThemeMode _themeMode = widget.themeMode;
  late String _localeCode = widget.locale?.languageCode ?? 'system';
  UserProfileData _profile = const UserProfileData();
  bool _notificationsEnabled = false;
  bool _notificationBusy = false;
  bool _accountBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadProfile();
    _refreshNotificationState();
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.themeMode != widget.themeMode) {
      _themeMode = widget.themeMode;
    }
    if (oldWidget.locale?.languageCode != widget.locale?.languageCode) {
      _localeCode = widget.locale?.languageCode ?? 'system';
    }
    if (oldWidget.userKey != widget.userKey) {
      _loadProfile();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshNotificationState();
    }
  }

  Future<void> _loadProfile() async {
    final loaded = await ProfilePreferences.load(widget.userKey);
    if (!mounted) return;
    setState(() => _profile = loaded);
  }

  Future<void> _saveProfile(UserProfileData updated) async {
    await ProfilePreferences.save(widget.userKey, updated);
    if (!mounted) return;
    setState(() => _profile = updated);
    showAppMessage(context, AppStrings.of(context).text('saved'));
  }

  Future<void> _refreshNotificationState() async {
    final service = NotificationService.instance;
    final enabled = await service.isEnabled();
    if (!mounted) return;
    setState(() {
      _notificationsEnabled = enabled;
    });
  }

  Future<void> _toggleNotifications(bool value) async {
    if (_notificationBusy) return;
    final strings = AppStrings.of(context);
    setState(() => _notificationBusy = true);
    try {
      final service = NotificationService.instance;
      if (value) {
        await service.init();
        final granted = await service.areNotificationsAllowed();
        if (granted) {
          await service.setEnabled(true);
          if (mounted) {
            setState(() => _notificationsEnabled = true);
            widget.onRemindersChanged();
          }
        } else {
          await service.openNotificationSettings();
          if (mounted) {
            setState(() => _notificationsEnabled = false);
            showAppMessage(
              context,
              strings.text('notificationPermissionDenied'),
            );
          }
        }
      } else {
        await service.setEnabled(false);
        if (mounted) setState(() => _notificationsEnabled = false);
      }
    } finally {
      if (mounted) setState(() => _notificationBusy = false);
      _refreshNotificationState();
    }
  }

  Future<void> _sendTestNotification() async {
    if (_notificationBusy) return;
    final strings = AppStrings.of(context);
    setState(() => _notificationBusy = true);
    try {
      final service = NotificationService.instance;
      await service.init();
      final granted = await service.areNotificationsAllowed();
      if (!granted) {
        await service.openNotificationSettings();
        if (mounted) {
          showAppMessage(context, strings.text('notificationPermissionDenied'));
        }
        return;
      }
      await service.setEnabled(true);
      if (mounted) {
        setState(() => _notificationsEnabled = true);
        widget.onRemindersChanged();
      }
      await service.showTestNotification(strings);
      if (mounted) {
        showAppMessage(context, strings.text('testNotificationSent'));
      }
    } finally {
      if (mounted) setState(() => _notificationBusy = false);
      _refreshNotificationState();
    }
  }

  Future<void> _editName() async {
    if (_accountBusy) return;
    final strings = AppStrings.of(context);
    final updatedName = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _EditNameSheet(initialName: widget.name.trim()),
    );
    if (updatedName == null || !mounted) return;
    if (updatedName == widget.name.trim()) return;

    setState(() => _accountBusy = true);
    try {
      final updater =
          widget.onUpdateDisplayName ?? AuthService.updateDisplayName;
      await updater(updatedName);
      if (!mounted) return;
      widget.onDisplayNameChanged(updatedName);
      showAppMessage(context, strings.text('nameUpdated'));
    } on FirebaseNotReadyException {
      if (mounted) showAppMessage(context, strings.text('firebaseUnavailable'));
    } on FirebaseAuthException catch (error) {
      if (mounted) showAppMessage(context, strings.authError(error.code));
    } catch (_) {
      if (mounted) showAppMessage(context, strings.text('errorGeneric'));
    } finally {
      if (mounted) setState(() => _accountBusy = false);
    }
  }

  Future<void> _editHealthInfo() async {
    final updated = await showModalBottomSheet<UserProfileData>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _HealthInfoSheet(initial: _profile),
    );
    if (updated == null || !mounted) return;
    try {
      await _saveProfile(updated);
    } catch (_) {
      if (mounted) {
        showAppMessage(context, AppStrings.of(context).text('errorGeneric'));
      }
    }
  }

  Future<void> _editEmergencyAndDoctor() async {
    final updated = await showModalBottomSheet<UserProfileData>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _EmergencyDoctorSheet(initial: _profile),
    );
    if (updated == null || !mounted) return;
    try {
      await _saveProfile(updated);
    } catch (_) {
      if (mounted) {
        showAppMessage(context, AppStrings.of(context).text('errorGeneric'));
      }
    }
  }

  Future<void> _renameBoxes() async {
    final updated = await showModalBottomSheet<Map<int, String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RenameBoxesSheet(initialLabels: widget.boxLabels),
    );
    if (updated == null || !mounted) return;
    try {
      await BoxPreferences.saveLabels(updated);
      await widget.onBoxLabelsChanged(updated);
      if (mounted) {
        showAppMessage(context, AppStrings.of(context).text('saved'));
      }
    } catch (_) {
      if (mounted) {
        showAppMessage(context, AppStrings.of(context).text('errorGeneric'));
      }
    }
  }

  Future<void> _requestPasswordReset() async {
    if (_accountBusy) return;
    final email = widget.email.trim();
    if (email.isEmpty) return;
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.text('resetPasswordConfirmTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(strings.text('resetPasswordConfirmBody')),
            const SizedBox(height: 8),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                email,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(strings.text('send')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _accountBusy = true);
    try {
      final sender =
          widget.onSendPasswordReset ?? AuthService.sendPasswordReset;
      await sender(email);
      if (mounted) showAppMessage(context, strings.text('resetSent'));
    } on FirebaseNotReadyException {
      if (mounted) showAppMessage(context, strings.text('firebaseUnavailable'));
    } on FirebaseAuthException catch (error) {
      if (mounted) showAppMessage(context, strings.authError(error.code));
    } catch (_) {
      if (mounted) showAppMessage(context, strings.text('errorGeneric'));
    } finally {
      if (mounted) setState(() => _accountBusy = false);
    }
  }

  Future<void> _confirmSignOut() async {
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.text('signOutConfirmTitle')),
        content: Text(strings.text('signOutConfirmBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.text('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: AppColors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(strings.text('signOut')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.onSignOut();
  }

  Future<void> _showInfoDialog({
    required String title,
    required String body,
    required IconData icon,
  }) async {
    final strings = AppStrings.of(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(icon, color: AppColors.teal),
        title: Text(title),
        content: SingleChildScrollView(child: Text(body)),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.text('ok')),
          ),
        ],
      ),
    );
  }

  Future<void> _copyValue(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    showAppMessage(context, AppStrings.of(context).text('copied'));
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final stats = _ProfileStats.from(
      assignments: widget.assignments,
      doseLogs: widget.doseLogs,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        _ProfileHeader(
          name: widget.name,
          email: widget.email,
          busy: _accountBusy,
          onEditName: _editName,
        ),
        const SizedBox(height: 18),
        _StatsRow(stats: stats),
        const SizedBox(height: 20),
        _HealthInfoCard(
          profile: _profile,
          onEdit: _editHealthInfo,
          onCopy: _copyValue,
        ),
        const SizedBox(height: 14),
        _EmergencyDoctorCard(
          profile: _profile,
          onEdit: _editEmergencyAndDoctor,
          onCopy: _copyValue,
        ),
        const SizedBox(height: 14),
        _SmartBoxCard(
          device: widget.device,
          boxes: widget.boxes,
          boxLabels: widget.boxLabels,
          onRenameBoxes: _renameBoxes,
        ),
        const SizedBox(height: 22),
        Text(
          strings.text('settings'),
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SettingLabel(
                icon: Icons.brightness_6_rounded,
                label: strings.text('appearance'),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final option
                      in <({ThemeMode mode, String label, IconData icon})>[
                        (
                          mode: ThemeMode.system,
                          label: strings.text('systemDefault'),
                          icon: Icons.phone_iphone_rounded,
                        ),
                        (
                          mode: ThemeMode.light,
                          label: strings.text('light'),
                          icon: Icons.light_mode_rounded,
                        ),
                        (
                          mode: ThemeMode.dark,
                          label: strings.text('dark'),
                          icon: Icons.dark_mode_rounded,
                        ),
                      ])
                    ChoiceChip(
                      avatar: Icon(option.icon, size: 16),
                      label: Text(
                        option.label,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      selected: _themeMode == option.mode,
                      onSelected: AppTapGuard.protectValue((selected) {
                        if (!selected) return;
                        setState(() => _themeMode = option.mode);
                        widget.onThemeModeChanged(option.mode);
                      }),
                      visualDensity: VisualDensity.compact,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                ],
              ),
              const SizedBox(height: 18),
              _SettingLabel(
                icon: Icons.language_rounded,
                label: strings.text('languageLabel'),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final option
                      in <({String code, String label, IconData? icon})>[
                        (
                          code: 'system',
                          label: strings.text('systemDefault'),
                          icon: Icons.settings_suggest_rounded,
                        ),
                        (
                          code: 'en',
                          label: strings.text('english'),
                          icon: null,
                        ),
                        (code: 'ar', label: strings.text('arabic'), icon: null),
                      ])
                    ChoiceChip(
                      avatar: option.icon == null
                          ? null
                          : Icon(option.icon, size: 16),
                      label: Text(
                        option.label,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      selected: _localeCode == option.code,
                      onSelected: AppTapGuard.protectValue((selected) {
                        if (!selected) return;
                        setState(() => _localeCode = option.code);
                        widget.onLocaleChanged(
                          option.code == 'system' ? null : Locale(option.code),
                        );
                      }),
                      visualDensity: VisualDensity.compact,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SettingLabel(
                icon: Icons.notifications_active_rounded,
                label: strings.text('notifications'),
              ),
              const SizedBox(height: 6),
              Text(
                strings.text('notificationsHint'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.muted(context),
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _notificationsEnabled,
                onChanged: _notificationBusy ? null : _toggleNotifications,
                title: Text(strings.text('remindersEnabled')),
                subtitle: Text(
                  _notificationsEnabled
                      ? strings.text('remindersEnabledOn')
                      : strings.text('remindersEnabledOff'),
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: AppTapGuard.protect(
                    _notificationBusy ? null : _sendTestNotification,
                  ),
                  icon: const Icon(Icons.notification_add_outlined),
                  label: Text(strings.text('testNotification')),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Text(
          strings.text('accountAndLegal'),
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
            children: [
              _ActionRow(
                icon: Icons.badge_outlined,
                label: strings.text('editProfile'),
                onTap: _accountBusy ? null : _editName,
              ),
              if (widget.email.trim().isNotEmpty) ...[
                Divider(height: 1, color: AppColors.border(context)),
                _ActionRow(
                  icon: Icons.lock_reset_rounded,
                  label: strings.text('resetPassword'),
                  onTap: _accountBusy ? null : _requestPasswordReset,
                ),
              ],
              Divider(height: 1, color: AppColors.border(context)),
              _ActionRow(
                icon: Icons.description_outlined,
                label: strings.text('terms'),
                onTap: () => _showInfoDialog(
                  title: strings.text('terms'),
                  body: strings.text('termsBody'),
                  icon: Icons.description_outlined,
                ),
              ),
              Divider(height: 1, color: AppColors.border(context)),
              _ActionRow(
                icon: Icons.privacy_tip_outlined,
                label: strings.text('privacy'),
                onTap: () => _showInfoDialog(
                  title: strings.text('privacy'),
                  body: strings.text('privacyBody'),
                  icon: Icons.privacy_tip_outlined,
                ),
              ),
              Divider(height: 1, color: AppColors.border(context)),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 20,
                      color: AppColors.muted(context),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        strings.text('appVersion'),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      'v${ProfileScreen.appVersion}',
                      textDirection: TextDirection.ltr,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.muted(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 52,
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: AppTapGuard.protect(_confirmSignOut),
            icon: const Icon(Icons.logout_rounded),
            label: Text(strings.text('signOut')),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.error,
              side: BorderSide(color: AppColors.error.withValues(alpha: .5)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(17),
              ),
              textStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileStats {
  const _ProfileStats({
    required this.adherencePercent,
    required this.activeMeds,
    required this.takenDoses,
    required this.missedDoses,
    required this.lateDoses,
  });

  final int? adherencePercent;
  final int activeMeds;
  final int takenDoses;
  final int missedDoses;
  final int lateDoses;

  factory _ProfileStats.from({
    required List<Assignment> assignments,
    required List<DoseLog> doseLogs,
  }) {
    final activeAssignments = assignments.where((a) => a.isActive).toList();
    final uniqueMedIds = activeAssignments
        .map((a) => a.medicationId)
        .where((id) => id > 0)
        .toSet();
    final activeMeds = uniqueMedIds.isNotEmpty
        ? uniqueMedIds.length
        : activeAssignments.length;

    final takenLogs = doseLogs.where((log) => log.isTaken).toList();
    final taken = takenLogs.length;
    final missed = doseLogs.where((log) => log.isMissed).length;
    final late = takenLogs.where((log) => log.isLate).length;
    final settled = taken + missed;
    final adherence = settled == 0 ? null : ((taken / settled) * 100).round();

    return _ProfileStats(
      adherencePercent: adherence,
      activeMeds: activeMeds,
      takenDoses: taken,
      missedDoses: missed,
      lateDoses: late,
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.name,
    required this.email,
    required this.busy,
    required this.onEditName,
  });

  final String name;
  final String email;
  final bool busy;
  final VoidCallback onEditName;

  String _initials(String raw) {
    final parts = raw
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .toList();
    if (parts.isEmpty) return '';
    final letters = parts
        .map((part) => String.fromCharCode(part.runes.first))
        .toList();
    final hasArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(letters.join());
    return (hasArabic ? letters.join(' ') : letters.join()).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final displayName = name.trim().isNotEmpty
        ? name.trim()
        : strings.text('friend');
    final initials = _initials(name);

    return Column(
      children: [
        const SizedBox(height: 6),
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [AppColors.teal, AppColors.aqua],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.teal.withValues(alpha: .24),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Center(
                child: initials.isEmpty
                    ? const Icon(
                        Icons.person_rounded,
                        size: 44,
                        color: AppColors.white,
                      )
                    : Text(
                        initials,
                        style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ),
            PositionedDirectional(
              end: -2,
              bottom: -2,
              child: Material(
                color: AppColors.surface(context),
                shape: CircleBorder(
                  side: BorderSide(color: AppColors.border(context)),
                ),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: AppTapGuard.protect(busy ? null : onEditName),
                  child: const Padding(
                    padding: EdgeInsets.all(7),
                    child: Icon(
                      Icons.edit_rounded,
                      size: 16,
                      color: AppColors.teal,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          displayName,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        if (email.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              email,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.muted(context),
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: AppTapGuard.protect(busy ? null : onEditName),
          icon: const Icon(Icons.edit_outlined, size: 17),
          label: Text(strings.text('editProfile')),
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            foregroundColor: AppColors.teal,
          ),
        ),
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.stats});

  final _ProfileStats stats;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 8.0;
            final columns = constraints.maxWidth < 420 ? 2 : 3;
            final tileWidth =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            final tiles = <Widget>[
              _StatTile(
                icon: Icons.verified_rounded,
                color: AppColors.success,
                value: stats.adherencePercent == null
                    ? '—'
                    : '${stats.adherencePercent}%',
                label: strings.text('adherence'),
              ),
              _StatTile(
                icon: Icons.medication_rounded,
                color: AppColors.teal,
                value: '${stats.activeMeds}',
                label: strings.text('activeMeds'),
              ),
              _StatTile(
                icon: Icons.check_circle_rounded,
                color: AppColors.aqua,
                value: '${stats.takenDoses}',
                label: strings.text('takenDoses'),
              ),
              _StatTile(
                icon: Icons.schedule_rounded,
                color: AppColors.warning,
                value: '${stats.lateDoses}',
                label: strings.text('lateDoses'),
              ),
              _StatTile(
                icon: Icons.error_outline_rounded,
                color: AppColors.error,
                value: '${stats.missedDoses}',
                label: strings.text('missedDoses'),
              ),
            ];

            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final tile in tiles)
                  SizedBox(width: tileWidth, child: tile),
              ],
            );
          },
        ),
        const SizedBox(height: 6),
        Text(
          strings.text('recentSummaryHint'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.muted(context),
            fontSize: 11.5,
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      radius: 18,
      child: Column(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.muted(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _HealthInfoCard extends StatelessWidget {
  const _HealthInfoCard({
    required this.profile,
    required this.onEdit,
    required this.onCopy,
  });

  final UserProfileData profile;
  final VoidCallback onEdit;
  final Future<void> Function(String value) onCopy;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final dob = profile.parsedDateOfBirth;
    final age = profile.ageInYears();
    final dobDisplay = dob == null
        ? ''
        : age == null
        ? MaterialLocalizations.of(context).formatMediumDate(dob)
        : '${MaterialLocalizations.of(context).formatMediumDate(dob)} '
              '• $age ${strings.text('yearsOld')}';

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionCardHeader(
            icon: Icons.medical_information_rounded,
            title: strings.text('healthInfo'),
            actionLabel: strings.text('edit'),
            onAction: onEdit,
          ),
          const SizedBox(height: 10),
          if (!profile.hasHealthInfo)
            Text(
              strings.text('healthInfoEmpty'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted(context),
                height: 1.45,
              ),
            )
          else ...[
            if (profile.bloodType.isNotEmpty) ...[
              Row(
                children: [
                  SizedBox(
                    width: 112,
                    child: Text(
                      strings.text('bloodType'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.muted(context),
                      ),
                    ),
                  ),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: StatusPill(
                      label: profile.bloodType,
                      color: AppColors.error,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            if (dobDisplay.isNotEmpty)
              _InfoRow(label: strings.text('dateOfBirth'), value: dobDisplay),
            if (profile.phone.isNotEmpty)
              _InfoRow(
                label: strings.text('phoneNumber'),
                value: profile.phone,
                ltrValue: true,
                onCopy: () => onCopy(profile.phone),
              ),
            if (profile.allergies.isNotEmpty) ...[
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.warning.withValues(alpha: .30),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: AppColors.warning,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          strings.text('allergies'),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: AppColors.warning,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      profile.allergies,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (profile.conditions.isNotEmpty)
              _InfoRow(
                label: strings.text('medicalConditions'),
                value: profile.conditions,
              ),
          ],
          const SizedBox(height: 8),
          _LocalOnlyCaption(text: strings.text('savedLocallyNote')),
        ],
      ),
    );
  }
}

class _EmergencyDoctorCard extends StatelessWidget {
  const _EmergencyDoctorCard({
    required this.profile,
    required this.onEdit,
    required this.onCopy,
  });

  final UserProfileData profile;
  final VoidCallback onEdit;
  final Future<void> Function(String value) onCopy;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final hasEmergency =
        profile.emergencyName.isNotEmpty || profile.emergencyPhone.isNotEmpty;
    final hasDoctor =
        profile.doctorName.isNotEmpty || profile.doctorPhone.isNotEmpty;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionCardHeader(
            icon: Icons.emergency_rounded,
            title: strings.text('emergencyAndDoctor'),
            actionLabel: strings.text('edit'),
            onAction: onEdit,
          ),
          const SizedBox(height: 10),
          if (!profile.hasEmergencyOrDoctorInfo)
            Text(
              strings.text('emergencyAndDoctorEmpty'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted(context),
                height: 1.45,
              ),
            )
          else ...[
            if (hasEmergency)
              _ContactTile(
                icon: Icons.contact_phone_rounded,
                iconColor: AppColors.error,
                roleLabel: strings.text('emergencyContact'),
                name: profile.emergencyName,
                phone: profile.emergencyPhone,
                onCopy: onCopy,
              ),
            if (hasEmergency && hasDoctor) ...[
              const SizedBox(height: 10),
              Divider(height: 1, color: AppColors.border(context)),
              const SizedBox(height: 10),
            ],
            if (hasDoctor)
              _ContactTile(
                icon: Icons.local_hospital_rounded,
                iconColor: AppColors.teal,
                roleLabel: strings.text('doctorInfo'),
                name: profile.doctorName,
                phone: profile.doctorPhone,
                onCopy: onCopy,
              ),
          ],
          const SizedBox(height: 8),
          _LocalOnlyCaption(text: strings.text('savedLocallyNote')),
        ],
      ),
    );
  }
}

class _ContactTile extends StatelessWidget {
  const _ContactTile({
    required this.icon,
    required this.iconColor,
    required this.roleLabel,
    required this.name,
    required this.phone,
    required this.onCopy,
  });

  final IconData icon;
  final Color iconColor;
  final String roleLabel;
  final String name;
  final String phone;
  final Future<void> Function(String value) onCopy;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                roleLabel,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.muted(context),
                ),
              ),
              if (name.isNotEmpty)
                Text(
                  name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              if (phone.isNotEmpty)
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    phone,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.teal,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (phone.isNotEmpty)
          IconButton(
            onPressed: AppTapGuard.protect(() => onCopy(phone)),
            icon: const Icon(Icons.copy_rounded, size: 18),
            tooltip: strings.text('copy'),
            color: AppColors.muted(context),
          ),
      ],
    );
  }
}

class _SmartBoxCard extends StatelessWidget {
  const _SmartBoxCard({
    required this.device,
    required this.boxes,
    required this.boxLabels,
    required this.onRenameBoxes,
  });

  final DeviceStatus? device;
  final List<MedicineBox> boxes;
  final Map<int, String> boxLabels;
  final VoidCallback onRenameBoxes;

  String _formatUptime(AppStrings strings, int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final days = safe ~/ 86400;
    final hours = (safe % 86400) ~/ 3600;
    final minutes = (safe % 3600) ~/ 60;
    final d = strings.isArabic ? 'ي' : 'd';
    final h = strings.isArabic ? 'س' : 'h';
    final m = strings.isArabic ? 'د' : 'm';
    if (days > 0) return '$days$d $hours$h';
    if (hours > 0) return '$hours$h $minutes$m';
    if (minutes > 0) return '$minutes$m';
    return '< 1$m';
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final online = device?.isOnline ?? false;
    final boxByNumber = <int, MedicineBox>{
      for (final box in boxes) box.boxNumber: box,
    };

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionCardHeader(
            icon: Icons.inventory_2_rounded,
            title: strings.text('smartPillBox'),
            actionLabel: strings.text('edit'),
            onAction: onRenameBoxes,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(
                label: online
                    ? strings.text('deviceOnline')
                    : strings.text('deviceOffline'),
                color: online ? AppColors.success : AppColors.warning,
              ),
              if (device?.lastSeenAt != null)
                Text(
                  '${strings.text('lastSeen')}: '
                  '${dateTimeLabel(context, device!.lastSeenAt)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.muted(context),
                  ),
                ),
            ],
          ),
          if (device?.firmwareVersion?.trim().isNotEmpty == true ||
              device?.uptimeSeconds != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                if (device?.firmwareVersion?.trim().isNotEmpty == true)
                  Text(
                    '${strings.text('firmware')}: ${device!.firmwareVersion!.trim()}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.muted(context),
                    ),
                  ),
                if (device?.uptimeSeconds != null)
                  Text(
                    '${strings.text('uptime')}: '
                    '${_formatUptime(strings, device!.uptimeSeconds!)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.muted(context),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Divider(height: 1, color: AppColors.border(context)),
          const SizedBox(height: 8),
          for (var number = 1; number <= BoxPreferences.boxCount; number++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: AppColors.teal.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Center(
                      child: Text(
                        '$number',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.teal,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      boxLabels[number] ?? '${strings.text('box')} $number',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (boxByNumber[number] != null) ...[
                    Text(
                      lockLabel(strings, boxByNumber[number]!.lockStatus),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.muted(context),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(
                      label: switch (boxByNumber[number]!.status) {
                        'idle' => strings.text('boxIdle'),
                        'due' => strings.text('boxDue'),
                        'open' => strings.text('boxOpen'),
                        'error' => strings.text('boxError'),
                        _ => boxByNumber[number]!.status,
                      },
                      color: switch (boxByNumber[number]!.status) {
                        'open' || 'due' => AppColors.warning,
                        'error' => AppColors.error,
                        _ => AppColors.success,
                      },
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: AppTapGuard.protect(onRenameBoxes),
              icon: const Icon(Icons.drive_file_rename_outline_rounded),
              label: Text(strings.text('renameBoxes')),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCardHeader extends StatelessWidget {
  const _SectionCardHeader({
    required this.icon,
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.teal),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        TextButton(
          onPressed: AppTapGuard.protect(onAction),
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            foregroundColor: AppColors.teal,
          ),
          child: Text(actionLabel),
        ),
      ],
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
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.ltrValue = false,
    this.onCopy,
  });

  final String label;
  final String value;
  final bool ltrValue;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      value,
      style: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.muted(context)),
            ),
          ),
          Expanded(
            child: ltrValue
                ? Directionality(textDirection: TextDirection.ltr, child: text)
                : text,
          ),
          if (onCopy != null)
            IconButton(
              onPressed: AppTapGuard.protect(onCopy),
              icon: const Icon(Icons.copy_rounded, size: 17),
              tooltip: AppStrings.of(context).text('copy'),
              color: AppColors.muted(context),
              visualDensity: VisualDensity.compact,
            ),
        ],
      ),
    );
  }
}

class _LocalOnlyCaption extends StatelessWidget {
  const _LocalOnlyCaption({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          Icons.phonelink_lock_rounded,
          size: 13,
          color: AppColors.muted(context),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.muted(context),
              fontSize: 11.5,
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: AppTapGuard.protect(onTap),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.teal),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.muted(context)),
          ],
        ),
      ),
    );
  }
}

class _SheetScaffold extends StatelessWidget {
  const _SheetScaffold({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border(context),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _EditNameSheet extends StatefulWidget {
  const _EditNameSheet({required this.initialName});
  final String initialName;

  @override
  State<_EditNameSheet> createState() => _EditNameSheetState();
}

class _EditNameSheetState extends State<_EditNameSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return _SheetScaffold(
      title: strings.text('editProfile'),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: strings.text('name'),
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? strings.text('nameRequired')
                  : null,
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: strings.text('save'),
              icon: Icons.check_rounded,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _HealthInfoSheet extends StatefulWidget {
  const _HealthInfoSheet({required this.initial});
  final UserProfileData initial;

  @override
  State<_HealthInfoSheet> createState() => _HealthInfoSheetState();
}

class _HealthInfoSheetState extends State<_HealthInfoSheet> {
  late final TextEditingController _phone = TextEditingController(
    text: widget.initial.phone,
  );
  late final TextEditingController _allergies = TextEditingController(
    text: widget.initial.allergies,
  );
  late final TextEditingController _conditions = TextEditingController(
    text: widget.initial.conditions,
  );
  late String _bloodType = widget.initial.bloodType;
  late String _dob = widget.initial.dateOfBirth;

  @override
  void dispose() {
    _phone.dispose();
    _allergies.dispose();
    _conditions.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final current = UserProfileData(dateOfBirth: _dob).parsedDateOfBirth;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime(now.year - 30, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    setState(() => _dob = ymd(picked));
  }

  void _save() {
    Navigator.pop(
      context,
      widget.initial.copyWith(
        phone: _phone.text,
        dateOfBirth: _dob,
        bloodType: _bloodType,
        allergies: _allergies.text,
        conditions: _conditions.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final parsedDob = UserProfileData(dateOfBirth: _dob).parsedDateOfBirth;

    return _SheetScaffold(
      title: strings.text('editHealthInfo'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: strings.text('phoneNumber'),
              prefixIcon: const Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: AppTapGuard.protect(_pickDate),
            borderRadius: BorderRadius.circular(16),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: strings.text('dateOfBirth'),
                prefixIcon: const Icon(Icons.cake_outlined),
                suffixIcon: _dob.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () => setState(() => _dob = ''),
                        tooltip: strings.text('clearDate'),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
              ),
              child: Text(
                parsedDob == null
                    ? strings.text('notSpecified')
                    : MaterialLocalizations.of(
                        context,
                      ).formatMediumDate(parsedDob),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: parsedDob == null ? AppColors.muted(context) : null,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            strings.text('bloodType'),
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final type in UserProfileData.bloodTypes)
                  ChoiceChip(
                    label: Text(type),
                    selected: _bloodType == type,
                    onSelected: (selected) {
                      setState(() => _bloodType = selected ? type : '');
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _allergies,
            maxLines: 2,
            minLines: 1,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: strings.text('allergies'),
              hintText: strings.text('allergiesHint'),
              prefixIcon: const Icon(Icons.warning_amber_rounded),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _conditions,
            maxLines: 3,
            minLines: 2,
            decoration: InputDecoration(
              labelText: strings.text('medicalConditions'),
              hintText: strings.text('medicalConditionsHint'),
              prefixIcon: const Icon(Icons.notes_rounded),
            ),
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: strings.text('save'),
            icon: Icons.check_rounded,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

class _EmergencyDoctorSheet extends StatefulWidget {
  const _EmergencyDoctorSheet({required this.initial});
  final UserProfileData initial;

  @override
  State<_EmergencyDoctorSheet> createState() => _EmergencyDoctorSheetState();
}

class _EmergencyDoctorSheetState extends State<_EmergencyDoctorSheet> {
  late final TextEditingController _emergencyName = TextEditingController(
    text: widget.initial.emergencyName,
  );
  late final TextEditingController _emergencyPhone = TextEditingController(
    text: widget.initial.emergencyPhone,
  );
  late final TextEditingController _doctorName = TextEditingController(
    text: widget.initial.doctorName,
  );
  late final TextEditingController _doctorPhone = TextEditingController(
    text: widget.initial.doctorPhone,
  );

  @override
  void dispose() {
    _emergencyName.dispose();
    _emergencyPhone.dispose();
    _doctorName.dispose();
    _doctorPhone.dispose();
    super.dispose();
  }

  void _save() {
    Navigator.pop(
      context,
      widget.initial.copyWith(
        emergencyName: _emergencyName.text,
        emergencyPhone: _emergencyPhone.text,
        doctorName: _doctorName.text,
        doctorPhone: _doctorPhone.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return _SheetScaffold(
      title: strings.text('editEmergencyAndDoctor'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _emergencyName,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: strings.text('emergencyContactName'),
              prefixIcon: const Icon(Icons.person_outline_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _emergencyPhone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: strings.text('emergencyContactPhone'),
              prefixIcon: const Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _doctorName,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: strings.text('doctorName'),
              prefixIcon: const Icon(Icons.local_hospital_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _doctorPhone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              labelText: strings.text('doctorPhone'),
              prefixIcon: const Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: strings.text('save'),
            icon: Icons.check_rounded,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

class _RenameBoxesSheet extends StatefulWidget {
  const _RenameBoxesSheet({required this.initialLabels});
  final Map<int, String> initialLabels;

  @override
  State<_RenameBoxesSheet> createState() => _RenameBoxesSheetState();
}

class _RenameBoxesSheetState extends State<_RenameBoxesSheet> {
  final _formKey = GlobalKey<FormState>();
  final Map<int, TextEditingController> _controllers =
      <int, TextEditingController>{};
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final strings = AppStrings.of(context);
    for (var number = 1; number <= BoxPreferences.boxCount; number++) {
      _controllers[number] = TextEditingController(
        text: widget.initialLabels[number] ?? '${strings.text('box')} $number',
      );
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      _controllers.map(
        (number, controller) =>
            MapEntry<int, String>(number, controller.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return _SheetScaffold(
      title: strings.text('renameBoxes'),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              strings.text('renameBoxesHint'),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.muted(context)),
            ),
            const SizedBox(height: 14),
            for (final entry in _controllers.entries) ...[
              TextFormField(
                controller: entry.value,
                textInputAction: entry.key == BoxPreferences.boxCount
                    ? TextInputAction.done
                    : TextInputAction.next,
                onFieldSubmitted: entry.key == BoxPreferences.boxCount
                    ? (_) => _save()
                    : null,
                decoration: InputDecoration(
                  labelText:
                      '${strings.text('box')} ${entry.key} · '
                      '${strings.text('boxName')}',
                  prefixIcon: const Icon(Icons.inventory_2_outlined),
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? strings.text('boxNameRequired')
                    : null,
              ),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 6),
            PrimaryButton(
              label: strings.text('save'),
              icon: Icons.check_rounded,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}
