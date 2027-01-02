import 'package:flutter/material.dart';
import '../models/patrol_models.dart';
import '../services/patrol_controller.dart';
import '../theme/patrol_theme.dart';
import '../widgets/dialer_modal.dart';
import '../widgets/plate_scanner_screen.dart';

const List<String> kIllegalViolationTypes = [
  '외부 무단주차 (불법침입)',
  '소방차 전용구역 불법주차',
  '장애인 전용구역 무단주차',
  '통행 방해 및 이중주차',
  '단지 내 꼬리물기/과속',
  '기타 단지 규정 위반',
];

Future<void> showAddIllegalDialog(
  BuildContext context,
  PatrolController controller, {
  String initialCarNum = '',
}) {
  if (!controller.permissions.registerRecords) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('현재 계정은 단속 등록 권한이 제한되어 있습니다.'),
        backgroundColor: Color(0xFFB45309),
      ),
    );
    return Future.value();
  }
  return showDialog<void>(
    context: context,
    builder: (ctx) => _AddIllegalDialog(
      controller: controller,
      initialCarNum: initialCarNum,
    ),
  );
}

class IllegalTab extends StatelessWidget {
  final PatrolController controller;

  const IllegalTab({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final perms = controller.permissions;
    final list = controller.illegals;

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
                    Icons.warning_amber_rounded,
                    color: PatrolColors.dangerRed,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '수배 및 불법주차 단속 (${list.length}대)',
                      style: const TextStyle(
                        color: PatrolColors.dangerRed,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => showAddIllegalDialog(context, controller),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: perms.registerRecords
                          ? PatrolColors.dangerStrong
                          : PatrolColors.surfaceSlate,
                      foregroundColor: Colors.white,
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
                      perms.registerRecords ? '단속 등록' : '등록 제한',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(color: PatrolColors.borderDark, height: 22),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Column(
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        color: PatrolColors.successEmerald,
                        size: 32,
                      ),
                      SizedBox(height: 8),
                      Text(
                        '현재 등록된 수배 및 불법 차량이 없습니다.',
                        style: TextStyle(
                          color: PatrolColors.textMuted,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                )
              else
                for (final item in list)
                  _IllegalCard(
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

class _IllegalCard extends StatelessWidget {
  final IllegalVehicle item;
  final bool allowCall;
  final bool allowFullPhone;

  const _IllegalCard({
    required this.item,
    required this.allowCall,
    required this.allowFullPhone,
  });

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
          color: PatrolColors.dangerRed.withValues(alpha: 0.38),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.carNum,
                  style: const TextStyle(
                    color: PatrolColors.dangerRed,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.type} · ${item.count}회 단속',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${item.location}${hasPhone ? ' · $dispPhone' : ''}',
                  style: const TextStyle(
                    color: PatrolColors.textMuted,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          if (hasPhone)
            IconButton(
              onPressed: () => launchPatrolPhoneCall(
                context,
                rawPhone: item.phone,
                targetName: '불법차주 (${item.carNum})',
                allowMakeCall: allowCall,
                allowFullPhone: allowFullPhone,
              ),
              style: IconButton.styleFrom(
                backgroundColor: allowCall
                    ? PatrolColors.successStrong
                    : PatrolColors.surfaceSlate,
                foregroundColor: Colors.white,
              ),
              icon: Icon(allowCall ? Icons.call : Icons.block, size: 18),
            ),
        ],
      ),
    );
  }
}

class _AddIllegalDialog extends StatefulWidget {
  final PatrolController controller;
  final String initialCarNum;

  const _AddIllegalDialog({
    required this.controller,
    this.initialCarNum = '',
  });

  @override
  State<_AddIllegalDialog> createState() => _AddIllegalDialogState();
}

class _AddIllegalDialogState extends State<_AddIllegalDialog> {
  late final TextEditingController _carCtrl;
  final _locCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _memoCtrl = TextEditingController();
  String _selectedType = kIllegalViolationTypes.first;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _carCtrl = TextEditingController(text: widget.initialCarNum);
  }

  @override
  void dispose() {
    _carCtrl.dispose();
    _locCtrl.dispose();
    _phoneCtrl.dispose();
    _memoCtrl.dispose();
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
    setState(() {
      final plate = result.fullPlate ?? result.last4;
      if (plate != null && plate.isNotEmpty) {
        _carCtrl.text = plate;
      }
    });
  }

  Future<void> _submit() async {
    final carNum = _carCtrl.text.trim();
    final loc = _locCtrl.text.trim();
    if (carNum.isEmpty || loc.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('차량번호와 적발 위치를 모두 입력해 주세요.')),
      );
      return;
    }
    setState(() => _saving = true);
    final res = await widget.controller.addIllegalVehicle(
      carNum: carNum,
      type: _selectedType,
      location: loc,
      phone: _phoneCtrl.text.trim(),
      memo: _memoCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (res.ok) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('수배·불법차량 [$carNum]이 관제소에 등록되었습니다.'),
          backgroundColor: PatrolColors.successStrong,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message ?? '단속 등록에 실패했습니다.'),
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
        side: BorderSide(color: PatrolColors.dangerRed.withValues(alpha: 0.5)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '불법·수배차량 즉시 등록',
              style: TextStyle(
                color: PatrolColors.dangerRed,
                fontSize: 15,
                fontWeight: FontWeight.w900,
              ),
            ),
            const Divider(color: PatrolColors.borderDark, height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _carCtrl,
                    decoration: const InputDecoration(
                      labelText: '위반 차량번호 *',
                      hintText: '예: 88구 7711',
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
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _selectedType,
              dropdownColor: PatrolColors.surfaceElevated,
              decoration: const InputDecoration(labelText: '위반 유형 *'),
              items: kIllegalViolationTypes
                  .map(
                    (t) => DropdownMenuItem(
                      value: t,
                      child: Text(t, style: const TextStyle(fontSize: 13)),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedType = v);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _locCtrl,
              decoration: const InputDecoration(
                labelText: '적발 위치 *',
                hintText: '예: 101동 앞 소방라인',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: '차주 연락처 (선택)',
                hintText: '010-1234-5678',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _memoCtrl,
              decoration: const InputDecoration(
                labelText: '현장 메모 (선택)',
                hintText: '안내 스티커 부착 등',
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _saving ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: PatrolColors.dangerStrong,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
              label: const Text(
                '관제소로 단속 전송 & 등록',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
