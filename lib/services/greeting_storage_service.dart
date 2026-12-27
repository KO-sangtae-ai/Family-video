import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/greeting_card.dart';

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
    if (idx != -1) {
      cards[idx] = updated;
      await saveAll(cards);
    }
  }

  Future<void> deleteCard(String id) async {
    final cards = await loadAll();
    final target = cards.where((c) => c.id == id).toList();
    for (final c in target) {
      final p = File(c.imagePath);
      final a = File(c.audioPath);
      if (await p.exists()) await p.delete();
      if (await a.exists()) await a.delete();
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
    final packed = >[];

    for (final c in cards) {
      final imgFile = File(c.imagePath);
      final audFile = File(c.audioPath);
      final imgExt = c.imagePath.contains('.')
          ? c.imagePath.split('.').last.toLowerCase()
          : 'jpg';
      final audExt = c.audioPath.contains('.')
          ? c.audioPath.split('.').last.toLowerCase()
          : 'm4a';

      packed.add({
        'id': c.id,
        'relation': c.relation,
        'senderName': c.senderName,
        'message': c.message,
        'imageExt': imgExt,
        'audioExt': audExt,
        'imageB64': await imgFile.exists()
            ? base64Encode(await imgFile.readAsBytes())
            : '',
        'audioB64': await audFile.exists()
            ? base64Encode(await audFile.readAsBytes())
            : '',
      });
    }

    final bundle = {
      'app': 'family_greeting_app',
      'version': 1,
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
    var added = 0;

    for (final item in decoded['cards'] as List<dynamic>) {
      if (item is! Map<String, dynamic>) continue;
      final id = (item['id'] as String?) ??
          'g_${DateTime.now().millisecondsSinceEpoch}_$added';
      if (existingIds.contains(id)) continue;

      final imgExt = (item['imageExt'] as String?) ?? 'jpg';
      final audExt = (item['audioExt'] as String?) ?? 'm4a';
      final imgB64 = (item['imageB64'] as String?) ?? '';
      final audB64 = (item['audioB64'] as String?) ?? '';

      final imgPath = '${photoDir.path}/$id.$imgExt';
      final audPath = '${audioDir.path}/$id.$audExt';

      if (imgB64.isNotEmpty) {
        await File(imgPath).writeAsBytes(base64Decode(imgB64), flush: true);
      }
      if (audB64.isNotEmpty) {
        await File(audPath).writeAsBytes(base64Decode(audB64), flush: true);
      }

      existing.add(
        GreetingCard(
          id: id,
          relation: (item['relation'] as String?) ?? '',
          senderName: (item['senderName'] as String?) ?? '',
          message: (item['message'] as String?) ?? '',
          imagePath: imgPath,
          audioPath: audPath,
        ),
      );
      existingIds.add(id);
      added++;
    }

    await saveAll(existing);
    return added;
  }
}
