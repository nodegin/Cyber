# Alt + click moves the caret at the prompt in Ghostty; a plain click does not.
#
# Ghostty 1.4 moves the caret on ANY click at a prompt (cursor-click-to-move) and has no setting
# to ask for a modifier. Its zsh integration marks each prompt with "cl=line", which tells the
# terminal to do the moving itself (with arrow keys). This file changes that mark to
# "click_events=2": Ghostty then only REPORTS the click to the shell (ESC [ < 0 ; column ; row M,
# the row counted from the prompt's first line), and the shell decides: it asks Hyprland whether
# an Alt key is down, and only then puts the caret on the clicked character.
#
# Sourced from ~/.zshrc (setup.sh adds the line). It does nothing outside Ghostty with its shell
# integration, or without Hyprland: there Ghostty keeps its own behaviour (any click moves).
# If a newer Ghostty words its mark differently, the change below finds nothing and the same holds.

[[ -n $GHOSTTY_RESOURCES_DIR && -n $HYPRLAND_INSTANCE_SIGNATURE ]] || return 0
(( $+commands[hyprctl] )) || return 0
# The mark is written by Ghostty's integration: by _ghostty_precmd, which is defined inside
# _ghostty_deferred_init at the first prompt. Here (from ~/.zshrc) that has not run yet; in a
# shell that is already running (when this file is sourced by hand) it has. Both are changed.
() {
    local fn changed=1
    for fn in _ghostty_deferred_init _ghostty_precmd; do
        if (( $+functions[$fn] )) && [[ $functions[$fn] == *'cl=line'* ]]; then
            functions[$fn]=${functions[$fn]//cl=line/click_events=2}
            changed=0
        fi
    done
    return $changed
} || return 0

# Is an Alt key down right now? Hyprland knows. Asked through Cyber's plugin ("hyprctl cybermods",
# cyber/hypr/corners/mods.cpp); without the plugin, through Hyprland's Lua, whose answer comes back
# in a small file (hyprctl eval prints only "ok"). 0 = yes, 1 = no, 2 = could not ask.
_cyber_alt_down() {
    emulate -L zsh
    local answer
    answer=$(hyprctl cybermods 2>/dev/null)
    case $answer in
        (*alt=1*) return 0 ;;
        (*alt=0*) return 1 ;;
    esac
    local f=${XDG_RUNTIME_DIR:-/tmp}/cyber-alt.$$
    hyprctl eval "(function() local f = io.open('$f', 'w'); if f then f:write((hl.is_key_down('Alt_L') or hl.is_key_down('Alt_R')) and '1' or '0'); f:close() end end)()" >/dev/null 2>&1 || return 2
    [[ -r $f ]] || return 2
    answer=$(<$f)
    [[ $answer == 1 ]] && return 0
    [[ $answer == 0 ]] && return 1
    return 2
}

# The click report. Bound to its first three bytes; the rest ("0;column;row" and a final M) is
# read here.
_cyber_prompt_click() {
    emulate -L zsh -o extendedglob
    local ch report=
    while read -k 1 -t 0.2 ch; do
        [[ $ch == [Mm] ]] && break
        report+=$ch
    done
    local -a part=("${(@s:;:)report}")
    local -i x=${part[2]:-0} y=${part[3]:-0}
    (( x > 0 && y > 0 )) || return 0

    _cyber_alt_down
    local -i alt=$?
    [[ -n $CYBER_CLICK_LOG ]] && print -r -- "click x=$x y=$y alt=$alt" >> $CYBER_CLICK_LOG
    # no Alt: nothing. (Could not ask: move, as Ghostty would have, rather than do nothing at all.)
    (( alt == 1 )) && return 0
    [[ -z $PREBUFFER ]] || return 0      # a continued command (the "> " prompt): left alone

    # Where the text is on the screen: the prompt as it is shown, without its escape sequences.
    local p=${(%%)PS1}
    p=${p//$'\e]'[^$'\a']#$'\a'/}
    p=${p//$'\e['[0-9;?]#[a-zA-Z]/}
    local -a pl=("${(@f)p}")
    local -i cols=${COLUMNS:-80} row=1 col w i n=${#BUFFER} target=-1
    local line c
    for line in "${(@)pl[1,-2]}"; do
        w=${(m)#line}
        (( row += w > 0 ? (w - 1) / cols + 1 : 1 ))
    done
    col=${(m)#pl[-1]}
    (( row += col / cols, col %= cols ))

    if (( y < row || (y == row && x <= col) )); then
        (( y == row )) && target=0          # on the prompt itself, in the first line of text: the start
    else
        local -i r=$row
        for (( i = 1; i <= n; i++ )); do
            c=$BUFFER[i]
            if [[ $c == $'\n' ]]; then
                (( r == y )) && { target=$(( i - 1 )); break }      # past the end of this line: its end
                (( r++, col = 0 ))
                continue
            fi
            w=${(m)#c}
            (( w < 1 )) && w=1
            (( col + w > cols )) && (( r++, col = 0 ))
            (( r == y && x > col && x <= col + w )) && { target=$(( i - 1 )); break }
            (( r > y )) && { target=$(( i - 1 )); break }
            (( col += w ))
        done
        (( target < 0 )) && target=$n       # past the end of the text: the end
    fi
    [[ -n $CYBER_CLICK_LOG ]] && print -r -- "  prompt ends row=$row, target=$target of $n" >> $CYBER_CLICK_LOG
    (( target >= 0 )) && CURSOR=$target
    return 0
}
zle -N cyber-prompt-click _cyber_prompt_click
() {
    local map
    for map in emacs viins vicmd; do bindkey -M $map '\e[<' cyber-prompt-click; done
}
_cyber_alt_cleanup() { [[ -e ${XDG_RUNTIME_DIR:-/tmp}/cyber-alt.$$ ]] && command rm -f ${XDG_RUNTIME_DIR:-/tmp}/cyber-alt.$$ }
autoload -Uz add-zsh-hook && add-zsh-hook zshexit _cyber_alt_cleanup
