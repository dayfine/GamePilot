(** Reader: the in-battle Bag's Medicine pocket list, which row is highlighted
    and which row shows a given medicine.

    GamePilot's own reader (not in the fork, which never heals from the Bag in
    BDSP). The list shows seven rows, 81 pixels apart, the icons at x 872 to
    908, y 231 + 81 k to 278 + 81 k. The list wraps: Down on its last item goes
    to the top.

    - The highlighted row has an outline, red while the list waits for a choice
      and grey under the item's Use / Cancel menu. Its left edge crosses the
      strip (824, 240 + 81 k, 20, 36) of row k: 0.30 to 0.50 of it is outline
      (green and blue 170 or under) there (0.22 at least shifted as another
      capture card might show it), 0.00 on every other row, where the list is
      cream (green and blue over 220). Highlighted is 0.15 or more, the others
      0.05 or less.
    - A medicine's icon (left of its name) is found by a [core.template_match@1]
      probe of its icon's middle, 22x26 (assets/medicine-icon-*.png, cut from a
      1080p capture), in each row's window (858, 218 + 81 k, 66, 76). The icon's
      own row scores 0.0172 at most, every other row 0.0296 at least, shifts and
      scaled-up 640x360 run frames included; the limit is 0.020. Templates cut
      from scaled-up frames would miss on 1080p ones. Icons do not depend on the
      game language.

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
