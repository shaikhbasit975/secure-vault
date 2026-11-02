import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/security/password_generator.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/settings_controller.dart';
import '../../services/clipboard_service.dart';
import '../../widgets/common.dart';

/// Bottom sheet that generates a random password. When [pick] is true the
/// sheet returns the chosen password to the caller.
Future<String?> showPasswordGenerator(BuildContext context, {bool pick = false}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _GeneratorSheet(pick: pick),
  );
}

class _GeneratorSheet extends StatefulWidget {
  const _GeneratorSheet({required this.pick});
  final bool pick;

  @override
  State<_GeneratorSheet> createState() => _GeneratorSheetState();
}

class _GeneratorSheetState extends State<_GeneratorSheet> {
  final _generator = PasswordGenerator();
  double _length = 16;
  bool _upper = true;
  bool _lower = true;
  bool _digits = true;
  bool _symbols = true;
  String _password = '';

  @override
  void initState() {
    super.initState();
    _regenerate();
  }

  void _regenerate() {
    try {
      _password = _generator.generate(
        length: _length.round(),
        upper: _upper,
        lower: _lower,
        digits: _digits,
        symbols: _symbols,
      );
    } on ArgumentError {
      _password = '';
    }
    setState(() {});
  }

  void _toggle(bool value, void Function(bool) assign) {
    final selected = [_upper, _lower, _digits, _symbols].where((v) => v).length;
    // Keep at least one character type selected.
    if (!value && selected == 1) return;
    assign(value);
    _regenerate();
  }

  Future<void> _copy() async {
    final seconds = context.read<SettingsController>().clipboardClearSeconds;
    await context.read<ClipboardService>().copy(_password, clearAfterSeconds: seconds);
    if (mounted) showSnack(context, 'Copied. Clipboard clears in $seconds seconds.');
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Password generator', style: AppText.h2),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        _password,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Generate another',
                      onPressed: _regenerate,
                      icon: const Icon(Icons.refresh_rounded, color: AppColors.primary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Text('Length', style: AppText.label),
                  const Spacer(),
                  Text('${_length.round()}', style: AppText.title),
                ],
              ),
              Slider(
                value: _length,
                min: PasswordGenerator.minLength.toDouble(),
                max: PasswordGenerator.maxLength.toDouble(),
                divisions: PasswordGenerator.maxLength - PasswordGenerator.minLength,
                activeColor: AppColors.primary,
                onChanged: (v) {
                  _length = v;
                  _regenerate();
                },
              ),
              _option('Uppercase letters (A-Z)', _upper, (v) => _toggle(v, (x) => _upper = x)),
              _option('Lowercase letters (a-z)', _lower, (v) => _toggle(v, (x) => _lower = x)),
              _option('Numbers (0-9)', _digits, (v) => _toggle(v, (x) => _digits = x)),
              _option('Symbols (!@#\$...)', _symbols, (v) => _toggle(v, (x) => _symbols = x)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SecondaryButton(label: 'Copy', onPressed: _copy),
                  ),
                  if (widget.pick) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: PrimaryButton(
                        label: 'Use password',
                        onPressed: () => Navigator.pop(context, _password),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _option(String label, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(label, style: AppText.body),
      value: value,
      onChanged: onChanged,
    );
  }
}
