(** Actors in the simulated overworld: wild Pokémon (standing, walking, noticing
    and charging, or curious and homing), trailing friends, and item beams. *)

(** What a thing is, for the readers. *)
type kind =
  | Herd  (** a Pokémon of the herd's colour *)
  | Pale  (** a pale or flying one, which the herd probe misses *)
  | Companion  (** a friend walking along *)
  | Item  (** an item's beam *)

type size = Sim_camera.size = { tall : float; wide : float; base : float }
(** A thing's height, width and height off the ground (a flyer's), in seconds of
    running. *)

val size : kind -> size
(** A kind's size. Only a [Herd] one's fits run frames at this camera; the
    others are too big for it. *)

type notice = {
  range : float;
  half_cone : float;
  around : float;
  charge_speed : float;
  charge_ms : float;
}
(** How a wild Pokémon notices the player and runs at it. *)

type curious = {
  within : float;
  ask_ms : float;
  home_speed : float;
  home_ms : float;
}
(** How a curious Pokémon shows a "?" and then homes on the player. *)

(** How a thing moves. *)
type motion =
  | Stand  (** stays put *)
  | Walk of { heading : float; speed : float; wakes_within : float }
      (** sets off when the player comes within [wakes_within] *)
  | Follow of { ahead : float; side : float }  (** a friend at the player *)
  | Trail of { lag_ms : float; side : float }
      (** a friend walking with the player *)
  | Charge of { until_ms : float; speed : float; heading : float }
      (** runs straight at where the player was when it noticed *)
  | Home of { from_ms : float; until_ms : float; speed : float }
      (** stands, then from [from_ms] on comes at where the player is, every
          step *)
  | Ambush of { at_ms : float }
      (** at [at_ms] it is where the player is: an unseen battle *)

type thing = {
  name : string;
  kind : kind;
  mutable at : Sim_geometry.vec;
  mutable facing : float;
  mutable motion : motion;
  notice : notice option;
  mutable noticed_at : float option;
  mutable noticed_player : Sim_geometry.vec;
  mutable calm_until : float;
  mutable awake : bool;
  curious : curious option;
  mutable curious_at : float option;
  unseen_beyond : float;
}
(** Something in the overworld. *)

val thing :
  ?notice:notice ->
  ?curious:curious ->
  ?facing:float ->
  ?motion:motion ->
  ?unseen_beyond:float ->
  string ->
  kind ->
  Sim_geometry.vec ->
  thing
(** A thing standing at a place. *)

val alert_ms : float
(** How long an alert "!" mark stays visible after noticing. *)

val asking : t_ms:float -> thing -> bool
(** Whether a curious thing is showing its "?" at [t_ms]. *)

val move :
  t_ms:float ->
  player:Sim_geometry.vec ->
  moving:float ->
  trace:(float * Sim_geometry.vec) list ->
  dt_ms:float ->
  thing ->
  unit
(** Advance one thing's state and position by [dt_ms]. [trace]: when the player
    was where, the latest first. *)

val wild : thing -> bool
(** Whether contacting this thing triggers a wild battle. *)
