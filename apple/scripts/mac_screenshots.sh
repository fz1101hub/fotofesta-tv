#!/bin/bash
# Schermate dell'app per Mac: ogni scenario di ScreenshotScenario.swift in una finestra vera, in chiaro e in
# scuro. Uso, dalla cartella apple dopo `xcodegen generate`: scripts/mac_screenshots.sh [lingua] [calendario|giochi]
# Se l'app si chiude da sola o la finestra non compare, il passo fallisce.
set -euo pipefail

LANGUAGE="${1:-it}"
# "calendario" o "giochi": solo quelle schermate.
ONLY="${2:-tutto}"
case "$LANGUAGE" in
  it) LOCALE=it_IT ;; fr) LOCALE=fr_FR ;; es) LOCALE=es_ES ;; de) LOCALE=de_DE ;; *) LOCALE=en_US ;;
esac
OUT="build/mac-screenshots"
mkdir -p "$OUT"
sw_vers

xcodebuild build -project FotoFestaTV.xcodeproj -scheme FotoFestaMac -configuration Debug \
  -destination "platform=macOS" -derivedDataPath build/mac-debug \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= -quiet
APP="$PWD/build/mac-debug/Build/Products/Debug/FotoFesta TV.app/Contents/MacOS/FotoFesta TV"

# Numero della finestra davanti alle altre di un processo (Impostazioni sta sopra la principale), per
# fotografare solo quella: gli avvisi di sistema (rete locale, fotocamera) restano fuori.
cat > build/window_id.swift <<'SWIFT'
import CoreGraphics
import Foundation
let pid = Int(CommandLine.arguments[1])!
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
let own = windows.filter { $0[kCGWindowOwnerPID as String] as? Int == pid && $0[kCGWindowLayer as String] as? Int == 0 }
func area(_ window: [String: Any]) -> Double {
    let bounds = window[kCGWindowBounds as String] as? [String: Double] ?? [:]
    return (bounds["Width"] ?? 0) * (bounds["Height"] ?? 0)
}
// L'elenco va dalla finestra più avanti alla più indietro; quelle minuscole sono di servizio.
if let front = own.first(where: { area($0) > 40_000 }), let id = front[kCGWindowNumber as String] as? Int { print(id) }
SWIFT
swiftc -O build/window_id.swift -o build/window_id

# Lo schermo virtuale del runner parte da 1024×768: alla misura più grande che c'è la finestra è quella vera.
cat > build/display.swift <<'SWIFT'
import CoreGraphics
let display = CGMainDisplayID()
let modes = (CGDisplayCopyAllDisplayModes(display, nil) as? [CGDisplayMode] ?? []).filter { $0.width <= 1920 && $0.height <= 1200 }
print("Schermo:", modes.map { "\($0.width)x\($0.height)" }.joined(separator: " "))
if let best = modes.max(by: { $0.width * $0.height < $1.width * $1.height }) {
    // Per la sessione: CGDisplaySetDisplayMode tornerebbe indietro alla fine di questo programma.
    var config: CGDisplayConfigRef?
    CGBeginDisplayConfiguration(&config)
    CGConfigureDisplayWithDisplayMode(config, display, best, nil)
    print("Scelto \(best.width)x\(best.height):", CGCompleteDisplayConfiguration(config, .forSession).rawValue)
}
SWIFT
swiftc -O build/display.swift -o build/display && build/display || true

PID=""
stop() {
  [ -n "$PID" ] || return 0
  kill "$PID" 2>/dev/null || true
  wait "$PID" 2>/dev/null || true
  PID=""
}
trap stop EXIT

FAILED=0
# shot <scenario> <secondi> <Light|Dark>
shot() {
  FOTOFESTA_SCREENSHOT="$1" FOTOFESTA_APPEARANCE="$3" "$APP" -AppleLanguages "($LANGUAGE)" -AppleLocale "$LOCALE" \
    -ApplePersistenceIgnoreState YES > "$OUT/$1-$3.log" 2>&1 &
  PID=$!
  sleep "$2"
  if ! kill -0 "$PID" 2>/dev/null; then
    echo "::error::L'app per Mac si è chiusa nello scenario $1 ($3)"
    tail -20 "$OUT/$1-$3.log"
    FAILED=1
    PID=""
    return
  fi
  # Il primo avvio dopo l'installazione può metterci di più: si aspetta la finestra, e poi che si riempia.
  local window
  window=$(build/window_id "$PID")
  for waited in $(seq 20); do
    [ -z "$window" ] || break
    sleep 1
    window=$(build/window_id "$PID")
    if [ -n "$window" ]; then
      echo "Finestra di $1 ($3) dopo altri $waited secondi"
      sleep 4
    fi
  done
  if [ -n "$window" ]; then
    screencapture -x -o -l "$window" "$OUT/$1-$3.png"
  else
    echo "::error::Nessuna finestra nello scenario $1 ($3)"
    FAILED=1
  fi
  stop
}

# Calendario a sorpresa; l'ultimo scenario lo lascia vuoto.
calendar() {
  local scenario
  # Il primo prepara il calendario di esempio, copiando le foto: più lento degli altri.
  shot calendar_grid 15 Light
  for scenario in calendar_grid calendar_edit calendar_home calendar_setup; do
    shot "$scenario" 8 Light
    shot "$scenario" 8 Dark
  done
  for scenario in look_birth look_halloween; do shot "calendar_$scenario" 8 Dark; done
  for scenario in short finished note door change box box_chosen pick phone look_wedding look_trip look_birth look_holiday look_halloween look_graduation look_other setup; do
    shot "calendar_$scenario" 8 Light
  done
}

# Menu dei giochi con i telefoni e giochi con le foto della raccolta, nei loro momenti.
photo_games() {
  for scenario in play_merchant play_talk play_clue play_comic photo_talk_ready photo_comic_vote; do shot "wave_$scenario" 10 Light; done
  shot wave_play_timeline 18 Light
  shot wave_photo_talk_vote 26 Light
  shot wave_photo_merchant_draw 14 Dark
}

if [ "$ONLY" = giochi ]; then
  shot home 15 Light
  shot wave_party_games 8 Light
  shot wave_party_games 8 Dark
  shot memory_teams 8 Light
  photo_games
  exit "$FAILED"
fi
if [ "$ONLY" = calendario ]; then
  # Un avvio a vuoto: il primo dopo l'installazione è lento.
  shot home 15 Light
  calendar
  exit "$FAILED"
fi

# I giochi prima della festa: chiusa a metà, la festa riprende e alla raccolta restano le sue foto.
for scenario in home settings_slideshow settings_party games puzzle_game memory guests party_slideshow network library \
  wave_party_games wave_shows wave_tombola wave_teams history; do
  shot "$scenario" 8 Light
  shot "$scenario" 8 Dark
done
for screen in guest_wifi announce guestbook awards poll tombola_calls door museum stats recap book_ready souvenir_comic \
  chapters bets tournament differences quiz_hosts teletext credits \
  play_draw_guess play_caption play_cities play_dictionary play_rather play_wolves play_sequence play_taboo play_know; do
  shot "wave_$screen" 9 Light
done
for scenario in settings_music settings_venue settings_devices settings_privacy guide_photos guide_party guide_qr history_party; do shot "$scenario" 6 Light; done
shot after_show 9 Light
calendar
photo_games
# Il bingo si riempie un numero alla volta.
shot wave_bingo 20 Light
ls "$OUT"/*.png | wc -l
exit "$FAILED"
