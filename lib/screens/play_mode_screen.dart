import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/greeting_card.dart';

class PlayModeScreen extends StatefulWidget {
  final List<GreetingCard> cards;

  const PlayModeScreen({super.key, required this.cards});

  @override
  State<PlayModeScreen> createState() => _PlayModeScreenState();
}

class _PlayModeScreenState extends State<PlayModeScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _stateSub;
  Timer? _advanceTimer;
  Timer? _exitHoldTimer;
  late final AnimationController _zoomController;

  int _currentIndex = 0;
  bool _stoppedByLifecycle = false;
  double _holdProgress = 0.0;
  Timer? _progressTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WakelockPlus.enable();

    _zoomController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );

    _playCurrent();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _pauseEverything();
    } else if (state == AppLifecycleState.resumed && _stoppedByLifecycle) {
      _stoppedByLifecycle = false;
      _playCurrent();
    }
  }

  Future<void> _pauseEverything() async {
    _stoppedByLifecycle = true;
    _advanceTimer?.cancel();
    _zoomController.stop();
    await _stateSub?.cancel();
    _stateSub = null;
    if (_player.playing) {
      await _player.stop();
    }
  }

  Future<void> _playCurrent() async {
    if (!mounted || widget.cards.isEmpty) return;

    _advanceTimer?.cancel();
    await _stateSub?.cancel();
    _stateSub = null;

    final card = widget.cards[_currentIndex];
    _zoomController
      ..reset()
      ..forward();

    final audioFile = File(card.audioPath);
    if (!audioFile.existsSync() || audioFile.lengthSync() == 0) {
      _scheduleNext(const Duration(seconds: 8));
      return;
    }

    try {
      await _player.setFilePath(card.audioPath);
      _stateSub = _player.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed) {
          _scheduleNext(const Duration(milliseconds: 1600));
        }
      });
      await _player.play();
    } catch (_) {
      _scheduleNext(const Duration(seconds: 8));
    }
  }

  void _scheduleNext(Duration delay) {
    _advanceTimer?.cancel();
    _advanceTimer = Timer(delay, () {
      if (!mounted || _stoppedByLifecycle) return;
      setState(() {
        _currentIndex = (_currentIndex + 1) % widget.cards.length;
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

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelExitHold();
    _advanceTimer?.cancel();
    _stateSub?.cancel();
    _zoomController.dispose();
    _player.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.cards[_currentIndex];
    final imageFile = File(card.imagePath);

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 900),
              child: SizedBox.expand(
                key: ValueKey(card.id),
                child: ScaleTransition(
                  scale: Tween<double>(begin: 1.0, end: 1.08).animate(
                    CurvedAnimation(
                      parent: _zoomController,
                      curve: Curves.easeOut,
                    ),
                  ),
                  child: imageFile.existsSync()
                      ? Image.file(imageFile, fit: BoxFit.cover)
                      : Container(
                          color: const Color(0xFF3E2723),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.photo_rounded,
                            size: 96,
                            color: Colors.white54,
                          ),
                        ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(22, 48, 22, 42),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Color(0xCC000000),
                    ],
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFB74D),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        card.displayLabel,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2D1600),
                        ),
                      ),
                    ),
                    if (card.message.trim().isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        card.message,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 28,
                          height: 1.4,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          shadows: [
                            Shadow(
                              blurRadius: 6,
                              color: Colors.black,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(
                      '${_currentIndex + 1} / ${widget.cards.length}',
                      style: const TextStyle(
                        fontSize: 14,
                        color: Colors.white60,
                      ),
                    ),
                  ],
                ),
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
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: GestureDetector(
                    onTapDown: (_) => _startExitHold(),
                    onTapUp: (_) => _cancelExitHold(),
                    onTapCancel: _cancelExitHold,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: CircularProgressIndicator(
                            value: _holdProgress,
                            strokeWidth: 4,
                            backgroundColor: Colors.black45,
                            color: Colors.amberAccent,
                          ),
                        ),
                        const Icon(
                          Icons.lock_outline_rounded,
                          color: Colors.white70,
                          size: 22,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
