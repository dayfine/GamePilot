(** The pointing hand, the game's cursor in battles and on the party's cards:
    white blobs of the hand's size. *)

type size = {
  narrowest : float;
  widest : float;
  shortest : float;
  tallest : float;
  least_area : float;
}
(** The widths and heights a hand may have, and its fewest white pixels, in
    1080p pixels. *)

val probe :
  picture:Wire.box ->
  id:string ->
  whiter_than:int ->
  size ->
  Switch.Native_box.t ->
  Wire.probe_spec list
(** The blobs of the size in the box whose channels are all above [whiter_than].
*)

val read : Effects.measurements -> string -> (float * float) list
(** The hands' top-left corners, in 1080p pixels. *)
