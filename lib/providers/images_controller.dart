import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../core/database/encrypted_repository.dart';
import '../core/utils/ids.dart';
import '../core/utils/pdf_builder.dart';
import '../core/utils/thumbnailer.dart';
import '../models/vault_folder.dart';
import '../models/vault_image.dart';
import '../services/expiry_notifier.dart';
import '../services/image_file_store.dart';

class ImportItem {
  const ImportItem({required this.name, required this.mime, required this.bytes});
  final String name;
  final String mime;
  final Uint8List bytes;
}

typedef Thumbnailer = Future<Uint8List> Function(Uint8List bytes);

/// Image vault state: folders (any depth), pictures, expiry alerts.
class ImagesController extends ChangeNotifier {
  ImagesController({
    required EncryptedRepository<VaultImage> images,
    required EncryptedRepository<VaultFolder> folders,
    required ImageFileStore files,
    ExpiryNotifier? notifier,
    VoidCallback? onChanged,
    Thumbnailer? thumbnailer,
    DateTime Function()? clock,
  })  : _images = images,
        _folders = folders,
        _files = files,
        _notifier = notifier,
        _onChanged = onChanged,
        _thumbnailer = thumbnailer ?? makeThumbnail,
        _clock = clock ?? DateTime.now;

  static const _thumbCacheSize = 150;

  final EncryptedRepository<VaultImage> _images;
  final EncryptedRepository<VaultFolder> _folders;
  final ImageFileStore _files;
  final ExpiryNotifier? _notifier;
  final VoidCallback? _onChanged;
  final Thumbnailer _thumbnailer;
  final DateTime Function() _clock;

  List<VaultFolder> _allFolders = const [];
  List<VaultImage> _allImages = const [];
  String? _currentFolderId;
  bool _loaded = false;
  bool _alertPending = false;
  String? _loadError;
  String? _lastAddedImageId;
  final LinkedHashMap<String, Uint8List> _thumbs = LinkedHashMap();

  bool get loaded => _loaded;
  String? get loadError => _loadError;

  /// Id of the picture stored by the most recent successful [addImage].
  String? get lastAddedImageId => _lastAddedImageId;
  List<VaultFolder> get allFolders => _allFolders;
  List<VaultImage> get allImages => _allImages;
  int get totalImages => _allImages.length;
  String? get currentFolderId => _currentFolderId;

  VaultFolder? folderById(String? id) {
    if (id == null) return null;
    for (final f in _allFolders) {
      if (f.id == id) return f;
    }
    return null;
  }

  VaultImage? imageById(String id) {
    for (final i in _allImages) {
      if (i.id == id) return i;
    }
    return null;
  }

  /// Folders from the top level down to the current folder.
  List<VaultFolder> get breadcrumb {
    final path = <VaultFolder>[];
    var folder = folderById(_currentFolderId);
    while (folder != null && path.length < 64) {
      path.insert(0, folder);
      folder = folderById(folder.parentId);
    }
    return path;
  }

  /// Folders directly inside [parentId] (null = top level), A-Z.
  List<VaultFolder> childrenOf(String? parentId) {
    return _allFolders.where((f) => f.parentId == parentId).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// Folders shown in the current location.
  List<VaultFolder> get subfolders => childrenOf(_currentFolderId);

  /// Pictures shown in the current location, newest first.
  List<VaultImage> get imagesHere {
    return _allImages.where((i) => i.folderId == _currentFolderId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  /// Ids of [folderId] and every folder below it.
  Set<String> folderTree(String folderId) {
    final ids = <String>{folderId};
    var grew = true;
    while (grew) {
      grew = false;
      for (final f in _allFolders) {
        if (f.parentId != null && ids.contains(f.parentId) && ids.add(f.id)) {
          grew = true;
        }
      }
    }
    return ids;
  }

  int imageCountIn(String folderId) {
    final tree = folderTree(folderId);
    return _allImages.where((i) => i.folderId != null && tree.contains(i.folderId)).length;
  }

  /// Expired or soon-to-expire pictures, most urgent first.
  List<VaultImage> get expiryAlerts {
    final now = _clock();
    final list = _allImages.where((i) {
      final s = i.statusAt(now);
      return s == ExpiryStatus.soon || s == ExpiryStatus.expired;
    }).toList()
      ..sort((a, b) => a.daysLeft(now)!.compareTo(b.daysLeft(now)!));
    return list;
  }

  int get expiredCount =>
      _allImages.where((i) => i.statusAt(_clock()) == ExpiryStatus.expired).length;

  bool get alertPending => _alertPending;

  /// Returns true once per unlock when an alert dialog should be shown.
  bool consumeAlert() {
    final pending = _alertPending;
    _alertPending = false;
    return pending;
  }

  // ---- loading ---------------------------------------------------------------

  Future<void> load() async {
    try {
      _allFolders = await _folders.all();
      _allImages = await _images.all();
      _loadError = null;
      _alertPending = expiryAlerts.isNotEmpty;
    } catch (_) {
      _allFolders = const [];
      _allImages = const [];
      _loadError = 'Could not load images.';
    }
    _loaded = true;
    notifyListeners();
    await _notifier?.reschedule(_allImages, now: _clock());
  }

  void clear() {
    _allFolders = const [];
    _allImages = const [];
    _currentFolderId = null;
    _loaded = false;
    _alertPending = false;
    _loadError = null;
    _thumbs.clear();
    notifyListeners();
  }

  // ---- navigation --------------------------------------------------------------

  void openFolder(String? id) {
    _currentFolderId = id;
    notifyListeners();
  }

  /// Returns false when already at the top level.
  bool goUp() {
    final current = folderById(_currentFolderId);
    if (current == null) return false;
    _currentFolderId = current.parentId;
    notifyListeners();
    return true;
  }

  // ---- folders ---------------------------------------------------------------

  String? _validateFolderName(String name, String? parentId, {String? ignoreId}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Enter a folder name.';
    if (trimmed.length > 40) return 'Use at most 40 characters.';
    final clash = _allFolders.any((f) =>
        f.id != ignoreId &&
        f.parentId == parentId &&
        f.name.toLowerCase() == trimmed.toLowerCase());
    if (clash) return 'A folder with this name already exists here.';
    return null;
  }

  /// Creates a folder inside the current folder. Returns an error or null.
  Future<String?> createFolder(String name) async =>
      (await createFolderAt(_currentFolderId, name)).error;

  /// Creates a folder inside [parentId] (null = top level) and returns its id,
  /// or an error message.
  Future<({String? id, String? error})> createFolderAt(String? parentId, String name) async {
    final error = _validateFolderName(name, parentId);
    if (error != null) return (id: null, error: error);
    final now = _clock();
    final folder = VaultFolder(
      id: newId(),
      name: name.trim(),
      parentId: parentId,
      createdAt: now,
      updatedAt: now,
    );
    await _folders.upsert(folder);
    _allFolders = [..._allFolders, folder];
    notifyListeners();
    _onChanged?.call();
    return (id: folder.id, error: null);
  }

  Future<String?> renameFolder(String id, String name) async {
    final folder = folderById(id);
    if (folder == null) return 'Folder not found.';
    final error = _validateFolderName(name, folder.parentId, ignoreId: id);
    if (error != null) return error;
    final updated = folder.copyWith(name: name.trim(), updatedAt: _clock());
    await _folders.upsert(updated);
    _allFolders = [for (final f in _allFolders) f.id == id ? updated : f];
    notifyListeners();
    _onChanged?.call();
    return null;
  }

  /// Deletes the folder, every folder inside it and every picture inside.
  Future<void> deleteFolder(String id) async {
    final tree = folderTree(id);
    final doomed = _allImages.where((i) => i.folderId != null && tree.contains(i.folderId)).toList();
    for (final image in doomed) {
      await _files.delete(image.id);
      await _images.delete(image.id);
      _thumbs.remove(image.id);
    }
    for (final folderId in tree) {
      await _folders.delete(folderId);
    }
    if (_currentFolderId != null && tree.contains(_currentFolderId)) {
      _currentFolderId = folderById(id)?.parentId;
    }
    _allImages = _allImages.where((i) => !doomed.any((d) => d.id == i.id)).toList();
    _allFolders = _allFolders.where((f) => !tree.contains(f.id)).toList();
    notifyListeners();
    _onChanged?.call();
    await _notifier?.reschedule(_allImages, now: _clock());
  }

  // ---- pictures ----------------------------------------------------------------

  /// Encrypts and stores one picture. By default it goes into the folder that
  /// is open; pass `inCurrentFolder: false` with [folderId] (null = top level)
  /// to choose another one. Returns an error message, or null on success.
  Future<String?> addImage(
    ImportItem item, {
    String? folderId,
    bool inCurrentFolder = true,
  }) async {
    if (item.bytes.isEmpty) return '${item.name}: the file is empty.';
    if (item.bytes.length > ImageFileStore.maxImageBytes) {
      return '${item.name}: larger than 30 MB.';
    }
    final Uint8List thumb;
    try {
      thumb = await _thumbnailer(item.bytes);
    } on UnsupportedImageException {
      return '${item.name}: not a supported image.';
    }
    final id = newId();
    final now = _clock();
    await _files.save(id, item.bytes, thumb);
    final image = VaultImage(
      id: id,
      folderId: inCurrentFolder ? _currentFolderId : folderId,
      name: item.name,
      mime: item.mime,
      sizeBytes: item.bytes.length,
      createdAt: now,
      updatedAt: now,
    );
    try {
      await _images.upsert(image);
    } catch (_) {
      await _files.delete(id);
      rethrow;
    }
    _allImages = [..._allImages, image];
    _lastAddedImageId = id;
    _thumbs[id] = thumb;
    notifyListeners();
    _onChanged?.call();
    return null;
  }

  Future<void> updateImage(VaultImage image) async {
    final updated = image.copyWith(updatedAt: _clock());
    await _images.upsert(updated);
    _allImages = [for (final i in _allImages) i.id == updated.id ? updated : i];
    notifyListeners();
    _onChanged?.call();
    await _notifier?.reschedule(_allImages, now: _clock());
  }

  Future<void> moveImages(Iterable<String> ids, String? folderId) async {
    for (final id in ids.toList()) {
      final image = imageById(id);
      if (image == null) continue;
      final moved = folderId == null
          ? image.copyWith(moveToRoot: true, updatedAt: _clock())
          : image.copyWith(folderId: folderId, updatedAt: _clock());
      await _images.upsert(moved);
      _allImages = [for (final i in _allImages) i.id == id ? moved : i];
    }
    notifyListeners();
    _onChanged?.call();
  }

  Future<void> deleteImages(Iterable<String> ids) async {
    final doomed = ids.toSet();
    for (final id in doomed) {
      await _files.delete(id);
      await _images.delete(id);
      _thumbs.remove(id);
    }
    _allImages = _allImages.where((i) => !doomed.contains(i.id)).toList();
    notifyListeners();
    _onChanged?.call();
    await _notifier?.reschedule(_allImages, now: _clock());
  }

  // ---- bytes -----------------------------------------------------------------

  /// Builds a PDF (one page per picture, in the given order) from stored pictures.
  Future<Uint8List> exportPdf(List<String> ids) async {
    final pages = <PdfImage>[];
    for (final id in ids) {
      pages.add(await PdfBuilder.fromImageBytes(await imageBytes(id)));
    }
    return PdfBuilder.build(pages);
  }

  Future<Uint8List> imageBytes(String id) => _files.read(id, ImageFileKind.image);

  Future<Uint8List> thumbBytes(String id) async {
    final cached = _thumbs.remove(id);
    if (cached != null) {
      _thumbs[id] = cached;
      return cached;
    }
    final bytes = await _files.read(id, ImageFileKind.thumb);
    _thumbs[id] = bytes;
    if (_thumbs.length > _thumbCacheSize) _thumbs.remove(_thumbs.keys.first);
    return bytes;
  }
}
