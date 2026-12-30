import 'package:flutter/material.dart';
import '../theme/patrol_theme.dart';

class CustomNumpadSheet extends StatelessWidget {
  final String currentValue;
  final ValueChanged<String> onDigit;
  final VoidCallback onClear;
  final VoidCallback onBackspace;
  final VoidCallback onLookup;
  final VoidCallback onClose;

  const CustomNumpadSheet({
    super.key,
    required this.currentValue,
    required this.onDigit,
    required this.onClear,
    required this.onBackspace,
    required this.onLookup,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: PatrolColors.bgShell,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(
          top: BorderSide(color: PatrolColors.primaryBlue, width: 2),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        16 + MediaQuery.of(context).padding.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.dialpad, color: PatrolColors.accentBlue, size: 18),
              const SizedBox(width: 8),
              const Text(
                '차량 뒷자리 4자리 숫자 입력',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: onClose,
                style: TextButton.styleFrom(
                  backgroundColor: PatrolColors.surfaceSlate,
                  foregroundColor: PatrolColors.textSecondary,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.keyboard_arrow_down, size: 16),
                label: const Text('닫기', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const Divider(color: PatrolColors.surfaceSlate, height: 18),
          _buildRow(['1', '2', '3']),
          const SizedBox(height: 8),
          _buildRow(['4', '5', '6']),
          const SizedBox(height: 8),
          _buildRow(['7', '8', '9']),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _ActionKey(
                  label: '전체삭제',
                  bg: const Color(0xFF3F131D),
                  border: const Color(0xFF9F1239),
                  fg: PatrolColors.dangerRed,
                  onTap: onClear,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: _DigitKey(digit: '0', onTap: () => onDigit('0'))),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionKey(
                  label: '⌫ 지우기',
                  bg: const Color(0xFF3B2608),
                  border: const Color(0xFFB45309),
                  fg: PatrolColors.warningAmber,
                  onTap: onBackspace,
                ),
              ),
            ],
          ),
          if (currentValue.length == 4) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: onLookup,
                style: ElevatedButton.styleFrom(
                  backgroundColor: PatrolColors.primaryBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.search, size: 18),
                label: Text(
                  '[$currentValue] 즉시 조회',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRow(List<String> digits) {
    return Row(
      children: [
        for (var i = 0; i < digits.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _DigitKey(
              digit: digits[i],
              onTap: () => onDigit(digits[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _DigitKey extends StatelessWidget {
  final String digit;
  final VoidCallback onTap;

  const _DigitKey({required this.digit, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: PatrolColors.surfaceSlate,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: PatrolColors.borderSlate),
          ),
          child: Text(
            digit,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.w900,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionKey extends StatelessWidget {
  final String label;
  final Color bg;
  final Color border;
  final Color fg;
  final VoidCallback onTap;

  const _ActionKey({
    required this.label,
    required this.bg,
    required this.border,
    required this.fg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border.withValues(alpha: 0.5)),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}
