(** What a start from HOME waits on after each A (the watchers of the fork's
    start_game_from_home_with_inference, NintendoSwitch_GameEntry.cpp, for
    {!Game_entry}): the launch's black, HOME again, the user select, the online
    license check and a system error. HOME behind either dialog is not HOME, so
    no A goes to the dialog's highlighted button. *)

(** The screen a round saw. *)
type t =
  | Black  (** the launch's black: the game started *)
  | Home_again  (** HOME, no dialog over it, for 2 s *)
  | User_select_shown  (** "Who is using the software?" *)
  | Online_check  (** the online license check ({!Check_online}) *)
  | System_error  (** a system error ({!System_error_dialog}) *)
  | Close_question
      (** HOME asks to close another game first ({!Close_game_popup}) *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The dialogs' probes ({!Check_online}, {!System_error_dialog},
    {!Close_game_popup}); HOME's and the black's are the caller's. *)

val watch :
  black:(Effects.measurements -> unit option) ->
  Effects.measurements ->
  t option
(** One round's watcher: [black] as given (kept across rounds), HOME once it has
    held 2 s, the others 250 ms. Every watcher reads every frame; when several
    hold at once the first in [t]'s order is taken. *)
