#!/usr/bin/env bash
# Corrige o som de fones USB com o defeito de volume do chip 040b:0897
# (Havit Fuxi-H3, Redragon H848 e parecidos): som em um lado só e/ou
# mudo abaixo de 100%. Detecta qualquer aparelho que exponha o controle
# extra "PCM",1 e aplica a correção.
#
# Uso:  bash usb-audio-volume-fix.sh
# Desfazer:  rm ~/.config/wireplumber/wireplumber.conf.d/51-usb-volume-fix.conf
#            systemctl --user restart wireplumber
set -euo pipefail

conf="$HOME/.config/wireplumber/wireplumber.conf.d/51-usb-volume-fix.conf"
rules=""
fixed=0

for card in /proc/asound/card[0-9]*; do
  n="${card##*card}"
  id="$(cat "$card/id" 2>/dev/null || echo "card$n")"

  # O defeito aparece como um segundo controle chamado "PCM",1
  scontrols="$(amixer -c "$n" scontrols 2>/dev/null || true)"
  grep -q "'PCM',1" <<<"$scontrols" || continue

  ctl="/dev/snd/controlC$n"
  info="$(udevadm info --query=property --name="$ctl" 2>/dev/null || true)"
  vid="$(sed -n 's/^ID_VENDOR_ID=//p' <<<"$info")"
  pid="$(sed -n 's/^ID_MODEL_ID=//p' <<<"$info")"
  [ -n "$vid" ] && [ -n "$pid" ] || continue

  echo "-> $id (card $n, USB $vid:$pid): aplicando"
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
  # liga o canal esquerdo (o controle "PCM",1 fica zerado no defeito)
  amixer -c "$n" cset "name='PCM Playback Volume',index=1" 100 >/dev/null 2>&1 || true
  # guarda o ajuste para os próximos boots
  sudo alsactl store "$n"
  fixed=$((fixed + 1))
done

if [ "$fixed" -eq 0 ]; then
  echo "Nenhum aparelho com esse defeito encontrado."
  exit 0
fi

mkdir -p "$(dirname "$conf")"
{
  echo "monitor.alsa.rules = ["
  printf '%s' "$rules"
  echo "]"
} >"$conf"
echo "Regra do WirePlumber salva em: $conf"

systemctl --user restart wireplumber
echo "Pronto! Teste diminuindo o volume: o som deve sair nos dois lados."
