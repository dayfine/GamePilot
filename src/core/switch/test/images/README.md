# Switch HOME captures, redacted

Console B's HOME menu and user select (2026-11), redacted by
`dev/reader_fixtures/redact_frame.py` to Home_screen's probe boxes (the spec
from `write_probe_spec.exe`, its nso-gba boxes mapped into the frame), so no
profile icon, clock or game beyond the four probed tiles is kept: the top bar,
the icon row, the bottom row, the game tiles and the cursor strips stay, the
rest is mid-grey. Each in place:

    redact_frame.py SPEC '^(home\.(top|iconrow|bottom|game_slot|close_game|cursor|tile)|user\.|close_game\.)' IN IN

home-dimmed adds `--fill-mean` (its own mean colour, so it stays dark for
Home_screen.black) and `--pattern 184,582,84,84` (the profile's icon on
FireRed's "Playing" badge); home-close-software-popup adds the same pattern
and `--pattern 558,556,84,86` (the icon on the dialog's FireRed art);
user-select adds `--pattern 852,634,214,284`, the profile's
icon and name made a checkerboard (the user slot keeps its detail).
Console B's 2026-12-18 captures (FireRed's launch checking its license online,
the dialog in home-online-license-check and -spinner-on, the server error after
it in home-system-error-2137-8028, and home-firered-playing) keep
`check_online\.` and `system_error\.` too; the three dialog frames add
`--fill-mean`, home-firered-playing `--pattern 184,582,84,84`. The older
captures were redacted before those probes: Check_online's boxes there read
mostly the mid-grey fill, which its theme test rejects (sum 384), and
System_error_dialog's background reads it too (384 against 125).
Console A's 2026-12-25 captures (home-close-other-game-question, HOME asking
to close Violet after A on LeafGreen's tile, software-options-page, and the
640x360 run frames eshop-loading, eshop-product-page and eshop-close-question)
have only the strips beside the GBA picture filled with their own colour, and
the profile's icon on the question's art and on the open game's badge made a
checkerboard.
In delete-save/, user-select-native (with the same pattern),
za-page-delete-save-data-for-user (the profile's name and icon) and
game-list-za-first (the library) are redacted to the delete-save spec's boxes
(`write_probe_spec.exe delete-save`, '^delete_save\.'). The other captures
(black, the Game Freak intro, System Settings' menus and dialogs, and
no-signal-bars: console A's card with no HDMI signal, 2026-11-29) show no
profile and are whole; FireRed's load menu shows the save's in-game name.

Only whole-picture probes (home.picture, start_game.black), the boxes over
the profile, and the code keyboard's probes on home-cursor-on-last-played and
user-select (fixtures/code_keyboard.probes.jsonl: their wide box now reads
mostly fill) read differently from the unredacted captures; every reader reads
them as before (no keyboard on either).

`licence-in-use/` is one FireRed egg ride on console B, 2026-12-23 (640x360 run
frames, whole): `before-riding`, the frame before the Switch suspended the game;
`suspended-<frame>`, error 2819-0042 through its OK button's pulse; and the HOME
screens the old soft reset then pressed into, `home-software-options` and
`home-latest-version-dialog`. `silph-co-stairs` is a LeafGreen run frame of
console A, 2026-12-24 (640x360, whole), that the reader took for the error while the
floor scrolled. None shows a profile.
