import React, { useMemo, useState } from 'react';
import { Check, Copy, Download, FileCode2, FolderGit2, ShieldCheck } from 'lucide-react';
import {
  FlutterProjectFile,
  downloadFlutterProjectZip,
  getFlutterProjectFiles,
} from '../utils/flutterFiles';

interface FlutterProjectExplorerProps {
  activePanel: 'code' | 'build';
  onPanelChange: (panel: 'code' | 'build') => void;
  lastSignaturePreview: string;
}

const API_ENDPOINTS = [
  { method: 'POST', path: '/api/patrol/login', desc: '순찰 로그인 ({ id, pin }) 및 토큰·권한 수신' },
  { method: 'GET', path: '/api/patrol/session', desc: '토큰 세션 유효성 및 최신 permissions 동기화' },
  { method: 'POST', path: '/api/patrol/logout', desc: '서버 세션 만료 및 로컬 토큰 초기화' },
  { method: 'POST', path: '/api/auth/change-password', desc: '로그인된 순찰 계정 비밀번호 변경' },
  { method: 'GET', path: '/api/database & /check', desc: '차량·세대·불법·방문·민원 동기화 및 오프라인 캐시' },
  { method: 'POST', path: '/api/patrol/enforce', desc: '불법주차 단속 즉시 전송 ({ carNum, type, location, memo, phone })' },
  { method: 'POST', path: '/api/patrol/visitor', desc: '방문차량 현장 등록 ({ dong, ho, carNum, name, phone, purpose, status })' },
  { method: 'POST', path: '/api/patrol/complaint-status', desc: '세대민원 상태 전환 ({ complaintId, status })' },
  { method: 'POST', path: '/api/patrol/complaint-complete', desc: '민원 완료 + PNG 전자서명 ({ complaintId, action, residentSignature, signedBy })' },
];

export const FlutterProjectExplorer: React.FC<FlutterProjectExplorerProps> = ({
  activePanel,
  onPanelChange,
  lastSignaturePreview,
}) => {
  const files = useMemo(() => getFlutterProjectFiles(), []);
  const [selectedPath, setSelectedPath] = useState<string>(
    () => files[0]?.path || '.github/workflows/build-apk.yml',
  );
  const [copiedPath, setCopiedPath] = useState<string | null>(null);
  const [downloading, setDownloading] = useState(false);

  const selectedFile: FlutterProjectFile | undefined = useMemo(
    () => files.find((f) => f.path === selectedPath) || files[0],
    [files, selectedPath],
  );

  const handleCopy = async () => {
    if (!selectedFile) return;
    await navigator.clipboard.writeText(selectedFile.content);
    setCopiedPath(selectedFile.path);
    setTimeout(() => setCopiedPath(null), 1800);
  };

  const handleDownloadZip = async () => {
    setDownloading(true);
    try {
      await downloadFlutterProjectZip();
    } finally {
      setDownloading(false);
    }
  };

  return (
    <div className="flex h-full flex-col rounded-2xl border border-slate-800 bg-[#0f172a]">
      {/* Segmented Panel Header */}
      <div className="flex flex-wrap items-center justify-between gap-3 border-b border-slate-800 px-5 py-3.5">
        <div className="flex items-center gap-1 rounded-xl border border-slate-800 bg-[#0a0f1d] p-1">
          <button
            type="button"
            onClick={() => onPanelChange('code')}
            className={`flex items-center gap-1.5 rounded-lg px-3.5 py-1.5 text-xs font-bold whitespace-nowrap transition ${
              activePanel === 'code'
                ? 'bg-[#1a73e8] text-white'
                : 'text-slate-400 hover:text-white'
            }`}
          >
            <FileCode2 className="h-3.5 w-3.5" />
            <span>Flutter 소스코드 ({files.length})</span>
          </button>
          <button
            type="button"
            onClick={() => onPanelChange('build')}
            className={`flex items-center gap-1.5 rounded-lg px-3.5 py-1.5 text-xs font-bold whitespace-nowrap transition ${
              activePanel === 'build'
                ? 'bg-[#1a73e8] text-white'
                : 'text-slate-400 hover:text-white'
            }`}
          >
            <FolderGit2 className="h-3.5 w-3.5" />
            <span>API 연동 · GitHub APK 빌드</span>
          </button>
        </div>

        <button
          type="button"
          onClick={handleDownloadZip}
          disabled={downloading}
          className="flex items-center gap-1.5 rounded-xl bg-emerald-600 px-3.5 py-2 text-xs font-extrabold text-white whitespace-nowrap transition hover:bg-emerald-500 disabled:opacity-60"
        >
          <Download className="h-3.5 w-3.5" />
          <span>{downloading ? 'ZIP 생성 중...' : '전체 프로젝트 ZIP 다운로드'}</span>
        </button>
      </div>

      {activePanel === 'code' ? (
        <div className="grid min-h-[680px] flex-1 grid-cols-1 lg:grid-cols-[240px_1fr]">
          {/* File Tree */}
          <aside className="patrol-scroll max-h-[260px] overflow-y-auto border-b border-slate-800 bg-[#0a0f1d] p-3 lg:max-h-[700px] lg:border-r lg:border-b-0">
            <div className="mb-2 px-2 text-[11px] font-bold text-slate-400">
              풀 네이티브 Flutter Android 프로젝트
            </div>
            <div className="space-y-1">
              {files.map((file) => {
                const isSelected = selectedFile?.path === file.path;
                return (
                  <button
                    key={file.path}
                    type="button"
                    onClick={() => setSelectedPath(file.path)}
                    className={`w-full rounded-lg px-2.5 py-2 text-left font-mono text-[11.5px] transition ${
                      isSelected
                        ? 'bg-[#172b4d] font-bold text-[#8ab4f8]'
                        : 'text-slate-300 hover:bg-slate-800/70 hover:text-white'
                    }`}
                  >
                    <div className="truncate">{file.path}</div>
                  </button>
                );
              })}
            </div>
          </aside>

          {/* Code Viewer */}
          <div className="flex min-w-0 flex-col bg-[#020617]">
            <div className="flex items-center justify-between border-b border-slate-800 bg-[#0f172a] px-4 py-2.5">
              <span className="truncate font-mono text-xs font-bold text-[#8ab4f8]">
                {selectedFile?.path}
              </span>
              <button
                type="button"
                onClick={handleCopy}
                className="flex shrink-0 items-center gap-1.5 rounded-lg border border-slate-700 bg-slate-800 px-3 py-1 text-xs font-semibold text-slate-200 transition hover:bg-slate-700"
              >
                {copiedPath === selectedFile?.path ? (
                  <>
                    <Check className="h-3.5 w-3.5 text-emerald-400" />
                    <span className="text-emerald-300">복사됨</span>
                  </>
                ) : (
                  <>
                    <Copy className="h-3.5 w-3.5" />
                    <span>복사</span>
                  </>
                )}
              </button>
            </div>
            <pre className="patrol-scroll max-h-[650px] flex-1 overflow-auto p-4 font-mono text-[12px] leading-relaxed text-slate-200">
              <code>{selectedFile?.content}</code>
            </pre>
          </div>
        </div>
      ) : (
        /* API Spec + GitHub Actions APK Build Guide */
        <div className="patrol-scroll flex-1 space-y-6 overflow-y-auto p-5">
          {/* 3-Step No-Android-Studio APK Build Guide */}
          <section className="space-y-3">
            <h2 className="text-base font-extrabold text-white">
              Android Studio 없이 GitHub Actions로 APK 빌드하기
            </h2>
            <div className="grid grid-cols-1 gap-3 md:grid-cols-3">
              <div className="rounded-xl border border-slate-800 bg-[#0a0f1d] p-4">
                <div className="font-mono text-xs font-bold text-[#8ab4f8]">01. 저장소 업로드</div>
                <p className="mt-1.5 text-xs leading-relaxed text-slate-300">
                  상단 <strong>전체 프로젝트 ZIP 다운로드</strong>를 받아 압축을 풀고 GitHub 새 저장소의{' '}
                  <code className="text-cyan-300">main</code> 브랜치에 푸시합니다.
                </p>
              </div>
              <div className="rounded-xl border border-slate-800 bg-[#0a0f1d] p-4">
                <div className="font-mono text-xs font-bold text-[#8ab4f8]">02. 자동 APK 빌드</div>
                <p className="mt-1.5 text-xs leading-relaxed text-slate-300">
                  <code className="text-cyan-300">.github/workflows/build-apk.yml</code>이 자동으로
                  Gradle 래퍼 생성, <code className="text-cyan-300">AndroidManifest.xml</code> 복원,{' '}
                  <code className="text-cyan-300">flutter build apk --release</code>를 실행합니다.
                </p>
              </div>
              <div className="rounded-xl border border-slate-800 bg-[#0a0f1d] p-4">
                <div className="font-mono text-xs font-bold text-[#8ab4f8]">03. APK 설치</div>
                <p className="mt-1.5 text-xs leading-relaxed text-slate-300">
                  GitHub <strong>Actions → Artifacts</strong>에서{' '}
                  <code className="text-emerald-300">sangri-patrol-android-apk</code>를 내려받아
                  안드로이드 단말기에 바로 설치합니다.
                </p>
              </div>
            </div>
          </section>

          {/* Android Cleartext & Auth Headers */}
          <section className="grid grid-cols-1 gap-3 md:grid-cols-2">
            <div className="rounded-xl border border-slate-800 bg-[#0a0f1d] p-4">
              <div className="flex items-center gap-2 text-xs font-extrabold text-emerald-400">
                <ShieldCheck className="h-4 w-4" />
                <span>Android 내부 HTTP 서버 접속 설정 완료</span>
              </div>
              <p className="mt-2 text-xs leading-relaxed text-slate-300">
                <code className="text-cyan-300">AndroidManifest.xml</code>에{' '}
                <code className="text-amber-300">android:usesCleartextTraffic=&quot;true&quot;</code>,{' '}
                <code className="text-amber-300">INTERNET</code> 권한,{' '}
                <code className="text-amber-300">network_security_config.xml</code> 및 Android 11+{' '}
                <code className="text-amber-300">tel:</code> 쿼리 선언이 모두 포함되어 있습니다.
              </p>
            </div>
            <div className="rounded-xl border border-slate-800 bg-[#0a0f1d] p-4">
              <div className="text-xs font-extrabold text-[#8ab4f8]">
                모든 API 요청 공통 인증 헤더
              </div>
              <div className="mt-2 space-y-1 font-mono text-[11px] text-slate-300">
                <div>X-Patrol-Token: &lt;token&gt;</div>
                <div>Authorization: Bearer &lt;token&gt;</div>
                <div>X-Patrol-App: sangri-standalone-v1</div>
              </div>
            </div>
          </section>

          {/* 9 Flask API Endpoints Compliance Table */}
          <section className="space-y-2.5">
            <h3 className="text-sm font-extrabold text-white">
              Flask 백엔드 API 연동 규격 (9개 엔드포인트 구현 완료)
            </h3>
            <div className="overflow-hidden rounded-xl border border-slate-800 bg-[#0a0f1d]">
              <table className="w-full text-left text-xs">
                <thead className="border-b border-slate-800 bg-slate-900/70 text-[11px] text-slate-400">
                  <tr>
                    <th className="px-3.5 py-2.5 font-semibold">Method</th>
                    <th className="px-3.5 py-2.5 font-semibold">Endpoint</th>
                    <th className="px-3.5 py-2.5 font-semibold">역할</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-800/80">
                  {API_ENDPOINTS.map((ep) => (
                    <tr key={ep.path} className="hover:bg-slate-900/40">
                      <td className="px-3.5 py-2.5 font-mono text-[11px] font-bold text-[#8ab4f8]">
                        {ep.method}
                      </td>
                      <td className="px-3.5 py-2.5 font-mono text-[11px] text-white">
                        {ep.path}
                      </td>
                      <td className="px-3.5 py-2.5 text-[11.5px] text-slate-300">{ep.desc}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </section>

          {/* Captured Signature PNG Base64 Preview (when tested) */}
          {lastSignaturePreview && (
            <section className="rounded-xl border border-emerald-500/40 bg-[#0a0f1d] p-4">
              <div className="text-xs font-extrabold text-emerald-400">
                최근 생성된 민원 전자서명 PNG (data:image/png;base64,...)
              </div>
              <div className="mt-2.5 flex flex-col gap-3 sm:flex-row sm:items-center">
                <img
                  src={lastSignaturePreview}
                  alt="입주민 서명 미리보기"
                  className="h-20 w-52 rounded-xl border border-slate-700 bg-white object-contain p-1"
                />
                <div className="min-w-0 flex-1 font-mono text-[11px] break-all text-slate-400">
                  {lastSignaturePreview.slice(0, 140)}... ({lastSignaturePreview.length} chars)
                </div>
              </div>
            </section>
          )}
        </div>
      )}
    </div>
  );
};
