import React, { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useKiosk } from '../context/KioskContext';
import { CodeDisplay } from '../components/CodeDisplay';
import { Keypad } from '../components/Keypad';
import {
  AlertCircle,
  ArrowRight,
  RotateCcw,
  ShieldAlert,
  TestTubes,
  Pill,
  RefreshCw,
  ArrowLeft,
  Loader2,
} from 'lucide-react';
import clsx from 'clsx';

export const CodeEntryScreen = () => {
  const navigate = useNavigate();
  const {
    currentCode,
    setCurrentCode,
    pickupType,
    setPickupType,
    validateCode,
    failedAttempts,
    resetFailedAttempts,
    setActiveItem,
    kioskInfo,
  } = useKiosk();

  const [isShaking, setIsShaking] = useState(false);
  const [errorMessage, setErrorMessage] = useState('');
  const [errorReason, setErrorReason] = useState(null); // 'wrong_type' | 'not_found'
  const [isValidating, setIsValidating] = useState(false);

  const isTestKit = pickupType === 'test_kit';

  const handleKeyPress = (num) => {
    if (currentCode.length < 6) {
      const nextCode = currentCode + num;
      setCurrentCode(nextCode);
      if (errorMessage) {
        setErrorMessage('');
        setErrorReason(null);
      }
    }
  };

  const handleBackspace = () => {
    if (currentCode.length > 0) {
      setCurrentCode(currentCode.slice(0, -1));
      if (errorMessage) {
        setErrorMessage('');
        setErrorReason(null);
      }
    }
  };

  const handleClear = () => {
    setCurrentCode('');
    if (errorMessage) {
      setErrorMessage('');
      setErrorReason(null);
    }
  };

  const handleStartOver = () => {
    setCurrentCode('');
    setErrorMessage('');
    setErrorReason(null);
    resetFailedAttempts();
    navigate('/select-type');
  };

  const handleSwitchCategory = () => {
    const newType = isTestKit ? 'medication' : 'test_kit';
    setPickupType(newType);
    setErrorMessage('');
    setErrorReason(null);
  };

  const handleSubmit = async () => {
    if (currentCode.length !== 6 || isValidating) return;

    setIsValidating(true);
    setErrorMessage('');
    setErrorReason(null);

    try {
      const result = await validateCode(currentCode, pickupType);
      setIsValidating(false);

      if (result.success) {
        const item = result.item;
        setActiveItem(item);

        if (item && item.type === 'MEDICATION') {
          navigate('/medication-confirm');
        } else {
          navigate('/dispensing');
        }
      } else if (result.reason === 'admin') {
        setCurrentCode('');
        navigate('/service');
      } else {
        setIsShaking(true);
        setErrorReason(result.reason);

        if (result.reason === 'offline') {
          setErrorMessage('Machine offline, try again');
        } else if (result.reason === 'wrong_type') {
          setErrorMessage('This code is for a different pickup type.');
        } else if (result.reason === 'already_dispensed') {
          setErrorMessage('This prescription has already been dispensed.');
        } else if (result.reason === 'not_stocked') {
          setErrorMessage(result.message || 'This item is not stocked in this machine.');
        } else if (result.reason === 'rate_limited') {
          setErrorMessage(result.message || 'Too many attempts from this terminal. Please wait 5 minutes.');
        } else {
          setErrorMessage('Invalid or expired code. Please verify your 6-digit code and try again.');
        }

        setTimeout(() => {
          setIsShaking(false);
          // If not wrong_type, clear the code for next attempt
          if (result.reason !== 'wrong_type') {
            setCurrentCode('');
          }
        }, 800);
      }
    } catch (err) {
      setIsValidating(false);
      setIsShaking(true);
      setErrorMessage('Unable to validate code at this time. Please retry.');
      setTimeout(() => setIsShaking(false), 800);
    }
  };

  const isLockedOut = failedAttempts >= 3;

  return (
    <div className="w-full h-full flex flex-col justify-between p-6 sm:p-10 max-w-7xl mx-auto select-none">
      {/* Top Bar with Category Badge and Change Category Button */}
      <div className="flex items-center justify-between mb-2">
        <button
          type="button"
          onClick={() => navigate('/select-type')}
          className="touch-btn flex items-center gap-2 px-4 py-2.5 rounded-2xl bg-white border border-kiosk-gray-border text-kiosk-gray font-bold text-sm hover:bg-slate-50 active:scale-98 transition-all"
        >
          <ArrowLeft className="w-4 h-4 text-kiosk-gray" />
          <span>Change Type</span>
        </button>

        {/* Selected Category Pill */}
        <div
          className={clsx(
            'flex items-center gap-2.5 px-4 py-2 rounded-2xl border font-black text-sm uppercase tracking-wider shadow-sm transition-all',
            isTestKit
              ? 'bg-blue-50 text-kiosk-blue border-blue-200'
              : 'bg-amber-50 text-amber-700 border-amber-200'
          )}
        >
          {isTestKit ? (
            <TestTubes className="w-4 h-4 text-kiosk-blue" />
          ) : (
            <Pill className="w-4 h-4 text-amber-600" />
          )}
          <span>Selected: {isTestKit ? 'Test kit pickup' : 'Medication pickup'}</span>
        </div>
      </div>

      {/* Top Header info */}
      <div className="text-center mb-4">
        <h1 className="text-4xl sm:text-5xl font-black text-kiosk-dark tracking-tight">
          Enter your 6-digit {isTestKit ? 'test kit' : 'medication'} code
        </h1>
        <p className="text-lg sm:text-xl font-bold text-kiosk-gray mt-1">
          Type the 6-digit PIN sent via SMS or displayed in your ATM Health App
        </p>
      </div>

      {/* Main Kiosk Content Area (Two Columns in Landscape) */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-8 items-center my-auto">
        {/* Left Column: Code Display, Feedback, Submit Button */}
        <div className="lg:col-span-6 flex flex-col items-center justify-center space-y-6">
          {/* 6-Digit Display */}
          <div className="w-full flex flex-col items-center">
            <CodeDisplay
              code={currentCode}
              isShaking={isShaking}
              error={!!errorMessage}
            />
          </div>

          {/* Feedback & Error Banner */}
          {errorMessage && (
            <div className="w-full max-w-md bg-kiosk-red-light border-2 border-kiosk-red text-kiosk-red rounded-2xl p-4 flex flex-col gap-2.5 animate-in fade-in slide-in-from-top-2 duration-150 shadow-md">
              <div className="flex items-center gap-3">
                <AlertCircle className="w-6 h-6 flex-shrink-0" />
                <div className="text-sm font-extrabold leading-tight">
                  {errorMessage}
                  <div className="text-xs font-semibold mt-0.5">
                    Remaining attempts: {3 - failedAttempts} of 3
                  </div>
                </div>
              </div>

              {/* Quick switch button if user picked the wrong category */}
              {errorReason === 'wrong_type' && (
                <button
                  type="button"
                  onClick={handleSwitchCategory}
                  className="touch-btn mt-1 w-full py-2.5 px-4 rounded-xl bg-kiosk-red text-white font-black text-xs uppercase tracking-wider flex items-center justify-center gap-2 hover:bg-rose-700 active:scale-98 transition-all"
                >
                  <RefreshCw className="w-3.5 h-3.5" />
                  <span>Switch to {isTestKit ? 'Medication' : 'Test kit'} pickup & retry</span>
                </button>
              )}
            </div>
          )}

          {/* Action Button: Enter / Submit */}
          {!isLockedOut && (
            <div className="w-full max-w-md">
              <button
                type="button"
                onClick={handleSubmit}
                disabled={currentCode.length !== 6 || isValidating}
                className={clsx(
                  'touch-btn w-full h-20 rounded-2xl font-black text-2xl tracking-wide flex items-center justify-center gap-3 transition-all',
                  currentCode.length === 6 && !isValidating
                    ? isTestKit
                      ? 'bg-kiosk-blue text-white shadow-xl shadow-kiosk-blue/30 border-2 border-blue-400 active:bg-kiosk-blue-dark active:scale-[0.98]'
                      : 'bg-amber-600 text-white shadow-xl shadow-amber-600/30 border-2 border-amber-400 active:bg-amber-700 active:scale-[0.98]'
                    : 'bg-kiosk-gray-light text-kiosk-gray/50 border-2 border-kiosk-gray-border cursor-not-allowed opacity-70'
                )}
              >
                {isValidating ? (
                  <>
                    <Loader2 className="w-7 h-7 animate-spin text-white" />
                    <span>Validating Code...</span>
                  </>
                ) : (
                  <>
                    <span>Confirm & Dispense</span>
                    <ArrowRight className="w-7 h-7 stroke-[3]" />
                  </>
                )}
              </button>
            </div>
          )}
        </div>

        {/* Right Column: Touch Keypad or 3-Strike Lockout Card */}
        <div className="lg:col-span-6 flex flex-col items-center justify-center">
          {isLockedOut ? (
            // 3-Strike Staff Assistance Lockout Card
            <div className="w-full max-w-md bg-white border-4 border-kiosk-red rounded-3xl p-8 shadow-2xl text-center flex flex-col items-center space-y-5 animate-in zoom-in-95 duration-200">
              <div className="w-20 h-20 rounded-full bg-kiosk-red-light text-kiosk-red flex items-center justify-center shadow-lg shadow-kiosk-red/20">
                <ShieldAlert className="w-12 h-12 stroke-[2.5]" />
              </div>

              <div>
                <h3 className="text-2xl font-black text-kiosk-dark">
                  Multiple Incorrect Attempts
                </h3>
                <p className="text-base font-bold text-kiosk-gray mt-2 leading-relaxed">
                  For your patient safety and security, automated dispensing has been locked.
                </p>
                <div className="mt-4 p-3 bg-kiosk-red-light/60 rounded-xl border border-kiosk-red/20 text-kiosk-red font-black text-sm">
                  Please see a clinic staff member for manual assistance.
                </div>
              </div>

              <div className="w-full pt-2">
                <button
                  type="button"
                  onClick={handleStartOver}
                  className="touch-btn w-full h-16 rounded-2xl bg-kiosk-dark text-white font-extrabold text-lg flex items-center justify-center gap-2 shadow-md hover:bg-black active:scale-[0.98]"
                >
                  <RotateCcw className="w-5 h-5" />
                  <span>Start Over</span>
                </button>
              </div>
            </div>
          ) : (
            // Active Touch Keypad
            <Keypad
              onKeyPress={handleKeyPress}
              onBackspace={handleBackspace}
              onClear={handleClear}
              disabled={isLockedOut || isValidating}
            />
          )}
        </div>
      </div>

      {/* Bottom Footer Guidelines */}
      <div className="flex items-center justify-between text-xs font-bold text-kiosk-gray pt-4 border-t border-kiosk-gray-border">
        <span>Kiosk Security: Single-Use Encrypted Codes Only</span>
        <span>Need Help? Call Staff at {kioskInfo.supportPhone} ({kioskInfo.supportExtension})</span>
      </div>
    </div>
  );
};
