#!/bin/bash
# One-time setup on the Raspberry Pi. Run from inside the simple/ folder:  bash install_on_pi.sh
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
ME="$(whoami)"
echo "== Installing packages"
sudo apt-get update
sudo apt-get install -y python3-flask python3-serial curl
chmod +x "$DIR/kiosk.sh"

echo "== Start the ATM program on power-on"
sudo tee /etc/systemd/system/atm-simple.service >/dev/null <<UNIT
[Unit]
Description=ATM Mayo simple demo
After=multi-user.target

[Service]
User=$ME
WorkingDirectory=$DIR
ExecStart=/usr/bin/python3 $DIR/atm_simple.py
Restart=always
RestartSec=3
SupplementaryGroups=dialout

[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable --now atm-simple
sudo usermod -aG dialout "$ME" || true

echo "== Open the touchscreen on power-on"
mkdir -p "$HOME/.config/autostart"
cat > "$HOME/.config/autostart/atm-kiosk.desktop" <<DESK
[Desktop Entry]
Type=Application
Name=ATM Kiosk
Exec=$DIR/kiosk.sh
DESK
if command -v labwc >/dev/null 2>&1; then
  mkdir -p "$HOME/.config/labwc"
  if [ ! -f "$HOME/.config/labwc/autostart" ] && [ -f /etc/xdg/labwc/autostart ]; then
    cp /etc/xdg/labwc/autostart "$HOME/.config/labwc/autostart"
  fi
  grep -q "kiosk.sh" "$HOME/.config/labwc/autostart" 2>/dev/null || echo "$DIR/kiosk.sh &" >> "$HOME/.config/labwc/autostart"
fi
if [ -f "$HOME/.config/wayfire.ini" ]; then
  grep -q "atm_kiosk" "$HOME/.config/wayfire.ini" || {
    if grep -q '^\[autostart\]' "$HOME/.config/wayfire.ini"; then
      sed -i "/^\[autostart\]/a atm_kiosk = $DIR/kiosk.sh" "$HOME/.config/wayfire.ini"
    else
      printf '\n[autostart]\natm_kiosk = %s/kiosk.sh\n' "$DIR" >> "$HOME/.config/wayfire.ini"
    fi
  }
fi
sudo raspi-config nonint do_boot_behaviour B4 || true   # boot to desktop, auto login
sudo raspi-config nonint do_blanking 1 || true          # screen never sleeps
echo
echo "Done. Check:  curl http://localhost:5000/health     Then:  sudo reboot"
