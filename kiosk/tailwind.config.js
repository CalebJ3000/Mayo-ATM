/** @type {import('tailwindcss').Config} */
export default {
  content: [
    "./index.html",
    "./src/**/*.{js,ts,jsx,tsx}",
  ],
  theme: {
    extend: {
      colors: {
        kiosk: {
          blue: '#0066FF',
          'blue-dark': '#0052CC',
          'blue-light': '#EBF3FF',
          dark: '#1A1A1A',
          gray: '#4B5563',
          'gray-light': '#F3F4F6',
          'gray-border': '#E5E7EB',
          green: '#16A34A',
          'green-light': '#DCFCE7',
          red: '#DC2626',
          'red-light': '#FEE2E2',
          amber: '#D97706',
          'amber-light': '#FEF3C7',
        }
      },
      fontFamily: {
        sans: ['"Inter"', 'system-ui', '-apple-system', 'BlinkMacSystemFont', 'sans-serif'],
      },
      keyframes: {
        shake: {
          '0%, 100%': { transform: 'translateX(0)' },
          '20%, 60%': { transform: 'translateX(-12px)' },
          '40%, 80%': { transform: 'translateX(12px)' },
        },
        pulseRing: {
          '0%': { transform: 'scale(0.95)', opacity: '0.8' },
          '50%': { transform: 'scale(1.08)', opacity: '0.3' },
          '100%': { transform: 'scale(0.95)', opacity: '0.8' },
        },
        traySlide: {
          '0%': { transform: 'translateY(-20px)', opacity: '0' },
          '100%': { transform: 'translateY(0)', opacity: '1' },
        },
        gearSpin: {
          '0%': { transform: 'rotate(0deg)' },
          '100%': { transform: 'rotate(360deg)' },
        }
      },
      animation: {
        shake: 'shake 0.5s cubic-bezier(.36,.07,.19,.97) both',
        'pulse-ring': 'pulseRing 3s ease-in-out infinite',
        'tray-slide': 'traySlide 0.6s cubic-bezier(0.16, 1, 0.3, 1) forwards',
        'gear-spin': 'gearSpin 2s linear infinite',
      }
    },
  },
  plugins: [],
}
