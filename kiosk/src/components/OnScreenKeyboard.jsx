import React, { useState } from 'react';
import { Delete, ArrowBigUp } from 'lucide-react';
import clsx from 'clsx';

const ROWS = [
  ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
  ['q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p'],
  ['a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l'],
  ['z', 'x', 'c', 'v', 'b', 'n', 'm'],
  ['-', '/', '(', ')', '.', ','],
];

/** Touchscreen keyboard. `onKey(char)`, `onBackspace()`, `onClear()`. Starts in capitals. */
export const OnScreenKeyboard = ({ onKey, onBackspace, onClear }) => {
  const [shift, setShift] = useState(true);

  const press = (k) => {
    const isLetter = /^[a-z]$/.test(k);
    onKey(isLetter && shift ? k.toUpperCase() : k);
    if (shift && isLetter) setShift(false);
  };

  const keyCls =
    'touch-btn h-16 min-w-[3.4rem] flex-1 rounded-xl bg-white border-2 border-kiosk-gray-border text-2xl font-extrabold text-kiosk-dark shadow-sm active:bg-kiosk-blue-light active:border-kiosk-blue';

  return (
    <div className="w-full max-w-4xl mx-auto space-y-2 select-none">
      {ROWS.map((row, i) => (
        <div key={i} className="flex gap-2 justify-center">
          {i === 3 && (
            <button type="button" onClick={() => setShift((s) => !s)}
              className={clsx(keyCls, 'flex-none px-4', shift && 'bg-kiosk-blue text-white border-kiosk-blue')}>
              <ArrowBigUp className="w-7 h-7 mx-auto" />
            </button>
          )}
          {row.map((k) => (
            <button key={k} type="button" onClick={() => press(k)} className={keyCls}>
              {/^[a-z]$/.test(k) && shift ? k.toUpperCase() : k}
            </button>
          ))}
          {i === 3 && (
            <button type="button" onClick={onBackspace} className={clsx(keyCls, 'flex-none px-4')}>
              <Delete className="w-7 h-7 mx-auto" />
            </button>
          )}
        </div>
      ))}
      <div className="flex gap-2 justify-center">
        <button type="button" onClick={onClear} className={clsx(keyCls, 'flex-none px-6 text-lg text-kiosk-red')}>Clear</button>
        <button type="button" onClick={() => onKey(' ')} className={clsx(keyCls, 'flex-[4] text-lg')}>space</button>
      </div>
    </div>
  );
};
