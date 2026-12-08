(** Reader: the in-battle Bag's Medicine pocket list, which row is highlighted
    and which row shows a given medicine.

    GamePilot's own reader (not in the fork). Reads the 7-row wrapping list via
    each row's highlight outline and language-independent medicine icon
    templates; the description pane text is not read. *)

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
