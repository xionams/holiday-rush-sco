#!/usr/bin/env bash
# Re-makes the demo video from the running dev stack (default compose project): video/demo.mp4, demo.srt, youtube.txt.
# Needs Docker, git and ffmpeg on the host. Playwright runs in the pinned image with --network host, as scripts/screenshots.sh.
# The SuperUser password is read from video/.superuser-password (chmod 600, git-ignored); it is mounted into the container
# as a file and never printed. The portal login happens off camera, and the script always logs out at the end.
# It changes the dev stack's state: it replays the humid week (a demo SCO issue closes and a new one opens).
# Env: HR_WEB_PORT (52773). Do not run two copies at once.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
PW=1.65.2
OUT=video
W=$OUT/work
PWFILE=$OUT/.superuser-password
NAME=hr-record-demo
[ -f "$PWFILE" ] || { echo "missing $PWFILE (SuperUser password, one line)" >&2; exit 1; }
[ -n "${ONLY:-}" ] || rm -rf "$W"
mkdir -p "$W/term" "$W/seg" "$W/mp4"
CWD="~/${ROOT#"$HOME"/}"

iris() { docker compose exec -T sco iris session IRIS -U SC; }
# A real command against the dev stack; writes the command and its real output for the terminal page.
run_term() {
  local name=$1 body=$2 out
  out=$(iris <<<"$body" 2>&1)
  {
    printf 'PROMPT\t%s\t%s\n' "$CWD" "docker compose exec -T sco iris session IRIS -U SC <<'EOS'"
    while IFS= read -r l; do printf 'CONT\t%s\n' "$l"; done <<<"$body"
    printf 'CONT\tEOS\n'
    printf '%s\n' "$out" | sed '/^[[:space:]]*$/d'
  } >"$W/term/$name.txt"
  echo "$name: $(printf '%s' "$out" | tr -s '\n' ' ')"
}
CMD_A='write ##class(HolidayRush.Humidity.Rule).Evaluate("LOC-WARE-001", 60, ##class(HolidayRush.Humidity.Reading).NowUtc(), 1, .sc),!
halt'
CMD_B='write $system.Status.IsOK(##class(HolidayRush.Humidity.Demo).SeedEpisode(1)),!
halt'

# Off camera: start from one open demo humidity issue, as after install (the script's "second take" step).
echo "reset: $(iris <<<"$CMD_B" | sed '/^[[:space:]]*$/d' | tr '\n' ' ')"

# Install shot: a real git clone and a real docker compose ps of the running stack.
# (No real `docker compose up` here: it would rebuild the dev stack. The build was done before recording.)
CLONE=$W/clone
mkdir -p "$CLONE"
CLONE_CWD="$CWD/$CLONE"
{
  printf 'PROMPT\t%s\t%s\n' "$CLONE_CWD" "git clone https://github.com/xionams/holiday-rush-sco.git"
  (cd "$CLONE" && git clone --progress https://github.com/xionams/holiday-rush-sco.git 2>&1) | tr '\r' '\n' |
    awk 'NF && (!/[0-9]+% \(/ || /done/)'
  printf 'PROMPT\t%s\t%s\n' "$CLONE_CWD" "cd holiday-rush-sco"
  printf 'PROMPT\t%s\t%s\n' "$CLONE_CWD/holiday-rush-sco" "ls"
  (cd "$CLONE/holiday-rush-sco" && ls -C -w 110)
  printf 'PROMPT\t%s\t%s\n' "$CWD" 'docker compose ps --format "table {{.Name}}\t{{.Service}}\t{{.Status}}"'
  docker compose ps --format "table {{.Name}}\t{{.Service}}\t{{.Status}}" | expand -t 4
} >"$W/term/clone.txt"
rm -rf "$CLONE"

docker rm -f "$NAME" >/dev/null 2>&1 || true
docker run -d --name "$NAME" --network host --user "$(id -u):$(id -g)" -e HOME=/tmp \
  -e BASE="http://localhost:${HR_WEB_PORT:-52773}" \
  -v "$ROOT/scripts/record-demo.mjs:/in/record-demo.mjs:ro" -v "$ROOT/$W:/work" -v "$ROOT:/repo:ro" \
  -v "$ROOT/$PWFILE:/pw:ro" \
  "mcr.microsoft.com/playwright:v$PW-noble" sleep infinity >/dev/null
rec() { docker exec "$NAME" bash -c "cd /tmp/w && node record-demo.mjs $1"; }
cleanup() { rec logout || true; docker rm -f "$NAME" >/dev/null 2>&1 || true; }
trap cleanup EXIT
docker exec "$NAME" bash -c "mkdir -p /tmp/w && cd /tmp/w && npm i --silent --no-audit --no-fund playwright@$PW >/dev/null && cp /in/record-demo.mjs ."

ALL=(s01-overview s02-install s03-summary s04-actions s05-atrisk s06-usenext s07-apidocs s08-suppliers s09-late
  s10-hum1 s11-termA s12-hum2 s13-termB s14-hum3 s15-dashboard s16-kpis s17-dataset s18-wrap)
SEGS=("${ALL[@]}")
# ONLY="s05-atrisk s06-usenext": re-take some segments, keep the others from the last run, then assemble.
# (Re-take the humidity segments s10 to s14 together: they follow the stack's state.)
[ -n "${ONLY:-}" ] && read -ra SEGS <<<"$ONLY"
rec login
rec cards
for s in "${SEGS[@]}"; do
  case $s in
    s11-termA) run_term termA "$CMD_A" ;;
    s13-termB) run_term termB "$CMD_B" ;;
  esac
  rec "$s"
done
rec logout

# Assemble: title card, the trimmed segments, end card. H.264 1600x900 30 fps, silent AAC track.
enc=(-c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -r 30 -an)
ffmpeg -loglevel error -y -loop 1 -t 3 -i "$W/title.png" -vf "scale=1600:900" "${enc[@]}" "$W/mp4/00-title.mp4"
ffmpeg -loglevel error -y -loop 1 -t 3 -i "$W/end.png" -vf "scale=1600:900" "${enc[@]}" "$W/mp4/99-end.mp4"
: >"$W/durations.txt"
printf "file '%s'\n" "$ROOT/$W/mp4/00-title.mp4" >"$W/concat.txt"
for s in "${ALL[@]}"; do
  read -r off dur <"$W/seg/$s.trim"
  ffmpeg -loglevel error -y -ss "$off" -i "$W/seg/$s.webm" -t "$dur" -vf "scale=1600:900,fps=30" "${enc[@]}" "$W/mp4/$s.mp4"
  echo "$s $(ffprobe -v error -show_entries format=duration -of csv=p=0 "$W/mp4/$s.mp4")" >>"$W/durations.txt"
  printf "file '%s'\n" "$ROOT/$W/mp4/$s.mp4" >>"$W/concat.txt"
done
printf "file '%s'\n" "$ROOT/$W/mp4/99-end.mp4" >>"$W/concat.txt"
ffmpeg -loglevel error -y -f concat -safe 0 -i "$W/concat.txt" -f lavfi -i anullsrc=r=48000:cl=stereo \
  -map 0:v -map 1:a -c:v copy -c:a aac -b:a 64k -shortest -movflags +faststart "$OUT/demo.mp4"
rec srt
cp "$W/demo.srt" "$OUT/demo.srt"; cp "$W/youtube.txt" "$OUT/youtube.txt"
echo "video: $OUT/demo.mp4 ($(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT/demo.mp4") s)"
