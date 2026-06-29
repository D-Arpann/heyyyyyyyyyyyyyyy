import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hand_landmarker/hand_landmarker.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

class SignPrediction {
  const SignPrediction(this.text, this.confidence, this.handCount);

  final String text;
  final double confidence;
  final int handCount;
}

class SignRecognizer {
  Interpreter? _interpreter;
  List<int> _inputShape = const [];
  List<int> _outputShape = const [];

  /// Column name → index mapping from inference args.
  Map<String, int> _columnIndex = const {};

  /// Number of features per frame (length of the feature vector).
  int _numFeatures = 0;

  /// Number of frames expected by the model (1 for single-frame models).
  int _maxFrames = 1;

  /// Rolling buffer of feature vectors for sequence models.
  final List<List<double>> _frameBuffer = [];

  static const _labels = [
    'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J',
    'K', 'L', 'M', 'N', 'O', 'P', 'Q', 'R', 'S', 'T',
    'U', 'V', 'W', 'X', 'Y', 'Z',
    'space', 'delete', 'nothing',
  ];

  Future<void> init() async {
    try {
      // Load column ordering from inference args.
      final argsJson = await rootBundle.loadString(
        'assets/models/asl_inference_args.json',
      );
      final args = jsonDecode(argsJson) as Map<String, dynamic>;
      final columns = List<String>.from(args['selected_columns'] as List);
      _columnIndex = {for (var i = 0; i < columns.length; i++) columns[i]: i};
      _numFeatures = columns.length;

      // Load the TFLite model.
      _interpreter = await Interpreter.fromAsset(
        'assets/models/asl_model.tflite',
      );
      _inputShape = _interpreter!.getInputTensor(0).shape;
      _outputShape = _interpreter!.getOutputTensor(0).shape;

      // Determine if the model expects a frame sequence.
      // Possible shapes: [1, features] (2D) or [1, frames, features] (3D).
      if (_inputShape.length == 3) {
        _maxFrames = _inputShape[1];
      }
      debugPrint(
        'SignRecognizer: model loaded, input=$_inputShape, '
        'output=$_outputShape, features=$_numFeatures, maxFrames=$_maxFrames',
      );
    } catch (e) {
      debugPrint('SignRecognizer init failed: $e');
      _interpreter = null;
    }
  }

  void dispose() => _interpreter?.close();

  SignPrediction? predict(List<Hand> hands) {
    if (hands.isEmpty) return null;

    final modelPrediction = _predictWithModel(hands);
    if (modelPrediction != null && modelPrediction.confidence >= .35) {
      return modelPrediction;
    }
    return _predictWithRules(hands);
  }

  /// Build a feature vector by mapping hand landmarks to the correct columns.
  List<double> _buildFeatureVector(List<Hand> hands) {
    final features = List<double>.filled(_numFeatures, 0.0);
    if (hands.isEmpty) return features;

    // Heuristic for left/right: if 2 hands, the one with the smaller
    // wrist-x is the right hand (mirrored front camera). If 1 hand, treat
    // it as the right hand (dominant hand for most signers).
    Hand rightHand;
    Hand? leftHand;
    if (hands.length == 1) {
      rightHand = hands.first;
    } else {
      final sorted = List<Hand>.from(hands)
        ..sort((a, b) => a.landmarks[0].x.compareTo(b.landmarks[0].x));
      rightHand = sorted.first;
      leftHand = sorted.last;
    }

    void mapHand(Hand hand, String prefix) {
      for (var i = 0; i < hand.landmarks.length && i < 21; i++) {
        final lm = hand.landmarks[i];
        final xi = _columnIndex['x_${prefix}_$i'];
        final yi = _columnIndex['y_${prefix}_$i'];
        final zi = _columnIndex['z_${prefix}_$i'];
        if (xi != null) features[xi] = lm.x;
        if (yi != null) features[yi] = lm.y;
        if (zi != null) features[zi] = lm.z;
      }
    }

    mapHand(rightHand, 'right_hand');
    if (leftHand != null) mapHand(leftHand, 'left_hand');

    // Pose and face columns remain zero-filled since hand_landmarker
    // doesn't provide them. The model should still work for hand-only signs.
    return features;
  }

  SignPrediction? _predictWithModel(List<Hand> hands) {
    final interpreter = _interpreter;
    if (interpreter == null || _numFeatures == 0) return null;

    try {
      final frame = _buildFeatureVector(hands);

      // Buffer frames for sequence models.
      _frameBuffer.add(frame);
      if (_frameBuffer.length > _maxFrames) {
        _frameBuffer.removeAt(0);
      }

      // Don't predict until we have enough frames.
      if (_frameBuffer.length < _maxFrames) return null;

      // Build input tensor.
      final classes = _outputShape.isNotEmpty ? _outputShape.last : _labels.length;
      final output = [List.filled(classes, 0.0)];

      if (_inputShape.length == 3) {
        // Sequence model: [1, frames, features]
        interpreter.run([_frameBuffer], output);
      } else {
        // Single-frame model: [1, features]
        interpreter.run([frame], output);
      }

      var bestIndex = 0;
      var bestScore = output.first.first;
      for (var i = 1; i < output.first.length; i++) {
        if (output.first[i] > bestScore) {
          bestIndex = i;
          bestScore = output.first[i];
        }
      }
      final label = bestIndex < _labels.length
          ? _labels[bestIndex]
          : 'sign $bestIndex';
      return SignPrediction(_labelToText(label), bestScore, hands.length);
    } catch (e) {
      debugPrint('SignRecognizer predict error: $e');
      return null;
    }
  }

  SignPrediction _predictWithRules(List<Hand> hands) {
    final hand = hands.first.landmarks;
    if (hand.length < 21) {
      return SignPrediction('Sign detected', .3, hands.length);
    }

    final extended = [
      hand[8].y < hand[6].y,
      hand[12].y < hand[10].y,
      hand[16].y < hand[14].y,
      hand[20].y < hand[18].y,
    ].where((v) => v).length;
    final thumbOpen = (hand[4].x - hand[2].x).abs() > .08;
    final count = extended + (thumbOpen ? 1 : 0);
    final spread = _distance(hand[4], hand[20]);

    final text = switch (count) {
      0 => 'Yes',
      1 => 'I',
      2 => 'No',
      3 => 'Help',
      4 => spread > .45 ? 'Please help' : 'Water',
      _ => hands.length > 1 ? 'Thank you' : 'Hello',
    };
    return SignPrediction(text, .55, hands.length);
  }

  String _labelToText(String label) => switch (label) {
    'space' => ' ',
    'delete' => 'Delete',
    'nothing' => 'No sign',
    _ => label,
  };

  double _distance(Landmark a, Landmark b) =>
      math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));
}
