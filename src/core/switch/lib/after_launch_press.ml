module H = Home_screen

type t = Game of { launched : bool } | User_select | Stopped of string

let probes ~picture =
  Close_game_popup.probes ~picture
  @ Check_online.probes ~picture
  @ System_error_dialog.probes ~picture

let close_question =
  "HOME asks whether to close software: another game is open. Nothing pressed; \
   close that game (its unsaved progress would be lost) and run again"

let system_error =
  "a system error shows over HOME after A on the game's tile: nothing pressed"

let question m =
  if Close_game_popup.shown m then Some close_question
  else if System_error_dialog.shown m then Some system_error
  else None

(* Not HOME, the user select, black, a dialog over HOME, nor the card's colour
   bars. *)
let game_picture m =
  H.read m = H.Elsewhere
  && (not (H.black m))
  && (not (No_signal.shown m))
  && (not (Check_online.shown m))
  && Option.is_none (question m)

let question_ms = 250.

let watch ~steady_ms ~game_open ~user_select_done =
  let held = Screen_graph.Held_screen.held in
  let black = ref false in
  let asked = held question_ms question in
  let game =
    held steady_ms (fun m ->
        if game_picture m && (game_open || !black) then Some () else None)
  in
  fun m ->
    if H.black m then black := true;
    match (asked m, game m) with
    | Some why, _ -> Some (Stopped why)
    | None, Some () -> Some (Game { launched = not game_open })
    | None, None ->
        if (not user_select_done) && H.read m = H.User_select then
          Some User_select
        else None
