export interface GuardPermissions {
  viewFullPhone: boolean;
  makeCall: boolean;
  registerRecords: boolean;
  viewComplaints: boolean;
}

export interface GuardAccount {
  id: string;
  name: string;
  role: string;
  post: string;
  blocked?: boolean;
  permissions: GuardPermissions;
}

export interface GuardSession {
  id: string;
  name: string;
  role: string;
  post: string;
  token: string;
  permissions: GuardPermissions;
}

export interface ResidentVehicle {
  id: string;
  dong: string;
  ho: string;
  name: string;
  category: string;
  model: string;
  carNum: string;
  mobile: string;
  emergencyPhone: string;
}

export interface IllegalVehicle {
  id: string;
  carNum: string;
  type: string;
  location: string;
  phone: string;
  memo: string;
  count: number;
  firstDate: string;
}

export interface VisitorVehicle {
  id: string;
  dong: string;
  ho: string;
  carNum: string;
  name: string;
  phone: string;
  purpose: string;
  status: 'PENDING' | 'IN' | 'OUT';
  time: string;
}

export interface ComplaintRecord {
  id: string;
  dong: string;
  ho: string;
  callerName: string;
  phone: string;
  type: string;
  content: string;
  action: string;
  status: '접수' | '처리중' | '완료';
  handler: string;
  createdAt: string;
  residentSignature?: string;
  signedBy?: string;
}

export const VIOLATION_TYPES = [
  '외부 무단주차 (불법침입)',
  '소방차 전용구역 불법주차',
  '장애인 전용구역 무단주차',
  '통행 방해 및 이중주차',
  '단지 내 꼬리물기/과속',
  '기타 단지 규정 위반',
];

export const COMPLAINT_ACTION_PRESETS = [
  '현장 점검 완료',
  '부품 교체 완료',
  '정상 작동 확인',
  '부재로 안내문 부착',
];

export function maskPhoneLastTwoDigits(phone: string): string {
  const clean = phone.trim();
  if (!clean || clean === '-' || clean === '미등록') return '-';
  const parts = clean.split('-');
  if (parts.length === 3 && parts[2].length >= 2) {
    return `${parts[0]}-${parts[1]}-${parts[2].slice(0, -2)}**`;
  }
  if (clean.length >= 4) {
    return `${clean.slice(0, -2)}**`;
  }
  return clean;
}

export function formatPatrolPhone(rawPhone: string, allowFullPhone: boolean): string {
  const clean = rawPhone.trim();
  if (!clean || clean === '-' || clean === '미등록') return '-';
  return allowFullPhone ? clean : maskPhoneLastTwoDigits(clean);
}

export function matchesLast4OrPlate(carNum: string, term: string): boolean {
  const cleanCar = carNum.replace(/\s+/g, '').toUpperCase();
  const cleanTerm = term.replace(/\s+/g, '').toUpperCase();
  if (!cleanCar || !cleanTerm) return false;
  if (cleanCar === cleanTerm) return true;
  if (/^\d{4}$/.test(cleanTerm)) {
    const digits = cleanCar.replace(/[^0-9]/g, '');
    return digits.length >= 4 && digits.slice(-4) === cleanTerm;
  }
  return false;
}

function isPrivateLanOrLoopbackHost(host: string): boolean {
  const h = host.trim().toLowerCase();
  if (h === 'localhost' || h === '127.0.0.1' || h === '::1') return true;
  if (/^10\.\d{1,3}\.\d{1,3}\.\d{1,3}$/.test(h)) return true;
  if (/^192\.168\.\d{1,3}\.\d{1,3}$/.test(h)) return true;
  const m172 = h.match(/^172\.(\d{1,3})\.\d{1,3}\.\d{1,3}$/);
  if (m172) {
    const second = Number(m172[1]);
    if (second >= 16 && second <= 31) return true;
  }
  return false;
}

export function normalizeServerUrl(rawInput: string): string {
  if (!rawInput.trim()) return '';
  let url = rawInput
    .replace(/[\u200B-\u200D\uFEFF]/g, '')
    .replace(/\[\.\]/g, '.')
    .replace(/\(\.\)/g, '.')
    .replace(/[·•ㆍ]/g, '.')
    .replace(/\s*\.\s*/g, '.')
    .replace(/^hxxps:\/\//i, 'https://')
    .replace(/^hxxp:\/\//i, 'http://')
    .trim();

  const urlMatch = url.match(/(?:https?:\/\/)?[a-z0-9-]+(?:\.[a-z0-9-]+)+(?::\d{2,5})?(?:\/[^\s]*)?/i);
  if (urlMatch) {
    url = urlMatch[0];
  } else {
    const slugMatch = url.match(/\b([a-z0-9]+(?:-[a-z0-9]+){1,})\b/i);
    if (slugMatch) {
      url = `https://${slugMatch[1].toLowerCase()}.trycloudflare.com`;
    }
  }
  url = url.replace(/\/+$/, '');
  if (!url.startsWith('http://') && !url.startsWith('https://')) {
    const rawHost = url.split('/')[0].split(':')[0].toLowerCase();
    const isLan =
      isPrivateLanOrLoopbackHost(rawHost) || /^(\d{1,3}\.){3}\d{1,3}$/.test(rawHost);
    url = `${isLan ? 'http://' : 'https://'}${url}`;
  }
  try {
    const u = new URL(url);
    if (
      u.protocol === 'http:' &&
      !u.port &&
      (isPrivateLanOrLoopbackHost(u.hostname) || /^(\d{1,3}\.){3}\d{1,3}$/.test(u.hostname))
    ) {
      u.port = '5001';
    }
    return `${u.protocol}//${u.host}`.replace(/\/+$/, '');
  } catch {
    return url.replace(/\/mobile_guard_dark\.html.*$/i, '').replace(/\/+$/, '');
  }
}

export const SAMPLE_GUARDS: GuardAccount[] = [
  {
    id: 'guard_01',
    name: '순찰 1조 (주간)',
    role: '순찰반장',
    post: '1초소',
    permissions: {
      viewFullPhone: true,
      makeCall: true,
      registerRecords: true,
      viewComplaints: true,
    },
  },
  {
    id: 'guard_02',
    name: '순찰 2조 (야간)',
    role: '순찰대원',
    post: '2초소',
    permissions: {
      viewFullPhone: false,
      makeCall: true,
      registerRecords: true,
      viewComplaints: false,
    },
  },
  {
    id: 'guard_03',
    name: '지원 근무자 (조회전용)',
    role: '보조대원',
    post: '정문',
    permissions: {
      viewFullPhone: false,
      makeCall: false,
      registerRecords: false,
      viewComplaints: false,
    },
  },
];

export const SAMPLE_VEHICLES: ResidentVehicle[] = [
  {
    id: 'SR-1012',
    dong: '101',
    ho: '504',
    name: '김민수',
    category: '일반승용',
    model: '현대 그랜저 IG',
    carNum: '12가 3456',
    mobile: '010-4821-3456',
    emergencyPhone: '010-9102-1122',
  },
  {
    id: 'SR-2045',
    dong: '104',
    ho: '1202',
    name: '박서연',
    category: '전기승용',
    model: '기아 EV6',
    carNum: '58하 9012',
    mobile: '010-7732-9012',
    emergencyPhone: '041-735-9910',
  },
  {
    id: 'SR-3088',
    dong: '107',
    ho: '301',
    name: '이정훈',
    category: '화물/트럭',
    model: '현대 포터 II',
    carNum: '82보 4420',
    mobile: '010-3309-4420',
    emergencyPhone: '-',
  },
];

export const SAMPLE_ILLEGALS: IllegalVehicle[] = [
  {
    id: 'ILL-2026-001',
    carNum: '88구 7711',
    type: '소방차 전용구역 불법주차',
    location: '101동 앞 소방라인',
    phone: '010-5512-7711',
    memo: '경고 스티커 1차 부착',
    count: 2,
    firstDate: '2026-12-28',
  },
  {
    id: 'ILL-2026-002',
    carNum: '45노 2289',
    type: '외부 무단주차 (불법침입)',
    location: '지하 1층 103동 출입구',
    phone: '010-6198-2289',
    memo: '외부 상가 방문차량 장기주차',
    count: 1,
    firstDate: '2026-12-29',
  },
];

export const SAMPLE_VISITORS: VisitorVehicle[] = [
  {
    id: 'VIS-2026-101',
    dong: '102',
    ho: '803',
    carNum: '34가 8899',
    name: '최영희',
    phone: '010-2190-8899',
    purpose: '친척/지인 방문',
    status: 'IN',
    time: '09:30 (입차중)',
  },
  {
    id: 'VIS-2026-102',
    dong: '105',
    ho: '402',
    carNum: '61서 5504',
    name: '정우성',
    phone: '010-8441-5504',
    purpose: '가전 설치 기사',
    status: 'PENDING',
    time: '11:15 (예약대기)',
  },
];

export const SAMPLE_COMPLAINTS: ComplaintRecord[] = [
  {
    id: 'CPL-2026-301',
    dong: '101',
    ho: '902',
    callerName: '강지훈',
    phone: '010-3940-0902',
    type: '전기/조명',
    content: '복도 센서등이 깜빡거리고 엘리베이터 앞 등이 꺼져 있습니다.',
    action: '',
    status: '접수',
    handler: '관리실 주임',
    createdAt: '2026-12-29T09:15:00',
  },
  {
    id: 'CPL-2026-302',
    dong: '103',
    ho: '605',
    callerName: '윤미라',
    phone: '010-5811-0605',
    type: '주차/민원',
    content: '103동 1라인 출입구 앞 이중주차 차량 이동 요청드립니다.',
    action: '현장 이동 확인 중',
    status: '처리중',
    handler: '관리실 대리',
    createdAt: '2026-12-29T10:05:00',
  },
];
