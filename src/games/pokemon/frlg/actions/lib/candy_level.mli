(** The ["candy_level"] game action, the train block: Rare Candies fed to one
    member until it reaches the goal's level ({!Candy_plan.goal}), then its
    summary checked for the level, the species and the moves the goal names. Not
    in the fork, whose only candy loop ([PokemonFRLG_RngLoopRoutines.cpp]) feeds
    candies to read stats for its RNG search. The game steps come as
    {!game_steps}, so the loop runs on a fake in tests. *)

type game_steps = {
  read_level : slot:int -> (int option, Pokemon_engine.Failure.cause) result;
      (** From the overworld: the member's level on its summary; [None] when it
          did not read, [Error] when a menu step on the way failed. *)
  count_candies : unit -> (int option, Pokemon_engine.Failure.cause) result;
      (** From the overworld and back: the bag's Rare Candies; [None] when the
          count did not read, [Error] when a menu step on the way failed. *)
  open_bag : unit -> (Rare_candy.opened, Pokemon_engine.Failure.cause) result;
      (** From the overworld: opens the bag to Rare Candy. On [No_candy], the
          bag is closed back to the overworld. *)
  use_candy :
    slot:int -> Pokemon_battle.Level_up_policy.policy -> Rare_candy.result;
      (** One candy while the bag is open on Rare Candy ({!Rare_candy.use_one}),
          ending back in the bag on [Used] or [Out_of_candies]. *)
  close_bag : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** From the bag, back to the overworld; [Error] as {!open_bag}. *)
  read_member :
    slot:int -> (Room_policy.member option, Pokemon_engine.Failure.cause) result;
      (** From the overworld: the member's summary read (species, level, moves);
          [None] when it did not, [Error] as {!read_level}. *)
  log : string -> unit;
}
(** The steps in the game this module can take: what it reads and does on this
    context's screens (the overworld, the summary, the bag and a candy's). *)

type report = {
  candies : int;
  level : int;  (** read on the summary at the end *)
  species : string;  (** read on the summary at the end *)
  learned : Pokemon_battle.Level_up_policy.move_rule list;
  declined : string option list;
  evolutions : Pokemon_battle.Level_up.evolution list;
      (** each evolution met, in order *)
}
(** Summary of a completed leveling run. *)

val run :
  game_steps ->
  Candy_plan.goal ->
  slot:int ->
  (report, Pokemon_engine.Failure.cause) result
(** No candy for a member at the target; too few in the bag fail before the
    first. Fails as [level_unread], [no_effect], [rare_candy_failed],
    [out_of_candies], [max_candies], a menu step's cause, or on the summary as
    [no_summary], [level_short], [species_wrong] or [moves_*]. *)

val run_until_evolve :
  game_steps ->
  Pokemon_battle.Level_up_policy.policy ->
  slot:int ->
  evolutions:int ->
  max_candies:int ->
  (report, Pokemon_engine.Failure.cause) result
(** Rare Candies fed to [slot] until it has evolved [evolutions] times (at most
    [max_candies]), then its final summary read. Fails as [bad_args] (either
    count not positive), [out_of_candies], [no_effect], [max_candies],
    [rare_candy_failed], [no_summary] or [level_unread]. *)
