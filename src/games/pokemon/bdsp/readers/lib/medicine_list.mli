(** Reader: the in-battle Bag's Medicine pocket list, which row is highlighted
    and which row shows a given medicine.

    GamePilot's own reader (not in the fork, which never heals from the Bag in
    BDSP). Measured on console A's 1080p captures of the list (2026-11-30, the
    cursor moved down from the top one row at a time, and the failure capture of
    battle-catch-testing-1) and on run frames of testing-10 and testing-1
    (640x360 JPEGs scaled to 1920x1080): the list shows seven rows, 81 pixels
    apart, the icons at x 872 to 908, y 231 + 81 k to 278 + 81 k. The list
    wraps: Down on its last item goes to the top (testing-1).

    - The highlighted row has an outline, red while the list waits for a choice
      and grey under the item's Use / Cancel menu. Its left edge crosses the
      strip (824, 240 + 81 k, 20, 36) of row k: 0.30 to 0.50 of it is outline
      (green and blue 170 or under) there (0.22 at least shifted as another
      capture card might show it), 0.00 on every other row, where the list is
      cream (green and blue over 220). Highlighted is 0.15 or more, the others
      0.05 or less.
    - A medicine's icon (left of its name) is found by a [core.template_match@1]
      probe of its icon's middle, 22x26 (assets/medicine-icon-*.png, cut from
      the 1080p capture with the cursor on Potion: Max Potion row 4, Full
      Restore row 5), in each row's window (858, 218 + 81 k, 66, 76). On the
      1080p captures the icon's own row scores 0.0013 at most (0.0055 shifted),
      every other row 0.0455 at least (0.0402 shifted; Full Restore against Max
      Potion the nearest). A scaled-up JPEG costs about 0.011: its own row
      scores 0.0124 at most (0.0172 shifted), the others 0.0324 at least (0.0296
      shifted). The limit is 0.020. The first templates, cut from scaled-up
      JPEGs, scored Full Restore's own row 0.0112 on the console against a limit
      of 0.010, so testing-1 never found it. Icons do not depend on the game
      language.

    The description pane below the list names the item too, but in the game's
    language and font, so it is not read. *)

val rows : int
(** 7: the rows the list shows. *)

val icon_assets : (string * string) list
(** Each medicine with an icon template ("Full Restore", "Max Potion") and the
    template's repo path. *)

val icon_asset : string -> string option
(** The repo path of the named medicine's icon template ("Full Restore", "Max
    Potion"); [None] for a medicine with no template. *)

val probes :
  picture:Wire.box ->
  icons:(string * Effects.template_hash) list ->
  Wire.probe_spec list
(** The rows' outline probes and, for each named medicine, its icon's probe in
    every row (the icon uploaded as {!icon_asset}'s file), relative to
    [picture]. *)

type view = {
  cursor : int;  (** The highlighted row, 0 the top one shown. *)
  item : int option;
      (** The row showing the medicine's icon, when one of the seven does. *)
}
(** What the list shows now, for one medicine. *)

val read : Effects.measurements -> string -> view option
(** The list for the named medicine: [None] unless exactly one row is outlined
    (the Bag is not up, still sliding in, or something covers it). *)

val describe : Effects.measurements -> string -> string
(** The rows' outline shares and the medicine's icon scores, for a log line. *)
