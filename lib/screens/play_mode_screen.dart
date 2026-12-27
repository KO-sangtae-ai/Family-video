import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/greeting_card.dart';

class PlayModeScreen extends StatefulWidget {
  final List<GreetingCard> cards;
  final int? timerMinutes;

  const PlayModeScreen({
    super.key,
    required this.cards,
    this.timerMinutes,
  });

  @override
  State<PlayModeScreen> createState() => _PlayModeScreenState();
}

class _PlayModeScreenState extends State<PlayModeScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const _bgIvory = Color(0xFFFBF6EC);
  static const _cardBorder = Color(0xFFE6DAC5);
  static const _badgeBg = Color(0xFFEFBD65);
  static const _badgeText = Color(0xFF2D1B06);
  static const _inkDark = Color(0xFF2C2219);
  static const _inkSoft = Color(0xFF7B6B58);

  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _stateSub;
  Timer? _advanceTimer;
  Timer? _photoTimer;
  Timer? _sleepTimer;
  Timer? _exitHoldTimer;
  Timer? _progressTimer;
  late final AnimationController _zoomController;

  int _currentIndex = 0;
  int _photoIndex = 0;
  bool _stoppedByLifecycle = false;
  bool _finishedByTimer = false;
  int? _remainingSeconds;
  double _holdProgress = 0.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WakelockPlus.enable();

    _zoomController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    );

    if (widget.timerMinutes != null && widget.timerMinutes! > 0) {
      _remainingSeconds = widget.timerMinutes! * 60;
      _sleepTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _finishedByTimer || _stoppedByLifecycle) return;
        final next = (_remainingSeconds ?? 1) - 1;
        if (next <= 0) {
          _finishByTimer();
        } else {
          setState(() => _remainingSeconds = next);
        }
      });
    }

    _playCurrent();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _pauseEverything();
    } else if (state == AppLifecycleState.resumed &&
        _stoppedByLifecycle &&
        !_finishedByTimer) {
      _stoppedByLifecycle = false;
      _playCurrent();
    }
  }

  Future<void> _pauseEverything() async {
    _stoppedByLifecycle = true;
    _advanceTimer?.cancel();
    _photoTimer?.cancel();
    _zoomController.stop();
    await _stateSub?.cancel();
    _stateSub = null;
    if (_player.playing) {
      await _player.stop();
    }
  }

  Future<void> _finishByTimer() async {
    _sleepTimer?.cancel();
    _finishedByTimer = true;
    await _pauseEverything();
    await WakelockPlus.disable();
    if (mounted) {
      setState(() => _remainingSeconds = 0);
    }
  }

  void _startPhotoSlideshow(List<String> photos, Duration totalDuration) {
    _photoTimer?.cancel();
    if (photos.length <= 1) return;

    final rawMs = totalDuration.inMilliseconds ~/ photos.length;
    final perPhotoMs = rawMs.clamp(2800, 9000);

    _photoTimer = Timer.periodic(Duration(milliseconds: perPhotoMs), (_) {
      if (!mounted || _stoppedByLifecycle || _finishedByTimer) return;
      setState(() {
        _photoIndex = (_photoIndex + 1) % photos.length;
      });
      _zoomController
        ..reset()
        ..forward();
    });
  }

  Future<void> _playCurrent() async {
    if (!mounted || widget.cards.isEmpty || _finishedByTimer) return;

    _advanceTimer?.cancel();
    _photoTimer?.cancel();
    await _stateSub?.cancel();
    _stateSub = null;

    final card = widget.cards[_currentIndex];
    final photos = card.allImagePaths;
    if (mounted) {
      setState(() => _photoIndex = 0);
    }
    _zoomController
      ..reset()
      ..forward();

    final audioFile = File(card.audioPath);
    if (!audioFile.existsSync() || audioFile.lengthSync() == 0) {
      final fallbackDuration = Duration(
        seconds: photos.length > 1 ? photos.length * 4 : 8,
      );
      _startPhotoSlideshow(photos, fallbackDuration);
      _scheduleNext(fallbackDuration);
      return;
    }

    try {
      final loadedDuration = await _player.setFilePath(card.audioPath);
      final slideDuration = loadedDuration ??
          Duration(seconds: photos.length > 1 ? photos.length * 4 : 8);
      _startPhotoSlideshow(photos, slideDuration);

      _stateSub = _player.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed) {
          _photoTimer?.cancel();
          _scheduleNext(const Duration(milliseconds: 1600));
        }
      });
      await _player.play();
    } catch (_) {
      final fallbackDuration = Duration(
        seconds: photos.length > 1 ? photos.length * 4 : 8,
      );
      _startPhotoSlideshow(photos, fallbackDuration);
      _scheduleNext(fallbackDuration);
    }
  }

  void _scheduleNext(Duration delay) {
    _advanceTimer?.cancel();
    _advanceTimer = Timer(delay, () {
      if (!mounted || _stoppedByLifecycle || _finishedByTimer) return;
      setState(() {
        _currentIndex = (_currentIndex + 1) % widget.cards.length;
        _photoIndex = 0;
      });
      _playCurrent();
    });
  }

  void _startExitHold() {
    _cancelExitHold();
    final startedAt = DateTime.now();
    _progressTimer = Timer.periodic(const Duration(milliseconds: 60), (_) {
      final elapsed = DateTime.now().difference(startedAt).inMilliseconds;
      if (!mounted) return;
      setState(() => _holdProgress = (elapsed / 3000).clamp(0.0, 1.0));
    });
    _exitHoldTimer = Timer(const Duration(seconds: 3), () async {
      _cancelExitHold();
      await _pauseEverything();
      if (mounted) Navigator.of(context).pop();
    });
  }

  void _cancelExitHold() {
    _exitHoldTimer?.cancel();
    _exitHoldTimer = null;
    _progressTimer?.cancel();
    _progressTimer = null;
    if (mounted && _holdProgress != 0.0) {
      setState(() => _holdProgress = 0.0);
    }
  }

  String _formatRemaining(int sec) {
    if (sec >= 60) {
      final m = (sec / 60).ceil();
      return '${m}분 남음';
    }
    return '${sec}초 남음';
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelExitHold();
    _sleepTimer?.cancel();
    _advanceTimer?.cancel();
    _photoTimer?.cancel();
    _stateSub?.cancel();
    _zoomController.dispose();
    _player.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.cards[_currentIndex];
    final photos = card.allImagePaths;
    final safePhotoIdx =
        photos.isEmpty ? 0 : (_photoIndex % photos.length);
    final currentPhotoPath = photos.isNotEmpty ? photos[safePhotoIdx] : '';
    final imageFile = File(currentPhotoPath);

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: _bgIvory,
        body: Stack(
          fit: StackFit.expand,
          children: [
            SafeArea(
              child: _finishedByTimer
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.bedtime_rounded,
                              size: 56,
                              color: Color(0xFFC59B5F),
                            ),
                            SizedBox(height: 16),
                            Text(
                              '오늘의 안부가 끝났어요',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: _inkDark,
                              ),
                            ),
                            SizedBox(height: 8),
                            Text(
                              '편안히 쉬세요',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 18,
                                color: _inkSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final isCompact = constraints.maxHeight < 560;
                        final hPad = isCompact ? 14.0 : 24.0;
                        final badgeFont = isCompact ? 15.0 : 19.0;
                        final msgFont = isCompact ? 18.0 : 25.0;
                        final maxPhotoH =
                            constraints.maxHeight * (isCompact ? 0.50 : 0.54);
                        final maxPhotoW =
                            constraints.maxWidth * (isCompact ? 0.80 : 0.84);

                        return Padding(
                          padding: EdgeInsets.fromLTRB(
                            hPad,
                            isCompact ? 42 : 56,
                            hPad,
                            isCompact ? 10 : 20,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: isCompact ? 14 : 18,
                                  vertical: isCompact ? 5 : 7,
                                ),
                                decoration: BoxDecoration(
                                  color: _badgeBg,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  card.displayLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: badgeFont,
                                    fontWeight: FontWeight.bold,
                                    color: _badgeText,
                                  ),
                                ),
                              ),
                              SizedBox(height: isCompact ? 10 : 18),
                              Container(
                                constraints: BoxConstraints(
                                  maxWidth: maxPhotoW,
                                  maxHeight: maxPhotoH,
                                ),
                                padding: EdgeInsets.all(isCompact ? 6 : 10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: _cardBorder,
                                    width: 1.5,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x146D4C2F),
                                      blurRadius: 16,
                                      offset: Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: AnimatedSwitcher(
                                    duration:
                                        const Duration(milliseconds: 700),
                                    child: Container(
                                      key: ValueKey(
                                        '${card.id}_$safePhotoIdx',
                                      ),
                                      color: const Color(0xFFF3ECDF),
                                      alignment: Alignment.center,
                                      child: ScaleTransition(
                                        scale: Tween<double>(
                                          begin: 1.0,
                                          end: 1.04,
                                        ).animate(
                                          CurvedAnimation(
                                            parent: _zoomController,
                                            curve: Curves.easeOut,
                                          ),
                                        ),
                                        child: currentPhotoPath.isNotEmpty &&
                                                imageFile.existsSync()
                                            ? Image.file(
                                                imageFile,
                                                fit: BoxFit.contain,
                                              )
                                            : const Padding(
                                                padding: EdgeInsets.all(36),
                                                child: Icon(
                                                  Icons.photo_rounded,
                                                  size: 64,
                                                  color: Color(0xFFCBBBA4),
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (photos.length > 1) ...[
                                SizedBox(height: isCompact ? 6 : 10),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: List.generate(photos.length, (i) {
                                    final active = i == safePhotoIdx;
                                    return AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 250),
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 3,
                                      ),
                                      width: active ? 14 : 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: active
                                            ? const Color(0xFFD19338)
                                            : const Color(0xFFD7CBB8),
                                        borderRadius:
                                            BorderRadius.circular(99),
                                      ),
                                    );
                                  }),
                                ),
                              ],
                              SizedBox(height: isCompact ? 10 : 18),
                              if (card.message.trim().isNotEmpty)
                                Flexible(
                                  child: Text(
                                    card.message,
                                    textAlign: TextAlign.center,
                                    maxLines: isCompact ? 3 : 4,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: msgFont,
                                      height: 1.38,
                                      fontWeight: FontWeight.bold,
                                      color: _inkDark,
                                    ),
                                  ),
                                ),
                              SizedBox(height: isCompact ? 6 : 12),
                              Text(
                                '${_currentIndex + 1} / ${widget.cards.length}',
                                style: TextStyle(
                                  fontSize: isCompact ? 12 : 14,
                                  color: _inkSoft,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                onDoubleTap: () {},
                onLongPress: () {},
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_remainingSeconds != null && !_finishedByTimer)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFE6D6),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: _cardBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.timer_outlined,
                              size: 14,
                              color: _inkSoft,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _formatRemaining(_remainingSeconds!),
                              style: const TextStyle(
                                fontSize: 12,
                                color: _inkSoft,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                    GestureDetector(
                      onTapDown: (_) => _startExitHold(),
                      onTapUp: (_) => _cancelExitHold(),
                      onTapCancel: _cancelExitHold,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 44,
                            height: 44,
                            child: CircularProgressIndicator(
                              value: _holdProgress,
                              strokeWidth: 3.5,
                              backgroundColor: const Color(0xFFE4D8C4),
                              color: const Color(0xFFD19338),
                            ),
                          ),
                          const Icon(
                            Icons.lock_outline_rounded,
                            color: _inkSoft,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
