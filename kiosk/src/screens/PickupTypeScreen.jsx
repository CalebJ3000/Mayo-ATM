import React from 'react';
import { useNavigate } from 'react-router-dom';
import { useKiosk } from '../context/KioskContext';
import { TestTubes, Pill, ArrowLeft, ShieldCheck, ChevronRight } from 'lucide-react';

export const PickupTypeScreen = () => {
  const navigate = useNavigate();
  const { setPickupType, resetSession } = useKiosk();

  const handleSelectType = (type) => {
    setPickupType(type); // 'test_kit' or 'medication'
    navigate('/code-entry');
  };

  const handleBackToIdle = () => {
    resetSession();
    navigate('/');
  };

  return (
    <div className="w-full h-full flex flex-col justify-between p-6 sm:p-10 max-w-6xl mx-auto select-none">
      {/* Top Bar with Cancel / Back button */}
      <div className="flex items-center justify-between">
        <button
          type="button"
          onClick={handleBackToIdle}
          className="touch-btn flex items-center gap-2 px-5 py-3 rounded-2xl bg-white border-2 border-kiosk-gray-border text-kiosk-gray font-bold text-base hover:bg-slate-50 active:scale-98 transition-all"
        >
          <ArrowLeft className="w-5 h-5 text-kiosk-gray" />
          <span>Cancel & Return</span>
        </button>

        <div className="flex items-center gap-2 text-sm font-extrabold text-kiosk-blue uppercase tracking-wider bg-blue-50 px-4 py-2 rounded-xl border border-blue-100">
          <ShieldCheck className="w-4 h-4 text-kiosk-blue" />
          <span>Step 1 of 2 • Pickup Category</span>
        </div>
      </div>

      {/* Main Center Prompt */}
      <div className="my-auto flex flex-col items-center text-center space-y-8">
        <div className="space-y-3">
          <h1 className="text-4xl sm:text-5xl lg:text-6xl font-black text-kiosk-dark tracking-tight leading-tight">
            Is this for a test kit or medication?
          </h1>
          <p className="text-xl sm:text-2xl font-bold text-kiosk-gray max-w-2xl mx-auto">
            Choose what you are picking up today before typing your 6-digit code.
          </p>
        </div>

        {/* Two Large Touch Buttons */}
        <div className="grid grid-cols-1 md:grid-cols-2 gap-8 w-full max-w-4xl pt-4">
          {/* Option 1: Test Kit */}
          <button
            type="button"
            onClick={() => handleSelectType('test_kit')}
            className="touch-btn group relative flex flex-col items-center text-center p-8 sm:p-10 rounded-3xl bg-white border-4 border-blue-200 hover:border-kiosk-blue active:border-kiosk-blue-dark shadow-xl hover:shadow-2xl transition-all duration-200 active:scale-[0.98] cursor-pointer"
          >
            <div className="w-24 h-24 rounded-3xl bg-blue-50 text-kiosk-blue flex items-center justify-center mb-6 group-hover:bg-kiosk-blue group-hover:text-white transition-colors duration-200 shadow-md">
              <TestTubes className="w-14 h-14 stroke-[2.2]" />
            </div>

            <h2 className="text-3xl font-black text-kiosk-dark mb-2 group-hover:text-kiosk-blue transition-colors">
              Test kit
            </h2>
            <p className="text-base font-bold text-kiosk-gray mb-6 leading-snug">
              Rapid PCR respiratory swabs, COVID-19, strep, or influenza diagnostic test kits.
            </p>

            <div className="mt-auto w-full py-3.5 px-6 rounded-2xl bg-blue-50 text-kiosk-blue font-black text-lg flex items-center justify-center gap-2 group-hover:bg-kiosk-blue group-hover:text-white transition-all">
              <span>Select Test Kit</span>
              <ChevronRight className="w-5 h-5 stroke-[3]" />
            </div>
          </button>

          {/* Option 2: Medication */}
          <button
            type="button"
            onClick={() => handleSelectType('medication')}
            className="touch-btn group relative flex flex-col items-center text-center p-8 sm:p-10 rounded-3xl bg-white border-4 border-amber-200 hover:border-amber-500 active:border-amber-600 shadow-xl hover:shadow-2xl transition-all duration-200 active:scale-[0.98] cursor-pointer"
          >
            <div className="w-24 h-24 rounded-3xl bg-amber-50 text-amber-600 flex items-center justify-center mb-6 group-hover:bg-amber-500 group-hover:text-white transition-colors duration-200 shadow-md">
              <Pill className="w-14 h-14 stroke-[2.2]" />
            </div>

            <h2 className="text-3xl font-black text-kiosk-dark mb-2 group-hover:text-amber-600 transition-colors">
              Medication
            </h2>
            <p className="text-base font-bold text-kiosk-gray mb-6 leading-snug">
              Prescribed oral tablets, antibiotics, cough syrups, or verified clinical remedies.
            </p>

            <div className="mt-auto w-full py-3.5 px-6 rounded-2xl bg-amber-50 text-amber-700 font-black text-lg flex items-center justify-center gap-2 group-hover:bg-amber-500 group-hover:text-white transition-all">
              <span>Select Medication</span>
              <ChevronRight className="w-5 h-5 stroke-[3]" />
            </div>
          </button>
        </div>
      </div>

      {/* Footer reassurance */}
      <div className="text-center text-sm font-semibold text-kiosk-gray pt-4">
        Need assistance? Press the physical call button on the terminal side panel.
      </div>
    </div>
  );
};
