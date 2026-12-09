import React from 'react';
import clsx from 'clsx';

export const CodeDisplay = ({ code = '', isShaking = false, maxLength = 6, error = false }) => {
  const digits = Array.from({ length: maxLength }, (_, i) => code[i] || '');
  const activeIndex = code.length < maxLength ? code.length : maxLength - 1;

  return (
    <div
      className={clsx(
        'flex items-center justify-center gap-3 sm:gap-4 transition-all',
        isShaking && 'animate-shake'
      )}
    >
      {digits.map((digit, index) => {
        const isFilled = digit !== '';
        const isCurrent = index === activeIndex && !isFilled;

        return (
          <div
            key={index}
            className={clsx(
              'w-16 h-20 sm:w-20 sm:h-24 rounded-2xl flex flex-col items-center justify-center transition-all duration-150',
              'border-4 font-mono text-4xl sm:text-5xl font-extrabold select-none shadow-sm',
              // Error state
              error
                ? 'border-kiosk-red bg-kiosk-red-light text-kiosk-red'
                : isFilled
                ? 'border-kiosk-blue bg-kiosk-blue-light text-kiosk-blue shadow-md shadow-kiosk-blue/10 scale-[1.02]'
                : isCurrent
                ? 'border-kiosk-blue/60 bg-white text-kiosk-dark shadow-inner ring-4 ring-kiosk-blue/20'
                : 'border-kiosk-gray-border bg-kiosk-gray-light text-kiosk-gray/40'
            )}
          >
            {isFilled ? (
              <span className="animate-in fade-in zoom-in duration-100">{digit}</span>
            ) : (
              <div
                className={clsx(
                  'w-3 h-3 rounded-full',
                  isCurrent ? 'bg-kiosk-blue animate-pulse' : 'bg-kiosk-gray-border'
                )}
              />
            )}
          </div>
        );
      })}
    </div>
  );
};
