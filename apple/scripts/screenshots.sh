#!/bin/bash
# Schermate dell'app nel simulatore Apple TV, una per scenario (vedi ScreenshotScenario.swift).
# Uso, dalla cartella apple dopo `xcodegen generate`: scripts/screenshots.sh [lingua] [calendario|giochi]
# Le PNG a piena risoluzione finiscono in build/screenshots; alla fine il log riporta anche una
# versione ridotta di ogni schermata in base64, fra "===SHOT nome===" e "===END===".
set -euo pipefail

LANGUAGE="${1:-it}"
# "calendario" o "giochi": solo quelle schermate, per provarne una modifica in pochi minuti.
ONLY="${2:-tutto}"
case "$LANGUAGE" in
  it) LOCALE=it_IT ;; fr) LOCALE=fr_FR ;; es) LOCALE=es_ES ;; de) LOCALE=de_DE ;; *) LOCALE=en_US ;;
esac
OUT="build/screenshots"
BUNDLE_ID="it.fotofesta.tv"
# La festa resta accesa fra un avvio e l'altro: gli scenari della festa vanno per ultimi.
SCENARIOS=(home slideshow settings games memory mystery puzzle puzzle_game guests party party_slideshow)
SHOTS=()

# Simulatore Apple TV con il runtime tvOS più recente, preferendo il modello 4K.
pick_device() {
  xcrun simctl list devices available -j | python3 -c '
import json, re, sys
best = None
for runtime, items in json.load(sys.stdin)["devices"].items():
    if "tvOS" not in runtime:
        continue
    version = [int(n) for n in re.findall(r"\d+", runtime.split("tvOS")[-1])]
    for device in items:
        key = (version, "4K" in device["name"] and "1080p" not in device["name"])
        if best is None or key > best[0]:
            best = (key, device["udid"])
print(best[1] if best else "")
'
}

pick_runtime() {
  xcrun simctl list runtimes available -j | python3 -c '
import json, sys
runtimes = [r for r in json.load(sys.stdin)["runtimes"] if "tvOS" in r.get("platform", r.get("name", ""))]
runtimes.sort(key=lambda r: [int(n) for n in r["version"].split(".")])
print(runtimes[-1]["identifier"] if runtimes else "")
'
}

DEVICE=$(pick_device)
if [ -z "$DEVICE" ]; then
  RUNTIME=$(pick_runtime)
  if [ -z "$RUNTIME" ]; then
    xcodebuild -downloadPlatform tvOS
    RUNTIME=$(pick_runtime)
  fi
  DEVICE=$(xcrun simctl create "Apple TV 4K" com.apple.CoreSimulator.SimDeviceType.Apple-TV-4K-3rd-generation-4K "$RUNTIME")
fi
echo "Simulatore: $DEVICE"
xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl bootstatus "$DEVICE" -b

xcodebuild build \
  -project FotoFestaTV.xcodeproj \
  -scheme FotoFestaTV \
  -configuration Debug \
  -destination "platform=tvOS Simulator,id=$DEVICE" \
  -derivedDataPath build/sim \
  CODE_SIGNING_ALLOWED=NO \
  -quiet
xcrun simctl install "$DEVICE" "build/sim/Build/Products/Debug-appletvsimulator/FotoFesta TV.app"

mkdir -p "$OUT"
URL_FILE="$(xcrun simctl get_app_container "$DEVICE" "$BUNDLE_ID" data)/Library/Caches/screenshot-guest-url.txt"

launch() {
  xcrun simctl terminate "$DEVICE" "$BUNDLE_ID" 2>/dev/null || true
  rm -f "$URL_FILE"
  SIMCTL_CHILD_FOTOFESTA_SCREENSHOT="$1" xcrun simctl launch "$DEVICE" "$BUNDLE_ID" \
    -AppleLanguages "($LANGUAGE)" -AppleLocale "$LOCALE"
}

# Schermata dopo un'attesa. Se l'app si è chiusa da sola, è un crash: il passo fallisce. L'elenco si
# legge tutto prima di cercarlo: con pipefail, grep -q che smette di leggere farebbe fallire
# launchctl (SIGPIPE).
capture() {
  sleep "$2"
  running=$(xcrun simctl spawn "$DEVICE" launchctl list)
  if ! grep -q "UIKitApplication:$BUNDLE_ID" <<<"$running"; then
    echo "::error::L'app si è chiusa nello scenario $1"
    exit 1
  fi
  xcrun simctl io "$DEVICE" screenshot "$OUT/$1.png"
  SHOTS+=("$1")
}

# Manda una foto come la pagina per i telefoni: POST /photos con la chiave dell'indirizzo del QR.
upload() {
  for _ in $(seq 60); do [ -s "$URL_FILE" ] && break; sleep 0.5; done
  if [ ! -s "$URL_FILE" ]; then
    echo "::error::La festa non ha un indirizzo per gli invitati"
    exit 1
  fi
  url=$(cat "$URL_FILE")
  curl -fsS --max-time 30 -X POST \
    -H "X-FotoFesta-Key: $(sed 's|.*?k=||' <<<"$url")" \
    -H "X-FotoFesta-Sender: $2" \
    -H "Content-Type: image/jpeg" \
    --data-binary "@$1" "$(sed 's|/?k=.*||' <<<"$url")/photos"
  echo
}

# Risponde dal telefono di due invitati, come la pagina della festa: GET /game e POST /game/answer.
answer_phones() {
  local url key base round=""
  url=$(cat "$URL_FILE")
  key=$(sed 's|.*?k=||' <<<"$url")
  base=$(sed 's|/?k=.*||' <<<"$url")
  for _ in $(seq 60); do
    round=$(curl -fsS --max-time 5 -H "X-FotoFesta-Key: $key" "$base/game" \
      | python3 -c 'import json, sys; print(json.load(sys.stdin).get("round") or "")' || true)
    [ -n "$round" ] && break
    sleep 0.5
  done
  if [ -z "$round" ]; then
    echo "::error::Nessuna domanda per i telefoni"
    exit 1
  fi
  curl -fsS --max-time 10 -H "X-FotoFesta-Key: $key" \
    --data "round=$round&choice=0&player=telefono-giulia&name=Giulia" "$base/game/answer"
  echo
  curl -fsS --max-time 10 -H "X-FotoFesta-Key: $key" \
    --data "round=$round&choice=1&player=telefono-marco&name=Marco" "$base/game/answer"
  echo
}

# Calendario a sorpresa; l'ultimo scenario lo lascia vuoto.
calendar() {
  local screen
  for screen in grid short finished note door edit change box box_chosen pick phone home \
    look_wedding look_trip look_birth look_holiday look_halloween look_graduation look_other setup; do
    launch "calendar_$screen"
    capture "calendar_$screen" 8
  done
}

# Menu dei giochi con i telefoni e giochi con le foto della raccolta, nei loro momenti.
photo_games() {
  local screen
  for screen in party_games play_talk play_dub play_clue play_comic photo_talk_ready \
    photo_clue_vote photo_comic_write photo_comic_vote; do
    launch "wave_$screen"
    capture "wave_$screen" 11
  done
  # Le foto vanno avanti dal telefono di chi parla, una alla volta.
  launch wave_photo_talk_vote
  capture wave_photo_talk_vote 26
  launch wave_photo_dub_vote
  capture wave_photo_dub_vote 14
  launch wave_photo_timeline_result
  capture wave_photo_timeline_result 7
  launch wave_play_timeline
  capture wave_play_timeline 18
  launch wave_play_merchant
  capture wave_play_merchant 18
  launch wave_photo_merchant_draw
  capture wave_photo_merchant_draw 14
}

if [ "$ONLY" = giochi ]; then
  photo_games
  for screen in draw_guess caption rather know likely truths; do
    launch "wave_play_$screen"
    capture "wave_play_$screen" 9
  done
  for screen in essential_party_games memory memory_teams; do
    launch "$screen"
    capture "$screen" 6
  done
  exit 0
fi
if [ "$ONLY" = calendario ]; then
  calendar
  exit 0
fi

for scenario in "${SCENARIOS[@]}"; do
  launch "$scenario"
  capture "$scenario" 10
done

# Foto degli invitati: una verticale, come quelle dei telefoni, e una orizzontale.
sips -c 1440 1080 FotoFestaTV/Resources/Demo/demo_birthday.jpg --out "$OUT/guest_portrait.jpg" >/dev/null
sips -Z 1600 FotoFestaTV/Resources/Demo/demo_mountains.jpg --out "$OUT/guest_landscape.jpg" >/dev/null
launch party_upload
upload "$OUT/guest_portrait.jpg" Giulia
sleep 1
upload "$OUT/guest_landscape.jpg" Marco
capture guest_slideshow 4
capture party_photos 12
launch who_game
upload "$OUT/guest_portrait.jpg" Giulia
upload "$OUT/guest_landscape.jpg" Marco
capture who_game 6
launch who_phone
upload "$OUT/guest_portrait.jpg" Giulia
upload "$OUT/guest_landscape.jpg" Marco
answer_phones
capture who_phone 6
launch awards
upload "$OUT/guest_portrait.jpg" Giulia
upload "$OUT/guest_landscape.jpg" Marco
upload "$OUT/guest_portrait.jpg" Giulia
capture awards 6
# Con l'approvazione accesa la foto aspetta in "Da approvare".
launch review
upload "$OUT/guest_portrait.jpg" Sara
capture review 6
# Cartelle di rete: un server DLNA finto sul Mac, che lo scenario aggiunge con l'indirizzo, come
# senza l'entitlement multicast: cartella, sottocartella e slideshow con le sue foto.
launch network
capture network 8
# Il server gira in loopback, che lo scenario ammette solo nelle build di debug: così non serve il
# permesso della rete locale né l'indirizzo di rete del Mac.
python3 ../scripts/fake_dlna.py 127.0.0.1 FotoFestaTV/Resources/Demo > "$OUT/fake_dlna.log" 2>&1 &
DLNA_PID=$!
# Si aspetta che il server risponda dal Mac, prima di aprire l'app.
for _ in $(seq 20); do
  curl -fsS -m 2 -o /dev/null http://127.0.0.1:8200/rootDesc.xml && break
  sleep 0.5
done
curl -sS -m 5 -o /dev/null -w "curl dal Mac: %{http_code}\n" http://127.0.0.1:8200/rootDesc.xml || echo "::warning::Server DLNA finto non raggiungibile dal Mac"
SIMCTL_CHILD_FOTOFESTA_NETWORK_HOST=127.0.0.1 launch network_folder
capture network_folder 14
cat "$(dirname "$URL_FILE")/screenshot-network.txt" || echo "::warning::Nessuna diagnosi delle cartelle di rete"
SIMCTL_CHILD_FOTOFESTA_NETWORK_HOST=127.0.0.1 launch network_slideshow
capture network_slideshow 20
kill "$DLNA_PID" 2>/dev/null || true
cat "$OUT/fake_dlna.log"
# Libreria Foto: permesso concesso e foto demo aggiunte alla libreria del simulatore, se lo consente.
xcrun simctl privacy "$DEVICE" grant photos "$BUNDLE_ID" || echo "::warning::Permesso delle foto non concesso"
xcrun simctl addmedia "$DEVICE" FotoFestaTV/Resources/Demo/*.jpg || echo "::warning::Foto non aggiunte alla libreria"
launch library
capture library 8
launch library_slideshow
capture library_slideshow 14
# Funzioni per la festa, con una festa piena preparata dallo scenario stesso.
for screen in guests settings games guestbook announce guest_wifi awards poll lottery tournament bets toast coins teams tombola tombola_calls \
  shows recap souvenir book rewind barcode photo_mosaic credits teletext sky stats door phone_wall absent artwork sound_show living_qr \
  dream museum chapters on_this_day differences quiz_hosts quiz_kids devices \
  play_draw_guess play_wall play_story play_whisper play_compliments play_missions play_paparazzi play_moment \
  play_recreate play_mole play_capsule play_caption play_truths play_potato play_likely play_cities play_mime play_dare \
  play_rather play_closest play_know play_dictionary play_taboo play_wolves play_sequence caption_slideshow souvenir_comic souvenir_cover; do
  launch "wave_$screen"
  capture "wave_$screen" 9
done
photo_games
# Tra una casella e l'altra ogni telefono aspetta: tre giri prendono una quindicina di secondi.
launch wave_bingo
capture wave_bingo 24
# Video ricordo: il simulatore lo monta davvero; il file va con le schermate, per guardarlo.
launch wave_recap_ready
capture wave_recap_ready 60
film=$(ls "$(xcrun simctl get_app_container "$DEVICE" "$BUNDLE_ID" data)"/tmp/fotofesta-recap/*.mp4 2>/dev/null | head -1 || true)
if [ -n "$film" ]; then cp "$film" "$OUT/recap.mp4"; else echo "::error::Il video ricordo non è pronto"; FILM_MISSING=1; fi
# Fotolibro: il PDF fatto dal simulatore, da sfogliare insieme alle schermate.
launch wave_book_ready
capture wave_book_ready 20
book=$(ls "$(xcrun simctl get_app_container "$DEVICE" "$BUNDLE_ID" data)"/tmp/fotofesta-book/*.pdf 2>/dev/null | head -1 || true)
if [ -n "$book" ]; then cp "$book" "$OUT/book.pdf"; else echo "::error::Il fotolibro non è pronto"; BOOK_MISSING=1; fi
# Guida iniziale e modalità Essenziale (l'ultimo passo accende la festa, che qui è già in corso).
for screen in guide_photos guide_party guide_qr essential_games essential_party_games essential_settings history history_party; do
  launch "$screen"
  capture "$screen" 6
done
calendar
# Mosaico alla fine: cambia l'impostazione salvata. Dopo due cambi di foto le caselle sono piene.
launch mosaic
capture mosaic 20
launch wave_event_frame
capture wave_event_frame 10
for theme in halloween christmas; do
  launch "wave_theme_$theme"
  capture "wave_theme_$theme" 10
done
# La cabina chiede il permesso della fotocamera, e la richiesta resterebbe sopra le schermate dopo.
launch wave_photo_booth
capture wave_photo_booth 9
xcrun simctl terminate "$DEVICE" "$BUNDLE_ID" 2>/dev/null || true

for shot in "${SHOTS[@]}"; do
  sips -Z 1280 -s format jpeg -s formatOptions 80 "$OUT/$shot.png" --out "$OUT/$shot.jpg" >/dev/null
  echo "===SHOT $shot==="
  base64 -i "$OUT/$shot.jpg" | tr -d '\n' | fold -w 8000
  echo
  echo "===END==="
done
# In fondo, così le altre schermate ci sono comunque.
if [ -n "${FILM_MISSING:-}${BOOK_MISSING:-}" ]; then exit 1; fi
