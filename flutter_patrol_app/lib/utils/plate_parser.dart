class PlateParseResult {
  final String fullPlate;
  final String last4;
  final String rawText;
  final bool isFullMatch;

  const PlateParseResult({
    required this.fullPlate,
    required this.last4,
    required this.rawText,
    required this.isFullMatch,
  });
}

/// Official Korean vehicle license plate Hangul characters.
/// Excludes non-plate words such as 동, 층, 년, 월, 일, 원, 시, 분, 초, 번, 실, 대.
const String _kPlateHangulChars =
    '가나다라마거너더러머버서어저고노도로모보소오조구누두루무부수우주바사아자하허호배육해공국합';

const String _kPlateRegions =
    '서울|부산|대구|인천|광주|대전|울산|세종|경기|강원|충북|충남|전북|전남|경북|경남|제주';

/// Parses Korean vehicle license plate text from offline ML Kit OCR output.
/// Supports:
/// - New 8-char plates: 123가4567
/// - Classic 7-char plates: 12가3456
/// - Regional plates: 서울12가3456, 경기34나5678
/// - Rental/commercial/special plates: 하/허/호/바/사/아/자/배/육/해/공/국/합
/// - Fallback last-4-digits extraction when Hangul character is obscured in dark areas.
PlateParseResult? parseKoreanLicensePlate(String rawText) {
  if (rawText.trim().isEmpty) return null;

  final lines = rawText
      .split(RegExp(r'[\r\n]+'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  final candidates = <String>[
    ...lines,
    rawText.replaceAll(RegExp(r'[\r\n]+'), ' '),
  ];

  // Match full Korean plate pattern with strict plate Hangul set & digit boundaries.
  final fullPlateRegex = RegExp(
    '(?:($_kPlateRegions))?'
    r'(?<!\d)(\d{2,3})'
    '([$_kPlateHangulChars])'
    r'(\d{4})(?!\d)',
  );

  // 1) Strict Korean license plate pattern first.
  for (final rawLine in candidates) {
    // Skip obvious apartment unit labels like "101동 1204호" or "101동 12호 3456".
    final lineHasDong = rawLine.contains('동');
    final normalized = _normalizeForPlateMatch(rawLine);
    for (final match in fullPlateRegex.allMatches(normalized)) {
      final region = match.group(1) ?? '';
      final prefix = match.group(2)!;
      final hangul = match.group(3)!;
      final last4 = match.group(4)!;

      // Reject bogus 00 / 000 prefixes.
      if (int.tryParse(prefix) == 0) continue;
      // Avoid apartment sign confusion such as "101동 12호 3456" (when '동' is on same line).
      if (hangul == '호' && lineHasDong && region.isEmpty) continue;

      final formatted = '$region$prefix$hangul $last4';
      return PlateParseResult(
        fullPlate: formatted,
        last4: last4,
        rawText: rawText.trim(),
        isFullMatch: true,
      );
    }
  }

  // 2) Looser Hangul + 4-digit pattern (e.g., partial prefix cut off).
  final looseHangulRegex = RegExp('([$_kPlateHangulChars])' r'(\d{4})(?!\d)');
  for (final rawLine in candidates) {
    final lineHasDong = rawLine.contains('동');
    final normalized = _normalizeForPlateMatch(rawLine);
    for (final match in looseHangulRegex.allMatches(normalized)) {
      final hangul = match.group(1)!;
      final last4 = match.group(2)!;
      if (hangul == '호' && lineHasDong) continue;
      return PlateParseResult(
        fullPlate: '$hangul $last4',
        last4: last4,
        rawText: rawText.trim(),
        isFullMatch: false,
      );
    }
  }

  // 3) Fallback: extract the most likely standalone 4-digit vehicle tail number
  // while preserving spaces between tokens (prevents fusing "B2 2026 3456").
  for (final rawLine in candidates) {
    final cleaned = _prepareFallbackDigitsText(rawLine);
    final fourDigitMatches = RegExp(r'(?<!\d)(\d{4})(?!\d)')
        .allMatches(cleaned)
        .map((m) => m.group(1)!)
        .toList();
    for (final code in fourDigitMatches.reversed) {
      if (fourDigitMatches.length > 1 && _isLikelyYear(code)) {
        continue;
      }
      return PlateParseResult(
        fullPlate: code,
        last4: code,
        rawText: rawText.trim(),
        isFullMatch: false,
      );
    }
  }

  // 4) Last resort: take last 4 digits from a 5~7 digit numeric cluster
  // (excluding phone numbers and non-plate tags already stripped above).
  final compactDigits = _prepareFallbackDigitsText(rawText)
      .replaceAll(RegExp(r'[^0-9]+'), ' ')
      .trim()
      .split(RegExp(r'\s+'))
      .where((c) => c.isNotEmpty)
      .toList();
  for (final chunk in compactDigits.reversed) {
    if (chunk.length >= 4 && chunk.length <= 7 && !chunk.startsWith('010')) {
      final last4 = chunk.substring(chunk.length - 4);
      if (compactDigits.length > 1 && chunk.length == 4 && _isLikelyYear(last4)) {
        continue;
      }
      return PlateParseResult(
        fullPlate: last4,
        last4: last4,
        rawText: rawText.trim(),
        isFullMatch: false,
      );
    }
  }

  return null;
}

bool _isLikelyYear(String fourDigits) {
  final n = int.tryParse(fourDigits);
  if (n == null) return false;
  return n >= 1990 && n <= 2035;
}

/// Removes whitespace and punctuation and corrects common OCR Latin-to-digit swaps
/// for full/partial Korean license plate pattern matching.
String _normalizeForPlateMatch(String input) {
  var s = input
      .replaceAll(RegExp(r'[\s\-\._·•ㆍ:;/\\|,\(\)\[\]]+'), '')
      .toUpperCase();
  return _replaceOcrDigitLookalikes(s);
}

/// Prepares text for standalone 4-digit fallback WITHOUT fusing separate tokens.
String _prepareFallbackDigitsText(String input) {
  var s = input.toUpperCase();
  // Strip mobile phone numbers (e.g. 010-1234-5678) from windshield cards.
  s = s.replaceAll(RegExp(r'01[016789][\s\-._]*\d{3,4}[\s\-._]*\d{4}'), ' ');
  // Strip basement/floor tags (e.g. B1, B2, 3F, 101동, 12층) before B->8 replacement.
  s = s.replaceAll(RegExp(r'\bB\s*[1-9]\b'), ' ');
  s = s.replaceAll(RegExp(r'\b[1-9]\d?\s*F\b'), ' ');
  s = s.replaceAll(RegExp(r'\d+\s*[동층년월일시분초번실대]'), ' ');
  // Keep whitespace boundaries intact; only normalize punctuation inside tokens.
  s = s.replaceAll(RegExp(r'[\-\._·•ㆍ:;/\\|,\(\)\[\]]+'), ' ');
  // Fix OCR digit lookalikes token by token, preserving spaces.
  final tokens = s.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).map((t) {
    return _replaceOcrDigitLookalikes(t).replaceAll(RegExp(r'[^0-9]'), ' ');
  });
  return tokens.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

String _replaceOcrDigitLookalikes(String s) {
  return s
      .replaceAll('O', '0')
      .replaceAll('Q', '0')
      .replaceAll('D', '0')
      .replaceAll('I', '1')
      .replaceAll('L', '1')
      .replaceAll('Z', '2')
      .replaceAll('S', '5')
      .replaceAll('B', '8');
}
