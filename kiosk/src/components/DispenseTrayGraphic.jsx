import React from 'react';
import { ArrowDown, PackageCheck, Pill, Sparkles, CheckCircle2 } from 'lucide-react';
import clsx from 'clsx';

export const DispenseTrayGraphic = ({ itemType = 'TEST_KIT', itemName = '', isOpen = true }) => {
  const isMedication = itemType === 'MEDICATION';

  return (
    <div className="w-full max-w-2xl mx-auto flex flex-col items-center">
      {/* Animated Pulsing Down Arrows */}
      <div className="flex items-center gap-3 text-kiosk-green font-extrabold text-lg sm:text-xl uppercase tracking-widest mb-3 animate-bounce">
        <ArrowDown className="w-6 h-6 stroke-[3]" />
        <span>Collect item in tray below</span>
        <ArrowDown className="w-6 h-6 stroke-[3]" />
      </div>

      {/* Realistic Kiosk Dispenser Bay Graphic */}
      <div className="w-full bg-slate-900 rounded-3xl p-4 sm:p-6 border-4 border-slate-700 shadow-2xl relative overflow-hidden">
        {/* Top Status LED Bar */}
        <div className="flex items-center justify-between px-3 py-1.5 mb-3 bg-slate-800/80 rounded-xl border border-slate-700">
          <div className="flex items-center gap-2">
            <span className="w-3 h-3 rounded-full bg-kiosk-green animate-pulse shadow-lg shadow-kiosk-green/50" />
            <span className="text-xs font-mono font-bold text-slate-300 uppercase tracking-wider">
              TRAY STATUS: UNLOCKED & READY
            </span>
          </div>
          <span className="text-xs font-mono text-kiosk-green font-bold flex items-center gap-1">
            <CheckCircle2 className="w-3.5 h-3.5" /> SECURE DISPENSE
          </span>
        </div>

        {/* Illuminated Recessed Tray Slot */}
        <div className="w-full h-44 sm:h-52 bg-gradient-to-b from-slate-950 to-slate-900 rounded-2xl border-2 border-slate-800 relative flex items-center justify-center p-4 shadow-inner overflow-hidden">
          {/* Backlight Ambient Glow */}
          <div className="absolute inset-0 bg-kiosk-blue/10 pointer-events-none" />
          <div className="absolute bottom-0 inset-x-0 h-1/2 bg-gradient-to-t from-kiosk-green/20 to-transparent pointer-events-none" />

          {/* Tray Roll-Up Door (Simulated Opening) */}
          <div
            className={clsx(
              'absolute inset-0 bg-slate-800/95 border-b-4 border-slate-600 flex flex-col justify-end transition-all duration-1000 ease-out z-10',
              isOpen ? '-translate-y-full opacity-0' : 'translate-y-0 opacity-100'
            )}
          >
            <div className="w-full h-4 bg-slate-700 stripe-pattern" />
          </div>

          {/* Dispensed Item Payload Visualization */}
          <div className="relative z-20 flex items-center gap-6 animate-tray-slide">
            {isMedication ? (
              // Pill Bottle Visual
              <div className="flex items-center gap-4 bg-white/95 rounded-2xl p-4 sm:p-5 shadow-2xl border-2 border-white/80 max-w-md">
                <div className="w-16 h-16 sm:w-18 sm:h-18 rounded-2xl bg-amber-500 text-white flex items-center justify-center shadow-lg shadow-amber-500/30 flex-shrink-0">
                  <Pill className="w-10 h-10 stroke-[2.5]" />
                </div>
                <div>
                  <div className="flex items-center gap-1.5 text-xs font-extrabold uppercase text-amber-700 tracking-wider">
                    <Sparkles className="w-3.5 h-3.5" /> Sealed Prescription
                  </div>
                  <h4 className="text-base sm:text-lg font-extrabold text-slate-900 leading-tight">
                    {itemName || 'Prescription Medication'}
                  </h4>
                  <p className="text-xs font-semibold text-slate-500 mt-1">Safety Cap Locked • 100% Inspected</p>
                </div>
              </div>
            ) : (
              // Test Kit Visual
              <div className="flex items-center gap-4 bg-white/95 rounded-2xl p-4 sm:p-5 shadow-2xl border-2 border-white/80 max-w-md">
                <div className="w-16 h-16 sm:w-18 sm:h-18 rounded-2xl bg-kiosk-blue text-white flex items-center justify-center shadow-lg shadow-kiosk-blue/30 flex-shrink-0">
                  <PackageCheck className="w-10 h-10 stroke-[2.5]" />
                </div>
                <div>
                  <div className="flex items-center gap-1.5 text-xs font-extrabold uppercase text-kiosk-blue tracking-wider">
                    <Sparkles className="w-3.5 h-3.5" /> Sterile Diagnostic Kit
                  </div>
                  <h4 className="text-base sm:text-lg font-extrabold text-slate-900 leading-tight">
                    {itemName || 'Swab Test Kit'}
                  </h4>
                  <p className="text-xs font-semibold text-slate-500 mt-1">Sterile Seal Intact • Single Use</p>
                </div>
              </div>
            )}
          </div>
        </div>

        {/* Physical Grab Handle / Lip indicator */}
        <div className="mt-3 flex items-center justify-center">
          <div className="w-40 h-2 bg-slate-700 rounded-full" />
        </div>
      </div>
    </div>
  );
};
