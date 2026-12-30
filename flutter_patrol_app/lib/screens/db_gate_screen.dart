import 'package:flutter/material.dart';
import '../services/patrol_controller.dart';
import '../theme/patrol_theme.dart';
import '../widgets/server_settings_dialog.dart';

class DbGateScreen extends StatelessWidget {
  final PatrolController controller;

  const DbGateScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final checking = controller.stage == PatrolAppStage.checkingDb;
    return Scaffold(
      backgroundColor: PatrolColors.bgMain,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 380),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: PatrolColors.bgShell,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: PatrolColors.surfaceSlate),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: checking
                          ? PatrolColors.warningBg
                          : PatrolColors.dangerBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: checking
                            ? PatrolColors.warningAmber.withValues(alpha: 0.45)
                            : PatrolColors.dangerRed.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Icon(
                      checking ? Icons.storage_rounded : Icons.cloud_off_rounded,
                      color: checking
                          ? PatrolColors.warningAmber
                          : PatrolColors.dangerRed,
                      size: 28,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    checking ? 'DB 연결 확인 중' : 'DB 미연결 · 접근 차단',
                    style: TextStyle(
                      color: checking
                          ? PatrolColors.warningAmber
                          : PatrolColors.dangerRed,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    checking
                        ? '데이터베이스 서버 연결 확인 중...'
                        : '관제 DB 서버에 연결되지 않았습니다',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '보안 정책상 관리사무소 중앙 DB 서버와 연결된 상태에서만 순찰앱 화면과 로그인을 사용할 수 있습니다.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: PatrolColors.textMuted,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                  if (!checking && controller.dbBlockReason.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: PatrolColors.bgOuter,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: PatrolColors.dangerRed.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        controller.dbBlockReason,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: PatrolColors.dangerRed,
                          fontSize: 11.5,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  if (checking)
                    const SizedBox(
                      height: 26,
                      width: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: PatrolColors.accentBlue,
                      ),
                    )
                  else ...[
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton.icon(
                        onPressed: () => controller.checkServerAndBoot(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: PatrolColors.primaryBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text(
                          'DB 연결 다시 확인',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            showServerSettingsDialog(context, controller),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.cyanAccent,
                          side: const BorderSide(color: PatrolColors.borderSlate),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: const Icon(Icons.settings, size: 18),
                        label: const Text(
                          '설정에서 서버 주소 입력',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
