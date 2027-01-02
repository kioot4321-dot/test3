import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/patrol_models.dart';
import 'patrol_api_service.dart';

enum PatrolAppStage { checkingDb, dbBlocked, login, main }

class PatrolController extends ChangeNotifier {
  static const _kServerUrl = 'sangri_server_url';
  static const _kCacheServerUrl = 'sangri_cache_server_url';
  static const _kSession = 'sangri_patrol_session';
  static const _kCacheVehicles = 'sangri_cache_vehicles';
  static const _kCacheIllegals = 'sangri_cache_illegals';
  static const _kCacheVisitors = 'sangri_cache_visitors';
  static const _kCacheComplaints = 'sangri_cache_complaints';

  final PatrolApiService api = PatrolApiService();

  PatrolAppStage stage = PatrolAppStage.checkingDb;
  String dbBlockReason = '';
  bool isDbConnected = false;
  bool isSyncing = false;
  String syncLabel = '관제 DB 확인 중...';

  String serverUrl = '';
  GuardSession? session;
  List<GuardAccount> guardAccounts = [];

  List<ResidentVehicle> vehicles = [];
  List<IllegalVehicle> illegals = [];
  List<VisitorVehicle> visitors = [];
  List<ComplaintRecord> complaints = [];

  int currentTabIndex = 0;
  Timer? _pollTimer;
  int _mutationLockUntilMs = 0;

  GuardPermissions get permissions =>
      session?.permissions ?? const GuardPermissions();

  List<ComplaintRecord> get openComplaints => complaints
      .where((c) => c.status == '접수' || c.status == '처리중')
      .toList()
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  /// Unique non-empty license plates from resident, illegal, and visitor DBs
  /// used to cross-check OCR scan results by last 4 digits.
  List<String> get allKnownPlateNumbers {
    final seen = <String>{};
    final result = <String>[];
    void addPlate(String raw) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty || trimmed == '-' || trimmed == '미등록') return;
      final key = trimmed.replaceAll(RegExp(r'\s+'), '').toUpperCase();
      if (seen.add(key)) {
        result.add(trimmed);
      }
    }
    for (final v in illegals) {
      addPlate(v.carNum);
    }
    for (final v in vehicles) {
      addPlate(v.carNum);
    }
    for (final v in visitors) {
      addPlate(v.carNum);
    }
    return result;
  }

  Future<void> initialize() async {
    stage = PatrolAppStage.checkingDb;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    serverUrl = prefs.getString(_kServerUrl) ?? '';
    api.baseUrl = serverUrl;

    if (serverUrl.isEmpty) {
      _clearInMemoryData();
      isDbConnected = false;
      syncLabel = '서버 주소 미설정';
      dbBlockReason =
          '우측 상단 [설정]에서 짧은 코드(happy-cat-123) 또는 내부 IP(예: 192.168.0.10:5001)를 입력해 주세요.';
      stage = PatrolAppStage.login;
      notifyListeners();
      return;
    }

    // Only restore offline cache if it belongs to the currently configured server
    if (prefs.getString(_kCacheServerUrl) == serverUrl) {
      _restoreOfflineCache(prefs);
    }

    await checkServerAndBoot();
  }

  void _clearInMemoryData() {
    vehicles = [];
    illegals = [];
    visitors = [];
    complaints = [];
  }

  void _restoreOfflineCache(SharedPreferences prefs) {
    try {
      final rawVeh = prefs.getString(_kCacheVehicles);
      if (rawVeh != null) {
        final list = jsonDecode(rawVeh) as List;
        vehicles = list
            .whereType<Map<String, dynamic>>()
            .map(ResidentVehicle.fromJson)
            .toList();
      }
      final rawIll = prefs.getString(_kCacheIllegals);
      if (rawIll != null) {
        final list = jsonDecode(rawIll) as List;
        illegals = list
            .whereType<Map<String, dynamic>>()
            .map(IllegalVehicle.fromJson)
            .toList();
      }
      final rawVis = prefs.getString(_kCacheVisitors);
      if (rawVis != null) {
        final list = jsonDecode(rawVis) as List;
        visitors = list
            .whereType<Map<String, dynamic>>()
            .map(VisitorVehicle.fromJson)
            .toList();
      }
      final rawCpl = prefs.getString(_kCacheComplaints);
      if (rawCpl != null) {
        final list = jsonDecode(rawCpl) as List;
        complaints = list
            .whereType<Map<String, dynamic>>()
            .map(ComplaintRecord.fromJson)
            .toList();
      }
    } catch (_) {}
  }

  Future<void> _saveOfflineCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kCacheServerUrl, serverUrl);
      await prefs.setString(
        _kCacheVehicles,
        jsonEncode(vehicles.map((e) => e.toJson()).toList()),
      );
      await prefs.setString(
        _kCacheIllegals,
        jsonEncode(illegals.map((e) => e.toJson()).toList()),
      );
      await prefs.setString(
        _kCacheVisitors,
        jsonEncode(visitors.map((e) => e.toJson()).toList()),
      );
      await prefs.setString(
        _kCacheComplaints,
        jsonEncode(complaints.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> checkServerAndBoot() async {
    stage = PatrolAppStage.checkingDb;
    notifyListeners();

    final dbCheck = await api.checkDatabase();
    if (!dbCheck.ok) {
      isDbConnected = false;
      syncLabel = '관제 서버 미연결';
      dbBlockReason =
          dbCheck.message ?? '중앙 DB 서버에 연결할 수 없습니다. 설정에서 서버 주소를 확인해 주세요.';
      stage = PatrolAppStage.login;
      notifyListeners();
      return;
    }

    dbBlockReason = '';
    final accRes = await api.fetchGuardAccounts();
    if (accRes.ok && accRes.data != null) {
      guardAccounts = accRes.data!;
    }

    isDbConnected = true;
    syncLabel = '관제 서버 연동 완료';

    // Attempt restoring previous token session via GET /api/patrol/session
    final prefs = await SharedPreferences.getInstance();
    final savedSessionRaw = prefs.getString(_kSession);
    if (savedSessionRaw != null && savedSessionRaw.isNotEmpty) {
      try {
        final saved =
            GuardSession.fromJson(jsonDecode(savedSessionRaw) as Map<String, dynamic>);
        if (saved.token.isNotEmpty) {
          api.authToken = saved.token;
          final verifyRes = await api.verifySession();
          if (verifyRes.ok && verifyRes.data != null) {
            session = verifyRes.data;
            await prefs.setString(_kSession, jsonEncode(session!.toJson()));
            stage = PatrolAppStage.main;
            notifyListeners();
            await syncDatabase(force: true);
            _startPolling();
            return;
          }
        }
      } catch (_) {}
    }

    stage = PatrolAppStage.login;
    notifyListeners();
  }

  Future<ApiResponse<bool>> saveAndTestServerUrl(String rawUrl) async {
    final normalized = PatrolApiService.normalizeServerUrl(rawUrl);
    if (normalized.isEmpty) {
      return const ApiResponse(
        ok: false,
        statusCode: 0,
        message: '올바른 서버 주소를 입력해 주세요.',
      );
    }
    final check = await api.checkDatabase(overrideBaseUrl: normalized);
    if (!check.ok) {
      return check;
    }
    final serverChanged = serverUrl != normalized;
    serverUrl = normalized;
    api.baseUrl = normalized;
    if (serverChanged) {
      _clearInMemoryData();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kServerUrl, normalized);
    if (stage != PatrolAppStage.main) {
      await checkServerAndBoot();
    } else {
      await syncDatabase(force: true);
    }
    return const ApiResponse(ok: true, statusCode: 200, data: true);
  }

  Future<ApiResponse<GuardSession>> login({
    required GuardAccount guard,
    required String pin,
  }) async {
    final res = await api.login(id: guard.id, name: guard.name, pin: pin);
    if (res.ok && res.data != null) {
      session = res.data;
      api.authToken = session!.token;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kSession, jsonEncode(session!.toJson()));
      currentTabIndex = 0;
      stage = PatrolAppStage.main;
      notifyListeners();
      await syncDatabase(force: true);
      _startPolling();
    }
    return res;
  }

  Future<void> logout({String? reason}) async {
    _pollTimer?.cancel();
    await api.logout();
    api.authToken = '';
    session = null;
    _clearInMemoryData();
    currentTabIndex = 0;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kSession);
    stage = isDbConnected ? PatrolAppStage.login : PatrolAppStage.dbBlocked;
    notifyListeners();
  }

  void setTab(int idx) {
    if (idx == 3 && !permissions.viewComplaints) {
      currentTabIndex = 0;
    } else {
      currentTabIndex = idx;
    }
    notifyListeners();
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
      if (stage != PatrolAppStage.main || session == null) return;
      if (DateTime.now().millisecondsSinceEpoch < _mutationLockUntilMs) return;
      await refreshSessionPermissions();
      await syncDatabase();
    });
  }

  Future<void> refreshSessionPermissions() async {
    if (session == null) return;
    final res = await api.verifySession();
    if (res.ok && res.data != null) {
      session = res.data;
      if (!permissions.viewComplaints && currentTabIndex == 3) {
        currentTabIndex = 0;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kSession, jsonEncode(session!.toJson()));
      notifyListeners();
    } else if (res.blocked || res.authRequired) {
      await logout();
    }
  }

  Future<bool> syncDatabase({bool force = false}) async {
    if (session == null) return false;
    if (!force && DateTime.now().millisecondsSinceEpoch < _mutationLockUntilMs) {
      return false;
    }
    isSyncing = true;
    syncLabel = '관제 DB 동기화 중...';
    notifyListeners();

    final res = await api.fetchDatabase();
    isSyncing = false;

    if (res.blocked || res.authRequired) {
      await logout();
      return false;
    }

    if (res.ok && res.data != null) {
      final snap = res.data!;
      vehicles = snap.vehicles;
      illegals = snap.illegalVehicles;
      visitors = snap.visitors;
      complaints = snap.complaints;
      if (snap.guards != null && snap.guards!.isNotEmpty) {
        guardAccounts = snap.guards!;
      }
      isDbConnected = true;
      syncLabel = '관제서버 연동 (${vehicles.length}대)';
      await _saveOfflineCache();
      notifyListeners();
      return true;
    } else {
      isDbConnected = false;
      syncLabel = vehicles.isNotEmpty
          ? '오프라인 캐시 (${vehicles.length}대)'
          : '관제 서버 미연결';
      notifyListeners();
      return false;
    }
  }

  Future<ApiResponse<bool>> addIllegalVehicle({
    required String carNum,
    required String type,
    required String location,
    required String phone,
    String memo = '',
  }) async {
    _mutationLockUntilMs = DateTime.now().millisecondsSinceEpoch + 4000;
    final res = await api.enforceIllegal(
      carNum: carNum,
      type: type,
      location: location,
      memo: memo,
      phone: phone,
      inspector: session?.name ?? '순찰대원',
    );
    if (res.ok) {
      if (res.data != null) {
        illegals = res.data!;
      } else {
        illegals.insert(
          0,
          IllegalVehicle(
            id: 'BLK-${DateTime.now().millisecondsSinceEpoch}',
            carNum: carNum,
            type: type,
            location: location,
            phone: phone.isEmpty ? '-' : phone,
            memo: memo,
            count: 1,
            firstDate: DateTime.now().toIso8601String().substring(0, 10),
            isBlocked: true,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      }
      await _saveOfflineCache();
      notifyListeners();
      return const ApiResponse(ok: true, statusCode: 200, data: true);
    }
    return ApiResponse(
      ok: false,
      statusCode: res.statusCode,
      message: res.message,
    );
  }

  Future<ApiResponse<bool>> addVisitorVehicle({
    required String dong,
    required String ho,
    required String carNum,
    required String name,
    required String phone,
    required String purpose,
  }) async {
    _mutationLockUntilMs = DateTime.now().millisecondsSinceEpoch + 4000;
    final res = await api.registerVisitor(
      dong: dong,
      ho: ho,
      carNum: carNum,
      name: name,
      phone: phone,
      purpose: purpose,
      status: 'PENDING',
      inspector: session?.name ?? '순찰대원',
    );
    if (res.ok) {
      visitors.insert(
        0,
        VisitorVehicle(
          id: 'VIS-${DateTime.now().millisecondsSinceEpoch}',
          dong: dong,
          ho: ho,
          carNum: carNum,
          name: name,
          phone: phone.isEmpty ? '-' : phone,
          purpose: purpose,
          status: 'PENDING',
          time: '방금 등록',
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      await _saveOfflineCache();
      notifyListeners();
    }
    return res;
  }

  Future<ApiResponse<bool>> markComplaintInProgress(ComplaintRecord item) async {
    _mutationLockUntilMs = DateTime.now().millisecondsSinceEpoch + 4000;
    final res = await api.updateComplaintStatus(
      complaintId: item.id,
      status: '처리중',
      guardId: session?.id ?? '',
      guardName: session?.name ?? '순찰대원',
    );
    if (res.ok) {
      final idx = complaints.indexWhere((c) => c.id == item.id);
      if (idx != -1) {
        complaints[idx] = res.data ??
            item.copyWith(
              status: '처리중',
              updatedAt: DateTime.now().millisecondsSinceEpoch,
            );
      }
      await _saveOfflineCache();
      notifyListeners();
      return const ApiResponse(ok: true, statusCode: 200, data: true);
    }
    return ApiResponse(
      ok: false,
      statusCode: res.statusCode,
      message: res.message,
    );
  }

  Future<ApiResponse<bool>> completeComplaint({
    required ComplaintRecord item,
    required String action,
    required String residentSignatureBase64,
    String signedBy = '',
  }) async {
    _mutationLockUntilMs = DateTime.now().millisecondsSinceEpoch + 4500;
    final res = await api.completeComplaint(
      complaintId: item.id,
      action: action,
      residentSignature: residentSignatureBase64,
      signedBy: signedBy,
      processor: session?.name ?? '순찰대원',
      guardId: session?.id ?? '',
    );
    if (res.ok) {
      if (res.data != null) {
        complaints = res.data!;
      } else {
        final idx = complaints.indexWhere((c) => c.id == item.id);
        if (idx != -1) {
          complaints[idx] = item.copyWith(
            status: '완료',
            action: action,
            processor: session?.name ?? '순찰대원',
            residentSignature: residentSignatureBase64,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          );
        }
      }
      await _saveOfflineCache();
      notifyListeners();
      return const ApiResponse(ok: true, statusCode: 200, data: true);
    }
    return ApiResponse(
      ok: false,
      statusCode: res.statusCode,
      message: res.message,
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }
}
