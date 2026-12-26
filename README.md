# Correção de volume para fones USB no Linux (chip 040b:0897)

Se o seu fone/headset USB **só dá som de um lado** e/ou **só funciona com o volume em 100%** (abaixo disso fica mudo), este script corrige.

Serve para aparelhos com o chip USB `040b:0897`, como:

- Havit Fuxi-H3
- Redragon H848
- outros fones com o mesmo dongle/chip

Testado no CachyOS (Arch Linux) com PipeWire 1.6 e WirePlumber 0.5. Deve funcionar em qualquer distro que use PipeWire + WirePlumber.

## Por que o problema acontece

O dongle desses fones tem um controle de volume de hardware quebrado:

- O range em dB é quase nulo (0,00 a 0,39 dB). Quando o sistema tenta baixar o volume, o cálculo do PipeWire despenca para o silêncio.
- O canal esquerdo fica num controle separado (`PCM,1`) que o sistema não inicializa, então ele fica em 0%.

Não é problema do Linux: o aparelho se apresenta errado. A solução é o volume ser controlado por *software* (o PipeWire) e o hardware ficar fixo em 100%.

## Como usar

Baixe o `fix-volume-usb.sh` (ou clone o repositório) e rode:

```bash
chmod +x fix-volume-usb.sh
./fix-volume-usb.sh
```

O script:

1. mostra o aparelho encontrado;
2. pede sua senha uma vez (para guardar o ajuste do mixer);
3. aplica a correção e reinicia o WirePlumber.

Depois é só testar baixando o volume: o som deve sair nos dois lados em qualquer nível.

**Requisitos:** PipeWire + WirePlumber, `amixer` (`alsa-utils`), `udevadm` (`systemd`) e `sudo`.

## O que o script faz

1. **Detecta o defeito:** procura placas de som com um controle extra chamado `'PCM',1` (em `amixer -c N scontrols`).
2. **Descobre o aparelho pelo USB:** lê `ID_VENDOR_ID` e `ID_MODEL_ID` com `udevadm info`.
3. **Cria a regra do WirePlumber** em `~/.config/wireplumber/wireplumber.conf.d/51-usb-volume-fix.conf`, casando por vendor e product ID (funciona mesmo se o nome do modelo mudar):
   - `api.alsa.soft-mixer = true` (volume por software)
   - `api.alsa.ignore-dB = true` (ignora o range em dB quebrado do aparelho)
   - `api.alsa.split-enable = false`
4. **Liga o canal esquerdo:** `amixer -c N cset "name='PCM Playback Volume',index=1" 100`.
5. **Persiste o ajuste:** `sudo alsactl store N`, para continuar valendo depois de reiniciar o computador.
6. **Reinicia o WirePlumber:** `systemctl --user restart wireplumber`.

## Desfazer

```bash
rm ~/.config/wireplumber/wireplumber.conf.d/51-usb-volume-fix.conf
systemctl --user restart wireplumber
```

## Observações

- Se você desconectar e reconectar o dongle com o computador ligado, o canal esquerdo pode voltar a zerar. Basta rodar o script de novo.
- Se o microfone estiver mudo: `pactl set-source-mute @DEFAULT_SOURCE@ 0`.

## English quick version

If your USB headset only works at 100% volume and/or only on one side (USB ID `040b:0897`, e.g. Havit Fuxi-H3, Redragon H848), run `./fix-volume-usb.sh`.

The script detects affected cards (they expose an extra ALSA control named `PCM,1`), writes a WirePlumber rule that matches by USB vendor/product ID and forces a software mixer, turns the left-channel control up, saves the mixer state with `alsactl store`, and restarts WirePlumber.

To undo: remove `~/.config/wireplumber/wireplumber.conf.d/51-usb-volume-fix.conf` and restart WirePlumber.

## Créditos

A descoberta original está na ArchWiki:
<https://wiki.archlinux.org/title/PipeWire/Troubleshooting#XiiSound_/_HAVIT_Fuxi-H3_(040b:0897)>

Licença MIT.
