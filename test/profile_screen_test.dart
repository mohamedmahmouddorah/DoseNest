import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dosenest/api/api_models.dart';
import 'package:dosenest/localization/app_strings.dart';
import 'package:dosenest/screens/profile_screen.dart';
import 'package:dosenest/theme/app_theme.dart';
import 'package:dosenest/utils/box_preferences.dart';
import 'package:dosenest/utils/profile_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('ProfilePreferences', () {
    test('saves and loads fields scoped per user key', () async {
      const userA = UserProfileData(
        phone: '+201001234567',
        dateOfBirth: '1995-04-12',
        bloodType: 'O+',
        allergies: 'Penicillin',
        conditions: 'Diabetes',
        doctorName: 'Dr. Omar',
        doctorPhone: '+201009998888',
        emergencyName: 'Sara',
        emergencyPhone: '+201112223333',
      );
      await ProfilePreferences.save('uid-a', userA);
      await ProfilePreferences.save(
        'uid-b',
        const UserProfileData(bloodType: 'A-'),
      );

      final loadedA = await ProfilePreferences.load('uid-a');
      final loadedB = await ProfilePreferences.load('uid-b');

      expect(loadedA.phone, '+201001234567');
      expect(loadedA.dateOfBirth, '1995-04-12');
      expect(loadedA.bloodType, 'O+');
      expect(loadedA.allergies, 'Penicillin');
      expect(loadedA.conditions, 'Diabetes');
      expect(loadedA.doctorName, 'Dr. Omar');
      expect(loadedA.doctorPhone, '+201009998888');
      expect(loadedA.emergencyName, 'Sara');
      expect(loadedA.emergencyPhone, '+201112223333');
      expect(loadedA.hasHealthInfo, isTrue);
      expect(loadedA.hasEmergencyOrDoctorInfo, isTrue);

      expect(loadedB.bloodType, 'A-');
      expect(loadedB.allergies, isEmpty);
      expect(loadedB.hasEmergencyOrDoctorInfo, isFalse);
    });

    test('computes age accurately across birthday boundary', () {
      const profile = UserProfileData(dateOfBirth: '2000-06-15');
      expect(profile.ageInYears(now: DateTime(2026, 6, 14)), 25);
      expect(profile.ageInYears(now: DateTime(2026, 6, 15)), 26);

      const invalid = UserProfileData(dateOfBirth: '2000-02-31');
      expect(invalid.parsedDateOfBirth, isNull);
      expect(invalid.ageInYears(now: DateTime(2026, 6, 15)), isNull);
    });
  });

  group('ProfileScreen', () {
    Widget wrap({
      required Locale locale,
      required String name,
      required Map<int, String> boxLabels,
      Future<void> Function(String name)? onUpdateDisplayName,
      ValueChanged<String>? onDisplayNameChanged,
      Future<void> Function(Map<int, String> labels)? onBoxLabelsChanged,
      Future<void> Function(String email)? onSendPasswordReset,
      Future<void> Function()? onSignOut,
    }) {
      return MaterialApp(
        theme: AppTheme.light,
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: const [
          AppStringsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: ProfileScreen(
            userKey: 'user-1',
            name: name,
            email: 'mohamed@example.com',
            themeMode: ThemeMode.light,
            locale: locale,
            boxLabels: boxLabels,
            boxes: const [
              MedicineBox(
                id: 1,
                boxNumber: 1,
                status: 'idle',
                ledStatus: 'GREEN',
                lockStatus: 'LOCKED',
              ),
              MedicineBox(
                id: 2,
                boxNumber: 2,
                status: 'due',
                ledStatus: 'YELLOW',
                lockStatus: 'UNLOCKED',
              ),
              MedicineBox(
                id: 3,
                boxNumber: 3,
                status: 'idle',
                ledStatus: 'OFF',
                lockStatus: 'LOCKED',
              ),
            ],
            assignments: const [
              Assignment(
                id: 10,
                medicationId: 100,
                boxId: 1,
                quantity: 1,
                startDate: '2026-01-01',
                isActive: true,
              ),
              Assignment(
                id: 11,
                medicationId: 101,
                boxId: 2,
                quantity: 1,
                startDate: '2026-01-01',
                isActive: true,
              ),
              Assignment(
                id: 12,
                medicationId: 102,
                boxId: 3,
                quantity: 1,
                startDate: '2026-01-01',
                isActive: false,
              ),
            ],
            doseLogs: [
              DoseLog(
                id: 1,
                boxNumber: 1,
                medicationName: 'Vitamin D',
                medicationDosage: '1 tab',
                scheduledAt: DateTime(2026, 12, 20, 8),
                status: 'confirmed',
              ),
              DoseLog(
                id: 2,
                boxNumber: 1,
                medicationName: 'Vitamin D',
                medicationDosage: '1 tab',
                scheduledAt: DateTime(2026, 12, 19, 8),
                status: 'confirmed',
              ),
              DoseLog(
                id: 3,
                boxNumber: 2,
                medicationName: 'Aspirin',
                medicationDosage: '1 tab',
                scheduledAt: DateTime(2026, 12, 18, 8),
                status: 'missed',
              ),
              DoseLog(
                id: 4,
                boxNumber: 2,
                medicationName: 'Aspirin',
                medicationDosage: '1 tab',
                scheduledAt: DateTime(2026, 12, 21, 8),
                status: 'pending',
              ),
              DoseLog(
                id: 5,
                boxNumber: 1,
                medicationName: 'Vitamin D',
                medicationDosage: '1 tab',
                scheduledAt: DateTime(2026, 12, 17, 8),
                confirmedAt: DateTime(2026, 12, 17, 8, 15),
                status: 'late',
              ),
            ],
            device: DeviceStatus(
              isOnline: true,
              lastSeenAt: DateTime(2026, 12, 20, 20, 30),
              firmwareVersion: '1.4.2',
              uptimeSeconds: 90000,
            ),
            onThemeModeChanged: (_) async {},
            onLocaleChanged: (_) async {},
            onDisplayNameChanged: onDisplayNameChanged ?? (_) {},
            onBoxLabelsChanged: onBoxLabelsChanged ?? (_) async {},
            onSignOut: onSignOut ?? () async {},
            onRemindersChanged: () {},
            onUpdateDisplayName: onUpdateDisplayName,
            onSendPasswordReset: onSendPasswordReset,
          ),
        ),
      );
    }

    Future<void> scrollTo(
      WidgetTester tester,
      Finder finder, {
      double delta = 300,
    }) async {
      await tester.scrollUntilVisible(
        finder,
        delta,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'renders adherence summary, device info, and saves health/contact edits in Arabic',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        String? updatedName;
        String? resetEmail;
        var signedOut = false;
        Map<int, String>? savedLabels;

        await tester.pumpWidget(
          wrap(
            locale: const Locale('ar'),
            name: 'محمد أحمد',
            boxLabels: const {1: 'الصباح', 2: 'الظهيرة', 3: 'المساء'},
            onUpdateDisplayName: (name) async => updatedName = name,
            onDisplayNameChanged: (name) => updatedName = name,
            onBoxLabelsChanged: (labels) async => savedLabels = labels,
            onSendPasswordReset: (email) async => resetEmail = email,
            onSignOut: () async => signedOut = true,
          ),
        );
        await tester.pumpAndSettle();

        // Stats: 3 taken / (3 taken + 1 missed) = 75%, including one late dose.
        expect(find.text('75%'), findsOneWidget);
        expect(find.text('3'), findsAtLeastNWidgets(1));
        expect(find.text('متأخرة'), findsOneWidget);
        expect(find.text('فائتة'), findsOneWidget);
        expect(find.text('م أ'), findsOneWidget);
        expect(find.text('محمد أحمد'), findsOneWidget);

        Finder editButtonFor(String sectionTitle) => find.descendant(
          of: find
              .ancestor(of: find.text(sectionTitle), matching: find.byType(Row))
              .first,
          matching: find.text('تعديل'),
        );

        // Edit health info.
        await scrollTo(tester, find.text('المعلومات الصحية'));
        await tester.tap(editButtonFor('المعلومات الصحية'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('O+'));
        await tester.tap(find.text('O+'));
        await tester.ensureVisible(find.byType(TextField).first);
        await tester.enterText(find.byType(TextField).first, '+201001112222');
        await tester.ensureVisible(find.byType(TextField).at(1));
        await tester.enterText(find.byType(TextField).at(1), 'البنسلين');
        await tester.ensureVisible(find.text('حفظ'));
        await tester.tap(find.text('حفظ'));
        await tester.pumpAndSettle();

        expect(find.text('O+'), findsOneWidget);
        expect(find.text('البنسلين'), findsOneWidget);
        expect(find.text('+201001112222'), findsOneWidget);

        // Verify persisted locally.
        final stored = await ProfilePreferences.load('user-1');
        expect(stored.bloodType, 'O+');
        expect(stored.allergies, 'البنسلين');

        // Edit emergency & doctor contact.
        await scrollTo(tester, find.text('الطوارئ والطبيب'));
        await tester.tap(editButtonFor('الطوارئ والطبيب'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'سارة');
        await tester.enterText(find.byType(TextField).at(1), '+201112223333');
        await tester.ensureVisible(find.text('حفظ'));
        await tester.tap(find.text('حفظ'));
        await tester.pumpAndSettle();
        expect(find.text('سارة'), findsOneWidget);
        expect(find.text('+201112223333'), findsOneWidget);

        // Device metadata visible & rename boxes.
        await scrollTo(tester, find.text('تعديل أسماء الصناديق'));
        expect(find.textContaining('1.4.2'), findsOneWidget);
        expect(find.textContaining('1ي 1س'), findsOneWidget);
        await tester.tap(find.text('تعديل أسماء الصناديق'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).first, 'الفطور');
        await tester.ensureVisible(find.text('حفظ'));
        await tester.tap(find.text('حفظ'));
        await tester.pumpAndSettle();
        expect(savedLabels?[1], 'الفطور');
        final storedBoxes = await BoxPreferences.loadLabels();
        expect(storedBoxes[1], 'الفطور');

        // Edit display name from account section.
        await scrollTo(tester, find.text('تعديل الاسم'));
        await tester.tap(find.text('تعديل الاسم').first);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).first, 'أحمد علي');
        await tester.tap(find.text('حفظ'));
        await tester.pumpAndSettle();
        expect(updatedName, 'أحمد علي');

        // Password reset confirmation.
        await scrollTo(tester, find.text('إعادة تعيين كلمة المرور'));
        await tester.tap(find.text('إعادة تعيين كلمة المرور'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('إرسال'));
        await tester.pumpAndSettle();
        expect(resetEmail, 'mohamed@example.com');

        // Let the floating reset confirmation snackbar dismiss before tapping Sign out.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // Sign out confirmation.
        await scrollTo(tester, find.text('تسجيل الخروج'));
        await tester.tap(find.text('تسجيل الخروج'));
        await tester.pumpAndSettle();
        expect(signedOut, isFalse);
        await tester.tap(find.text('تسجيل الخروج').last);
        await tester.pumpAndSettle();
        expect(signedOut, isTrue);
      },
    );

    testWidgets(
      'renders empty profile state cleanly in English without overflow',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('en'),
            supportedLocales: const [Locale('en'), Locale('ar')],
            localizationsDelegates: const [
              AppStringsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: ProfileScreen(
                userKey: 'empty-user',
                name: '',
                email: 'user@example.com',
                themeMode: ThemeMode.dark,
                locale: const Locale('en'),
                boxLabels: const {},
                onThemeModeChanged: (_) async {},
                onLocaleChanged: (_) async {},
                onDisplayNameChanged: (_) {},
                onBoxLabelsChanged: (_) async {},
                onSignOut: () async {},
                onRemindersChanged: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Friend'), findsOneWidget);
        expect(find.text('—'), findsOneWidget);
        expect(find.byIcon(Icons.person_rounded), findsOneWidget);
      },
    );
  });
}
