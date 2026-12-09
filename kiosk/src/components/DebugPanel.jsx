import React from 'react';
import { useKiosk } from '../context/KioskContext';
import { Bug, X, CheckCircle, AlertTriangle, RefreshCw, KeyRound, Terminal, Zap } from 'lucide-react';
import clsx from 'clsx';

export const DebugPanel = () => {
  const {
    isDebugOpen,
    setIsDebugOpen,
    forceDispenseResult,
    setForceDispenseResult,
    failedAttempts,
    resetFailedAttempts,
    setCurrentCode,
    kioskInfo
  } = useKiosk();

  if (!isDebugOpen) return null;

  const handleQuickFill = (code) => {
    setCurrentCode(code);
  };

  return (
    <div className="fixed inset-0 bg-black/70 backdrop-blur-sm z-50 flex items-center justify-center p-4">
      <div className="w-full max-w-xl bg-gray-950 border-2 border-emerald-500 rounded-3xl text-emerald-400 font-mono shadow-2xl overflow-hidden p-6 animate-in fade-in zoom-in-95 duration-150">
        {/* Header */}
        <div className="flex items-center justify-between border-b border-emerald-900/60 pb-4 mb-5">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-xl bg-emerald-950 border border-emerald-500/50 text-emerald-400">
              <Terminal className="w-6 h-6" />
            </div>
            <div>
              <div className="flex items-center gap-2">
                <h3 className="text-lg font-black tracking-wider text-emerald-300 uppercase">
                  [DEV] Kiosk Demo Control Panel
                </h3>
                <span className="px-2 py-0.5 rounded text-[10px] font-bold bg-amber-500/20 text-amber-300 border border-amber-500/40">
                  SANDBOX
                </span>
              </div>
              <p className="text-xs text-gray-400 font-sans mt-0.5">
                Terminal: {kioskInfo.kioskId} • Toggle simulated mechanical outcomes
              </p>
            </div>
          </div>

          <button
            onClick={() => setIsDebugOpen(false)}
            className="w-10 h-10 rounded-xl bg-gray-900 border border-gray-700 text-gray-400 hover:text-white hover:bg-gray-800 flex items-center justify-center transition-colors"
          >
            <X className="w-6 h-6" />
          </button>
        </div>

        {/* Force Dispense Mode Selector */}
        <div className="mb-6">
          <label className="block text-xs font-bold text-gray-300 uppercase tracking-wider mb-2 flex items-center gap-2">
            <Zap className="w-4 h-4 text-emerald-400" />
            Next Dispense Simulation Mode:
          </label>
          <div className="grid grid-cols-3 gap-3">
            <button
              onClick={() => setForceDispenseResult('DEFAULT')}
              className={clsx(
                'py-3 px-2 rounded-xl text-xs font-bold transition-all border text-center flex flex-col items-center gap-1.5',
                forceDispenseResult === 'DEFAULT'
                  ? 'bg-emerald-900/40 border-emerald-400 text-emerald-200 shadow-md shadow-emerald-900/50'
                  : 'bg-gray-900 border-gray-800 text-gray-400 hover:bg-gray-850'
              )}
            >
              <CheckCircle className="w-5 h-5 text-emerald-400" />
              <span>Normal (Success)</span>
            </button>

            <button
              onClick={() => setForceDispenseResult('FORCE_SUCCESS')}
              className={clsx(
                'py-3 px-2 rounded-xl text-xs font-bold transition-all border text-center flex flex-col items-center gap-1.5',
                forceDispenseResult === 'FORCE_SUCCESS'
                  ? 'bg-blue-900/40 border-blue-400 text-blue-200 shadow-md shadow-blue-900/50'
                  : 'bg-gray-900 border-gray-800 text-gray-400 hover:bg-gray-850'
              )}
            >
              <CheckCircle className="w-5 h-5 text-blue-400" />
              <span>Force Success</span>
            </button>

            <button
              onClick={() => setForceDispenseResult('FORCE_JAM')}
              className={clsx(
                'py-3 px-2 rounded-xl text-xs font-bold transition-all border text-center flex flex-col items-center gap-1.5',
                forceDispenseResult === 'FORCE_JAM'
                  ? 'bg-rose-950/60 border-rose-500 text-rose-200 shadow-md shadow-rose-950/50'
                  : 'bg-gray-900 border-gray-800 text-gray-400 hover:bg-gray-850'
              )}
            >
              <AlertTriangle className="w-5 h-5 text-rose-400" />
              <span>Force Jam Error</span>
            </button>
          </div>
        </div>

        {/* Quick Fill Demo Codes */}
        <div className="mb-6">
          <label className="block text-xs font-bold text-gray-300 uppercase tracking-wider mb-2 flex items-center gap-2">
            <KeyRound className="w-4 h-4 text-emerald-400" />
            Quick-Fill Preset Codes:
          </label>
          <div className="grid grid-cols-3 gap-3">
            <button
              onClick={() => handleQuickFill('123456')}
              className="p-3 bg-gray-900 hover:bg-gray-850 border border-gray-700 rounded-xl text-left transition-colors"
            >
              <div className="text-xs font-black text-cyan-400">123456</div>
              <div className="text-[11px] text-gray-300 font-sans truncate">Test Kit</div>
            </button>
            <button
              onClick={() => handleQuickFill('654321')}
              className="p-3 bg-gray-900 hover:bg-gray-850 border border-gray-700 rounded-xl text-left transition-colors"
            >
              <div className="text-xs font-black text-amber-400">654321</div>
              <div className="text-[11px] text-gray-300 font-sans truncate">Medication</div>
            </button>
            <button
              onClick={() => handleQuickFill('999999')}
              className="p-3 bg-gray-900 hover:bg-gray-850 border border-gray-700 rounded-xl text-left transition-colors"
            >
              <div className="text-xs font-black text-rose-400">999999</div>
              <div className="text-[11px] text-gray-300 font-sans truncate">Invalid Code</div>
            </button>
          </div>
        </div>

        {/* Failed Attempt Counter & Reset */}
        <div className="flex items-center justify-between p-3.5 bg-gray-900/80 rounded-2xl border border-gray-800 mb-6">
          <div>
            <span className="text-xs text-gray-400">Failed Input Count: </span>
            <span className={clsx('font-bold', failedAttempts >= 3 ? 'text-rose-400' : 'text-emerald-400')}>
              {failedAttempts} / 3 {failedAttempts >= 3 && '(LOCKED OUT)'}
            </span>
          </div>
          <button
            onClick={resetFailedAttempts}
            className="px-3 py-1.5 rounded-lg bg-gray-800 hover:bg-gray-700 text-xs font-bold text-gray-200 border border-gray-600 flex items-center gap-1.5"
          >
            <RefreshCw className="w-3.5 h-3.5" />
            <span>Reset Counter</span>
          </button>
        </div>

        {/* Footer info */}
        <div className="flex items-center justify-between text-xs text-gray-400 pt-3 border-t border-gray-900">
          <span>Toggle: Press 'D' or Long-press logo</span>
          <button
            onClick={() => setIsDebugOpen(false)}
            className="px-4 py-2 rounded-xl bg-emerald-500 hover:bg-emerald-400 text-gray-950 font-bold text-xs uppercase tracking-wider"
          >
            Done
          </button>
        </div>
      </div>
    </div>
  );
};
