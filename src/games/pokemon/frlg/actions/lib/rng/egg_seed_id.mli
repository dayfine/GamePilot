(** The egg RNG's seed ID at the Four Island pond: which seed the save booted
    on, from a wild Pokémon caught there. Port of the seed half of
    [EggRng::reset_and_check_seed] (its steps 2 and 3) in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp], with
    [catch_wild_for_seed_id] and [refine_calibration_with_rare_candy]
    ([PokemonFRLG_RngLoopRoutines.cpp]), and [get_wild_search_results] and
    [same_seeds] ([PokemonFRLG_RngCalibration.cpp]): the walk and Surf
    ({!Egg_pond_walk}), a short wait, Sweet Scent, the catch, its Summary, the
    wild search near the advances the clock says, and Rare Candies until the
    hits agree on one seed.

    Where it differs: the wait before Sweet Scent cycles the fork's 21 random
    waits, one per attempt ({!Wild_rng_steps.fishing_rng_wait_ms}); the catch is
    GamePilot's ({!Wild_calibration_catch}: Spore, then balls); a shiny shows by
    the battle intro or the Summary star, not by sound; after a Rare Candy the
    hits are narrowed by the new reading ({!Rng_miss_searcher.refine}) rather
    than searched afresh; no calibration history is kept yet; and the in-game
    advances per frame come from the frame model (2 on the Switch, as the fork).
*)

module MS := Frlg_rng.Rng_miss_search

type reading = { species : string option; observation : MS.observation }
(** The caught Pokémon's Summary. *)

(** How the catch ended. *)
type catch_end =
  | Caught of { slot : int; reading : reading }
      (** In the party at [slot] (from 1), its Summary read. *)
  | Shiny_wild  (** The pond's Pokémon is shiny: the fork's [shiny] outcome. *)
  | No_battle  (** Sweet Scent started no battle within its time. *)
  | Not_caught of string  (** The fork's [failed]: the attempt resets. *)

type game_steps = {
  walk_to_pond : unit -> unit;
      (** To the shore and onto the water; a missed Surf question is logged and
          the fork goes on. *)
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
  | Seed of int  (** The nearest hit's seed. *)
  | Shiny  (** A shiny at the pond: the run stops for it. *)
  | Retry of string  (** The catch failed: reset and try again. *)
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
    [HELD_ADVANCES]). An error when Sweet Scent failed or no battle came, as the
    fork stops there. *)
