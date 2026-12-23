import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/vault_image.dart';
import '../../providers/images_controller.dart';
import '../../services/expiry_notifier.dart';
import '../../services/expiry_scanner.dart';
import '../../widgets/common.dart';

/// Bottom sheet to rename a picture and set its expiry date and alert time.
Future<void> showImageDetailsSheet(BuildContext context, String imageId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _DetailsSheet(imageId: imageId),
  );
}

class _DetailsSheet extends StatefulWidget {
  const _DetailsSheet({required this.imageId});
  final String imageId;

  @override
  State<_DetailsSheet> createState() => _DetailsSheetState();
}

class _DetailsSheetState extends State<_DetailsSheet> {
  late final TextEditingController _name;
  DateTime? _expiry;
  late int _alertDays;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final image = context.read<ImagesController>().imageById(widget.imageId);
    _name = TextEditingController(text: image?.name ?? '');
    _expiry = image?.expiresOn;
    _alertDays = image?.alertDays ?? VaultImage.defaultAlertDays;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiry ?? now.add(const Duration(days: 365)),
      firstDate: DateTime(1990),
      lastDate: DateTime(2100),
      helpText: 'Expiry date',
    );
    if (picked != null) setState(() => _expiry = picked);
  }

  /// Reads the text on the picture (on this device) and suggests a date.
  Future<void> _scan() async {
    final images = context.read<ImagesController>();
    final scanner = context.read<ExpiryScanner>();
    try {
      final date = await runWithProgress(context, 'Reading the picture on this device\u2026',
          () async => scanner.scan(await images.imageBytes(widget.imageId)));
      if (!mounted) return;
      if (date == null) {
        showSnack(context, 'No date found. Please pick the date yourself.');
      } else {
        setState(() => _expiry = date);
        showSnack(context, 'Found ${formatDay(date)}. Please check that it is correct.');
      }
    } on PlatformException catch (e) {
      if (mounted) {
        showSnack(
          context,
          e.code == 'ocr_failed'
              ? 'Text reading needs Google Play services and may still be '
                  'downloading. Try again in a minute, or pick the date yourself.'
              : 'Could not read this picture. Pick the date yourself.',
        );
      }
    } catch (_) {
      if (mounted) showSnack(context, 'Could not read this picture. Pick the date yourself.');
    }
  }

  Future<void> _save() async {
    final images = context.read<ImagesController>();
    final notifier = context.read<ExpiryNotifier>();
    final navigator = Navigator.of(context);
    final image = images.imageById(widget.imageId);
    if (image == null) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      showSnack(context, 'Enter a name.');
      return;
    }
    setState(() => _saving = true);
    final expiry = _expiry;
    final updated = (expiry == null
            ? image.copyWith(name: name, clearExpiry: true, alertDays: _alertDays)
            : image.copyWith(
                name: name,
                expiresOn: DateTime(expiry.year, expiry.month, expiry.day),
                alertDays: _alertDays,
              ));
    try {
      if (expiry != null) await notifier.requestPermission();
      await images.updateImage(updated);
      navigator.pop();
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        showSnack(context, 'Could not save. Please try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Image details', style: AppText.h2),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                decoration: appInput(label: 'Name', icon: Icons.label_outline_rounded),
              ),
              const SizedBox(height: 20),
              const Text('EXPIRY DATE', style: AppText.label),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.event_rounded, color: AppColors.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _expiry == null ? 'Not set' : formatDay(_expiry!),
                        style: AppText.title,
                      ),
                    ),
                    if (_expiry != null)
                      IconButton(
                        tooltip: 'Clear date',
                        onPressed: () => setState(() => _expiry = null),
                        icon: const Icon(Icons.close_rounded),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: SecondaryButton(label: 'Pick date', onPressed: _pickDate),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SecondaryButton(label: 'Read from picture', onPressed: _scan),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Text('ALERT ME BEFORE', style: AppText.label),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final days in VaultImage.alertOptions)
                    ChoiceChip(
                      label: Text('$days days'),
                      selected: _alertDays == days,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _alertDays = days),
                      selectedColor: AppColors.primary,
                      backgroundColor: AppColors.surface,
                      labelStyle: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _alertDays == days ? Colors.white : AppColors.navy,
                      ),
                      side: BorderSide(
                        color: _alertDays == days ? AppColors.primary : AppColors.border,
                      ),
                      shape: const StadiumBorder(),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'You get a reminder when the alert period starts and on the expiry day. '
                'Reminders never show the file name.',
                style: AppText.caption,
              ),
              const SizedBox(height: 20),
              PrimaryButton(
                label: 'Save',
                icon: Icons.check_rounded,
                busy: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
