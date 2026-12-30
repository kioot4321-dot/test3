import 'dart:async';
import 'package:flutter/material.dart';
import '../services/patrol_controller.dart';
import '../theme/patrol_theme.dart';
import '../widgets/server_settings_dialog.dart';
import 'complaint_tab.dart';
import 'illegal_tab.dart';
import 'search_tab.dart';
import 'visitor_tab.dart';

class PatrolHomeScreen extends StatefulWidget {
  final PatrolController controller;

  const PatrolHomeScreen({super.key, required this.controller});

  @override
  State<PatrolHomeScreen> createState() => _PatrolHomeScreenState();
}

class _PatrolHomeScreenState extends State<PatrolHomeScreen> {
  late Timer _clockTimer;
  String _kstClock = '--:--:--';

  @override
  void initState() {
    super.initState();
    _tick();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final perms = ctrl.permissions;
    final showComplaintsTab = perms.viewComplaints;
    final safeIndex = (!showComplaintsTab && ctrl.currentTabIndex >= 3)
        ? 0
        : ctrl.currentTabIndex;

    final pages = <Widget>[
      SearchTab(controller: ctrl),
      IllegalTab(controller: ctrl),
      VisitorTab(controller: ctrl),
      if (showComplaintsTab) ComplaintTab(controller: ctrl),
    ];

    final navItems = <BottomNavigationBarItem>[
      const BottomNavigationBarItem(
        icon: Icon(Icons.search_rounded),
        label: '차량 조회',
      ),
      BottomNavigationBarItem(
        icon: Badge(
          isLabelVisible: ctrl.illegals.isNotEmpty,
          label: Text('${ctrl.illegals.length}'),
          backgroundColor: PatrolColors.dangerStrong,
          child: const Icon(Icons.warning_amber_rounded),
        ),
        label: '불법주차',
      ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.badge_rounded),
        label: '방문차량',
      ),
      if (showComplaintsTab)
        BottomNavigationBarItem(
          icon: Badge(
            isLabelVisible: ctrl.openComplaints.isNotEmpty,
            label: Text('${ctrl.openComplaints.length}'),
            backgroundColor: PatrolColors.successStrong,
            child: const Icon(Icons.assignment_turned_in_rounded),
          ),
          label: '민원 처리',
        ),
    ];

    return Scaffold(
      backgroundColor: PatrolColors.bgMain,
      body: SafeArea(
        child: Column(
          children: [
            // Top Header matching mobile_guard_dark.html
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: const BoxDecoration(
                color: PatrolColors.bgShell,
                border: Border(
                  bottom: BorderSide(color: PatrolColors.surfaceSlate),
                ),
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: PatrolColors.surfaceSlate.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: PatrolColors.borderSlate),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: PatrolColors.primaryBlue,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Icon(
                            Icons.local_police_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '상리주공 순찰 관제',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${ctrl.session?.name ?? '근무자'} · $_kstClock',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: PatrolColors.accentBlue,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () =>
                              showServerSettingsDialog(context, ctrl),
                          tooltip: '서버 및 비밀번호 설정',
                          icon: const Icon(
                            Icons.settings,
                            color: Colors.cyanAccent,
                            size: 20,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        IconButton(
                          onPressed: () => ctrl.logout(),
                          tooltip: '로그아웃',
                          icon: const Icon(
                            Icons.power_settings_new_rounded,
                            color: PatrolColors.dangerRed,
                            size: 20,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        ctrl.syncLabel,
                        style: TextStyle(
                          color: ctrl.isDbConnected
                              ? PatrolColors.successEmerald
                              : PatrolColors.warningAmber,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => ctrl.syncDatabase(force: true),
                        child: Row(
                          children: [
                            Icon(
                              Icons.refresh_rounded,
                              size: 14,
                              color: ctrl.isSyncing
                                  ? PatrolColors.warningAmber
                                  : PatrolColors.accentBlue,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              ctrl.isSyncing ? '동기화 중...' : '새로고침',
                              style: const TextStyle(
                                color: PatrolColors.accentBlue,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: safeIndex,
                children: pages,
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: safeIndex,
        onTap: ctrl.setTab,
        type: BottomNavigationBarType.fixed,
        backgroundColor: PatrolColors.bgShell,
        selectedItemColor: PatrolColors.accentBlue,
        unselectedItemColor: PatrolColors.textMuted,
        selectedFontSize: 11,
        unselectedFontSize: 11,
        items: navItems,
      ),
    );
  }
}
