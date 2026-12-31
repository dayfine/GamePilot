(** A walk by a route's legs over {!Recorded_ground}: the live race, the dodge,
    the flee and the push off a rock are the ones a console walk runs. What the
    legs need of a picture comes from the recorded ones, five a second; how far
    the player came is told from his true places; the wild Pokémon are the
    simulated world's, and the dodge sees those as in {!Scripted_meadow}, but no
    rock before the player runs against it. *)

module World = Sv_overworld_sim.Sim_world

type start = {
  at : World.vec;
  heading : float;  (** the camera's *)
  way_before : float;  (** what the first leg's [go] turns from *)
}
(** Headings are from where the recorded walks began facing. *)

type ended =
  | At_the_huts
  | Fell
  | Too_many_battles  (** over eight, as a console walk allows *)
  | Off_the_known_ground
      (** three seconds where no recorded walk ran: no pass, and no failure *)
  | Gave_up of string  (** the walk's own failure, by its code *)

val ended_text : ended -> string

type t = {
  ended : ended;
  at : World.vec;  (** where *)
  after_s : float;
  battles : World.vec list;  (** where each began, the first first *)
  dodges : int list;  (** each turn of a dodge, in degrees, right positive *)
  lines : string list;  (** its log *)
}

val gained : (float * World.vec) list -> float option
(** {!Sv_ways.Way_shown.t}'s [gained] by the true places: where the player was
    after how long of running, in ms, the last first. *)

val sharp : t -> int
(** The dodges' turns of 30 degrees and more. *)

val wild_pokemon :
  Recorded_ground.t -> Random.State.t -> start -> int -> World.thing list
(** This many near where the recorded walks ran, 2 s and more from the start:
    half stand, a third walk, the rest charge at a player they notice. Made up,
    not those of any walk. *)

val walk :
  ?turned_by_a_battle:(unit -> float) ->
  Recorded_ground.t ->
  Sv_rules.Route_legs.t ->
  Random.State.t ->
  wild:World.thing list ->
  start ->
  t
(** The camera turns at each battle as [turned_by_a_battle] says, in degrees;
    unless told, as in one of the recorded walks' battles. *)
