(** How a Day Care egg's miss moves the next try's timing, separately for the
    held step and the pickup: each side has its own boot and in-game offsets,
    since the two press sequences land apart.

    GamePilot's own: the fork's [PokemonFRLG_EggRng.cpp] has no egg miss
    calibration. The rule is {!Switch_calibration_entry.refine_offset}'s, per
    side, from the nearest pair of {!Egg_miss_search}: a pair on the aimed seed
    moves the in-game offset by the advances it landed off (late shortens the
    wait); a pair on another seed moves the boot offset by the two seeds' table
    delays and leaves the advance alone, since its advance says nothing about
    the aimed seed's. *)

type side = {
  boot_offset_ms : int;  (** Added to the console's boot offset. *)
  ingame_offset : int;  (** In-game advances added to the side's wait. *)
}
(** One side's offsets. *)

val zero : side
(** No correction. *)

val side_change :
  delay_of:(int -> int option) ->
  aimed:Rng_state.t ->
  landed:Rng_state.t ->
  side
(** The correction for one side: on the aimed seed, [aimed - landed] advances;
    on another, [delay aimed - delay landed] ms ([delay_of] gives a seed's table
    delay), or {!zero} when the table lacks either seed. *)

type change = { held : side; pickup : side }
(** Both sides' corrections from one miss. *)

val of_hit :
  delay_of:(int -> int option) -> Egg_target.t -> Egg_miss_search.hit -> change
(** {!side_change} for the held and the pickup states of the nearest pair. *)

val add : side -> side -> side
(** Offsets plus a correction. *)

val format_side : string -> before:side -> after:side -> string
(** ["pickup boot_offset_ms 0 -> 0, ingame_offset 0 -> -12"]. *)
