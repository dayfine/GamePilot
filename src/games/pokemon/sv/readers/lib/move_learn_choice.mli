(** Reader: SV's choice after "Should another move be forgotten and replaced
    with <move>?" (as after an evolution): "Forget a move" over "Keep current
    moves" where {!Yes_no} looks (1080p), the highlighted answer a yellow bar.
    The labels cover {!Yes_no}'s strips, so an answer is told by a strip at its
    bar's right end, past the label (x 1708 to 1728, y 622 to 652, the second 80
    lower). A Yes/No there reads too, Yes as [On_forget]. GamePilot's own: the
    fork turns Skip Move Learning on and has no reader for it. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The two answers' strips. *)

(** The choice as shown. *)
type t =
  | On_forget
      (** "Forget a move" highlighted: its strip yellow, the other's light grey
      *)
  | On_keep  (** "Keep current moves" highlighted *)
  | Not_shown  (** any other screen *)

val read : Effects.measurements -> t
(** The choice on the latest frame. *)
