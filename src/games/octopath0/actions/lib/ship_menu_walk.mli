(** Moving through the ship's menu: its pages opened and left, and a hand moved
    to where it should be, read after every press. *)

type game_steps = Octopath0_readers.Ship_menu.t Game_screen.game_steps
(** The menu, read and pressed. *)

val expect :
  game_steps ->
  what:string ->
  (Octopath0_readers.Ship_menu.t -> bool) ->
  (Octopath0_readers.Ship_menu.t, string) result
(** The first frame on which the check holds; an error says [what] is missing.
*)

val on :
  Octopath0_readers.Ship_menu.page -> Octopath0_readers.Ship_menu.t -> bool
(** The menu shows this page. *)

val open_menu : game_steps -> (unit, string) result
(** X on the ship, until the main page shows. *)

val back_to_main : game_steps -> (unit, string) result
(** B until the main page shows. *)

val close_menu : game_steps -> (unit, string) result
(** Back to the main page and B: the ship again. *)

val move :
  game_steps ->
  what:string ->
  read:(Octopath0_readers.Ship_menu.t -> 'at option) ->
  toward:('at -> Wire.button) ->
  'at ->
  (unit, string) result
(** Presses [toward here] until [read] gives the target. *)
