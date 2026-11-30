(** Reader: the in-battle Bag's Medicine pocket list, which row is highlighted
    and which row shows a given medicine.

    GamePilot's own reader (not in the fork, which never heals from the Bag in
    BDSP). Measured on console A's frames of the 2026-11-29 Latios run
    battle-catch-testing-10 (640x360 run frames scaled to 1920x1080): the list
    shows seven rows, 81 pixels apart.

    - The highlighted row has an outline, red while the list waits for a choice
      and grey under the item's Use / Cancel menu. Its left edge crosses the
      strip (824, 240 + 81 k, 20, 36) of row k: 0.30 to 0.50 of it is outline
      (green and blue 170 or under) there (0.22 at least shifted as another
      capture card might show it), 0.00 on every other row, where the list is
      cream (green and blue over 220). Highlighted is 0.15 or more, the others
      0.05 or less.
    - A medicine's icon (left of its name) is found by a [core.template_match@1]
      probe of its icon's middle, 22x26 (assets/medicine-icon-*.png, cut from
      the same frames), in each row's window (858, 218 + 81 k, 66, 76). The
      icon's own row scores 0.0015 at most (0.0057 shifted), every other item's
      0.0189 at least (0.0168 shifted; the nearest are the status heals and the
      PP items); the limit is 0.010. Icons do not depend on the game language.

    TODO(test): the templates and fixtures are cut from 640x360 JPEG run frames
    scaled up; a full-size console capture of the list would show how much
    sharper edges move the own-row score.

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
