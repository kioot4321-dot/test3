import { useState } from 'react';
import { Download } from 'lucide-react';
import { FlutterProjectExplorer } from './components/FlutterProjectExplorer';
import { PatrolPhonePreview } from './components/PatrolPhonePreview';
import { GuardPermissions } from './types/patrol';
import { downloadFlutterProjectZip } from './utils/flutterFiles';

export default function App() {
  const [desktopPanel, setDesktopPanel] = useState<'code' | 'build'>('code');
  const [mobileSection, setMobileSection] = useState<'preview' | 'code' | 'build'>('preview');
  const [downloading, setDownloading] = useState(false);
  const [lastSignaturePreview, setLastSignaturePreview] = useState('');

  const [permissions, setPermissions] = useState<GuardPermissions>({
    viewFullPhone: true,
    makeCall: true,
    registerRecords: true,
    viewComplaints: true,
  });

  const handleHeaderDownload = async () => {
    setDownloading(true);
    try {
      await downloadFlutterProjectZip();
    } finally {
      setDownloading(false);
    }
  };

  const togglePermission = (key: keyof GuardPermissions) => {
    setPermissions((prev) => ({ ...prev, [key]: !prev[key] }));
  };

  return (
    <div className="min-h-screen bg-[#020617] text-slate-100">
      {/* 3-Zone Top Bar Contract */}
      <header className="sticky top-0 z-30 border-b border-slate-800 bg-[#0f172a]/95 backdrop-blur-md">
        <div className="mx-auto flex max-w-[1440px] items-center justify-between gap-8 px-6 py-3.5">
          <a
            href="#preview"
            className="text-base font-extrabold tracking-tight text-white whitespace-nowrap shrink-0"
          >
            상리주공 Flutter 순찰앱
          </a>

          <nav className="hidden items-center gap-6 text-sm font-medium text-slate-300 md:flex">
            <button
              type="button"
              onClick={() => setMobileSection('preview')}
              className="whitespace-nowrap shrink-0 transition-colors hover:text-white"
            >
              라이브 프리뷰
            </button>
            <button
              type="button"
              onClick={() => {
                setDesktopPanel('code');
                setMobileSection('code');
              }}
              className={`whitespace-nowrap shrink-0 transition-colors ${
                desktopPanel === 'code' ? 'text-[#8ab4f8]' : 'hover:text-white'
              }`}
            >
              Flutter 코드
            </button>
            <button
              type="button"
              onClick={() => {
                setDesktopPanel('build');
                setMobileSection('build');
              }}
              className={`whitespace-nowrap shrink-0 transition-colors ${
                desktopPanel === 'build' ? 'text-[#8ab4f8]' : 'hover:text-white'
              }`}
            >
              APK 빌드
            </button>
          </nav>

          <button
            type="button"
            onClick={handleHeaderDownload}
            disabled={downloading}
            className="flex items-center gap-1.5 rounded-xl bg-[#1a73e8] px-4 py-2 text-xs font-bold text-white whitespace-nowrap shrink-0 transition hover:bg-[#1b66c9] disabled:opacity-60"
          >
            <Download className="h-3.5 w-3.5" />
            <span>{downloading ? '생성 중...' : 'ZIP 다운로드'}</span>
          </button>
        </div>
      </header>

      {/* Main Workspace */}
      <div className="mx-auto max-w-[1440px] px-4 py-6 sm:px-6">
        {/* Mobile View Switcher */}
        <div className="mb-4 grid grid-cols-3 gap-1 rounded-xl border border-slate-800 bg-[#0f172a] p-1 lg:hidden">
          <button
            type="button"
            onClick={() => setMobileSection('preview')}
            className={`min-h-[40px] rounded-lg text-xs font-bold ${
              mobileSection === 'preview' ? 'bg-[#1a73e8] text-white' : 'text-slate-400'
            }`}
          >
            앱 프리뷰
          </button>
          <button
            type="button"
            onClick={() => {
              setDesktopPanel('code');
              setMobileSection('code');
            }}
            className={`min-h-[40px] rounded-lg text-xs font-bold ${
              mobileSection === 'code' ? 'bg-[#1a73e8] text-white' : 'text-slate-400'
            }`}
          >
            소스코드
          </button>
          <button
            type="button"
            onClick={() => {
              setDesktopPanel('build');
              setMobileSection('build');
            }}
            className={`min-h-[40px] rounded-lg text-xs font-bold ${
              mobileSection === 'build' ? 'bg-[#1a73e8] text-white' : 'text-slate-400'
            }`}
          >
            APK 빌드
          </button>
        </div>

        {/* 2-Column Studio Grid */}
        <div className="grid grid-cols-1 items-start gap-6 lg:grid-cols-[424px_1fr]">
          {/* Left Column: Interactive Android Preview + Permission Test Controls */}
          <section
            id="preview"
            className={`space-y-4 ${mobileSection === 'preview' ? 'block' : 'hidden lg:block'}`}
          >
            <PatrolPhonePreview
              permissionsOverride={permissions}
              onPermissionsChange={setPermissions}
              onLastSignatureChange={setLastSignaturePreview}
            />

            {/* Live Permission Simulator Bar */}
            <div className="mx-auto max-w-[404px] rounded-2xl border border-slate-800 bg-[#0f172a] p-4">
              <div className="flex items-center justify-between">
                <h2 className="text-xs font-extrabold text-white">권한(permissions) 실시간 테스트</h2>
                <span className="text-[11px] text-slate-400">탭·버튼 즉시 반영</span>
              </div>
              <div className="mt-3 grid grid-cols-2 gap-2 text-xs">
                <button
                  type="button"
                  onClick={() => togglePermission('viewComplaints')}
                  className={`flex min-h-[40px] items-center justify-between rounded-xl border px-3 font-semibold transition ${
                    permissions.viewComplaints
                      ? 'border-emerald-500/50 bg-emerald-950/60 text-emerald-300'
                      : 'border-slate-700 bg-slate-900 text-slate-400'
                  }`}
                >
                  <span>viewComplaints</span>
                  <span className="font-mono text-[11px]">
                    {permissions.viewComplaints ? 'ON' : 'OFF'}
                  </span>
                </button>
                <button
                  type="button"
                  onClick={() => togglePermission('registerRecords')}
                  className={`flex min-h-[40px] items-center justify-between rounded-xl border px-3 font-semibold transition ${
                    permissions.registerRecords
                      ? 'border-amber-500/50 bg-amber-950/50 text-amber-300'
                      : 'border-slate-700 bg-slate-900 text-slate-400'
                  }`}
                >
                  <span>registerRecords</span>
                  <span className="font-mono text-[11px]">
                    {permissions.registerRecords ? 'ON' : 'OFF'}
                  </span>
                </button>
                <button
                  type="button"
                  onClick={() => togglePermission('viewFullPhone')}
                  className={`flex min-h-[40px] items-center justify-between rounded-xl border px-3 font-semibold transition ${
                    permissions.viewFullPhone
                      ? 'border-[#8ab4f8]/50 bg-[#172b4d] text-[#8ab4f8]'
                      : 'border-slate-700 bg-slate-900 text-slate-400'
                  }`}
                >
                  <span>viewFullPhone</span>
                  <span className="font-mono text-[11px]">
                    {permissions.viewFullPhone ? 'ON' : 'OFF'}
                  </span>
                </button>
                <button
                  type="button"
                  onClick={() => togglePermission('makeCall')}
                  className={`flex min-h-[40px] items-center justify-between rounded-xl border px-3 font-semibold transition ${
                    permissions.makeCall
                      ? 'border-cyan-500/50 bg-cyan-950/50 text-cyan-300'
                      : 'border-slate-700 bg-slate-900 text-slate-400'
                  }`}
                >
                  <span>makeCall</span>
                  <span className="font-mono text-[11px]">
                    {permissions.makeCall ? 'ON' : 'OFF'}
                  </span>
                </button>
              </div>
            </div>
          </section>

          {/* Right Column: Full Native Flutter Project Explorer & APK Guide */}
          <section
            className={`${mobileSection !== 'preview' ? 'block' : 'hidden lg:block'}`}
          >
            <FlutterProjectExplorer
              activePanel={desktopPanel}
              onPanelChange={(p) => {
                setDesktopPanel(p);
                setMobileSection(p);
              }}
              lastSignaturePreview={lastSignaturePreview}
            />
          </section>
        </div>
      </div>
    </div>
  );
}
