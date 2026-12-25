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

(* The popup shows 1.4 s after the first X, past the mash, and HOME cancels it
   (console B, 2026-12-21): a HOME press before it shows loses it. *)
let late_popup () =
  let asked = ref false and running = ref true in
  fun t b screen ->
    match (b, screen) with
    | Wire.X, S.Home_fire_red_last when not !asked ->
        asked := true;
        S.show t ~after:1400 S.Close_popup
    | Wire.Home, (S.Home_fire_red_last | S.Close_popup) when !running ->
        asked := false;
        S.show t ~after:1400 S.Home_fire_red_last
    | Wire.A, S.Close_popup ->
        running := false;
        S.show t ~after:1000 S.Home_bdsp_last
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

(* The user select's A starts the online license check; each launch's check
   ends as [outcomes] say in turn, the last repeated ([None]: it never clears;
   [Some (ms, s)]: [s] after [ms]). An A on a dialog presses its highlighted
   button, Cancel or Close: back to HOME. [a_on] gets every A's screen. *)
let license_check ?(a_on = ref []) outcomes =
  let next = ref outcomes in
  let outcome () =
    match !next with
    | [] -> None
    | [ o ] -> o
    | o :: rest ->
        next := rest;
        o
  in
  fun t b screen ->
    if b = Wire.A then a_on := S.screen_name screen :: !a_on;
    match (b, screen) with
    | Wire.A, S.Home_on_fire_red -> S.show t ~after:800 S.User_select
    | Wire.A, S.User_select -> (
        S.show t ~after:300 S.Online_check;
        match outcome () with
        | Some (ms, s) -> S.show t ~after:(300 + ms) s
        | None -> ())
    | Wire.A, (S.Online_check | S.System_error) ->
        S.show t ~after:100 S.Home_on_fire_red
    | _ -> ()

(* Another game is open: A on FireRed's tile asks to close it. *)
let other_game_open t b screen =
  match (b, screen) with
  | Wire.A, S.Home_on_fire_red -> S.show t ~after:300 S.Close_question
  | _ -> ()

let picture = Fire_red.nso_gba_picture

let run start react body () =
  S.play ~presses:S.presses_counted ~start react (fun () ->
      match body () with Ok () -> "ok" | Error e -> "error: " ^ e)

let close () = Game_entry.close_game ~log:ignore ~picture Fire_red.tile

let start ~game_slot () =
  Game_entry.start_game ~log:ignore ~picture ~game_slot ~user_slot:0
    Fire_red.tile

(* Each screen's A presses, counted, in the order first pressed. *)
let counted screens =
  let firsts =
    List.fold_left
      (fun acc s -> if List.mem s acc then acc else acc @ [ s ])
      [] screens
  in
  String.concat ", "
    (List.map
       (fun s ->
         Printf.sprintf "%s x%d" s (List.length (List.filter (( = ) s) screens)))
       firsts)

(* A start whose launches end as [outcomes] say: the run, every A's screen
   and the retries logged. *)
let start_retrying outcomes () =
  let a_on = ref [] and retries = ref [] in
  let log line =
    if String.starts_with ~prefix:"Server error" line then
      retries := line :: !retries
  in
  let played =
    run S.Home_on_fire_red
      (license_check ~a_on outcomes)
      (fun () ->
        Game_entry.start_game ~log ~picture ~game_slot:0 ~user_slot:0
          Fire_red.tile)
      ()
  in
  String.concat "; "
    ([ played; "A on " ^ counted (List.rev !a_on) ] @ List.rev !retries)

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
      case "close: a popup slower than the X mash is waited for"
        (run S.Home_fire_red_last (late_popup ()) close)
        "ok; X x13, A; ends on HOME (BDSP last)";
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
      case "start: HOME asks to close another game, an error and no press on it"
        (run S.Home_on_fire_red other_game_open (start ~game_slot:0))
        ("error: " ^ After_launch_press.close_question
       ^ "; B x4, A; ends on the close question");
      case
        "start: the online check for 5 s, no A on it (HOME reads behind it), \
         then the black"
        (run S.Home_on_fire_red
           (license_check [ Some (5000, S.Black) ])
           (start ~game_slot:0))
        "ok; B x4, A x2; ends on black";
      case
        "start: a server error after the online check twice, A on its Close \
         and a relaunch from HOME each time, the game on retry 2"
        (start_retrying
           [
             Some (3000, S.System_error);
             Some (3000, S.System_error);
             Some (3000, S.Black);
           ])
        "ok; B x4, A x8; ends on black; A on HOME (cursor on FireRed) x3, user \
         select x3, the system error x2; Server error shown over HOME; retry \
         1/4.; Server error shown over HOME; retry 2/4.";
      case
        "start: a server error on every launch, an error after 4 retries, no A \
         on the last"
        (start_retrying [ Some (3000, S.System_error) ])
        "error: A system error (server communication) is shown over HOME.; B \
         x4, A x14; ends on the system error; A on HOME (cursor on FireRed) \
         x5, user select x5, the system error x4; Server error shown over \
         HOME; retry 1/4.; Server error shown over HOME; retry 2/4.; Server \
         error shown over HOME; retry 3/4.; Server error shown over HOME; \
         retry 4/4.";
      case "start: an online check that never clears, an error after 90 checks"
        (run S.Home_on_fire_red (license_check [ None ]) (start ~game_slot:0))
        "error: The online license check did not clear.; B x4, A x2; ends on \
         the online check";
    ]
