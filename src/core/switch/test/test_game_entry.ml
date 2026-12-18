(* Closing FireRed and starting it from a HOME tile (Game_entry, the fork's
   NintendoSwitch_GameEntry steps), on a scripted console B (Scripted_home)
   whose screens are captures. *)

open Switch
module S = Scripted_home

(* X on a running FireRed's tile opens the close popup (later X there do
   nothing), A on it closes FireRed: HOME, BDSP played last. With FireRed
   closed, X does nothing. Right from BDSP's tile goes to FireRed's; A there
   opens the user select, A there boots it: black, then the intro. *)
let console ?(running = true) () =
  let running = ref running in
  fun t b screen ->
    let show after s = S.show t ~after s in
    match (b, screen) with
    | Wire.X, S.Home_fire_red_last when !running -> show 300 S.Close_popup
    | Wire.A, S.Close_popup ->
        running := false;
        show 1000 S.Home_bdsp_last
    | Wire.Right, S.Home_bdsp_last -> show 200 S.Home_on_fire_red
    | Wire.A, S.Home_on_fire_red -> show 800 S.User_select
    | Wire.A, S.User_select ->
        show 300 S.Black;
        show 4000 S.Intro
    | _ -> ()

(* A popup A never closes: it shows again. *)
let popup_stays t b screen =
  match (b, screen) with
  | Wire.X, S.Home_fire_red_last -> S.show t ~after:300 S.Close_popup
  | Wire.A, S.Close_popup -> S.show t ~after:100 S.Close_popup
  | _ -> ()

(* A user select A never gets past: it shows again. *)
let user_select_stays t b screen =
  match (b, screen) with
  | Wire.A, (S.Home_on_fire_red | S.User_select) ->
      S.show t ~after:300 S.User_select
  | _ -> ()

(* The user select's A starts the online license check; [after] it, its
   result shows (none: it never clears). An A on a dialog presses its
   highlighted button: Cancel or Close, back to HOME. *)
let license_check after t b screen =
  match (b, screen) with
  | Wire.A, S.Home_on_fire_red -> S.show t ~after:800 S.User_select
  | Wire.A, S.User_select -> (
      S.show t ~after:300 S.Online_check;
      match after with
      | Some (ms, s) -> S.show t ~after:(300 + ms) s
      | None -> ())
  | Wire.A, (S.Online_check | S.System_error) ->
      S.show t ~after:100 S.Home_on_fire_red
  | _ -> ()

let picture = Fire_red.nso_gba_picture

let run start react body () =
  S.play ~presses:S.presses_counted ~start react (fun () ->
      match body () with Ok () -> "ok" | Error e -> "error: " ^ e)

let close () = Game_entry.close_game ~log:ignore ~picture Fire_red.tile

let start ~game_slot () =
  Game_entry.start_game ~log:ignore ~picture ~game_slot ~user_slot:0
    Fire_red.tile

let case name input expectation : Table_test.case = { name; input; expectation }

let () =
  Table_test.run "game_entry"
    [
      case "close: X opens the popup, A closes FireRed, HOME"
        (run S.Home_fire_red_last (console ()) close)
        "ok; X x13, A; ends on HOME (BDSP last)";
      case
        "close: already closed, X twice finds no popup (Down x3 and HOME \
         between)"
        (run S.Home_bdsp_last (console ~running:false ()) close)
        "ok; X x13, Down x3, Home x2, X x13; ends on HOME (BDSP last)";
      case "close: never HOME, an error after its rounds"
        (run S.Game (fun _ _ _ -> ()) close)
        "error: Unable to find Switch Home; Home x10; ends on game";
      case
        "close: a popup that never closes, an error after 20 rounds (HOME, \
         then 19 A)"
        (run S.Home_fire_red_last popup_stays close)
        "error: the game did not close in 20 rounds; X x13, A x19; ends on the \
         close popup";
      case "start: a user select A never gets past, an error after 10 rounds"
        (run S.Home_on_fire_red user_select_stays (start ~game_slot:0))
        "error: Failed to start game.; B x4, A x11; ends on user select";
      case
        "start: B until HOME, HOME and Right to tile 2, A, A on the user \
         select, until its black"
        (run S.Home_bdsp_last (console ()) (start ~game_slot:2))
        "ok; B x4, Home, Right, A x2; ends on black";
      case "start: tile 0 starts the cursor's tile"
        (run S.Home_on_fire_red (console ()) (start ~game_slot:0))
        "ok; B x4, A x2; ends on black";
      case
        "start: the online check for 5 s, no A on it (HOME reads behind it), \
         then the black"
        (run S.Home_on_fire_red
           (license_check (Some (5000, S.Black)))
           (start ~game_slot:0))
        "ok; B x4, A x2; ends on black";
      case "start: a system error after the online check, an error, no A on it"
        (run S.Home_on_fire_red
           (license_check (Some (3000, S.System_error)))
           (start ~game_slot:0))
        "error: A system error (server communication) is shown over HOME.; B \
         x4, A x2; ends on the system error";
      case "start: an online check that never clears, an error after 90 checks"
        (run S.Home_on_fire_red (license_check None) (start ~game_slot:0))
        "error: The online license check did not clear.; B x4, A x2; ends on \
         the online check";
    ]
