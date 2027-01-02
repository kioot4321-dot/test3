import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import '../services/patrol_api_service.dart';
import '../theme/patrol_theme.dart';
import '../utils/plate_parser.dart';

enum PlateScannerMode {
  scanPlate,
}

class PlateScanOutput {
  final String? fullPlate;
  final String? last4;
  final String rawText;
  final bool authRequired;
  final bool blocked;

  const PlateScanOutput({
    this.fullPlate,
    this.last4,
    this.rawText = '',
    this.authRequired = false,
    this.blocked = false,
  });
}

class _PreparedPlateImages {
  final Uint8List serverJpg;
  final Uint8List croppedJpg;
  final Uint8List enhancedJpg;

  const _PreparedPlateImages({
    required this.serverJpg,
    required this.croppedJpg,
    required this.enhancedJpg,
  });
}

/// Top-level isolate worker: bakes EXIF rotation, crops the center plate region,
/// prepares a compact <=900px q75 JPEG for PC 관제 EasyOCR, and upscaled/contrast
/// versions for offline ML Kit fallback.
_PreparedPlateImages? _cropAndEnhancePlate(Uint8List rawBytes) {
  try {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return null;
    final oriented = img.bakeOrientation(decoded);

    final srcW = oriented.width;
    final srcH = oriented.height;
    if (srcW < 40 || srcH < 40) return null;

    // Tight crop centered around the viewfinder guide frame.
    final cropW = (srcW * 0.86).round().clamp(1, srcW);
    final cropH = (srcH * 0.30).round().clamp(1, srcH);
    final cropX = ((srcW - cropW) / 2).round().clamp(0, srcW - cropW);
    final cropY = ((srcH - cropH) / 2).round().clamp(0, srcH - cropH);

    final baseCropped = img.copyCrop(
      oriented,
      x: cropX,
      y: cropY,
      width: cropW,
      height: cropH,
    );

    // Compact JPEG for PC 관제 API (max width 900px, quality 75).
    final serverImg = baseCropped.width > 900
        ? img.copyResize(
            baseCropped,
            width: 900,
            interpolation: img.Interpolation.linear,
          )
        : baseCropped;
    final serverJpg = Uint8List.fromList(img.encodeJpg(serverImg, quality: 75));

    // Upscale narrow crops so offline ML Kit has clear pixel strokes.
    final mlCrop = baseCropped.width < 1100
        ? img.copyResize(
            baseCropped,
            width: 1100,
            interpolation: img.Interpolation.linear,
          )
        : baseCropped;
    final croppedJpg = Uint8List.fromList(img.encodeJpg(mlCrop, quality: 90));

    final enhanced = img.adjustColor(
      img.grayscale(mlCrop.clone()),
      contrast: 1.45,
      brightness: 1.05,
    );
    final enhancedJpg = Uint8List.fromList(img.encodeJpg(enhanced, quality: 90));

    return _PreparedPlateImages(
      serverJpg: serverJpg,
      croppedJpg: croppedJpg,
      enhancedJpg: enhancedJpg,
    );
  } catch (_) {
    return null;
  }
}

Future<PlateScanOutput?> openPlateScanner(
  BuildContext context, {
  PlateScannerMode mode = PlateScannerMode.scanPlate,
  List<String> knownPlates = const [],
  PatrolApiService? apiService,
}) {
  return Navigator.of(context).push<PlateScanOutput>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PlateScannerScreen(
        mode: mode,
        knownPlates: knownPlates,
        apiService: apiService,
      ),
    ),
  );
}

class PlateScannerScreen extends StatefulWidget {
  final PlateScannerMode mode;
  final List<String> knownPlates;
  final PatrolApiService? apiService;

  const PlateScannerScreen({
    super.key,
    this.mode = PlateScannerMode.scanPlate,
    this.knownPlates = const [],
    this.apiService,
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
  double _zoomLevel = 1.0;
  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  bool _canZoom2x = false;
  Offset? _focusTapPos;

  String? _initError;
  String? _feedbackMsg;

  // Confirmation card state (lets guard inspect/edit OCR before closing)
  PlateParseResult? _pendingResult;
  Uint8List? _pendingCropBytes;
  List<String> _dbMatches = const [];
  String _ocrSourceLabel = '';
  String? _authNotice;
  bool _sawAuthRequired = false;
  bool _sawBlocked = false;
  final TextEditingController _confirmCtrl = TextEditingController();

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

      final presets = [
        ResolutionPreset.veryHigh,
        ResolutionPreset.high,
        ResolutionPreset.medium,
      ];
      CameraController? initializedCtrl;
      Object? lastErr;

      for (final preset in presets) {
        final ctrl = CameraController(
          selected,
          preset,
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.jpeg,
        );
        try {
          await ctrl.initialize();
          initializedCtrl = ctrl;
          break;
        } catch (e) {
          lastErr = e;
          await ctrl.dispose();
        }
      }

      if (initializedCtrl == null) {
        throw lastErr ?? StateError('카메라 초기화 실패');
      }

      try {
        await initializedCtrl.setFlashMode(FlashMode.off);
      } catch (_) {}
      try {
        await initializedCtrl.setFocusMode(FocusMode.auto);
      } catch (_) {}

      double minZ = 1.0;
      double maxZ = 1.0;
      try {
        minZ = await initializedCtrl.getMinZoomLevel();
        maxZ = await initializedCtrl.getMaxZoomLevel();
      } catch (_) {}

      if (!mounted) {
        await initializedCtrl.dispose();
        return;
      }
      setState(() {
        _cameraCtrl = initializedCtrl;
        _minZoom = minZ;
        _maxZoom = maxZ;
        _zoomLevel = (1.0 >= minZ && 1.0 <= maxZ) ? 1.0 : minZ;
        _canZoom2x = maxZ >= 1.8;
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

  Future<void> _toggleZoom() async {
    final ctrl = _cameraCtrl;
    if (ctrl == null || !ctrl.value.isInitialized || !_canZoom2x) return;
    final target = _zoomLevel < 1.5 ? 2.0.clamp(_minZoom, _maxZoom) : _minZoom;
    try {
      await ctrl.setZoomLevel(target);
      if (mounted) {
        setState(() => _zoomLevel = target);
      }
    } catch (_) {}
  }

  Future<void> _handleTapToFocus(TapDownDetails details, BoxConstraints box) async {
    final ctrl = _cameraCtrl;
    if (ctrl == null || !ctrl.value.isInitialized || _pendingResult != null) return;
    final normX = (details.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
    final normY = (details.localPosition.dy / box.maxHeight).clamp(0.0, 1.0);
    setState(() => _focusTapPos = details.localPosition);
    try {
      await ctrl.setFocusPoint(Offset(normX, normY));
      await ctrl.setExposurePoint(Offset(normX, normY));
    } catch (_) {}
    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted && _focusTapPos == details.localPosition) {
        setState(() => _focusTapPos = null);
      }
    });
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

    final canCallServer = widget.apiService != null &&
        PatrolApiService.normalizeServerUrl(widget.apiService!.baseUrl)
            .isNotEmpty;

    setState(() {
      _processing = true;
      _authNotice = null;
      _sawAuthRequired = false;
      _sawBlocked = false;
      _ocrSourceLabel = '';
      _feedbackMsg = canCallServer
          ? 'PC 관제 번호판 판독 요청 중... (실패 시 오프라인 자동 전환)'
          : '번호판 영역 확대·보정 후 오프라인 판독 중...';
    });

    final tempFiles = <File>[];
    Uint8List? previewCropBytes;
    try {
      final shot = await ctrl.takePicture();
      final shotFile = File(shot.path);
      tempFiles.add(shotFile);

      final rawBytes = await shotFile.readAsBytes();
      final prepared = await compute(_cropAndEnhancePlate, rawBytes);
      previewCropBytes = prepared?.croppedJpg;

      PlateParseResult? serverSuccess;
      PlateParseResult? serverLast4Only;
      String? authNotice;
      bool sawAuthRequired = false;
      bool sawBlocked = false;
      String fallbackReason = '오프라인 ML Kit 판독';

      // 1) Try PC 관제 server OCR first (in-memory only, 5s timeout)
      if (canCallServer && prepared != null) {
        String? imageDataUrl =
            'data:image/jpeg;base64,${base64Encode(prepared.serverJpg)}';
        final serverRes = await widget.apiService!.recognizePlateOcr(
          imageDataUrl: imageDataUrl,
        );
        // Immediately drop encoded image reference from memory.
        imageDataUrl = null;

        if (serverRes.ok && serverRes.data != null) {
          final data = serverRes.data!;
          final srvPlate = data.plate.trim();
          final srvLast4 = data.last4.trim().isNotEmpty
              ? data.last4.trim()
              : extractPlateLast4(srvPlate);

          if (data.success && srvPlate.isNotEmpty) {
            serverSuccess = PlateParseResult(
              fullPlate: srvPlate,
              last4: srvLast4,
              rawText: data.rawText,
              isFullMatch: true,
            );
          } else if (srvLast4.length == 4) {
            // Keep server's partial last4 and compare with offline ML Kit.
            serverLast4Only = PlateParseResult(
              fullPlate: srvLast4,
              last4: srvLast4,
              rawText: data.rawText,
              isFullMatch: false,
            );
            fallbackReason = 'PC 뒷자리 + ML Kit 보정';
          } else {
            fallbackReason = '오프라인 ML Kit 자동 전환';
          }
        } else if (serverRes.statusCode == 401 || serverRes.statusCode == 403) {
          sawAuthRequired = serverRes.authRequired || serverRes.statusCode == 401;
          sawBlocked = serverRes.blocked || serverRes.statusCode == 403;
          authNotice = serverRes.message ??
              (sawBlocked
                  ? '접속이 차단되었거나 앱 헤더가 올바르지 않습니다.'
                  : '로그인 세션이 만료되었습니다. 재로그인이 필요합니다.');
          fallbackReason = '인증 오류 → ML Kit 전환';
        } else if (serverRes.statusCode == 503) {
          fallbackReason = 'PC OCR 미설치(503) · ML Kit 전환';
        } else {
          fallbackReason = '오프라인 ML Kit 자동 전환';
        }
      }

      if (serverSuccess != null) {
        await _turnOffTorchSafely();
        final dbMatches =
            findMatchingDbPlates(serverSuccess.last4, widget.knownPlates);
        if (!mounted) return;
        _confirmCtrl.text =
            dbMatches.length == 1 ? dbMatches.first : serverSuccess.fullPlate;
        setState(() {
          _processing = false;
          _feedbackMsg = null;
          _pendingResult = serverSuccess;
          _pendingCropBytes = previewCropBytes;
          _dbMatches = dbMatches;
          _ocrSourceLabel = 'PC 관제 EasyOCR 판독';
          _authNotice = null;
          _sawAuthRequired = false;
          _sawBlocked = false;
        });
        return;
      }

      // 2) Automatic offline ML Kit fallback (or complement to server last4)
      if (mounted) {
        setState(() {
          _feedbackMsg = '$fallbackReason 중...';
        });
      }

      final candidates = <PlateParseResult>[];
      final rawSnippets = <String>[];

      if (serverLast4Only != null) {
        candidates.add(serverLast4Only);
        if (serverLast4Only.rawText.isNotEmpty) {
          rawSnippets.add(serverLast4Only.rawText);
        }
      }

      if (prepared != null) {
        final ts = DateTime.now().microsecondsSinceEpoch;
        final cropFile = File('${shotFile.parent.path}/plate_crop_$ts.jpg');
        final enhFile = File('${shotFile.parent.path}/plate_enh_$ts.jpg');
        tempFiles.add(cropFile);
        tempFiles.add(enhFile);

        await cropFile.writeAsBytes(prepared.croppedJpg, flush: true);
        await enhFile.writeAsBytes(prepared.enhancedJpg, flush: true);

        // Pass 1: Cropped color plate
        final cropRec = await _textRecognizer!.processImage(
          InputImage.fromFilePath(cropFile.path),
        );
        if (cropRec.text.trim().isNotEmpty) {
          rawSnippets.add(cropRec.text.trim());
          final parsed = parseKoreanLicensePlate(cropRec.text);
          if (parsed != null) candidates.add(parsed);
        }

        // Pass 2: Cropped high-contrast grayscale plate
        final enhRec = await _textRecognizer!.processImage(
          InputImage.fromFilePath(enhFile.path),
        );
        if (enhRec.text.trim().isNotEmpty) {
          rawSnippets.add(enhRec.text.trim());
          final parsed = parseKoreanLicensePlate(enhRec.text);
          if (parsed != null) candidates.add(parsed);
        }
      }

      // Pass 3: Full-frame center-prioritized fallback if crop passes found nothing
      if (candidates.isEmpty) {
        final fullRec = await _textRecognizer!.processImage(
          InputImage.fromFilePath(shot.path),
        );
        if (fullRec.text.trim().isNotEmpty) {
          rawSnippets.add(fullRec.text.trim());
          final parsed = await _pickBestPlateFromRecognized(shot.path, fullRec);
          if (parsed != null) candidates.add(parsed);
        }
      }

      final best = _selectBestCandidate(candidates, rawSnippets);

      if (best != null) {
        await _turnOffTorchSafely();
        final dbMatches = findMatchingDbPlates(best.last4, widget.knownPlates);
        if (!mounted) return;
        final preferredText =
            dbMatches.length == 1 ? dbMatches.first : best.fullPlate;
        _confirmCtrl.text = preferredText;
        setState(() {
          _processing = false;
          _feedbackMsg = null;
          _pendingResult = best;
          _pendingCropBytes = previewCropBytes;
          _dbMatches = dbMatches;
          _ocrSourceLabel = fallbackReason;
          _authNotice = authNotice;
          _sawAuthRequired = sawAuthRequired;
          _sawBlocked = sawBlocked;
        });
        return;
      }

      if (mounted) {
        final rawHint = rawSnippets.isNotEmpty
            ? '\n(읽힌 글자: ${rawSnippets.first.replaceAll('\n', ' ')})'
            : '';
        final authSuffix = authNotice != null ? '\n($authNotice)' : '';
        setState(() {
          _processing = false;
          _sawAuthRequired = sawAuthRequired;
          _sawBlocked = sawBlocked;
          _feedbackMsg =
              '번호판 숫자를 읽지 못했습니다. 2배 확대 또는 살짝 비스듬히 다시 촬영해 주세요.$authSuffix$rawHint';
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
      for (final f in tempFiles) {
        try {
          if (await f.exists()) {
            await f.delete();
          }
        } catch (_) {}
      }
    }
  }

  PlateParseResult? _selectBestCandidate(
    List<PlateParseResult> candidates,
    List<String> rawSnippets,
  ) {
    if (candidates.isEmpty) return null;

    // Count identical normalized fullPlate agreements across OCR passes.
    final agreement = <String, int>{};
    for (final c in candidates) {
      final key = c.fullPlate.replaceAll(RegExp(r'\s+'), '').toUpperCase();
      agreement[key] = (agreement[key] ?? 0) + 1;
    }

    PlateParseResult? best;
    int bestScore = -1;
    for (final c in candidates) {
      final key = c.fullPlate.replaceAll(RegExp(r'\s+'), '').toUpperCase();
      final dbHit = findMatchingDbPlates(c.last4, widget.knownPlates).isNotEmpty;
      final s = c.score(matchesKnownDb: dbHit) + ((agreement[key] ?? 1) - 1) * 40;
      if (s > bestScore) {
        bestScore = s;
        best = c;
      }
    }

    if (best == null) return null;
    final mergedRaw = rawSnippets.isNotEmpty ? rawSnippets.first : best.rawText;
    return PlateParseResult(
      fullPlate: best.fullPlate,
      last4: best.last4,
      rawText: mergedRaw,
      isFullMatch: best.isFullMatch,
      usedLookalikeFix: best.usedLookalikeFix,
    );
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
        final centerBuffer = StringBuffer();
        for (final block in recognized.blocks) {
          final box = block.boundingBox;
          final cx = box.center.dx;
          final cy = box.center.dy;
          if (cx >= imgW * 0.05 &&
              cx <= imgW * 0.95 &&
              cy >= imgH * 0.30 &&
              cy <= imgH * 0.70) {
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
    } catch (_) {}

    final fullResult = parseKoreanLicensePlate(recognized.text);
    if (fullResult != null && fullResult.isFullMatch) {
      return fullResult;
    }
    return centerResult ?? fullResult;
  }

  void _confirmPendingPlate() {
    final text = _confirmCtrl.text.trim();
    if (text.isEmpty) return;
    final last4 = extractPlateLast4(text);
    final raw = _pendingResult?.rawText ?? '';
    final fallbackLast4 = _pendingResult?.last4 ?? '';
    final authReq = _sawAuthRequired;
    final blocked = _sawBlocked;
    _pendingCropBytes = null;
    Navigator.of(context).pop(
      PlateScanOutput(
        fullPlate: text,
        last4: last4.isNotEmpty ? last4 : fallbackLast4,
        rawText: raw,
        authRequired: authReq,
        blocked: blocked,
      ),
    );
  }

  void _retake() {
    setState(() {
      _pendingResult = null;
      _pendingCropBytes = null;
      _dbMatches = const [];
      _ocrSourceLabel = '';
      _authNotice = null;
      _sawAuthRequired = false;
      _sawBlocked = false;
      _feedbackMsg = null;
    });
  }

  Future<void> _closeScanner() async {
    _pendingCropBytes = null;
    final authReq = _sawAuthRequired;
    final blocked = _sawBlocked;
    await _turnOffTorchSafely();
    if (!mounted) return;
    if (authReq || blocked) {
      Navigator.of(context).pop(
        PlateScanOutput(authRequired: authReq, blocked: blocked),
      );
      return;
    }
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
    _pendingCropBytes = null;
    _confirmCtrl.dispose();
    _turnOffTorchSafely();
    _cameraCtrl?.dispose();
    _textRecognizer?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showingConfirm = _pendingResult != null;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Stack(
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
                            onPressed: _closeScanner,
                            child: const Text('닫기'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_cameraCtrl != null)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => _handleTapToFocus(d, constraints),
                    child: Center(
                      child: CameraPreview(_cameraCtrl!),
                    ),
                  ),

                // Focus tap ring indicator
                if (_focusTapPos != null && !showingConfirm)
                  Positioned(
                    left: _focusTapPos!.dx - 28,
                    top: _focusTapPos!.dy - 28,
                    child: IgnorePointer(
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: PatrolColors.warningAmber,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),

                // Viewfinder guide frame
                if (!_initializing && _initError == null && !showingConfirm)
                  IgnorePointer(
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: constraints.maxWidth * 0.86,
                            height: 112,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: _torchOn
                                    ? PatrolColors.warningAmber
                                    : PatrolColors.accentBlue,
                                width: 3,
                              ),
                              color: Colors.black.withValues(alpha: 0.08),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '번호판 전체를 사각형 안에 크게 맞추세요',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.92),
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
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              '화면 터치: 초점 맞춤 · 반사 시 비스듬히 촬영',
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

                // Top Control Bar (Close + Zoom + Night Flash)
                Positioned(
                  top: 12,
                  left: 14,
                  right: 14,
                  child: Row(
                    children: [
                      Material(
                        color: Colors.black.withValues(alpha: 0.72),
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
                      if (!_initializing &&
                          _initError == null &&
                          !showingConfirm &&
                          _canZoom2x) ...[
                        Material(
                          color: _zoomLevel >= 1.5
                              ? PatrolColors.primaryBlue
                              : Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: _toggleZoom,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: Text(
                                _zoomLevel >= 1.5 ? '2x 확대' : '1x 기본',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (!_initializing && _initError == null && !showingConfirm)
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
                                horizontal: 12,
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
                                  const SizedBox(width: 5),
                                  Text(
                                    _torchOn ? '플래시 ON' : '플래시 OFF',
                                    style: TextStyle(
                                      color:
                                          _torchOn ? Colors.black : Colors.white,
                                      fontSize: 12,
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

                // Bottom Capture Action Bar
                if (!showingConfirm)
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
                              color: Colors.black.withValues(alpha: 0.85),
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
                                _processing ? '정밀 판독 중...' : '번호판 촬영 & 정밀 읽기',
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

                // Scan Result Confirmation & Edit Overlay
                if (showingConfirm)
                  Container(
                    color: Colors.black.withValues(alpha: 0.78),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(18),
                    child: SingleChildScrollView(
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: PatrolColors.surfaceDark,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: _dbMatches.isNotEmpty
                                ? PatrolColors.successEmerald
                                : PatrolColors.accentBlue,
                            width: 1.5,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  _dbMatches.isNotEmpty
                                      ? Icons.verified_rounded
                                      : Icons.document_scanner_rounded,
                                  color: _dbMatches.isNotEmpty
                                      ? PatrolColors.successEmerald
                                      : PatrolColors.accentBlue,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    '스캔 결과 확인 (필요 시 수정)',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_ocrSourceLabel.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _ocrSourceLabel.startsWith('PC 관제')
                                        ? PatrolColors.successBg
                                        : PatrolColors.blueTintBg,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: _ocrSourceLabel.startsWith('PC 관제')
                                          ? PatrolColors.successEmerald
                                              .withValues(alpha: 0.5)
                                          : PatrolColors.accentBlue
                                              .withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Text(
                                    _ocrSourceLabel,
                                    style: TextStyle(
                                      color: _ocrSourceLabel.startsWith('PC 관제')
                                          ? PatrolColors.successEmerald
                                          : PatrolColors.accentBlue,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                            if (_authNotice != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: PatrolColors.dangerBg,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: PatrolColors.dangerRed
                                        .withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Text(
                                  _authNotice!,
                                  style: const TextStyle(
                                    color: PatrolColors.dangerRed,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                            if (_pendingCropBytes != null) ...[
                              const SizedBox(height: 12),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  color: Colors.black,
                                  height: 92,
                                  width: double.infinity,
                                  child: Image.memory(
                                    _pendingCropBytes!,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            TextField(
                              controller: _confirmCtrl,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.2,
                              ),
                              decoration: const InputDecoration(
                                labelText: '인식된 차량번호 (직접 수정 가능)',
                              ),
                            ),
                            if (_dbMatches.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              const Text(
                                '관제 DB 뒷자리 일치 추천',
                                style: TextStyle(
                                  color: PatrolColors.successEmerald,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  for (final plate in _dbMatches)
                                    ActionChip(
                                      backgroundColor: PatrolColors.successBg,
                                      side: const BorderSide(
                                        color: PatrolColors.successEmerald,
                                      ),
                                      label: Text(
                                        plate,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 13,
                                        ),
                                      ),
                                      onPressed: () {
                                        _confirmCtrl.text = plate;
                                      },
                                    ),
                                ],
                              ),
                            ],
                            if (_pendingResult!.rawText.trim().isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                'OCR 원문: ${_pendingResult!.rawText.replaceAll('\n', ' ')}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: PatrolColors.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _retake,
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      side: const BorderSide(
                                        color: PatrolColors.borderSlate,
                                      ),
                                      minimumSize: const Size.fromHeight(48),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    icon: const Icon(Icons.refresh_rounded, size: 18),
                                    label: const Text(
                                      '다시 · 다른 차',
                                      style: TextStyle(fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: _confirmPendingPlate,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: PatrolColors.successStrong,
                                      foregroundColor: Colors.white,
                                      minimumSize: const Size.fromHeight(48),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    icon: const Icon(Icons.check_rounded, size: 18),
                                    label: const Text(
                                      '이 번호 사용',
                                      style: TextStyle(fontWeight: FontWeight.w900),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
