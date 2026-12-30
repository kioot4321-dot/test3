class GuardPermissions {
  final bool viewFullPhone;
  final bool makeCall;
  final bool registerRecords;
  final bool viewComplaints;

  const GuardPermissions({
    this.viewFullPhone = false,
    this.makeCall = false,
    this.registerRecords = true,
    this.viewComplaints = false,
  });

  factory GuardPermissions.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const GuardPermissions();
    return GuardPermissions(
      viewFullPhone: json['viewFullPhone'] == true,
      makeCall: json['makeCall'] == true,
      registerRecords:
          json.containsKey('registerRecords') ? json['registerRecords'] == true : true,
      viewComplaints: json['viewComplaints'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'viewFullPhone': viewFullPhone,
        'makeCall': makeCall,
        'registerRecords': registerRecords,
        'viewComplaints': viewComplaints,
      };
}

class GuardAccount {
  final String id;
  final String name;
  final String role;
  final String post;
  final bool blocked;
  final GuardPermissions permissions;

  const GuardAccount({
    required this.id,
    required this.name,
    required this.role,
    required this.post,
    required this.blocked,
    required this.permissions,
  });

  factory GuardAccount.fromJson(Map<String, dynamic> json, [int idx = 0]) {
    final name = (json['name'] ?? json['id'] ?? '순찰대원 ${idx + 1}').toString().trim();
    final id = (json['id'] ?? name).toString().trim();
    return GuardAccount(
      id: id.isEmpty ? 'guard_0${idx + 1}' : id,
      name: name,
      role: (json['role'] ?? '순찰대원').toString().trim(),
      post: (json['post'] ?? '1초소').toString().trim(),
      blocked: json['blocked'] == true,
      permissions: GuardPermissions.fromJson(
        json['permissions'] is Map<String, dynamic>
            ? json['permissions'] as Map<String, dynamic>
            : null,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'role': role,
        'post': post,
        'blocked': blocked,
        'permissions': permissions.toJson(),
      };
}

class GuardSession {
  final String id;
  final String name;
  final String role;
  final String post;
  final String token;
  final GuardPermissions permissions;

  const GuardSession({
    required this.id,
    required this.name,
    required this.role,
    required this.post,
    required this.token,
    required this.permissions,
  });

  GuardSession copyWith({
    String? id,
    String? name,
    String? role,
    String? post,
    String? token,
    GuardPermissions? permissions,
  }) {
    return GuardSession(
      id: id ?? this.id,
      name: name ?? this.name,
      role: role ?? this.role,
      post: post ?? this.post,
      token: token ?? this.token,
      permissions: permissions ?? this.permissions,
    );
  }

  factory GuardSession.fromJson(Map<String, dynamic> json) {
    final userObj = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : json;
    return GuardSession(
      id: (userObj['id'] ?? json['id'] ?? '').toString().trim(),
      name: (userObj['name'] ?? json['name'] ?? '').toString().trim(),
      role: (userObj['role'] ?? json['role'] ?? '순찰대원').toString().trim(),
      post: (userObj['post'] ?? json['post'] ?? '1초소').toString().trim(),
      token: (json['token'] ?? userObj['token'] ?? '').toString().trim(),
      permissions: GuardPermissions.fromJson(
        (userObj['permissions'] ?? json['permissions']) is Map<String, dynamic>
            ? (userObj['permissions'] ?? json['permissions']) as Map<String, dynamic>
            : null,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'role': role,
        'post': post,
        'token': token,
        'permissions': permissions.toJson(),
      };
}

class ResidentVehicle {
  final String id;
  final String dong;
  final String ho;
  final String name;
  final String category;
  final String model;
  final String carNum;
  final String mobile;
  final String emergencyPhone;

  const ResidentVehicle({
    required this.id,
    required this.dong,
    required this.ho,
    required this.name,
    required this.category,
    required this.model,
    required this.carNum,
    required this.mobile,
    required this.emergencyPhone,
  });

  factory ResidentVehicle.fromRaw(
    Map<String, dynamic> v,
    Map<String, dynamic> households,
    int idx,
  ) {
    final dong = (v['dong'] ?? '-').toString().trim();
    final ho = (v['ho'] ?? '-').toString().trim();
    final cleanDong = dong.replaceAll(RegExp(r'[^0-9]'), '');
    final cleanHo = ho.replaceAll(RegExp(r'[^0-9]'), '');
    final carNum =
        (v['carNum'] ?? v['carNumber'] ?? v['car_no'] ?? v['number'] ?? v['car_num'] ?? '')
            .toString()
            .trim();

    final candidates = <String>[
      for (final key in ['mobile', 'phone', 'rawPhone', 'emergencyPhone', 'contact', 'tel', 'hp'])
        if (v[key] != null &&
            v[key].toString().trim().isNotEmpty &&
            v[key].toString().trim() != '-' &&
            v[key].toString().trim() != '미등록')
          v[key].toString().trim(),
    ];

    String mobile = '';
    for (final p in candidates) {
      final digits = p.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.startsWith('01')) {
        mobile = p;
        break;
      }
    }
    if (mobile.isEmpty && candidates.isNotEmpty) {
      mobile = candidates.first;
    }

    String emergency = '';
    final mobileDigits = mobile.replaceAll(RegExp(r'[^0-9]'), '');
    for (final p in candidates) {
      final d = p.replaceAll(RegExp(r'[^0-9]'), '');
      if (d.isNotEmpty && d != mobileDigits) {
        emergency = p;
        break;
      }
    }

    final house = households['$dong-$ho'] ??
        households['$cleanDong-$cleanHo'] ??
        households['${dong}동-${ho}호'] ??
        households['${dong}_$ho'];

    if (house is Map<String, dynamic>) {
      final hPhone = (house['phone'] ?? '').toString().trim();
      final landlord = house['landlord'];
      final lPhone = landlord is Map<String, dynamic>
          ? (landlord['phone'] ?? '').toString().trim()
          : '';
      if (mobile.isEmpty) {
        if (hPhone.startsWith('010')) {
          mobile = hPhone;
        } else if (lPhone.startsWith('010')) {
          mobile = lPhone;
        }
      }
      if (emergency.isEmpty) {
        final curMobileDigits = mobile.replaceAll(RegExp(r'[^0-9]'), '');
        if (hPhone.isNotEmpty &&
            hPhone != '-' &&
            hPhone.replaceAll(RegExp(r'[^0-9]'), '') != curMobileDigits) {
          emergency = hPhone;
        } else if (lPhone.isNotEmpty &&
            lPhone != '-' &&
            lPhone.replaceAll(RegExp(r'[^0-9]'), '') != curMobileDigits) {
          emergency = lPhone;
        }
      }
    }

    if (mobile.isEmpty && emergency.isNotEmpty) {
      mobile = emergency;
      emergency = '';
    }

    final rawModel = (v['model'] ?? v['carModel'] ?? v['carType'] ?? '').toString().trim();
    final genericModels = {
      '',
      '일반 승용차',
      '승용차',
      '일반승용',
      'ICE_CAR',
      'EV_CAR',
      '-',
      '미등록',
      'undefined',
      'null'
    };
    final catRaw = (v['category'] ?? '').toString().toUpperCase();
    String resolvedModel = rawModel;
    if (genericModels.contains(rawModel)) {
      if (catRaw == 'EV_CAR' || catRaw == '전기승용' || catRaw == '전기차') {
        resolvedModel = '친환경 전기차';
      } else if (catRaw == 'TRUCK' || catRaw == '화물' || catRaw == '트럭') {
        resolvedModel = '화물/트럭';
      } else if (catRaw == 'TWO_WHEEL' || catRaw == '이륜차' || catRaw == 'ICE_MOTO') {
        resolvedModel = '이륜차 (오토바이)';
      } else if (catRaw == 'EV_MOTO') {
        resolvedModel = '전기오토바이';
      } else {
        resolvedModel = '일반 승용차';
      }
    }

    return ResidentVehicle(
      id: (v['id'] ?? 'veh_$idx').toString(),
      dong: dong,
      ho: ho,
      name: (v['name'] ?? v['ownerName'] ?? v['headName'] ?? (house is Map ? house['ownerName'] : null) ?? '-')
          .toString()
          .trim(),
      category: (v['category'] ?? '일반승용').toString(),
      model: resolvedModel,
      carNum: carNum,
      mobile: mobile.isEmpty ? '-' : formatPhoneNumber(mobile),
      emergencyPhone: emergency.isEmpty ? '-' : formatPhoneNumber(emergency),
    );
  }

  factory ResidentVehicle.fromJson(Map<String, dynamic> json) {
    return ResidentVehicle(
      id: (json['id'] ?? '').toString(),
      dong: (json['dong'] ?? '-').toString(),
      ho: (json['ho'] ?? '-').toString(),
      name: (json['name'] ?? '-').toString(),
      category: (json['category'] ?? '일반승용').toString(),
      model: (json['model'] ?? '일반 승용차').toString(),
      carNum: (json['carNum'] ?? '').toString(),
      mobile: (json['mobile'] ?? '-').toString(),
      emergencyPhone: (json['emergencyPhone'] ?? '-').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'dong': dong,
        'ho': ho,
        'name': name,
        'category': category,
        'model': model,
        'carNum': carNum,
        'mobile': mobile,
        'emergencyPhone': emergencyPhone,
      };
}

class IllegalVehicle {
  final String id;
  final String carNum;
  final String type;
  final String location;
  final String phone;
  final String memo;
  final int count;
  final String firstDate;
  final bool isBlocked;
  final int updatedAt;

  const IllegalVehicle({
    required this.id,
    required this.carNum,
    required this.type,
    required this.location,
    required this.phone,
    required this.memo,
    required this.count,
    required this.firstDate,
    required this.isBlocked,
    required this.updatedAt,
  });

  factory IllegalVehicle.fromJson(Map<String, dynamic> json, [int idx = 0]) {
    return IllegalVehicle(
      id: (json['id'] ?? 'ILL-$idx').toString(),
      carNum: (json['carNum'] ?? json['carNumber'] ?? '-').toString().trim(),
      type: (json['type'] ?? json['reason'] ?? '불법주차 위반').toString().trim(),
      location: (json['location'] ?? '단지 내').toString().trim(),
      phone: (json['phone'] ?? '-').toString().trim(),
      memo: (json['memo'] ?? '').toString().trim(),
      count: (json['count'] is num) ? (json['count'] as num).toInt() : 1,
      firstDate: (json['firstDate'] ?? json['date'] ?? '').toString(),
      isBlocked: json['isBlocked'] != false,
      updatedAt: (json['updatedAt'] is num) ? (json['updatedAt'] as num).toInt() : 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'carNum': carNum,
        'type': type,
        'reason': type,
        'location': location,
        'phone': phone,
        'memo': memo,
        'count': count,
        'firstDate': firstDate,
        'isBlocked': isBlocked,
        'updatedAt': updatedAt,
      };
}

class VisitorVehicle {
  final String id;
  final String dong;
  final String ho;
  final String carNum;
  final String name;
  final String phone;
  final String purpose;
  final String status; // PENDING | IN | OUT
  final String time;
  final int updatedAt;

  const VisitorVehicle({
    required this.id,
    required this.dong,
    required this.ho,
    required this.carNum,
    required this.name,
    required this.phone,
    required this.purpose,
    required this.status,
    required this.time,
    required this.updatedAt,
  });

  factory VisitorVehicle.fromJson(Map<String, dynamic> json, [int idx = 0]) {
    final rawStatus = (json['status'] ?? 'PENDING').toString();
    final status =
        (rawStatus == 'IN' || rawStatus == 'OUT' || rawStatus == 'PENDING')
            ? rawStatus
            : 'PENDING';
    return VisitorVehicle(
      id: (json['id'] ?? 'VIS-$idx').toString(),
      dong: (json['dong'] ?? '').toString().trim(),
      ho: (json['ho'] ?? '').toString().trim(),
      carNum: (json['carNum'] ?? '-').toString().trim(),
      name: (json['name'] ?? '방문객').toString().trim(),
      phone: (json['phone'] ?? '-').toString().trim(),
      purpose: (json['purpose'] ?? '방문예약').toString().trim(),
      status: status,
      time: (json['time'] ?? json['date'] ?? '').toString().trim(),
      updatedAt: (json['updatedAt'] is num) ? (json['updatedAt'] as num).toInt() : 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'dong': dong,
        'ho': ho,
        'carNum': carNum,
        'name': name,
        'phone': phone,
        'purpose': purpose,
        'status': status,
        'time': time,
        'updatedAt': updatedAt,
      };
}

class ComplaintRecord {
  final String id;
  final String dong;
  final String ho;
  final String callerName;
  final String phone;
  final String type;
  final String content;
  final String action;
  final String status; // 접수 | 처리중 | 완료
  final String handler;
  final String processor;
  final String createdAt;
  final String scheduledAt;
  final String residentSignature;
  final int updatedAt;

  const ComplaintRecord({
    required this.id,
    required this.dong,
    required this.ho,
    required this.callerName,
    required this.phone,
    required this.type,
    required this.content,
    required this.action,
    required this.status,
    required this.handler,
    required this.processor,
    required this.createdAt,
    required this.scheduledAt,
    required this.residentSignature,
    required this.updatedAt,
  });

  String get cleanContent =>
      content.replaceFirst(RegExp(r'^\[전화\s*자동접수\]\s*'), '').trim();

  String get formattedUnit {
    final d = dong.replaceAll(RegExp(r'동$'), '').trim();
    final h = ho.replaceAll(RegExp(r'호$'), '').trim();
    if (d.isEmpty || h.isEmpty || d == '-' || h == '-' || d == '미등록' || h == '미등록') {
      return '동/호 미등록';
    }
    return '${d}동 ${h}호';
  }

  ComplaintRecord copyWith({
    String? action,
    String? status,
    String? processor,
    String? residentSignature,
    int? updatedAt,
  }) {
    return ComplaintRecord(
      id: id,
      dong: dong,
      ho: ho,
      callerName: callerName,
      phone: phone,
      type: type,
      content: content,
      action: action ?? this.action,
      status: status ?? this.status,
      handler: handler,
      processor: processor ?? this.processor,
      createdAt: createdAt,
      scheduledAt: scheduledAt,
      residentSignature: residentSignature ?? this.residentSignature,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory ComplaintRecord.fromJson(Map<String, dynamic> json, [int idx = 0]) {
    final rawAction = (json['action'] ?? '').toString().trim();
    final effAction = rawAction == '-' ? '' : rawAction;
    final rawStatus = (json['status'] ?? '접수').toString();
    final isManualInProg = json['manualInProgress'] == true;
    final resolvedStatus = rawStatus == '완료'
        ? '완료'
        : (effAction.isNotEmpty || isManualInProg || rawStatus == '처리중')
            ? '처리중'
            : '접수';
    return ComplaintRecord(
      id: (json['id'] ?? 'CPL-$idx').toString().trim(),
      dong: (json['dong'] ?? '').toString().trim(),
      ho: (json['ho'] ?? '').toString().trim(),
      callerName: (json['callerName'] ?? '').toString().trim(),
      phone: (json['phone'] ?? '-').toString().trim(),
      type: (json['type'] ?? '기타').toString().trim(),
      content: (json['content'] ?? '').toString().trim(),
      action: rawAction,
      status: resolvedStatus,
      handler: (json['handler'] ?? '').toString().trim(),
      processor: (json['processor'] ?? '').toString().trim(),
      createdAt: (json['createdAt'] ?? '').toString(),
      scheduledAt: (json['scheduledAt'] ?? '').toString(),
      residentSignature: (json['residentSignature'] ?? '').toString(),
      updatedAt: (json['updatedAt'] is num) ? (json['updatedAt'] as num).toInt() : 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'dong': dong,
        'ho': ho,
        'callerName': callerName,
        'phone': phone,
        'type': type,
        'content': content,
        'action': action,
        'status': status,
        'handler': handler,
        'processor': processor,
        'createdAt': createdAt,
        'scheduledAt': scheduledAt,
        'residentSignature': residentSignature,
        'updatedAt': updatedAt,
      };
}

String formatPhoneNumber(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 11 && digits.startsWith('01')) {
    return '${digits.substring(0, 3)}-${digits.substring(3, 7)}-${digits.substring(7)}';
  }
  if (digits.length == 10) {
    if (digits.startsWith('02')) {
      return '${digits.substring(0, 2)}-${digits.substring(2, 6)}-${digits.substring(6)}';
    }
    return '${digits.substring(0, 3)}-${digits.substring(3, 6)}-${digits.substring(6)}';
  }
  if (digits.length == 9 && digits.startsWith('02')) {
    return '${digits.substring(0, 2)}-${digits.substring(2, 5)}-${digits.substring(5)}';
  }
  return raw.trim();
}

String maskPhoneLastTwoDigits(String phone) {
  final clean = phone.trim();
  if (clean.isEmpty || clean == '-' || clean == '미등록') return '-';
  final parts = clean.split('-');
  if (parts.length == 3 && parts[2].length >= 2) {
    final last = parts[2];
    return '${parts[0]}-${parts[1]}-${last.substring(0, last.length - 2)}**';
  }
  if (clean.length >= 4) {
    return '${clean.substring(0, clean.length - 2)}**';
  }
  return clean;
}

String formatPatrolPhone(String rawPhone, bool allowFullPhone) {
  final clean = rawPhone.trim();
  if (clean.isEmpty || clean == '-' || clean == '미등록') return '-';
  final formatted = formatPhoneNumber(clean);
  return allowFullPhone ? formatted : maskPhoneLastTwoDigits(formatted);
}

bool matchesLast4OrPlate(String carNum, String query) {
  final cleanCar = carNum.replaceAll(RegExp(r'\s+'), '').toUpperCase();
  final cleanTerm = query.replaceAll(RegExp(r'\s+'), '').toUpperCase();
  if (cleanCar.isEmpty || cleanTerm.isEmpty) return false;
  if (cleanCar == cleanTerm) return true;
  if (RegExp(r'^\d{4}$').hasMatch(cleanTerm)) {
    final digits = cleanCar.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length >= 4 && digits.substring(digits.length - 4) == cleanTerm;
  }
  return false;
}
