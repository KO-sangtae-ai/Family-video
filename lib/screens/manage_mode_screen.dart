import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';

import '../models/greeting_card.dart';
import '../services/greeting_storage_service.dart';
import 'play_mode_screen.dart';

class ManageModeScreen extends StatefulWidget {
  final GreetingStorageService storage;

  const ManageModeScreen({super.key, required this.storage});

  @override
  State<ManageModeScreen> createState() => _ManageModeScreenState();
}

class _ManageModeScreenState extends State<ManageModeScreen> {
  final AudioPlayer _previewPlayer = AudioPlayer();
  List<GreetingCard> _cards = [];
  String? _playingId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final loaded = await widget.storage.loadAll();
    if (!mounted) return;
    setState(() => _cards = loaded);
  }

  Future<void> _openEditor([GreetingCard? existing]) async {
    await _previewPlayer.stop();
    if (mounted) setState(() => _playingId = null);

    if (!mounted) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _AddGreetingScreen(
          storage: widget.storage,
          existingCard: existing,
        ),
      ),
    );
    if (saved == true) {
      await _reload();
    }
  }

  Future<void> _shareCards([List<GreetingCard>? subset]) async {
    final target = subset ?? _cards;
    if (target.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final file = await widget.storage.exportBundleFile(target);
      await Share.shareXFiles(
        [XFile(file.path)],
        text: '가족영상 안부 파일 (${target.length}개) — 앱의 [파일 합치기] 버튼으로 불러오세요.',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('공유 실패: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importAndMerge() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (res == null || res.files.isEmpty) return;

      final f = res.files.first;
      final bytes = f.bytes ??
          (f.path != null ? await File(f.path!).readAsBytes() : null);
      if (bytes == null || bytes.isEmpty) {
        throw Exception('파일을 읽을 수 없어요.');
      }

      final added = await widget.storage.importBundleBytes(bytes);
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added > 0
                ? '가족 안부 $added개를 기존 목록에 합쳤어요!'
                : '이미 모두 등록되어 있어 새로 추가된 안부가 없어요.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('합치기 실패: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePreview(GreetingCard card) async {
    if (_playingId == card.id) {
      await _previewPlayer.stop();
      setState(() => _playingId = null);
      return;
    }
    try {
      await _previewPlayer.setFilePath(card.audioPath);
      setState(() => _playingId = card.id);
      _previewPlayer.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed && mounted) {
          setState(() => _playingId = null);
        }
      });
      await _previewPlayer.play();
    } catch (_) {
      if (mounted) setState(() => _playingId = null);
    }
  }

  @override
  void dispose() {
    _previewPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('가족영상 제작 모드'),
        actions: [
          if (_cards.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                onPressed: () {
                  _previewPlayer.stop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PlayModeScreen(cards: _cards),
                    ),
                  );
                },
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('연속 재생'),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add_a_photo_rounded),
        label: const Text('가족 안부 추가'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _busy ? null : _importAndMerge,
                    icon: const Icon(Icons.merge_type_rounded, size: 18),
                    label: const Text('파일 합치기'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: (_busy || _cards.isEmpty)
                        ? null
                        : () => _shareCards(),
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: const Text('전체 공유(카톡)'),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _cards.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        '아직 등록된 안부가 없습니다.\n오른쪽 아래 [가족 안부 추가]를 눌러 만들거나,\n카톡으로 받은 파일을 [파일 합치기]로 불러오세요.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, height: 1.6),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: _cards.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final card = _cards[index];
                      final imgFile = File(card.imagePath);
                      final isPlaying = _playingId == card.id;

                      return Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: ListTile(
                          onTap: () => _openEditor(card),
                          contentPadding: const EdgeInsets.all(10),
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              width: 56,
                              height: 56,
                              child: imgFile.existsSync()
                                  ? Image.file(imgFile, fit: BoxFit.cover)
                                  : Container(
                                      color: Colors.orange.shade100,
                                      child: const Icon(Icons.person_rounded),
                                    ),
                            ),
                          ),
                          title: Text(
                            card.displayLabel,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            card.message.isEmpty ? '(자막 없음)' : card.message,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                onPressed: () => _togglePreview(card),
                                icon: Icon(
                                  isPlaying
                                      ? Icons.stop_rounded
                                      : Icons.play_arrow_rounded,
                                ),
                                tooltip: '미리 듣기',
                              ),
                              IconButton(
                                onPressed: () => _openEditor(card),
                                icon: const Icon(Icons.edit_rounded, size: 20),
                                tooltip: '수정',
                              ),
                              IconButton(
                                onPressed:
                                    _busy ? null : () => _shareCards([card]),
                                icon: const Icon(Icons.share_rounded, size: 20),
                                tooltip: '이 안부만 공유',
                              ),
                              if (index > 0)
                                IconButton(
                                  onPressed: () async {
                                    await widget.storage
                                        .moveCard(index, index - 1);
                                    await _reload();
                                  },
                                  icon: const Icon(
                                    Icons.arrow_upward_rounded,
                                    size: 20,
                                  ),
                                  tooltip: '위로',
                                ),
                              IconButton(
                                onPressed: () async {
                                  await widget.storage.deleteCard(card.id);
                                  await _reload();
                                },
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: Colors.redAccent,
                                  size: 20,
                                ),
                                tooltip: '삭제',
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _AddGreetingScreen extends StatefulWidget {
  final GreetingStorageService storage;
  final GreetingCard? existingCard;

  const _AddGreetingScreen({
    required this.storage,
    this.existingCard,
  });

  @override
  State<_AddGreetingScreen> createState() => _AddGreetingScreenState();
}

class _AddGreetingScreenState extends State<_AddGreetingScreen> {
  final _relationController = TextEditingController();
  final _nameController = TextEditingController();
  final _messageController = TextEditingController();
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _previewPlayer = AudioPlayer();

  String? _selectedPhotoPath;
  bool _photoChanged = false;
  String? _recordedAudioPath;
  bool _audioChanged = false;

  bool _isRecording = false;
  bool _isPlayingPreview = false;
  int _recordSec = 0;
  Timer? _timer;
  bool _saving = false;

  bool get _isEdit => widget.existingCard != null;

  @override
  void initState() {
    super.initState();
    final card = widget.existingCard;
    if (card != null) {
      _relationController.text = card.relation;
      _nameController.text = card.senderName;
      _messageController.text = card.message;
      _selectedPhotoPath = card.imagePath;
      _recordedAudioPath = card.audioPath;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _recorder.dispose();
    _previewPlayer.dispose();
    _relationController.dispose();
    _nameController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    if (res == null || res.files.isEmpty) return;
    final path = res.files.first.path;
    if (path != null) {
      setState(() {
        _selectedPhotoPath = path;
        _photoChanged = true;
      });
    }
  }

  Future<void> _toggleRecord() async {
    if (_isPlayingPreview) {
      await _previewPlayer.stop();
      setState(() => _isPlayingPreview = false);
    }

    if (_isRecording) {
      final path = await _recorder.stop();
      _timer?.cancel();
      setState(() {
        _isRecording = false;
        _recordedAudioPath = path;
        _audioChanged = true;
      });
      return;
    }

    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('마이크 권한을 허용해 주세요.')),
      );
      return;
    }

    final audioDir = await widget.storage.getAudioDir();
    final outPath =
        '${audioDir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 64000,
        sampleRate: 44100,
      ),
      path: outPath,
    );

    setState(() {
      _isRecording = true;
      _recordSec = 0;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _recordSec++);
    });
  }

  Future<void> _toggleAudioPreview() async {
    final path = _recordedAudioPath;
    if (path == null) return;
    if (_isPlayingPreview) {
      await _previewPlayer.stop();
      setState(() => _isPlayingPreview = false);
      return;
    }
    try {
      await _previewPlayer.setFilePath(path);
      setState(() => _isPlayingPreview = true);
      _previewPlayer.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed && mounted) {
          setState(() => _isPlayingPreview = false);
        }
      });
      await _previewPlayer.play();
    } catch (_) {
      if (mounted) setState(() => _isPlayingPreview = false);
    }
  }

  Future<void> _save() async {
    if (_selectedPhotoPath == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('가족 사진을 먼저 선택해 주세요.')),
      );
      return;
    }
    if (_recordedAudioPath == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('어머니께 전할 목소리를 녹음해 주세요.')),
      );
      return;
    }

    setState(() => _saving = true);

    final id = widget.existingCard?.id ??
        'g_${DateTime.now().millisecondsSinceEpoch}';

    var finalPhotoPath = _selectedPhotoPath!;
    if (!_isEdit || _photoChanged) {
      final photoDir = await widget.storage.getPhotoDir();
      final ext = _selectedPhotoPath!.contains('.')
          ? _selectedPhotoPath!.split('.').last
          : 'jpg';
      finalPhotoPath =
          '${photoDir.path}/${id}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      await File(_selectedPhotoPath!).copy(finalPhotoPath);
    }

    final finalAudioPath = _recordedAudioPath!;
    final updatedCard = GreetingCard(
      id: id,
      relation: _relationController.text.trim(),
      senderName: _nameController.text.trim(),
      message: _messageController.text.trim(),
      imagePath: finalPhotoPath,
      audioPath: finalAudioPath,
    );

    if (_isEdit) {
      await widget.storage.updateCard(updatedCard);
    } else {
      await widget.storage.addCard(updatedCard);
    }

    // 수정으로 교체된 기존 파일 정리
    final old = widget.existingCard;
    if (old != null) {
      if (_photoChanged && old.imagePath != finalPhotoPath) {
        final f = File(old.imagePath);
        if (await f.exists()) await f.delete();
      }
      if (_audioChanged && old.audioPath != finalAudioPath) {
        final f = File(old.audioPath);
        if (await f.exists()) await f.delete();
      }
    }

    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? '가족 안부 수정' : '새 가족 안부 추가')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GestureDetector(
            onTap: _pickPhoto,
            child: Container(
              height: 220,
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.orange.shade200),
              ),
              alignment: Alignment.center,
              child: _selectedPhotoPath != null &&
                      File(_selectedPhotoPath!).existsSync()
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Image.file(
                            File(_selectedPhotoPath!),
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          right: 10,
                          bottom: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              '눌러서 사진 변경',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_rounded,
                          size: 48,
                          color: Colors.orange,
                        ),
                        SizedBox(height: 8),
                        Text('여기를 눌러 가족 사진 선택'),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _relationController,
            decoration: const InputDecoration(
              labelText: '관계 (예: 큰아들, 작은딸, 손녀)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(
              labelText: '이름 (선택)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _messageController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: '화면에 크게 보여줄 한 줄 당부',
              hintText: '예: 어머니, 오늘도 식사 맛있게 하세요 사랑해요',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        _isRecording ? Colors.red : const Color(0xFFD84315),
                    minimumSize: const Size.fromHeight(54),
                  ),
                  onPressed: _toggleRecord,
                  icon: Icon(
                    _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                  ),
                  label: Text(
                    _isRecording
                        ? '녹음 중 (${_recordSec}초)'
                        : (_recordedAudioPath != null
                            ? '목소리 다시 녹음'
                            : '목소리 녹음 시작'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              if (_recordedAudioPath != null && !_isRecording) ...[
                const SizedBox(width: 8),
                SizedBox(
                  height: 54,
                  child: FilledButton.tonalIcon(
                    onPressed: _toggleAudioPreview,
                    icon: Icon(
                      _isPlayingPreview
                          ? Icons.stop_rounded
                          : Icons.play_arrow_rounded,
                    ),
                    label: const Text('듣기'),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
            onPressed: _saving ? null : _save,
            child: Text(
              _saving
                  ? '저장 중...'
                  : (_isEdit ? '수정 내용 저장하기' : '저장하기'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
