import 'package:flutter/material.dart';

import '../localization/app_strings.dart';
import '../theme/app_colors.dart';
import '../utils/box_preferences.dart';
import '../widgets/auth_widgets.dart';

/// One-time, local naming of the three seeded physical boxes.
///
/// The API creates boxes automatically (1..3) and has no box write endpoint,
/// so this screen only stores human-friendly labels on the device.
class BoxSetupScreen extends StatefulWidget {
  const BoxSetupScreen({required this.onFinished, super.key});

  final Future<void> Function() onFinished;

  @override
  State<BoxSetupScreen> createState() => _BoxSetupScreenState();
}

class _BoxSetupScreenState extends State<BoxSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  late final Map<int, TextEditingController> _controllers =
      <int, TextEditingController>{};
  bool _busy = false;
  bool _controllersInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controllersInitialized) return;
    _controllersInitialized = true;
    final strings = AppStrings.of(context);
    for (var number = 1; number <= BoxPreferences.boxCount; number++) {
      _controllers[number] = TextEditingController(
        text: '${strings.text('box')} $number',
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

  Future<void> _finish() async {
    if (_busy) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await BoxPreferences.saveLabels(
        _controllers.map(
          (number, controller) =>
              MapEntry<int, String>(number, controller.text.trim()),
        ),
      );
      if (!mounted) return;
      await widget.onFinished();
    } catch (error) {
      if (mounted) {
        showAppMessage(context, AppStrings.of(context).text('errorGeneric'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: AuthBackground(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const BrandMark(size: 96),
                    const SizedBox(height: 24),
                    Text(
                      strings.text('boxSetupTitle'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      strings.text('boxSetupBody'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.muted(context),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 26),
                    for (final entry in _controllers.entries) ...[
                      TextFormField(
                        controller: entry.value,
                        textInputAction: entry.key == BoxPreferences.boxCount
                            ? TextInputAction.done
                            : TextInputAction.next,
                        decoration: InputDecoration(
                          labelText:
                              '${strings.text('box')} ${entry.key} · '
                              '${strings.text('boxName')}',
                          prefixIcon: const Icon(Icons.inventory_2_outlined),
                        ),
                        validator: (value) =>
                            (value == null || value.trim().isEmpty)
                            ? strings.text('boxNameRequired')
                            : null,
                      ),
                      const SizedBox(height: 14),
                    ],
                    const SizedBox(height: 10),
                    PrimaryButton(
                      label: strings.text('finishSetup'),
                      icon: Icons.check_rounded,
                      busy: _busy,
                      onPressed: _busy ? null : _finish,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
