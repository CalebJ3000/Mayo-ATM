import React from 'react';
import { Delete, Trash2 } from 'lucide-react';
import clsx from 'clsx';

// Optional Web Audio feedback for tactile touchscreen feel
const playTouchBeep = (freq = 440, type = 'sine') => {
  try {
    const AudioContext = window.AudioContext || window.webkitAudioContext;
    if (!AudioContext) return;
    const ctx = new AudioContext();
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(freq, ctx.currentTime);
    gain.gain.setValueAtTime(0.08, ctx.currentTime);
    gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.08);
    osc.connect(gain);
    gain.connect(ctx.destination);
    osc.start();
    osc.stop(ctx.currentTime + 0.08);
  } catch (e) {
    // Ignore audio error if user hasn't interacted
  }
};

export const Keypad = ({
  onKeyPress,
  onBackspace,
  onClear,
  disabled = false
}) => {
  const handleNumClick = (num) => {
    if (disabled) return;
    playTouchBeep(520, 'triangle');
    onKeyPress(num);
  };

  const handleBackspaceClick = () => {
    if (disabled) return;
    playTouchBeep(340, 'sine');
    onBackspace();
  };

  const handleClearClick = () => {
    if (disabled) return;
    playTouchBeep(280, 'sawtooth');
    onClear();
  };

  const keys = [
    { label: '1', sub: '' },
    { label: '2', sub: 'ABC' },
    { label: '3', sub: 'DEF' },
    { label: '4', sub: 'GHI' },
    { label: '5', sub: 'JKL' },
    { label: '6', sub: 'MNO' },
    { label: '7', sub: 'PQRS' },
    { label: '8', sub: 'TUV' },
    { label: '9', sub: 'WXYZ' },
  ];

  return (
    <div className="w-full max-w-md mx-auto select-none">
      <div className="grid grid-cols-3 gap-3 sm:gap-4">
        {keys.map((key) => (
          <button
            key={key.label}
            type="button"
            disabled={disabled}
            onClick={() => handleNumClick(key.label)}
            className={clsx(
              'touch-btn h-20 sm:h-22 rounded-2xl bg-white border-2 border-kiosk-gray-border shadow-sm',
              'flex flex-col items-center justify-center transition-all',
              'text-kiosk-dark font-extrabold text-3xl sm:text-4xl',
              'active:bg-kiosk-blue-light active:border-kiosk-blue active:text-kiosk-blue active:shadow-inner',
              'focus:outline-none focus:ring-4 focus:ring-kiosk-blue/20',
              disabled && 'opacity-40 cursor-not-allowed'
            )}
          >
            <span>{key.label}</span>
            {key.sub && (
              <span className="text-[10px] sm:text-xs font-bold text-kiosk-gray tracking-widest mt-[-2px]">
                {key.sub}
              </span>
            )}
          </button>
        ))}

        {/* Clear Button */}
        <button
          type="button"
          disabled={disabled}
          onClick={handleClearClick}
          className={clsx(
            'touch-btn h-20 sm:h-22 rounded-2xl bg-kiosk-red-light/80 border-2 border-kiosk-red/30 shadow-sm',
            'flex flex-col items-center justify-center transition-all',
            'text-kiosk-red font-bold text-lg sm:text-xl',
            'active:bg-kiosk-red active:text-white active:border-kiosk-red active:shadow-inner',
            'focus:outline-none focus:ring-4 focus:ring-kiosk-red/20',
            disabled && 'opacity-40 cursor-not-allowed'
          )}
          title="Clear all digits"
        >
          <Trash2 className="w-6 h-6 mb-1" />
          <span className="text-xs uppercase font-extrabold tracking-wider">Clear</span>
        </button>

        {/* 0 Key */}
        <button
          type="button"
          disabled={disabled}
          onClick={() => handleNumClick('0')}
          className={clsx(
            'touch-btn h-20 sm:h-22 rounded-2xl bg-white border-2 border-kiosk-gray-border shadow-sm',
            'flex flex-col items-center justify-center transition-all',
            'text-kiosk-dark font-extrabold text-3xl sm:text-4xl',
            'active:bg-kiosk-blue-light active:border-kiosk-blue active:text-kiosk-blue active:shadow-inner',
            'focus:outline-none focus:ring-4 focus:ring-kiosk-blue/20',
            disabled && 'opacity-40 cursor-not-allowed'
          )}
        >
          <span>0</span>
          <span className="text-[10px] sm:text-xs font-bold text-kiosk-gray tracking-widest mt-[-2px]">
            +
          </span>
        </button>

        {/* Backspace Button */}
        <button
          type="button"
          disabled={disabled}
          onClick={handleBackspaceClick}
          className={clsx(
            'touch-btn h-20 sm:h-22 rounded-2xl bg-kiosk-gray-light border-2 border-kiosk-gray-border shadow-sm',
            'flex flex-col items-center justify-center transition-all',
            'text-kiosk-dark font-bold text-lg sm:text-xl',
            'active:bg-kiosk-dark active:text-white active:border-kiosk-dark active:shadow-inner',
            'focus:outline-none focus:ring-4 focus:ring-kiosk-gray/20',
            disabled && 'opacity-40 cursor-not-allowed'
          )}
          title="Backspace"
        >
          <Delete className="w-7 h-7 mb-1" />
          <span className="text-xs uppercase font-extrabold tracking-wider">Delete</span>
        </button>
      </div>
    </div>
  );
};
