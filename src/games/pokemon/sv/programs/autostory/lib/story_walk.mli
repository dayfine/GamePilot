(** Walks of SV's AutoStory, as the fork's PokemonSV_WorldNavigation.cpp plays
    them: forward until a dialog box (walk_forward_until_dialog), and a button
    mashed until the overworld (mash_button_till_overworld). The fork watches
    the screen while the inputs run; this reads it between chunks of them (500
    ms of walking, 2 s of mashing). *)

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

(** How the walk moves (the fork's NavigationMovementMode). *)
type mode =
  | Directional  (** The stick only. *)
  | Directional_spam_a  (** The stick held while A is mashed. *)

val until_dialog :
  game_steps -> mode -> limit_ms:int -> (unit, Engine_run.Failure.cause) result
(** Forward until a dialog box shows; [walk_failed] after [limit_ms]. *)

val mash_until_overworld :
  game_steps -> limit_ms:int -> (unit, Engine_run.Failure.cause) result
(** A mashed until the overworld shows; [overworld_failed] after [limit_ms]. *)
