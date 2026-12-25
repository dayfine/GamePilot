(** What A on a game's tile, or on the user select, brings up: the game, or a
    screen that must get no more presses. New here, no fork code.

    A page of the console's own (a software's options, the eShop) is neither
    HOME nor black, as a game's picture is. So a picture counts as the game's
    only when the game was open before A, or after the black every launch loads
    through. *)

(** What showed after A. *)
type t =
  | Game of { launched : bool }
      (** The game's picture, [launched] when it was not open before. *)
  | User_select  (** "Who is using the software?" *)
  | Stopped of string
      (** HOME asks to close another game, or shows a system error: why nothing
          more is pressed. *)

val close_question : string
(** What a start stopped by HOME's question to close another game gives as its
    reason. *)

val system_error : string
(** The same for a system error. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The dialogs' probes; {!Home_screen}'s and {!No_signal}'s are the caller's.
*)

val watch :
  steady_ms:float ->
  game_open:bool ->
  user_select_done:bool ->
  Effects.measurements ->
  t option
(** A watcher for one wait ({!Screen_graph.Held_screen.wait_for}): the game once
    its picture has held for [steady_ms]. [game_open]: the game is known to be
    open, or is taken to be. [user_select_done]: A was pressed on the user
    select, so it is not reported again. *)
