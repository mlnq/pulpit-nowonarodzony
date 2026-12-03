#!/usr/bin/env bash
# gif2mp4.sh – zamienia GIF-y na lekkie pliki MP4 (H.264) do pulpitu „Nowonarodzony”.
#
# Użycie:
#   ./gif2mp4.sh plik.gif                 # jeden plik
#   ./gif2mp4.sh plansze/                 # wszystkie GIF-y w folderze
#   ./gif2mp4.sh -p plansze/*.gif         # od razu „tam i z powrotem” (bumerang) w pliku
#
# Opcje:
#   -p        bumerang w pliku: film do przodu, potem od tyłu (plik_pingpong.mp4)
#   -q LICZBA jakość CRF 16–28, mniej = lepiej i ciężej (domyślnie 20)
#   -w PIKSELE maksymalna szerokość, np. 1920 (domyślnie bez zmniejszania)
#   -r KLATKI stała liczba klatek na sekundę, np. 25 (domyślnie jak w GIF-ie)
#   -o FOLDER gdzie zapisać MP4 (domyślnie obok GIF-a)
#   -f        nadpisuj istniejące MP4
#   -h        pomoc
#
# Gotowe pliki grają w pulpicie w pętli. Mają gęste klatki kluczowe (co 6 klatek),
# więc opcja „tam i z powrotem” w pulpicie odtwarza je płynnie także wstecz.
# Przezroczystość GIF-a zamienia się na czarne tło.

set -euo pipefail

CRF=20; MAXW=""; FPS=""; OUT=""; FORCE=0; PING=0

usage(){ sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'; }

while getopts ":pq:w:r:o:fh" opt; do
  case "$opt" in
    p) PING=1 ;;
    q) CRF="$OPTARG" ;;
    w) MAXW="$OPTARG" ;;
    r) FPS="$OPTARG" ;;
    o) OUT="$OPTARG" ;;
    f) FORCE=1 ;;
    h) usage; exit 0 ;;
    \?) echo "Nieznana opcja: -$OPTARG" >&2; usage; exit 1 ;;
    :)  echo "Opcja -$OPTARG wymaga wartości" >&2; exit 1 ;;
  esac
done
shift $((OPTIND-1))

command -v ffmpeg >/dev/null 2>&1 || { echo "Brak ffmpeg. Zainstaluj: Windows: winget install ffmpeg · Mac: brew install ffmpeg · Linux: sudo apt install ffmpeg" >&2; exit 1; }
[ $# -gt 0 ] || { usage; exit 1; }
[[ "$CRF" =~ ^[0-9]+$ ]] || { echo "-q musi być liczbą" >&2; exit 1; }
[ -z "$MAXW" ] || [[ "$MAXW" =~ ^[0-9]+$ ]] || { echo "-w musi być liczbą" >&2; exit 1; }
[ -z "$FPS" ] || [[ "$FPS" =~ ^[0-9]+([.][0-9]+)?$ ]] || { echo "-r musi być liczbą" >&2; exit 1; }
[ -z "$OUT" ] || mkdir -p "$OUT"

# Lista GIF-ów z plików i folderów
files=()
for a in "$@"; do
  if [ -d "$a" ]; then
    while IFS= read -r -d '' f; do files+=("$f"); done < <(find "$a" -maxdepth 1 -type f \( -iname '*.gif' \) -print0 | sort -z)
  elif [ -f "$a" ]; then
    files+=("$a")
  else
    echo "Pomijam (nie ma takiego pliku): $a" >&2
  fi
done
[ ${#files[@]} -gt 0 ] || { echo "Nie znaleziono GIF-ów." >&2; exit 1; }

size(){ wc -c < "$1" | tr -d ' '; }
human(){ awk -v b="$1" 'BEGIN{ if(b>=1048576) printf "%.1f MB", b/1048576; else printf "%.0f KB", b/1024 }'; }

# Filtr: (opcjonalnie stałe fps), czarne tło pod przezroczystością, parzyste wymiary
vf=""
[ -n "$FPS" ] && vf="fps=${FPS},"
if [ -n "$MAXW" ]; then
  vf+="scale='trunc(min(iw,${MAXW})/2)*2':-2:flags=lanczos"
else
  vf+="scale='trunc(iw/2)*2':'trunc(ih/2)*2'"
fi
vf+=",format=yuv420p"

ok=0; fail=0; before=0; after=0
for in in "${files[@]}"; do
  base="$(basename "${in%.*}")"
  dir="${OUT:-$(dirname "$in")}"
  if [ $PING -eq 1 ]; then out="$dir/${base}_pingpong.mp4"; else out="$dir/${base}.mp4"; fi
  if [ -e "$out" ] && [ $FORCE -eq 0 ]; then echo "Pomijam, już istnieje: $out (użyj -f, aby nadpisać)"; continue; fi

  if [ $PING -eq 1 ]; then
    filt="[0:v]${vf},split[a][b];[b]reverse,trim=start_frame=1,setpts=PTS-STARTPTS[r];[a][r]concat=n=2:v=1:a=0[v]"
    args=(-filter_complex "$filt" -map "[v]")
  else
    args=(-vf "$vf")
  fi

  printf '→ %s … ' "$in"
  if ffmpeg -hide_banner -loglevel error -y -i "$in" "${args[@]}" \
       -an -c:v libx264 -preset slow -crf "$CRF" -g 6 -keyint_min 1 \
       -movflags +faststart "$out" </dev/null; then
    b=$(size "$in"); a=$(size "$out"); before=$((before+b)); after=$((after+a)); ok=$((ok+1))
    echo "$(human "$b") → $(human "$a")  ($out)"
  else
    echo "BŁĄD"; fail=$((fail+1)); rm -f "$out"
  fi
done

echo
echo "Gotowe: $ok, błędy: $fail. Razem $(human $before) → $(human $after)."
[ $fail -eq 0 ]
