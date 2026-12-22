import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/theme/app_theme.dart';

const kIntroSeenKey = 'intro_estela_seen';
const kIntroAsset = 'assets/intro/estela.mp4';

/// Muestra la estela solo en el primer arranque. Sin sonido. Se puede saltar.
class IntroGate extends StatefulWidget {
  const IntroGate({super.key, required this.child});

  final Widget child;

  @override
  State<IntroGate> createState() => _IntroGateState();
}

class _IntroGateState extends State<IntroGate> {
  bool? _seen;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _seen = prefs.getBool(kIntroSeenKey) ?? false);
  }

  Future<void> _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kIntroSeenKey, true);
    if (mounted) setState(() => _seen = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_seen == null) {
      return const Scaffold(
        backgroundColor: AppTheme.cream,
        body: SizedBox.expand(),
      );
    }
    if (_seen!) return widget.child;
    return IntroPage(onFinished: _finish);
  }
}

class IntroPage extends StatefulWidget {
  const IntroPage({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends State<IntroPage> {
  VideoPlayerController? _controller;
  var _ready = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final controller = VideoPlayerController.asset(kIntroAsset);
    _controller = controller;
    try {
      await controller.initialize();
      await controller.setVolume(0);
      if (!mounted) return;
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      if (reduceMotion) {
        final end = controller.value.duration;
        if (end > Duration.zero) {
          await controller.seekTo(end);
        }
        await controller.pause();
      } else {
        controller.addListener(_onTick);
        await controller.play();
      }
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _ready = false);
    }
  }

  void _onTick() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final duration = controller.value.duration;
    if (duration == Duration.zero) return;
    if (controller.value.position >= duration) {
      controller.removeListener(_onTick);
      widget.onFinished();
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: AppTheme.cream,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_ready && controller != null && controller.value.isInitialized)
            FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: controller.value.size.width,
                height: controller.value.size.height,
                child: VideoPlayer(controller),
              ),
            ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: TextButton(
                onPressed: widget.onFinished,
                child: const Text('Saltar'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
