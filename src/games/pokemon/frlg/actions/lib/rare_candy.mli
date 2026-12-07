(** The ["use_rare_candy"] game action: one Rare Candy from the bag on a party
    member, then whatever its level brings ({!Level_up}: the stats window, the
    moves it learns at that level, then an evolution), back to the overworld.
    Ported from upstream's Rare Candy use
    (Programs/RngManipulation/PokemonFRLG_RngNavigation.cpp), which only ever
    declines and cancels and stays in the bag: here the plan decides
    ({!Level_up}), one candy a call. {!Rare_candy_steps} are the game's steps
    (pokefirered party_menu.c [ItemUseCB_RareCandy], evolution_scene.c). *)

type opened =
  | Opened  (** the bag is open on Rare Candy, or the candy was given *)
  | No_candy  (** no Rare Candy in the bag *)
  | Not_opened of string  (** why the bag or candy could not be opened *)

type game_steps = {
  open_bag : unit -> (opened, Pokemon_engine.Failure.cause) result;
      (** From the overworld: opens the bag to Rare Candy. On [No_candy], the
          bag is closed back to the overworld; [Error] when a menu step fails.
      *)
  use_candy : slot:int -> (opened, Pokemon_engine.Failure.cause) result;
      (** In the open bag: confirms Rare Candy is under the cursor, chooses USE
          and picks [slot] (from 1) on the party menu. Leaves the bag open on
          [No_candy] so the caller can close it once. *)
  level_up : Pokemon_battle.Level_up.game_steps;
      (** The party menu's: {!Pokemon_battle.Level_up.Back} is the bag. *)
  close_bag : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** From the bag, back to the overworld; [Error] as {!open_bag}. *)
  log : string -> unit;
}
(** The steps in the game this module can take: what it reads and does on this
    context's screens (the overworld, the bag and the party menu). *)

type result =
  | Used of Pokemon_battle.Level_up.outcome
      (** [levels] is 0 when the candy had no effect (a Lv 100 member) *)
  | Out_of_candies
  | Failed of string
  | Stopped of Pokemon_engine.Failure.cause
      (** a menu step of the game steps failed, as this cause *)

val use_one :
  game_steps ->
  Pokemon_battle.Level_up_policy.policy ->
  member:Pokemon_battle.Level_up.member ->
  result
(** One candy on the member while the bag is already open on Rare Candy:
    {!Pokemon_battle.Level_up.run} with it alone, leaving the bag open on [Used]
    or [Out_of_candies]. *)

val run :
  game_steps ->
  Pokemon_battle.Level_up_policy.policy ->
  member:Pokemon_battle.Level_up.member ->
  result
(** One candy on the member, from the overworld back to it: opens the bag, calls
    {!use_one}, and closes the bag on [Used] or [Out_of_candies]. *)

val describe : result -> string
(** One line for the log. *)
