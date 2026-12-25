(* Initial_screen checks on a scripted console B (Scripted_home), covering
   black/asleep screens, HOME (lit and dimmed), user select, in-game screens,
   and missing frames across all three expectations (read-only, resume, and
   HOME-allowed). *)

open Matchers
open Switch
module S = Scripted_home

let console () =
 fun t b screen ->
  let show after s = S.show t ~after s in
  match (b, screen) with
  | Wire.Home, S.Game -> show 800 S.Home_fire_red_last
  | Wire.Home, S.Software_options -> show 800 S.Home_fire_red_last
  | Wire.Home, S.Intro -> show 800 S.Home_bdsp_last
  | _, S.Home_dimmed -> show 300 S.Home_fire_red_last
  | Wire.Right, S.Home_bdsp_last -> show 200 S.Home_on_fire_red
  | Wire.X, S.Home_fire_red_last -> show 300 S.Close_popup
  | Wire.B, S.Close_popup -> show 300 S.Home_fire_red_last
  | Wire.A, S.Home_fire_red_last -> show 800 S.Game
  | Wire.A, S.Home_on_fire_red -> show 800 S.User_select
  | Wire.A, S.User_select ->
      show 300 S.Black;
      show 4000 S.Intro
  | _ -> ()

let log = ignore

let check_screen expectation start () =
  S.play ~start (console ()) (fun () ->
      match
        Initial_screen.check ~log ~picture:Fire_red.nso_gba_picture expectation
      with
      | Ok () -> "ok"
      | Error e -> "error: " ^ e)

(* After [black_ms] of black, [fade] shows for 200 ms if given, then [lit]. *)
let check_after_black ?fade ?(lit = S.Game) ~black_ms expectation () =
  let t = S.create ~start:S.Black (console ()) in
  Option.iter (S.show t ~after:black_ms) fade;
  S.show t ~after:(black_ms + if fade = None then 0 else 200) lit;
  let outcome =
    S.run t (fun () ->
        match
          Initial_screen.check ~log ~picture:Fire_red.nso_gba_picture
            expectation
        with
        | Ok () -> "ok"
        | Error e -> "error: " ^ e)
  in
  outcome ^ "; " ^ S.presses_text t

(* A fake effect handler that never delivers a frame: Await always times out. *)
let check_no_frame expectation () =
  let open Effect.Deep in
  let body () =
    match
      Initial_screen.check ~log ~picture:Fire_red.nso_gba_picture expectation
    with
    | Ok () -> "ok"
    | Error e -> "error: " ^ e
  in
  try_with body ()
    {
      effc =
        (fun (type a) (eff : a Effect.t) ->
          let answer (v : unit -> a) =
            Some (fun (k : (a, _) continuation) -> continue k (v ()))
          in
          match eff with
          | Effects.Await _ -> answer (fun () -> Effects.Timeout)
          | Effects.Subscribe probes ->
              answer (fun () ->
                  List.map (fun (p : Wire.probe_spec) -> p.id) probes)
          | Effects.Unsubscribe ids -> answer (fun () -> ids)
          | _ -> None);
    }

let read_only = Initial_screen.In_game_read_only
let resume_fr = Initial_screen.In_game_or_resume (Some Fire_red.tile)
let resume_none = Initial_screen.In_game_or_resume None
let allow_home = Initial_screen.In_game_or_home
let case name input expectation : Table_test.case = { name; input; expectation }

let test_chained_skips _ =
  let logged = ref [] in
  let chained_res =
    Initial_screen.check_unless_chained ~already_at_start:true
      ~log:(fun s -> logged := s :: !logged)
      ~picture:Fire_red.nso_gba_picture read_only
  in
  assert_that chained_res is_ok;
  assert_that !logged (size_is 1)

let test_cold_checks _ =
  let cold_res = ref (Ok ()) in
  let _ =
    S.play ~start:S.Black (console ()) (fun () ->
        cold_res :=
          Initial_screen.check_unless_chained ~already_at_start:false ~log
            ~picture:Fire_red.nso_gba_picture read_only;
        "")
  in
  assert_that !cold_res is_error

let () =
  Table_test.run "initial_screen"
    [
      case "read-only: in game passes with no presses"
        (check_screen read_only S.Game)
        "ok; no press; ends on game";
      case "read-only: black / asleep fails with no presses"
        (check_screen read_only S.Black)
        "error: console appears asleep or capture shows a black screen; no \
         press; ends on black";
      case "read-only: a black cut of the game's intro is waited out"
        (check_after_black ~black_ms:1000 read_only)
        "ok; no press";
      case "resume: after a black cut the game is still checked via HOME"
        (check_after_black ~black_ms:1000 resume_fr)
        "ok; Home, X, B, A";
      case "read-only: a fade that reads as a game is not the game"
        (check_after_black ~fade:S.Game ~lit:S.Home_fire_red_last ~black_ms:1000
           read_only)
        "error: console is on the Switch HOME menu (expected the game; open \
         the game or run 'gamepilot console resume' first); no press";
      case "read-only: black for longer than a cut still fails"
        (check_after_black ~black_ms:20_000 read_only)
        "error: console appears asleep or capture shows a black screen; no \
         press";
      case "read-only: HOME fails fast with no presses"
        (check_screen read_only S.Home_fire_red_last)
        "error: console is on the Switch HOME menu (expected the game; open \
         the game or run 'gamepilot console resume' first); no press; ends on \
         HOME (FireRed last)";
      case "read-only: dimmed HOME fails fast with no presses"
        (check_screen read_only S.Home_dimmed)
        "error: console is on the dimmed Switch HOME menu (expected the game; \
         wake the console and open the game first); no press; ends on HOME \
         (dimmed)";
      case "read-only: user select fails fast with no presses"
        (check_screen read_only S.User_select)
        "error: console is on the Switch user select screen (expected the \
         game; select a user to open the game first); no press; ends on user \
         select";
      case "read-only: the card's no-signal bars fail fast with no presses"
        (check_screen read_only S.No_signal)
        ("error: " ^ No_signal.message
       ^ "; no press; ends on the no-signal bars");
      case
        "resume: the card's no-signal bars fail fast, not taken for another \
         game (issue #417)"
        (check_screen resume_fr S.No_signal)
        ("error: " ^ No_signal.message
       ^ "; no press; ends on the no-signal bars");
      case "read-only: no frame fails fast" (check_no_frame read_only)
        "error: no frame received from the capture card";
      case "resume: in game verifies via HOME and resumes FireRed"
        (check_screen resume_fr S.Game)
        "ok; Home, X, B, A; ends on game";
      case "resume: wrong app/game presses HOME and launches FireRed"
        (check_screen resume_fr S.Intro)
        "ok; Home, Right, X, X, A, A; ends on intro";
      case
        "resume: a software's options page is left by HOME before anything else"
        (check_screen resume_fr S.Software_options)
        "ok; Home, X, B, A; ends on game";
      case "resume: black / asleep fails with no presses"
        (check_screen resume_fr S.Black)
        "error: console appears asleep or capture shows a black screen; no \
         press; ends on black";
      case "resume: suspended FireRed on HOME resumes it"
        (check_screen resume_fr S.Home_fire_red_last)
        "ok; X, B, A; ends on game";
      case "resume: dimmed HOME wakes and resumes FireRed"
        (check_screen resume_fr S.Home_dimmed)
        "ok; B, X, B, A; ends on game";
      case "resume: closed FireRed on HOME moves cursor and launches it"
        (check_screen resume_fr S.Home_bdsp_last)
        "ok; Right, X, X, A, A; ends on intro";
      case "resume: user select presses A and launches"
        (check_screen resume_fr S.User_select)
        "ok; A; ends on intro";
      case "resume without tile: HOME fails fast with no presses"
        (check_screen resume_none S.Home_fire_red_last)
        "error: console is on the Switch HOME menu (expected the game; open \
         the game or run 'gamepilot console resume' first); no press; ends on \
         HOME (FireRed last)";
      case "allow-home: in game passes with no presses"
        (check_screen allow_home S.Game)
        "ok; no press; ends on game";
      case "allow-home: HOME passes with no presses"
        (check_screen allow_home S.Home_fire_red_last)
        "ok; no press; ends on HOME (FireRed last)";
      case "allow-home: dimmed HOME passes with no presses"
        (check_screen allow_home S.Home_dimmed)
        "ok; no press; ends on HOME (dimmed)";
      case "allow-home: black / asleep still fails"
        (check_screen allow_home S.Black)
        "error: console appears asleep or capture shows a black screen; no \
         press; ends on black";
      case "allow-home: no frame still fails fast"
        (check_no_frame allow_home)
        "error: no frame received from the capture card";
    ];
  (* Typed tests for Initial_screen.check_unless_chained. *)
  OUnit2.run_test_tt_main
    OUnit2.(
      "initial_screen check_unless_chained"
      >::: [
             "already_at_start=true skips without effect handler"
             >:: test_chained_skips;
             "already_at_start=false runs check and fails on black"
             >:: test_cold_checks;
           ])
