(** Walks of SV's AutoStory, as the fork's PokemonSV_WorldNavigation.cpp plays
    them: forward until a dialog box, and a button mashed until the overworld;
    and a talk (not the fork's), A until a dialog box, then that mash. The walk
    holds the stick as the fork's does, but a battle's intro stops the hold and
    is stepped through (500 ms, then read); the mashes read the screen between
    chunks of 2 seconds where the fork watches it while they run. *)

type screen = {
  dialog : bool;  (** {!Sv_readers.Dialog_box.read} other than [No_dialog]. *)
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
}
(** What the walks read. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the checkpoint words it. *)
}
(** What the walks read and do in the game. *)

(** How the walk moves, as the fork's walks choose ({!Sv_rules.Walk_args.mode}).
*)
type mode = Sv_rules.Walk_args.mode =
  | Directional  (** The stick only. *)
  | Directional_spam_a  (** The stick held while A is mashed. *)

val no_dialog_message : int -> string
(** The failure's text when no dialog box showed within this many ms. *)

val until_dialog :
  ?stick:float * float ->
  ?meet_battle:(unit -> (bool, Engine_run.Failure.cause) result) ->
  ?failure_text:string ->
  race:(Wire.command list -> stop:(screen -> bool) -> bool) ->
  game_steps ->
  mode ->
  limit_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** At [stick] (default forward) until a dialog box, held via [race] with no
    release; [walk_failed] with [failure_text] (default "no dialog box within N
    s of walking forward.") after [limit_ms] walking. [meet_battle] (default
    none) meets a wild battle, [Ok true] if so; its time is not counted. *)

val race_until_dialog :
  ?stick:float * float ->
  race:(Wire.command list -> stop:(screen -> bool) -> bool) ->
  game_steps ->
  mode ->
  limit_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** Hold the left stick continuously in [stick] (default [(0., 1.)] forward) via
    [race], cancelling the hold the moment a dialog box shows; [walk_failed] if
    [limit_ms] elapses without a dialog box. *)

val enter_door :
  race:(Wire.command list -> stop:(screen -> bool) -> bool) ->
  game_steps ->
  (unit, Engine_run.Failure.cause) result
(** Push straight forward via [race] until the overworld minimap disappears
    (building transition started, as in PokemonSV_AutoStory_Segment_12.cpp). If
    the player is still in the overworld (blocked by a door frame), alternates
    progressively wider left and right side-steps before pushing forward again;
    fails with [door_failed] if all probes finish with the overworld still
    shown. *)

val talk_probe :
  race:(Wire.command list -> stop:(screen -> bool) -> bool) ->
  game_steps ->
  (unit, Engine_run.Failure.cause) result
(** Push forward pressing A via [race] until a dialog box shows, side-stepping
    between pushes as [enter_door] does. [walk_failed] when no push brings one,
    or at once when a push leaves the overworld with no dialog (a wild battle,
    left on screen for the caller to fight). *)

val talk_within :
  game_steps ->
  off_overworld:
    (unit -> (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result) ->
  limit_ms:int ->
  (bool, Engine_run.Failure.cause) result
(** Whether a talk shows within [limit_ms], nothing pressed: a dialog box over
    the overworld, or what [off_overworld] calls [Talk_started] once the
    overworld is gone. After its other answers (a wild battle met) the watch
    starts again; its failure is passed on. *)

val until_overworld :
  game_steps -> limit_ms:int -> (unit, Engine_run.Failure.cause) result
(** Nothing pressed until the overworld shows, read every poll
    ({!Sv_actions.Story_input}): the end of a load; [overworld_failed] after
    [limit_ms]. *)

val mash_until_overworld :
  ?button:Wire.button ->
  ?b_after_a:bool ->
  ?race:(Wire.command list -> stop:(screen -> bool) -> bool) ->
  game_steps ->
  limit_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** [button] (default [Wire.A]) mashed until the overworld shows without a
    dialog box; [overworld_failed] after [limit_ms]. With [b_after_a] (default
    false), B is mashed after each 2 s: when the talk ends facing someone A
    talks to again, B closes that new talk so the overworld can show. When
    [race] is given, submits continuous mash chunks through [race] and stops on
    the exact frame [overworld && not dialog] appears instead of finishing a 2 s
    burst. *)

val talk :
  race:(Wire.command list -> stop:(screen -> bool) -> bool) ->
  game_steps ->
  limit_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** Talk to whoever the player faces: A, one press (160 ms held, 840 ms after)
    at a time, until a dialog box shows ([talk_failed] after 5 presses); then
    {!mash_until_overworld} through [race], which stops on the first overworld
    frame so an extra A does not start the talk again. *)
