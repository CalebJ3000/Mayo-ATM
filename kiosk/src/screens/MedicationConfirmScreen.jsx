import React from 'react';
import { useNavigate } from 'react-router-dom';
import { useKiosk } from '../context/KioskContext';
import { Pill, ShieldCheck, UserCheck, AlertOctagon, CheckCircle, XCircle, FileText, User, Building2 } from 'lucide-react';

export const MedicationConfirmScreen = () => {
  const navigate = useNavigate();
  const { activeItem, resetSession } = useKiosk();

  // Fallback data if accessed directly in dev
  const medication = activeItem || {
    patientName: 'Sarah Jenkins',
    patientDob: '09/24/1992',
    itemName: 'Amoxicillin 500mg Oral Capsules',
    itemCategory: 'Prescription Antibiotic',
    rxNumber: 'RX-884291',
    dosage: 'Take 1 capsule by mouth 3 times daily with food for 7 days',
    quantity: '21 Capsules (1 Bottle)',
    prescriber: 'Dr. Emily Chen, MD',
    clinic: 'Mayo Health Urgent Care - Station 4',
  };

  const patientFirstName = medication.patientName.split(' ')[0] || 'Patient';

  const handleConfirmDispense = () => {
    navigate('/dispensing');
  };

  const handleReject = () => {
    resetSession();
    // Return to idle screen
    navigate('/');
  };

  return (
    <div className="w-full h-full flex flex-col justify-between p-6 sm:p-10 max-w-6xl mx-auto select-none">
      {/* Top Banner */}
      <div className="text-center">
        <div className="inline-flex items-center gap-2 bg-amber-100 border border-amber-300 text-amber-800 px-4 py-1.5 rounded-full text-xs font-black uppercase tracking-wider mb-2">
          <ShieldCheck className="w-4 h-4" />
          Mandatory Safety Verification Step
        </div>
        <h1 className="text-4xl sm:text-5xl font-black text-kiosk-dark tracking-tight">
          Is this your medication, {patientFirstName}?
        </h1>
        <p className="text-lg sm:text-xl font-bold text-kiosk-gray mt-1">
          Please confirm your prescription details before the dispensing door unlocks.
        </p>
      </div>

      {/* Patient & Prescription Verification Card */}
      <div className="my-auto bg-white rounded-3xl border-4 border-kiosk-blue/40 p-6 sm:p-8 shadow-xl max-w-4xl mx-auto w-full">
        <div className="grid grid-cols-1 md:grid-cols-12 gap-6 items-center">
          {/* Left Column: Patient & Prescription Badge */}
          <div className="md:col-span-4 flex flex-col items-center justify-center p-6 bg-blue-50/60 rounded-2xl border-2 border-blue-100 text-center">
            <div className="w-20 h-20 rounded-2xl bg-amber-500 text-white flex items-center justify-center shadow-lg shadow-amber-500/30 mb-3">
              <Pill className="w-12 h-12 stroke-[2.5]" />
            </div>
            <span className="text-xs font-black uppercase tracking-widest text-amber-800 bg-amber-100 px-3 py-1 rounded-full">
              {medication.itemCategory || 'Prescription Item'}
            </span>
            <div className="text-xs font-bold text-kiosk-gray font-mono mt-3">
              Rx: {medication.rxNumber}
            </div>
          </div>

          {/* Right Column: Detailed Clinical Attributes */}
          <div className="md:col-span-8 space-y-4">
            {/* Patient Name */}
            <div className="flex items-center gap-3 pb-3 border-b border-kiosk-gray-border">
              <div className="w-10 h-10 rounded-xl bg-kiosk-gray-light flex items-center justify-center text-kiosk-dark">
                <User className="w-5 h-5" />
              </div>
              <div>
                <div className="text-xs font-bold uppercase text-kiosk-gray">Patient Full Name</div>
                <div className="text-2xl font-black text-kiosk-dark">{medication.patientName}</div>
              </div>
            </div>

            {/* Medication Name & Qty */}
            <div className="flex items-center gap-3 pb-3 border-b border-kiosk-gray-border">
              <div className="w-10 h-10 rounded-xl bg-kiosk-gray-light flex items-center justify-center text-kiosk-dark">
                <FileText className="w-5 h-5" />
              </div>
              <div>
                <div className="text-xs font-bold uppercase text-kiosk-gray">Prescribed Medication</div>
                <div className="text-xl font-extrabold text-kiosk-dark">{medication.itemName}</div>
                <div className="text-xs font-bold text-kiosk-blue mt-0.5">{medication.quantity}</div>
              </div>
            </div>

            {/* Dosage & Directions */}
            <div className="bg-kiosk-gray-light p-4 rounded-xl border border-kiosk-gray-border">
              <div className="text-xs font-bold uppercase text-kiosk-gray">Prescription Directions</div>
              <div className="text-base font-bold text-kiosk-dark mt-0.5">{medication.dosage}</div>
              <div className="text-xs font-semibold text-kiosk-gray mt-1">Prescribed by {medication.prescriber} • {medication.clinic}</div>
            </div>
          </div>
        </div>
      </div>

      {/* Two Large High-Contrast Decision Action Buttons */}
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-6 max-w-4xl mx-auto w-full pt-4">
        {/* Reject / Not Me Button */}
        <button
          type="button"
          onClick={handleReject}
          className="touch-btn h-20 sm:h-22 rounded-2xl bg-white border-4 border-kiosk-gray-border hover:border-kiosk-gray text-kiosk-dark font-black text-xl sm:text-2xl flex items-center justify-center gap-3 shadow-md active:bg-gray-100 active:scale-[0.98]"
        >
          <XCircle className="w-8 h-8 text-kiosk-red" />
          <span>No, this isn't me</span>
        </button>

        {/* Affirmative / Dispense Button */}
        <button
          type="button"
          onClick={handleConfirmDispense}
          className="touch-btn h-20 sm:h-22 rounded-2xl bg-kiosk-green border-4 border-green-600 text-white font-black text-xl sm:text-2xl flex items-center justify-center gap-3 shadow-xl shadow-kiosk-green/30 active:bg-green-700 active:scale-[0.98]"
        >
          <CheckCircle className="w-8 h-8 text-white" />
          <span>Yes, dispense medication</span>
        </button>
      </div>

      {/* Footer warning */}
      <div className="text-center text-xs font-bold text-kiosk-gray mt-2">
        If you select "No, this isn't me", this session will immediately close for your privacy.
      </div>
    </div>
  );
};
