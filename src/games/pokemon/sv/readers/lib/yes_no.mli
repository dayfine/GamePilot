(** Reader: SV's Yes/No choice, a white box right of a prompt with the
    highlighted answer a yellow bar (console A, English, 2026-11-30, 1080p; the
    options' "Would you like to save these settings?" and the save's "Would you
    like to save your adventure so far?" put it in the same place). An answer is
    told by a strip of its bar (x 1600 to 1700, y 622 to 652 for Yes, 80 lower
    for No). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The two answers' strips. *)

(** The choice as shown. *)
type t =
  | On_yes  (** Yes highlighted: its strip yellow, No's light grey *)
  | On_no  (** No highlighted *)
  | Not_shown  (** any other screen *)

val read : Effects.measurements -> t
(** The choice on the latest frame. *)
