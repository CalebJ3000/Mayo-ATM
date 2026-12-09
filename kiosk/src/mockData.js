export const MOCK_CODES = {
  '123456': {
    code: '123456',
    type: 'TEST_KIT',
    itemName: 'Rapid PCR Respiratory Swab Test Kit',
    itemCategory: 'Diagnostic Kit',
    patientName: 'Alex Morgan',
    patientDob: '04/12/1988',
    itemDetails: '1x Sterile Swab, 1x Buffer Solution, 1x Test Cassette',
    storageCondition: 'Room Temperature (15°C - 25°C)',
    lotNumber: 'LT-2026-8941',
    instructions: [
      'Take the test kit home and open the sterile seal.',
      'Perform the gentle nasal/throat swab according to the booklet.',
      'Upload a clear photo of the test cassette into the ATM Health app for instant verification.'
    ]
  },
  '654321': {
    code: '654321',
    type: 'MEDICATION',
    itemName: 'Amoxicillin 500mg Oral Capsules',
    itemCategory: 'Prescription Antibiotic',
    patientName: 'Sarah Jenkins',
    patientDob: '09/24/1992',
    rxNumber: 'RX-884291',
    dosage: 'Take 1 capsule by mouth 3 times daily with food for 7 days',
    quantity: '21 Capsules (1 Bottle)',
    prescriber: 'Dr. Emily Chen, MD',
    clinic: 'Mayo Health Urgent Care - Station 4',
    refillsRemaining: 0,
    expiration: '11/2026',
    warnings: 'Complete full course. Store away from excessive heat and moisture.'
  }
};

export const KIOSK_INFO = {
  kioskId: 'ATM-K04',
  location: 'Mayo Clinic Express • West Wing Lobby',
  supportPhone: '1-800-555-MAYO',
  supportExtension: 'Ext. 402',
  status: 'ONLINE',
  firmware: 'v4.12.0'
};
