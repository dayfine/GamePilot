(** How a wild RNG miss is caught for its calibration sample (the Summary's
    nature and stats feed {!Rng_miss_calibration}). GamePilot's own: the fork
    throws balls only.

    Spore first, then up to 10 balls of the plan's kind, so the foe neither
    shrugs off the balls nor poisons the hook with Effect Spore; the Spore user
    never heals, since the bag's first item is no potion and a heal ended the
    catch (2026-11-29-10-shiny-shellder-testing-4). A foe with catch rate under
    100 (a Super Rod Gyarados, 45) is left uncaught: asleep at full HP one broke
    6 balls for one sample. *)

val spore : string
(** The move the catch uses first: ["spore"]. *)

val spore_move_slot : int
(** Where the catch takes it: the lead's (party slot 1) move 1. A plan that may
    run on the Switch needs a lead that knows {!spore} there
    ([Frlg_checkpoints.Plan_needs]). *)

val policy :
  log:(string -> unit) ->
  ball:string ->
  species:(unit -> string option) ->
  Pokemon_catch.Catch_state.policy option
(** The catch policy for the foe [species] reads, or [None] (logged) when its
    catch rate is under 100; an unread species is caught. *)
