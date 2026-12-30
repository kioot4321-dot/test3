import 'package:flutter/material.dart';
import 'screens/db_gate_screen.dart';
import 'screens/login_screen.dart';
import 'screens/patrol_home_screen.dart';
import 'services/patrol_controller.dart';
import 'theme/patrol_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SangriPatrolApp());
}

class SangriPatrolApp extends StatefulWidget {
  const SangriPatrolApp({super.key});

  @override
  State<SangriPatrolApp> createState() => _SangriPatrolAppState();
}

class _SangriPatrolAppState extends State<SangriPatrolApp> {
  final PatrolController _controller = PatrolController();

  @override
  void initState() {
    super.initState();
    _controller.initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '상리주공 순찰 관제',
      debugShowCheckedModeBanner: false,
      theme: PatrolTheme.buildDarkTheme(),
      home: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          switch (_controller.stage) {
            case PatrolAppStage.checkingDb:
            case PatrolAppStage.dbBlocked:
              return DbGateScreen(controller: _controller);
            case PatrolAppStage.login:
              return LoginScreen(controller: _controller);
            case PatrolAppStage.main:
              return PatrolHomeScreen(controller: _controller);
          }
        },
      ),
    );
  }
}
