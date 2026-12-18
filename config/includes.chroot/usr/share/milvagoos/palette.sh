# Milvago brand tokens (charte graphique v2.2), sourced by milvagoos-theme and
# milvagoos-setup. Dark unless the user chose light. Colours have no leading "#".
MODE=$(cat "$HOME/.config/milvagoos/theme" 2>/dev/null) || MODE=dark
ACCENT=2B50FF
if [ "$MODE" = light ]; then
    BG=F3F6FA SURFACE=FFFFFF SURFACE2=E9EEF5 BORDER=DCE4EE BORDER_STRONG=BFCCDC
    TEXT=172033 TEXT2=4D596B TEXT3=647083
    ACCENT_TEXT=1F3FE6 ACCENT_HOVER=1B3FD6 ACCENT_HI=6E8BFF ACCENT_DEEP=101B7A FOCUS=1F3FE6
    # Light background: standard symbol (dark tile). Simplified drawing under 32 px.
    SYMBOL=milvago-symbol.svg SYMBOL_SMALL=milvago-symbol-simplified.svg
    GTK=Adwaita
else
    MODE=dark
    BG=111722 SURFACE=1B2432 SURFACE2=222D3D BORDER=344154 BORDER_STRONG=4B5A70
    TEXT=F4F6FA TEXT2=B6C0CE TEXT3=98A7B9
    ACCENT_TEXT=6E8BFF ACCENT_HOVER=4A6AFF ACCENT_HI=8FB2FF ACCENT_DEEP=16249E FOCUS=8FB2FF
    # Dark background: white eagle without its tile.
    SYMBOL=milvago-symbol-mono-white.svg SYMBOL_SMALL=milvago-symbol-mono-white-simplified.svg
    GTK=Adwaita:dark
fi
# Glass: every surface of the system (bars, dock, widgets, dialogs, title
# bars, the installer) is a pane of glass. The compositor's glass plugin
# (milvagoos/glass in the sources) blurs what is behind it, bends it along the
# pane's edge like a lens and puts a line of light on that edge. Also where
# the processor draws the picture (a virtual machine, a card without a
# driver): measured on a 1440x900 virtual machine, the compositor takes 2 to 7 %
# of one core at rest with it, next to nothing without.
# /etc/milvagoos/glass holding "off" makes every surface solid again, for a
# machine too slow for it.
GLASS=$(cat /etc/milvagoos/glass 2>/dev/null) || GLASS=on
# How solid a pane is, for style sheets and as the end of a hex colour: the
# bars over the wallpaper, then dialogs and title bars, which lie over text.
if [ "$GLASS" != on ]; then
    GLASS_A=1 GLASS_A2=1 GLASS_HEX2=FF
elif [ "$MODE" = light ]; then
    GLASS_A=0.42 GLASS_A2=0.7 GLASS_HEX2=B3
else
    GLASS_A=0.32 GLASS_A2=0.62 GLASS_HEX2=9E
fi