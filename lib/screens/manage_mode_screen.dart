import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';

import '../models/greeting_card.dart';
import '../models/play_settings.dart';
import '../services/greeting_storage_service.dart';
import 'play_mode_screen.dart';

class ManageModeScreen extends StatefulWidget {
  final GreetingStorageService storage;

  const ManageModeScreen({super.key, required this.storage});

  @override
  State<ManageModeScreen> createState() => _ManageModeScreenState();
}

class _ManageModeScreenState extends State<ManageModeScreen> {
  static const _incomingChannel = MethodChannel('family_greeting/incoming');

  final AudioPlayer _previewPlayer = AudioPlayer();
  List<GreetingCard> _cards = [];
  PlaySettings _playSettings = const PlaySettings();
  String? _playingId;
  bool _busy = false;
  int? _lastTimerMinutes;

  @override
  void initState() {
    super.initState();
    _initIncomingListener();
    _reload();
  }

  void _initIncomingListener() {
    _incomingChannel.setMethodCallHandler((call) async {
      if (call.method == 'onFileReceived' && call.arguments is Uint8List) {
        await _handleIncomingBytes(call.arguments as Uint8List);
      }
    });
    _checkInitialIncomingFile();
  }

  Future<void> _checkInitialIncomingFile() async {
    try {
      final bytes = await _incomingChannel
          .invokeMethod<Uint8List>('getInitialFileBytes');
      if (bytes != null && bytes.isNotEmpty) {
        await _handleIncomingBytes(bytes);
      }
    } catch (_) {
      // Ignore if channel not available.
    }
  }

  Future<void> _handleIncomingBytes(Uint8List bytes) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final added = await widget.storage.importBundleBytes(bytes);
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added > 0
                ? '카톡에서 받은 안부 $added개를 합쳤어요!'
                : '이미 등록된 안부 파일이에요.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('가져오기 실패: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reload() async {
    final loaded = await widget.storage.loadAll();
    final settings = await widget.storage.loadPlaySettings();
    if (!mounted) return;
    setState(() {
      _cards = loaded;
      _playSettings = settings;
    });
  }

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).round()} KB';
  }

  Future<void> _openDisplaySettings() async {
    var temp = _playSettings;
    final saved = await showModalBottomSheet<PlaySettings>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '재생 화면 설정 (폴더폰 맞춤)',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                const Text('사진 액자 크기', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _choiceChip(
                      '작게',
                      temp.photoSize == 'small',
                      () => setModal(() => temp = temp.copyWith(photoSize: 'small')),
                    ),
                    const SizedBox(width: 8),
                    _choiceChip(
                      '보통',
                      temp.photoSize == 'medium',
                      () => setModal(() => temp = temp.copyWith(photoSize: 'medium')),
                    ),
                    const SizedBox(width: 8),
                    _choiceChip(
                      '크게',
                      temp.photoSize == 'large',
                      () => setModal(() => temp = temp.copyWith(photoSize: 'large')),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text('자막 글씨 크기', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _choiceChip(
                      '보통',
                      temp.fontSize == 'normal',
                      () => setModal(() => temp = temp.copyWith(fontSize: 'normal')),
                    ),
                    const SizedBox(width: 8),
                    _choiceChip(
                      '크게',
                      temp.fontSize == 'large',
                      () => setModal(() => temp = temp.copyWith(fontSize: 'large')),
                    ),
                    const SizedBox(width: 8),
                    _choiceChip(
                      '아주 크게',
                      temp.fontSize == 'xlarge',
                      () => setModal(() => temp = temp.copyWith(fontSize: 'xlarge')),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text('사진 전환 속도 (여러 장일 때)', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _choiceChip(
                      '느리게 (6초)',
                      temp.slideSeconds == 6,
                      () => setModal(() => temp = temp.copyWith(slideSeconds: 6)),
                    ),
                    const SizedBox(width: 8),
                    _choiceChip(
                      '보통 (4초)',
                      temp.slideSeconds == 4,
                      () => setModal(() => temp = temp.copyWith(slideSeconds: 4)),
                    ),
                    const SizedBox(width: 8),
                    _choiceChip(
                      '빠르게 (2.5초)',
                      temp.slideSeconds == 2,
                      () => setModal(() => temp = temp.copyWith(slideSeconds: 2)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.of(ctx).pop(temp),
                  child: const Text('설정 저장'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved != null) {
      await widget.storage.savePlaySettings(saved);
      if (!mounted) return;
      setState(() => _playSettings = saved);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('재생 화면 설정을 저장했어요.')),
      );
    }
  }

  Widget _choiceChip(String label, bool selected, VoidCallback onTap) {
    return Expanded(
      child: ChoiceChip(
        label: Center(
          child: Text(label, style: const TextStyle(fontSize: 12)),
        ),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }

  Future<void> _openEditor([GreetingCard? existing]) async {
    await _previewPlayer.stop();
    if (mounted) setState(() => _playingId = null);
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _EditGreetingScreen(
          storage: widget.storage,
          existing: existing,
        ),
      ),
    );
    if (saved == true) {
      await _reload();
    }
  }

  Future<void> _startPlaybackWithTimer() async {
    final visibleCards = _cards.where((c) => !c.hidden).toList();
    if (visibleCards.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('표시 중인 안부가 없어요. 눈 아이콘을 눌러 켜주세요.'),
        ),
      );
      return;
    }

    await _previewPlayer.stop();
    if (mounted) setState(() => _playingId = null);
    if (!mounted) return;

    final chosen = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Text(
                '재생 시간 선택 (${visibleCards.length}개)',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.all_inclusive_rounded),
              title: const Text('계속 반복 재생 (무한)'),
              onTap: () => Navigator.of(ctx).pop(0),
            ),
            ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: const Text('15분 후 자동 종료'),
              onTap: () => Navigator.of(ctx).pop(15),
            ),
            ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: const Text('30분 후 자동 종료'),
              onTap: () => Navigator.of(ctx).pop(30),
            ),
            ListTile(
              leading: const Icon(Icons.bedtime_outlined),
              title: const Text('60분 후 자동 종료'),
              onTap: () => Navigator.of(ctx).pop(60),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (chosen == null || !mounted) return;
    _lastTimerMinutes = chosen == 0 ? null : chosen;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayModeScreen(
          cards: visibleCards,
          timerMinutes: _lastTimerMinutes,
          settings: _playSettings,
        ),
      ),
    );
  }

  Future<void> _shareCards([List<GreetingCard>? subset]) async {
    final target = subset ?? _cards;
    if (target.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final file = await widget.storage.exportBundleFile(target);
      final sizeStr = _formatBytes(await file.length());
      await Share.shareXFiles(
        [XFile(file.path)],
        text:
            '가족영상 안부 파일 (${target.length}개, $sizeStr) — 카톡에서 눌러 가족영상 앱으로 열거나 [합치기]로 불러오세요.',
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

  Future<void> _saveBackupToDevice() async {
    if (_cards.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final file = await widget.storage.exportBundleFile(_cards);
      final bytes = await file.readAsBytes();
      final sizeStr = _formatBytes(bytes.length);
      final fileName =
          '가족영상_백업_${DateTime.now().month}_${DateTime.now().day}.json';

      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: '가족영상 백업 파일 저장',
        fileName: fileName,
        bytes: bytes,
      );
      if (!mounted || savedPath == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('백업 저장 완료! ($sizeStr)')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('백업 저장 실패: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDelete(GreetingCard card) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('안부 삭제'),
        content: Text('"${card.displayLabel}" 안부를 정말 삭제할까요?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('취소'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.storage.deleteCard(card.id);
      await _reload();
    }
  }

  Future<void> _importAndMerge() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.any,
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

  Widget _miniAction(
    IconData icon,
    String tooltip,
    VoidCallback? onTap, {
    Color? color,
  }) {
    return Expanded(
      child: SizedBox(
        height: 44,
        child: IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 40, minHeight: 42),
          iconSize: 25,
          color: color,
          tooltip: tooltip,
          onPressed: onTap,
          icon: Icon(icon),
        ),
      ),
    );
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
        title: const Text('가족영상 제작'),
        actions: [
          IconButton(
            onPressed: _openDisplaySettings,
            icon: const Icon(Icons.tune_rounded),
            tooltip: '재생 화면 설정',
          ),
          if (_cards.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: _startPlaybackWithTimer,
                icon: const Icon(Icons.play_arrow_rounded, size: 19),
                label: const Text('재생'),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add_a_photo_rounded),
        label: const Text('안부 추가'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _busy ? null : _importAndMerge,
                    icon: const Icon(Icons.merge_type_rounded, size: 16),
                    label: const Text('합치기', style: TextStyle(fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: (_busy || _cards.isEmpty)
                        ? null
                        : _saveBackupToDevice,
                    icon: const Icon(Icons.save_alt_rounded, size: 16),
                    label: const Text('백업', style: TextStyle(fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: (_busy || _cards.isEmpty)
                        ? null
                        : () => _shareCards(),
                    icon: const Icon(Icons.share_rounded, size: 16),
                    label: const Text('공유', style: TextStyle(fontSize: 13)),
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
                        '아직 등록된 안부가 없습니다.\n오른쪽 아래 [안부 추가]를 눌러 만들거나,\n카톡에서 받은 파일을 눌러 바로 불러오세요.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, height: 1.6),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
                    itemCount: _cards.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final card = _cards[index];
                      final photos = card.allImagePaths;
                      final firstImg =
                          photos.isNotEmpty ? File(photos.first) : null;
                      final isPlaying = _playingId == card.id;

                      return Opacity(
                        opacity: card.hidden ? 0.55 : 1.0,
                        child: SizedBox(
                          height: 104,
                          child: Card(
                            margin: EdgeInsets.zero,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(10, 8, 6, 4),
                              child: Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Stack(
                                        children: [
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            child: SizedBox(
                                              width: 44,
                                              height: 44,
                                              child: card.hasVideo
                                                  ? Container(
                                                      color: const Color(0xFF4E342E),
                                                      child: const Icon(
                                                        Icons.videocam_rounded,
                                                        color: Colors.amberAccent,
                                                        size: 24,
                                                      ),
                                                    )
                                                  : (firstImg != null &&
                                                          firstImg.existsSync()
                                                      ? Image.file(
                                                          firstImg,
                                                          fit: BoxFit.cover,
                                                        )
                                                      : Container(
                                                          color: Colors
                                                              .orange.shade100,
                                                          child: const Icon(
                                                            Icons.person_rounded,
                                                            size: 22,
                                                          ),
                                                        )),
                                            ),
                                          ),
                                          if (photos.length > 1)
                                            Positioned(
                                              right: 1,
                                              bottom: 1,
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 4,
                                                  vertical: 1,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.black87,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  '${photos.length}',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Row(
                                          children: [
                                            ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxWidth: 118,
                                              ),
                                              child: Text(
                                                card.displayLabel,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 15,
                                                ),
                                              ),
                                            ),
                                            if (card.hidden) ...[
                                              const SizedBox(width: 4),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 4,
                                                  vertical: 1,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.grey.shade300,
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                child: const Text(
                                                  '숨김',
                                                  style: TextStyle(
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ],
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                card.message.isEmpty
                                                    ? '(자막 없음)'
                                                    : card.message,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  color: Colors.black87,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      _miniAction(
                                        isPlaying
                                            ? Icons.stop_rounded
                                            : Icons.play_arrow_rounded,
                                        '미리 듣기',
                                        () => _togglePreview(card),
                                      ),
                                      _miniAction(
                                        card.hidden
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                        card.hidden ? '재생에 표시' : '숨기기',
                                        () async {
                                          await widget.storage
                                              .toggleHidden(card.id);
                                          await _reload();
                                        },
                                      ),
                                      _miniAction(
                                        Icons.edit_outlined,
                                        '수정',
                                        () => _openEditor(card),
                                      ),
                                      _miniAction(
                                        Icons.share_rounded,
                                        '이 안부만 공유',
                                        _busy
                                            ? null
                                            : () => _shareCards([card]),
                                      ),
                                      _miniAction(
                                        Icons.arrow_upward_rounded,
                                        '위로',
                                        index > 0
                                            ? () async {
                                                await widget.storage
                                                    .moveCard(index, index - 1);
                                                await _reload();
                                              }
                                            : null,
                                      ),
                                      _miniAction(
                                        Icons.arrow_downward_rounded,
                                        '아래로',
                                        index < _cards.length - 1
                                            ? () async {
                                                await widget.storage
                                                    .moveCard(index, index + 1);
                                                await _reload();
                                              }
                                            : null,
                                      ),
                                      _miniAction(
                                        Icons.delete_outline_rounded,
                                        '삭제',
                                        () => _confirmDelete(card),
                                        color: Colors.redAccent,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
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

class _EditGreetingScreen extends StatefulWidget {
  final GreetingStorageService storage;
  final GreetingCard? existing;

  const _EditGreetingScreen({
    required this.storage,
    this.existing,
  });

  @override
  State<_EditGreetingScreen> createState() => _EditGreetingScreenState();
}

class _EditGreetingScreenState extends State<_EditGreetingScreen> {
  final _relationController = TextEditingController();
  final _nameController = TextEditingController();
  final _messageController = TextEditingController();
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _audioPreview = AudioPlayer();

  final List<String> _photoPaths = [];
  String? _selectedVideoPath;
  int? _videoSizeBytes;
  bool _useVideo = false;
  String? _recordedAudioPath;
  bool _isRecording = false;
  bool _isPreviewing = false;
  int _recordSec = 0;
  Timer? _timer;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _relationController.text = e.relation;
      _nameController.text = e.senderName;
      _messageController.text = e.message;
      _photoPaths.addAll(e.allImagePaths);
      if (e.hasVideo) {
        _useVideo = true;
        _selectedVideoPath = e.videoPath;
        final vf = File(e.videoPath);
        if (vf.existsSync()) {
          _videoSizeBytes = vf.lengthSync();
        }
      }
      if (e.audioPath.trim().isNotEmpty) {
        _recordedAudioPath = e.audioPath;
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _audioPreview.dispose();
    _recorder.dispose();
    _relationController.dispose();
    _nameController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _pickPhotos() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: true,
    );
    if (res == null || res.files.isEmpty) return;

    final added = res.files
        .map((f) => f.path)
        .whereType<String>()
        .where((p) => p.trim().isNotEmpty)
        .toList();

    if (added.isNotEmpty) {
      setState(() {
        for (final p in added) {
          if (!_photoPaths.contains(p)) {
            _photoPaths.add(p);
          }
        }
      });
    }
  }

  Future<void> _pickVideo() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.video,
      allowMultiple: false,
    );
    if (res == null || res.files.isEmpty) return;
    final p = res.files.first.path;
    if (p == null || p.trim().isEmpty) return;
    final f = File(p);
    final size = await f.exists() ? await f.length() : 0;
    if (!mounted) return;
    setState(() {
      _selectedVideoPath = p;
      _videoSizeBytes = size;
      _useVideo = true;
    });
  }

  String _formatFileSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).round()} KB';
  }

  Future<void> _toggleAudioPreview() async {
    if (_recordedAudioPath == null) return;
    if (_isPreviewing) {
      await _audioPreview.stop();
      setState(() => _isPreviewing = false);
      return;
    }
    try {
      await _audioPreview.setFilePath(_recordedAudioPath!);
      setState(() => _isPreviewing = true);
      _audioPreview.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed && mounted) {
          setState(() => _isPreviewing = false);
        }
      });
      await _audioPreview.play();
    } catch (_) {
      if (mounted) setState(() => _isPreviewing = false);
    }
  }

  Future<void> _toggleRecord() async {
    if (_isRecording) {
      final path = await _recorder.stop();
      _timer?.cancel();
      setState(() {
        _isRecording = false;
        if (path != null) _recordedAudioPath = path;
      });
      return;
    }

    await _audioPreview.stop();
    if (mounted) setState(() => _isPreviewing = false);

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

  Future<void> _save() async {
    if (_useVideo) {
      if (_selectedVideoPath == null || _selectedVideoPath!.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('짧은 가족 동영상(MP4)을 선택해 주세요.')),
        );
        return;
      }
    } else {
      if (_photoPaths.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('가족 사진을 1장 이상 선택해 주세요.')),
        );
        return;
      }
      if (_recordedAudioPath == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('어머니께 전할 목소리를 녹음해 주세요.')),
        );
        return;
      }
    }

    setState(() => _saving = true);

    final id = widget.existing?.id ?? 'g_${DateTime.now().millisecondsSinceEpoch}';
    final ts = DateTime.now().millisecondsSinceEpoch;

    String savedVideoPath = '';
    final List<String> savedPaths = [];

    if (_useVideo) {
      final videoDir = await widget.storage.getVideoDir();
      final src = _selectedVideoPath!;
      if (src.startsWith(videoDir.path) && await File(src).exists()) {
        savedVideoPath = src;
      } else {
        final ext = src.contains('.') ? src.split('.').last.toLowerCase() : 'mp4';
        final dst = '${videoDir.path}/${id}_$ts.$ext';
        await File(src).copy(dst);
        savedVideoPath = dst;
      }
    } else {
      final photoDir = await widget.storage.getPhotoDir();
      for (var i = 0; i < _photoPaths.length; i++) {
        final src = _photoPaths[i];
        if (src.startsWith(photoDir.path) && await File(src).exists()) {
          savedPaths.add(src);
          continue;
        }
        final dstBase = '${photoDir.path}/${id}_${ts}_$i';
        final saved = await widget.storage.saveCompressedPhoto(src, dstBase);
        savedPaths.add(saved);
      }
    }

    final card = GreetingCard(
      id: id,
      relation: _relationController.text.trim(),
      senderName: _nameController.text.trim(),
      message: _messageController.text.trim(),
      imagePath: savedPaths.isNotEmpty ? savedPaths.first : '',
      imagePaths: savedPaths,
      audioPath: _useVideo ? '' : (_recordedAudioPath ?? ''),
      videoPath: savedVideoPath,
      hidden: widget.existing?.hidden ?? false,
    );

    if (_isEdit) {
      await widget.storage.updateCard(card);
    } else {
      await widget.storage.addCard(card);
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
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('사진 (여러 장 가능)')),
                  selected: !_useVideo,
                  onSelected: (_) => setState(() => _useVideo = false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('짧은 동영상 (MP4)')),
                  selected: _useVideo,
                  onSelected: (_) => setState(() => _useVideo = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_useVideo) ...[
            GestureDetector(
              onTap: _pickVideo,
              child: Container(
                height: 160,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.amber.shade300),
                ),
                alignment: Alignment.center,
                child: _selectedVideoPath == null
                    ? const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.video_library_rounded,
                            size: 46,
                            color: Color(0xFFD19338),
                          ),
                          SizedBox(height: 8),
                          Text(
                            '여기를 눌러 짧은 동영상 선택',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          SizedBox(height: 4),
                          Text(
                            '카톡 공유를 위해 10~15초 이내 권장',
                            style: TextStyle(fontSize: 12, color: Colors.black54),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 42,
                            color: Colors.green,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _selectedVideoPath!.split('/').last,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          if (_videoSizeBytes != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              '용량: ${_formatFileSize(_videoSizeBytes!)}'
                              '${_videoSizeBytes! > 25 * 1024 * 1024 ? ' (용량이 커서 카톡 전송이 느릴 수 있어요)' : ''}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: _videoSizeBytes! > 25 * 1024 * 1024
                                    ? Colors.redAccent
                                    : Colors.black54,
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          const Text(
                            '다른 영상으로 바꾸려면 여기를 누르세요',
                            style: TextStyle(fontSize: 12, color: Colors.black54),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '※ 동영상은 촬영된 목소리가 그대로 나와 따로 녹음하지 않아도 됩니다.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ] else ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '가족 사진 (${_photoPaths.length}장) · 자동 용량 최적화',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextButton.icon(
                onPressed: _pickPhotos,
                icon: const Icon(Icons.add_photo_alternate_rounded, size: 18),
                label: const Text('사진 추가'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_photoPaths.isEmpty)
            GestureDetector(
              onTap: _pickPhotos,
              child: Container(
                height: 180,
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                alignment: Alignment.center,
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.add_photo_alternate_rounded,
                      size: 48,
                      color: Colors.orange,
                    ),
                    SizedBox(height: 8),
                    Text('여기를 눌러 사진 선택 (여러 장 가능)'),
                  ],
                ),
              ),
            )
          else
            SizedBox(
              height: 132,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _photoPaths.length + 1,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, idx) {
                  if (idx == _photoPaths.length) {
                    return GestureDetector(
                      onTap: _pickPhotos,
                      child: Container(
                        width: 100,
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.orange.shade200),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_rounded, color: Colors.orange),
                            SizedBox(height: 4),
                            Text('추가', style: TextStyle(fontSize: 12)),
                          ],
                        ),
                      ),
                    );
                  }
                  final path = _photoPaths[idx];
                  return Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          width: 112,
                          height: 132,
                          child: Image.file(File(path), fit: BoxFit.cover),
                        ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: GestureDetector(
                          onTap: () =>
                              setState(() => _photoPaths.removeAt(idx)),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${idx + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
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
          if (!_useVideo) ...[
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
                        ? '녹음 중... (${_recordSec}초) 종료'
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
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 54),
                  ),
                  onPressed: _toggleAudioPreview,
                  icon: Icon(
                    _isPreviewing
                        ? Icons.stop_rounded
                        : Icons.volume_up_rounded,
                  ),
                  label: Text(_isPreviewing ? '정지' : '들어보기'),
                ),
              ],
            ],
          ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
            onPressed: _saving ? null : _save,
            child: Text(
              _saving
                  ? '최적화 저장 중...'
                  : (_isEdit ? '수정 내용 저장' : '저장하기'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
