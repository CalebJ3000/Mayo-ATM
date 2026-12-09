import React, { useRef } from 'react';
import { useNavigate } from 'react-router-dom';
import { useKiosk } from '../context/KioskContext';
import { Shield, Sparkles, Touchpad, Package, Pill, ArrowRight, ShieldCheck, HeartPulse } from 'lucide-react';

export const IdleScreen = () => {
  const navigate = useNavigate();
  const { setIsDebugOpen, resetSession } = useKiosk();
  const longPressTimerRef = useRef(null);

  const handleScreenTap = () => {
    resetSession();
    navigate('/select-type');
  };

  const handleLogoTouchStart = (e) => {
    e.stopPropagation();
    longPressTimerRef.current = setTimeout(() => {
      setIsDebugOpen(true);
    }, 1200);
  };

  const handleLogoTouchEnd = (e) => {
    e.stopPropagation();
    if (longPressTimerRef.current) {
      clearTimeout(longPressTimerRef.current);
    }
  };

  return (
    <div
      onClick={handleScreenTap}
      className="relative w-full h-full min-h-[750px] bg-gradient-to-br from-white via-blue-50/40 to-indigo-50/50 flex flex-col justify-between p-8 sm:p-12 cursor-pointer select-none overflow-hidden"
    >
      {/* Background Decorative Graphic Elements */}
      <div className="absolute -top-32 -right-32 w-96 h-96 rounded-full bg-kiosk-blue/10 blur-3xl pointer-events-none" />
      <div className="absolute -bottom-32 -left-32 w-96 h-96 rounded-full bg-kiosk-green/10 blur-3xl pointer-events-none" />

      {/* Top Bar: Clinic Branding */}
      <div className="w-full flex items-center justify-between z-10">
        <div
          className="flex items-center gap-4 bg-white/90 backdrop-blur-md px-6 py-3.5 rounded-2xl border-2 border-kiosk-gray-border shadow-sm active:scale-98 transition-transform"
          onMouseDown={handleLogoTouchStart}
          onMouseUp={handleLogoTouchEnd}
          onTouchStart={handleLogoTouchStart}
          onTouchEnd={handleLogoTouchEnd}
          title="Long-press for Demo Debug Menu"
        >
          <div className="w-14 h-14 rounded-2xl bg-kiosk-blue text-white flex items-center justify-center shadow-lg shadow-kiosk-blue/25">
            <Shield className="w-8 h-8 stroke-[2.5]" />
          </div>
          <div>
            <div className="flex items-center gap-2">
              <span className="text-3xl font-black tracking-tight text-kiosk-dark">
                ATM <span className="text-kiosk-blue">MAYO</span>
              </span>
              <span className="px-3 py-1 rounded-full text-xs font-extrabold uppercase tracking-wider bg-kiosk-blue text-white">
                EXPRESS
              </span>
            </div>
            <p className="text-sm font-bold text-kiosk-gray mt-0.5 flex items-center gap-2">
              <HeartPulse className="w-4 h-4 text-rose-500" />
              Automated Clinic Dispenser & Diagnostic Hub
            </p>
          </div>
        </div>

        {/* Status Badge */}
        <div className="flex items-center gap-3 bg-white/95 px-5 py-3 rounded-2xl border border-kiosk-gray-border shadow-sm">
          <span className="relative flex h-3.5 w-3.5">
            <span className="animate-ping absolute inline-flex h-full w-full rounded-full bg-kiosk-green opacity-75"></span>
            <span className="relative inline-flex rounded-full h-3.5 w-3.5 bg-kiosk-green"></span>
          </span>
          <span className="text-sm font-extrabold uppercase tracking-wider text-kiosk-dark">
            Terminal Ready
          </span>
        </div>
      </div>

      {/* Center Main Stage: High Contrast "Touch Anywhere To Begin" Call To Action */}
      <div className="my-auto flex flex-col items-center justify-center text-center z-10 max-w-4xl mx-auto py-8">
        {/* Animated Touch Pulse Icon */}
        <div className="relative mb-8">
          <div className="absolute inset-0 rounded-full bg-kiosk-blue animate-pulse-ring opacity-40" />
          <div className="w-32 h-32 sm:w-36 sm:h-36 rounded-full bg-gradient-to-tr from-kiosk-blue to-blue-500 text-white flex items-center justify-center shadow-2xl shadow-kiosk-blue/40 border-4 border-white">
            <Touchpad className="w-16 h-16 sm:w-20 sm:h-20 animate-pulse stroke-[2]" />
          </div>
        </div>

        {/* Big High-Visibility Headlines */}
        <h1 className="text-5xl sm:text-6xl lg:text-7xl font-black text-kiosk-dark tracking-tight leading-none mb-4">
          Touch Anywhere <br className="hidden sm:inline" />
          <span className="text-kiosk-blue underline decoration-kiosk-blue/30 decoration-8 underline-offset-8">
            To Begin
          </span>
        </h1>

        <p className="text-xl sm:text-2xl font-bold text-kiosk-gray max-w-2xl mt-2">
          Collect your prescribed medication or pick up a diagnostic swab kit in seconds.
        </p>

        {/* Tap Button CTA Pill */}
        <div className="mt-8 flex items-center gap-3 bg-kiosk-blue text-white px-10 py-5 rounded-3xl shadow-xl shadow-kiosk-blue/30 text-2xl font-extrabold tracking-wide border-2 border-blue-400">
          <span>Tap Screen to Enter Code</span>
          <ArrowRight className="w-7 h-7 stroke-[3] animate-pulse" />
        </div>
      </div>

      {/* Bottom Service Cards & Demo Hints */}
      <div className="w-full grid grid-cols-1 md:grid-cols-2 gap-4 max-w-4xl mx-auto z-10">
        {/* Card 1: Diagnostic Kit */}
        <div className="bg-white/95 backdrop-blur-md rounded-2xl p-5 border-2 border-kiosk-gray-border shadow-sm flex items-center gap-4">
          <div className="w-14 h-14 rounded-xl bg-kiosk-blue-light text-kiosk-blue flex items-center justify-center flex-shrink-0">
            <Package className="w-8 h-8" />
          </div>
          <div>
            <h3 className="text-base font-extrabold text-kiosk-dark">Home Test Kits</h3>
            <p className="text-xs font-semibold text-kiosk-gray">
              Demo Code: <span className="font-mono font-bold text-kiosk-blue bg-blue-50 px-2 py-0.5 rounded border border-blue-200">123456</span>
            </p>
          </div>
        </div>

        {/* Card 2: Prescription Medication */}
        <div className="bg-white/95 backdrop-blur-md rounded-2xl p-5 border-2 border-kiosk-gray-border shadow-sm flex items-center gap-4">
          <div className="w-14 h-14 rounded-xl bg-amber-50 text-kiosk-amber flex items-center justify-center flex-shrink-0">
            <Pill className="w-8 h-8" />
          </div>
          <div>
            <h3 className="text-base font-extrabold text-kiosk-dark">Prescription Pickup</h3>
            <p className="text-xs font-semibold text-kiosk-gray">
              Demo Code: <span className="font-mono font-bold text-kiosk-amber bg-amber-50 px-2 py-0.5 rounded border border-amber-200">654321</span>
            </p>
          </div>
        </div>
      </div>
    </div>
  );
};
