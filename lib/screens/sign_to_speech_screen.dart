import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:hand_landmarker/hand_landmarker.dart';

import '../services/sign_recognizer.dart';

enum _NarrationLanguage { english, nepali }

class SignToSpeechScreen extends StatefulWidget {
  const SignToSpeechScreen({super.key});

  @override
  State<SignToSpeechScreen> createState() => _SignToSpeechScreenState();
}

class _SignToSpeechScreenState extends State<SignToSpeechScreen>
    with WidgetsBindingObserver {
  final _tts = FlutterTts();
  final _recognizer = SignRecognizer();
  CameraController? _camera;
  HandLandmarkerPlugin? _landmarker;
  StreamSubscription<List<Hand>>? _landmarkSub;
  List<Hand> _hands = const [];
  List<CameraDescription>? _cameras;
  CameraLensDirection _lensDirection = CameraLensDirection.front;
  _NarrationLanguage _narrationLanguage = _NarrationLanguage.english;
  bool _starting = false;
  bool _streaming = false;
  String _status = 'Tap to start';
  String _recognized = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _recognizer.init();
    _setNarrationLanguage(_narrationLanguage);
    _tts.setSpeechRate(.45);
    unawaited(_preloadCameras());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _landmarkSub?.cancel();
    _landmarker?.dispose();
    _camera?.dispose();
    _recognizer.dispose();
    _tts.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      _camera?.dispose();
      _camera = null;
    } else if (state == AppLifecycleState.resumed && _streaming) {
      unawaited(_startCamera());
    }
  }

  Future<void> _startCamera() async {
    if (_starting || _camera != null) return;
    setState(() {
      _starting = true;
      _status = 'Opening camera...';
    });

    try {
      final cameras = _cameras ??= await availableCameras();
      final matching = cameras.where((c) => c.lensDirection == _lensDirection);
      final camera = matching.isEmpty ? cameras.first : matching.first;
      final controller = CameraController(
        camera,
        ResolutionPreset.low,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _camera = controller;
        _starting = false;
        _streaming = true;
        _status = 'Show your hand sign';
      });
      await _startLandmarks(controller);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _status = 'Camera unavailable';
      });
    }
  }

  Future<void> _startLandmarks(CameraController controller) async {
    try {
      final landmarker =
          _landmarker ??
          HandLandmarkerPlugin.create(
            numHands: 2,
            minHandDetectionConfidence: .65,
            delegate: HandLandmarkerDelegate.gpu,
          );
      _landmarker = landmarker;
      _landmarkSub ??= landmarker.landmarkStream.listen(_onHands);
      unawaited(
        controller.startImageStream((image) {
          try {
            landmarker.processFrame(
              image,
              controller.description.sensorOrientation,
            );
          } catch (_) {}
        }),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _status = 'Camera active');
    }
  }

  Future<void> _stopCamera({bool keepLandmarker = false}) async {
    if (!keepLandmarker) {
      await _landmarkSub?.cancel();
      _landmarkSub = null;
      _landmarker?.dispose();
      _landmarker = null;
    }
    final camera = _camera;
    if (camera?.value.isStreamingImages == true) {
      await camera?.stopImageStream();
    }
    setState(() {
      _camera = null;
      _hands = const [];
      _streaming = false;
      _status = 'Tap to start';
    });
    await camera?.dispose();
  }

  Future<void> _switchCamera() async {
    _lensDirection = _lensDirection == CameraLensDirection.front
        ? CameraLensDirection.back
        : CameraLensDirection.front;
    if (_camera != null) {
      await _stopCamera(keepLandmarker: true);
      await _startCamera();
    } else {
      setState(() {});
    }
  }

  Future<void> _setNarrationLanguage(_NarrationLanguage language) async {
    _narrationLanguage = language;
    await _tts.setLanguage(
      language == _NarrationLanguage.nepali ? 'ne-NP' : 'en-US',
    );
  }

  Future<void> _preloadCameras() async {
    try {
      _cameras = await availableCameras();
    } catch (_) {}
  }

  void _onHands(List<Hand> hands) {
    final prediction = _recognizer.predict(hands);
    if (!mounted) return;
    setState(() {
      _hands = hands;
      if (prediction == null) {
        _status = 'No hands detected';
        return;
      }
      _recognized = _mergeText(_recognized, prediction.text);
      _status =
          '${prediction.handCount} hand${prediction.handCount == 1 ? '' : 's'} detected';
    });
  }

  String _mergeText(String current, String next) {
    if (next == 'No sign') return current;
    if (next == 'Delete') {
      return current.isEmpty ? '' : current.substring(0, current.length - 1);
    }
    if (next == ' ') return '$current ';
    if (next.length == 1) return '$current$next';
    if (current.endsWith(next)) return current;
    return current.isEmpty ? next : '$current $next';
  }

  Future<void> _speak() async {
    if (_recognized.isEmpty) return;
    await _tts.stop();
    await _tts.speak(_recognized);
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final camera = _camera;

    return Scaffold(
      appBar: AppBar(centerTitle: true, title: const Text('Sign to Speech')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
          child: Column(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: camera == null ? _startCamera : null,
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(32),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .10),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (camera?.value.isInitialized == true)
                          FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: camera!.value.previewSize!.height,
                              height: camera.value.previewSize!.width,
                              child: CameraPreview(camera),
                            ),
                          )
                        else
                          _EmptyCamera(status: _status, loading: _starting),
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _FramePainter(
                                color: primary,
                                hands: _hands,
                                camera: camera,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 18,
                          right: 18,
                          child: IconButton.filled(
                            onPressed: _switchCamera,
                            icon: const Icon(Icons.cameraswitch_rounded),
                            tooltip: 'Switch camera',
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(22, 42, 22, 22),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: .72),
                                ],
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.sign_language_rounded,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _status,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(minHeight: 68),
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Colors.black12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _recognized.isEmpty
                            ? 'Detected text will appear here...'
                            : _recognized,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _recognized.isEmpty ? null : _speak,
                      icon: const Icon(Icons.volume_up_rounded),
                      tooltip: 'Speak',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<_NarrationLanguage>(
                segments: const [
                  ButtonSegment(
                    value: _NarrationLanguage.english,
                    label: Text('English'),
                  ),
                  ButtonSegment(
                    value: _NarrationLanguage.nepali,
                    label: Text('Nepali'),
                  ),
                ],
                selected: {_narrationLanguage},
                onSelectionChanged: (value) {
                  setState(() => _narrationLanguage = value.first);
                  unawaited(_setNarrationLanguage(value.first));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyCamera extends StatelessWidget {
  const _EmptyCamera({required this.status, required this.loading});

  final String status;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading)
            const CircularProgressIndicator(color: Colors.white)
          else
            const Icon(Icons.videocam_rounded, color: Colors.white, size: 74),
          const SizedBox(height: 18),
          Text(
            status,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter({
    required this.color,
    required this.hands,
    required this.camera,
  });

  final Color color;
  final List<Hand> hands;
  final CameraController? camera;

  static const _connections = [
    [0, 1],
    [1, 2],
    [2, 3],
    [3, 4],
    [0, 5],
    [5, 6],
    [6, 7],
    [7, 8],
    [5, 9],
    [9, 10],
    [10, 11],
    [11, 12],
    [9, 13],
    [13, 14],
    [14, 15],
    [15, 16],
    [13, 17],
    [0, 17],
    [17, 18],
    [18, 19],
    [19, 20],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: .95)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const inset = 28.0;
    const len = 44.0;
    for (final corner in [
      Offset(inset, inset),
      Offset(size.width - inset, inset),
      Offset(inset, size.height - inset),
      Offset(size.width - inset, size.height - inset),
    ]) {
      final sx = corner.dx < size.width / 2 ? 1.0 : -1.0;
      final sy = corner.dy < size.height / 2 ? 1.0 : -1.0;
      canvas.drawLine(corner, corner.translate(len * sx, 0), paint);
      canvas.drawLine(corner, corner.translate(0, len * sy), paint);
    }

    final controller = camera;
    if (controller?.value.previewSize == null) return;
    final previewSize = controller!.value.previewSize!;
    final scale = size.width / previewSize.height;
    final pointPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 7 / scale
      ..strokeCap = StrokeCap.round;
    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 3 / scale
      ..strokeCap = StrokeCap.round;

    canvas.save();
    final center = Offset(size.width / 2, size.height / 2);
    canvas.translate(center.dx, center.dy);
    canvas.rotate(controller.description.sensorOrientation * math.pi / 180);
    if (controller.description.lensDirection == CameraLensDirection.front) {
      canvas.scale(-1, 1);
      canvas.rotate(math.pi);
    }
    canvas.scale(scale);

    for (final hand in hands) {
      for (final connection in _connections) {
        final start = hand.landmarks[connection[0]];
        final end = hand.landmarks[connection[1]];
        canvas.drawLine(
          Offset(
            (start.x - .5) * previewSize.width,
            (start.y - .5) * previewSize.height,
          ),
          Offset(
            (end.x - .5) * previewSize.width,
            (end.y - .5) * previewSize.height,
          ),
          linePaint,
        );
      }
      for (final landmark in hand.landmarks) {
        canvas.drawCircle(
          Offset(
            (landmark.x - .5) * previewSize.width,
            (landmark.y - .5) * previewSize.height,
          ),
          5 / scale,
          pointPaint,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FramePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.hands != hands ||
      oldDelegate.camera != camera;
}
