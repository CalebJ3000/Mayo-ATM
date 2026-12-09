import React from 'react';
import { BrowserRouter, Routes, Route, useLocation } from 'react-router-dom';
import { KioskProvider } from './context/KioskContext';
import { KioskHeader } from './components/KioskHeader';
import { DebugPanel } from './components/DebugPanel';
import { IdleScreen } from './screens/IdleScreen';
import { PickupTypeScreen } from './screens/PickupTypeScreen';
import { CodeEntryScreen } from './screens/CodeEntryScreen';
import { MedicationConfirmScreen } from './screens/MedicationConfirmScreen';
import { DispensingScreen } from './screens/DispensingScreen';
import { InstructionsScreen } from './screens/InstructionsScreen';
import { ServiceScreen } from './screens/ServiceScreen';

const KioskLayout = ({ children }) => {
  const location = useLocation();
  const isIdle = location.pathname === '/';

  return (
    <div className="w-full h-screen min-h-[750px] bg-white text-kiosk-dark flex flex-col justify-between overflow-hidden">
      {!isIdle && <KioskHeader />}
      <main className="flex-1 w-full h-full overflow-hidden flex flex-col">
        {children}
      </main>
      <DebugPanel />
    </div>
  );
};

export const App = () => {
  return (
    <KioskProvider>
      <BrowserRouter>
        <KioskLayout>
          <Routes>
            <Route path="/" element={<IdleScreen />} />
            <Route path="/select-type" element={<PickupTypeScreen />} />
            <Route path="/code-entry" element={<CodeEntryScreen />} />
            <Route path="/medication-confirm" element={<MedicationConfirmScreen />} />
            <Route path="/dispensing" element={<DispensingScreen />} />
            <Route path="/service" element={<ServiceScreen />} />
            <Route path="/instructions" element={<InstructionsScreen />} />
            {/* Fallback route */}
            <Route path="*" element={<IdleScreen />} />
          </Routes>
        </KioskLayout>
      </BrowserRouter>
    </KioskProvider>
  );
};

export default App;
