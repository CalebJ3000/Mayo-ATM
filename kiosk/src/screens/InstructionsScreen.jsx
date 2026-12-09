import React, { useState, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { useKiosk } from '../context/KioskContext';
import {
  QrCode,
  CheckCircle,
  Home,
  FileCheck2,
  Camera,
  Smartphone,
  Sparkles,
  ArrowRight,
  ShieldCheck
} from 'lucide-react';

export const InstructionsScreen = () => {
  const navigate = useNavigate();
  const { resetSession, activeItem, kioskInfo } = useKiosk();
  const [countdown, setCountdown] = useState(45);

  useEffect(() => {
    const timer = setInterval(() => {
      setCountdown((prev) => {
        if (prev <= 1) {
          clearInterval(timer);
          resetSession();
          navigate('/');
          return 0;
        }
        return prev - 1;
      });
    }, 1000);

    return () => clearInterval(timer);
  }, [navigate, resetSession]);

  const handleFinish = () => {
    resetSession();
    navigate('/');
  };

  const steps = [
    {
      number: '1',
      title: 'Take Test Kit Home',
      desc: 'Carefully take your sealed swab package home. Store at room temperature until ready to test.',
      icon: Home,
      color: 'bg-blue-500'
    },
    {
      number: '2',
      title: 'Follow Swab Guide',
      desc: 'Open the sterile swab and sample buffer tube. Follow the enclosed illustrated booklet for collection.',
      icon: FileCheck2,
      color: 'bg-indigo-500'
    },
    {
      number: '3',
      title: 'Upload Results in App',
      desc: 'Scan your completed cassette with your smartphone camera in the ATM Health App for instant nurse review.',
      icon: Camera,
      color: 'bg-kiosk-green'
    }
  ];

  return (
    <div className="w-full h-full flex flex-col justify-between p-6 sm:p-10 max-w-6xl mx-auto select-none">
      {/* Top Banner */}
      <div className="text-center">
        <div className="inline-flex items-center gap-2 bg-kiosk-green-light border border-kiosk-green text-kiosk-green px-4 py-1.5 rounded-full text-xs font-black uppercase tracking-wider mb-2">
          <CheckCircle className="w-4 h-4" />
          Test Kit Successfully Collected
        </div>
        <h1 className="text-4xl sm:text-5xl font-black text-kiosk-dark tracking-tight">
          Next Steps & Instructions
        </h1>
        <p className="text-lg sm:text-xl font-bold text-kiosk-gray mt-1">
          Take your kit home, perform the test, and upload results for rapid clinical review.
        </p>
      </div>

      {/* Main Grid: Left 3 Steps, Right QR Code Graphic */}
      <div className="my-auto grid grid-cols-1 lg:grid-cols-12 gap-8 items-center max-w-5xl mx-auto w-full">
        {/* Left 3-Step Guide */}
        <div className="lg:col-span-7 space-y-4">
          {steps.map((step) => {
            const Icon = step.icon;
            return (
              <div
                key={step.number}
                className="bg-white rounded-2xl p-5 border-2 border-kiosk-gray-border shadow-sm flex items-start gap-4"
              >
                <div className={`w-12 h-12 rounded-xl ${step.color} text-white flex items-center justify-center font-black text-xl flex-shrink-0 shadow-md`}>
                  {step.number}
                </div>
                <div>
                  <h3 className="text-lg font-black text-kiosk-dark flex items-center gap-2">
                    {step.title}
                  </h3>
                  <p className="text-sm font-bold text-kiosk-gray mt-1 leading-relaxed">
                    {step.desc}
                  </p>
                </div>
              </div>
            );
          })}
        </div>

        {/* Right: Modern QR Code Card Graphic */}
        <div className="lg:col-span-5 flex flex-col items-center">
          <div className="w-full bg-slate-900 text-white rounded-3xl p-6 sm:p-8 border-4 border-slate-700 shadow-2xl flex flex-col items-center text-center">
            <div className="inline-flex items-center gap-1.5 text-xs font-extrabold uppercase tracking-widest text-cyan-400 mb-3 bg-cyan-950/80 px-3 py-1 rounded-full border border-cyan-700/50">
              <Smartphone className="w-3.5 h-3.5" /> Mobile Companion
            </div>

            <h3 className="text-xl font-black text-white">ATM Health App</h3>
            <p className="text-xs text-slate-300 font-medium mt-1 mb-4">
              Scan with phone camera to download app or jump directly to test upload
            </p>

            {/* High-Contrast Crisp Mock QR Graphic */}
            <div className="bg-white p-4 rounded-2xl shadow-xl border-4 border-slate-200">
              <svg
                viewBox="0 0 100 100"
                className="w-40 h-40 sm:w-44 sm:h-44 text-slate-900 fill-current"
              >
                {/* Simulated Stylized QR Code Pattern */}
                <rect x="0" y="0" width="30" height="30" rx="4" />
                <rect x="5" y="5" width="20" height="20" fill="white" rx="2" />
                <rect x="9" y="9" width="12" height="12" rx="1" />

                <rect x="70" y="0" width="30" height="30" rx="4" />
                <rect x="75" y="5" width="20" height="20" fill="white" rx="2" />
                <rect x="79" y="9" width="12" height="12" rx="1" />

                <rect x="0" y="70" width="30" height="30" rx="4" />
                <rect x="5" y="75" width="20" height="20" fill="white" rx="2" />
                <rect x="9" y="79" width="12" height="12" rx="1" />

                {/* Inner Data Cells */}
                <rect x="36" y="8" width="8" height="8" />
                <rect x="48" y="8" width="6" height="6" />
                <rect x="58" y="8" width="6" height="12" />
                <rect x="36" y="22" width="14" height="6" />
                <rect x="8" y="36" width="16" height="6" />
                <rect x="28" y="36" width="6" height="18" />
                <rect x="38" y="36" width="12" height="12" />
                <rect x="56" y="36" width="8" height="8" />
                <rect x="68" y="36" width="14" height="6" />
                <rect x="86" y="36" width="6" height="18" />
                <rect x="8" y="48" width="8" height="8" />
                <rect x="20" y="48" width="6" height="16" />
                <rect x="56" y="48" width="16" height="6" />
                <rect x="76" y="48" width="6" height="8" />
                <rect x="38" y="54" width="8" height="14" />
                <rect x="50" y="58" width="18" height="6" />
                <rect x="72" y="60" width="10" height="8" />
                <rect x="36" y="72" width="18" height="8" />
                <rect x="58" y="72" width="8" height="18" />
                <rect x="70" y="72" width="14" height="6" />
                <rect x="88" y="72" width="6" height="16" />
                <rect x="36" y="86" width="8" height="6" />
                <rect x="48" y="84" width="6" height="8" />
                <rect x="70" y="84" width="12" height="8" />
              </svg>
            </div>

            <span className="text-[11px] font-mono text-cyan-400 mt-3">
              app.mayo.atm/test-upload
            </span>
          </div>
        </div>
      </div>

      {/* Done Button with Countdown */}
      <div className="flex flex-col sm:flex-row items-center justify-between gap-4 max-w-5xl mx-auto w-full pt-4 border-t border-kiosk-gray-border">
        <div className="text-xs font-bold text-kiosk-gray">
          Session will auto-reset in <span className="font-mono text-kiosk-blue font-black">{countdown}s</span>
        </div>

        <button
          type="button"
          onClick={handleFinish}
          className="touch-btn h-18 px-12 rounded-2xl bg-kiosk-blue hover:bg-kiosk-blue-dark text-white font-black text-2xl tracking-wide flex items-center justify-center gap-3 shadow-xl shadow-kiosk-blue/30 border-2 border-blue-400 active:scale-[0.98] w-full sm:w-auto"
        >
          <span>Done / Finish</span>
          <ArrowRight className="w-7 h-7 stroke-[3]" />
        </button>
      </div>
    </div>
  );
};
