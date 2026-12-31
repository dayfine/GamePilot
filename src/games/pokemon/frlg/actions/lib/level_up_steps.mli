(** Shared FireRed {!Pokemon_battle.Level_up.game_steps}: stats windows,
    move-learn prompts, the summary's forget list, and evolution scenes through
    effects only. Text is pressed with A, never B, so an evolution is never
    cancelled by mistake. *)

type press_timing = {
  button_hold_ms : int;  (** Duration A or B is held. *)
  button_cooldown_ms : int;  (** Release gap after A or B. *)
  down_hold_ms : int;  (** Duration each D-pad Down tap is held. *)
  down_cooldown_ms : int;  (** Release gap after each D-pad Down tap. *)
}
(** Button press timings for one level-up context. *)

val still_ms : int
(** How long a text box with no arrow stands still before A advances it: 1500
    ms. *)

val evolution_hold_ms : int
(** How long B is held to cancel an evolution: 12 s. *)

val make :
  screens:Frlg_readers.Level_up_screens.context ->
  press:press_timing ->
  arrow:(Effects.measurements -> bool) ->
  still_text:(Effects.measurements -> bool) ->
  next_timeout_ms:int ->
  ?stray_menu:(Effects.measurements -> bool) ->
  ?back_after:(Effects.measurements -> bool) * float ->
  ?is_switch_offer:(unit -> bool) ->
  ?read_forget_list:(unit -> Pokemon_battle.Level_up.forget_list) ->
  ?log:(string -> unit) ->
  unit ->
  Pokemon_battle.Level_up.game_steps
(** Builds {!Pokemon_battle.Level_up.game_steps} for [screens]. [stray_menu] is
    dismissed with B; [back_after] returns {!Pokemon_battle.Level_up.Back} once
    its predicate holds for its duration in ms. *)
