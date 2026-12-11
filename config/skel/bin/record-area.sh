#!/usr/bin/env bash
#
# record-area.sh — grava uma área da tela com wf-recorder + slurp.
#
# - Alta qualidade: VP9 (libvpx-vp9), CRF 20, 60 fps.
# - Adiciona um canal de áudio mudo usando o container "ffmpeg" (distrobox),
#   convertendo para H.264/AAC em MP4 (compatível com qualquer player).
# - O mesmo atalho (Super+Shift+G) inicia e para a gravação.
#
set -u

RAW_DIR="$HOME/Vídeos/Gravações de tela"
OUT_DIR="$HOME/Vídeos/Videos_convertidos"
PIDFILE="${XDG_RUNTIME_DIR:-/tmp}/noctalia-record-area.pid"
CONTAINER="ffmpeg"
LOG="$HOME/.cache/record-area.log"

mkdir -p "$RAW_DIR" "$OUT_DIR" "$(dirname "$LOG")"

# Se já existe uma gravação em andamento, este mesmo atalho a encerra.
if [ -f "$PIDFILE" ]; then
    pid="$(cat "$PIDFILE" 2>/dev/null || true)"
    if [ -n "${pid:-}" ] && kill -0 "$pid" 2>/dev/null; then
        kill -INT "$pid" 2>/dev/null || true
        notify-send -a "Gravação" "Parando a gravação..." 2>/dev/null || true
        exit 0
    fi
    rm -f "$PIDFILE"
fi

# slurp usa o formato "x,y WxH", que é o que o wf-recorder 0.6 espera em -g.
geometry="$(slurp)" || {
    notify-send -a "Gravação" "Seleção cancelada." 2>/dev/null || true
    exit 1
}
[ -n "$geometry" ] || {
    notify-send -a "Gravação" "Nenhuma área selecionada." 2>/dev/null || true
    exit 1
}

stamp="$(date +'%Y-%m-%d %H-%M-%S')"
raw="$RAW_DIR/Gravação de tela de $stamp.webm"
final="$OUT_DIR/Gravação de tela de $stamp.mp4"

# O wf-recorder do Fedora (ffmpeg-free) não tem libx264; VP9 está disponível
# e é ótimo para tela. A conversão para H.264 é feita no container ffmpeg.
wf-recorder \
    -g "$geometry" \
    -f "$raw" \
    -c libvpx-vp9 \
    -p crf=20 \
    -p cpu-used=4 \
    -p deadline=realtime \
    -r 60 &
recpid=$!

printf '%s\n' "$recpid" > "$PIDFILE"
notify-send -a "Gravação" "Gravando área ($geometry). Super+Shift+G para parar." 2>/dev/null || true

# Ao receber SIGINT (segundo atalho), o wf-recorder finaliza o .webm.
wait "$recpid" || true
rm -f "$PIDFILE"

if [ ! -s "$raw" ]; then
    notify-send -a "Gravação" "Falha: nenhum vídeo foi gerado." 2>/dev/null || true
    exit 1
fi

notify-send -a "Gravação" "Adicionando canal de áudio mudo e convertendo..." 2>/dev/null || true

{
    echo "=== $(date '+%Y-%m-%d %H:%M:%S') ==="
    echo "origem: $raw"
    distrobox enter "$CONTAINER" -- ffmpeg -y \
        -f lavfi -i anullsrc=channel_layout=stereo:sample_rate=48000 \
        -i "$raw" \
        -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p \
        -c:a aac -b:a 128k \
        -map 1:v -map 0:a -shortest \
        "$final"
} >> "$LOG" 2>&1

if [ -s "$final" ]; then
    notify-send -a "Gravação" "Gravação salva em: $final" 2>/dev/null || true
    # Abre o diretório da gravação convertida, com o arquivo selecionado.
    if command -v nautilus >/dev/null 2>&1; then
        nautilus --select "$final" >/dev/null 2>&1 &
    else
        xdg-open "$OUT_DIR" >/dev/null 2>&1 &
    fi
else
    notify-send -a "Gravação" "Falha na conversão. Vídeo bruto: $raw (log: $LOG)" 2>/dev/null || true
    exit 1
fi
