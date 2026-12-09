import React, { useState, useEffect, useRef } from 'react';
import { useNavigate } from 'react-router-dom';
import { useKiosk } from '../context/KioskContext';
import { DispenseTrayGraphic } from '../components/DispenseTrayGraphic';
import {
  Cog,
  CheckCircle2,
  AlertTriangle,
  RotateCcw,
  ArrowRight,
  Sparkles,
  PhoneCall,
  ShieldCheck,
  Check
} from 'lucide-react';
import clsx from 'clsx';

export const DispensingScreen = () => {
  const navigate = useNavigate();
  const {
    activeItem,
    forceDispenseResult,
    setLastDispenseStatus,
    resetSession,
    dispenseItem,
    kioskInfo
  } = useKiosk();
  const startedRef = useRef(false);

  // 'DISPENSING' | 'SUCCESS' | 'JAM_ERROR'
  const [dispenseState, setDispenseState] = useState('DISPENSING');
  const [progress, setProgress] = useState(0);
  const [stepText, setStepText] = useState('Initializing mechanical dispenser...');

  const item = activeItem || {
    type: 'TEST_KIT',
    itemName: 'Rapid PCR Respiratory Swab Test Kit',
    itemCategory: 'Diagnostic Kit',
    patientName: 'Alex Morgan'
  };

  const isTestKit = item.type === 'TEST_KIT';
  const isMedication = item.type === 'MEDICATION';

  useEffect(() => {
    // React StrictMode runs effects twice in dev: never send two dispense requests.
    if (startedRef.current) return;
    startedRef.current = true;

    // Progress bar creeps toward 90% while the servo spins; the real result finishes it.
    const interval = setInterval(() => {
      setProgress((prev) => {
        if (prev < 30) {
          setStepText('Selecting the dispenser...');
          return prev + 3;
        } else if (prev < 60) {
          setStepText('Pushing your item out of the rack...');
          return prev + 1.5;
        } else if (prev < 90) {
          setStepText('Waiting for the item to drop into the collection bay...');
          return prev + 0.5;
        }
        return prev;
      });
    }, 150);

    const finish = (ok) => {
      clearInterval(interval);
      setProgress(100);
      setDispenseState(ok ? 'SUCCESS' : 'JAM_ERROR');
      setLastDispenseStatus(ok ? 'SUCCESS' : 'JAM');
    };

    // Debug panel overrides skip the hardware entirely.
    if (forceDispenseResult === 'FORCE_JAM') {
      setTimeout(() => finish(false), 1500);
    } else if (forceDispenseResult === 'FORCE_SUCCESS') {
      setTimeout(() => finish(true), 1500);
    } else {
      dispenseItem(item.code, isTestKit ? 'test_kit' : 'medication').then((r) => finish(!!(r && r.success)));
    }

    return () => clearInterval(interval);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const handleDone = () => {
    if (isTestKit) {
      navigate('/instructions');
    } else {
      resetSession();
      navigate('/');
    }
  };

  const handleStartOver = () => {
    resetSession();
    navigate('/');
  };

  return (
    <div className="w-full h-full flex flex-col justify-between p-6 sm:p-10 max-w-6xl mx-auto select-none">
      {/* 1. DISPENSING PROGRESS STATE */}
      {dispenseState === 'DISPENSING' && (
        <div className="my-auto flex flex-col items-center justify-center text-center space-y-8 max-w-3xl mx-auto">
          {/* Mechanical Spinning Gear Indicator */}
          <div className="relative">
            <div className="w-36 h-36 rounded-3xl bg-blue-50 border-4 border-kiosk-blue/30 flex items-center justify-center shadow-xl">
              <Cog className="w-20 h-20 text-kiosk-blue animate-gear-spin stroke-[2]" />
            </div>
            <div className="absolute -top-2 -right-2 w-8 h-8 rounded-full bg-kiosk-blue text-white flex items-center justify-center font-bold text-xs animate-ping" />
          </div>

          <div>
            <div className="inline-flex items-center gap-2 bg-kiosk-green-light border border-kiosk-green text-kiosk-green px-4 py-1.5 rounded-full text-xs font-black uppercase tracking-wider mb-3">
              <ShieldCheck className="w-4 h-4" />
              Code Accepted • Authentication Verified
            </div>
            <h1 className="text-4xl sm:text-5xl font-black text-kiosk-dark tracking-tight">
              Dispensing your {isTestKit ? 'Test Kit' : 'Prescription Medication'}...
            </h1>
            <p className="text-xl font-bold text-kiosk-gray mt-2">{stepText}</p>
          </div>

          {/* Large Touchscreen Progress Bar */}
          <div className="w-full space-y-2">
            <div className="w-full h-8 bg-kiosk-gray-light rounded-full border-2 border-kiosk-gray-border p-1 overflow-hidden shadow-inner">
              <div
                className="h-full bg-gradient-to-r from-kiosk-blue to-blue-500 rounded-full transition-all duration-200 ease-out shadow-sm"
                style={{ width: `${progress}%` }}
              />
            </div>
            <div className="flex justify-between text-xs font-mono font-bold text-kiosk-gray px-1">
              <span>MECHANICAL DISPENSER ACTIVE</span>
              <span>{Math.min(progress, 100)}%</span>
            </div>
          </div>
        </div>
      )}

      {/* 2. SUCCESSFUL DISPENSE STATE */}
      {dispenseState === 'SUCCESS' && (
        <div className="my-auto flex flex-col items-center justify-center space-y-6 w-full animate-in fade-in zoom-in-95 duration-200">
          {/* Header Message */}
          <div className="text-center">
            <div className="inline-flex items-center gap-2 bg-kiosk-green-light border-2 border-kiosk-green text-kiosk-green px-5 py-2 rounded-full text-sm font-black uppercase tracking-wider mb-2 shadow-sm">
              <CheckCircle2 className="w-5 h-5 stroke-[2.5]" />
              Dispense Complete
            </div>
            <h1 className="text-4xl sm:text-5xl font-black text-kiosk-dark tracking-tight">
              Please collect your {isTestKit ? 'test kit' : 'medication'} below
            </h1>
            <p className="text-lg sm:text-xl font-bold text-kiosk-gray mt-1">
              The motorized door is open. Please retrieve all items from the collection bay.
            </p>
          </div>

          {/* Physical Kiosk Dispense Tray Graphic Illustration */}
          <div className="w-full">
            <DispenseTrayGraphic
              itemType={item.type}
              itemName={item.itemName}
              isOpen={true}
            />
          </div>

          {/* Primary Action Button */}
          <div className="w-full max-w-md pt-2">
            <button
              type="button"
              onClick={handleDone}
              className="touch-btn w-full h-20 rounded-2xl bg-kiosk-blue hover:bg-kiosk-blue-dark text-white font-black text-2xl tracking-wide flex items-center justify-center gap-3 shadow-xl shadow-kiosk-blue/30 border-2 border-blue-400 active:scale-[0.98]"
            >
              <span>{isTestKit ? 'Next: View Instructions' : 'Done / Finish Pickup'}</span>
              <ArrowRight className="w-7 h-7 stroke-[3]" />
            </button>
          </div>
        </div>
      )}

      {/* 3. JAM / DISPENSING ERROR STATE  */}
      {dispenseState === 'JAM_ERROR' && (
        <div className="my-auto flex flex-col items-center justify-center text-center space-y-6 max-w-2xl mx-auto w-full animate-in zoom-in-95 duration-200">
          {/* Large Error Icon */}
          <div className="w-24 h-24 rounded-3xl bg-kiosk-red-light border-4 border-kiosk-red text-kiosk-red flex items-center justify-center shadow-2xl shadow-kiosk-red/30">
            <AlertTriangle className="w-14 h-14 stroke-[2.5] animate-pulse" />
          </div>

          <div>
            <span className="px-4 py-1 rounded-full text-xs font-black uppercase tracking-wider bg-kiosk-red text-white">
              Hardware Jam Alert
            </span>
            <h1 className="text-4xl sm:text-5xl font-black text-kiosk-dark tracking-tight mt-2">
              Dispensing Error
            </h1>
            <p className="text-xl font-bold text-kiosk-gray mt-2 leading-relaxed">
              The internal mechanical chute encountered a dispenser obstruction.
            </p>
          </div>

          {/* Error Details Card */}
          <div className="w-full bg-kiosk-red-light/50 border-2 border-kiosk-red/40 rounded-2xl p-6 text-left space-y-3">
            <div className="flex items-center gap-3 text-kiosk-red font-black text-base">
              <PhoneCall className="w-5 h-5 flex-shrink-0" />
              <span>Please Contact Immediate Support:</span>
            </div>
            <div className="bg-white p-4 rounded-xl border border-kiosk-red/20 font-mono text-lg font-black text-kiosk-dark flex items-center justify-between">
              <span>{kioskInfo.supportPhone} ({kioskInfo.supportExtension})</span>
              <span className="text-xs font-sans text-kiosk-gray uppercase">Toll-Free 24/7</span>
            </div>
            <p className="text-xs font-bold text-kiosk-gray leading-normal">
              Your pickup code has not been charged or invalidated. An on-duty attendant at Station 2 has also been alerted.
            </p>
          </div>

          {/* Start Over Button */}
          <div className="w-full max-w-md pt-2">
            <button
              type="button"
              onClick={handleStartOver}
              className="touch-btn w-full h-18 rounded-2xl bg-kiosk-dark text-white font-extrabold text-xl flex items-center justify-center gap-3 shadow-lg active:scale-[0.98]"
            >
              <RotateCcw className="w-6 h-6" />
              <span>Start Over / Return Home</span>
            </button>
          </div>
        </div>
      )}

      {/* Footer support indicator */}
      <div className="text-center text-xs font-bold text-kiosk-gray pt-4 border-t border-kiosk-gray-border">
        {kioskInfo.location} • Automated Terminal {kioskInfo.kioskId}
      </div>
    </div>
  );
};
