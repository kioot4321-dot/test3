import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/patrol_models.dart';
import '../theme/patrol_theme.dart';

Future<void> launchPatrolPhoneCall(
  BuildContext context, {
  required String rawPhone,
  required String targetName,
  required bool allowMakeCall,
  required bool allowFullPhone,
}) async {
  if (!allowMakeCall) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('현재 계정은 전화걸기 권한이 제한되어 있습니다.'),
        backgroundColor: Color(0xFFB45309),
      ),
    );
    return;
  }

  final digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length < 7) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('유효한 전화번호가 등록되어 있지 않습니다.')),
    );
    return;
  }

  final displayNum = formatPatrolPhone(rawPhone, allowFullPhone);

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: PatrolColors.bgShell,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: PatrolColors.primaryBlue, width: 1.5),
      ),
      title: Row(
        children: [
          const Icon(Icons.phone_in_talk, color: PatrolColors.successEmerald),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              targetName,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            decoration: BoxDecoration(
              color: PatrolColors.bgMain,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: PatrolColors.accentBlue.withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              displayNum,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            allowFullPhone
                ? '전체 번호 공개 권한 계정 · 휴대폰 기본 전화앱으로 발신합니다.'
                : '개인정보 안심 마스킹 유지 · 휴대폰 기본 전화앱으로 발신합니다.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: PatrolColors.textMuted,
              fontSize: 11,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('취소'),
        ),
        ElevatedButton.icon(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: ElevatedButton.styleFrom(
            backgroundColor: PatrolColors.successStrong,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: const Icon(Icons.call, size: 18),
          label: const Text('전화 발신', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ],
    ),
  );

  if (confirmed == true) {
    final uri = Uri(scheme: 'tel', path: digits);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
