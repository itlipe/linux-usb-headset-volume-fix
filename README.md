# Correção de volume para fones USB no Linux (chip 040b:0897)

Se o seu fone/headset USB **só dá som de um lado** e/ou **só funciona com o volume em 100%** (abaixo disso fica mudo), este script corrige.

Serve para aparelhos com o chip USB `040b:0897`, como:

- Havit Fuxi-H3
- Redragon H848
- outros fones com o mesmo dongle/chip

Testado no CachyOS (Arch Linux) com PipeWire 1.6 e WirePlumber 0.5. Deve funcionar em qualquer distro que use PipeWire + WirePlumber.

## Por que o problema acontece

O dongle desses fones tem dois defeitos no volume de hardware:

- O range em dB é quase nulo (0,00 a 0,39 dB). Quando o sistema tenta aplicar um volume mais baixo, o cálculo despenca para o silêncio.
- Os canais ficam em controles separados: um controle estéreo `PCM` (index 0) e outro só para o canal esquerdo (`PCM,1`, index 1). O sistema não inicializa o segundo, que fica em 0% — por isso só um lado toca.

Não é problema do Linux: o aparelho se apresenta errado. A solução é o volume ser controlado por *software* (o PipeWire), com o mixer de hardware sempre em 100%.

## Por que a regra precisa ser global

No boot, antes de você fazer login, a **tela de login (greeter)** também inicia PipeWire/WirePlumber. Uma configuração só no seu usuário (`~/.config/wireplumber`) não vale para o greeter — e ele aplica o volume quebrado do dongle e zera um dos canais.

Por isso o script instala a regra em `/etc/wireplumber/wireplumber.conf.d/` (vale para todos os usuários/sessões) **e** uma regra do udev que religa os dois controles PCM a 100 sempre que a placa aparece (no boot e se você reconectar o dongle).

## Como usar

Com o fone conectado:

```bash
chmod +x fix-volume-usb.sh
sudo ./fix-volume-usb.sh
```

O script:

1. encontra o aparelho (aquele com o controle extra `PCM,1`);
2. instala a regra global do WirePlumber casando por USB vendor/product ID (`api.alsa.soft-mixer`, `api.alsa.ignore-dB`, `api.alsa.split-enable = false`);
3. instala o helper `/usr/local/bin/usb-volume-fix-reset` e a regra de udev que roda ele a cada vez que a placa de som é registrada;
4. liga os dois controles `PCM Playback Volume` (index 0 e 1) em 100 agora, salva com `alsactl store` e recarrega as regras do udev.

Se o som não mudar na hora, rode no seu usuário:

```bash
systemctl --user restart wireplumber
```

**Requisitos:** PipeWire + WirePlumber, `amixer` (`alsa-utils`) e `udevadm` (`systemd`).

## Desfazer

```bash
sudo rm -f /etc/wireplumber/wireplumber.conf.d/51-usb-volume-fix.conf \
           /etc/udev/rules.d/90-usb-audio-volume-fix.rules \
           /usr/local/bin/usb-volume-fix-reset
sudo udevadm control --reload-rules
systemctl --user restart wireplumber
```

## Observações

- Se o microfone estiver mudo: `pactl set-source-mute @DEFAULT_SOURCE@ 0`.
- O número da placa (`card0`, `card2`…) muda de boot para boot; o script e as regras não dependem dele.

## English quick version

If your USB headset only works at 100% volume and/or only on one side (USB ID `040b:0897`, e.g. Havit Fuxi-H3, Redragon H848), run `sudo ./fix-volume-usb.sh` with the headset plugged in.

It detects affected cards (they expose an extra ALSA control named `PCM,1`), installs a **system-wide** WirePlumber rule matched by USB vendor/product ID to force a software mixer, plus a udev rule/helper that sets both `PCM Playback Volume` controls (index 0 and 1) to 100 every time the sound card is registered (boot and dongle replug). The global rule matters because the login screen (greeter) also starts PipeWire/WirePlumber before you log in.

To undo: remove the three files listed above and reload udev.

## Créditos

A descoberta original está na ArchWiki:
<https://wiki.archlinux.org/title/PipeWire/Troubleshooting#XiiSound_/_HAVIT_Fuxi-H3_(040b:0897)>

Licença MIT.
