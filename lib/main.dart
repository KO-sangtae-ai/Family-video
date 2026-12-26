import 'package:flutter/material.dart';

import 'screens/manage_mode_screen.dart';
import 'screens/play_mode_screen.dart';
import 'services/greeting_storage_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FamilyGreetingApp());
}

class FamilyGreetingApp extends StatelessWidget {
  const FamilyGreetingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '가족영상',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFF8F00),
          surface: const Color(0xFFFFFAF2),
        ),
        useMaterial3: true,
      ),
      home: const HomeModeScreen(),
    );
  }
}

class HomeModeScreen extends StatefulWidget {
  const HomeModeScreen({super.key});

  @override
  State<HomeModeScreen> createState() => _HomeModeScreenState();
}

class _HomeModeScreenState extends State<HomeModeScreen> {
  final GreetingStorageService _storage = GreetingStorageService();
  int _count = 0;

  @override
  void initState() {
    super.initState();
    _refreshCount();
  }

  Future<void> _refreshCount() async {
    final cards = await _storage.loadAll();
    if (mounted) setState(() => _count = cards.length);
  }

  Future<void> _openPlayMode() async {
    final cards = await _storage.loadAll();
    if (cards.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('먼저 [제작 모드]에서 가족 사진과 목소리를 추가해 주세요.')),
      );
      return;
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PlayModeScreen(cards: cards)),
    );
    await _refreshCount();
  }

  Future<void> _openManageMode() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ManageModeScreen(storage: _storage)),
    );
    await _refreshCount();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                '가족영상',
                style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF5D3A1A),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '등록된 가족 인사: $_count개',
                style: const TextStyle(fontSize: 16, color: Colors.black54),
              ),
              const SizedBox(height: 36),
              SizedBox(
                width: double.infinity,
                height: 110,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFEF6C00),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                  onPressed: _openPlayMode,
                  icon: const Icon(Icons.play_circle_fill_rounded, size: 42),
                  label: const Text(
                    '재생 모드\n(어머니용)',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 84,
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  onPressed: _openManageMode,
                  icon: const Icon(Icons.edit_rounded, size: 28),
                  label: const Text(
                    '제작 모드 (사진 · 녹음 · 합치기)',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                '재생 화면 나가기: 오른쪽 위 자물쇠 3초 꾹 누르기\n'
                '홈 버튼 오터치 방지: 갤럭시 [설정 → 보안 및 개인정보 보호 → 앱 고정] 켜기',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
