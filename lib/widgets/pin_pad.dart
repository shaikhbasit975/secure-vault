import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

class PinDots extends StatelessWidget {
  const PinDots({
    super.key,
    required this.length,
    required this.filled,
    this.reveal,
    this.hasError = false,
  });

  final int length;
  final int filled;
  final String? reveal;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: SizedBox(
              width: 26,
              height: 32,
              child: Center(child: _cell(i)),
            ),
          ),
      ],
    );
  }

  Widget _cell(int index) {
    final isFilled = index < filled;
    if (isFilled && reveal != null && index < reveal!.length) {
      return Text(
        reveal![index],
        style: const TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w700,
          color: AppColors.navy,
        ),
      );
    }
    final color = hasError ? AppColors.danger : AppColors.primary;
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isFilled ? color : Colors.transparent,
        border: Border.all(color: isFilled ? color : AppColors.border, width: 2),
      ),
    );
  }
}

class PinPad extends StatelessWidget {
  const PinPad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    this.enabled = true,
    this.bottomLeft,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final bool enabled;
  final Widget? bottomLeft;

  static const double keySize = 70;

  @override
  Widget build(BuildContext context) {
    Widget row(List<Widget> cells) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: cells,
          ),
        );
    Widget digit(String d) =>
        _PadKey(label: d, onTap: enabled ? () => onDigit(d) : null);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row([digit('1'), digit('2'), digit('3')]),
          row([digit('4'), digit('5'), digit('6')]),
          row([digit('7'), digit('8'), digit('9')]),
          row([
            SizedBox(width: keySize, height: keySize, child: bottomLeft),
            digit('0'),
            _PadKey(
              icon: Icons.backspace_outlined,
              onTap: enabled ? onBackspace : null,
            ),
          ]),
        ],
      ),
    );
  }
}

class _PadKey extends StatelessWidget {
  const _PadKey({this.label, this.icon, required this.onTap});

  final String? label;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: PinPad.keySize,
      height: PinPad.keySize,
      child: Material(
        color: icon != null ? Colors.transparent : AppColors.surface,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Center(
            child: label != null
                ? Text(
                    label!,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w500,
                      color: AppColors.navy,
                    ),
                  )
                : Icon(icon, color: AppColors.navy, size: 24),
          ),
        ),
      ),
    );
  }
}
