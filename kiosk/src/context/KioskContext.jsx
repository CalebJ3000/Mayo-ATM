import React, { createContext, useContext, useState, useEffect } from 'react';
import { KIOSK_INFO } from '../mockData';

const KioskContext = createContext(null);

export const KioskProvider = ({ children }) => {
  const [currentCode, setCurrentCode] = useState('');
  const [pickupType, setPickupType] = useState('test_kit'); // 'test_kit' | 'medication'
  const [failedAttempts, setFailedAttempts] = useState(0);
  const [activeItem, setActiveItem] = useState(null);
  const [forceDispenseResult, setForceDispenseResult] = useState('DEFAULT'); // 'DEFAULT', 'FORCE_SUCCESS', 'FORCE_JAM'
  const [isDebugOpen, setIsDebugOpen] = useState(false);
  const [lastDispenseStatus, setLastDispenseStatus] = useState(null); // 'SUCCESS', 'JAM'
  const [adminToken, setAdminToken] = useState(''); // set when the admin ID is typed on the keypad

  // Global keyboard shortcut 'd' or 'D' to toggle debug panel
  useEffect(() => {
    const handleKeyDown = (e) => {
      if (e.key === 'd' || e.key === 'D') {
        setIsDebugOpen((prev) => !prev);
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, []);

  /**
   * Validate dispense code against the validation endpoint with { code, type }.
   * There is no offline fallback: if the request cannot be completed, the attempt
   * fails with an 'offline' reason and never reports success.
   */
  const validateCode = async (code, type = pickupType) => {
    const cleanCode = String(code).trim();
    const cleanType = String(type).trim().toLowerCase();
    const url = import.meta.env.VITE_VALIDATE_URL || '/api/validate';

    let data;
    try {
      const controller = new AbortController();
      const timeoutId = setTimeout(() => controller.abort(), 8000);

      const res = await fetch(url, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'X-Kiosk-Key': import.meta.env.VITE_KIOSK_API_KEY || '',
        },
        body: JSON.stringify({ code: cleanCode, type: cleanType }),
        signal: controller.signal,
      });
      clearTimeout(timeoutId);

      // The endpoint reports some outcomes (e.g. rate_limited) with a non-2xx
      // status, so the body is what decides the result, not res.ok.
      data = await res.json();
    } catch (_) {
      // Network failure, timeout, or unreadable response: the machine cannot
      // confirm anything, so this is never a successful pickup.
      return {
        success: false,
        reason: 'offline',
        message: 'Machine offline, try again',
        failedCount: failedAttempts,
        isLocked: failedAttempts >= 3,
      };
    }

    if (data && data.reason === 'admin' && data.adminToken) {
      setAdminToken(data.adminToken);
      return { success: false, reason: 'admin' };
    }

    if (data && data.success) {
      const constructedItem = {
        code: cleanCode,
        type: cleanType === 'test_kit' ? 'TEST_KIT' : 'MEDICATION',
        itemName: data.itemName || (cleanType === 'test_kit' ? 'Diagnostic Test Kit' : 'Prescription Medication'),
        itemCategory: cleanType === 'test_kit' ? 'Diagnostic Kit' : 'Oral Prescription',
        patientName: data.patientName || 'Verified Patient',
        dosage: data.dosage || 'Follow prescribed healthcare provider instructions.',
        rxNumber: data.prescriptionId ? `RX-${data.prescriptionId}` : `RX-${cleanCode}`,
        quantity: '1 Dispenser Unit',
        prescriber: data.prescriber || 'Mayo AI / Care Team',
        clinic: 'ATM Mayo Smart Terminal',
        instructions: Array.isArray(data.instructions) && data.instructions.length > 0
            ? data.instructions
            : [
                'Collect item from the dispensing chute below.',
                'Verify the package label matches your prescription.',
                'Scan the QR code in your ATM Mayo app to log successful pickup.',
              ],
      };
      setActiveItem(constructedItem);
      return { success: true, item: constructedItem, itemName: data.itemName };
    }

    const newFails = failedAttempts + 1;
    setFailedAttempts(newFails);
    const serverLocked = data && data.reason === 'rate_limited';
    return {
      success: false,
      reason: (data && data.reason) || 'not_found',
      actualType: data && data.actualType,
      selectedType: data && data.selectedType,
      message: data && data.message,
      failedCount: newFails,
      isLocked: serverLocked || newFails >= 3,
    };
  };

  /**
   * Ask the Pi to dispense. The Pi spins the servo until the limit switch trips and
   * only then marks the code as used. Resolves { success: true } or { success: false, reason }.
   */
  const dispenseItem = async (code, type = pickupType) => {
    try {
      const controller = new AbortController();
      const timeoutId = setTimeout(() => controller.abort(), 30000);
      const res = await fetch('/api/dispense', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ code: String(code).trim(), type: String(type).trim().toLowerCase() }),
        signal: controller.signal,
      });
      clearTimeout(timeoutId);
      return await res.json();
    } catch (_) {
      return { success: false, reason: 'offline', message: 'Machine offline, try again' };
    }
  };

  /** Service-mode calls: POST when a body is given, GET otherwise. */
  const adminApi = async (path, body) => {
    try {
      const res = await fetch(path, {
        method: body ? 'POST' : 'GET',
        headers: { 'Content-Type': 'application/json', 'X-Admin-Token': adminToken },
        body: body ? JSON.stringify(body) : undefined,
      });
      return await res.json();
    } catch (_) {
      return { success: false, message: 'Machine offline' };
    }
  };

  const resetSession = () => {
    setCurrentCode('');
    setActiveItem(null);
    setLastDispenseStatus(null);
  };

  const resetFailedAttempts = () => {
    setFailedAttempts(0);
  };

  const fullReset = () => {
    resetSession();
    resetFailedAttempts();
    setPickupType('test_kit');
  };

  return (
    <KioskContext.Provider
      value={{
        currentCode,
        setCurrentCode,
        pickupType,
        setPickupType,
        failedAttempts,
        recordFailedAttempt: () => setFailedAttempts((c) => c + 1),
        resetFailedAttempts,
        activeItem,
        setActiveItem,
        validateCode,
        dispenseItem,
        adminToken,
        setAdminToken,
        adminApi,
        forceDispenseResult,
        setForceDispenseResult,
        isDebugOpen,
        setIsDebugOpen,
        lastDispenseStatus,
        setLastDispenseStatus,
        resetSession,
        fullReset,
        kioskInfo: KIOSK_INFO,
      }}
    >
      {children}
    </KioskContext.Provider>
  );
};

export const useKiosk = () => {
  const context = useContext(KioskContext);
  if (!context) {
    throw new Error('useKiosk must be used within a KioskProvider');
  }
  return context;
};
