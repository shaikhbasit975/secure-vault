import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../widgets/pin_pad.dart';

/// Reusable 6-digit PIN entry (dots + numeric keypad).
///
/// [onCompleted] runs when the sixth digit is entered. The entered digits are
/// always cleared afterwards, so a wrong PIN never stays on screen.
class PinEntryView extends StatefulWidget {
  const PinEntryView({
    super.key,
    required this.title,
    required this.onCompleted,
    this.subtitle,
    this.errorText,
    this.header,
    this.footer,
    this.bottomLeft,
    this.enabled = true,
    this.allowReveal = false,
  });

  final String title;
  final String? subtitle;
  final String? errorText;
  final Widget? header;
  final Widget? footer;
  final Widget? bottomLeft;
  final bool enabled;
  final bool allowReveal;
  final Future<void> Function(String pin) onCompleted;

  @override
  State<PinEntryView> createState() => _PinEntryViewState();
}

class _PinEntryViewState extends State<PinEntryView> {
  String _pin = '';
  bool _reveal = false;
  bool _busy = false;

  bool get _inputEnabled => widget.enabled && !_busy;

  void _onDigit(String digit) {
    if (!_inputEnabled || _pin.length >= Validators.pinLength) return;
    HapticFeedback.selectionClick();
    setState(() => _pin += digit);
    if (_pin.length == Validators.pinLength) _submit();
  }

  void _onBackspace() {
    if (!_inputEnabled || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _submit() async {
    final pin = _pin;
    setState(() => _busy = true);
    try {
      await widget.onCompleted(pin);
    } finally {
      if (mounted) {
        setState(() {
          _pin = '';
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.errorText != null;
    return SafeArea(
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.header != null) ...[
                      widget.header!,
                      const SizedBox(height: 20),
                    ],
                    Text(widget.title, style: AppText.h1, textAlign: TextAlign.center),
                    if (widget.subtitle != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        widget.subtitle!,
                        style: AppText.caption.copyWith(fontSize: 14),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 28),
                    PinDots(
                      length: Validators.pinLength,
                      filled: _pin.length,
                      reveal: _reveal ? _pin : null,
                      hasError: hasError,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 40,
                      child: _busy
                          ? const Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2.5),
                              ),
                            )
                          : Text(
                              widget.errorText ?? '',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.danger,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                    ),
                    if (widget.allowReveal)
                      TextButton.icon(
                        onPressed: () => setState(() => _reveal = !_reveal),
                        icon: Icon(
                          _reveal
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 18,
                        ),
                        label: Text(_reveal ? 'Hide PIN' : 'Show PIN'),
                      ),
                    if (widget.footer != null) widget.footer!,
                  ],
                ),
              ),
            ),
          ),
          PinPad(
            onDigit: _onDigit,
            onBackspace: _onBackspace,
            enabled: _inputEnabled,
            bottomLeft: widget.bottomLeft,
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
