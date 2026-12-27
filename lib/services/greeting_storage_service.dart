import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../models/greeting_card.dart';
import '../models/play_settings.dart';

Uint8List? _compressPhotoInIsolate(Uint8List rawBytes) {
  try {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return null;
    final oriented = img.bakeOrientation(decoded);
    const maxSide = 1280;
    img.Image resized = oriented;
    if (oriented.width > maxSide || oriented.height > maxSide) {
      if (oriented.width >= oriented.height) {
        resized = img.copyResize(oriented, width: maxSide);
      } else {
        resized = img.copyResize(oriented, height: maxSide);
      }
    }
    return Uint8List.fromList(img.encodeJpg(resized, quality: 82));
  } catch (_) {
    return null;
  }
}

class GreetingStorageService {
  static const _fileName = 'greetings.json';

  Future<Directory> _baseDir() async => getApplicationDocumentsDirectory();

  Future<File> _metaFile() async {
    final dir = await _baseDir();
    return File('${dir.path}/$_fileName');
  }

  Future<Directory> getPhotoDir() async {
    final base = await _baseDir();
    final dir = Directory('${base.path}/greetings/photos');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> getAudioDir() async {
    final base = await _baseDir();
    final dir = Directory('${base.path}/greetings/audio');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> getVideoDir() async {
    final base = await _baseDir();
    final dir = Directory('${base.path}/greetings/videos');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<String> saveCompressedPhoto(
    String sourcePath,
    String dstBasePath,
  ) async {
    final srcFile = File(sourcePath);
    try {
      final rawBytes = await srcFile.readAsBytes();
      final compressed = await Isolate.run(
        () => _compressPhotoInIsolate(rawBytes),
      );
      if (compressed != null && compressed.isNotEmpty) {
        final dstPath = '$dstBasePath.jpg';
        await File(dstPath).writeAsBytes(compressed, flush: true);
        return dstPath;
      }
    } catch (_) {
      // Fall back to original file copy below.
    }
    final ext =
        sourcePath.contains('.') ? sourcePath.split('.').last.toLowerCase() : 'jpg';
    final dstPath = '$dstBasePath.$ext';
    await srcFile.copy(dstPath);
    return dstPath;
  }

  Future<List<GreetingCard>> loadAll() async {
    try {
      final file = await _metaFile();
      if (!await file.exists()) return [];
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => GreetingCard.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveAll(List<GreetingCard> cards) async {
    final file = await _metaFile();
    await file.writeAsString(jsonEncode(cards.map((c) => c.toJson()).toList()));
  }

  Future<void> addCard(GreetingCard card) async {
    final cards = await loadAll();
    cards.add(card);
    await saveAll(cards);
  }

  Future<void> updateCard(GreetingCard updated) async {
    final cards = await loadAll();
    final idx = cards.indexWhere((c) => c.id == updated.id);
    if (idx == -1) {
      cards.add(updated);
      await saveAll(cards);
      return;
    }

    final old = cards[idx];
    final keepPhotos = updated.allImagePaths.toSet();
    for (final oldPath in old.allImagePaths) {
      if (!keepPhotos.contains(oldPath) && oldPath.trim().isNotEmpty) {
        final f = File(oldPath);
        if (await f.exists()) await f.delete();
      }
    }
    if (old.audioPath != updated.audioPath && old.audioPath.trim().isNotEmpty) {
      final af = File(old.audioPath);
      if (await af.exists()) await af.delete();
    }
    if (old.videoPath != updated.videoPath && old.videoPath.trim().isNotEmpty) {
      final vf = File(old.videoPath);
      if (await vf.exists()) await vf.delete();
    }

    cards[idx] = updated;
    await saveAll(cards);
  }

  Future<void> toggleHidden(String id) async {
    final cards = await loadAll();
    final idx = cards.indexWhere((c) => c.id == id);
    if (idx == -1) return;
    cards[idx] = cards[idx].copyWith(hidden: !cards[idx].hidden);
    await saveAll(cards);
  }

  Future<void> deleteCard(String id) async {
    final cards = await loadAll();
    final target = cards.where((c) => c.id == id).toList();
    for (final c in target) {
      for (final imgPath in c.allImagePaths) {
        if (imgPath.trim().isNotEmpty) {
          final p = File(imgPath);
          if (await p.exists()) await p.delete();
        }
      }
      if (c.audioPath.trim().isNotEmpty) {
        final a = File(c.audioPath);
        if (await a.exists()) await a.delete();
      }
      if (c.videoPath.trim().isNotEmpty) {
        final v = File(c.videoPath);
        if (await v.exists()) await v.delete();
      }
    }
    cards.removeWhere((c) => c.id == id);
    await saveAll(cards);
  }

  Future<void> moveCard(int fromIndex, int toIndex) async {
    final cards = await loadAll();
    if (fromIndex < 0 ||
        fromIndex >= cards.length ||
        toIndex < 0 ||
        toIndex >= cards.length) {
      return;
    }
    final item = cards.removeAt(fromIndex);
    cards.insert(toIndex, item);
    await saveAll(cards);
  }

  Future<File> exportBundleFile([List<GreetingCard>? cardsToExport]) async {
    final cards = cardsToExport ?? await loadAll();
    final packed = [];

    for (final c in cards) {
      final audFile = File(c.audioPath);
      final audExt = c.audioPath.contains('.')
          ? c.audioPath.split('.').last.toLowerCase()
          : 'm4a';

      final vidFile = c.hasVideo ? File(c.videoPath) : null;
      final vidExt = c.hasVideo && c.videoPath.contains('.')
          ? c.videoPath.split('.').last.toLowerCase()
          : 'mp4';

      final images = [];
      for (final path in c.allImagePaths) {
        final imgFile = File(path);
        if (!await imgFile.exists()) continue;
        final ext = path.contains('.')
            ? path.split('.').last.toLowerCase()
            : 'jpg';
        final b64 = base64Encode(await imgFile.readAsBytes());
        images.add({'ext': ext, 'b64': b64});
      }

      final firstExt = images.isNotEmpty
          ? ((images.first as Map)['ext'] as String? ?? 'jpg')
          : 'jpg';
      final firstB64 = images.isNotEmpty
          ? ((images.first as Map)['b64'] as String? ?? '')
          : '';

      packed.add({
        'id': c.id,
        'relation': c.relation,
        'senderName': c.senderName,
        'message': c.message,
        'hidden': c.hidden,
        'imageExt': firstExt,
        'imageB64': firstB64,
        'images': images,
        'audioExt': audExt,
        'audioB64': c.audioPath.trim().isNotEmpty && await audFile.exists()
            ? base64Encode(await audFile.readAsBytes())
            : '',
        'videoExt': vidExt,
        'videoB64': vidFile != null && await vidFile.exists()
            ? base64Encode(await vidFile.readAsBytes())
            : '',
      });
    }

    final bundle = {
      'app': 'family_greeting_app',
      'version': 3,
      'cards': packed,
    };

    final tempDir = await getTemporaryDirectory();
    final outFile = File(
      '${tempDir.path}/가족영상_${DateTime.now().millisecondsSinceEpoch}.json',
    );
    await outFile.writeAsString(jsonEncode(bundle));
    return outFile;
  }

  Future<int> importBundleBytes(List<int> bytes) async {
    final raw = utf8.decode(bytes);
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> || decoded['cards'] is! List) {
      throw const FormatException('올바른 가족영상 파일이 아닙니다.');
    }

    final existing = await loadAll();
    final existingIds = existing.map((c) => c.id).toSet();
    final photoDir = await getPhotoDir();
    final audioDir = await getAudioDir();
    final videoDir = await getVideoDir();
    var added = 0;

    for (final item in decoded['cards'] as List<dynamic>) {
      if (item is! Map<String, dynamic>) continue;
      final id = (item['id'] as String?) ??
          'g_${DateTime.now().millisecondsSinceEpoch}_$added';
      if (existingIds.contains(id)) continue;

      final List<String> savedPhotoPaths = [];
      final rawImages = item['images'];
      if (rawImages is List && rawImages.isNotEmpty) {
        for (var i = 0; i < rawImages.length; i++) {
          final entry = rawImages[i];
          if (entry is! Map) continue;
          final ext = (entry['ext'] as String?) ?? 'jpg';
          final b64 = (entry['b64'] as String?) ?? '';
          if (b64.isEmpty) continue;
          final p = '${photoDir.path}/${id}_$i.$ext';
          await File(p).writeAsBytes(base64Decode(b64), flush: true);
          savedPhotoPaths.add(p);
        }
      }

      if (savedPhotoPaths.isEmpty) {
        final imgExt = (item['imageExt'] as String?) ?? 'jpg';
        final imgB64 = (item['imageB64'] as String?) ?? '';
        if (imgB64.isNotEmpty) {
          final imgPath = '${photoDir.path}/$id.$imgExt';
          await File(imgPath).writeAsBytes(base64Decode(imgB64), flush: true);
          savedPhotoPaths.add(imgPath);
        }
      }

      final audExt = (item['audioExt'] as String?) ?? 'm4a';
      final audB64 = (item['audioB64'] as String?) ?? '';
      var audPath = '';
      if (audB64.isNotEmpty) {
        audPath = '${audioDir.path}/$id.$audExt';
        await File(audPath).writeAsBytes(base64Decode(audB64), flush: true);
      }

      final vidExt = (item['videoExt'] as String?) ?? 'mp4';
      final vidB64 = (item['videoB64'] as String?) ?? '';
      var vidPath = '';
      if (vidB64.isNotEmpty) {
        vidPath = '${videoDir.path}/$id.$vidExt';
        await File(vidPath).writeAsBytes(base64Decode(vidB64), flush: true);
      }

      existing.add(
        GreetingCard(
          id: id,
          relation: (item['relation'] as String?) ?? '',
          senderName: (item['senderName'] as String?) ?? '',
          message: (item['message'] as String?) ?? '',
          imagePath: savedPhotoPaths.isNotEmpty ? savedPhotoPaths.first : '',
          imagePaths: savedPhotoPaths,
          audioPath: audPath,
          videoPath: vidPath,
          hidden: (item['hidden'] as bool?) ?? false,
        ),
      );
      existingIds.add(id);
      added++;
    }

    await saveAll(existing);
    return added;
  }

  Future<PlaySettings> loadPlaySettings() async {
    try {
      final dir = await _baseDir();
      final file = File('${dir.path}/play_settings.json');
      if (!await file.exists()) return const PlaySettings();
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return const PlaySettings();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return PlaySettings.fromJson(decoded);
    } catch (_) {
      return const PlaySettings();
    }
  }

  Future<void> savePlaySettings(PlaySettings settings) async {
    final dir = await _baseDir();
    final file = File('${dir.path}/play_settings.json');
    await file.writeAsString(jsonEncode(settings.toJson()));
  }
}
