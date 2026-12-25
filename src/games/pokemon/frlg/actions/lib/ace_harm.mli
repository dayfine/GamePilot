(** Whether frlg.ace's code harmed a Pokémon: the party and all 14 boxes read
    before the trigger and after it ({!Box_census.census}, every summary
    opened), slot by slot. New, not in the fork, which has no ACE. *)

val differences :
  before:Box_census_steps.entry list ->
  after:Box_census_steps.entry list ->
  string list
(** One line for each slot whose species, level or shiny star changed (unread
    against read counts), newly empty or newly filled (the Bad EGG that handling
    0x0351 can leave in Box 13 too); [[]] when none. Pure. *)

type game_steps = { read_all : unit -> Box_census_steps.entry list }
(** From the overworld facing a Pokémon Center's PC and back: every Pokémon of
    the party and the boxes, by absolute box and position. *)

val read_before :
  game_steps -> kept:Box_census_steps.entry list option ref -> unit
(** The reading before the code runs, kept for {!check_after}. *)

val check_after :
  game_steps ->
  log:(string -> unit) ->
  kept:Box_census_steps.entry list option ref ->
  unit
(** Reads again and compares. Fails as [ace_pokemon_changed], naming every
    difference, or [ace_no_reading_before] when {!read_before} did not run. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** [ace_read_pokemon] and [ace_check_pokemon], no args: {!read_before} and
    {!check_after} of one run. *)
