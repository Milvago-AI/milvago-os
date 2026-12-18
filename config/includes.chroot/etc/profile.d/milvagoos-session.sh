# The first console is logged in automatically at boot: start the graphical
# session from it, with no display manager and nothing graphical running as
# root. When the session ends, the console logs in again and restarts it.
# The log lives outside the home directory: unlocking mounts the user's
# encrypted files over it while the session runs.
# Not with company accounts (/etc/milvagoos/identity): a sign-in screen starts
# the session there, for whoever it let in.
# rtk (command output shortened for coding agents) never sends usage figures,
# whatever is answered to it later.
export RTK_TELEMETRY_DISABLED=1
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ "$(tty)" = /dev/tty1 ] && [ ! -e /etc/milvagoos/identity ]; then
    exec /usr/local/bin/milvagoos-session > "$XDG_RUNTIME_DIR/session.log" 2>&1
fi
