(** The ["roamer_catch"] action: the shiny roamer a hunt left in the save
    ({!Roamer_hunt}) found again on Route 7 and caught with the plan's ball
    ({!Roamer_catch_plan.policy}); a roamer that fled is hunted again, up to
    [lost_battles]. Any other end fails without repeating, for a reload. A
    {!Roamer_catch_plan.Bank} passes only once we ran from it asleep, its HP
    low. GamePilot's own; the game steps come as {!game_steps}, so the steps'
    order runs on fakes in tests. *)

(** What the found battle's intro read. *)
type found =
  | Shiny_intro  (** the hunt's shiny *)
  | Unread_intro  (** a battle the shiny check could not read: caught anyway *)
  | Plain_intro  (** not shiny: the save's roamer is not the hunt's *)
  | No_battle  (** the search ended without the roamer's battle *)

type game_steps = {
  read_lead : unit -> (Room_policy.member, Pokemon_engine.Failure.cause) result;
      (** From the overworld: slot 1's species and moves on its summary. *)
  ball_held : string -> (bool, Pokemon_engine.Failure.cause) result;
      (** From the overworld and back: whether the Poké Balls pocket holds the
          ball. *)
  find_roamer : from_fly_spot:bool -> found;
      (** Fly to Celadon City (not [from_fly_spot]: already there) and turn in
          Route 7's grass, no Repel, until a battle not of Route 7's species. *)
  catch :
    decide:(Pokemon_catch.Catch_state.t -> Pokemon_catch.Catch_state.command) ->
    Pokemon_catch.Catch_state.policy ->
    Pokemon_catch.Catch_runner.outcome;
      (** The catch loop in the battle, the policy's ball thrown by name, each
          command chosen by [decide] ({!Roamer_catch_plan.decide}). *)
  foe_fled : unit -> bool;
      (** The last catch's battle showed the roamer flee ({!Foe_flight}). *)
  foe_fled_asleep : unit -> float option;
      (** Its HP ratio when it fled asleep ({!Foe_flight.fled_asleep}). *)
  status_move_out : unit -> bool;
      (** The last catch stopped on its status move out of PP
          ({!stopping_at_status_out}). *)
  finish_catch : unit -> bool;
      (** Past the nickname question and the Pokédex to the overworld. *)
  finish_run : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** After "Got away safely!": back to a quiet overworld. *)
  shiny_at : int -> bool;  (** The party slot's summary shows the star. *)
  hand_over : string -> unit;
      (** A caught shiny that a failed step kept from its save: left for a
          person ({!After_shiny_catch}). *)
  log : string -> unit;
}
(** What the catch reads and does in the game. *)

val stopping_at_status_out :
  status_slot:int ->
  out:bool ref ->
  Pokemon_catch.Catch_runner.game_steps ->
  Pokemon_catch.Catch_runner.game_steps
(** The catch's steps, failing the battle (and setting [out]) once the game
    refuses the move in [status_slot] for no PP: balls at an awake roamer hardly
    catch it. No PP item is used: none is read in the party menu. *)

val run :
  game_steps ->
  Roamer_catch_plan.t ->
  party:int ->
  (unit, Pokemon_engine.Failure.cause) result
(** The lead and ball checked, the roamer found (again after each flight),
    caught into slot [party + 1] (a bank: no ball, run from it asleep). Fails,
    repeating, on a party, lead, ball or roamer it cannot use; else for another
    try ([roamer_catch_lost], [status_move_out]). *)
