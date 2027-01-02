import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/patrol_models.dart';

class ApiResponse<T> {
  final bool ok;
  final int statusCode;
  final T? data;
  final String? message;
  final bool authRequired;
  final bool blocked;

  const ApiResponse({
    required this.ok,
    required this.statusCode,
    this.data,
    this.message,
    this.authRequired = false,
    this.blocked = false,
  });
}

class PatrolDatabaseSnapshot {
  final List<ResidentVehicle> vehicles;
  final List<IllegalVehicle> illegalVehicles;
  final List<VisitorVehicle> visitors;
  final List<ComplaintRecord> complaints;
  final List<GuardAccount>? guards;

  const PatrolDatabaseSnapshot({
    required this.vehicles,
    required this.illegalVehicles,
    required this.visitors,
    required this.complaints,
    this.guards,
  });
}

class PlateOcrResponse {
  final bool success;
  final String plate;
  final String last4;
  final String rawText;
  final String message;

  const PlateOcrResponse({
    required this.success,
    this.plate = '',
    this.last4 = '',
    this.rawText = '',
    this.message = '',
  });
}

class PatrolApiService {
  static const String _clientHeader = 'sangri-standalone-v1';
  static const Duration _timeout = Duration(seconds: 7);

  String baseUrl;
  String authToken;

  PatrolApiService({this.baseUrl = '', this.authToken = ''});

  static bool isPrivateLanHost(String host) {
    final h = host.trim().toLowerCase();
    if (h == 'localhost' || h == '127.0.0.1' || h == '::1') return true;
    if (RegExp(r'^10\.\d{1,3}\.\d{1,3}\.\d{1,3}$').hasMatch(h)) return true;
    if (RegExp(r'^192\.168\.\d{1,3}\.\d{1,3}$').hasMatch(h)) return true;
    final m172 = RegExp(r'^172\.(\d{1,3})\.\d{1,3}\.\d{1,3}$').firstMatch(h);
    if (m172 != null) {
      final second = int.tryParse(m172.group(1) ?? '') ?? 0;
      if (second >= 16 && second <= 31) return true;
    }
    return false;
  }

  static String normalizeServerUrl(String rawInput) {
    if (rawInput.trim().isEmpty) return '';
    var url = rawInput
        .replaceAll(RegExp(r'[\u200B-\u200D\uFEFF]'), '')
        .replaceAll('[.]', '.')
        .replaceAll('(.)', '.')
        .replaceAll(RegExp(r'[·•ㆍ]'), '.')
        .replaceAll(RegExp(r'\s*\.\s*'), '.')
        .replaceFirst(RegExp(r'^hxxps://', caseSensitive: false), 'https://')
        .replaceFirst(RegExp(r'^hxxp://', caseSensitive: false), 'http://')
        .trim();

    final urlMatch = RegExp(
      r'(?:https?://)?[a-z0-9-]+(?:\.[a-z0-9-]+)+(?::\d{2,5})?(?:/[^\s]*)?',
      caseSensitive: false,
    ).firstMatch(url);

    if (urlMatch != null) {
      url = urlMatch.group(0)!;
    } else {
      final slugMatch =
          RegExp(r'\b([a-z0-9]+(?:-[a-z0-9]+){1,})\b', caseSensitive: false)
              .firstMatch(url);
      if (slugMatch != null) {
        url = 'https://${slugMatch.group(1)!.toLowerCase()}.trycloudflare.com';
      }
    }

    url = url.replaceAll(RegExp(r'/+$'), '');
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      final rawHost = url.split('/').first.split(':').first.toLowerCase();
      final isIp = RegExp(r'^(\d{1,3}\.){3}\d{1,3}$').hasMatch(rawHost);
      final useHttp = isPrivateLanHost(rawHost) || isIp;
      url = '${useHttp ? 'http://' : 'https://'}$url';
    }

    final parsed = Uri.tryParse(url);
    if (parsed != null && parsed.hasAuthority) {
      final hasPort = parsed.hasPort;
      final isIp = RegExp(r'^(\d{1,3}\.){3}\d{1,3}$').hasMatch(parsed.host);
      if (parsed.scheme == 'http' &&
          !hasPort &&
          (isPrivateLanHost(parsed.host) || isIp)) {
        return 'http://${parsed.host}:5001';
      }
      final portPart = hasPort ? ':${parsed.port}' : '';
      return '${parsed.scheme}://${parsed.host}$portPart';
    }
    return url.replaceAll(RegExp(r'/mobile_guard_dark\.html.*$', caseSensitive: false), '').replaceAll(RegExp(r'/+$'), '');
  }

  Map<String, String> _headers({bool jsonBody = false}) {
    final headers = <String, String>{
      'X-Patrol-App': _clientHeader,
      'Accept': 'application/json',
    };
    if (jsonBody) {
      headers['Content-Type'] = 'application/json';
    }
    if (authToken.isNotEmpty) {
      headers['X-Patrol-Token'] = authToken;
      headers['Authorization'] = 'Bearer $authToken';
    }
    return headers;
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final normalized = normalizeServerUrl(baseUrl);
    final cleanPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$normalized$cleanPath');
    if (query != null && query.isNotEmpty) {
      return uri.replace(queryParameters: query);
    }
    return uri;
  }

  Map<String, dynamic>? _decodeJsonMap(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  /// 5) GET /api/database/check (with /api/database fallback)
  Future<ApiResponse<bool>> checkDatabase({String? overrideBaseUrl}) async {
    final target = normalizeServerUrl(overrideBaseUrl ?? baseUrl);
    if (target.isEmpty) {
      return const ApiResponse(
        ok: false,
        statusCode: 0,
        message: '관제 서버 주소를 먼저 설정해 주세요.',
      );
    }
    final checkPaths = ['/api/database/check', '/api/database'];
    int lastStatus = 0;
    String? lastMsg;

    for (final path in checkPaths) {
      try {
        final uri = Uri.parse('$target$path').replace(
          queryParameters: {'t': '${DateTime.now().millisecondsSinceEpoch}'},
        );
        final res = await http.get(uri, headers: _headers()).timeout(_timeout);
        lastStatus = res.statusCode;
        final json = _decodeJsonMap(res.body);
        if (res.statusCode == 200 && json != null) {
          if (path == '/api/database/check') {
            if (json['success'] != false && json['dbConnected'] != false) {
              return const ApiResponse(ok: true, statusCode: 200, data: true);
            }
          } else {
            return const ApiResponse(ok: true, statusCode: 200, data: true);
          }
        }
        lastMsg = json?['message']?.toString() ??
            'DB 서버 연결 확인 실패 (HTTP ${res.statusCode})';
      } catch (e) {
        lastMsg = '관제 서버($target) 연결 실패. Cloudflare 터널 또는 포트(5000·5001)를 확인하세요.';
      }
    }
    return ApiResponse(
      ok: false,
      statusCode: lastStatus,
      message: lastMsg ?? '관제 서버에 연결할 수 없습니다.',
    );
  }

  /// GET /api/auth/accounts
  Future<ApiResponse<List<GuardAccount>>> fetchGuardAccounts() async {
    try {
      final uri = _uri('/api/auth/accounts', {
        't': '${DateTime.now().millisecondsSinceEpoch}',
      });
      final res = await http.get(uri, headers: _headers()).timeout(_timeout);
      final json = _decodeJsonMap(res.body);
      if (res.statusCode == 200 && json != null && json['dbConnected'] != false) {
        final root = json['accounts'] is Map<String, dynamic>
            ? json['accounts'] as Map<String, dynamic>
            : json;
        final rawGuards = root['guards'];
        if (rawGuards is List) {
          final guards = <GuardAccount>[];
          for (var i = 0; i < rawGuards.length; i++) {
            final item = rawGuards[i];
            if (item is Map<String, dynamic>) {
              guards.add(GuardAccount.fromJson(item, i));
            }
          }
          return ApiResponse(ok: true, statusCode: 200, data: guards);
        }
      }
      return ApiResponse(
        ok: false,
        statusCode: res.statusCode,
        message: json?['message']?.toString() ?? '순찰 계정 목록을 불러올 수 없습니다.',
      );
    } catch (e) {
      return ApiResponse(ok: false, statusCode: 0, message: '계정 목록 통신 오류: $e');
    }
  }

  /// 1) POST /api/patrol/login
  Future<ApiResponse<GuardSession>> login({
    required String id,
    required String name,
    required String pin,
  }) async {
    try {
      final res = await http
          .post(
            _uri('/api/patrol/login'),
            headers: _headers(jsonBody: true),
            body: jsonEncode({
              'id': id,
              'name': name,
              'pin': pin,
              'password': pin,
            }),
          )
          .timeout(_timeout);
      final json = _decodeJsonMap(res.body);
      if (res.statusCode == 200 && json != null && json['success'] == true) {
        final session = GuardSession.fromJson(json);
        authToken = session.token;
        return ApiResponse(ok: true, statusCode: 200, data: session);
      }
      return ApiResponse(
        ok: false,
        statusCode: res.statusCode,
        message: json?['message']?.toString() ?? '아이디 또는 비밀번호가 일치하지 않습니다.',
        blocked: json?['blocked'] == true,
      );
    } catch (e) {
      return ApiResponse(ok: false, statusCode: 0, message: '로그인 요청 실패: $e');
    }
  }

  /// 2) GET /api/patrol/session
  Future<ApiResponse<GuardSession>> verifySession() async {
    try {
      final res = await http
          .get(
            _uri('/api/patrol/session', {
              't': '${DateTime.now().millisecondsSinceEpoch}',
            }),
            headers: _headers(),
          )
          .timeout(_timeout);
      final json = _decodeJsonMap(res.body);
      if (res.statusCode == 200 &&
          json != null &&
          json['success'] == true &&
          json['authenticated'] == true) {
        final session = GuardSession.fromJson(json);
        if (session.token.isNotEmpty) {
          authToken = session.token;
        }
        return ApiResponse(
          ok: true,
          statusCode: 200,
          data: session.copyWith(
            token: session.token.isNotEmpty ? session.token : authToken,
          ),
        );
      }
      return ApiResponse(
        ok: false,
        statusCode: res.statusCode,
        message: json?['message']?.toString() ?? '세션이 만료되었습니다.',
        authRequired: res.statusCode == 401 || res.statusCode == 403,
        blocked: json?['blocked'] == true,
      );
    } catch (e) {
      return ApiResponse(ok: false, statusCode: 0, message: '세션 확인 오류: $e');
    }
  }

  /// 3) POST /api/patrol/logout
  Future<void> logout() async {
    if (baseUrl.isEmpty) return;
    try {
      await http
          .post(
            _uri('/api/patrol/logout'),
            headers: _headers(jsonBody: true),
            body: '{}',
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  /// 4) POST /api/auth/change-password
  Future<ApiResponse<String>> changePassword({
    required String id,
    required String name,
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      final res = await http
          .post(
            _uri('/api/auth/change-password'),
            headers: _headers(jsonBody: true),
            body: jsonEncode({
              'type': 'guard',
              'targetType': 'guard',
              'id': id,
              'name': name,
              'currentPassword': currentPassword,
              'newPassword': newPassword,
            }),
          )
          .timeout(_timeout);
      final json = _decodeJsonMap(res.body);
      if (res.statusCode == 200 && (json == null || json['success'] != false)) {
        final newTok = json?['token']?.toString() ?? '';
        if (newTok.isNotEmpty) authToken = newTok;
        return ApiResponse(
          ok: true,
          statusCode: 200,
          data: newTok,
          message: '비밀번호가 성공적으로 변경되었습니다.',
        );
      }
      return ApiResponse(
        ok: false,
        statusCode: res.statusCode,
        message: json?['message']?.toString() ?? '현재 비밀번호가 일치하지 않습니다.',
      );
    } catch (e) {
      return ApiResponse(ok: false, statusCode: 0, message: '비밀번호 변경 실패: $e');
    }
  }

  /// 5) GET /api/database
  Future<ApiResponse<PatrolDatabaseSnapshot>> fetchDatabase() async {
    final endpoints = ['/api/database', '/api/central-database'];
    for (final ep in endpoints) {
      try {
        final res = await http
            .get(
              _uri(ep, {'t': '${DateTime.now().millisecondsSinceEpoch}'}),
              headers: _headers(),
            )
            .timeout(_timeout);
        final json = _decodeJsonMap(res.body);
        if (res.statusCode == 401 || res.statusCode == 403) {
          return ApiResponse(
            ok: false,
            statusCode: res.statusCode,
            message: json?['message']?.toString() ?? '인증이 필요합니다.',
            authRequired: json?['authRequired'] == true || res.statusCode == 401,
            blocked: json?['blocked'] == true,
          );
        }
        if (res.statusCode != 200 || json == null) continue;

        final dbData = json['data'] is Map<String, dynamic>
            ? json['data'] as Map<String, dynamic>
            : json;

        final households = dbData['households'] is Map<String, dynamic>
            ? dbData['households'] as Map<String, dynamic>
            : <String, dynamic>{};

        final vehicles = <ResidentVehicle>[];
        if (dbData['vehicles'] is List) {
          final rawList = dbData['vehicles'] as List;
          for (var i = 0; i < rawList.length; i++) {
            final item = rawList[i];
            if (item is! Map<String, dynamic>) continue;
            final st = (item['status'] ?? '').toString();
            if (st == 'INACTIVE' || st == 'SCRAPPED' || st == 'DELETED') continue;
            if (item['category'] == 'NONE') continue;
            final veh = ResidentVehicle.fromRaw(item, households, i);
            if (veh.carNum.isEmpty ||
                veh.carNum == '-' ||
                veh.carNum == '차량없음' ||
                veh.carNum == '차량미보유' ||
                veh.carNum == '미등록') {
              continue;
            }
            vehicles.add(veh);
          }
        }

        final deletedIllegal = <String>{
          if (dbData['deletedIllegalKeys'] is List)
            for (final k in (dbData['deletedIllegalKeys'] as List))
              k.toString().replaceAll(RegExp(r'\s+'), ''),
        };

        final illegals = <IllegalVehicle>[];
        if (dbData['illegalVehicles'] is List) {
          final rawList = dbData['illegalVehicles'] as List;
          for (var i = 0; i < rawList.length; i++) {
            final item = rawList[i];
            if (item is! Map<String, dynamic>) continue;
            final ill = IllegalVehicle.fromJson(item, i);
            final cleanCar = ill.carNum.replaceAll(RegExp(r'\s+'), '');
            if (ill.carNum == '-' ||
                deletedIllegal.contains(ill.id) ||
                deletedIllegal.contains(cleanCar)) {
              continue;
            }
            illegals.add(ill);
          }
        }

        final deletedVisitors = <String>{
          if (dbData['deletedVisitorIds'] is List)
            for (final k in (dbData['deletedVisitorIds'] as List)) k.toString(),
        };

        final rawVisitors = dbData['visitors'] ?? dbData['visitorPasses'];
        final visitors = <VisitorVehicle>[];
        if (rawVisitors is List) {
          for (var i = 0; i < rawVisitors.length; i++) {
            final item = rawVisitors[i];
            if (item is! Map<String, dynamic>) continue;
            final vis = VisitorVehicle.fromJson(item, i);
            if (deletedVisitors.contains(vis.id)) continue;
            visitors.add(vis);
          }
        }

        final complaints = <ComplaintRecord>[];
        if (dbData['complaintRecords'] is List) {
          final rawList = dbData['complaintRecords'] as List;
          for (var i = 0; i < rawList.length; i++) {
            final item = rawList[i];
            if (item is! Map<String, dynamic>) continue;
            complaints.add(ComplaintRecord.fromJson(item, i));
          }
        }

        List<GuardAccount>? guards;
        final cfg = dbData['patrolConfig'];
        if (cfg is Map<String, dynamic> && cfg['guards'] is List) {
          guards = [
            for (var i = 0; i < (cfg['guards'] as List).length; i++)
              if ((cfg['guards'] as List)[i] is Map<String, dynamic>)
                GuardAccount.fromJson(
                  (cfg['guards'] as List)[i] as Map<String, dynamic>,
                  i,
                ),
          ];
        }

        return ApiResponse(
          ok: true,
          statusCode: 200,
          data: PatrolDatabaseSnapshot(
            vehicles: vehicles,
            illegalVehicles: illegals,
            visitors: visitors,
            complaints: complaints,
            guards: guards,
          ),
        );
      } catch (_) {}
    }
    return const ApiResponse(
      ok: false,
      statusCode: 0,
      message: '관제 DB 서버와 연결할 수 없습니다.',
    );
  }

  /// 6) POST /api/patrol/enforce
  Future<ApiResponse<List<IllegalVehicle>?>> enforceIllegal({
    required String carNum,
    required String type,
    required String location,
    required String memo,
    required String phone,
    required String inspector,
  }) async {
    final nowTs = DateTime.now().millisecondsSinceEpoch;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final payload = <String, dynamic>{
      'id': 'BLK-$nowTs',
      'carNum': carNum,
      'type': type,
      'reason': type,
      'location': location,
      'memo': memo.isEmpty ? '[안드로이드 순찰앱] $type' : memo,
      'phone': phone.isEmpty ? '-' : phone,
      'inspector': inspector,
      'firstDate': today,
      'count': 1,
      'isBlocked': true,
      'updatedAt': nowTs,
    };
    try {
      final res = await http
          .post(
            _uri('/api/patrol/enforce'),
            headers: _headers(jsonBody: true),
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
      final json = _decodeJsonMap(res.body);
      if (res.statusCode == 200) {
        List<IllegalVehicle>? updated;
        if (json != null && json['illegalVehicles'] is List) {
          final list = json['illegalVehicles'] as List;
          updated = [
            for (var i = 0; i < list.length; i++)
              if (list[i] is Map<String, dynamic>)
                IllegalVehicle.fromJson(list[i] as Map<String, dynamic>, i),
          ];
        }
        return ApiResponse(ok: true, statusCode: 200, data: updated);
      }
      return ApiResponse(
        ok: false,
        statusCode: res.statusCode,
        message: json?['message']?.toString() ?? '불법주차 단속 등록 실패',
        authRequired: res.statusCode == 401,
        blocked: json?['blocked'] == true,
      );
    } catch (e) {
      return ApiResponse(ok: false, statusCode: 0, message: '서버 전송 오류: $e');
    }
  }

  /// 7) POST /api/patrol/visitor
  Future<ApiResponse<bool>> registerVisitor({
    required String dong,
    required String ho,
    required String carNum,
    required String name,
    required String phone,
    required String purpose,
    required String status,
    required String inspector,
  }) async {
    final now = DateTime.now();
    final nowTs = now.millisecondsSinceEpoch;
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    try {
      final res = await http
          .post(
            _uri('/api/patrol/visitor'),
            headers: _headers(jsonBody: true),
            body: jsonEncode({
              'id': 'VIS-$nowTs',
              'dong': dong,
              'ho': ho,
              'carNum': carNum,
              'name': name,
              'phone': phone.isEmpty ? '-' : phone,
              'purpose': purpose.isEmpty ? '현장 방문등록' : purpose,
              'status': status,
              'time': '$hh:$mm (예약대기)',
              'inspector': inspector,
              'updatedAt': nowTs,
            }),
          )
          .timeout(_timeout);
      final json = _decodeJsonMap(res.body);
      if (res.statusCode == 200) {
        return const ApiResponse(ok: true, statusCode: 200, data: true);
      }
      return ApiResponse(
        ok: false,
        statusCode: res.statusCode,
        message: json?['message']?.toString() ?? '방문차량 등록 실패',
        authRequired: res.statusCode == 401,
        blocked: json?['blocked'] == true,
      );
    } catch (e) {
      return ApiResponse(ok: false, statusCode: 0, message: '방문차량 전송 오류: $e');
    }
  }

  /// 8) POST /api/patrol/complaint-status
  Future<ApiResponse<ComplaintRecord?>> updateComplaintStatus({
    required String complaintId,
    required String status,
    required String guardId,
    required String guardName,
  }) async {
    final nowTs = DateTime.now().millisecondsSinceEpoch;
    try {
      final res = await http
          .post(
            _uri('/api/patrol/complaint-status'),
            headers: _headers(jsonBody: true),
            body: jsonEncode({
              'complaintId': complaintId,
              'id': complaintId,
              'status': status,
              'guardId': guardId,
              'guardName': guardName,
              'updatedAt': nowTs,
            }),
          )
          .timeout(_timeout);
      final json = _decodeJsonMap(res.body);
      if (res.statusCode == 200) {
        ComplaintRecord? rec;
        if (json != null && json['record'] is Map<String, dynamic>) {
          rec = ComplaintRecord.fromJson(json['record'] as Map<String, dynamic>);
        }
        return ApiResponse(ok: true, statusCode: 200, data: rec);
      }
      return ApiResponse(
        ok: false,
        statusCode: res.statusCode,
        message: json?['message']?.toString() ?? '민원 상태 변경 실패',
        authRequired: res.statusCode == 401,
        blocked: json?['blocked'] == true,
      );
    } catch (e) {
      return ApiResponse(ok: false, statusCode: 0, message: '민원 상태 전송 오류: $e');
    }
  }

  /// 9) POST /api/patrol/complaint-complete
  Future<ApiResponse<List<ComplaintRecord>?>> completeComplaint({
    required String complaintId,
    required String action,
    required String residentSignature,
    required String signedBy,
    required String processor,
    required String guardId,
  }) async {
    final nowTs = DateTime.now().millisecondsSinceEpoch;
    try {
      final res = await http
          .post(
            _uri('/api/patrol/complaint-complete'),
            headers: _headers(jsonBody: true),
            body: jsonEncode({
              'complaintId': complaintId,
              'id': complaintId,
              'action': action,
              'processor': processor,
              'guardId': guardId,
              'residentSignature': residentSignature,
              'signedBy': signedBy,
              'completedAt': nowTs,
              'updatedAt': nowTs,
            }),
          )
          .timeout(_timeout);
      final json = _decodeJsonMap(res.body);
      if (res.statusCode == 200 && (json == null || json['success'] != false)) {
        List<ComplaintRecord>? records;
        if (json != null && json['complaintRecords'] is List) {
          final list = json['complaintRecords'] as List;
          records = [
            for (var i = 0; i < list.length; i++)
              if (list[i] is Map<String, dynamic>)
                ComplaintRecord.fromJson(list[i] as Map<String, dynamic>, i),
          ];
        }
        return ApiResponse(ok: true, statusCode: 200, data: records);
      }
      return ApiResponse(
        ok: false,
        statusCode: res.statusCode,
        message: json?['message']?.toString() ?? '민원 완료 처리 실패',
        authRequired: res.statusCode == 401,
        blocked: json?['blocked'] == true,
      );
    } catch (e) {
      return ApiResponse(ok: false, statusCode: 0, message: '민원 완료 전송 오류: $e');
    }
  }

  /// 10) POST /api/patrol/ocr-plate (in-memory plate OCR, no server storage)
  Future<ApiResponse<PlateOcrResponse>> recognizePlateOcr({
    required String imageDataUrl,
  }) async {
    if (normalizeServerUrl(baseUrl).isEmpty) {
      return const ApiResponse(
        ok: false,
        statusCode: 0,
        message: '서버 주소 미설정',
      );
    }
    try {
      final res = await http
          .post(
            _uri('/api/patrol/ocr-plate'),
            headers: _headers(jsonBody: true),
            body: jsonEncode({'image': imageDataUrl}),
          )
          .timeout(const Duration(seconds: 5));
      final json = _decodeJsonMap(res.body);

      if (res.statusCode == 200 && json != null) {
        return ApiResponse(
          ok: true,
          statusCode: 200,
          data: PlateOcrResponse(
            success: json['success'] == true,
            plate: (json['plate'] ?? '').toString().trim(),
            last4: (json['last4'] ?? '').toString().trim(),
            rawText: (json['rawText'] ?? '').toString().trim(),
            message: (json['message'] ?? '').toString().trim(),
          ),
        );
      }

      if (res.statusCode == 401) {
        return ApiResponse(
          ok: false,
          statusCode: 401,
          authRequired: true,
          message: json?['message']?.toString() ?? '인증 세션이 만료되었습니다.',
        );
      }

      if (res.statusCode == 403) {
        return ApiResponse(
          ok: false,
          statusCode: 403,
          blocked: json?['blocked'] == true,
          message: json?['message']?.toString() ?? '접속이 차단되었거나 앱 헤더가 올바르지 않습니다.',
        );
      }

      return ApiResponse(
        ok: false,
        statusCode: res.statusCode,
        message: json?['message']?.toString() ??
            (res.statusCode == 503
                ? 'PC 관제 OCR 패키지 미설치(503)'
                : 'PC 번호판 판독 실패 (HTTP ${res.statusCode})'),
      );
    } catch (e) {
      return ApiResponse(
        ok: false,
        statusCode: 0,
        message: 'PC 번호판 판독 연결 실패: $e',
      );
    }
  }
}
