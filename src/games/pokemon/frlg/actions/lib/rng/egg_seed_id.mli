(** The egg RNG's seed ID: which seed the save booted on, from a wild catch at
    the Four Island pond. Port of [EggRng::reset_and_check_seed]'s steps 2-3
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]),
    [catch_wild_for_seed_id], [refine_calibration_with_rare_candy]
    ([PokemonFRLG_RngLoopRoutines.cpp]) and [get_wild_search_results]
    ([PokemonFRLG_RngCalibration.cpp]). Differs: GamePilot's catch, a cycled
    wait, candied hits narrowed, the wild history the caller's, and a missed
    Surf or no battle resets where the fork stops (see the .ml). *)

module MS := Frlg_rng.Rng_miss_search

type reading = { species : string option; observation : MS.observation }
(** The caught Pokémon's Summary. *)

(** How the catch ended. *)
type catch_end =
  | Caught of { slot : int; reading : reading }
      (** In the party at [slot] (from 1), its Summary read. *)
  | Shiny_wild  (** The pond's Pokémon is shiny: the fork's [shiny] outcome. *)
  | No_battle
      (** Sweet Scent started no battle within its time: the attempt resets. *)
  | Not_caught of string  (** The fork's [failed]: the attempt resets. *)

type game_steps = {
  walk_to_pond : unit -> bool;
      (** To the shore and onto the water; [false] when no Surf question showed.
      *)
  rng_wait : unit -> unit;  (** The wait before Sweet Scent. *)
  sweet_scent : unit -> bool;
      (** {!Sweet_scent_use.use}; [false] after its retries. *)
  elapsed_ms : unit -> float;
      (** Since the blind presses ended: the fork's [timestamp]. *)
  catch : unit -> catch_end;
  use_rare_candy : species:string -> slot:int -> bool;
      (** One Rare Candy on [slot], back to the overworld; [false] on failure.
      *)
  read_again : species:string -> slot:int -> MS.observation option;
  log : string -> unit;
}
(** What {!run} reads and does in the game. *)

type search = {
  hits : species:string -> estimate:int -> MS.observation -> MS.hit list;
      (** The fork's [get_wild_search_results] near [estimate]. *)
  narrow : species:string -> MS.observation -> MS.hit list -> MS.hit list;
      (** The hits that also show a later reading. *)
}
(** The wild search, apart from the game. *)

(** What the seed ID found. *)
type outcome =
  | Seed of { seed : int; hits : Frlg_rng.Rng_calibration_history.state list }
      (** The nearest hit's seed, and every hit left after the candies (the
          fork's [search_hits], for the wild calibration history). *)
  | Shiny  (** A shiny at the pond: the run stops for it. *)
  | Retry of string
      (** No Surf, no battle, or the catch failed: reset and try again. *)
  | No_match
      (** No state shows the catch: reset; the fork's [failed_searches]. *)

val wild_advances_radius : int
(** 4096: the fork's [WILD_ADVANCES_RADIUS]. *)

val max_advances_radius : int
(** 32768: [get_wild_search_results] doubles the radius three times. *)

val seed_radius : int
(** 5: the fork's [SEED_RADIUS] default, rows each side of the target seed. *)

val advances_estimate :
  Frlg_rng.Rng_timings.frame_model -> advances:int -> elapsed_ms:float -> int
(** [advances] plus the in-game advances [elapsed_ms] makes. *)

val same_seeds : MS.hit list -> bool
(** The fork's [same_seeds]: fewer than two hits, or all on one seed. *)

val run :
  game_steps ->
  search ->
  Frlg_rng.Rng_timings.frame_model ->
  advances:int ->
  max_rare_candies:int ->
  (outcome, string) result
(** One seed ID from the Day Care's door ([advances] the target's, the fork's
    [HELD_ADVANCES]). An error when Sweet Scent itself failed; a missed Surf or
    no battle is a {!Retry}. *)
