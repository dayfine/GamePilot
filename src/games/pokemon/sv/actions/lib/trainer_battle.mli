(** SV trainer battle runner over {!Pokemon_battle.Scripted_battle}: selects
    moves in priority order (rotating past Disabled / 0-PP moves on refusal) and
    sends in healthy party members if the lead faints, until the overworld
    returns. *)

val script : moves:int list -> unit Pokemon_battle.Battle_script.t
(** Attacks with the move slots [moves] in order (the next on a refusal) and
    sends in party slots 1..5 if the lead faints. *)

val default_script : unit Pokemon_battle.Battle_script.t
(** {!script} with {!Sv_rules.Action.default_move_slots}. *)

val run :
  ?heal_max_uses:int ->
  ?terastallize:bool ->
  ?confirm_intro:bool ->
  ?double:bool ->
  ?moves:int list ->
  picture:Wire.box ->
  log:(string -> unit) ->
  unit ->
  (unit, string) result
(** Subscribes {!Battle_steps.probes} and plays the trainer battle to completion
    using {!default_script}. When [heal_max_uses] (default [0]) is positive,
    also subscribes {!Sv_readers.Battle_hp} and heals reactively from Medicine
    row 0 onto party slot 0 up to [heal_max_uses] times. When [terastallize]
    (default [false]) is [true], presses [R] before [A] on the first move
    confirmation to Terastallize the active Pokémon. [confirm_intro] presses [A]
    only on an intro line (a dialog box or the boxless intro arrow) while no
    battle screen shows, until a battle menu is seen ({!Battle_intro}). [double]
    (default [false]) plays a double battle: A again on the target screen after
    each move. [moves] (default {!Sv_rules.Action.default_move_slots}) are the
    move slots tried in order. *)
