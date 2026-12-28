(** A walk into a battle that is not fled (a Titan cannot be), a walk's
    ["end": "battle"] ({!Sv_rules.Walk_args.Battle}), as the fork's overworld
    walk that stops at a battle (PokemonSV_AutoStoryTools.cpp), which Segment 14
    walks into Bombirdier with (PokemonSV_AutoStory_Segment_14.cpp): the stick
    held forward for 40 s at most; when the minimap goes (a cutscene or the
    battle's start), the stick let go and up to 60 s for the battle's action
    menu; A (160 ms held, 160 ms after) on a dialog box, then the walk forward
    again.

    Where it differs: the fork realigns to its marker every 5 s of the walk, and
    when that fails in the cutscene waits 30 s more with the stick centred. Here
    a closed-loop route ({!Map_walk}) walks to the spot first, checking with
    {!check_interrupt} between its moves, and {!until_battle} then walks
    forward; the 60 s wait covers the fork's 30 s. The fork reads the screen
    while the stick is held; this holds the stick through [Effects.race] and
    reads between waits (250 ms). Like the fork, any battle ends the walk: a
    wild battle on the way is not told from the one the walk is for. *)

type screen = Story_walk.screen = {
  dialog : bool;  (** {!Sv_readers.Dialog_box.read} other than [No_dialog]. *)
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
}
(** What the wait for the battle reads: {!Story_walk.screen}. *)

type game_steps = {
  read_screen : unit -> screen;
  read_battle_slot : unit -> int option;
      (** {!Sv_readers.Battle_menu.read}: the action menu's cursor, so [Some]
          once the battle's menu shows. *)
  walk_forward_until_overworld_gone : limit_ms:int -> bool;
      (** The left stick held forward for [limit_ms], let go the moment the
          overworld leaves the screen; [true] if it left. *)
  submit : Wire.command list -> unit;
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the checkpoint words it. *)
  log : string -> unit;
}
(** What the walk into the battle reads and does in the game. *)

val walk_limit_ms : int
(** 40 s: how long the fork walks forward for the battle. *)

val battle_wait_ms : int
(** 60 s: how long the fork waits for the battle once the minimap goes. *)

val check_interrupt :
  game_steps ->
  unit ->
  (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result
(** Between a route's moves: [Continue] in the overworld; else up to
    {!battle_wait_ms} for the battle menu ([Battle_started]), A on each dialog
    box, or [Continue] once the overworld is back; [battle_not_started] past the
    wait. Never flees. *)

val until_battle : game_steps -> (unit, Engine_run.Failure.cause) result
(** After the route: forward until the battle menu shows, waiting as
    {!check_interrupt} does whenever the overworld leaves; [battle_not_started]
    after {!walk_limit_ms} of walking with the overworld still shown. At once
    when the battle menu already shows. *)

val story_game_steps :
  Walk_wild_battle.game_steps ->
  race:(Wire.command list -> stop:(screen -> bool) -> bool) ->
  game_steps
(** A walk's steps: the wild battle's reads, presses, clock and failures (a walk
    that ends in a battle fights no wild battle on the way), and the walk
    forward held through [race] ({!Effects.race}), which stops on the first
    frame [stop] holds. *)
