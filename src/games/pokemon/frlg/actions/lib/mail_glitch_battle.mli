(** The ["mail_glitch_double_battle"] game action: Lea & Jed's double battle on
    Route 16 that turns the Mail Glitch on. Ported from the fork's
    Programs/MailGlitch/PokemonFRLG_MailGlitchBattle.cpp. The party: CH'DING
    (Knock Off), the sweeper (Leppa Berry, its depleted move at 0 PP), MIMIEN
    (Recycle, Retro Mail). Unlike the fork, Rapidash is knocked out before the
    first switch, which its Fire Spin blocks; the species come from the reckoned
    party ({!Party_roster}); the 0 PP before the battle is not checked, and the
    PP after the Berry turn is only read as not red ({!Frlg_readers.Move_pp}).
*)

type plan = {
  knock_off_species : string;
  recycle_species : string;
  sweeper : string;
  depleted_move : string;
  step_direction : Grid_geometry.Direction.t;
}

val decode : Json_field.obj -> (plan, Pokemon_engine.Failure.cause) result
(** Args ["knock_off_species"], ["recycle_species"], ["sweeper"],
    ["depleted_move"] (slugs) and ["step_direction"]. *)

val apply_options : Run_options.t -> plan -> plan
(** Applies [--options sweeper=SPECIES] and [--options depleted-move=MOVE] over
    the plan's defaults when given. *)

type slots = {
  knock_off : int;
  lead : int;
      (** the lead's one-foe move before Knock Off: Sand-Attack in the fork,
          else Peck *)
  sweep : int;  (** the attack that ends the battle, Surf in the fork *)
  knock_out : int;  (** the one-foe attack on Rapidash, Bite in the fork *)
  depleted : int;
  recycle : int;
}
(** Move slots (0-3), as the move menu shows them. *)

val find_slots :
  lead:string list ->
  holder:string list ->
  recycler:string list ->
  depleted_move:string ->
  (slots, string) result
(** The slots of the moves the battle uses, from each member's known moves; the
    error names the first move missing. *)

val sweep_menus : int
(** 20: the fork's sweep turn limit. *)

val script :
  slots -> Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t
(** The battle's commands in order, the sweep included; an action menu past them
    fails the battle, and so does a member fainting. *)

val knock_out_turns : int
(** 6: the turns Rapidash gets to fall in after the Berry turn; the switches
    start then even if it still stands. *)

val knock_out_first :
  log:(string -> unit) ->
  foe_left_stands:(unit -> bool) ->
  slots ->
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps ->
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps
(** The battle's game steps with turns put in between the script's Berry turn
    and its Knock Off: while the left foe stands, the lead's move on the right
    one and the sweeper's [knock_out] on the left. A fainted foe's trap ends
    with it. *)

val check_before_first_switch :
  (unit -> bool) ->
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps ->
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps
(** The battle's game steps, with the check run before its first switch (the
    sweeper's, turn 1); a check that fails stops the action as
    [double_battle_berry_not_consumed]. *)

val pp_restored : slot:int -> unit -> bool
(** From the action menu: FIGHT, the cursor to [slot], the move menu's PP read
    not red, then B back to the action menu. *)

val foe_left_stands : unit -> bool
(** From the action menu: the left foe's HP box shows. *)

val step_into_sight : log:(string -> unit) -> Grid_geometry.Direction.t -> unit
(** One step tap (66 ms, then 700 ms, as the fork's
    Overworld/PokemonFRLG_MovementStepPresses.h taps a step), the trainers' text
    pressed through until their battle shows. Fails as
    [double_battle_not_started]. *)

type game_steps = {
  species_at : int -> string option;  (** the reckoned party, slots from 1 *)
  known_moves : slot:int -> string list;  (** read on the summary *)
  start_battle : Grid_geometry.Direction.t -> unit;
  restored : slot:int -> unit -> bool;  (** {!pp_restored} live *)
  foe_left_stands : unit -> bool;  (** {!foe_left_stands} live *)
  battle :
    (Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps ->
    Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps) ->
    Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t ->
    Pokemon_battle.Scripted_battle.outcome;
      (** the battle played on the battle's game steps as the function changes
          it *)
  after_battle : unit -> unit;  (** back to a quiet overworld *)
  log : string -> unit;
}

val live_game_steps :
  log:(string -> unit) ->
  species_at:(int -> string option) ->
  known_moves:(slot:int -> string list) ->
  battle:
    ((Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps ->
     Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps) ->
    Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t ->
    Pokemon_battle.Scripted_battle.outcome) ->
  game_steps
(** The live game steps, read from the screen: {!step_into_sight},
    {!pp_restored}, and the talk settle after the battle. *)

val run : game_steps -> plan -> unit
(** Fails as [double_battle_wrong_party], [double_battle_missing_move],
    [double_battle_not_started], [double_battle_berry_not_consumed] or
    [double_battle_failed] (with the battle's reason). *)
