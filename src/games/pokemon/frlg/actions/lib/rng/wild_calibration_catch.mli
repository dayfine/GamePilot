(** How a wild RNG miss is caught for its calibration sample (the Summary's
    nature and stats feed {!Rng_miss_calibration}). GamePilot's own: the fork
    throws balls only.

    Up to 10 balls of the plan's kind, by default after the lead's Spore, whose
    user never heals; with {!Balls_only} no move is used. A foe with catch rate
    under 50 (Gyarados, Onix) is left uncaught: one sample would cost too many
    balls. *)

val spore : string
(** The move a {!Spore_first} catch opens with: ["spore"]. *)

val spore_move_slot : int
(** Where a {!Spore_first} catch takes it: the lead's (party slot 1) move 1. A
    plan that may run on the Switch and opens so needs a lead that knows
    {!spore} there ([Frlg_checkpoints.Plan_needs]). *)

(** How the catch of a miss opens. *)
type opening =
  | Spore_first  (** The lead's {!spore}, then balls. *)
  | Balls_only
      (** Balls from the first turn, for a lead without Spore: whatever move it
          has in that slot could knock the foe out, and the sample with it. *)

val decode :
  options:Run_options.t ->
  where:string ->
  Json_field.obj ->
  (opening, string) result
(** A [wild_rng]'s ["calibration_catch"]: ["spore"] (the default) or
    ["throw_only"]. An error for ["throw_only"] with a ["catch_mode"] (the run
    option first) that uses the lead's move 1 on the shiny, and where the plan
    says that no miss is caught this way. *)

val policy :
  ?opening:opening ->
  log:(string -> unit) ->
  ball:string ->
  species:(unit -> string option) ->
  unit ->
  Pokemon_catch.Catch_state.policy option
(** The catch policy ([opening]: {!Spore_first} by default) for the foe
    [species] reads, or [None] (logged) when its catch rate is under 50; an
    unread species is caught. *)
