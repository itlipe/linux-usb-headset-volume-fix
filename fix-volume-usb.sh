#!/usr/bin/env bash
# Correção de volume para fones USB com o defeito do chip 040b:0897
# (Havit Fuxi-H3, Redragon H848 e parecidos):
#   - som só em um dos lados e/ou
#   - mudo abaixo de 100%
#
# Uso:  sudo ./fix-volume-usb.sh     (rode com o fone conectado)
#
# Desfazer:
#   sudo rm -f /etc/wireplumber/wireplumber.conf.d/51-usb-volume-fix.conf \
#              /etc/udev/rules.d/90-usb-audio-volume-fix.rules \
#              /usr/local/bin/usb-volume-fix-reset
#   sudo udevadm control --reload-rules
#   systemctl --user restart wireplumber
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  exec sudo "$0" "$@"
fi

CONF_DIR=/etc/wireplumber/wireplumber.conf.d
CONF="$CONF_DIR/51-usb-volume-fix.conf"
HELPER=/usr/local/bin/usb-volume-fix-reset
RULE=/etc/udev/rules.d/90-usb-audio-volume-fix.rules

rules=""
fixed=0

for card in /proc/asound/card[0-9]*; do
  n="${card##*card}"
  id="$(cat "$card/id" 2>/dev/null || echo "card$n")"

  # O defeito se identifica por um controle extra "PCM",1 (canal esquerdo)
  scontrols="$(amixer -c "$n" scontrols 2>/dev/null || true)"
  grep -q "'PCM',1" <<<"$scontrols" || continue

  info="$(udevadm info --query=property --name="/dev/snd/controlC$n" 2>/dev/null || true)"
  vid="$(sed -n 's/^ID_VENDOR_ID=//p' <<<"$info")"
  pid="$(sed -n 's/^ID_MODEL_ID=//p' <<<"$info")"
  [ -n "$vid" ] && [ -n "$pid" ] || continue

  echo "-> $id (card $n, USB $vid:$pid): encontrado"
  rules+="  {
    matches = [
      { device.vendor.id = \"0x$vid\" device.product.id = \"0x$pid\" }
    ]
    actions = {
      update-props = {
        api.alsa.soft-mixer = true
        api.alsa.ignore-dB = true
        api.alsa.split-enable = false
      }
    }
  }
"
  fixed=$((fixed + 1))
done

if [ "$fixed" -eq 0 ]; then
  echo "Nenhum aparelho com esse defeito encontrado. Conecte o fone e rode de novo."
  exit 1
fi

# 1) Regra do WirePlumber GLOBAL (/etc): vale para todos os usuários e
#    sessões, inclusive a tela de login (no boot o greeter também inicia
#    PipeWire/WirePlumber antes de você entrar, e sem esta regra ele zera
#    o volume de hardware do dongle).
mkdir -p "$CONF_DIR"
{
  echo "monitor.alsa.rules = ["
  printf '%s' "$rules"
  echo "]"
} >"$CONF"
echo "Regra do WirePlumber (global): $CONF"

# 2) Helper chamado pelo udev: religa os DOIS controles "PCM Playback
#    Volume" (index 0 = estéreo, index 1 = canal esquerdo) a 100 sempre que
#    a placa de som aparece — no boot e ao reconectar o dongle.
cat > "$HELPER" <<'EOF'
#!/bin/bash
# Religar os controles PCM dos fones USB com o defeito de volume (040b:0897).
for card in /proc/asound/card[0-9]*; do
  n="${card##*card}"
  scontrols="$(amixer -c "$n" scontrols 2>/dev/null || true)"
  grep -q "'PCM',1" <<<"$scontrols" || continue
  amixer -c "$n" cset "name='PCM Playback Volume',index=0" 100 >/dev/null 2>&1 || true
  amixer -c "$n" cset "name='PCM Playback Volume',index=1" 100 >/dev/null 2>&1 || true
done
exit 0
EOF
chmod 755 "$HELPER"

# 3) Regra do udev: dispara o helper quando a placa de som é registrada
cat > "$RULE" <<EOF
ACTION=="add", SUBSYSTEM=="sound", KERNEL=="card[0-9]*", RUN+="$HELPER"
EOF
echo "Regra do udev: $RULE"

# 4) Aplica agora, recarrega as regras e guarda o estado do mixer
"$HELPER"
for card in /proc/asound/card[0-9]*; do
  n="${card##*card}"
  alsactl store "$n" 2>/dev/null || true
done
udevadm control --reload-rules

echo
echo "Pronto! Se o som não mudar na hora, rode no seu usuário:"
echo "    systemctl --user restart wireplumber"
