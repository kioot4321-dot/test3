import 'dart:async';
import 'package:flutter/material.dart';
import '../models/patrol_models.dart';
import '../services/patrol_controller.dart';
import '../theme/patrol_theme.dart';
import '../widgets/server_settings_dialog.dart';

class LoginScreen extends StatefulWidget {
  final PatrolController controller;

  const LoginScreen({super.key, required this.controller});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  GuardAccount? _selectedGuard;
  final _manualIdCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  bool _obscurePin = true;
  bool _loading = false;
  bool _useManualId = false;
  String? _errorMsg;
  late Timer _clockTimer;
  String _kstClock = '--:--:--';

  @override
  void initState() {
    super.initState();
    if (widget.controller.guardAccounts.isNotEmpty) {
      _selectedGuard = widget.controller.guardAccounts.first;
    }
    _updateClock();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) => _updateClock());
  }

  void _updateClock() {
    final kst = DateTime.now().toUtc().add(const Duration(hours: 9));
    final h = kst.hour.toString().padLeft(2, '0');
    final m = kst.minute.toString().padLeft(2, '0');
    final s = kst.second.toString().padLeft(2, '0');
    if (mounted) {
      setState(() => _kstClock = '$h:$m:$s');
    }
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    _manualIdCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.controller.serverUrl.isEmpty) {
      setState(() => _errorMsg = '먼저 우측 상단 [설정]에서 Flask 서버 주소를 입력·저장해 주세요.');
      return;
    }
    final guards = widget.controller.guardAccounts;
    final manualMode = _useManualId || guards.isEmpty;
    final pin = _pinCtrl.text.trim();

    GuardAccount? guardToUse;
    if (manualMode) {
      final manualId = _manualIdCtrl.text.trim();
      if (manualId.isEmpty) {
        setState(() => _errorMsg = '순찰 근무자 ID를 입력해 주세요.');
        return;
      }
      guardToUse = GuardAccount(
        id: manualId,
        name: manualId,
        role: '순찰대원',
        post: '',
        blocked: false,
        permissions: const GuardPermissions(),
      );
    } else {
      guardToUse = _selectedGuard;
      if (guardToUse == null) {
        setState(() => _errorMsg = '순찰 근무자를 선택해 주세요.');
        return;
      }
    }

    if (pin.isEmpty) {
      setState(() => _errorMsg = '순찰 계정 비밀번호(PIN)를 입력해 주세요.');
      return;
    }
    setState(() {
      _loading = true;
      _errorMsg = null;
    });
    final res = await widget.controller.login(guard: guardToUse, pin: pin);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (!res.ok) {
        _errorMsg = res.message ?? '비밀번호가 올바르지 않습니다.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final guards = widget.controller.guardAccounts;
    if (_selectedGuard == null && guards.isNotEmpty) {
      _selectedGuard = guards.first;
    }
    final showManualInput = _useManualId || guards.isEmpty;
    final isConnected = widget.controller.isDbConnected;

    return Scaffold(
      backgroundColor: PatrolColors.bgShell,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF2563EB), Color(0xFF3730A3)],
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: PatrolColors.accentBlue.withValues(alpha: 0.45),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.shield_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '상리주공 순찰 관제',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '스마트 현장 순찰단말기 (Android Native)',
                style: TextStyle(color: PatrolColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: PatrolColors.surfaceDark,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: PatrolColors.surfaceSlate),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.verified_user_rounded,
                          color: PatrolColors.accentBlue,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          '근무자 보안 접속',
                          style: TextStyle(
                            color: PatrolColors.accentBlue,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () =>
                              showServerSettingsDialog(context, widget.controller),
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.cyanAccent,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          icon: const Icon(Icons.settings, size: 15),
                          label: const Text('설정', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                    const Divider(color: PatrolColors.borderDark, height: 18),
                    // Server connection status bar
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: isConnected
                            ? PatrolColors.successBg.withValues(alpha: 0.45)
                            : PatrolColors.warningBg.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: (isConnected
                                  ? PatrolColors.successEmerald
                                  : PatrolColors.warningAmber)
                              .withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isConnected
                                ? Icons.check_circle_outline
                                : Icons.info_outline,
                            size: 15,
                            color: isConnected
                                ? PatrolColors.successEmerald
                                : PatrolColors.warningAmber,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isConnected
                                  ? '관제 DB 연결됨 (${widget.controller.serverUrl})'
                                  : (widget.controller.dbBlockReason.isNotEmpty
                                      ? widget.controller.dbBlockReason
                                      : '서버 주소 미설정 · 설정에서 서버 주소를 입력하세요'),
                              style: TextStyle(
                                color: isConnected
                                    ? PatrolColors.successEmerald
                                    : PatrolColors.warningAmber,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          showManualInput ? '순찰 근무자 ID *' : '순찰 근무자 선택 *',
                          style: const TextStyle(
                            color: PatrolColors.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (guards.isNotEmpty)
                          GestureDetector(
                            onTap: () =>
                                setState(() => _useManualId = !_useManualId),
                            child: Text(
                              _useManualId ? '목록에서 선택' : 'ID 직접 입력',
                              style: const TextStyle(
                                color: PatrolColors.accentBlue,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (showManualInput)
                      TextField(
                        controller: _manualIdCtrl,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: const InputDecoration(
                          hintText: '순찰 계정 ID 입력 (예: guard_01)',
                        ),
                      )
                    else
                      DropdownButtonFormField<GuardAccount>(
                        value: _selectedGuard,
                        dropdownColor: PatrolColors.surfaceElevated,
                        decoration: const InputDecoration(),
                        items: guards.map((g) {
                          final label =
                              '${g.blocked ? '[차단] ' : ''}${g.name}${g.post.isNotEmpty ? ' (${g.post})' : ''}';
                          return DropdownMenuItem(
                            value: g,
                            child: Text(
                              label,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          );
                        }).toList(),
                        onChanged: (v) => setState(() => _selectedGuard = v),
                      ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '순찰앱 비밀번호 *',
                          style: TextStyle(
                            color: PatrolColors.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        GestureDetector(
                          onTap: () => setState(() => _obscurePin = !_obscurePin),
                          child: Text(
                            _obscurePin ? '표시' : '숨김',
                            style: const TextStyle(
                              color: PatrolColors.accentBlue,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _pinCtrl,
                      obscureText: _obscurePin,
                      onSubmitted: (_) => _submit(),
                      style: const TextStyle(
                        color: Colors.white,
                        letterSpacing: 2.5,
                        fontWeight: FontWeight.w800,
                      ),
                      decoration: const InputDecoration(
                        hintText: '순찰 계정 비밀번호 입력',
                      ),
                    ),
                    if (_errorMsg != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: PatrolColors.dangerBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: PatrolColors.dangerRed.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          _errorMsg!,
                          style: const TextStyle(
                            color: PatrolColors.dangerRed,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: PatrolColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: PatrolColors.borderDark),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.schedule,
                            color: PatrolColors.accentBlue,
                            size: 15,
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            '현재 시각:',
                            style: TextStyle(
                              color: PatrolColors.accentBlue,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _kstClock,
                            style: const TextStyle(
                              color: PatrolColors.successEmerald,
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Text(
                            '(KST)',
                            style: TextStyle(
                              color: PatrolColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: _loading ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: PatrolColors.primaryBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: _loading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.login_rounded, size: 20),
                        label: const Text(
                          '순찰 및 관제 근무 시작',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
