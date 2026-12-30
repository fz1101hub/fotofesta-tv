#!/bin/bash
# Schermate dell'app nell'emulatore Android TV, una per scenario (vedi
# app/src/debug/java/it/fotofesta/tv/ScreenshotScenario.kt).
# Uso, dalla cartella principale, con l'emulatore acceso e l'APK di debug compilato:
#   scripts/android_screenshots.sh <lingua> <store|checks|waves|calendar|games>
# "store": le schermate per Google Play a piena risoluzione (JPEG 1920x1080). "checks": tutte le
# schermate, ridotte, comprese cartelle condivise, cartelle di rete e video dai server di
# scripts/android_test_servers.sh. "waves": le schermate delle funzioni per la festa (giochi con i
# telefoni, spettacoli, ingresso, dispositivi) con una festa piena. "calendar": il calendario a sorpresa.
# "games": il menu dei giochi con i telefoni e i giochi con le foto, nei momenti che contano. Le PNG finiscono in build/screenshots/<lingua>-<insieme>; alla fine il
# log riporta ogni schermata in JPEG base64, fra "===SHOT nome===" e "===END===". Il passo fallisce se
# l'app si chiude da sola o se uno scenario non arriva alla sua schermata.
set -euo pipefail

LANGUAGE="${1:-it}"
SET="${2:-checks}"
case "$LANGUAGE" in
  it) LOCALE=it-IT ;; fr) LOCALE=fr-FR ;; es) LOCALE=es-ES ;; de) LOCALE=de-DE ;; *) LOCALE=en-US ;;
esac
PACKAGE=it.fotofesta.tv
APK=app/build/outputs/apk/play/debug/app-play-debug.apk
OUT="build/screenshots/$LANGUAGE-$SET"
# Il computer che ospita l'emulatore, visto dall'emulatore, e l'accesso al Samba di prova.
HOST=10.0.2.2
SMB_PASSWORD="${SMB_PASSWORD:-prova-festa}"
SHOTS=()
FAILED=0
mkdir -p "$OUT"

adb wait-for-device
adb shell wm size
adb install -r -g "$APK"
# Lingua dell'app (Android 13+): l'app la dichiara in res/xml/locales_config.xml.
adb shell cmd locale set-app-locales "$PACKAGE" --locales "$LOCALE"
adb shell cmd locale get-app-locales "$PACKAGE" || true
# Niente salvaschermo né standby durante le schermate.
adb shell settings put secure screensaver_enabled 0 || true
adb shell svc power stayon true || true
adb logcat -c || true

status() { adb shell run-as "$PACKAGE" cat cache/screenshot-status.txt 2>/dev/null | tr -d '\r' || true; }

alive() { adb shell pidof "$PACKAGE" >/dev/null 2>&1; }

launch() {
  adb shell run-as "$PACKAGE" rm -f cache/screenshot-status.txt >/dev/null 2>&1 || true
  adb shell am start -W -S -n "$PACKAGE/.MainActivity" \
    --es fotofesta.screenshot "$1" \
    --es fotofesta.smb "$HOST:4450" --es fotofesta.smb_user festa --es fotofesta.smb_password "$SMB_PASSWORD" \
    --es fotofesta.dlna "http://$HOST:8200/rootDesc.xml" >/dev/null
}

# La home della TV, con un suo suggerimento, può mettersi davanti all'app; dietro, la festa si ferma.
covered() {
  local front
  front=$(adb shell dumpsys activity activities 2>/dev/null | grep -i "resumedActivity" || true)
  [[ -n "$front" && "$front" != *"$PACKAGE/"* ]]
}

# settled <secondi massimi> <secondi di attesa dopo>: aspetta lo scenario e lascia il suo stato in STATE.
settled() {
  STATE=""
  for _ in $(seq $(($1 * 2))); do
    STATE=$(status)
    [[ "$STATE" == ready* || "$STATE" == error* ]] && break
    alive || break
    sleep 0.5
  done
  sleep "$2"
}

# Schermata quando lo scenario è pronto, dopo qualche secondo per le immagini.
capture() {
  local scenario=$1 settle=$2 timeout=$3
  settled "$timeout" "$settle"
  if alive && covered; then
    echo "::warning::$scenario: davanti all'app c'era un'altra schermata della TV, si riprova"
    adb shell input keyevent KEYCODE_BACK
    sleep 2
    launch "$scenario"
    settled "$timeout" "$settle"
    if alive && covered; then
      echo "::error::Scenario $scenario: l'app è rimasta coperta"
      FAILED=1
    fi
  fi
  if ! alive; then
    echo "::error::L'app si è chiusa nello scenario $scenario"
    adb logcat -d -b crash | tail -80 || true
    FAILED=1
    return
  fi
  case "$STATE" in
    ready*) echo "$scenario: pronto" ;;
    error*) echo "::error::Scenario $scenario: ${STATE#error: }"; FAILED=1 ;;
    *) echo "::error::Scenario $scenario non pronto dopo ${timeout}s (stato: ${STATE:-nessuno})"; FAILED=1 ;;
  esac
  adb exec-out screencap -p > "$OUT/$scenario.png"
  SHOTS+=("$scenario")
}

# shoot <scenario> [secondi di attesa dopo "ready"] [secondi massimi per arrivarci]
shoot() {
  launch "$1"
  capture "$1" "${2:-3}" "${3:-90}"
}

if [ "$SET" = store ]; then
  shoot home 4
  shoot slideshow 5
  shoot party 4
  shoot guest_slideshow 3
  shoot games 3
  shoot who_phone 3
  shoot puzzle_game 4
  shoot mosaic 3
elif [ "$SET" = calendar ]; then
  for screen in setup new edit box box_chosen pick phone home; do
    shoot "calendar_$screen" 3
  done
  shoot calendar 4
  shoot calendar_short 4
  shoot calendar_finished 4
  shoot calendar_note 4
  for look in birthday wedding trip birth holiday halloween graduation other; do
    shoot "calendar_look_$look" 4
  done
  # Le animazioni dell'emulatore sono spente: per vedere lo sportello a metà si accendono, dieci volte più lente.
  adb shell settings put global animator_duration_scale 10
  shoot calendar_door 6
  # La porta stregata cigola a lungo prima di spalancarsi.
  for look in birthday:9 wedding:9 trip:10 birth:7 holiday:7 halloween:14 graduation:5 other:6; do
    shoot "calendar_look_${look%:*}_open" "${look#*:}"
  done
  adb shell settings put global animator_duration_scale 0
elif [ "$SET" = games ]; then
  shoot wave_party_games 3
  shoot essential_games 3
  # Il menu più in basso, con i gruppi e i loro titoli.
  launch wave_party_games
  settled 90 3
  for page in 1 2 3; do
    for _ in 1 2; do adb shell input keyevent KEYCODE_DPAD_DOWN; sleep 0.4; done
    sleep 1
    adb exec-out screencap -p > "$OUT/party_games_$page.png"
    SHOTS+=("party_games_$page")
  done
  for game in merchant talk timeline clue comic dub draw_guess caption likely rather know; do
    shoot "play_$game" 2
  done
  for moment in talk_ready talk_vote timeline_result clue_vote comic_write comic_vote dub_vote; do
    shoot "photo_$moment" 2
  done
  shoot photo_merchant_draw 1 150
  shoot memory 3
  shoot memory_teams 3
  # Dalla prima carta su ai pulsanti: livello più difficile e due squadre, poi giù a girare una carta.
  for key in DPAD_UP DPAD_CENTER DPAD_RIGHT DPAD_CENTER; do adb shell input keyevent "KEYCODE_$key"; sleep 0.6; done
  adb exec-out screencap -p > "$OUT/memory_level.png"
  for key in DPAD_DOWN DPAD_CENTER DPAD_LEFT; do adb shell input keyevent "KEYCODE_$key"; sleep 0.6; done
  adb exec-out screencap -p > "$OUT/memory_card.png"
  SHOTS+=(memory_level memory_card)
elif [ "$SET" = waves ]; then
  for screen in guestbook announce guest_wifi awards poll lottery party_games tournament bets toast coins \
    bingo tombola tombola_calls teams shows rewind barcode photo_mosaic credits teletext sky stats buzzer camera door extra_screen anywhere \
    phone_wall network_check absent artwork sound_show living_qr dream museum chapters on_this_day \
    differences quiz_hosts quiz_kids quiz_songs devices; do
    shoot "wave_$screen" 4
  done
  for game in draw_guess drawing_wall story whisper compliments missions paparazzi same_moment recreate mole capsule caption truths potato likely cities mime dare \
    rather closest know dictionary taboo wolves sequence; do
    shoot "play_$game" 2
  done
  shoot caption_slideshow 2 150
  for section in music tv screensaver privacy; do
    shoot "settings_$section" 2
  done
  for screen in guide_photos guide_party guide_qr essential_games essential_shows essential_settings; do
    shoot "$screen" 2
  done
  shoot history 3
  shoot history_party 3
  shoot recap_setup 2
  shoot souvenir_comic 3
  shoot souvenir_cover 3
  shoot book_ready 3
  # Il PDF fatto dall'emulatore, da sfogliare insieme alle schermate.
  adb exec-out run-as it.fotofesta.tv cat cache/book/book.pdf > "$OUT/book.pdf" || true
  shoot recap_ready 3 200
  # Il video fatto dall'emulatore, da guardare insieme alle schermate.
  adb exec-out run-as it.fotofesta.tv cat cache/recap/video.mp4 > "$OUT/recap.mp4" || true
  # Per ultimo: cambia le impostazioni salvate dello slideshow.
  shoot event_frame 4
  # Dopo la sigla d'apertura, che copre cornice e simboli.
  shoot theme_halloween 9
  shoot theme_christmas 9
else
  shoot home 4
  shoot slideshow 5
  shoot settings 2
  shoot settings_party 2
  shoot games 2
  shoot memory 3
  shoot mystery 3
  shoot puzzle 2
  shoot puzzle_game 4
  shoot guests 2
  shoot party 4
  shoot guest_slideshow 3
  shoot who_game 3
  shoot who_phone 3
  shoot awards 3
  shoot review 3
  shoot browser 3
  shoot icloud 3
  shoot smb_login 2
  # OK sul campo con il fuoco: solo ora si scrive, con la tastiera aperta.
  adb shell input keyevent KEYCODE_DPAD_CENTER
  sleep 3
  adb exec-out screencap -p > "$OUT/smb_keyboard.png"
  SHOTS+=(smb_keyboard)
  shoot smb_error 2
  shoot smb_shares 2
  shoot smb_folder 2
  shoot smb_slideshow 3 120
  shoot smb_video 1 150
  # La cartella condivisa in uso compare nel browser, pronta da riaprire.
  shoot browser_saved 3
  shoot dlna 2
  shoot dlna_folder 2
  shoot dlna_slideshow 3 120
  shoot dlna_video 1 150
  # Per ultimi: cambiano le impostazioni salvate dello slideshow.
  shoot mosaic 3
  shoot countdown 3
fi
adb shell am force-stop "$PACKAGE" || true

echo "--- Log dell'app (avvisi ed errori) ---"
adb logcat -d '*:W' | grep -E "FotoFesta|AndroidRuntime|ExoPlayer|MediaCodec" | tail -150 || true

for shot in "${SHOTS[@]}"; do
  if [ "$SET" = store ]; then
    ffmpeg -y -loglevel error -i "$OUT/$shot.png" -q:v 3 "$OUT/$shot.jpg"
  else
    ffmpeg -y -loglevel error -i "$OUT/$shot.png" -vf scale=1280:-2 -q:v 5 "$OUT/$shot.jpg"
  fi
  echo "===SHOT $shot==="
  base64 -w 0 "$OUT/$shot.jpg" | fold -w 8000
  echo
  echo "===END==="
done

exit "$FAILED"
