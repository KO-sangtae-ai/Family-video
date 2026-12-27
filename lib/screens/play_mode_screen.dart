import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/greeting_card.dart';
import '../models/play_settings.dart';

class PlayModeScreen extends StatefulWidget {
  final List<GreetingCard> cards;
  final int? timerMinutes;
  final PlaySettings settings;

  const PlayModeScreen({
    super.key,
    required this.cards,
    this.timerMinutes,
    this.settings = const PlaySettings(),
  });

  @override
  State<PlayModeScreen> createState() => _PlayModeScreenState();
}

class _PlayModeScreenState extends State<PlayModeScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static const _bgIvory = Color(0xFFFBF6EC);
  static const _cardBorder = Color(0xFFE6DAC5);
  static const _glowColor = Color(0xFFD89A3E);
  static const _badgeBg = Color(0xFFEFBD65);
  static const _badgeText = Color(0xFF2D1B06);
  static const _inkDark = Color(0xFF2C2219);
  static const _inkSoft = Color(0xFF7B6B58);

  final AudioPlayer _player = AudioPlayer();
  VideoPlayerController? _videoController;
  bool _videoReady = false;
  bool _videoCompleted = false;

  StreamSubscription<PlayerState>? _stateSub;
  Timer? _advanceTimer;
  Timer? _photoTimer;
  Timer? _sleepTimer;
  Timer? _exitHoldTimer;
  Timer? _progressTimer;

  late final AnimationController _motionController;
  late final AnimationController _glowController;

  int _currentIndex = 0;
  int _photoIndex = 0;
  int _motionVariant = 0;
  bool _stoppedByLifecycle = false;
  bool _finishedByTimer = false;
  int? _remainingSeconds;
  double _holdProgress = 0.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WakelockPlus.enable();

    _motionController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.settings.slideMillis + 600),
    );
    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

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

  void _onVideoTick() {
    final vc = _videoController;
    if (vc == null || !vc.value.isInitialized || _videoCompleted) return;
    final dur = vc.value.duration;
    final pos = vc.value.position;
    if (dur.inMilliseconds > 0 &&
        pos.inMilliseconds >= dur.inMilliseconds - 150 &&
        !vc.value.isPlaying) {
      _videoCompleted = true;
      _scheduleNext(const Duration(milliseconds: 1200));
    }
  }

  Future<void> _disposeVideo() async {
    final vc = _videoController;
    _videoController = null;
    _videoReady = false;
    _videoCompleted = false;
    if (vc != null) {
      vc.removeListener(_onVideoTick);
      await vc.pause();
      await vc.dispose();
    }
  }

  Future<void> _pauseEverything() async {
    _stoppedByLifecycle = true;
    _advanceTimer?.cancel();
    _photoTimer?.cancel();
    _motionController.stop();
    _glowController.stop();
    await _stateSub?.cancel();
    _stateSub = null;
    if (_player.playing) {
      await _player.stop();
    }
    final vc = _videoController;
    if (vc != null && vc.value.isPlaying) {
      await vc.pause();
    }
  }

  Future<void> _finishByTimer() async {
    _sleepTimer?.cancel();
    _finishedByTimer = true;
    await _pauseEverything();
    await _disposeVideo();
    await WakelockPlus.disable();
    if (mounted) {
      setState(() => _remainingSeconds = 0);
    }
  }

  void _startMotion() {
    _motionController
      ..reset()
      ..forward();
    if (!_glowController.isAnimating && !_finishedByTimer) {
      _glowController.repeat(reverse: true);
    }
  }

  void _startPhotoSlideshow(List<String> photos) {
    _photoTimer?.cancel();
    if (photos.length <= 1) return;

    final perPhotoMs = widget.settings.slideMillis;
    _photoTimer = Timer.periodic(Duration(milliseconds: perPhotoMs), (_) {
      if (!mounted || _stoppedByLifecycle || _finishedByTimer) return;
      setState(() {
        _photoIndex = (_photoIndex + 1) % photos.length;
        _motionVariant = (_motionVariant + 1) % 4;
      });
      _startMotion();
    });
  }

  Future<void> _playCurrent() async {
    if (!mounted || widget.cards.isEmpty || _finishedByTimer) return;

    _advanceTimer?.cancel();
    _photoTimer?.cancel();
    await _stateSub?.cancel();
    _stateSub = null;
    if (_player.playing) {
      await _player.stop();
    }
    await _disposeVideo();

    final card = widget.cards[_currentIndex];
    if (mounted) {
      setState(() {
        _photoIndex = 0;
        _motionVariant = (_currentIndex) % 4;
      });
    }

    // Option A: Real MP4 video playback
    if (card.hasVideo && File(card.videoPath).existsSync()) {
      try {
        final vc = VideoPlayerController.file(File(card.videoPath));
        _videoController = vc;
        _videoCompleted = false;
        await vc.initialize();
        if (!mounted || _stoppedByLifecycle || _finishedByTimer) {
          await _disposeVideo();
          return;
        }
        await vc.setLooping(false);
        await vc.setVolume(1.0);
        vc.addListener(_onVideoTick);
        setState(() => _videoReady = true);
        if (!_glowController.isAnimating) {
          _glowController.repeat(reverse: true);
        }
        await vc.play();
        return;
      } catch (_) {
        await _disposeVideo();
      }
    }

    // Option B: Photos with gentle Ken Burns pan/zoom + breathing frame
    final photos = card.allImagePaths;
    _startMotion();

    final audioFile = File(card.audioPath);
    if (card.audioPath.trim().isEmpty ||
        !audioFile.existsSync() ||
        audioFile.lengthSync() == 0) {
      final perPhotoSec = widget.settings.slideMillis / 1000.0;
      final fallbackDuration = Duration(
        milliseconds: photos.length > 1
            ? (photos.length * perPhotoSec * 1000).round()
            : 8000,
      );
      _startPhotoSlideshow(photos);
      _scheduleNext(fallbackDuration);
      return;
    }

    try {
      await _player.setFilePath(card.audioPath);
      _startPhotoSlideshow(photos);

      _stateSub = _player.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed) {
          _photoTimer?.cancel();
          _scheduleNext(const Duration(milliseconds: 1600));
        }
      });
      await _player.play();
    } catch (_) {
      _startPhotoSlideshow(photos);
      _scheduleNext(const Duration(seconds: 8));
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
      await _disposeVideo();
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

  Widget _buildAnimatedPhoto(File imageFile, bool exists) {
    if (!exists) {
      return const Padding(
        padding: EdgeInsets.all(36),
        child: Icon(
          Icons.photo_rounded,
          size: 64,
          color: Color(0xFFCBBBA4),
        ),
      );
    }

    final curved = CurvedAnimation(
      parent: _motionController,
      curve: Curves.easeInOutSine,
    );

    // 4 gentle Ken Burns directions so still photos feel warm and alive
    Offset beginOffset;
    Offset endOffset;
    double beginScale;
    double endScale;
    switch (_motionVariant) {
      case 0:
        beginOffset = const Offset(-0.025, 0.0);
        endOffset = const Offset(0.025, 0.0);
        beginScale = 1.05;
        endScale = 1.11;
        break;
      case 1:
        beginOffset = const Offset(0.025, 0.0);
        endOffset = const Offset(-0.025, 0.0);
        beginScale = 1.10;
        endScale = 1.05;
        break;
      case 2:
        beginOffset = const Offset(0.0, 0.02);
        endOffset = const Offset(0.0, -0.02);
        beginScale = 1.06;
        endScale = 1.12;
        break;
      default:
        beginOffset = Offset.zero;
        endOffset = Offset.zero;
        beginScale = 1.0;
        endScale = 1.09;
        break;
    }

    return AnimatedBuilder(
      animation: curved,
      builder: (_, child) {
        final t = curved.value;
        final dx = beginOffset.dx + (endOffset.dx - beginOffset.dx) * t;
        final dy = beginOffset.dy + (endOffset.dy - beginOffset.dy) * t;
        final sc = beginScale + (endScale - beginScale) * t;
        return FractionalTranslation(
          translation: Offset(dx, dy),
          child: Transform.scale(scale: sc, child: child),
        );
      },
      child: Image.file(imageFile, fit: BoxFit.contain),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelExitHold();
    _sleepTimer?.cancel();
    _advanceTimer?.cancel();
    _photoTimer?.cancel();
    _stateSub?.cancel();
    _disposeVideo();
    _motionController.dispose();
    _glowController.dispose();
    _player.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.cards[_currentIndex];
    final photos = card.allImagePaths;
    final safePhotoIdx = photos.isEmpty ? 0 : (_photoIndex % photos.length);
    final currentPhotoPath = photos.isNotEmpty ? photos[safePhotoIdx] : '';
    final imageFile = File(currentPhotoPath);
    final showingVideo =
        _videoReady && _videoController != null && _videoController!.value.isInitialized;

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
                        final hPad = isCompact ? 14.0 : 22.0;
                        final badgeFont =
                            widget.settings.badgeFont(isCompact);
                        final msgFont =
                            widget.settings.messageFont(isCompact);
                        final maxPhotoH = constraints.maxHeight *
                            widget.settings.photoHeightFactor;
                        final maxPhotoW = constraints.maxWidth *
                            widget.settings.photoWidthFactor;

                        return Padding(
                          padding: EdgeInsets.fromLTRB(
                            hPad,
                            isCompact ? 42 : 54,
                            hPad,
                            isCompact ? 10 : 18,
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
                              SizedBox(height: isCompact ? 8 : 14),
                              AnimatedBuilder(
                                animation: _glowController,
                                builder: (_, child) {
                                  final glow = _glowController.value;
                                  final borderColor = Color.lerp(
                                    _cardBorder,
                                    _glowColor,
                                    0.35 + glow * 0.45,
                                  )!;
                                  return Container(
                                    constraints: BoxConstraints(
                                      maxWidth: maxPhotoW,
                                      maxHeight: maxPhotoH,
                                    ),
                                    padding: EdgeInsets.all(isCompact ? 6 : 10),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: borderColor,
                                        width: 1.8 + glow * 1.4,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: _glowColor.withValues(
                                            alpha: 0.10 + glow * 0.16,
                                          ),
                                          blurRadius: 14 + glow * 12,
                                          offset: const Offset(0, 5),
                                        ),
                                      ],
                                    ),
                                    child: child,
                                  );
                                },
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: showingVideo
                                      ? AspectRatio(
                                          aspectRatio: _videoController!
                                                      .value.aspectRatio >
                                                  0
                                              ? _videoController!
                                                  .value.aspectRatio
                                              : 4 / 3,
                                          child:
                                              VideoPlayer(_videoController!),
                                        )
                                      : AnimatedSwitcher(
                                          duration: const Duration(
                                            milliseconds: 700,
                                          ),
                                          child: Container(
                                            key: ValueKey(
                                              '${card.id}_$safePhotoIdx',
                                            ),
                                            color: const Color(0xFFF3ECDF),
                                            alignment: Alignment.center,
                                            child: _buildAnimatedPhoto(
                                              imageFile,
                                              currentPhotoPath.isNotEmpty &&
                                                  imageFile.existsSync(),
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                              if (!showingVideo && photos.length > 1) ...[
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
                              SizedBox(height: isCompact ? 8 : 14),
                              if (card.message.trim().isNotEmpty)
                                Flexible(
                                  child: Text(
                                    card.message,
                                    textAlign: TextAlign.center,
                                    maxLines: isCompact ? 3 : 4,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: msgFont,
                                      height: 1.35,
                                      fontWeight: FontWeight.bold,
                                      color: _inkDark,
                                    ),
                                  ),
                                ),
                              SizedBox(height: isCompact ? 6 : 10),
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
