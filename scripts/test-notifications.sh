#!/bin/sh
# Manual live-card and history check. Send a burst without pacing the sender.
set -eu

send() {
    timeout 4s notify-send -a "$1 · Test" -i "$2" -u "$3" -t 6500 -- "$4" "$5"
}

send Chat mail-message-new normal 'Maya' 'Are you free for a quick design review?'
send Builds applications-development low 'Panel checks passed' '44 Python · 8 shell · 344 QML'
send Calendar x-office-calendar normal 'Design review in 10 minutes' '14:30–15:00
Room 3 · Second floor'
send Chat mail-message-new normal 'Kai in #desktop' 'I tried switching from Battery to notifications and back. The indicator follows the active panel, but can you check whether the keyboard focus returns to your editor after pressing Escape?'
send Files folder-download low 'Download complete' 'harmony-preview.tar.gz · 18.4 MB'
send Builds applications-development normal 'Preview ready' 'linux-amd64 / release-candidate-2026.12.18'
send Chat mail-message-new normal 'Maya' 'Looks good to me 👍'
send Music audio-x-generic low 'Now playing' 'Quiet Hours — Northbound'
send Calendar x-office-calendar normal 'Room changed' 'Design review moved to Studio B.'
send Files folder-documents normal 'Three files shared with you' 'Panel review.pdf
Interaction notes.md
Reference screenshots.zip'
send Builds applications-development normal 'A deliberately long notification title to check wrapping and truncation at the edge of the panel' 'Short body.'
send Chat mail-message-new normal 'New message' ''
send Sync dialog-warning critical 'Test alert · Sync paused' 'Simulated only. Try dismissing this card.'

# Actions make notify-send wait. Print the selection, never execute it.
timeout 300s notify-send -a 'Calendar · Test' -i x-office-calendar -t 0 \
    -A 'default=Open' -A 'accept=Accept' -A 'maybe=Maybe' -A 'decline=Decline' \
    -A 'later=Remind me later' 'Invitation · Panel walkthrough' \
    'Test actions only. Choosing one won’t change your calendar.' || {
    result=$?
    [ "$result" -eq 124 ] || exit "$result"
}
