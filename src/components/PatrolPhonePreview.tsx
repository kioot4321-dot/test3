import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  AlertTriangle,
  Car,
  CheckCircle2,
  ClipboardCheck,
  Clock,
  Eraser,
  Eye,
  EyeOff,
  Flashlight,
  FlashlightOff,
  Lock,
  LogOut,
  Phone,
  Plus,
  RefreshCw,
  ScanLine,
  Search,
  Server,
  Settings,
  Shield,
  UserCheck,
  X,
} from 'lucide-react';
import {
  COMPLAINT_ACTION_PRESETS,
  ComplaintRecord,
  GuardAccount,
  GuardPermissions,
  GuardSession,
  IllegalVehicle,
  ResidentVehicle,
  SAMPLE_GUARDS,
  VIOLATION_TYPES,
  VisitorVehicle,
  formatPatrolPhone,
  matchesLast4OrPlate,
  normalizeServerUrl,
} from '../types/patrol';
import { SignaturePadCanvas } from './SignaturePadCanvas';

type AppStage = 'login' | 'main';
type PatrolTab = 'search' | 'illegal' | 'visitor' | 'complaint';

interface PatrolPhonePreviewProps {
  permissionsOverride: GuardPermissions;
  onPermissionsChange: (next: GuardPermissions) => void;
  onLastSignatureChange?: (sig: string) => void;
}

export const PatrolPhonePreview: React.FC<PatrolPhonePreviewProps> = ({
  permissionsOverride,
  onPermissionsChange,
  onLastSignatureChange,
}) => {
  const [stage, setStage] = useState<AppStage>('login');
  const [activeTab, setActiveTab] = useState<PatrolTab>('search');

  const [serverUrl, setServerUrl] = useState('http://192.168.0.10:5001');
  const [useRealServer, setUseRealServer] = useState(false);

  const [guards] = useState<GuardAccount[]>(SAMPLE_GUARDS);
  const [selectedGuardId, setSelectedGuardId] = useState<string>(SAMPLE_GUARDS[0].id);
  const [pinInput, setPinInput] = useState('1234');
  const [showPin, setShowPin] = useState(false);
  const [loginError, setLoginError] = useState('');

  const [session, setSession] = useState<GuardSession>({
    id: SAMPLE_GUARDS[0].id,
    name: SAMPLE_GUARDS[0].name,
    role: SAMPLE_GUARDS[0].role,
    post: SAMPLE_GUARDS[0].post,
    token: 'demo-patrol-token-8ab4f8',
    permissions: permissionsOverride,
  });

  const [dbConnected, setDbConnected] = useState(false);
  const [vehicles, setVehicles] = useState<ResidentVehicle[]>([]);
  const [illegals, setIllegals] = useState<IllegalVehicle[]>([]);
  const [visitors, setVisitors] = useState<VisitorVehicle[]>([]);
  const [complaints, setComplaints] = useState<ComplaintRecord[]>([]);

  const [kstClock, setKstClock] = useState('--:--:--');
  const [syncLabel, setSyncLabel] = useState('관제 DB 미연결 (데이터 없음)');
  const [toast, setToast] = useState<{ msg: string; kind: 'ok' | 'warn' | 'err' } | null>(null);

  // Search & numpad
  const [searchDigits, setSearchDigits] = useState('');
  const [numpadOpen, setNumpadOpen] = useState(false);
  const [lookupResult, setLookupResult] = useState<
    | { kind: 'illegal'; item: IllegalVehicle }
    | { kind: 'resident'; item: ResidentVehicle }
    | { kind: 'visitor'; item: VisitorVehicle }
    | { kind: 'none'; term: string }
    | null
  >(null);

  // Modals
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [settingsTab, setSettingsTab] = useState<'server' | 'password'>('server');
  const [settingsUrlDraft, setSettingsUrlDraft] = useState(serverUrl);
  const [settingsStatus, setSettingsStatus] = useState<string | null>(null);
  const [pwdCur, setPwdCur] = useState('');
  const [pwdNew, setPwdNew] = useState('');
  const [pwdConf, setPwdConf] = useState('');

  const [illegalModalOpen, setIllegalModalOpen] = useState(false);
  const [illCarNum, setIllCarNum] = useState('');
  const [illType, setIllType] = useState(VIOLATION_TYPES[0]);
  const [illLocation, setIllLocation] = useState('');
  const [illPhone, setIllPhone] = useState('');
  const [illMemo, setIllMemo] = useState('');

  // Plate scanner preview state
  const [scannerTarget, setScannerTarget] = useState<
    'search' | 'illegal-scan' | 'visitor' | null
  >(null);
  const [scannerTorchOn, setScannerTorchOn] = useState(false);
  const [lastScannedFullPlate, setLastScannedFullPlate] = useState('');

  const [visitorModalOpen, setVisitorModalOpen] = useState(false);
  const [visDong, setVisDong] = useState('');
  const [visHo, setVisHo] = useState('');
  const [visCarNum, setVisCarNum] = useState('');
  const [visName, setVisName] = useState('');
  const [visPhone, setVisPhone] = useState('');
  const [visPurpose, setVisPurpose] = useState('친척/지인 방문');

  // Complaints
  const [complaintFilter, setComplaintFilter] = useState<'all' | '접수' | '처리중'>('all');
  const [complaintSearch, setComplaintSearch] = useState('');
  const [completingComplaint, setCompletingComplaint] = useState<ComplaintRecord | null>(null);
  const [completeAction, setCompleteAction] = useState('');
  const [signedBy, setSignedBy] = useState('');
  const [hasSigStroke, setHasSigStroke] = useState(false);
  const [sigClearCount, setSigClearCount] = useState(0);
  const sigExportRef = useRef<(() => string) | null>(null);

  // Dialer modal
  const [dialerTarget, setDialerTarget] = useState<{
    rawPhone: string;
    name: string;
    detail: string;
  } | null>(null);

  useEffect(() => {
    setSession((prev) => ({ ...prev, permissions: permissionsOverride }));
    if (!permissionsOverride.viewComplaints && activeTab === 'complaint') {
      setActiveTab('search');
    }
  }, [permissionsOverride, activeTab]);

  useEffect(() => {
    const updateClock = () => {
      const now = new Date();
      setKstClock(
        now.toLocaleTimeString('ko-KR', {
          timeZone: 'Asia/Seoul',
          hour: '2-digit',
          minute: '2-digit',
          second: '2-digit',
          hour12: false,
        }),
      );
    };
    updateClock();
    const t = setInterval(updateClock, 1000);
    return () => clearInterval(t);
  }, []);

  const showToastMsg = (msg: string, kind: 'ok' | 'warn' | 'err' = 'ok') => {
    setToast({ msg, kind });
    setTimeout(() => setToast(null), 2600);
  };

  const perms = session.permissions;

  const openComplaints = useMemo(
    () => complaints.filter((c) => c.status === '접수' || c.status === '처리중'),
    [complaints],
  );

  const filteredComplaints = useMemo(() => {
    const q = complaintSearch.trim().toLowerCase();
    return openComplaints.filter((c) => {
      if (complaintFilter !== 'all' && c.status !== complaintFilter) return false;
      if (!q) return true;
      return (
        `${c.dong}동 ${c.ho}호`.toLowerCase().includes(q) ||
        c.callerName.toLowerCase().includes(q) ||
        c.content.toLowerCase().includes(q) ||
        c.type.toLowerCase().includes(q)
      );
    });
  }, [openComplaints, complaintFilter, complaintSearch]);

  const buildApiHeaders = (tok?: string): Record<string, string> => {
    const t = tok ?? session.token;
    const h: Record<string, string> = {
      'Content-Type': 'application/json',
      'X-Patrol-App': 'sangri-standalone-v1',
    };
    if (t) {
      h['X-Patrol-Token'] = t;
      h['Authorization'] = `Bearer ${t}`;
    }
    return h;
  };

  const handleLogin = async (e: React.FormEvent) => {
    e.preventDefault();
    const guard = guards.find((g) => g.id === selectedGuardId);
    if (!guard) return;
    if (!pinInput.trim()) {
      setLoginError('순찰 계정 비밀번호를 입력해 주세요.');
      return;
    }

    if (useRealServer && serverUrl) {
      try {
        const res = await fetch(`${normalizeServerUrl(serverUrl)}/api/patrol/login`, {
          method: 'POST',
          headers: buildApiHeaders(''),
          body: JSON.stringify({
            id: guard.id,
            name: guard.name,
            pin: pinInput.trim(),
            password: pinInput.trim(),
          }),
        });
        const data = await res.json();
        if (!res.ok || !data.success) {
          setLoginError(data.message || '로그인 실패: 비밀번호를 확인하세요.');
          return;
        }
        const nextPerms: GuardPermissions = {
          viewFullPhone: Boolean(data.permissions?.viewFullPhone),
          makeCall: Boolean(data.permissions?.makeCall),
          registerRecords: data.permissions?.registerRecords !== false,
          viewComplaints: Boolean(data.permissions?.viewComplaints),
        };
        setSession({
          id: data.id || guard.id,
          name: data.name || guard.name,
          role: data.role || guard.role,
          post: data.post || guard.post,
          token: data.token || '',
          permissions: nextPerms,
        });
        onPermissionsChange(nextPerms);
        setLoginError('');
        setStage('main');
        showToastMsg(`${data.name || guard.name} 근무를 시작합니다.`);
        return;
      } catch {
        setLoginError('실제 Flask 서버와 연결할 수 없습니다. 주소 또는 CORS/네트워크를 확인하세요.');
        return;
      }
    }

    setSession({
      id: guard.id,
      name: guard.name,
      role: guard.role,
      post: guard.post,
      token: 'demo-patrol-token-8ab4f8',
      permissions: guard.permissions,
    });
    onPermissionsChange(guard.permissions);
    setLoginError('');
    setStage('main');
    setActiveTab('search');
    showToastMsg(`${guard.name} 계정으로 로그인되었습니다.`);
  };

  const handleLogout = async () => {
    if (useRealServer && serverUrl) {
      fetch(`${normalizeServerUrl(serverUrl)}/api/patrol/logout`, {
        method: 'POST',
        headers: buildApiHeaders(),
        body: '{}',
      }).catch(() => {});
    }
    setStage('login');
    setActiveTab('search');
    setNumpadOpen(false);
    showToastMsg('로그아웃되었습니다.', 'warn');
  };

  const handleManualSync = async () => {
    if (useRealServer && serverUrl) {
      try {
        setSyncLabel('관제 서버 동기화 중...');
        const res = await fetch(`${normalizeServerUrl(serverUrl)}/api/database`, {
          headers: buildApiHeaders(),
        });
        if (res.ok) {
          const json = await res.json();
          const db = json.data || json;
          setVehicles(Array.isArray(db.vehicles) ? db.vehicles : []);
          setIllegals(Array.isArray(db.illegalVehicles) ? db.illegalVehicles : []);
          setVisitors(Array.isArray(db.visitors) ? db.visitors : []);
          setComplaints(Array.isArray(db.complaintRecords) ? db.complaintRecords : []);
          setDbConnected(true);
          setSyncLabel(`실서버 DB 연동 (${(db.vehicles || []).length}대)`);
          showToastMsg('Flask 관제 서버 데이터 동기화 완료');
          return;
        }
      } catch {
        setDbConnected(false);
        setSyncLabel('관제 DB 미연결 (서버 응답 없음)');
        showToastMsg('Flask DB 서버와 연결되지 않았습니다.', 'warn');
        return;
      }
    }
    setDbConnected(false);
    setSyncLabel('관제 DB 미연결 (데이터 없음)');
    showToastMsg('관제 DB 서버와 연결되어 있지 않습니다. 설정에서 서버 주소를 확인해 주세요.', 'warn');
  };

  const handleLookup = (override?: string) => {
    const term = (override ?? searchDigits).trim();
    if (!term) {
      showToastMsg('조회할 차량 뒷자리 4자리를 입력해 주세요.', 'warn');
      return;
    }
    if (/^\d+$/.test(term) && term.length !== 4) {
      showToastMsg(`4자리를 모두 입력해 주세요. (현재 ${term.length}자리)`, 'warn');
      return;
    }
    if (!override) {
      setLastScannedFullPlate('');
    }
    setNumpadOpen(false);
    setSearchDigits('');

    const ill = illegals.find((v) => matchesLast4OrPlate(v.carNum, term));
    if (ill) {
      setLookupResult({ kind: 'illegal', item: ill });
      return;
    }
    const resVeh = vehicles.find((v) => matchesLast4OrPlate(v.carNum, term));
    if (resVeh) {
      setLookupResult({ kind: 'resident', item: resVeh });
      return;
    }
    const vis = visitors.find((v) => matchesLast4OrPlate(v.carNum, term));
    if (vis) {
      setLookupResult({ kind: 'visitor', item: vis });
      return;
    }
    setLookupResult({ kind: 'none', term });
  };

  const handleSaveServerSettings = async (e: React.FormEvent) => {
    e.preventDefault();
    const norm = normalizeServerUrl(settingsUrlDraft);
    if (!norm) {
      setSettingsStatus('유효한 서버 주소를 입력해 주세요.');
      return;
    }
    setServerUrl(norm);
    setSettingsUrlDraft(norm);

    if (useRealServer) {
      setSettingsStatus(`${norm}/api/database/check 연결 테스트 중...`);
      const candidates = [`${norm}/api/database/check`, `${norm}/api/database`];
      let lastStatus = 0;
      for (const testUrl of candidates) {
        try {
          const res = await fetch(testUrl, { cache: 'no-store' });
          lastStatus = res.status;
          if (res.ok) {
            setDbConnected(true);
            setSyncLabel(`실서버 DB 연결됨 (${norm})`);
            setSettingsStatus(`관제 서버 연결 성공! (${norm})`);
            showToastMsg('Flask 서버 연결 확인 완료');
            return;
          }
        } catch {
          // try next fallback endpoint
        }
      }
      setDbConnected(false);
      setVehicles([]);
      setIllegals([]);
      setVisitors([]);
      setComplaints([]);
      setSyncLabel('관제 DB 미연결 (데이터 없음)');
      setSettingsStatus(
        lastStatus
          ? `서버 응답 오류 (HTTP ${lastStatus}) · 주소 또는 포트(5000·5001)를 확인하세요.`
          : '브라우저 프리뷰에서는 로컬 내부 IP(HTTP) CORS/혼합콘텐츠가 차단될 수 있습니다. 실제 Android APK에서는 usesCleartextTraffic="true"로 직접 접속됩니다.',
      );
      return;
    }
    setSettingsStatus(`자동 변환 및 저장 완료: ${norm}`);
    showToastMsg('서버 주소가 저장되었습니다.');
  };

  const handlePasswordChange = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!pwdCur.trim() || pwdNew.trim().length < 4) {
      setSettingsStatus('새 비밀번호는 4자리 이상 입력해 주세요.');
      return;
    }
    if (pwdNew.trim() !== pwdConf.trim()) {
      setSettingsStatus('새 비밀번호 확인이 일치하지 않습니다.');
      return;
    }
    if (useRealServer && serverUrl) {
      try {
        const res = await fetch(`${normalizeServerUrl(serverUrl)}/api/auth/change-password`, {
          method: 'POST',
          headers: buildApiHeaders(),
          body: JSON.stringify({
            type: 'guard',
            targetType: 'guard',
            id: session.id,
            name: session.name,
            currentPassword: pwdCur.trim(),
            newPassword: pwdNew.trim(),
          }),
        });
        const data = await res.json().catch(() => ({}));
        if (!res.ok || data.success === false) {
          setSettingsStatus(data.message || '현재 비밀번호가 일치하지 않습니다.');
          return;
        }
      } catch {
        setSettingsStatus('서버 통신 실패');
        return;
      }
    }
    setPwdCur('');
    setPwdNew('');
    setPwdConf('');
    setSettingsStatus('비밀번호 변경이 저장되었습니다.');
    showToastMsg('비밀번호가 변경되었습니다.');
  };

  const completeSimulatedScan = (fullPlate: string) => {
    const digits = fullPlate.replace(/[^0-9]/g, '');
    const last4 = digits.slice(-4);
    const target = scannerTarget;
    setScannerTarget(null);

    if (target === 'search') {
      setLastScannedFullPlate(fullPlate);
      setSearchDigits(last4);
      showToastMsg(`ML Kit 인식: ${fullPlate} → ${last4} 즉시 조회`);
      handleLookup(last4);
    } else if (target === 'illegal-scan') {
      setIllCarNum(fullPlate);
      showToastMsg(`번호판 [${fullPlate}] 인식 자동 입력 완료`);
    } else if (target === 'visitor') {
      setVisCarNum(fullPlate);
      showToastMsg(`방문 차량번호 [${fullPlate}] 자동 입력 완료`);
    }
  };

  const handleAddIllegal = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!perms.registerRecords) {
      showToastMsg('단속 등록 권한이 제한되어 있습니다.', 'warn');
      return;
    }
    if (!illCarNum.trim() || !illLocation.trim()) {
      showToastMsg('차량번호와 적발 위치를 입력해 주세요.', 'warn');
      return;
    }
    const nextItem: IllegalVehicle = {
      id: `BLK-${Date.now()}`,
      carNum: illCarNum.trim(),
      type: illType,
      location: illLocation.trim(),
      phone: illPhone.trim() || '-',
      memo: illMemo.trim() || `[안드로이드 순찰앱] ${illType}`,
      count: 1,
      firstDate: new Date().toISOString().slice(0, 10),
    };
    if (useRealServer && serverUrl) {
      fetch(`${normalizeServerUrl(serverUrl)}/api/patrol/enforce`, {
        method: 'POST',
        headers: buildApiHeaders(),
        body: JSON.stringify({
          ...nextItem,
          inspector: session.name,
        }),
      }).catch(() => {});
    }
    setIllegals((prev) => [nextItem, ...prev]);
    setIllCarNum('');
    setIllLocation('');
    setIllPhone('');
    setIllMemo('');
    setIllegalModalOpen(false);
    showToastMsg(`불법차량 [${nextItem.carNum}] 단속 등록 완료`);
  };

  const handleAddVisitor = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!perms.registerRecords) {
      showToastMsg('방문차량 등록 권한이 제한되어 있습니다.', 'warn');
      return;
    }
    if (!visDong.trim() || !visHo.trim() || !visCarNum.trim() || !visName.trim()) {
      showToastMsg('동, 호, 차량번호, 방문자 성명을 모두 입력해 주세요.', 'warn');
      return;
    }
    const nextItem: VisitorVehicle = {
      id: `VIS-${Date.now()}`,
      dong: visDong.trim(),
      ho: visHo.trim(),
      carNum: visCarNum.trim(),
      name: visName.trim(),
      phone: visPhone.trim() || '-',
      purpose: visPurpose.trim() || '현장 방문등록',
      status: 'PENDING',
      time: `${kstClock.slice(0, 5)} (예약대기)`,
    };
    if (useRealServer && serverUrl) {
      fetch(`${normalizeServerUrl(serverUrl)}/api/patrol/visitor`, {
        method: 'POST',
        headers: buildApiHeaders(),
        body: JSON.stringify({ ...nextItem, inspector: session.name }),
      }).catch(() => {});
    }
    setVisitors((prev) => [nextItem, ...prev]);
    setVisDong('');
    setVisHo('');
    setVisCarNum('');
    setVisName('');
    setVisPhone('');
    setVisPurpose('친척/지인 방문');
    setVisitorModalOpen(false);
    showToastMsg(`방문차량 [${nextItem.carNum}] 등록 완료`);
  };

  const handleMarkComplaintInProgress = (item: ComplaintRecord) => {
    if (useRealServer && serverUrl) {
      fetch(`${normalizeServerUrl(serverUrl)}/api/patrol/complaint-status`, {
        method: 'POST',
        headers: buildApiHeaders(),
        body: JSON.stringify({
          complaintId: item.id,
          id: item.id,
          status: '처리중',
          guardId: session.id,
          guardName: session.name,
        }),
      }).catch(() => {});
    }
    setComplaints((prev) =>
      prev.map((c) => (c.id === item.id ? { ...c, status: '처리중' } : c)),
    );
    showToastMsg(`[${item.dong}동 ${item.ho}호] 처리중 상태로 전환`);
  };

  const handleCompleteComplaint = () => {
    if (!completingComplaint) return;
    if (!completeAction.trim()) {
      showToastMsg('조치사항을 입력해 주세요.', 'warn');
      return;
    }
    const pngBase64 = sigExportRef.current ? sigExportRef.current() : '';
    if (pngBase64 && onLastSignatureChange) {
      onLastSignatureChange(pngBase64);
    }
    if (useRealServer && serverUrl) {
      fetch(`${normalizeServerUrl(serverUrl)}/api/patrol/complaint-complete`, {
        method: 'POST',
        headers: buildApiHeaders(),
        body: JSON.stringify({
          complaintId: completingComplaint.id,
          id: completingComplaint.id,
          action: completeAction.trim(),
          residentSignature: pngBase64,
          signedBy: signedBy.trim(),
          processor: session.name,
        }),
      }).catch(() => {});
    }
    setComplaints((prev) =>
      prev.map((c) =>
        c.id === completingComplaint.id
          ? {
              ...c,
              status: '완료',
              action: completeAction.trim(),
              residentSignature: pngBase64 || undefined,
              signedBy: signedBy.trim() || undefined,
            }
          : c,
      ),
    );
    setCompletingComplaint(null);
    setCompleteAction('');
    setSignedBy('');
    setHasSigStroke(false);
    showToastMsg(
      pngBase64
        ? '입주민 전자서명(PNG) 포함 민원 처리 완료'
        : '서명 없이 민원 처리 완료',
    );
  };

  const openDialer = (rawPhone: string, name: string, detail: string) => {
    if (!perms.makeCall) {
      showToastMsg('현재 계정은 전화걸기 권한이 제한되어 있습니다.', 'warn');
      return;
    }
    setDialerTarget({ rawPhone, name, detail });
  };

  const permSummaryText = [
    perms.viewFullPhone ? '전체공개' : '마스킹',
    perms.makeCall ? '전화허용' : '전화제한',
    perms.registerRecords ? '등록허용' : '등록제한',
    perms.viewComplaints ? '민원허용' : '민원숨김',
  ].join(' · ');

  return (
    <div className="flex flex-col items-center">
      {/* Android Phone Shell matching mobile_guard_dark.html */}
      <div className="relative flex h-[780px] w-full max-w-[404px] flex-col overflow-hidden rounded-[38px] border-[8px] border-slate-800 bg-[#0a0f1d] shadow-2xl">
        {/* Android Status Bar */}
        <div className="flex shrink-0 items-center justify-between bg-[#0f172a] px-5 pt-2.5 pb-1 text-[11px] font-mono text-slate-400">
          <span>{kstClock.slice(0, 5)}</span>
          <span className="text-[10px] text-slate-500">Android Flutter · Dark</span>
        </div>

        {stage === 'login' ? (
          /* LOGIN SCREEN */
          <div className="patrol-scroll flex-1 overflow-y-auto bg-[#0f172a] px-4 py-4">
            <div className="flex flex-col items-center py-3 text-center">
              <div className="flex h-12 w-12 items-center justify-center rounded-2xl border border-[#8ab4f8]/40 bg-[#1a73e8] text-white">
                <Shield className="h-6 w-6" />
              </div>
              <h2 className="mt-2.5 text-lg font-extrabold tracking-tight text-white">
                상리주공 순찰 관제
              </h2>
              <p className="text-xs text-slate-400">스마트 현장 순찰단말기</p>
            </div>

            <form
              onSubmit={handleLogin}
              className="mt-2 space-y-3.5 rounded-3xl border border-slate-800 bg-slate-900 p-5"
            >
              <div className="flex items-center justify-between border-b border-slate-800 pb-2.5">
                <span className="text-xs font-bold text-[#8ab4f8]">근무자 보안 접속</span>
                <button
                  type="button"
                  onClick={() => {
                    setSettingsUrlDraft(serverUrl);
                    setSettingsStatus(null);
                    setSettingsOpen(true);
                  }}
                  className="flex min-h-[32px] items-center gap-1 rounded-lg border border-slate-700 bg-slate-800 px-2.5 text-[11px] font-semibold text-cyan-300 transition hover:bg-slate-700"
                >
                  <Settings className="h-3.5 w-3.5" />
                  <span>설정</span>
                </button>
              </div>

              <div className="rounded-xl border border-emerald-500/35 bg-emerald-950/40 px-3 py-2 text-[11px] font-semibold text-emerald-300">
                {useRealServer
                  ? `실서버 연결 모드 · ${serverUrl}`
                  : '테스트 DB 연결됨 · 계정 선택 후 비밀번호(1234)로 로그인'}
              </div>

              <div>
                <label className="mb-1.5 block text-[11px] font-bold text-[#bdc1c6]">
                  순찰 근무자 선택 *
                </label>
                <select
                  value={selectedGuardId}
                  onChange={(e) => setSelectedGuardId(e.target.value)}
                  className="w-full rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2.5 text-xs font-bold text-white focus:border-[#8ab4f8] focus:outline-none"
                >
                  {guards.map((g) => (
                    <option key={g.id} value={g.id}>
                      {g.name} ({g.post})
                    </option>
                  ))}
                </select>
              </div>

              <div>
                <div className="mb-1.5 flex items-center justify-between text-[11px]">
                  <label className="font-bold text-[#bdc1c6]">순찰앱 비밀번호 *</label>
                  <button
                    type="button"
                    onClick={() => setShowPin((v) => !v)}
                    className="flex items-center gap-1 font-semibold text-[#8ab4f8]"
                  >
                    {showPin ? <EyeOff className="h-3 w-3" /> : <Eye className="h-3 w-3" />}
                    <span>{showPin ? '숨김' : '표시'}</span>
                  </button>
                </div>
                <input
                  type={showPin ? 'text' : 'password'}
                  value={pinInput}
                  onChange={(e) => setPinInput(e.target.value)}
                  placeholder="순찰 계정 비밀번호 입력"
                  className="w-full rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2.5 font-mono text-xs font-bold tracking-widest text-white focus:border-[#8ab4f8] focus:outline-none"
                />
                {loginError && (
                  <p className="mt-2 rounded-xl border border-rose-500/40 bg-[#3c1e1e] px-3 py-2 text-[11px] font-semibold text-[#f28b82]">
                    {loginError}
                  </p>
                )}
              </div>

              <div className="flex items-center justify-center gap-1.5 rounded-xl border border-[#3c4043] bg-[#282a2d] py-2 font-mono text-xs font-bold text-[#8ab4f8]">
                <Clock className="h-3.5 w-3.5" />
                <span>현재 시각</span>
                <span className="text-emerald-400">{kstClock}</span>
                <span className="text-[10px] font-normal text-slate-400">(KST)</span>
              </div>

              <button
                type="submit"
                className="flex min-h-[46px] w-full items-center justify-center gap-2 rounded-2xl bg-[#1a73e8] text-sm font-extrabold text-white transition hover:bg-[#1b66c9] active:scale-[0.98]"
              >
                <span>순찰 및 관제 근무 시작</span>
              </button>

              <p className="truncate text-center font-mono text-[10px] text-slate-500">
                서버: {serverUrl}
              </p>
            </form>
          </div>
        ) : (
          /* MAIN PATROL SHELL */
          <>
            {/* Top Header */}
            <header className="shrink-0 border-b border-slate-800 bg-[#0f172a] px-3.5 pt-2 pb-2.5">
              <div className="flex items-center justify-between gap-2 rounded-2xl border border-slate-700/80 bg-slate-800/80 px-3 py-2">
                <div className="flex min-w-0 items-center gap-2.5">
                  <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[#1a73e8] text-white">
                    <Car className="h-4 w-4" />
                  </div>
                  <div className="min-w-0">
                    <h1 className="truncate text-sm font-extrabold text-white">
                      상리주공 순찰 관제
                    </h1>
                    <p className="truncate font-mono text-[11px] font-semibold text-[#8ab4f8]">
                      {session.name} · {kstClock}
                    </p>
                  </div>
                </div>
                <div className="flex shrink-0 items-center gap-1">
                  <button
                    type="button"
                    onClick={() => {
                      setSettingsUrlDraft(serverUrl);
                      setSettingsStatus(null);
                      setSettingsOpen(true);
                    }}
                    title="서버 및 비밀번호 설정"
                    className="flex h-9 w-9 items-center justify-center rounded-xl border border-slate-700 bg-slate-900 text-cyan-300 transition hover:bg-slate-700"
                  >
                    <Settings className="h-4 w-4" />
                  </button>
                  <button
                    type="button"
                    onClick={handleLogout}
                    title="로그아웃"
                    className="flex h-9 w-9 items-center justify-center rounded-xl border border-rose-500/30 bg-rose-950/70 text-[#f28b82] transition hover:bg-rose-900"
                  >
                    <LogOut className="h-4 w-4" />
                  </button>
                </div>
              </div>

              <div className="mt-2 flex items-center justify-between gap-2 px-1 text-[11px]">
                <span
                  className={`truncate font-semibold ${
                    dbConnected ? 'text-emerald-400' : 'text-rose-400'
                  }`}
                >
                  {syncLabel}
                </span>
                <button
                  type="button"
                  onClick={handleManualSync}
                  className="flex shrink-0 items-center gap-1 font-bold text-[#8ab4f8] transition hover:text-white"
                >
                  <RefreshCw className="h-3 w-3" />
                  <span>새로고침</span>
                </button>
              </div>
              <p className="mt-0.5 truncate px-1 text-[10px] text-slate-400">
                권한: {permSummaryText}
              </p>
            </header>

            {/* Main Scrollable Content */}
            <main className="patrol-scroll relative flex-1 overflow-y-auto bg-[#0a0f1d] p-3.5 pb-6">
              {activeTab === 'search' && (
                <div className="space-y-3.5">
                  <div className="rounded-3xl border border-slate-800 bg-[#0f172a] p-4">
                    <div className="flex items-center justify-between">
                      <span className="text-xs font-extrabold text-[#8ab4f8]">
                        차량 뒷자리 4자리 빠른 조회
                      </span>
                      <span className="text-[11px] text-slate-400">터치 시 자판 열림</span>
                    </div>
                    <p className="mt-1.5 text-[11px] leading-relaxed text-[#bdc1c6]">
                      {dbConnected ? (
                        <>
                          차량 뒷자리 4자리를 입력하거나 아래 카메라 스캔 버튼으로 즉시 조회하세요.
                        </>
                      ) : (
                        <>
                          현재 <span className="font-bold text-rose-400">관제 DB 미연결</span> 상태입니다. 우측 상단 설정에서 서버 주소를 입력해 연결하세요.
                        </>
                      )}
                    </p>
                    <div className="mt-3 flex gap-2">
                      <button
                        type="button"
                        onClick={() => {
                          setSearchDigits('');
                          setNumpadOpen(true);
                        }}
                        className="flex min-h-[50px] flex-1 items-center justify-center rounded-2xl border-2 border-[#8ab4f8] bg-[#282a2d] font-mono text-xl font-black tracking-[0.25em] text-white"
                      >
                        {searchDigits || (
                          <span className="font-sans text-sm font-bold tracking-normal text-slate-500">
                            뒷자리 4자리 터치
                          </span>
                        )}
                      </button>
                      <button
                        type="button"
                        onClick={() => handleLookup()}
                        className="flex min-h-[50px] items-center gap-1.5 rounded-2xl bg-[#1a73e8] px-4 text-xs font-extrabold text-white transition hover:bg-[#1b66c9]"
                      >
                        <Search className="h-4 w-4" />
                        <span>조회</span>
                      </button>
                    </div>
                    <button
                      type="button"
                      onClick={() => {
                        setNumpadOpen(false);
                        setScannerTarget('search');
                      }}
                      className="mt-2.5 flex min-h-[44px] w-full items-center justify-center gap-2 rounded-2xl border border-cyan-500/50 bg-[#1a2234] px-3 text-xs font-extrabold text-cyan-300 transition hover:bg-cyan-500/15"
                    >
                      <ScanLine className="h-4 w-4" />
                      <span>카메라 번호판 스캔 · 즉시 조회 (야간 플래시)</span>
                    </button>
                  </div>

                  {/* Quick Summary Card */}
                  <div className="space-y-3 rounded-3xl border border-[#3c4043] bg-[#1e1e1e] p-4">
                    <div>
                      <div className="mb-1.5 flex items-center justify-between text-xs">
                        <span className="font-extrabold text-[#f28b82]">불법수배 단속 내역</span>
                        <button
                          type="button"
                          onClick={() => setActiveTab('illegal')}
                          className="text-[11px] font-semibold text-[#8ab4f8] underline"
                        >
                          전체보기
                        </button>
                      </div>
                      <div className="space-y-1.5">
                        {illegals.length === 0 ? (
                          <div className="rounded-xl bg-[#282a2d] px-3 py-3 text-center text-[11px] text-slate-400">
                            {dbConnected
                              ? '등록된 불법·수배 차량이 없습니다.'
                              : '관제 DB 미연결 (연동 후 표시됩니다)'}
                          </div>
                        ) : (
                          illegals.slice(0, 2).map((item) => (
                            <button
                              key={item.id}
                              type="button"
                              onClick={() => setLookupResult({ kind: 'illegal', item })}
                              className="flex w-full items-center justify-between rounded-xl border border-[#f28b82]/30 bg-[#282a2d] px-3 py-2 text-left text-xs transition hover:border-[#f28b82]/60"
                            >
                              <span className="font-mono font-extrabold text-[#f28b82]">
                                {item.carNum}
                              </span>
                              <span className="truncate pl-2 text-[11px] text-slate-400">
                                {item.location}
                              </span>
                            </button>
                          ))
                        )}
                      </div>
                    </div>

                    <div>
                      <div className="mb-1.5 flex items-center justify-between text-xs">
                        <span className="font-extrabold text-[#fdd663]">방문차량 신청 내역</span>
                        <button
                          type="button"
                          onClick={() => setActiveTab('visitor')}
                          className="text-[11px] font-semibold text-[#8ab4f8] underline"
                        >
                          전체보기
                        </button>
                      </div>
                      <div className="space-y-1.5">
                        {visitors.length === 0 ? (
                          <div className="rounded-xl bg-[#282a2d] px-3 py-3 text-center text-[11px] text-slate-400">
                            {dbConnected
                              ? '등록된 방문차량 신청 내역이 없습니다.'
                              : '관제 DB 미연결 (연동 후 표시됩니다)'}
                          </div>
                        ) : (
                          visitors.slice(0, 2).map((item) => (
                            <button
                              key={item.id}
                              type="button"
                              onClick={() => setLookupResult({ kind: 'visitor', item })}
                              className="flex w-full items-center justify-between rounded-xl border border-[#fdd663]/30 bg-[#282a2d] px-3 py-2 text-left text-xs transition hover:border-[#fdd663]/60"
                            >
                              <span className="font-mono font-extrabold text-[#fdd663]">
                                {item.carNum}
                              </span>
                              <span className="text-[11px] text-slate-400">
                                {item.dong}동 {item.ho}호 · {item.name}
                              </span>
                            </button>
                          ))
                        )}
                      </div>
                    </div>
                  </div>
                </div>
              )}

              {activeTab === 'illegal' && (
                <div className="space-y-3 rounded-3xl border border-[#3c4043] bg-[#1e1e1e] p-4">
                  <div className="flex items-center justify-between border-b border-[#2d3139] pb-2.5">
                    <span className="text-xs font-extrabold text-[#f28b82]">
                      불법주차 단속 목록 ({illegals.length}대)
                    </span>
                    <button
                      type="button"
                      onClick={() => {
                        if (!perms.registerRecords) {
                          showToastMsg('단속 등록 권한이 제한되어 있습니다.', 'warn');
                          return;
                        }
                        setIllegalModalOpen(true);
                      }}
                      className={`flex min-h-[34px] items-center gap-1 rounded-xl px-3 text-[11px] font-extrabold transition ${
                        perms.registerRecords
                          ? 'bg-[#d93025] text-white hover:bg-[#b3261e]'
                          : 'cursor-not-allowed border border-slate-700 bg-slate-800 text-slate-500'
                      }`}
                    >
                      {perms.registerRecords ? (
                        <Plus className="h-3.5 w-3.5" />
                      ) : (
                        <Lock className="h-3 w-3" />
                      )}
                      <span>{perms.registerRecords ? '단속 등록' : '등록 제한'}</span>
                    </button>
                  </div>

                  <div className="space-y-2.5">
                    {illegals.length === 0 ? (
                      <div className="rounded-2xl bg-[#282a2d] py-8 text-center text-xs text-slate-400">
                        {dbConnected
                          ? '등록된 불법주차 단속 내역이 없습니다.'
                          : '관제 DB가 연결되어 있지 않습니다.'}
                      </div>
                    ) : (
                      illegals.map((item) => {
                        const hasPhone =
                          item.phone !== '-' && item.phone.replace(/[^0-9]/g, '').length >= 7;
                        const dispPhone = hasPhone
                          ? formatPatrolPhone(item.phone, perms.viewFullPhone)
                          : '';
                        return (
                          <div
                            key={item.id}
                            className="flex items-center justify-between gap-2 rounded-2xl border border-[#f28b82]/35 bg-[#282a2d] p-3"
                          >
                            <div className="min-w-0 space-y-0.5">
                              <div className="font-mono text-sm font-black text-[#f28b82]">
                                {item.carNum}
                              </div>
                              <p className="truncate text-[11px] font-semibold text-white">
                                {item.type} · {item.count}회
                              </p>
                              <p className="truncate text-[11px] text-slate-400">
                                {item.location}
                                {hasPhone ? ` · ${dispPhone}` : ''}
                              </p>
                            </div>
                            {hasPhone && (
                              <button
                                type="button"
                                onClick={() => openDialer(item.phone, '불법차주', item.carNum)}
                                className={`flex h-10 w-10 shrink-0 items-center justify-center rounded-xl transition ${
                                  perms.makeCall
                                    ? 'bg-emerald-600 text-white hover:bg-emerald-500'
                                    : 'cursor-not-allowed bg-slate-800 text-slate-500'
                                }`}
                              >
                                <Phone className="h-4 w-4" />
                              </button>
                            )}
                          </div>
                        );
                      })
                    )}
                  </div>
                </div>
              )}

              {activeTab === 'visitor' && (
                <div className="space-y-3 rounded-3xl border border-[#3c4043] bg-[#1e1e1e] p-4">
                  <div className="flex items-center justify-between border-b border-[#2d3139] pb-2.5">
                    <span className="text-xs font-extrabold text-[#fdd663]">
                      방문차량 목록 ({visitors.length}대)
                    </span>
                    <button
                      type="button"
                      onClick={() => {
                        if (!perms.registerRecords) {
                          showToastMsg('방문차량 등록 권한이 제한되어 있습니다.', 'warn');
                          return;
                        }
                        setVisitorModalOpen(true);
                      }}
                      className={`flex min-h-[34px] items-center gap-1 rounded-xl px-3 text-[11px] font-extrabold transition ${
                        perms.registerRecords
                          ? 'bg-[#fdd663] text-slate-950 hover:bg-[#fbc02d]'
                          : 'cursor-not-allowed border border-slate-700 bg-slate-800 text-slate-500'
                      }`}
                    >
                      {perms.registerRecords ? (
                        <Plus className="h-3.5 w-3.5" />
                      ) : (
                        <Lock className="h-3 w-3" />
                      )}
                      <span>{perms.registerRecords ? '방문 등록' : '등록 제한'}</span>
                    </button>
                  </div>

                  <div className="space-y-2.5">
                    {visitors.length === 0 ? (
                      <div className="rounded-2xl bg-[#282a2d] py-8 text-center text-xs text-slate-400">
                        {dbConnected
                          ? '등록된 방문예약 차량이 없습니다.'
                          : '관제 DB가 연결되어 있지 않습니다.'}
                      </div>
                    ) : (
                      visitors.map((item) => {
                        const hasPhone =
                          item.phone !== '-' && item.phone.replace(/[^0-9]/g, '').length >= 7;
                        const dispPhone = hasPhone
                          ? formatPatrolPhone(item.phone, perms.viewFullPhone)
                          : '';
                        const statusLabel =
                          item.status === 'IN'
                            ? '입차중'
                            : item.status === 'OUT'
                            ? '출차완료'
                            : '예약대기';
                        return (
                          <div
                            key={item.id}
                            className="flex items-center justify-between gap-2 rounded-2xl border border-[#fdd663]/35 bg-[#282a2d] p-3"
                          >
                            <div className="min-w-0 space-y-0.5">
                              <div className="font-mono text-sm font-black text-[#fdd663]">
                                {item.carNum}
                              </div>
                              <p className="truncate text-[11px] font-semibold text-white">
                                {item.dong}동 {item.ho}호 · {statusLabel}
                              </p>
                              <p className="truncate text-[11px] text-slate-400">
                                {item.name} · {item.purpose}
                                {hasPhone ? ` · ${dispPhone}` : ''}
                              </p>
                            </div>
                            {hasPhone && (
                              <button
                                type="button"
                                onClick={() => openDialer(item.phone, item.name, item.carNum)}
                                className={`flex h-10 w-10 shrink-0 items-center justify-center rounded-xl transition ${
                                  perms.makeCall
                                    ? 'bg-[#fdd663] text-slate-950 hover:bg-[#fbc02d]'
                                    : 'cursor-not-allowed bg-slate-800 text-slate-500'
                                }`}
                              >
                                <Phone className="h-4 w-4" />
                              </button>
                            )}
                          </div>
                        );
                      })
                    )}
                  </div>
                </div>
              )}

              {activeTab === 'complaint' && perms.viewComplaints && (
                <div className="space-y-3 rounded-3xl border border-[#3c4043] bg-[#1e1e1e] p-4">
                  <div className="flex items-center justify-between border-b border-[#2d3139] pb-2.5">
                    <span className="text-xs font-extrabold text-emerald-300">
                      세대민원 현장처리
                    </span>
                    <span className="font-mono text-[11px] font-bold text-emerald-400">
                      미완료 {openComplaints.length}건
                    </span>
                  </div>

                  {/* Segmented Filter */}
                  <div className="grid grid-cols-3 gap-1 rounded-xl border border-[#3c4043] bg-[#282a2d] p-1">
                    {(['all', '접수', '처리중'] as const).map((k) => (
                      <button
                        key={k}
                        type="button"
                        onClick={() => setComplaintFilter(k)}
                        className={`min-h-[34px] rounded-lg text-[11px] font-bold transition ${
                          complaintFilter === k
                            ? 'bg-emerald-600 text-white'
                            : 'text-[#bdc1c6] hover:text-white'
                        }`}
                      >
                        {k === 'all' ? '전체 미완료' : k}
                      </button>
                    ))}
                  </div>

                  <input
                    type="text"
                    value={complaintSearch}
                    onChange={(e) => setComplaintSearch(e.target.value)}
                    placeholder="동·호수, 민원인, 내용 검색..."
                    className="w-full rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 text-xs text-white placeholder:text-slate-500 focus:border-emerald-400 focus:outline-none"
                  />

                  {filteredComplaints.length === 0 ? (
                    <div className="py-8 text-center text-xs text-slate-400">
                      처리 대기 중인 미완료 민원이 없습니다.
                    </div>
                  ) : (
                    <div className="space-y-2.5">
                      {filteredComplaints.map((item) => {
                        const isInProg = item.status === '처리중';
                        const dispPhone = formatPatrolPhone(item.phone, perms.viewFullPhone);
                        return (
                          <div
                            key={item.id}
                            className="space-y-2 rounded-2xl border border-[#3c4043] bg-[#282a2d] p-3"
                          >
                            <div className="flex items-center justify-between gap-2 text-xs">
                              <span className="font-extrabold text-white">
                                {item.dong}동 {item.ho}호 · {item.status} · [{item.type}]
                              </span>
                              <span className="font-mono text-[10px] text-slate-400">
                                {item.createdAt.slice(11, 16)}
                              </span>
                            </div>
                            <p className="text-[11px] text-slate-400">
                              민원인: {item.callerName} · <span className="font-mono">{dispPhone}</span>
                            </p>
                            <p className="rounded-xl border border-[#3c4043] bg-[#1e1e1e] p-2.5 text-xs leading-relaxed text-slate-100">
                              {item.content}
                            </p>
                            <div className="flex gap-2">
                              {perms.makeCall && (
                                <button
                                  type="button"
                                  onClick={() =>
                                    openDialer(
                                      item.phone,
                                      `${item.dong}동 ${item.ho}호 민원인`,
                                      item.callerName,
                                    )
                                  }
                                  className="flex min-h-[40px] items-center gap-1 rounded-xl border border-emerald-500/40 bg-slate-800 px-3 text-xs font-bold text-emerald-300"
                                >
                                  <Phone className="h-3.5 w-3.5" />
                                  <span>통화</span>
                                </button>
                              )}
                              {!isInProg ? (
                                <button
                                  type="button"
                                  onClick={() => handleMarkComplaintInProgress(item)}
                                  className="min-h-[40px] flex-1 rounded-xl bg-amber-600 text-xs font-extrabold text-white transition hover:bg-amber-500"
                                >
                                  처리중 전환
                                </button>
                              ) : (
                                <button
                                  type="button"
                                  onClick={() => {
                                    setCompletingComplaint(item);
                                    setCompleteAction(item.action || '');
                                    setSignedBy('');
                                    setHasSigStroke(false);
                                    setSigClearCount((c) => c + 1);
                                  }}
                                  className="min-h-[40px] flex-1 rounded-xl bg-emerald-600 text-xs font-extrabold text-white transition hover:bg-emerald-500"
                                >
                                  조치입력 · 서명 완료
                                </button>
                              )}
                            </div>
                          </div>
                        );
                      })}
                    </div>
                  )}
                </div>
              )}
            </main>

            {/* Custom 3x4 Numpad Drawer */}
            {numpadOpen && (
              <div className="absolute inset-x-0 bottom-0 z-30 rounded-t-3xl border-t-2 border-[#1a73e8] bg-[#0f172a] p-4 shadow-2xl">
                <div className="mb-3 flex items-center justify-between border-b border-slate-800 pb-2">
                  <span className="text-xs font-extrabold text-white">
                    차량 뒷자리 4자리 숫자 입력
                  </span>
                  <button
                    type="button"
                    onClick={() => setNumpadOpen(false)}
                    className="rounded-lg border border-slate-700 bg-slate-800 px-2.5 py-1 text-[11px] font-bold text-slate-300"
                  >
                    닫기
                  </button>
                </div>
                <div className="grid grid-cols-3 gap-2">
                  {['1', '2', '3', '4', '5', '6', '7', '8', '9'].map((d) => (
                    <button
                      key={d}
                      type="button"
                      onClick={() => {
                        if (searchDigits.length < 4) setSearchDigits((p) => p + d);
                      }}
                      className="h-11 rounded-xl border border-slate-700 bg-slate-800 font-mono text-lg font-black text-white active:bg-[#1a73e8]"
                    >
                      {d}
                    </button>
                  ))}
                  <button
                    type="button"
                    onClick={() => setSearchDigits('')}
                    className="h-11 rounded-xl border border-rose-500/30 bg-[#3c1e1e] text-xs font-bold text-[#f28b82]"
                  >
                    전체삭제
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      if (searchDigits.length < 4) setSearchDigits((p) => p + '0');
                    }}
                    className="h-11 rounded-xl border border-slate-700 bg-slate-800 font-mono text-lg font-black text-white active:bg-[#1a73e8]"
                  >
                    0
                  </button>
                  <button
                    type="button"
                    onClick={() => setSearchDigits((p) => p.slice(0, -1))}
                    className="h-11 rounded-xl border border-amber-500/30 bg-[#38311a] text-xs font-bold text-[#fdd663]"
                  >
                    지우기
                  </button>
                </div>
                {searchDigits.length === 4 && (
                  <button
                    type="button"
                    onClick={() => handleLookup(searchDigits)}
                    className="mt-2.5 h-11 w-full rounded-xl bg-[#1a73e8] text-xs font-extrabold text-white"
                  >
                    [{searchDigits}] 즉시 조회
                  </button>
                )}
              </div>
            )}

            {/* Bottom Navigation Bar (3 or 4 tabs based on viewComplaints) */}
            <nav
              className={`grid shrink-0 border-t border-slate-800 bg-[#0f172a] px-2 py-2 ${
                perms.viewComplaints ? 'grid-cols-4' : 'grid-cols-3'
              }`}
            >
              <button
                type="button"
                onClick={() => {
                  setNumpadOpen(false);
                  setActiveTab('search');
                }}
                className={`flex min-h-[44px] flex-col items-center justify-center gap-0.5 text-[10px] font-bold transition ${
                  activeTab === 'search' ? 'text-[#8ab4f8]' : 'text-slate-400'
                }`}
              >
                <Search className="h-4 w-4" />
                <span>차량 조회</span>
              </button>
              <button
                type="button"
                onClick={() => {
                  setNumpadOpen(false);
                  setActiveTab('illegal');
                }}
                className={`flex min-h-[44px] flex-col items-center justify-center gap-0.5 text-[10px] font-bold transition ${
                  activeTab === 'illegal' ? 'text-[#f28b82]' : 'text-slate-400'
                }`}
              >
                <AlertTriangle className="h-4 w-4" />
                <span>불법주차 ({illegals.length})</span>
              </button>
              <button
                type="button"
                onClick={() => {
                  setNumpadOpen(false);
                  setActiveTab('visitor');
                }}
                className={`flex min-h-[44px] flex-col items-center justify-center gap-0.5 text-[10px] font-bold transition ${
                  activeTab === 'visitor' ? 'text-[#fdd663]' : 'text-slate-400'
                }`}
              >
                <UserCheck className="h-4 w-4" />
                <span>방문차량</span>
              </button>
              {perms.viewComplaints && (
                <button
                  type="button"
                  onClick={() => {
                    setNumpadOpen(false);
                    setActiveTab('complaint');
                  }}
                  className={`flex min-h-[44px] flex-col items-center justify-center gap-0.5 text-[10px] font-bold transition ${
                    activeTab === 'complaint' ? 'text-emerald-400' : 'text-slate-400'
                  }`}
                >
                  <ClipboardCheck className="h-4 w-4" />
                  <span>민원 처리 ({openComplaints.length})</span>
                </button>
              )}
            </nav>
          </>
        )}

        {/* Toast Banner inside phone */}
        {toast && (
          <div
            className={`pointer-events-none absolute right-3 bottom-16 left-3 z-50 rounded-xl px-3 py-2 text-center text-xs font-bold text-white shadow-xl ${
              toast.kind === 'ok'
                ? 'bg-emerald-600'
                : toast.kind === 'warn'
                ? 'bg-amber-600'
                : 'bg-rose-600'
            }`}
          >
            {toast.msg}
          </div>
        )}

        {/* Lookup Result Modal */}
        {lookupResult && (
          <div className="absolute inset-0 z-40 flex items-center justify-center bg-black/80 p-4 backdrop-blur-xs">
            <div className="w-full space-y-3 rounded-3xl border border-[#8ab4f8]/50 bg-[#1e1e1e] p-4 text-xs">
              <div className="flex items-center justify-between border-b border-[#2d3139] pb-2">
                <span className="text-sm font-extrabold text-white">
                  {lookupResult.kind === 'illegal'
                    ? '불법주차 / 수배 경고'
                    : lookupResult.kind === 'resident'
                    ? '입주민 등록 차량'
                    : lookupResult.kind === 'visitor'
                    ? '방문예약 차량'
                    : '미등록 / 외부 차량'}
                </span>
                <button
                  type="button"
                  onClick={() => setLookupResult(null)}
                  className="text-slate-400 hover:text-white"
                >
                  <X className="h-4 w-4" />
                </button>
              </div>

              {lookupResult.kind === 'resident' && (
                <div className="space-y-2.5">
                  <div className="rounded-2xl border border-[#8ab4f8]/40 bg-[#172b4d] p-3 text-center">
                    <div className="text-2xl font-black text-white">
                      {lookupResult.item.dong}동 {lookupResult.item.ho}호
                    </div>
                    <div className="mt-1 font-mono text-base font-extrabold text-[#8ab4f8]">
                      {lookupResult.item.carNum}
                    </div>
                    <div className="mt-0.5 text-[11px] text-emerald-300">
                      식별번호 {lookupResult.item.id} · {lookupResult.item.model}
                    </div>
                  </div>
                  <div className="flex items-center justify-between rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2.5">
                    <div>
                      <div className="text-[10px] text-slate-400">휴대폰 번호</div>
                      <div className="font-mono text-sm font-bold text-white">
                        {formatPatrolPhone(lookupResult.item.mobile, perms.viewFullPhone)}
                      </div>
                    </div>
                    <button
                      type="button"
                      onClick={() =>
                        openDialer(
                          lookupResult.item.mobile,
                          `${lookupResult.item.dong}동 ${lookupResult.item.ho}호`,
                          lookupResult.item.carNum,
                        )
                      }
                      className={`rounded-xl px-3 py-2 text-xs font-bold ${
                        perms.makeCall
                          ? 'bg-[#1a73e8] text-white'
                          : 'cursor-not-allowed bg-slate-800 text-slate-500'
                      }`}
                    >
                      통화
                    </button>
                  </div>
                </div>
              )}

              {lookupResult.kind === 'illegal' && (
                <div className="space-y-2.5 text-center">
                  <div className="rounded-2xl border border-[#f28b82]/40 bg-[#3c1e1e] p-3">
                    <div className="font-mono text-2xl font-black text-[#f28b82]">
                      {lookupResult.item.carNum}
                    </div>
                    <div className="mt-1 font-bold text-white">
                      {lookupResult.item.type} ({lookupResult.item.count}회)
                    </div>
                    <div className="mt-0.5 text-[11px] text-slate-300">
                      {lookupResult.item.location}
                    </div>
                  </div>
                </div>
              )}

              {lookupResult.kind === 'visitor' && (
                <div className="rounded-2xl border border-[#fdd663]/40 bg-[#38311a] p-3 text-center">
                  <div className="text-xl font-black text-white">
                    {lookupResult.item.dong}동 {lookupResult.item.ho}호 방문
                  </div>
                  <div className="mt-1 font-mono text-base font-bold text-[#fdd663]">
                    {lookupResult.item.carNum}
                  </div>
                  <div className="mt-1 text-[11px] text-slate-200">
                    {lookupResult.item.name} · {lookupResult.item.purpose}
                  </div>
                </div>
              )}

              {lookupResult.kind === 'none' && (
                <div className="space-y-2.5 text-center">
                  <p className="text-slate-300">
                    조회 번호 <span className="font-mono font-bold text-[#8ab4f8]">{lookupResult.term}</span>은
                    입주민 및 방문 대장에 없습니다.
                  </p>
                  {perms.registerRecords && (
                    <button
                      type="button"
                      onClick={() => {
                        setIllCarNum(lastScannedFullPlate || lookupResult.term);
                        setLookupResult(null);
                        setIllegalModalOpen(true);
                      }}
                      className="w-full rounded-xl bg-[#d93025] py-2.5 font-extrabold text-white"
                    >
                      불법주차 단속으로 즉시 등록
                    </button>
                  )}
                </div>
              )}

              <div className="grid grid-cols-3 gap-2">
                <button
                  type="button"
                  onClick={() => setLookupResult(null)}
                  className="rounded-xl border border-[#3c4043] bg-[#282a2d] py-2.5 font-bold text-slate-300"
                >
                  닫기
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setLookupResult(null);
                    setScannerTarget('search');
                  }}
                  className="col-span-2 flex items-center justify-center gap-1.5 rounded-xl bg-cyan-700 py-2.5 font-extrabold text-white hover:bg-cyan-600"
                >
                  <ScanLine className="h-4 w-4" />
                  <span>다른 차 스캔</span>
                </button>
              </div>
            </div>
          </div>
        )}

        {/* Settings & Password Modal */}
        {settingsOpen && (
          <div className="absolute inset-0 z-40 flex items-center justify-center bg-black/80 p-4 backdrop-blur-xs">
            <div className="w-full space-y-3 rounded-3xl border border-cyan-500/40 bg-[#1e1e1e] p-4 text-xs">
              <div className="flex items-center justify-between border-b border-[#2d3139] pb-2">
                <span className="flex items-center gap-1.5 text-sm font-extrabold text-cyan-300">
                  <Server className="h-4 w-4" />
                  <span>서버 주소 및 비밀번호 설정</span>
                </span>
                <button
                  type="button"
                  onClick={() => setSettingsOpen(false)}
                  className="text-slate-400 hover:text-white"
                >
                  <X className="h-4 w-4" />
                </button>
              </div>

              <div className="grid grid-cols-2 gap-1 rounded-xl border border-[#3c4043] bg-[#282a2d] p-1">
                <button
                  type="button"
                  onClick={() => {
                    setSettingsTab('server');
                    setSettingsStatus(null);
                  }}
                  className={`rounded-lg py-1.5 font-bold ${
                    settingsTab === 'server' ? 'bg-cyan-600 text-white' : 'text-slate-400'
                  }`}
                >
                  관제 서버 설정
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setSettingsTab('password');
                    setSettingsStatus(null);
                  }}
                  className={`rounded-lg py-1.5 font-bold ${
                    settingsTab === 'password' ? 'bg-cyan-600 text-white' : 'text-slate-400'
                  }`}
                >
                  비밀번호 변경
                </button>
              </div>

              {settingsTab === 'server' ? (
                <form onSubmit={handleSaveServerSettings} className="space-y-3">
                  <div>
                    <label className="mb-1 block font-bold text-[#bdc1c6]">
                      Flask 관제 서버 주소 (짧은 코드 · [.] · 내부 IP 자동 :5001)
                    </label>
                    <input
                      type="text"
                      value={settingsUrlDraft}
                      onChange={(e) => setSettingsUrlDraft(e.target.value)}
                      placeholder="예: happy-cat-123, xxx[.]trycloudflare[.]com, 192.168.0.10"
                      className="w-full rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 font-mono text-xs text-white focus:border-cyan-400 focus:outline-none"
                    />
                    {settingsUrlDraft.trim() && (
                      <div className="mt-1.5 rounded-lg border border-cyan-500/30 bg-[#14202b] px-2.5 py-1.5 font-mono text-[10.5px] text-cyan-300">
                        자동 변환: {normalizeServerUrl(settingsUrlDraft)}
                      </div>
                    )}
                  </div>
                  <label className="flex items-center justify-between rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2">
                    <span className="text-[11px] text-slate-300">
                      프리뷰에서 실제 Flask API 호출 시도
                    </span>
                    <input
                      type="checkbox"
                      checked={useRealServer}
                      onChange={(e) => setUseRealServer(e.target.checked)}
                      className="h-4 w-4 accent-cyan-500"
                    />
                  </label>
                  <button
                    type="submit"
                    className="w-full rounded-xl bg-cyan-600 py-2.5 font-extrabold text-white hover:bg-cyan-500"
                  >
                    서버 주소 저장 및 확인
                  </button>
                </form>
              ) : (
                <form onSubmit={handlePasswordChange} className="space-y-2.5">
                  <input
                    type="password"
                    value={pwdCur}
                    onChange={(e) => setPwdCur(e.target.value)}
                    placeholder="현재 비밀번호 *"
                    className="w-full rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 text-white"
                  />
                  <input
                    type="password"
                    value={pwdNew}
                    onChange={(e) => setPwdNew(e.target.value)}
                    placeholder="새 비밀번호 (4자리 이상) *"
                    className="w-full rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 text-white"
                  />
                  <input
                    type="password"
                    value={pwdConf}
                    onChange={(e) => setPwdConf(e.target.value)}
                    placeholder="새 비밀번호 확인 *"
                    className="w-full rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 text-white"
                  />
                  <button
                    type="submit"
                    className="w-full rounded-xl bg-amber-600 py-2.5 font-extrabold text-white hover:bg-amber-500"
                  >
                    비밀번호 변경 저장
                  </button>
                </form>
              )}

              {settingsStatus && (
                <p className="rounded-xl border border-slate-700 bg-slate-900 px-3 py-2 text-[11px] leading-relaxed text-cyan-200">
                  {settingsStatus}
                </p>
              )}
            </div>
          </div>
        )}

        {/* Illegal Vehicle Registration Modal */}
        {illegalModalOpen && (
          <div className="absolute inset-0 z-40 flex items-center justify-center bg-black/80 p-4 backdrop-blur-xs">
            <form
              onSubmit={handleAddIllegal}
              className="w-full space-y-2.5 rounded-3xl border border-[#f28b82]/50 bg-[#1e1e1e] p-4 text-xs"
            >
              <div className="flex items-center justify-between border-b border-[#2d3139] pb-2">
                <span className="text-sm font-extrabold text-[#f28b82]">
                  불법주차 즉시 단속 등록
                </span>
                <button
                  type="button"
                  onClick={() => setIllegalModalOpen(false)}
                  className="text-slate-400"
                >
                  <X className="h-4 w-4" />
                </button>
              </div>
              <div className="flex gap-2">
                <input
                  type="text"
                  value={illCarNum}
                  onChange={(e) => setIllCarNum(e.target.value)}
                  placeholder="위반 차량번호 * (예: 88구 7711)"
                  className="min-w-0 flex-1 rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 font-mono text-white"
                />
                <button
                  type="button"
                  onClick={() => setScannerTarget('illegal-scan')}
                  className="flex shrink-0 items-center gap-1 rounded-xl bg-cyan-700 px-3 py-2 font-extrabold text-white hover:bg-cyan-600"
                >
                  <ScanLine className="h-3.5 w-3.5" />
                  <span>스캔</span>
                </button>
              </div>
              <select
                value={illType}
                onChange={(e) => setIllType(e.target.value)}
                className="w-full rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 text-white"
              >
                {VIOLATION_TYPES.map((t) => (
                  <option key={t} value={t}>
                    {t}
                  </option>
                ))}
              </select>
              <input
                type="text"
                value={illLocation}
                onChange={(e) => setIllLocation(e.target.value)}
                placeholder="적발 위치 * (예: 101동 앞 소방라인)"
                className="w-full rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 text-white"
              />
              <input
                type="text"
                value={illPhone}
                onChange={(e) => setIllPhone(e.target.value)}
                placeholder="차주 연락처 (선택)"
                className="w-full rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 font-mono text-white"
              />
              <input
                type="text"
                value={illMemo}
                onChange={(e) => setIllMemo(e.target.value)}
                placeholder="현장 메모 (선택)"
                className="w-full rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 text-white"
              />
              <button
                type="submit"
                className="w-full rounded-xl bg-[#d93025] py-2.5 font-extrabold text-white hover:bg-[#b3261e]"
              >
                POST /api/patrol/enforce 전송
              </button>
            </form>
          </div>
        )}

        {/* Visitor Registration Modal */}
        {visitorModalOpen && (
          <div className="absolute inset-0 z-40 flex items-center justify-center bg-black/80 p-4 backdrop-blur-xs">
            <form
              onSubmit={handleAddVisitor}
              className="w-full space-y-2.5 rounded-3xl border border-[#fdd663]/50 bg-[#1e1e1e] p-4 text-xs"
            >
              <div className="flex items-center justify-between border-b border-[#2d3139] pb-2">
                <span className="text-sm font-extrabold text-[#fdd663]">방문차량 등록</span>
                <button
                  type="button"
                  onClick={() => setVisitorModalOpen(false)}
                  className="text-slate-400"
                >
                  <X className="h-4 w-4" />
                </button>
              </div>
              <div className="grid grid-cols-2 gap-2">
                <input
                  type="text"
                  value={visDong}
                  onChange={(e) => setVisDong(e.target.value)}
                  placeholder="방문 동 *"
                  className="rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 text-white"
                />
                <input
                  type="text"
                  value={visHo}
                  onChange={(e) => setVisHo(e.target.value)}
                  placeholder="방문 호 *"
                  className="rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 text-white"
                />
              </div>
              <div className="flex gap-2">
                <input
                  type="text"
                  value={visCarNum}
                  onChange={(e) => setVisCarNum(e.target.value)}
                  placeholder="방문 차량번호 *"
                  className="min-w-0 flex-1 rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 font-mono text-white"
                />
                <button
                  type="button"
                  onClick={() => setScannerTarget('visitor')}
                  className="flex shrink-0 items-center gap-1 rounded-xl bg-cyan-700 px-3 py-2 font-extrabold text-white hover:bg-cyan-600"
                >
                  <ScanLine className="h-3.5 w-3.5" />
                  <span>스캔</span>
                </button>
              </div>
              <div className="grid grid-cols-2 gap-2">
                <input
                  type="text"
                  value={visName}
                  onChange={(e) => setVisName(e.target.value)}
                  placeholder="방문자 성명 *"
                  className="rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 text-white"
                />
                <input
                  type="text"
                  value={visPhone}
                  onChange={(e) => setVisPhone(e.target.value)}
                  placeholder="연락처 (선택)"
                  className="rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 font-mono text-white"
                />
              </div>
              <input
                type="text"
                value={visPurpose}
                onChange={(e) => setVisPurpose(e.target.value)}
                placeholder="방문 목적"
                className="w-full rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 text-white"
              />
              <button
                type="submit"
                className="w-full rounded-xl bg-[#fdd663] py-2.5 font-extrabold text-slate-950 hover:bg-[#fbc02d]"
              >
                POST /api/patrol/visitor 전송
              </button>
            </form>
          </div>
        )}

        {/* Complaint Complete Bottom Sheet with Electronic Signature Pad */}
        {completingComplaint && (
          <div className="absolute inset-0 z-40 flex items-end bg-black/80 backdrop-blur-xs">
            <div className="patrol-scroll max-h-[88%] w-full space-y-3 overflow-y-auto rounded-t-3xl border-t-2 border-emerald-500/60 bg-[#1e1e1e] p-4 text-xs">
              <div className="flex items-center justify-between border-b border-[#2d3139] pb-2">
                <span className="text-sm font-extrabold text-emerald-300">
                  현장 민원 처리 완료 &amp; 서명
                </span>
                <button
                  type="button"
                  onClick={() => setCompletingComplaint(null)}
                  className="text-slate-400"
                >
                  <X className="h-4 w-4" />
                </button>
              </div>

              <div className="rounded-2xl border border-[#3c4043] bg-[#282a2d] p-2.5">
                <div className="font-bold text-white">
                  {completingComplaint.dong}동 {completingComplaint.ho}호 · [
                  {completingComplaint.type}]
                </div>
                <p className="mt-1 text-[11px] text-slate-300">
                  {completingComplaint.content}
                </p>
              </div>

              <div className="flex flex-wrap gap-1.5">
                {COMPLAINT_ACTION_PRESETS.map((preset) => (
                  <button
                    key={preset}
                    type="button"
                    onClick={() =>
                      setCompleteAction((cur) =>
                        cur.trim() ? (cur.includes(preset) ? cur : `${cur}, ${preset}`) : preset,
                      )
                    }
                    className="rounded-lg border border-[#3c4043] bg-[#282a2d] px-2.5 py-1 text-[11px] font-semibold text-slate-200 hover:border-emerald-500/50"
                  >
                    {preset}
                  </button>
                ))}
              </div>

              <textarea
                rows={2}
                value={completeAction}
                onChange={(e) => setCompleteAction(e.target.value)}
                placeholder="조치사항 입력 *"
                className="w-full resize-none rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 text-xs text-white focus:border-emerald-400 focus:outline-none"
              />

              <input
                type="text"
                value={signedBy}
                onChange={(e) => setSignedBy(e.target.value)}
                placeholder="서명자 성명 (선택)"
                className="w-full rounded-xl border border-[#3c4043] bg-[#282a2d] px-3 py-2 text-xs text-white focus:border-emerald-400 focus:outline-none"
              />

              <div className="space-y-1.5">
                <div className="flex items-center justify-between">
                  <span className="font-bold text-white">입주민 전자서명 (PNG Base64)</span>
                  <button
                    type="button"
                    onClick={() => setSigClearCount((c) => c + 1)}
                    className="flex items-center gap-1 rounded-lg border border-[#3c4043] bg-[#282a2d] px-2 py-1 text-[11px] font-semibold text-amber-300"
                  >
                    <Eraser className="h-3 w-3" />
                    <span>다시 쓰기</span>
                  </button>
                </div>
                <SignaturePadCanvas
                  hasStroke={hasSigStroke}
                  onHasStrokeChange={setHasSigStroke}
                  clearTrigger={sigClearCount}
                  exportRef={sigExportRef}
                />
              </div>

              <button
                type="button"
                onClick={handleCompleteComplaint}
                className={`flex min-h-[46px] w-full items-center justify-center gap-1.5 rounded-2xl text-xs font-extrabold transition ${
                  hasSigStroke
                    ? 'bg-emerald-400 text-slate-950'
                    : 'bg-emerald-600 text-white'
                }`}
              >
                <CheckCircle2 className="h-4 w-4" />
                <span>{hasSigStroke ? '서명 포함 · 처리 완료' : '서명 없이 처리 완료'}</span>
              </button>
            </div>
          </div>
        )}

        {/* OEM Dialer Confirm Modal */}
        {dialerTarget && (
          <div className="absolute inset-0 z-40 flex items-center justify-center bg-black/80 p-4 backdrop-blur-xs">
            <div className="w-full space-y-3 rounded-3xl border border-[#1a73e8]/60 bg-[#121824] p-4 text-center text-xs">
              <div className="font-extrabold text-white">{dialerTarget.name}</div>
              <div className="text-[11px] text-slate-400">{dialerTarget.detail}</div>
              <div className="rounded-2xl border border-[#8ab4f8]/40 bg-[#0a0f1d] py-3 font-mono text-xl font-black text-white">
                {formatPatrolPhone(dialerTarget.rawPhone, perms.viewFullPhone)}
              </div>
              <div className="flex gap-2">
                <button
                  type="button"
                  onClick={() => setDialerTarget(null)}
                  className="flex-1 rounded-xl border border-slate-700 bg-slate-800 py-2.5 font-bold text-slate-300"
                >
                  취소
                </button>
                <a
                  href={`tel:${dialerTarget.rawPhone.replace(/[^0-9]/g, '')}`}
                  onClick={() => {
                    setDialerTarget(null);
                    showToastMsg('휴대폰 기본 전화앱(tel:) 호출');
                  }}
                  className="flex flex-1 items-center justify-center gap-1 rounded-xl bg-emerald-600 py-2.5 font-extrabold text-white"
                >
                  <Phone className="h-3.5 w-3.5" />
                  <span>발신</span>
                </a>
              </div>
            </div>
          </div>
        )}
        {/* Offline ML Kit Camera Scanner & Night Flash Preview Overlay */}
        {scannerTarget && (
          <div className="absolute inset-0 z-50 flex flex-col justify-between bg-black p-4 text-xs">
            <div className="flex items-center justify-between">
              <button
                type="button"
                onClick={() => setScannerTarget(null)}
                className="flex items-center gap-1 rounded-xl bg-slate-900/90 px-3 py-2 font-bold text-white"
              >
                <X className="h-4 w-4" />
                <span>닫기</span>
              </button>
              <button
                type="button"
                onClick={() => setScannerTorchOn((v) => !v)}
                className={`flex items-center gap-1.5 rounded-xl px-3 py-2 font-extrabold transition ${
                  scannerTorchOn
                    ? 'bg-[#fdd663] text-slate-950'
                    : 'bg-slate-900/90 text-slate-200'
                }`}
              >
                {scannerTorchOn ? (
                  <Flashlight className="h-4 w-4" />
                ) : (
                  <FlashlightOff className="h-4 w-4" />
                )}
                <span>{scannerTorchOn ? '야간 플래시 ON' : '야간 플래시 OFF'}</span>
              </button>
            </div>

            <div
              className={`relative my-4 flex flex-1 flex-col items-center justify-center rounded-3xl border border-slate-800 p-4 transition ${
                scannerTorchOn
                  ? 'bg-gradient-to-b from-amber-500/20 via-slate-900 to-slate-950'
                  : 'bg-slate-950'
              }`}
            >
              <div
                className={`flex h-24 w-full max-w-[270px] items-center justify-center rounded-2xl border-2 border-dashed ${
                  scannerTorchOn
                    ? 'border-[#fdd663] bg-amber-400/10'
                    : 'border-cyan-400 bg-cyan-500/10'
                }`}
              >
                <span className="font-bold text-white">
                  번호판을 사각형 안에 맞추세요
                </span>
              </div>
              <p className="mt-3 text-center text-[11px] font-semibold text-emerald-400">
                앱 내장 오프라인 ML Kit · 지하주차장 사용 가능
              </p>
              <p className="mt-1 text-center text-[10px] text-slate-400">
                미리보기 테스트: 아래 예시 번호판을 누르면 스캔 결과를 바로 체험할 수 있습니다.
              </p>
            </div>

            <div className="space-y-1.5">
              <div className="grid grid-cols-3 gap-1.5">
                {['12가 3456', '88구 7711', '99하 4321'].map((sample) => (
                  <button
                    key={sample}
                    type="button"
                    onClick={() => completeSimulatedScan(sample)}
                    className="rounded-xl border border-cyan-500/40 bg-[#1a2234] py-2 font-mono text-[11px] font-extrabold text-cyan-200 hover:bg-cyan-500/20"
                  >
                    {sample}
                  </button>
                ))}
              </div>
              <p className="text-center text-[10px] text-slate-500">
                3456(입주민) · 7711(불법수배) · 4321(미등록→단속전환)
              </p>
            </div>
          </div>
        )}
      </div>
    </div>
  );
};
