module Home = Home_screen

let home_held_ms = 250.
let popup_wait_ms = 2000
let popup_tries = 2
let wait_for = Screen_graph.Held_screen.wait_for
let held = Screen_graph.Held_screen.held
let tap_ms = 100
let tap = Switch_presses.press ~hold_ms:tap_ms ~cooldown_ms:tap_ms
let popup m = if Close_game_popup.shown m then Some () else None

let lit_home m =
  match Home.read m with
  | Home _ when not (Close_game_popup.shown m) -> Some ()
  | _ -> None

(* The popup's highlighted button closes the game: nothing else is pressed
   until HOME has shown without the popup for a while. *)
let leave_popup () =
  tap Wire.B;
  match wait_for ~timeout_ms:popup_wait_ms (held home_held_ms lit_home) with
  | Some () -> Ok true
  | None -> Error "HOME's \"Close software?\" popup did not go away after B"

(* X on an open game's tile asks to close it; on a closed game's it does
   nothing. Pressed once more in case the first was lost. *)
let rec popup_shows tries =
  tap Wire.X;
  match wait_for ~timeout_ms:popup_wait_ms popup with
  | Some () -> leave_popup ()
  | None -> if tries > 1 then popup_shows (tries - 1) else Ok false

let under_cursor () = popup_shows popup_tries
