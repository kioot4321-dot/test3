import 'package:flutter/material.dart';
import '../models/patrol_models.dart';
import '../services/patrol_controller.dart';
import '../theme/patrol_theme.dart';
import '../widgets/dialer_modal.dart';
import '../widgets/plate_scanner_screen.dart';

class VisitorTab extends StatelessWidget {
  final PatrolController controller;

  const VisitorTab({super.key, required this.controller});

  Future<void> _openAddVisitorDialog(BuildContext context) {
    if (!controller.permissions.registerRecords) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('현재 계정은 방문차량 등록 권한이 제한되어 있습니다.'),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return Future.value();
    }
    return showDialog<void>(
      context: context,
      builder: (ctx) => _AddVisitorDialog(controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final perms = controller.permissions;
    final list = controller.visitors;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
      children: [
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
                children: [
                  const Icon(
                    Icons.badge_rounded,
                    color: PatrolColors.warningAmber,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '방문차량 사전예약 (${list.length}대)',
                      style: const TextStyle(
                        color: PatrolColors.warningAmber,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _openAddVisitorDialog(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: perms.registerRecords
                          ? PatrolColors.warningAmber
                          : PatrolColors.surfaceSlate,
                      foregroundColor: perms.registerRecords
                          ? const Color(0xFF1F2937)
                          : Colors.white54,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: Icon(
                      perms.registerRecords ? Icons.add : Icons.lock,
                      size: 15,
                    ),
                    label: Text(
                      perms.registerRecords ? '등록' : '제한',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(color: PatrolColors.borderDark, height: 22),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Text(
                    '현재 등록된 방문예약 차량이 없습니다.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: PatrolColors.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                )
              else
                for (final item in list)
                  _VisitorCard(
                    item: item,
                    allowCall: perms.makeCall,
                    allowFullPhone: perms.viewFullPhone,
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VisitorCard extends StatelessWidget {
  final VisitorVehicle item;
  final bool allowCall;
  final bool allowFullPhone;

  const _VisitorCard({
    required this.item,
    required this.allowCall,
    required this.allowFullPhone,
  });

  String _statusLabel(String s) {
    if (s == 'IN') return '입차중';
    if (s == 'OUT') return '출차완료';
    return '예약대기';
  }

  @override
  Widget build(BuildContext context) {
    final hasPhone = item.phone != '-' &&
        item.phone.replaceAll(RegExp(r'[^0-9]'), '').length >= 7;
    final dispPhone =
        hasPhone ? formatPatrolPhone(item.phone, allowFullPhone) : '';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PatrolColors.surfaceElevated,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: PatrolColors.warningAmber.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.carNum} · ${item.dong}동 ${item.ho}호',
                  style: const TextStyle(
                    color: PatrolColors.warningAmber,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.name} · ${item.purpose} · ${_statusLabel(item.status)}',
                  style: const TextStyle(
                    color: PatrolColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                if (hasPhone) ...[
                  const SizedBox(height: 2),
                  Text(
                    dispPhone,
                    style: const TextStyle(
                      color: PatrolColors.textMuted,
                      fontSize: 11.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (hasPhone)
            IconButton(
              onPressed: () => launchPatrolPhoneCall(
                context,
                rawPhone: item.phone,
                targetName: '방문자 ${item.name} (${item.carNum})',
                allowMakeCall: allowCall,
                allowFullPhone: allowFullPhone,
              ),
              style: IconButton.styleFrom(
                backgroundColor: allowCall
                    ? PatrolColors.warningAmber
                    : PatrolColors.surfaceSlate,
                foregroundColor:
                    allowCall ? const Color(0xFF0F172A) : Colors.white54,
              ),
              icon: Icon(allowCall ? Icons.call : Icons.block, size: 18),
            ),
        ],
      ),
    );
  }
}

class _AddVisitorDialog extends StatefulWidget {
  final PatrolController controller;

  const _AddVisitorDialog({required this.controller});

  @override
  State<_AddVisitorDialog> createState() => _AddVisitorDialogState();
}

class _AddVisitorDialogState extends State<_AddVisitorDialog> {
  final _dongCtrl = TextEditingController();
  final _hoCtrl = TextEditingController();
  final _carCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _purposeCtrl = TextEditingController(text: '친척/지인 방문');
  bool _saving = false;

  @override
  void dispose() {
    _dongCtrl.dispose();
    _hoCtrl.dispose();
    _carCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _purposeCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanPlate() async {
    final result = await openPlateScanner(
      context,
      mode: PlateScannerMode.scanPlate,
      knownPlates: widget.controller.allKnownPlateNumbers,
      apiService: widget.controller.api,
    );
    if (!mounted || result == null) return;
    if (result.authRequired || result.blocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.blocked
                ? '접근이 차단되었거나 앱 헤더 인증에 실패했습니다. 상태를 확인합니다.'
                : '로그인 토큰이 만료되었습니다. 세션 상태를 확인합니다.',
          ),
        ),
      );
      await widget.controller.refreshSessionPermissions();
      if (!mounted || widget.controller.session == null) return;
    }
    final plate = result.fullPlate ?? result.last4;
    if (plate != null && plate.isNotEmpty) {
      setState(() => _carCtrl.text = plate);
    }
  }

  Future<void> _submit() async {
    if (_dongCtrl.text.trim().isEmpty ||
        _hoCtrl.text.trim().isEmpty ||
        _carCtrl.text.trim().isEmpty ||
        _nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('동, 호, 차량번호, 방문자 성명을 입력해 주세요.')),
      );
      return;
    }
    setState(() => _saving = true);
    final res = await widget.controller.addVisitorVehicle(
      dong: _dongCtrl.text.trim(),
      ho: _hoCtrl.text.trim(),
      carNum: _carCtrl.text.trim(),
      name: _nameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      purpose: _purposeCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (res.ok) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('방문차량 [${_carCtrl.text.trim()}] 등록 완료'),
          backgroundColor: PatrolColors.successStrong,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message ?? '방문차량 등록에 실패했습니다.'),
          backgroundColor: PatrolColors.dangerStrong,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: PatrolColors.surfaceDark,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: PatrolColors.borderDark),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '방문차량 등록',
              style: TextStyle(
                color: PatrolColors.warningAmber,
                fontSize: 15,
                fontWeight: FontWeight.w900,
              ),
            ),
            const Divider(color: PatrolColors.borderDark, height: 20),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _dongCtrl,
                    decoration: const InputDecoration(
                      labelText: '방문 동 *',
                      hintText: '101',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _hoCtrl,
                    decoration: const InputDecoration(
                      labelText: '방문 호 *',
                      hintText: '504',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _carCtrl,
                    decoration: const InputDecoration(
                      labelText: '방문 차량번호 *',
                      hintText: '34가 8899',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: _scanPlate,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0E7490),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.document_scanner_rounded, size: 17),
                    label: const Text(
                      '스캔',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: '방문자 성명 *',
                      hintText: '홍길동',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: '연락처 (선택)',
                      hintText: '010-0000-0000',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _purposeCtrl,
              decoration: const InputDecoration(labelText: '방문 목적'),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _saving ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: PatrolColors.warningAmber,
                foregroundColor: const Color(0xFF1F2937),
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(
                      '방문차량 등록 완료',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
