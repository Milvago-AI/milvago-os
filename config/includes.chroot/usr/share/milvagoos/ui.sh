# Dialog helpers shared by the installer and the session assistant. Source
# after palette.sh and strings.sh.
export GTK_THEME=$GTK
# The look is a GTK user stylesheet rendered by milvagoos-theme; pointing
# XDG_CONFIG_HOME at it applies it to these dialogs and to nothing else.
LOOK=assistant
# --fixed: a window that cannot be resized is a dialog for the compositor,
# which centers it instead of maximizing it like an app (theme/wayfire.ini).
# The look can change while a dialog is open: the installer's light/dark
# switch (milvagoos-theme installer-toggle) closes it, and it comes back with
# the same content in the new look. The colours written in its text are the
# old look's: swapped here, on every dialog, for the current look's. A list
# read from standard input is kept for that (not the install's progress,
# which streams and is never closed so).
ask() (
    in=
    case " $* " in
        *" --progress "*) ;;
        *) if [ -p /dev/stdin ]; then in=$(mktemp) && cat > "$in"; fi ;;
    esac
    while :; do
        . /usr/share/milvagoos/palette.sh
        export GTK_THEME=$GTK
        if [ "$MODE" = light ]; then swap='s/B6C0CE/4D596B/g; s/98A7B9/647083/g; s/6E8BFF/1F3FE6/g'
        else swap='s/4D596B/B6C0CE/g; s/647083/98A7B9/g; s/1F3FE6/6E8BFF/g'; fi
        n=$#
        for a; do set -- "$@" "$(printf '%s' "$a" | sed "$swap")"; done
        shift "$n"
        XDG_CONFIG_HOME=$HOME/.config/milvagoos/$LOOK yad --title=MilvagoOS --borders=28 \
            --fixed --undecorated --buttons-layout=center --text-align=center "$@" < "${in:-/dev/stdin}"
        status=$?
        [ -e "$HOME/.config/milvagoos/retheme" ] || break
        rm -f "$HOME/.config/milvagoos/retheme"
    done
    [ -z "$in" ] || rm -f "$in"
    exit "$status"
)
title() { printf "<span size='17000' weight='bold'>%s</span>" "$1"; }
note() { printf "<span foreground='#%s'>%s</span>" "$TEXT2" "$1"; }
kicker() { printf "<span size='9500' weight='bold' letter_spacing='1400' foreground='#%s'>%s</span>" "$ACCENT_TEXT" "$1"; }

# choices CURRENT CODE LABEL [CODE LABEL...]: a yad list, CURRENT's label preselected.
choices() {
    current=$1 list=
    shift
    while [ $# -gt 0 ]; do
        if [ "$1" = "$current" ]; then list="$list!^$2"; else list="$list!$2"; fi
        shift 2
    done
    printf %s "${list#!}"
}
language_choices() { choices "$1" en English fr Français es Español pt Português; }
language_code() {
    case $1 in
        Français) echo fr ;;
        Español) echo es ;;
        Português) echo pt ;;
        *) echo en ;;
    esac
}
# The label starts with the layout code: "${label%% *}" gives it back.
keyboard_choices() {
    kc=${1%%:*}
    # A layout taken from the full list (keyboard_screen) leads this short one.
    case " us gb fr be ca es latam br pt de it " in *" $kc "*) ;; *) printf '^%s!' "$kc" ;; esac
    choices "$kc" us 'us · English (US)' gb 'gb · English (UK)' \
        fr 'fr · Français (AZERTY)' be 'be · Belgique' ca 'ca · Canada' \
        es 'es · Español (España)' latam 'latam · Español (Latinoamérica)' \
        br 'br · Português (Brasil)' pt 'pt · Português (Portugal)' \
        de 'de · Deutsch' it 'it · Italiano'
}
# The keyboard layout is the compositor's: milvagoos-theme writes this choice
# into its settings, which it applies at once. Until someone chooses, the
# layout set at install applies (milvagoos-session).
# A keyboard is LAYOUT or LAYOUT:VARIANT (fr, fr:bepo), XKB's own names.
keyboard_file=$HOME/.config/milvagoos/keyboard
current_keyboard() {
    grep . "$keyboard_file" 2>/dev/null ||
        echo "${XKB_DEFAULT_LAYOUT:-us}${XKB_DEFAULT_VARIANT:+:$XKB_DEFAULT_VARIANT}"
}
set_keyboard() {
    mkdir -p "${keyboard_file%/*}"
    echo "$1" > "$keyboard_file"
    milvagoos-theme compositor
}
# keyboard_screen KEYBOARD: the second keyboard screen, as other installers
# have it: the layout's variants, a field to try the keys in, and every other
# layout one button away. The list is the system's own (xkb-data), cut to the
# names the install accepts. Each choice applies at once, so the field tests
# the real thing. Fails on Back, the keyboard then being as it was last tried.
# ponytail: the names are XKB's, in English in every language; its
# translations are not in the image.
xkb_list=/usr/share/X11/xkb/rules/evdev.lst
keyboard_screen() {
    kb_layout=${1%%:*} kb_variant=
    case $1 in *:*) kb_variant=${1#*:} ;; esac
    while :; do
        kb_name=$(awk -v l="$kb_layout" '/^! /{ s = $2; next }
            s == "layout" && $1 == l { $1 = ""; sub(/^ +/, ""); gsub(/&/, "\\&amp;"); print; exit }' "$xkb_list")
        kb_variants=$(awk -v l="$kb_layout:" -v cur="$kb_variant" -v def="$L_KB_DEFAULT" '
            BEGIN { printf "%s%s", (cur == "" ? "^" : ""), def }
            /^! / { s = $2; next }
            s == "variant" && $2 == l && $1 ~ /^[A-Za-z0-9_-]+$/ && length($1) <= 32 {
                v = $1; $1 = $2 = ""; sub(/^ +/, ""); printf "!%s%s · %s", (v == cur ? "^" : ""), v, $0 }' "$xkb_list")
        kb_status=0
        kb_answer=$(ask --form --width=600 --separator='|' \
            --text="$(title "$L_KB_TITLE")\n$(note "$kb_layout · $kb_name")\n" \
            --field="$L_KB_VARIANT:CB" "$kb_variants" --field="$L_KB_TEST" "" \
            --button="$L_BACK":1 --button="$L_KB_ALL":3 --button="$L_KB_TRY":2 --button="$L_NEXT":0) || kb_status=$?
        case $kb_status in 0 | 2 | 3) ;; *) return 1 ;; esac
        kb_variant=${kb_answer%%|*}
        if [ "$kb_variant" = "$L_KB_DEFAULT" ]; then kb_variant=; else kb_variant=${kb_variant%% *}; fi
        if [ "$kb_status" = 3 ]; then
            kb_pick=$(awk '/^! / { s = $2; next }
                s == "layout" && $1 ~ /^[a-z]+$/ && length($1) >= 2 && length($1) <= 8 {
                    c = $1; $1 = ""; sub(/^ +/, ""); print c; print }' "$xkb_list" |
                ask --list --no-headers --column=code --column=name --print-column=1 --separator= --search-column=2 \
                    --width=520 --height=520 --text="$(title "$L_KB_ALL")\n" \
                    --button="$L_BACK":1 --button=OK:0) || continue
            [ -n "$kb_pick" ] || continue
            kb_layout=$kb_pick kb_variant=
        fi
        set_keyboard "$kb_layout${kb_variant:+:$kb_variant}"
        [ "$kb_status" != 0 ] || return 0
    done
}

online() { nmcli -t -f STATE general | grep -qx connected; }
# Wired and virtual networks come up alone: give them a moment before asking.
wait_online() {
    i=0
    until online || [ "$i" -ge 10 ]; do
        sleep 1
        i=$((i + 1))
    done
    online
}

wifi() {
    while :; do
        nmcli device wifi rescan 2>/dev/null
        sleep 2
        ssid=$(nmcli -g SSID device wifi list | sed 's/\\:/:/g' | awk 'NF && !seen[$0]++' |
            ask --list --no-headers --column="$L_NETWORK" --separator= --width=460 --height=420 \
                --text="$(title "$L_WIFI")\n$(note "$L_WIRED")\n" \
                --button="$L_CANCEL":1 --button="$L_REFRESH":2 --button="$L_CONNECT":0)
        case $? in
            0) ;;
            2) continue ;;
            *) return 1 ;;
        esac
        [ -n "$ssid" ] || continue
        pass=$(ask --entry --hide-text --width=460 \
            --text="$(title "$ssid")\n$(note "$L_PASSWORD")\n" \
            --button="$L_BACK":1 --button="$L_CONNECT":0) || continue
        # ponytail: the password is briefly visible in nmcli's arguments. Fine on a
        # single-user machine; use a NetworkManager secret agent if that changes.
        if out=$(nmcli device wifi connect "$ssid" ${pass:+password "$pass"} 2>&1); then
            return 0
        fi
        ask --width=460 --button="$L_RETRY":0 --text="$(title "$L_FAILED")\n\n$out"
    done
}

power() { # power [menu]: "menu" adds the screen lock (milvagoos-setup)
    ask --text="$(title "$L_POWER_Q")\n" --button="$L_CANCEL":1 \
        ${1:+--button="$L_LOCK":3} --button="$L_RESTART":2 --button="$L_SHUTDOWN":0
    case $? in
        0) systemctl poweroff ;;
        2) systemctl reboot ;;
        3) lock ;;
    esac
}
