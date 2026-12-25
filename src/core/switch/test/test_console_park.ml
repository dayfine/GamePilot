(* Parking on HOME and resuming the game, on a scripted console B
   (Scripted_home) whose screens are captures read by Home_screen. *)

open Switch
module S = Scripted_home

(* HOME zooms out of the game; A on FireRed's tile resumes it when it was
   played last (it still runs), or opens the user select when it was not; A
   there boots it: black, then the intro (the card's no-signal bars when
   [signal_lost]). X on it while it runs asks to close it, B leaves that. Any
   press wakes a dimmed HOME, and does nothing else. [home_ignored] HOME presses
   do nothing. [after_a]: what A on the closed game's tile shows instead of the
   user select. *)
let console ?(home_ignored = 0) ?(a_ignored = false) ?(closed = false)
    ?(signal_lost = false) ?after_a () =
  let homes = ref 0 in
  fun t b screen ->
    let show after s = S.show t ~after s in
    match (b, screen) with
    | Wire.Home, S.Game ->
        incr homes;
        if !homes > home_ignored then show 600 S.Home_fire_red_last
    | Wire.B, S.User_select -> show 300 S.Home_bdsp_last
    | _, S.Home_dimmed -> show 300 S.Home_fire_red_last
    | Wire.Right, S.Home_bdsp_last -> show 200 S.Home_on_fire_red
    | Wire.X, S.Home_fire_red_last when not closed -> show 300 S.Close_popup
    | Wire.B, S.Close_popup -> show 300 S.Home_fire_red_last
    | Wire.A, S.Home_fire_red_last when closed && Option.is_some after_a ->
        show 800 (Option.get after_a)
    | Wire.A, S.Home_fire_red_last when closed ->
        (* HOME's zoom passes a frame that is neither HOME nor black. *)
        show 300 S.Game;
        show 1200 S.User_select
    | Wire.A, S.Home_fire_red_last when not a_ignored -> show 800 S.Game
    | Wire.A, (S.Home_on_fire_red | S.Home_scrolled_on_fire_red) ->
        show 800 S.User_select
    | Wire.A, S.User_select ->
        show 300 S.Black;
        show 4000 (if signal_lost then S.No_signal else S.Intro)
    | _ -> ()

(* A scrolled row: the [n]th Left (or Right) brings FireRed into view with the
   cursor on it, the ones before show other tiles; with [None], that way is
   the row's end and the press does nothing. Other presses as [console]. *)
let scrolled ?left_to_fire_red ?right_to_fire_red () =
  let base = console () and lefts = ref 0 and rights = ref 0 in
  fun t b screen ->
    let step count far on n =
      incr count;
      S.show t ~after:200 (if !count >= n then on else far)
    in
    match b with
    | Wire.Left ->
        Option.iter
          (step lefts S.Home_row_start S.Home_scrolled_on_fire_red)
          left_to_fire_red
    | Wire.Right ->
        Option.iter
          (step rights S.Home_scrolled_fire_red_out S.Home_on_fire_red)
          right_to_fire_red
    | _ -> base t b screen

let times n b = List.init n (fun _ -> b)
let log = ignore
let run start react body = S.play ~start react body

let park start react () =
  run start react (fun () ->
      match
        Console_park.park ~log ~picture:Fire_red.nso_gba_picture Fire_red.tile
      with
      | Ok () -> "ok"
      | Error e -> "error: " ^ e)

let resume start react () =
  run start react (fun () ->
      match
        Console_park.resume ~log ~picture:Fire_red.nso_gba_picture Fire_red.tile
      with
      | Ok r -> "ok, " ^ Console_park.resumed_to_string r
      | Error e -> "error: " ^ e)

let resume_on_cursor start react () =
  run start react (fun () ->
      match
        Console_park.resume_on_cursor ~log ~picture:Fire_red.nso_gba_picture
          Fire_red.tile
      with
      | Ok r -> "ok, " ^ Console_park.resumed_to_string r
      | Error e -> "error: " ^ e)

let case name input expectation : Table_test.case = { name; input; expectation }
let no_game = "the game did not show after A on HOME"

(* A on a closed game's tile brings up [screen]: an error, no press on it. *)
let not_the_game name screen error =
  case name
    (resume S.Home_fire_red_last (console ~closed:true ~after_a:screen ()))
    (Printf.sprintf "error: %s; X, X, A; ends on %s" error
       (S.screen_name screen))

let () =
  Table_test.run "console_park"
    [
      case "park: HOME from the game"
        (park S.Game (console ()))
        "ok; Home; ends on HOME (FireRed last)";
      case "park: a HOME press not taken is pressed again"
        (park S.Game (console ~home_ignored:1 ()))
        "ok; Home, Home; ends on HOME (FireRed last)";
      case "park: already on HOME, nothing (HOME there would resume)"
        (park S.Home_bdsp_last (console ()))
        "ok; no press; ends on HOME (BDSP last)";
      case "park: HOME dimmed, nothing"
        (park S.Home_dimmed (console ()))
        "ok; no press; ends on HOME (dimmed)";
      case "park: the user select, B back to HOME"
        (park S.User_select (console ()))
        "ok; B; ends on HOME (BDSP last)";
      case "resume on the cursor: A on its tile resumes the game"
        (resume_on_cursor S.Home_fire_red_last (console ()))
        "ok, resumed the suspended game; A; ends on game";
      case
        "resume on the cursor: no Right to the tile its colour finds, A where \
         the cursor is"
        (resume_on_cursor S.Home_bdsp_last (console ()))
        "error: the game did not show after A on HOME; A; ends on HOME (BDSP \
         last)";
      case "resume on the cursor: already in the game, nothing"
        (resume_on_cursor S.Game (console ()))
        "ok, already in the game; no press; ends on game";
      case "resume: FireRed suspended, A resumes it"
        (resume S.Home_fire_red_last (console ()))
        "ok, resumed the suspended game; X, B, A; ends on game";
      case
        "resume: FireRed closed (BDSP last), Right to its tile, A, A on the \
         user select, black, the intro"
        (resume S.Home_bdsp_last (console ()))
        "ok, launched the game; Right, X, X, A, A; ends on intro";
      case
        "resume: FireRed closed on its tile, a passing frame before the user \
         select is not the game (console B, 2026-11-24)"
        (resume S.Home_fire_red_last (console ~closed:true ()))
        "ok, launched the game; X, X, A, A; ends on intro";
      case "resume: the cursor already on FireRed's tile, no Right"
        (resume S.Home_on_fire_red (console ()))
        "ok, launched the game; X, X, A, A; ends on intro";
      case "resume: HOME dimmed, B wakes it, A resumes FireRed"
        (resume S.Home_dimmed (console ()))
        "ok, resumed the suspended game; B, X, B, A; ends on game";
      case "resume: HOME scrolled, the cursor on FireRed, A at once"
        (resume S.Home_scrolled_on_fire_red (scrolled ()))
        "ok, launched the game; X, X, A, A; ends on intro";
      case
        "resume: FireRed out of view to the left, Left until it shows with the \
         cursor on it (console B, 2026-11-25)"
        (resume S.Home_scrolled_fire_red_out (scrolled ~left_to_fire_red:3 ()))
        "ok, launched the game; Left, Left, Left, X, X, A, A; ends on intro";
      case
        "resume: FireRed out of view to the right, 12 Left at the row's start, \
         then Right until it shows"
        (resume S.Home_row_start (scrolled ~right_to_fire_red:2 ()))
        (Printf.sprintf
           "ok, launched the game; %s, Right, Right, X, X, A, A; ends on intro"
           (String.concat ", " (times 12 "Left")));
      case "resume: no tile shows FireRed, 12 Left and 12 Right, then an error"
        (resume S.Home_scrolled_fire_red_out (scrolled ()))
        (Printf.sprintf
           "error: no tile on HOME shows the game, after 12 Left and 12 Right; \
            %s, %s; ends on HOME (scrolled, FireRed out of view)"
           (String.concat ", " (times 12 "Left"))
           (String.concat ", " (times 12 "Right")));
      case "resume: the cursor on the buttons below the row, nothing pressed"
        (resume S.Home_on_buttons (scrolled ()))
        "error: the cursor is on no tile of HOME's row (on the buttons \
         below?); no press; ends on HOME (cursor on the buttons)";
      case "resume: already in the game, nothing"
        (resume S.Game (console ()))
        "ok, already in the game; no press; ends on game";
      case "park: the card's no-signal bars, nothing pressed (issue #417)"
        (park S.No_signal (console ()))
        ("error: " ^ No_signal.message
       ^ "; no press; ends on the no-signal bars");
      case
        "resume: the card's no-signal bars are not the game, nothing pressed \
         (console A, 2026-11-29)"
        (resume S.No_signal (console ()))
        ("error: " ^ No_signal.message
       ^ "; no press; ends on the no-signal bars");
      case "resume: a launch that ends on the no-signal bars is not the game"
        (resume S.Home_on_fire_red (console ~signal_lost:true ()))
        "error: the game did not show after A on HOME; X, X, A, A; ends on the \
         no-signal bars";
      case "resume: A on HOME shows nothing"
        (resume S.Home_fire_red_last (console ~a_ignored:true ()))
        "error: the game did not show after A on HOME; X, B, A; ends on HOME \
         (FireRed last)";
      not_the_game
        "resume: another game open, HOME asks to close it: no press (console \
         A, 2026-12-25)"
        S.Close_question After_launch_press.close_question;
      not_the_game "resume: a server error after A, no press" S.System_error
        After_launch_press.system_error;
      not_the_game "resume: the software's options are not the game, no press"
        S.Software_options no_game;
      not_the_game "resume: the eShop loading is not the game, no press"
        S.Shop_loading no_game;
      not_the_game "resume: the eShop's page is not the game, no press"
        S.Shop_page no_game;
      not_the_game "resume: the eShop asking to close, no press"
        S.Shop_close_question no_game;
      case "resume on the cursor: HOME asks to close another game, no press"
        (resume_on_cursor S.Home_fire_red_last
           (console ~closed:true ~after_a:S.Close_question ()))
        ("error: " ^ After_launch_press.close_question
       ^ "; A; ends on the close question");
    ];
  let close_console ?(running = true) ?(popup_stuck = false) () =
    let running = ref running in
    fun t b screen ->
      let show after s = S.show t ~after s in
      match (b, screen) with
      | Wire.Home, S.Game -> show 600 S.Home_fire_red_last
      | Wire.X, S.Home_fire_red_last when !running -> show 300 S.Close_popup
      | Wire.A, S.Close_popup when popup_stuck -> show 100 S.Close_popup
      | Wire.A, S.Close_popup ->
          running := false;
          show 1000 S.Home_bdsp_last
      | _ -> ()
  in
  let check_park_and_close name ~start ~react ~expected_result ~expected_screen
      =
    let t = S.create ~start react in
    let res =
      S.run t (fun () ->
          Console_park.park_and_close ~log ~picture:Fire_red.nso_gba_picture ())
    in
    let final_screen = S.screen_at t t.clock_ms in
    let actual = (res, final_screen) in
    let expected = (expected_result, expected_screen) in
    Table_test.report name
      (if actual = expected then Ok ()
       else
         let show (r, s) =
           let rs = match r with Ok () -> "Ok ()" | Error e -> "Error " ^ e in
           Printf.sprintf "(%s, %s)" rs (S.screen_name s)
         in
         Error
           (Printf.sprintf "expected %s, got %s" (show expected) (show actual)))
  in
  check_park_and_close "park_and_close: from game, parks to HOME and closes"
    ~start:S.Game ~react:(close_console ()) ~expected_result:(Ok ())
    ~expected_screen:S.Home_bdsp_last;
  check_park_and_close "park_and_close: already on HOME with running game"
    ~start:S.Home_fire_red_last ~react:(close_console ())
    ~expected_result:(Ok ()) ~expected_screen:S.Home_bdsp_last;
  check_park_and_close "park_and_close: already on HOME with game closed"
    ~start:S.Home_bdsp_last
    ~react:(close_console ~running:false ())
    ~expected_result:(Ok ()) ~expected_screen:S.Home_bdsp_last;
  check_park_and_close "park_and_close: HOME never shows returns error"
    ~start:S.Game
    ~react:(fun _ _ _ -> ())
    ~expected_result:(Error "the HOME menu did not show")
    ~expected_screen:S.Game;
  check_park_and_close "park_and_close: stuck close popup returns error"
    ~start:S.Game
    ~react:(close_console ~popup_stuck:true ())
    ~expected_result:(Error "the game did not close in 20 rounds")
    ~expected_screen:S.Close_popup;
  Table_test.finish ()
