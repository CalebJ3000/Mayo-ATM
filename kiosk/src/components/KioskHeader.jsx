import React, { useState, useEffect, useRef } from 'react';
import { useNavigate, useLocation } from 'react-router-dom';
import { useKiosk } from '../context/KioskContext';
import { Shield, Clock, PhoneCall, XCircle } from 'lucide-react';

export const KioskHeader = () => {
  const navigate = useNavigate();
  const location = useLocation();
  const { kioskInfo, setIsDebugOpen, resetSession } = useKiosk();
  const [time, setTime] = useState('');
  const longPressTimerRef = useRef(null);

  useEffect(() => {
    const updateClock = () => {
      const now = new Date();
      setTime(
        now.toLocaleTimeString([], {
          hour: '2-digit',
          minute: '2-digit',
          second: '2-digit',
          hour12: true
        })
      );
    };
    updateClock();
    const interval = setInterval(updateClock, 1000);
    return () => clearInterval(interval);
  }, []);

  const handleTouchStart = () => {
    longPressTimerRef.current = setTimeout(() => {
      setIsDebugOpen(true);
    }, 1200);
  };

  const handleTouchEnd = () => {
    if (longPressTimerRef.current) {
      clearTimeout(longPressTimerRef.current);
    }
  };

  const isIdle = location.pathname === '/';

  const handleExitToIdle = () => {
    resetSession();
    navigate('/');
  };

  return (
    <header className="w-full bg-white border-b-2 border-kiosk-gray-border px-8 py-4 flex items-center justify-between shadow-sm z-30 select-none">
      {/* Brand & Kiosk Identity (Long-pressable for Debug) */}
      <div
        className="flex items-center gap-4 cursor-pointer active:opacity-80 transition-opacity"
        onMouseDown={handleTouchStart}
        onMouseUp={handleTouchEnd}
        onTouchStart={handleTouchStart}
        onTouchEnd={handleTouchEnd}
        title="Long-press for Debug Panel"
      >
        <div className="w-12 h-12 rounded-xl bg-kiosk-blue flex items-center justify-center text-white shadow-md shadow-kiosk-blue/20">
          <Shield className="w-7 h-7 stroke-[2.5]" />
        </div>
        <div>
          <div className="flex items-center gap-2">
            <span className="text-2xl font-extrabold tracking-tight text-kiosk-dark">
              ATM <span className="text-kiosk-blue">MAYO</span>
            </span>
            <span className="px-2.5 py-0.5 rounded-full text-xs font-bold uppercase tracking-wider bg-kiosk-blue-light text-kiosk-blue">
              Smart Kiosk
            </span>
          </div>
          <p className="text-xs font-semibold text-kiosk-gray flex items-center gap-1.5 mt-0.5">
            <span className="w-2 h-2 rounded-full bg-kiosk-green animate-pulse"></span>
            {kioskInfo.location} • <span className="text-kiosk-dark font-bold">{kioskInfo.kioskId}</span>
          </p>
        </div>
      </div>

      {/* Center Live Clock */}
      <div className="flex items-center gap-2.5 bg-kiosk-gray-light px-4 py-2 rounded-xl border border-kiosk-gray-border">
        <Clock className="w-5 h-5 text-kiosk-gray" />
        <span className="text-lg font-bold text-kiosk-dark font-mono tracking-wide">{time || '12:00:00 PM'}</span>
      </div>

      {/* Right Controls */}
      <div className="flex items-center gap-3">
        {!isIdle && (
          <button
            onClick={handleExitToIdle}
            className="touch-btn h-12 px-5 rounded-xl bg-kiosk-gray-light border-2 border-kiosk-gray-border text-kiosk-dark font-bold text-base flex items-center gap-2 hover:bg-gray-200 active:bg-gray-300"
          >
            <XCircle className="w-5 h-5 text-kiosk-gray" />
            <span>Cancel / Home</span>
          </button>
        )}

        <div className="hidden lg:flex items-center gap-2 bg-kiosk-blue-light/70 px-4 py-2 rounded-xl border border-kiosk-blue/20 text-kiosk-blue text-xs font-bold">
          <PhoneCall className="w-4 h-4" />
          <span>Support: {kioskInfo.supportPhone}</span>
        </div>
      </div>
    </header>
  );
};
