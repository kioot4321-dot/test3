class PlateParseResult {
  final String fullPlate;
  final String last4;
  final String rawText;
  final bool isFullMatch;
  final bool usedLookalikeFix;

  const PlateParseResult({
    required this.fullPlate,
    required this.last4,
    required this.rawText,
    required this.isFullMatch,
    this.usedLookalikeFix = false,
  });

  /// Higher score means stronger confidence for multi-pass OCR comparison.
  int score({bool matchesKnownDb = false}) {
    var s = 0;
    if (isFullMatch) s += 100;
    if (!usedLookalikeFix) s += 30;
    if (matchesKnownDb) s += 60;
    if (fullPlate.length >= 6) s += 10;
    return s;
  }
}

/// Official Korean vehicle license plate Hangul characters.
/// Excludes non-plate words such as 동, 층, 년, 월, 일, 원, 시, 분, 초, 번, 실, 대.
const String _kPlateHangulChars =
    '가나다라마거너더러머버서어저고노도로모보소오조구누두루무부수우주바사아자하허호배육해공국합';

const String _kPlateRegions =
    '서울|부산|대구|인천|광주|대전|울산|세종|경기|강원|충북|충남|전북|전남|경북|경남|제주';

/// Finds registered DB license plates matching a scanned 4-digit tail number.
List<String> findMatchingDbPlates(String last4, List<String> knownPlates) {
  final cleanTail = last4.replaceAll(RegExp(r'[^0-9]'), '');
  if (cleanTail.length != 4 || knownPlates.isEmpty) return const [];
  final matches = <String>[];
  final seen = <String>{};
  for (final plate in knownPlates) {
    final digits = plate.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length >= 4 && digits.substring(digits.length - 4) == cleanTail) {
      final norm = plate.replaceAll(RegExp(r'\s+'), '').toUpperCase();
      if (seen.add(norm)) {
        matches.add(plate.trim());
      }
    }
  }
  return matches;
}

/// Extracts the trailing 4 digits from an edited/confirmed license plate string.
String extractPlateLast4(String text) {
  final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length >= 4) {
    return digits.substring(digits.length - 4);
  }
  return '';
}

/// Parses Korean vehicle license plate text from offline ML Kit OCR output.
///
/// Priority order prevents phantom prefix substitutions (e.g., bolts/KOR logo
/// read as "I/O/L/Q" turning into bogus "10"/"19" prefixes):
/// 1. Strict full plate match with NO Latin-to-digit substitution.
/// 2. Full plate match with conservative OCR lookalike fixes (O/I/S/B/Z).
/// 3. Partial Hangul + 4-digit match (strict then lookalike).
/// 4. Standalone 4-digit tail number (preserving spaces, skipping phone/floor/year).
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

  final fullPlateRegex = RegExp(
    '(?:($_kPlateRegions))?'
    r'(?<!\d)(\d{2,3})'
    '([$_kPlateHangulChars])'
    r'(\d{4})(?!\d)',
  );

  // 1) Strict Korean full plate pattern WITHOUT any English-to-digit swap.
  final strictFull = _findFullPlate(
    candidates: candidates,
    regex: fullPlateRegex,
    rawText: rawText,
    applyLookalikes: false,
  );
  if (strictFull != null) return strictFull;

  // 2) Full plate pattern WITH conservative OCR lookalike fixes (O/I/S/B/Z only).
  final fixedFull = _findFullPlate(
    candidates: candidates,
    regex: fullPlateRegex,
    rawText: rawText,
    applyLookalikes: true,
  );
  if (fixedFull != null) return fixedFull;

  // 3) Looser Hangul + 4-digit pattern (e.g., prefix cut off in frame).
  final looseHangulRegex = RegExp('([$_kPlateHangulChars])' r'(\d{4})(?!\d)');
  for (final applyLookalikes in [false, true]) {
    for (final rawLine in candidates) {
      final lineHasDong = rawLine.contains('동');
      final normalized = _normalizeForPlateMatch(
        rawLine,
        applyLookalikes: applyLookalikes,
      );
      for (final match in looseHangulRegex.allMatches(normalized)) {
        final hangul = match.group(1)!;
        final last4 = match.group(2)!;
        if (hangul == '호' && lineHasDong) continue;
        return PlateParseResult(
          fullPlate: '$hangul $last4',
          last4: last4,
          rawText: rawText.trim(),
          isFullMatch: false,
          usedLookalikeFix: applyLookalikes,
        );
      }
    }
  }

  // 4) Fallback: standalone 4-digit tail number while preserving spaces.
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
        usedLookalikeFix: false,
      );
    }
  }

  // 5) Last resort: tail 4 digits from a 5~7 digit cluster.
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
        usedLookalikeFix: false,
      );
    }
  }

  return null;
}

PlateParseResult? _findFullPlate({
  required List<String> candidates,
  required RegExp regex,
  required String rawText,
  required bool applyLookalikes,
}) {
  for (final rawLine in candidates) {
    // Strip blue-bar "KOR" marker before lookalike pass so it doesn't corrupt prefixes.
    final preCleaned = rawLine.replaceAll(
      RegExp(r'\bK\s*O\s*R\b', caseSensitive: false),
      ' ',
    );
    final lineHasDong = preCleaned.contains('동');
    final normalized = _normalizeForPlateMatch(
      preCleaned,
      applyLookalikes: applyLookalikes,
    );
    for (final match in regex.allMatches(normalized)) {
      final region = match.group(1) ?? '';
      final prefix = match.group(2)!;
      final hangul = match.group(3)!;
      final last4 = match.group(4)!;

      // Reject bogus 00 / 000 prefixes.
      if (int.tryParse(prefix) == 0) continue;
      // Avoid apartment sign confusion such as "101동 12호 3456".
      if (hangul == '호' && lineHasDong && region.isEmpty) continue;

      final formatted = '$region$prefix$hangul $last4';
      return PlateParseResult(
        fullPlate: formatted,
        last4: last4,
        rawText: rawText.trim(),
        isFullMatch: true,
        usedLookalikeFix: applyLookalikes,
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

/// Removes whitespace/punctuation and optionally applies conservative OCR digit swaps.
String _normalizeForPlateMatch(
  String input, {
  required bool applyLookalikes,
}) {
  var s = input
      .replaceAll(RegExp(r'[\s\-\._·•ㆍ:;/\\|,\(\)\[\]]+'), '')
      .toUpperCase();
  if (applyLookalikes) {
    s = _replaceConservativeLookalikes(s);
  }
  return s;
}

/// Prepares text for standalone 4-digit fallback WITHOUT fusing separate tokens.
String _prepareFallbackDigitsText(String input) {
  var s = input.toUpperCase();
  // Strip KOR bar label, mobile numbers, basement/floor tags, and apartment labels.
  s = s.replaceAll(RegExp(r'\bK\s*O\s*R\b'), ' ');
  s = s.replaceAll(RegExp(r'01[016789][\s\-._]*\d{3,4}[\s\-._]*\d{4}'), ' ');
  s = s.replaceAll(RegExp(r'\bB\s*[1-9]\b'), ' ');
  s = s.replaceAll(RegExp(r'\b[1-9]\d?\s*F\b'), ' ');
  s = s.replaceAll(RegExp(r'\d+\s*[동층년월일시분초번실대]'), ' ');
  s = s.replaceAll(RegExp(r'[\-\._·•ㆍ:;/\\|,\(\)\[\]]+'), ' ');

  final tokens = s.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).map((t) {
    return _replaceConservativeLookalikes(t).replaceAll(RegExp(r'[^0-9]'), ' ');
  });
  return tokens.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Conservative swaps only — avoids turning stray Q/D/L symbols into bogus 0/1 prefixes.
String _replaceConservativeLookalikes(String s) {
  return s
      .replaceAll('O', '0')
      .replaceAll('I', '1')
      .replaceAll('Z', '2')
      .replaceAll('S', '5')
      .replaceAll('B', '8');
}
