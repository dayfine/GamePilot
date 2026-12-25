(** A Safari Zone battle's turns: each time the catch would throw a ball, the
    next of {!Safari_actions}' choices (BALL, BAIT or ROCK) instead, chosen on
    the BALL / BAIT / ROCK / RUN menu, which sits where FIGHT / BAG / POKéMON /
    RUN do ({!Frlg_battle.Battle_cursor}). Ported from [auto_catch_safari] in
    [PokemonFRLG/PokemonFRLG_Navigation.cpp]. Where it differs: the table is the
    plan's species' (the fork reads the foe's name), and the catch's own loop
    ({!Battle_catch_steps}) reads the battle's end. *)

type t
(** One battle's turns: the choices, the turn, the Safari Balls left. *)

val start : actions:Safari_actions.action list -> balls_left:int -> t
(** Before the battle's first turn. *)

val next : t -> Safari_actions.action
(** This turn's choice ({!Safari_actions.turn}); the turn moves on and a [Ball]
    uses one ball. *)

val balls_left : t -> int
(** The Safari Balls not thrown yet. *)

val presses : Safari_actions.action -> Wire.button list
(** From the menu, any cursor place: to the choice's corner, and A. *)

val battle_steps :
  log:(string -> unit) ->
  species:string ->
  ?on_frame:(Effects.measurements -> unit) ->
  unit ->
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps
(** {!Frlg_battle.Battle_steps.make} whose item use is the next Safari turn
    (always [true]: the game ends the battle when the balls run out), the table
    read for [species] with the gate's 30 balls ({!Safari_actions.load}; an
    unknown species or a table that does not load throws BALL each turn). *)

val throw :
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps ->
  Battle_ball.choice ->
  string ->
  (Battle_ball.outcome, Pokemon_engine.Failure.cause) result
(** The next Safari turn, on {!battle_steps}, in place of {!Battle_ball.throw}:
    whatever the choice and the name. *)
