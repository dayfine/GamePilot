(** Which stored Unown count when a census decides what is still to catch: one a
    letter ({!Frlg_actions.Unown_slots}), as the census names no letter.
    GamePilot's own. *)

val counted :
  options:Run_options.t ->
  Frlg_actions.Box_census_steps.entry list ->
  (Frlg_actions.Box_census_steps.entry list, string) result
(** The entries without the Unown that do not count: under [--options letter]
    those outside that letter's slot, else those in a slot of B to ?, as the
    living dex's own Unown is the A. *)
