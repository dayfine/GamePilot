(** The egg RNG's seed ID: which seed the save booted on, from a wild catch at
    the Four Island pond. Port of the seed half of the egg RNG's reset
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]), its wild
    catch and Rare Candies ([PokemonFRLG_RngLoopRoutines.cpp], here
    {!Rng_candy_refinement.refine}) and its wild search
    ([PokemonFRLG_RngCalibration.cpp]). Differs: GamePilot's catch, a cycled
    wait, the wild history the caller's, and a missed Surf or no battle resets
    where the fork stops (see the .ml). *)

module MS := Frlg_rng.Rng_miss_search

type reading = { species : string option; observation : MS.observation }
(** The caught Pokémon's Summary. *)

(** How the catch ended. *)
type catch_end =
  | Caught of { slot : int; reading : reading }
      (** In the party at [slot] (from 1), its Summary read. *)
  | Shiny_wild  (** The pond's Pokémon is shiny: the run stops for it. *)
  | No_battle
      (** Sweet Scent started no battle within its time: the attempt resets. *)
  | Not_caught of string  (** The catch failed: the attempt resets. *)

type game_steps = {
  walk_to_pond : unit -> bool;
      (** To the shore and onto the water; [false] when no Surf question showed.
      *)
  rng_wait : unit -> unit;  (** The wait before Sweet Scent. *)
  sweet_scent : unit -> bool;
      (** {!Sweet_scent_use.use}; [false] after its retries. *)
  elapsed_ms : unit -> float;  (** Since the blind presses ended. *)
  catch : unit -> catch_end;
  candy_steps : species:string -> Rng_candy_refinement.game_steps;
      (** The Rare Candies' steps on the caught Pokémon. *)
  log : string -> unit;
}
(** What {!run} reads and does in the game. *)

type search =
  species:string ->
  estimate:int ->
  MS.observation ->
  (Rng_miss_searcher.t * MS.hit list) option
(** The wild search near [estimate], with the searcher that narrows its hits;
    [None] (logged) when its inputs are missing. *)

(** What the seed ID found. *)
type outcome =
  | Seed of { seed : int; hits : Frlg_rng.Rng_calibration_history.state list }
      (** The nearest hit's seed, and every hit left after the candies, for the
          wild calibration history. *)
  | Shiny  (** A shiny at the pond: the run stops for it. *)
  | Retry of string
      (** No Surf, no battle, or the catch failed: reset and try again. *)
  | No_match  (** No state shows the catch: reset. *)

val wild_advances_radius : int
(** 4096: the advances searched each side of the estimate. *)

val max_advances_radius : int
(** 32768: the search doubles its radius three times while nothing matches. *)

val seed_radius : int
(** 5: the seed table's rows searched each side of the target seed. *)

val advances_estimate :
  Frlg_rng.Rng_timings.frame_model -> advances:int -> elapsed_ms:float -> int
(** [advances] plus the in-game advances [elapsed_ms] makes. *)

val same_seeds : MS.hit list -> bool
(** Fewer than two hits, or all on one seed: the Rare Candies stop there. *)

val run :
  game_steps ->
  search ->
  Frlg_rng.Rng_timings.frame_model ->
  advances:int ->
  max_rare_candies:int ->
  (outcome, string) result
(** One seed ID from the Day Care's door ([advances] the target's). An error
    when Sweet Scent itself failed; a missed Surf or no battle is a {!Retry}. *)
