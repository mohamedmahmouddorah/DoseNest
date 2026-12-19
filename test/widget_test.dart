import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dosenest/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'splash → welcome → setup → track → box setup → auth flow (first launch)',
    (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MyApp(
        onboardingSeen: false,
        initialThemeMode: ThemeMode.light,
        initialLocale: Locale('ar'),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    // 1. Welcome (locale comes from system/default, not from the screen)
    expect(find.text('مرحبًا بك'), findsOneWidget);

    // 2. Setup & Permissions (Enable Reminders)
    await tester.tap(find.text('متابعة'));
    await tester.pumpAndSettle();
    expect(find.text('تفعيل التذكيرات'), findsOneWidget);
    expect(
      find.text(
        'اسمح بالإشعارات وقم بربط علبة الدواء الذكية لتصلك تذكيرات الجرعات في مواعيدها.',
      ),
      findsOneWidget,
    );

    // 3. Track medications
    await tester.tap(find.text('متابعة'));
    await tester.pumpAndSettle();
    expect(find.text('متابعة أدويتك'), findsOneWidget);
    expect(
      find.text('تابع جدول أدويتك واطّلع على التزامك اليومي بسهولة ووضوح.'),
      findsOneWidget,
    );

    // 4. Get started → one-time box naming
    await tester.tap(find.text('ابدأ الآن'));
    await tester.pumpAndSettle();
    expect(find.text('إعداد صناديق الدواء'), findsOneWidget);
    await tester.ensureVisible(find.text('حفظ ومتابعة'));
    await tester.tap(find.text('حفظ ومتابعة'), warnIfMissed: false);
    await tester.pumpAndSettle();

    // 5. Sign in
    expect(find.text('مرحبًا بعودتك'), findsOneWidget);
    expect(find.text('البريد الإلكتروني'), findsOneWidget);

    // 6. Create account
    await tester.ensureVisible(find.text('إنشاء حساب'));
    await tester.tap(find.text('إنشاء حساب'));
    await tester.pumpAndSettle();
    expect(find.text('إنشاء حساب جديد'), findsOneWidget);
    await tester.ensureVisible(find.text('إنشاء حساب'));
    await tester.tap(find.text('إنشاء حساب'));
    await tester.pumpAndSettle();
    expect(find.text('يرجى إدخال الاسم الكامل.'), findsOneWidget);
  });
}
