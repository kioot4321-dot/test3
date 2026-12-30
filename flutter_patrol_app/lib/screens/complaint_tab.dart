import 'package:flutter/material.dart';
import '../models/patrol_models.dart';
import '../services/patrol_controller.dart';
import '../theme/patrol_theme.dart';
import '../widgets/dialer_modal.dart';
import '../widgets/signature_pad_widget.dart';

class ComplaintTab extends StatefulWidget {
  final PatrolController controller;

  const ComplaintTab({super.key, required this.controller});

  @override
  State<ComplaintTab> createState() => _ComplaintTabState();
}

class _ComplaintTabState extends State<ComplaintTab> {
  String _filter = 'all'; // all | 접수 | 처리중
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _markInProgress(ComplaintRecord item) async {
    final res = await widget.controller.markComplaintInProgress(item);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res.ok
              ? '[처리중] 상태로 전환되었습니다.'
              : (res.message ?? '상태 변경에 실패했습니다.'),
        ),
        backgroundColor:
            res.ok ? PatrolColors.successStrong : PatrolColors.dangerStrong,
      ),
    );
  }

  Future<void> _openCompleteSheet(ComplaintRecord item) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: PatrolColors.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => _ComplaintCompleteSheet(
        controller: widget.controller,
        item: item,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final openAll = widget.controller.openComplaints;
    final receiptCount = openAll.where((c) => c.status == '접수').length;
    final inProgCount = openAll.where((c) => c.status == '처리중').length;
    final q = _searchCtrl.text.trim().toLowerCase();

    final filtered = openAll.where((c) {
      if (_filter != 'all' && c.status != _filter) return false;
      if (q.isEmpty) return true;
      return c.formattedUnit.toLowerCase().contains(q) ||
          c.cleanContent.toLowerCase().contains(q) ||
          c.callerName.toLowerCase().contains(q) ||
          c.type.toLowerCase().contains(q);
    }).toList();

    final perms = widget.controller.permissions;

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
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.assignment_turned_in_rounded,
                        color: PatrolColors.successEmerald,
                        size: 18,
                      ),
                      SizedBox(width: 6),
                      Text(
                        '세대민원 현장처리 목록',
                        style: TextStyle(
                          color: PatrolColors.successEmerald,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '미완료 ${openAll.length}건',
                    style: const TextStyle(
                      color: PatrolColors.successEmerald,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const Divider(color: PatrolColors.borderDark, height: 22),
              // Segmented filter
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: PatrolColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: PatrolColors.borderDark),
                ),
                child: Row(
                  children: [
                    _FilterSeg(
                      label: '전체 미완료 (${openAll.length})',
                      active: _filter == 'all',
                      onTap: () => setState(() => _filter = 'all'),
                    ),
                    _FilterSeg(
                      label: '접수 ($receiptCount)',
                      active: _filter == '접수',
                      onTap: () => setState(() => _filter = '접수'),
                    ),
                    _FilterSeg(
                      label: '처리중 ($inProgCount)',
                      active: _filter == '처리중',
                      onTap: () => setState(() => _filter = '처리중'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: '동·호수, 민원인, 내용 검색...',
                  prefixIcon: const Icon(
                    Icons.search,
                    size: 18,
                    color: PatrolColors.textMuted,
                  ),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
                          },
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 14),
              if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 30),
                  child: Text(
                    '현재 처리 대기 중인 미완료 민원이 없습니다.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: PatrolColors.textMuted, fontSize: 12.5),
                  ),
                )
              else
                for (final item in filtered)
                  _ComplaintCard(
                    item: item,
                    allowCall: perms.makeCall,
                    allowFullPhone: perms.viewFullPhone,
                    onMarkInProgress: () => _markInProgress(item),
                    onComplete: () => _openCompleteSheet(item),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FilterSeg extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _FilterSeg({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? PatrolColors.successStrong : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: active ? Colors.white : PatrolColors.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _ComplaintCard extends StatelessWidget {
  final ComplaintRecord item;
  final bool allowCall;
  final bool allowFullPhone;
  final VoidCallback onMarkInProgress;
  final VoidCallback onComplete;

  const _ComplaintCard({
    required this.item,
    required this.allowCall,
    required this.allowFullPhone,
    required this.onMarkInProgress,
    required this.onComplete,
  });

  @override
  Widget build(BuildContext context) {
    final isInProgress = item.status == '처리중';
    final hasPhone = item.phone != '-' &&
        item.phone.replaceAll(RegExp(r'[^0-9]'), '').length >= 7;
    final dispPhone =
        hasPhone ? formatPatrolPhone(item.phone, allowFullPhone) : '';
    final hasContent = item.cleanContent.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PatrolColors.surfaceElevated,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: (isInProgress ? PatrolColors.warningAmber : PatrolColors.accentBlue)
              .withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${item.formattedUnit} · ${item.status} · [${item.type}]',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Text(
                item.createdAt.length >= 16
                    ? item.createdAt.substring(5, 16).replaceAll('T', ' ')
                    : item.createdAt,
                style: const TextStyle(
                  color: PatrolColors.textMuted,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '민원인: ${item.callerName.isEmpty ? '미등록 입주민' : item.callerName}${hasPhone ? ' · $dispPhone' : ''}',
            style: const TextStyle(
              color: PatrolColors.textSecondary,
              fontSize: 11.5,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: PatrolColors.surfaceDark,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: PatrolColors.borderDark),
            ),
            child: Text(
              hasContent ? item.cleanContent : '민원 내용 입력 대기 중',
              style: TextStyle(
                color: hasContent ? Colors.white : PatrolColors.warningAmber,
                fontSize: 12.5,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (hasPhone && allowCall) ...[
                OutlinedButton.icon(
                  onPressed: () => launchPatrolPhoneCall(
                    context,
                    rawPhone: item.phone,
                    targetName: '세대민원 (${item.formattedUnit})',
                    allowMakeCall: allowCall,
                    allowFullPhone: allowFullPhone,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: PatrolColors.successEmerald,
                    side: BorderSide(
                      color: PatrolColors.successEmerald.withValues(alpha: 0.45),
                    ),
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.call, size: 16),
                  label: const Text('통화', style: TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 8),
              ],
              if (hasContent && !isInProgress)
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: onMarkInProgress,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.directions_run, size: 16),
                    label: const Text(
                      '처리중 전환',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              if (hasContent && isInProgress)
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: onComplete,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: PatrolColors.successStrong,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.draw_rounded, size: 16),
                    label: const Text(
                      '조치내용 입력 · 서명 완료',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ComplaintCompleteSheet extends StatefulWidget {
  final PatrolController controller;
  final ComplaintRecord item;

  const _ComplaintCompleteSheet({
    required this.controller,
    required this.item,
  });

  @override
  State<_ComplaintCompleteSheet> createState() =>
      _ComplaintCompleteSheetState();
}

class _ComplaintCompleteSheetState extends State<_ComplaintCompleteSheet> {
  final _actionCtrl = TextEditingController();
  final _signedByCtrl = TextEditingController();
  final _sigCtrl = SignaturePadController();
  Size _sigSize = const Size(320, 168);
  bool _submitting = false;

  static const _presets = [
    '현장 점검 완료',
    '부품 교체 완료',
    '정상 작동 확인',
    '부재로 안내문 부착',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.item.action.isNotEmpty && widget.item.action != '-') {
      _actionCtrl.text = widget.item.action;
    }
    _sigCtrl.addListener(_onSigChanged);
  }

  void _onSigChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _sigCtrl.removeListener(_onSigChanged);
    _sigCtrl.dispose();
    _actionCtrl.dispose();
    _signedByCtrl.dispose();
    super.dispose();
  }

  void _applyPreset(String preset) {
    final cur = _actionCtrl.text.trim();
    if (cur.isEmpty) {
      _actionCtrl.text = preset;
    } else if (!cur.contains(preset)) {
      _actionCtrl.text = '$cur, $preset';
    }
  }

  Future<void> _submit() async {
    final actionText = _actionCtrl.text.trim();
    if (actionText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('조치사항을 입력해 주세요.')),
      );
      return;
    }
    setState(() => _submitting = true);
    final pngDataUrl = await _sigCtrl.toPngDataUrl(canvasSize: _sigSize);
    final res = await widget.controller.completeComplaint(
      item: widget.item,
      action: actionText,
      residentSignatureBase64: pngDataUrl,
      signedBy: _signedByCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (res.ok) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            pngDataUrl.isNotEmpty
                ? '[서명 포함] 현장 민원 처리가 완료되었습니다.'
                : '현장 민원 처리가 완료되었습니다.',
          ),
          backgroundColor: PatrolColors.successStrong,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message ?? '민원 완료 저장에 실패했습니다.'),
          backgroundColor: PatrolColors.dangerStrong,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 16, 18, 18 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.edit_note_rounded,
                  color: PatrolColors.successEmerald,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    '현장 민원 처리 완료 & 서명',
                    style: TextStyle(
                      color: PatrolColors.successEmerald,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: PatrolColors.textMuted),
                ),
              ],
            ),
            const Divider(color: PatrolColors.borderDark, height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: PatrolColors.surfaceElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: PatrolColors.borderDark),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${widget.item.formattedUnit} · [${widget.item.type}]',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.item.cleanContent,
                    style: const TextStyle(
                      color: PatrolColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _presets
                  .map(
                    (p) => OutlinedButton(
                      onPressed: () => _applyPreset(p),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: PatrolColors.borderDark),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(p, style: const TextStyle(fontSize: 11.5)),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _actionCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: '조치사항 입력 *',
                hintText: '현장 확인 및 조치 내용을 입력하세요...',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _signedByCtrl,
              decoration: const InputDecoration(
                labelText: '서명자 성명 (선택)',
                hintText: '입주민 성명 입력',
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '입주민 확인 서명 (선택)',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                TextButton.icon(
                  onPressed: _sigCtrl.clear,
                  icon: const Icon(
                    Icons.cleaning_services_outlined,
                    size: 15,
                    color: PatrolColors.warningAmber,
                  ),
                  label: const Text(
                    '다시 쓰기',
                    style: TextStyle(color: PatrolColors.textSecondary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SignaturePadWidget(
              controller: _sigCtrl,
              height: 168,
              onSizeMeasured: (sz) => _sigSize = sz,
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _submitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _sigCtrl.hasStroke
                      ? PatrolColors.successEmerald
                      : PatrolColors.successStrong,
                  foregroundColor: _sigCtrl.hasStroke
                      ? const Color(0xFF0F172A)
                      : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_circle_rounded, size: 20),
                label: Text(
                  _sigCtrl.hasStroke ? '서명 포함 · 처리 완료' : '서명 없이 처리 완료',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
