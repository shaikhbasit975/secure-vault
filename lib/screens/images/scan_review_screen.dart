import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/vault_image.dart';
import '../../providers/images_controller.dart';
import '../../services/expiry_notifier.dart';
import '../../services/expiry_scanner.dart';
import '../../services/file_channel_service.dart';
import '../../widgets/common.dart';
import 'folder_picker.dart';

/// Shown right after scanning: check the pages, name the document, choose the
/// folder and expiry date, then save everything encrypted. Nothing is stored
/// until "Save" is pressed; cancelling discards the pages.
class ScanReviewScreen extends StatefulWidget {
  const ScanReviewScreen({super.key, required this.pages, required this.defaultName});

  final List<Uint8List> pages;
  final String defaultName;

  @override
  State<ScanReviewScreen> createState() => _ScanReviewScreenState();
}

class _ScanReviewScreenState extends State<ScanReviewScreen> {
  late final List<Uint8List> _pages = List.of(widget.pages);
  late final TextEditingController _name = TextEditingController(text: widget.defaultName);
  late bool _group = widget.pages.length > 1;
  String? _folderId;
  DateTime? _expiry;
  bool _expiryDetected = false;
  bool _detecting = true;
  int _alertDays = VaultImage.defaultAlertDays;
  bool _makePdf = false;
  bool _saving = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _folderId = context.read<ImagesController>().currentFolderId;
    _detectExpiry();
  }

  @override
  void dispose() {
    _name.dispose();
    // Do not leave the plain scans lying around in memory.
    for (final page in widget.pages) {
      page.fillRange(0, page.length, 0);
    }
    super.dispose();
  }

  /// Looks for an expiry date on the first page (on the device).
  Future<void> _detectExpiry() async {
    final scanner = context.read<ExpiryScanner>();
    try {
      final date = await scanner.scan(_pages.first);
      if (!mounted) return;
      setState(() {
        _detecting = false;
        if (date != null && _expiry == null) {
          _expiry = date;
          _expiryDetected = true;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _detecting = false);
    }
  }

  String _folderPath(ImagesController images) {
    final names = <String>[];
    var folder = images.folderById(_folderId);
    while (folder != null && names.length < 32) {
      names.insert(0, folder.name);
      folder = images.folderById(folder.parentId);
    }
    return names.isEmpty ? 'All images' : names.join(' / ');
  }

  Future<void> _chooseFolder() async {
    final images = context.read<ImagesController>();
    final choice = await showFolderPicker(
      context,
      images,
      title: 'Save in',
      currentFolderId: _folderId,
    );
    if (choice != null && mounted) setState(() => _folderId = choice.id);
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
    if (picked != null && mounted) {
      setState(() {
        _expiry = picked;
        _expiryDetected = false;
      });
    }
  }

  Future<bool> _confirmDiscard() {
    return showConfirmDialog(
      context,
      title: 'Discard this scan?',
      message: 'The scanned pages have not been saved yet.',
      confirmLabel: 'Discard',
      destructive: true,
    );
  }

  Future<void> _save() async {
    final images = context.read<ImagesController>();
    final files = context.read<FileChannelService>();
    final notifier = context.read<ExpiryNotifier>();
    final navigator = Navigator.of(context);
    final typed = _name.text.trim();
    final name = typed.isEmpty ? widget.defaultName : typed;
    setState(() => _saving = true);

    try {
      var target = _folderId;
      if (_pages.length > 1 && _group) {
        String? createdId;
        String? lastError;
        for (var n = 1; n <= 20 && createdId == null; n++) {
          final result = await images.createFolderAt(target, n == 1 ? name : '$name ($n)');
          createdId = result.id;
          lastError = result.error;
        }
        if (createdId == null) throw StateError(lastError ?? 'Could not create the folder.');
        target = createdId;
      }

      final ids = <String>[];
      final errors = <String>[];
      for (var i = 0; i < _pages.length; i++) {
        final fileName = _pages.length == 1 ? '$name.jpg' : '$name - p${i + 1}.jpg';
        final error = await images.addImage(
          ImportItem(name: fileName, mime: 'image/jpeg', bytes: _pages[i]),
          folderId: target,
          inCurrentFolder: false,
        );
        if (error == null) {
          ids.add(images.lastAddedImageId!);
        } else {
          errors.add(error);
        }
      }
      if (ids.isEmpty) throw StateError(errors.isEmpty ? 'Nothing was saved.' : errors.first);

      final expiry = _expiry;
      if (expiry != null) {
        await notifier.requestPermission();
        final day = DateTime(expiry.year, expiry.month, expiry.day);
        for (final id in ids) {
          final image = images.imageById(id);
          if (image != null) {
            await images.updateImage(image.copyWith(expiresOn: day, alertDays: _alertDays));
          }
        }
      }

      if (_makePdf) {
        try {
          final pdf = await images.exportPdf(ids);
          await files.saveBytes(suggestedName: '$name.pdf', mime: 'application/pdf', bytes: pdf);
        } catch (_) {
          if (mounted) showSnack(context, 'Saved, but the PDF could not be created.');
        }
      }

      _finished = true;
      navigator.pop(ids.length);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showSnack(context, e is StateError ? e.message : 'Could not save the scan. Please try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final images = context.watch<ImagesController>();
    return PopScope(
      canPop: _finished || _saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmDiscard()) navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          foregroundColor: AppColors.navy,
          title: const Text('Review scan', style: AppText.title),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            children: [
              Text(
                '${_pages.length} page${_pages.length == 1 ? '' : 's'}',
                style: AppText.label,
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 170,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _pages.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, i) => _PageThumb(
                    bytes: _pages[i],
                    number: i + 1,
                    onRemove: _pages.length > 1
                        ? () => setState(() => _pages.removeAt(i))
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                decoration: appInput(label: 'Document name', icon: Icons.description_outlined),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              AppCard(
                onTap: _chooseFolder,
                child: Row(
                  children: [
                    const Icon(Icons.folder_outlined, color: AppColors.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Save in', style: AppText.caption),
                          Text(_folderPath(images), style: AppText.title),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                  ],
                ),
              ),
              if (_pages.length > 1)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Put the pages in a new folder', style: AppText.title),
                  subtitle: Text(
                    'Folder "${_name.text.trim().isEmpty ? widget.defaultName : _name.text.trim()}"',
                    style: AppText.caption,
                  ),
                  value: _group,
                  onChanged: (v) => setState(() => _group = v),
                ),
              const SizedBox(height: 12),
              const Text('EXPIRY DATE (OPTIONAL)', style: AppText.label),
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _expiry == null
                                ? (_detecting ? 'Looking for a date\u2026' : 'Not set')
                                : formatDay(_expiry!),
                            style: AppText.title,
                          ),
                          if (_expiry != null && _expiryDetected)
                            const Text(
                              'Read from the scan. Please check it.',
                              style: AppText.caption,
                            ),
                        ],
                      ),
                    ),
                    if (_expiry != null)
                      IconButton(
                        tooltip: 'Clear date',
                        onPressed: () => setState(() {
                          _expiry = null;
                          _expiryDetected = false;
                        }),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    TextButton(onPressed: _pickDate, child: const Text('Pick')),
                  ],
                ),
              ),
              if (_expiry != null) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final days in VaultImage.alertOptions)
                      ChoiceChip(
                        label: Text('Alert $days d'),
                        selected: _alertDays == days,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _alertDays = days),
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.surface,
                        labelStyle: TextStyle(
                          fontSize: 12.5,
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
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Also save a PDF copy', style: AppText.title),
                subtitle: const Text(
                  'You choose where. The PDF is not encrypted.',
                  style: AppText.caption,
                ),
                value: _makePdf,
                onChanged: (v) => setState(() => _makePdf = v),
              ),
              const SizedBox(height: 12),
              PrimaryButton(
                label: 'Save ${_pages.length} page${_pages.length == 1 ? '' : 's'} (encrypted)',
                icon: Icons.lock_outline_rounded,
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

class _PageThumb extends StatelessWidget {
  const _PageThumb({required this.bytes, required this.number, required this.onRemove});

  final Uint8List bytes;
  final int number;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.memory(
            bytes,
            height: 170,
            fit: BoxFit.cover,
            cacheHeight: 500,
            gaplessPlayback: true,
          ),
        ),
        Positioned(
          left: 6,
          bottom: 6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.navy,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$number',
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        if (onRemove != null)
          Positioned(
            top: 4,
            right: 4,
            child: Material(
              color: Colors.white,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onRemove,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close_rounded, size: 18, color: AppColors.danger),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
