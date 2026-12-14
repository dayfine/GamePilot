(** The {!Pokemon_battle.Battle.game_steps} that play FireRed: it presses
    buttons and reads the screen through the effects only, so it runs live and
    on a replayed log alike. The caller subscribes {!Battle_look.probes} first.
    Each press starts from a known place (a cursor pushed into a corner first,
    {!Battle_cursor}) and waits for the screen to show it worked. Unverified for
    want of captures: the PP reader at 0 PP, the evolution screen, the double
    battle's party list. *)

val make :
  ?read_move_name:(Effects.measurements -> slot:int -> string option) ->
  ?read_forget_list:(unit -> Pokemon_battle.Level_up.forget_list) ->
  ?is_switch_offer:(unit -> bool) ->
  ?active_hp_low:(unit -> bool) ->
  ?choose_slots:(unit -> int list option) ->
  ?use_item:(Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.item -> bool) ->
  ?on_frame:(Effects.measurements -> unit) ->
  ?log:(string -> unit) ->
  unit ->
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps
(** Optional readers: [read_move_name] checks a script's move names,
    [read_forget_list] reads the list to forget a move from (empty without it),
    and [is_switch_offer] tells a trainer's switch offer from a move learn
    (every YES/NO is a move learn without it); [on_frame] sees each frame. *)
