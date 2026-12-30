import 'dart:io';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import '../theme/patrol_theme.dart';
import '../utils/plate_parser.dart';

enum PlateScannerMode {
  scanPlate,
}

class PlateScanOutput {
  final String? fullPlate;
  final String? last4;
  final String rawText;

  const PlateScanOutput({
    this.fullPlate,
    this.last4,
    this.rawText = '',
  });
}

Future<PlateScanOutput?> openPlateScanner(
  BuildContext context, {
  PlateScannerMode mode = PlateScannerMode.scanPlate,
}) {
  return Navigator.of(context).push<PlateScanOutput>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PlateScannerScreen(mode: mode),
    ),
  );
}

class PlateScannerScreen extends StatefulWidget {
  final PlateScannerMode mode;

  const PlateScannerScreen({
    super.key,
    this.mode = PlateScannerMode.scanPlate,
  });

  @override
  State<PlateScannerScreen> createState() => _PlateScannerScreenState();
}

class _PlateScannerScreenState extends State<PlateScannerScreen> {
  CameraController? _cameraCtrl;
  TextRecognizer? _textRecognizer;

  bool _initializing = true;
  bool _processing = false;
  bool _torchOn = false;
  String? _initError;
  String? _feedbackMsg;

  @override
  void initState() {
    super.initState();
    _textRecognizer = TextRecognizer(script: TextRecognitionScript.korean);
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) {
          setState(() {
            _initializing = false;
            _initError = '사용 가능한 후면 카메라를 찾을 수 없습니다.';
          });
        }
        return;
      }

      CameraDescription selected = cameras.first;
      for (final cam in cameras) {
        if (cam.lensDirection == CameraLensDirection.back) {
          selected = cam;
          break;
        }
      }

      CameraController ctrl = CameraController(
        selected,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      try {
        await ctrl.initialize();
      } catch (_) {
        await ctrl.dispose();
        ctrl = CameraController(
          selected,
          ResolutionPreset.medium,
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.jpeg,
        );
        await ctrl.initialize();
      }
      try {
        await ctrl.setFlashMode(FlashMode.off);
      } catch (_) {}

      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _cameraCtrl = ctrl;
        _initializing = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _initializing = false;
          _initError = '카메라 권한이 필요하거나 초기화에 실패했습니다.\n($e)';
        });
      }
    }
  }

  Future<void> _toggleTorch() async {
    final ctrl = _cameraCtrl;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final next = !_torchOn;
    try {
      await ctrl.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (mounted) {
        setState(() => _torchOn = next);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _feedbackMsg = '이 기기에서는 카메라 플래시를 제어할 수 없습니다.';
        });
      }
    }
  }

  Future<void> _capture() async {
    final ctrl = _cameraCtrl;
    if (ctrl == null || !ctrl.value.isInitialized || _processing) return;

    setState(() {
      _processing = true;
      _feedbackMsg = '오프라인 한국어 ML Kit으로 번호판 판독 중...';
    });

    XFile? shot;
    try {
      shot = await ctrl.takePicture();

      // Plate OCR mode (Offline Korean ML Kit)
      final inputImage = InputImage.fromFilePath(shot.path);
      final recognized = await _textRecognizer!.processImage(inputImage);
      final parsed = await _pickBestPlateFromRecognized(shot.path, recognized);

      if (parsed != null) {
        await _turnOffTorchSafely();
        if (!mounted) return;
        Navigator.of(context).pop(
          PlateScanOutput(
            fullPlate: parsed.fullPlate,
            last4: parsed.last4,
            rawText: parsed.rawText,
          ),
        );
        return;
      }

      if (mounted) {
        setState(() {
          _processing = false;
          _feedbackMsg =
              '번호판 숫자를 읽지 못했습니다. 플래시를 켜고 번호판에 가까이 대어 다시 촬영해 주세요.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _processing = false;
          _feedbackMsg = '촬영 또는 인식 중 오류가 발생했습니다: $e';
        });
      }
    } finally {
      if (shot != null) {
        try {
          await File(shot.path).delete();
        } catch (_) {}
      }
    }
  }

  Future<PlateParseResult?> _pickBestPlateFromRecognized(
    String imagePath,
    RecognizedText recognized,
  ) async {
    PlateParseResult? centerResult;
    try {
      final bytes = await File(imagePath).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final imgW = frame.image.width.toDouble();
      final imgH = frame.image.height.toDouble();
      frame.image.dispose();
      codec.dispose();

      if (imgW > 0 && imgH > 0) {
        // Prioritize text blocks whose centers fall near the viewfinder guide frame.
        final centerBuffer = StringBuffer();
        for (final block in recognized.blocks) {
          final box = block.boundingBox;
          final cx = box.center.dx;
          final cy = box.center.dy;
          if (cx >= imgW * 0.05 &&
              cx <= imgW * 0.95 &&
              cy >= imgH * 0.25 &&
              cy <= imgH * 0.75) {
            centerBuffer.writeln(block.text);
          }
        }
        final centerText = centerBuffer.toString().trim();
        if (centerText.isNotEmpty) {
          centerResult = parseKoreanLicensePlate(centerText);
          if (centerResult != null && centerResult.isFullMatch) {
            return centerResult;
          }
        }
      }
    } catch (_) {
      // Fallback to full-frame recognized text if image size lookup fails.
    }

    final fullResult = parseKoreanLicensePlate(recognized.text);
    if (fullResult != null && fullResult.isFullMatch) {
      return fullResult;
    }
    return centerResult ?? fullResult;
  }

  Future<void> _closeScanner() async {
    await _turnOffTorchSafely();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _turnOffTorchSafely() async {
    try {
      if (_torchOn && _cameraCtrl != null && _cameraCtrl!.value.isInitialized) {
        await _cameraCtrl!.setFlashMode(FlashMode.off);
        _torchOn = false;
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _turnOffTorchSafely();
    _cameraCtrl?.dispose();
    _textRecognizer?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_initializing)
              const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: PatrolColors.accentBlue),
                    SizedBox(height: 14),
                    Text(
                      '순찰 카메라를 준비하는 중...',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              )
            else if (_initError != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.videocam_off_rounded,
                        color: PatrolColors.dangerRed,
                        size: 46,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _initError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 18),
                      ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('닫기'),
                      ),
                    ],
                  ),
                ),
              )
            else if (_cameraCtrl != null)
              Center(
                child: CameraPreview(_cameraCtrl!),
              ),

            // Viewfinder guide frame for license plate scanning
            if (!_initializing && _initError == null)
              IgnorePointer(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: MediaQuery.of(context).size.width * 0.82,
                        height: 112,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: _torchOn
                                ? PatrolColors.warningAmber
                                : PatrolColors.accentBlue,
                            width: 3,
                          ),
                          color: Colors.black.withValues(alpha: 0.12),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '번호판을 사각형 안에 맞춰주세요',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            shadows: const [
                              Shadow(blurRadius: 6, color: Colors.black),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          '오프라인 ML Kit · 지하주차장 사용 가능',
                          style: TextStyle(
                            color: PatrolColors.successEmerald,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Top Control Bar (Close + Night Flash Toggle)
            Positioned(
              top: 12,
              left: 14,
              right: 14,
              child: Row(
                children: [
                  Material(
                    color: Colors.black.withValues(alpha: 0.68),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _closeScanner,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.close, color: Colors.white, size: 18),
                            SizedBox(width: 4),
                            Text(
                              '닫기',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (!_initializing && _initError == null)
                    Material(
                      color: _torchOn
                          ? PatrolColors.warningAmber
                          : Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: _toggleTorch,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _torchOn
                                    ? Icons.flashlight_on_rounded
                                    : Icons.flashlight_off_rounded,
                                color: _torchOn ? Colors.black : Colors.white,
                                size: 18,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _torchOn ? '야간 플래시 ON' : '야간 플래시 OFF',
                                style: TextStyle(
                                  color: _torchOn ? Colors.black : Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Bottom Action Area
            Positioned(
              left: 16,
              right: 16,
              bottom: 18,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_feedbackMsg != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.82),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _processing
                              ? PatrolColors.accentBlue
                              : PatrolColors.warningAmber,
                        ),
                      ),
                      child: Text(
                        _feedbackMsg!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (!_initializing && _initError == null)
                    SizedBox(
                      height: 58,
                      child: ElevatedButton.icon(
                        onPressed: _processing ? null : _capture,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: PatrolColors.primaryBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        icon: _processing
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.camera_alt_rounded, size: 24),
                        label: Text(
                          _processing ? '인식 처리 중...' : '번호판 촬영 & 자동 읽기',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
