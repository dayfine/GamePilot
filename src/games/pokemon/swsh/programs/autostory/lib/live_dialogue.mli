(** Live wiring for the dialogue steps used by SwSh checkpoint plans. *)

type t
(** The dialogue readers for a single checkpoint. *)

val with_dialogue :
  picture:Wire.box ->
  events:Swsh_engine.Plan.event list ->
  close_menu:(unit -> (unit, Engine_run.Failure.cause) result) ->
  (t -> 'a) ->
  'a
(** Keep the checkpoint's requested dialogue templates subscribed from the first
    dialogue event to the end of the run. *)

val talk_action : string
(** Plan action that opens a named question and stops on its choices. *)

val talk_to_choice : t -> Swsh_engine.Game.game_action
(** Open the named question. Optionally turn and retry if no dialogue opened. *)

val answer :
  t ->
  prompt_name:string option ->
  yes:bool ->
  (unit, Engine_run.Failure.cause) result
(** SwSh currently handles a selected Yes on a known question. *)

val scene :
  t -> objective_name:string option -> (unit, Engine_run.Failure.cause) result
(** Return to free control with B. If named, verify an objective in the X menu
    before returning. *)
