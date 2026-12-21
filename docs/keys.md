# Key mapping

Terminals cannot send every key a DOS keyboard could.  mkspread receives keys
through the mktui key parser (xterm, VT100, Linux console, rxvt and fixterms
sequences, with Shift, Ctrl and Alt; no terminfo needed) and `src/terminal.pas`, which turns
its events into the logical keys of `src/keys.pas`.  Run `mkspreadt --keytest` to see exactly what
your terminal delivers.

| Key | Meaning | Notes |
|-----|---------|-------|
| Arrows, Home, End, PgUp, PgDn | cursor movement | |
| Ctrl-Right / Ctrl-Left | big move right / left | xterm, VTE, tmux, PuTTY. Alternatives: Tab / Shift-Tab |
| F1 .. F10 | HELP (context help; F1 again for the index), EDIT, NAME, ABS, GOTO, WINDOW, QUERY, TABLE, CALC, GRAPH | |
| Alt-letter | run macro `\letter` | sent as Esc + letter; works over SSH |
| Alt-F3 | run a macro chosen from the range names | |
| Alt-F4 | Undo | Alternative: **Ctrl-U** (many terminals swallow Alt-F4) |
| Ctrl-C | Break (leave menu or entry) | |
| `/` or `<` | open the menu | |

Plain Esc is told apart from Alt-letter by timing: a letter arriving right
after Esc is Alt-letter.  On very slow links, type Esc then wait briefly.

## Editing keys

| Key | In mode | Meaning |
|-----|---------|---------|
| F2 | READY / LABEL / VALUE | edit the cell (or the entry) in EDIT mode |
| Left, Right, Home, End | EDIT | move within the text |
| Backspace, Del | EDIT | delete before / at the cursor |
| Enter, Up, Down | EDIT | accept (arrows also move) |
| Esc | EDIT / prompts | cancel |
| `.` | POINT | anchor the range at the pointer |
| Shift + arrows | formula entry, POINT | start or extend a range (plain arrows everywhere else) |
| Esc, Backspace | POINT | unanchor, then cancel |
| letters/digits | POINT | type a range such as `A1..C5` instead of pointing |
| Left, Right | column-width prompt | change the width and preview it |
| F3 | POINT mode, name prompts | list range names; Left/Right choose, Enter accepts |
| Alt-F2 | STEP mode on/off (macros run one key at a time) | |
| Alt-F5 | LEARN mode on/off (record keystrokes into the learn range) | |
| F6 | switch to the other window (after /Worksheet Window) | |
| F8 | re-run the last /Data Table | |
| F4 | cycle the reference at the cursor: A1, $A$1, A$1, $A1 | while typing a formula, in EDIT mode, or in a typed address |
| arrows | while typing a formula right after an operator, `(` or `,` | POINT: the cell address is entered for you; `.` anchors a range |
