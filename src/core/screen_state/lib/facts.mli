(** What one look at the screen shows, as a game's readers report it. The scene
    rules ({!Talk_over}, {!Settle}) read only these facts, never a game's
    detectors, so every game shares them. *)

type t = private {
  fade : Fade.t;
  banner : bool;  (** the location banner of the map the step expects *)
  arrived : bool;
      (** a read of where the step goes holds (the overworld, another scene than
          the one it left): proof of a warp, as a fade or the banner is *)
  dialog : bool;  (** a dialogue box shows *)
  battle : bool;  (** a battle shows (its menu, its HUD or its opening) *)
  free_control : bool;  (** the overworld, with the player in control *)
  screen_still : bool;  (** the screen barely changed since the last frame *)
  player_still : bool;  (** the box around the player barely changed *)
}
(** Game-agnostic screen facts observed on a single frame. *)

val none : t
(** Nothing seen: no fade, every flag false. *)

val make :
  ?fade:Fade.t ->
  ?banner:bool ->
  ?arrived:bool ->
  ?dialog:bool ->
  ?battle:bool ->
  ?free_control:bool ->
  ?screen_still:bool ->
  ?player_still:bool ->
  unit ->
  t
(** Screen facts with omitted fields defaulting to {!Fade.No_fade} or [false].
*)

val update :
  ?fade:Fade.t ->
  ?banner:bool ->
  ?arrived:bool ->
  ?dialog:bool ->
  ?battle:bool ->
  ?free_control:bool ->
  ?screen_still:bool ->
  ?player_still:bool ->
  t ->
  t
(** Returns [t] with any supplied fields replaced. *)

val shows_warp : t -> bool
(** A fade, the banner or the arrival read: a sign the warp happened. *)
