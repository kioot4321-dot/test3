import 'package:flutter/material.dart';
import '../services/patrol_api_service.dart';
import '../services/patrol_controller.dart';
import '../theme/patrol_theme.dart';

Future<void> showServerSettingsDialog(
  BuildContext context,
  PatrolController controller,
) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _ServerSettingsDialog(controller: controller),
  );
}

class _ServerSettingsDialog extends StatefulWidget {
  final PatrolController controller;

  const _ServerSettingsDialog({required this.controller});

  @override
  State<_ServerSettingsDialog> createState() => _ServerSettingsDialogState();
}

class _ServerSettingsDialogState extends State<_ServerSettingsDialog> {
  int _tab = 0; // 0 = Server URL, 1 = Change Password
  late final TextEditingController _urlCtrl;
  final _curPwdCtrl = TextEditingController();
  final _newPwdCtrl = TextEditingController();
  final _confirmPwdCtrl = TextEditingController();

  bool _busy = false;
  String? _statusMsg;
  bool _statusOk = false;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.controller.serverUrl);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _curPwdCtrl.dispose();
    _newPwdCtrl.dispose();
    _confirmPwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveServer() async {
    final normalized = PatrolApiService.normalizeServerUrl(_urlCtrl.text);
    setState(() {
      _busy = true;
      _statusMsg = normalized.isNotEmpty
          ? '관제 서버($normalized/api/database/check) 연결 테스트 중...'
          : '관제 서버 연결 테스트 중...';
      _statusOk = false;
    });
    final res = await widget.controller.saveAndTestServerUrl(_urlCtrl.text);
    if (!mounted) return;
    if (res.ok && normalized.isNotEmpty) {
      _urlCtrl.text = normalized;
    }
    setState(() {
      _busy = false;
      _statusOk = res.ok;
      _statusMsg = res.ok
          ? '관제 서버 연결 성공! ($normalized)'
          : (res.message ?? '서버 연결에 실패했습니다.');
    });
    if (res.ok) {
      Future.delayed(const Duration(milliseconds: 700), () {
        if (mounted) Navigator.of(context).pop();
      });
    }
  }

  Future<void> _changePassword() async {
    final session = widget.controller.session;
    if (session == null) {
      setState(() {
        _statusOk = false;
        _statusMsg = '로그인한 상태에서만 비밀번호를 변경할 수 있습니다.';
      });
      return;
    }
    final cur = _curPwdCtrl.text.trim();
    final next = _newPwdCtrl.text.trim();
    final conf = _confirmPwdCtrl.text.trim();
    if (cur.isEmpty || next.length < 4) {
      setState(() {
        _statusOk = false;
        _statusMsg = '새 비밀번호는 4자리 이상 입력해 주세요.';
      });
      return;
    }
    if (next != conf) {
      setState(() {
        _statusOk = false;
        _statusMsg = '새 비밀번호 확인이 일치하지 않습니다.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _statusMsg = null;
    });
    final res = await widget.controller.api.changePassword(
      id: session.id,
      name: session.name,
      currentPassword: cur,
      newPassword: next,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _statusOk = res.ok;
      _statusMsg = res.message;
    });
    if (res.ok) {
      _curPwdCtrl.clear();
      _newPwdCtrl.clear();
      _confirmPwdCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasSession = widget.controller.session != null;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      backgroundColor: PatrolColors.surfaceDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: Colors.cyanAccent.withValues(alpha: 0.35)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.settings, color: Colors.cyanAccent, size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    '시스템 환경 및 보안 설정',
                    style: TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: PatrolColors.textMuted),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const Divider(color: PatrolColors.borderDark, height: 20),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: PatrolColors.surfaceElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: PatrolColors.borderDark),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _TabPill(
                      label: '관제 서버 설정',
                      active: _tab == 0,
                      onTap: () => setState(() {
                        _tab = 0;
                        _statusMsg = null;
                      }),
                    ),
                  ),
                  Expanded(
                    child: _TabPill(
                      label: '비밀번호 변경',
                      active: _tab == 1,
                      onTap: () => setState(() {
                        _tab = 1;
                        _statusMsg = null;
                      }),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_tab == 0) ...[
              const Text(
                '카톡으로 받은 짧은 접속코드(happy-cat-123), 텍스트 주소(xxx[.]trycloudflare[.]com), 또는 내부 Wi-Fi IP(포트 생략 시 자동 :5001)를 입력하면 자동 변환 후 /api/database/check 연결 테스트를 실행합니다.',
                style: TextStyle(
                  color: PatrolColors.textSecondary,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _urlCtrl,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: const InputDecoration(
                  labelText: '관제 서버 주소 또는 짧은 코드',
                  hintText: '예: happy-cat-123, xxx[.]trycloudflare[.]com, 192.168.0.10',
                ),
              ),
              if (_urlCtrl.text.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: PatrolColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.cyanAccent.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    '자동 변환 주소: ${PatrolApiService.normalizeServerUrl(_urlCtrl.text)}',
                    style: const TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _busy ? null : _saveServer,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0891B2),
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save, size: 18),
                label: const Text(
                  '연결 테스트 후 저장',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ] else ...[
              Text(
                hasSession
                    ? '현재 로그인 계정(${widget.controller.session!.name})의 비밀번호를 변경합니다.'
                    : '먼저 순찰 계정으로 로그인한 뒤 비밀번호를 변경할 수 있습니다.',
                style: const TextStyle(
                  color: PatrolColors.textSecondary,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _curPwdCtrl,
                obscureText: true,
                enabled: hasSession,
                decoration: const InputDecoration(labelText: '현재 비밀번호 *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _newPwdCtrl,
                obscureText: true,
                enabled: hasSession,
                decoration:
                    const InputDecoration(labelText: '새 비밀번호 (4자리 이상) *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _confirmPwdCtrl,
                obscureText: true,
                enabled: hasSession,
                decoration: const InputDecoration(labelText: '새 비밀번호 확인 *'),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: (_busy || !hasSession) ? null : _changePassword,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD97706),
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.check, size: 18),
                label: const Text(
                  '비밀번호 변경 저장',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
            if (_statusMsg != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _statusOk
                      ? PatrolColors.successBg.withValues(alpha: 0.6)
                      : PatrolColors.dangerBg.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _statusOk
                        ? PatrolColors.successEmerald.withValues(alpha: 0.5)
                        : PatrolColors.dangerRed.withValues(alpha: 0.5),
                  ),
                ),
                child: Text(
                  _statusMsg!,
                  style: TextStyle(
                    color: _statusOk
                        ? PatrolColors.successEmerald
                        : PatrolColors.dangerRed,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _TabPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF0891B2) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : PatrolColors.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
