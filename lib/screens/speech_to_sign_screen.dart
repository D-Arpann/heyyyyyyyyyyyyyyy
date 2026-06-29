import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:vosk_flutter_service/vosk_flutter.dart';

import '../services/sign_translator.dart';
import '../widgets/sign_avatar.dart';

enum _SpeechLanguage { english, nepali }

class SpeechToSignScreen extends StatefulWidget {
  const SpeechToSignScreen({super.key});

  @override
  State<SpeechToSignScreen> createState() => _SpeechToSignScreenState();
}

class _SpeechToSignScreenState extends State<SpeechToSignScreen>
    with SingleTickerProviderStateMixin {
  static const _sampleRate = 16000;
  static const _modelAsset = 'assets/models/vosk-model-small-en-us-0.15.zip';

  final _vosk = VoskFlutterPlugin.instance();
  final _modelLoader = ModelLoader();
  late final AnimationController _pulse;

  Model? _model;
  Recognizer? _recognizer;
  SpeechService? _speechService;
  StreamSubscription<String>? _partialSub;
  StreamSubscription<String>? _resultSub;
  Timer? _silenceTimer;

  bool _loading = false;
  bool _listening = false;
  double _level = 0;
  String _text = '';
  String _status = 'Tap mic to record';
  _SpeechLanguage _language = _SpeechLanguage.english;

  List<String> get _signs => SignTranslator.translate(_text);

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void dispose() {
    _silenceTimer?.cancel();
    _partialSub?.cancel();
    _resultSub?.cancel();
    _speechService?.dispose();
    _recognizer?.dispose();
    _model?.dispose();
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _initSpeech() async {
    if (_speechService != null || _loading) return;
    setState(() {
      _loading = true;
      _status = 'Loading offline speech model...';
    });

    try {
      final modelPath = await _modelLoader.loadFromAssets(_modelAsset);
      final model = await _vosk.createModel(modelPath);
      final recognizer = await _vosk.createRecognizer(
        model: model,
        sampleRate: _sampleRate,
      );
      final service = await _vosk.initSpeechService(recognizer);

      _partialSub = service.onPartial().listen(_handleSpeechJson);
      _resultSub = service.onResult().listen(_handleSpeechJson);

      if (!mounted) {
        await service.dispose();
        await recognizer.dispose();
        model.dispose();
        return;
      }
      setState(() {
        _model = model;
        _recognizer = recognizer;
        _speechService = service;
        _loading = false;
        _status = 'Tap mic to record';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _status = 'Offline speech model failed to load';
      });
    }
  }

  void _handleSpeechJson(String raw) {
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final value = (json['partial'] ?? json['text'] ?? '').toString().trim();
      if (value.isEmpty || !mounted) return;
      _silenceTimer?.cancel();
      _silenceTimer = Timer(const Duration(milliseconds: 1600), _stopListening);
      setState(() {
        _text = value;
        _level = 1;
      });
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (mounted) setState(() => _level = 0);
      });
    } catch (_) {}
  }

  Future<void> _toggleListening() async {
    if (_listening) {
      await _stopListening();
      return;
    }
    await _initSpeech();
    final service = _speechService;
    if (service == null) return;

    await _recognizer?.reset();
    setState(() {
      _listening = true;
      _status = 'Listening...';
    });
    _pulse.repeat();
    await service.start(
      onRecognitionError: (_) {
        if (!mounted) return;
        setState(() {
          _listening = false;
          _status = 'Mic unavailable';
        });
        _pulse.stop();
      },
    );
  }

  Future<void> _stopListening() async {
    _silenceTimer?.cancel();
    await _speechService?.stop();
    if (!mounted) return;
    setState(() {
      _listening = false;
      _level = 0;
      _status = 'Tap mic to record';
    });
    _pulse.stop();
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(centerTitle: true, title: const Text('Speech to Sign')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
          child: Column(
            children: [
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: Colors.black12),
                    borderRadius: BorderRadius.circular(32),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .06),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: SignAvatar(
                          signs: _signs,
                          isActive: _listening || _signs.isNotEmpty,
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(22, 36, 22, 22),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: .62),
                              ],
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.subtitles_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    _listening ? 'Listening' : 'Offline ASR',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _text.isEmpty
                                    ? 'Your speech will appear here...'
                                    : _text,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: .92),
                                  fontSize: 22,
                                  height: 1.25,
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
              const SizedBox(height: 18),
              AnimatedBuilder(
                animation: _pulse,
                builder: (context, child) {
                  final size = (96 + (_listening ? _pulse.value * 24 + _level * 20 : 0)).toDouble();
                  return SizedBox(
                    width: 136,
                    height: 136,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (_listening)
                          Container(
                            width: size,
                            height: size,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: primary.withValues(alpha: .08),
                            ),
                          ),
                        child!,
                      ],
                    ),
                  );
                },
                child: FilledButton(
                  onPressed: _loading ? null : _toggleListening,
                  style: FilledButton.styleFrom(
                    shape: const CircleBorder(),
                    fixedSize: const Size(96, 96),
                    backgroundColor: primary,
                  ),
                  child: _loading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Icon(
                          _listening ? Icons.stop_rounded : Icons.mic_rounded,
                          size: 42,
                        ),
                ),
              ),
              Text(
                _status,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade700, fontSize: 18),
              ),
              const SizedBox(height: 18),
              SegmentedButton<_SpeechLanguage>(
                segments: const [
                  ButtonSegment(
                    value: _SpeechLanguage.english,
                    label: Text('English'),
                  ),
                  ButtonSegment(
                    value: _SpeechLanguage.nepali,
                    label: Text('Nepali'),
                  ),
                ],
                selected: {_language},
                onSelectionChanged: (value) =>
                    setState(() => _language = value.first),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
