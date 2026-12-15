import 'package:flutter/material.dart';

class AppStrings {
  const AppStrings(this.locale);

  final Locale locale;

  static AppStrings of(BuildContext context) =>
      Localizations.of<AppStrings>(context, AppStrings)!;

  String get languageCode => locale.languageCode;
  bool get isArabic => languageCode == 'ar';

  String text(String key) =>
      (isArabic ? _arabic : _english)[key] ?? _english[key] ?? key;

  String authError(String code) {
    final key = switch (code) {
      'invalid-email' => 'errorInvalidEmail',
      'user-disabled' => 'errorUserDisabled',
      'user-not-found' => 'errorUserNotFound',
      'wrong-password' || 'invalid-credential' => 'errorCredentials',
      'email-already-in-use' => 'errorEmailInUse',
      'weak-password' => 'errorWeakPassword',
      'too-many-requests' => 'errorTooManyRequests',
      'network-request-failed' => 'errorNetwork',
      'operation-not-allowed' => 'errorProviderDisabled',
      _ => 'errorGeneric',
    };
    return text(key);
  }
}

class AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const AppStringsDelegate();

  @override
  bool isSupported(Locale locale) => ['en', 'ar'].contains(locale.languageCode);

  @override
  Future<AppStrings> load(Locale locale) async => AppStrings(locale);

  @override
  bool shouldReload(AppStringsDelegate old) => false;
}

const Map<String, String> _english = {
  'appName': 'DoseNest',
  'tagline': 'Smarter doses. Healthier life.',
  'welcome': 'Welcome',
  'welcomeBody': 'Manage your medications with ease and stay on track with every dose.',
  'continueAction': 'Continue',
  'setupTitle': 'Enable Reminders',
  'setupBody': 'Allow notifications and connect your smart pill box to receive your dose reminders on time.',
  'trackTitle': 'Track Your Medications',
  'trackBody': 'Follow your medication schedule and monitor your daily adherence with ease.',
  'login': 'Sign in',
  'signup': 'Create account',
  'registerTitle': 'Create your account',
  'registerSubtitle': 'Start managing your medications with confidence.',
  'loginTitle': 'Welcome back',
  'loginSubtitle': 'Sign in to continue to DoseNest.',
  'name': 'Full name',
  'email': 'Email address',
  'password': 'Password',
  'confirmPassword': 'Confirm password',
  'forgotPassword': 'Forgot password?',
  'forgotTitle': 'Reset your password',
  'forgotSubtitle': 'Enter your email address and we will send you a password reset link.',
  'sendReset': 'Send reset link',
  'resendReset': 'Resend link',
  'haveAccount': 'Already have an account?',
  'noAccount': "Don't have an account?",
  'termsPrefix': 'I agree to the',
  'terms': 'Terms of Service',
  'and': 'and',
  'privacy': 'Privacy Policy',
  'themeDark': 'Dark mode',
  'themeLight': 'Light mode',
  'language': 'العربية',
  'back': 'Back',
  'loading': 'Please wait…',
  'nameRequired': 'Please enter your full name.',
  'emailRequired': 'Please enter your email address.',
  'emailInvalid': 'Please enter a valid email address.',
  'passwordRequired': 'Please enter your password.',
  'passwordShort': 'Password must be at least 8 characters.',
  'passwordsMismatch': 'Passwords do not match.',
  'termsRequired': 'Please accept the Terms of Service and Privacy Policy to continue.',
  'registered': 'Your account has been created successfully.',
  'signedIn': 'Signed in successfully.',
  'resetSent':
      'If an account exists for this email address, a password reset link has been sent. Please check your inbox and spam folder.',
  'firebaseUnavailable':
      'Firebase is not configured yet. Please complete the platform setup and try again.',
  'errorInvalidEmail': 'The email address is invalid.',
  'errorUserDisabled': 'This account has been disabled.',
  'errorUserNotFound': 'No account was found for this email address.',
  'errorCredentials': 'The email address or password is incorrect.',
  'errorEmailInUse': 'An account with this email address already exists.',
  'errorWeakPassword': 'Please choose a stronger password.',
  'errorTooManyRequests': 'Too many attempts. Please try again later.',
  'errorNetwork': 'Unable to connect. Please check your internet connection.',
  'errorProviderDisabled': 'Email sign-in is not enabled in Firebase.',
  'errorGeneric': 'Something went wrong. Please try again.',
  'signedInAs': 'Signed in as',
  'signOut': 'Sign out',
  'accountReady': 'Your DoseNest account is ready.',
  'continue': 'Get started',
};

const Map<String, String> _arabic = {
  'appName': 'DoseNest',
  'tagline': 'جرعات أدق. حياة أصح.',
  'welcome': 'مرحبًا بك',
  'welcomeBody': 'أدِر أدويتك بسهولة، والتزم بمواعيد جرعاتك بكل دقة.',
  'continueAction': 'متابعة',
  'setupTitle': 'تفعيل التذكيرات',
  'setupBody': 'اسمح بالإشعارات وقم بربط علبة الدواء الذكية لتصلك تذكيرات الجرعات في مواعيدها.',
  'trackTitle': 'متابعة أدويتك',
  'trackBody': 'تابع جدول أدويتك واطّلع على التزامك اليومي بسهولة ووضوح.',
  'login': 'تسجيل الدخول',
  'signup': 'إنشاء حساب',
  'registerTitle': 'إنشاء حساب جديد',
  'registerSubtitle': 'ابدأ في إدارة أدويتك بثقة واطمئنان.',
  'loginTitle': 'مرحبًا بعودتك',
  'loginSubtitle': 'سجّل الدخول للمتابعة إلى DoseNest.',
  'name': 'الاسم الكامل',
  'email': 'البريد الإلكتروني',
  'password': 'كلمة المرور',
  'confirmPassword': 'تأكيد كلمة المرور',
  'forgotPassword': 'هل نسيت كلمة المرور؟',
  'forgotTitle': 'إعادة تعيين كلمة المرور',
  'forgotSubtitle': 'أدخل بريدك الإلكتروني وسنرسل إليك رابطًا لإعادة تعيين كلمة المرور.',
  'sendReset': 'إرسال رابط إعادة التعيين',
  'resendReset': 'إعادة إرسال الرابط',
  'haveAccount': 'لديك حساب بالفعل؟',
  'noAccount': 'ليس لديك حساب؟',
  'termsPrefix': 'أوافق على',
  'terms': 'شروط الاستخدام',
  'and': 'و',
  'privacy': 'سياسة الخصوصية',
  'themeDark': 'الوضع الداكن',
  'themeLight': 'الوضع الفاتح',
  'language': 'English',
  'back': 'رجوع',
  'loading': 'يرجى الانتظار…',
  'nameRequired': 'يرجى إدخال الاسم الكامل.',
  'emailRequired': 'يرجى إدخال البريد الإلكتروني.',
  'emailInvalid': 'يرجى إدخال بريد إلكتروني صحيح.',
  'passwordRequired': 'يرجى إدخال كلمة المرور.',
  'passwordShort': 'يجب ألا تقل كلمة المرور عن 8 أحرف.',
  'passwordsMismatch': 'كلمتا المرور غير متطابقتين.',
  'termsRequired': 'يرجى الموافقة على شروط الاستخدام وسياسة الخصوصية للمتابعة.',
  'registered': 'تم إنشاء الحساب بنجاح.',
  'signedIn': 'تم تسجيل الدخول بنجاح.',
  'resetSent':
      'إذا كان هذا البريد الإلكتروني مسجّلًا لدينا، فسيتم إرسال رابط لإعادة تعيين كلمة المرور. يرجى التحقق من صندوق الوارد والبريد غير المرغوب فيه.',
  'firebaseUnavailable':
      'لم يتم إعداد Firebase بعد. يرجى إكمال إعداد المنصة ثم المحاولة مرة أخرى.',
  'errorInvalidEmail': 'البريد الإلكتروني غير صالح.',
  'errorUserDisabled': 'تم تعطيل هذا الحساب.',
  'errorUserNotFound': 'لم يتم العثور على حساب مرتبط بهذا البريد الإلكتروني.',
  'errorCredentials': 'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
  'errorEmailInUse': 'يوجد حساب آخر مسجّل بهذا البريد الإلكتروني.',
  'errorWeakPassword': 'يرجى اختيار كلمة مرور أقوى.',
  'errorTooManyRequests': 'تم إجراء محاولات كثيرة. يرجى المحاولة لاحقًا.',
  'errorNetwork': 'تعذّر الاتصال. يرجى التحقق من الاتصال بالإنترنت.',
  'errorProviderDisabled': 'تسجيل الدخول بالبريد الإلكتروني غير مفعّل في Firebase.',
  'errorGeneric': 'حدث خطأ ما. يرجى المحاولة مرة أخرى.',
  'signedInAs': 'تم تسجيل الدخول باسم',
  'signOut': 'تسجيل الخروج',
  'accountReady': 'حسابك على DoseNest جاهز.',
  'continue': 'ابدأ الآن',
};
