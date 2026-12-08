(** Sword and Shield: fight wild battles in tall grass, for a gym mission that
    scores them (Kabu's in Motostoke Stadium). Gym trainers herd wild Pokémon
    through the grass, and one meets a player walking there. The player walks
    back and forth in the grass until the screen leaves the overworld, wins the
    battle by mashing A (the move under the cursor), and goes on for the plan's
    number of battles. New code, no fork counterpart. *)

type game_steps = {
  sweep : float -> int -> (bool, Engine_run.Failure.cause) result;
      (** Hold the left stick at a heading (degrees) for that many ms, stopping
          early, with [true], if a battle starts (its menu shows). *)
  throw_balls : unit -> (unit, Engine_run.Failure.cause) result;
      (** Throw balls from the battle menu (X, the last ball used) until the
          catch, or until a set number miss and the battle goes on. *)
  win_battle : unit -> (unit, Engine_run.Failure.cause) result;
      (** Mash A from the battle menu through what follows until control
          returns. *)
  log : string -> unit;  (** Log progress lines. *)
}
(** What the battles read and do in the game. *)

val leg_ms : int
(** How long each leg holds the stick. *)

val headings : float list
(** The legs in turn unless [sweep] names others (an empty one keeps these): up,
    then down. A sideways leg turns the camera, and the next legs drift out of
    the grass. *)

val run :
  ?enter:float * int ->
  ?catch:bool ->
  ?sweep:float list ->
  game_steps ->
  battles:int ->
  max_legs:int ->
  (unit, Engine_run.Failure.cause) result
(** Fights [battles] battles, after a first leg [enter] (heading, ms) when
    given. With [catch], each opens with balls (a catch scores more); a wild
    Pokémon that breaks free of them is knocked out. Fails [no_battle] when
    [max_legs] legs in a row meet nothing. *)

val action :
  game_steps -> 'a -> Json_field.obj -> (unit, Engine_run.Failure.cause) result
(** The plan's game action: [battles], [max_legs], [enter], [catch] and [sweep]
    from its args. *)
