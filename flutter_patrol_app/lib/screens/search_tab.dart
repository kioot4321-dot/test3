import 'package:flutter/material.dart';
import '../models/patrol_models.dart';
import '../services/patrol_controller.dart';
import '../theme/patrol_theme.dart';
import '../widgets/custom_numpad_sheet.dart';
import '../widgets/dialer_modal.dart';
import '../widgets/plate_scanner_screen.dart';
import 'illegal_tab.dart';

class SearchTab extends StatefulWidget {
  final PatrolController controller;

  const SearchTab({super.key, required this.controller});

  @override
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> {
  String _query = '';
  bool _numpadOpen = false;
  String? _lastScannedFullPlate;

  void _pressDigit(String d) {
    if (_query.length >= 4) return;
    setState(() => _query += d);
  }

  void _clear() => setState(() => _query = '');

  void _backspace() {
    if (_query.isEmpty) return;
    setState(() => _query = _query.substring(0, _query.length - 1));
  }

  Future<void> _scanPlateAndLookup() async {
    setState(() => _numpadOpen = false);
    final result = await openPlateScanner(
      context,
      mode: PlateScannerMode.scanPlate,
      knownPlates: widget.controller.allKnownPlateNumbers,
      apiService: widget.controller.api,
    );
    if (!mounted || result == null) return;
    if (result.authRequired || result.blocked) {
      _toast(
        result.blocked
            ? '접근이 차단되었거나 앱 헤더 인증에 실패했습니다. 상태를 확인합니다.'
            : '로그인 토큰이 만료되었습니다. 세션 상태를 확인합니다.',
      );
      await widget.controller.refreshSessionPermissions();
      if (!mounted || widget.controller.session == null) return;
    }
    final last4 = result.last4;
    if (last4 == null || last4.isEmpty) return;

    setState(() {
      _query = last4;
      _lastScannedFullPlate = result.fullPlate;
    });
    _toast(
      '번호판 스캔 완료: ${result.fullPlate ?? last4} → $last4 즉시 조회',
    );
    _executeLookup(overrideTerm: last4, fromScan: true);
  }

  void _executeLookup({String? overrideTerm, bool fromScan = false}) {
    final term = (overrideTerm ?? _query).trim();
    if (term.isEmpty) {
      _toast('조회할 차량 뒷자리 4자리를 입력해 주세요.');
      return;
    }
    if (RegExp(r'^\d+$').hasMatch(term) && term.length != 4) {
      _toast('차량 뒷자리 4자리를 모두 입력해 주세요. (현재 ${term.length}자리)');
      return;
    }
    if (!fromScan) {
      _lastScannedFullPlate = null;
    }
    setState(() {
      _numpadOpen = false;
      _query = '';
    });
    _showLookupResultDialog(term);
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  T? _firstOrNull<T>(Iterable<T> items, bool Function(T) test) {
    for (final item in items) {
      if (test(item)) return item;
    }
    return null;
  }

  void _showLookupResultDialog(String term) {
    final ctrl = widget.controller;
    final perms = ctrl.permissions;

    // 1. Check Illegal DB
    final illegalMatch =
        _firstOrNull(ctrl.illegals, (v) => matchesLast4OrPlate(v.carNum, term));
    if (illegalMatch != null) {
      _openResultDialog(
        title: '불법주차 / 수배차량 경고',
        accent: PatrolColors.dangerRed,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: PatrolColors.dangerBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: PatrolColors.dangerRed.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                children: [
                  Text(
                    '위반 횟수: ${illegalMatch.count}회 단속',
                    style: const TextStyle(
                      color: PatrolColors.dangerRed,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    illegalMatch.type,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: PatrolColors.surfaceElevated,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: PatrolColors.borderDark),
              ),
              child: Column(
                children: [
                  const Text(
                    '위반 차량번호',
                    style: TextStyle(color: PatrolColors.textMuted, fontSize: 11),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    illegalMatch.carNum,
                    style: const TextStyle(
                      color: PatrolColors.dangerRed,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    illegalMatch.location,
                    style: const TextStyle(
                      color: PatrolColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (illegalMatch.phone != '-' &&
                illegalMatch.phone.replaceAll(RegExp(r'[^0-9]'), '').length >= 7) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () => launchPatrolPhoneCall(
                  context,
                  rawPhone: illegalMatch.phone,
                  targetName: '불법차량 차주 (${illegalMatch.carNum})',
                  allowMakeCall: perms.makeCall,
                  allowFullPhone: perms.viewFullPhone,
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: perms.makeCall
                      ? PatrolColors.dangerStrong
                      : PatrolColors.surfaceSlate,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: Icon(perms.makeCall ? Icons.call : Icons.block, size: 18),
                label: Text(
                  perms.makeCall
                      ? '차주 전화 연결 (${formatPatrolPhone(illegalMatch.phone, perms.viewFullPhone)})'
                      : '전화걸기 권한 제한',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ],
        ),
      );
      return;
    }

    // 2. Check Resident DB
    final residentMatch =
        _firstOrNull(ctrl.vehicles, (v) => matchesLast4OrPlate(v.carNum, term));
    if (residentMatch != null) {
      final hasMobile = residentMatch.mobile != '-' &&
          residentMatch.mobile.replaceAll(RegExp(r'[^0-9]'), '').length >= 7;
      final hasEmergency = residentMatch.emergencyPhone != '-' &&
          residentMatch.emergencyPhone.replaceAll(RegExp(r'[^0-9]'), '').length >=
              7;
      final dispMobile = hasMobile
          ? formatPatrolPhone(residentMatch.mobile, perms.viewFullPhone)
          : '미등록';
      final dispEmergency = hasEmergency
          ? formatPatrolPhone(residentMatch.emergencyPhone, perms.viewFullPhone)
          : '미등록';

      _openResultDialog(
        title: perms.viewFullPhone ? '입주민 차량 정보 (전체 공개)' : '입주민 차량 정보',
        accent: PatrolColors.accentBlue,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: PatrolColors.blueTintBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: PatrolColors.accentBlue.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                children: [
                  const Text(
                    '등록 세대 정보',
                    style: TextStyle(
                      color: PatrolColors.accentBlue,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${residentMatch.dong}동 ${residentMatch.ho}호',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${residentMatch.carNum} · ${residentMatch.model}',
                    style: const TextStyle(
                      color: PatrolColors.successEmerald,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: PatrolColors.surfaceElevated,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: PatrolColors.warningAmber.withValues(alpha: 0.5),
                ),
              ),
              child: Column(
                children: [
                  const Text(
                    '차량 고유 식별번호 (스티커)',
                    style: TextStyle(
                      color: PatrolColors.warningAmber,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    residentMatch.id,
                    style: const TextStyle(
                      color: PatrolColors.warningAmber,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _PhoneRow(
              label: '휴대폰 번호',
              value: dispMobile,
              canCall: hasMobile && perms.makeCall,
              onCall: () => launchPatrolPhoneCall(
                context,
                rawPhone: residentMatch.mobile,
                targetName:
                    '${residentMatch.dong}동 ${residentMatch.ho}호 (${residentMatch.name})',
                allowMakeCall: perms.makeCall,
                allowFullPhone: perms.viewFullPhone,
              ),
            ),
            const SizedBox(height: 8),
            _PhoneRow(
              label: '비상 연락처',
              value: dispEmergency,
              canCall: hasEmergency && perms.makeCall,
              onCall: () => launchPatrolPhoneCall(
                context,
                rawPhone: residentMatch.emergencyPhone,
                targetName:
                    '${residentMatch.dong}동 ${residentMatch.ho}호 비상연락처',
                allowMakeCall: perms.makeCall,
                allowFullPhone: perms.viewFullPhone,
              ),
            ),
          ],
        ),
      );
      return;
    }

    // 3. Check Visitor DB
    final visitorMatch =
        _firstOrNull(ctrl.visitors, (v) => matchesLast4OrPlate(v.carNum, term));
    if (visitorMatch != null) {
      final hasPhone = visitorMatch.phone != '-' &&
          visitorMatch.phone.replaceAll(RegExp(r'[^0-9]'), '').length >= 7;
      final dispPhone = hasPhone
          ? formatPatrolPhone(visitorMatch.phone, perms.viewFullPhone)
          : '미등록';
      _openResultDialog(
        title: '방문예약 차량 정보',
        accent: PatrolColors.warningAmber,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: PatrolColors.warningBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: PatrolColors.warningAmber.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                children: [
                  Text(
                    '${visitorMatch.dong}동 ${visitorMatch.ho}호 방문',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${visitorMatch.carNum} · ${visitorMatch.purpose}',
                    style: const TextStyle(
                      color: PatrolColors.warningAmber,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _PhoneRow(
              label: '방문자 (${visitorMatch.name})',
              value: dispPhone,
              canCall: hasPhone && perms.makeCall,
              onCall: () => launchPatrolPhoneCall(
                context,
                rawPhone: visitorMatch.phone,
                targetName: '방문자 ${visitorMatch.name}',
                allowMakeCall: perms.makeCall,
                allowFullPhone: perms.viewFullPhone,
              ),
            ),
          ],
        ),
      );
      return;
    }

    // 4. Unregistered
    _openResultDialog(
      title: '미등록 / 외부 차량',
      accent: PatrolColors.textMuted,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: PatrolColors.surfaceElevated,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: PatrolColors.borderDark),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: PatrolColors.warningAmber,
                  size: 36,
                ),
                const SizedBox(height: 8),
                Text(
                  '조회 뒷자리: $term',
                  style: const TextStyle(
                    color: PatrolColors.accentBlue,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  '입주민 대장 및 방문 예약 대장에 등록되지 않은 차량입니다.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: PatrolColors.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (perms.registerRecords)
            ElevatedButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                showAddIllegalDialog(
                  context,
                  widget.controller,
                  initialCarNum: _lastScannedFullPlate ?? term,
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: PatrolColors.dangerStrong,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.report_problem_rounded, size: 18),
              label: const Text(
                '불법/수배 차량으로 즉시 단속 등록',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            )
          else
            const Text(
              '단속 등록 권한이 제한된 계정입니다.',
              textAlign: TextAlign.center,
              style: TextStyle(color: PatrolColors.textMuted, fontSize: 12),
            ),
        ],
      ),
    );
  }

  void _openResultDialog({
    required String title,
    required Color accent,
    required Widget body,
  }) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: PatrolColors.surfaceDark,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: accent.withValues(alpha: 0.55), width: 1.5),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: accent,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close, color: PatrolColors.textMuted),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const Divider(color: PatrolColors.borderDark, height: 18),
              body,
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: PatrolColors.textSecondary,
                        side: const BorderSide(color: PatrolColors.borderDark),
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        '닫기',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _scanPlateAndLookup();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0E7490),
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(
                        Icons.document_scanner_rounded,
                        size: 17,
                      ),
                      label: const Text(
                        '다른 차 스캔',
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 110),
          children: [
            // Search Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: PatrolColors.bgShell,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: PatrolColors.surfaceSlate),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.search, color: PatrolColors.accentBlue, size: 18),
                      SizedBox(width: 6),
                      Text(
                        '차량 뒷자리 4자리 빠른 조회',
                        style: TextStyle(
                          color: PatrolColors.accentBlue,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '입력창을 터치하면 전용 숫자 자판이 열립니다. 4자리 입력 후 조회를 누르면 동/호수 및 연락처가 즉시 표시됩니다.',
                    style: TextStyle(
                      color: PatrolColors.textSecondary,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _query = '';
                            _numpadOpen = true;
                          }),
                          child: Container(
                            height: 54,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: PatrolColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: PatrolColors.accentBlue,
                                width: 2,
                              ),
                            ),
                            child: Text(
                              _query.isEmpty ? '뒷자리 4자리 터치' : _query,
                              style: TextStyle(
                                color: _query.isEmpty
                                    ? const Color(0xFF6B7280)
                                    : Colors.white,
                                fontSize: _query.isEmpty ? 15 : 24,
                                fontWeight: FontWeight.w900,
                                letterSpacing: _query.isEmpty ? 0 : 6,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        height: 54,
                        child: ElevatedButton.icon(
                          onPressed: _executeLookup,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: PatrolColors.primaryBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: const Icon(Icons.search, size: 18),
                          label: const Text(
                            '조회',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: _scanPlateAndLookup,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: PatrolColors.surfaceElevated,
                        foregroundColor: Colors.cyanAccent,
                        side: BorderSide(
                          color: Colors.cyanAccent.withValues(alpha: 0.45),
                          width: 1.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.document_scanner_rounded, size: 19),
                      label: const Text(
                        '카메라 번호판 스캔 · 즉시 조회 (야간 플래시)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Realtime Summary Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: PatrolColors.surfaceDark,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: PatrolColors.borderDark),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '불법·수배 차량 단속 내역',
                        style: TextStyle(
                          color: PatrolColors.dangerRed,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => ctrl.setTab(1),
                        child: const Text(
                          '전체보기',
                          style: TextStyle(
                            color: PatrolColors.accentBlue,
                            fontSize: 11.5,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (ctrl.illegals.isEmpty)
                    _EmptyInlineBox('등록된 불법·수배 차량이 없습니다.')
                  else
                    for (final item in ctrl.illegals.take(3))
                      _CompactRow(
                        primary: item.carNum,
                        secondary: item.type,
                        trailing: item.location,
                        accent: PatrolColors.dangerRed,
                      ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '방문차량 신청 내역',
                        style: TextStyle(
                          color: PatrolColors.warningAmber,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => ctrl.setTab(2),
                        child: const Text(
                          '전체보기',
                          style: TextStyle(
                            color: PatrolColors.accentBlue,
                            fontSize: 11.5,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (ctrl.visitors.isEmpty)
                    _EmptyInlineBox('등록된 방문차량 신청 내역이 없습니다.')
                  else
                    for (final item in ctrl.visitors.take(3))
                      _CompactRow(
                        primary: item.carNum,
                        secondary: '${item.dong}동 ${item.ho}호',
                        trailing: item.name,
                        accent: PatrolColors.warningAmber,
                      ),
                ],
              ),
            ),
          ],
        ),
        if (_numpadOpen)
          Align(
            alignment: Alignment.bottomCenter,
            child: CustomNumpadSheet(
              currentValue: _query,
              onDigit: _pressDigit,
              onClear: _clear,
              onBackspace: _backspace,
              onLookup: _executeLookup,
              onClose: () => setState(() => _numpadOpen = false),
            ),
          ),
      ],
    );
  }
}

class _PhoneRow extends StatelessWidget {
  final String label;
  final String value;
  final bool canCall;
  final VoidCallback onCall;

  const _PhoneRow({
    required this.label,
    required this.value,
    required this.canCall,
    required this.onCall,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: PatrolColors.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PatrolColors.borderDark),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: PatrolColors.textMuted,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          if (canCall)
            ElevatedButton.icon(
              onPressed: onCall,
              style: ElevatedButton.styleFrom(
                backgroundColor: PatrolColors.primaryBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.call, size: 15),
              label: const Text('통화', style: TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

class _EmptyInlineBox extends StatelessWidget {
  final String text;
  const _EmptyInlineBox(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(
        color: PatrolColors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: const TextStyle(color: PatrolColors.textMuted, fontSize: 11.5),
      ),
    );
  }
}

class _CompactRow extends StatelessWidget {
  final String primary;
  final String secondary;
  final String trailing;
  final Color accent;

  const _CompactRow({
    required this.primary,
    required this.secondary,
    required this.trailing,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: PatrolColors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Text(
            primary,
            style: TextStyle(
              color: accent,
              fontSize: 13,
              fontWeight: FontWeight.w900,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              secondary,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: PatrolColors.textMuted,
                fontSize: 11.5,
              ),
            ),
          ),
          Text(
            trailing,
            style: const TextStyle(color: PatrolColors.textSecondary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
