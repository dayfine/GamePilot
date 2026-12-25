(* A Switch run that holds a shiny no save covers yet, and what can still fail
   from there on: the daemon lost right after the catch or during the save after
   the pass, and that save failing. Whatever happens the run fails repeating, so
   no attempt follows it, and names the shiny. The save is the real one on the
   scripted screen. *)

open OUnit2
open Matchers
open Frlg_series
open Frlg_overworld_fixtures
module S = Scripted_screen
module Unsaved_shiny = Frlg_actions.Unsaved_shiny
module Console_runs = Checkpoints_series.Console_runs

let picture : Wire.box =
  { x = 0.09375; y = 0.00462963; w = 0.8125; h = 0.962963 }

let any_tile : Switch.Home_screen.tile_color =
  { min = (0, 0, 0); max = (0, 0, 0) }

let passed =
  (Live_checkpoint.Passed { goal = None; at = None }, Console_runs.Passed)

(* START opens the menu, SAVE and YES are taken, then [after] shows. *)
let answering_save ~after screen (p : S.press) =
  let show d s = S.show screen ~at_ms:(p.at_ms + d) s in
  match (p.buttons, S.screen_at screen p.at_ms) with
  | [ Wire.Start ], _ -> show 100 (S.Start_menu 4)
  | [ Wire.B ], S.Start_menu _ -> show 100 S.Overworld
  | [ Wire.A ], S.Start_menu _ -> show 100 S.Question
  | [ Wire.A ], S.Question ->
      show 100 S.Dialog;
      show 2000 after
  | _ -> ()

let sends button =
  List.exists (function
    | Wire.Press { buttons; _ } -> List.mem button buttons
    | _ -> false)

(* The daemon's answers to [body]: [failure] in place of the one to each press
   of START, the save's first. *)
let failing_at_start failure body =
  let effc (type a) (eff : a Effect.t) :
      ((a, _) Effect.Deep.continuation -> _) option =
    match (eff, failure) with
    | Effects.Submit commands, Some e when sends Wire.Start commands ->
        Some (fun k -> Effect.Deep.discontinue k e)
    | Effects.Save_frame _, _ -> Some (fun k -> Effect.Deep.continue k 0)
    | _ -> None
  in
  Effect.Deep.try_with body () { effc }

type ended = { ending : string; lines : string list; homes : int }

let describe held = function
  | Live_checkpoint.Passed _ ->
      "passed"
      ^ if Unsaved_shiny.held held = None then ", saved" else ", not saved"
  | Failed { at; reason; repeats } ->
      Printf.sprintf "%s: %s%s" at reason (if repeats then " (repeats)" else "")

(* The run [body] ends, in its session, and the steps after it. [shiny]: the
   run caught one. *)
let ended ?(shiny = true) ?(after = S.Overworld) ?failure
    ?(save_after_pass = true) body =
  let lines = ref [] and held = Unsaved_shiny.create () in
  let log line = lines := line :: !lines in
  let guarded : Guarded_run.t =
    {
      log;
      held;
      reset_mode = Switch { picture; tile = any_tile };
    }
  in
  let screen = S.create ~react:(answering_save ~after) () in
  let run () =
    if shiny then Unsaved_shiny.hold held "slowpoke";
    body ()
  in
  let session () =
    Guarded_run.when_lost guarded (fun () ->
        Guarded_run.on_switch guarded ~picture ~save_failure:ignore
          ~next_frame:None ~save_after_pass run)
  in
  let outcome =
    S.run screen (fun () ->
        failing_at_start failure (fun () ->
            Live_run.Daemon_run.in_session
              ~failed:(Guarded_run.session_failed held)
              ~dir:(Filename.get_temp_dir_name ())
              session))
  in
  let is_home (p : S.press) = List.mem Wire.Home p.buttons in
  {
    ending = describe held outcome;
    lines = List.rev !lines;
    homes = List.length (List.filter is_home screen.presses);
  }

let lost = Effects.Disconnected "eof"
let refused = Effects.Rpc_error { code = -32000; message = "refused"; data = None }
let pass () = passed

let kept at =
  at
  ^ ": needs_takeover: slowpoke is a shiny not saved yet, and the run failed \
     (repeats)"

let logs text { lines; _ } =
  let holds line =
    try ignore (Str.search_forward (Str.regexp_string text) line 0 : int); true
    with Not_found -> false
  in
  assert_bool (text ^ " in:\n" ^ String.concat "\n" lines)
    (List.exists holds lines)

let ends expected { ending; _ } =
  assert_that ending (equal_to ~printer:Fun.id expected)

let homes n { homes; _ } = assert_that homes (equal_to ~printer:string_of_int n)

let case name actual checks =
  name >:: fun _ ->
  let ended = actual () in
  List.iter (fun check -> check ended) checks

let tests =
  [
    case "the daemon lost after the catch"
      (fun () -> ended (fun () -> raise lost))
      [
        ends (kept "session");
        logs "disconnected: eof";
        logs "SHINY NEEDS A PERSON: slowpoke";
        homes 1;
      ];
    case "the daemon lost during the save after a pass"
      (fun () -> ended ~failure:lost pass)
      [
        ends (kept "session"); logs "SHINY NEEDS A PERSON: slowpoke"; homes 1;
      ];
    case "the save after a pass fails"
      (fun () -> ended ~after:(S.Start_menu 4) pass)
      [
        ends (kept "save");
        logs "the in-game save failed";
        logs "SHINY NEEDS A PERSON: slowpoke";
      ];
    case "the save after a pass is cut off by an error"
      (fun () -> ended ~failure:refused pass)
      [ ends (kept "raised"); logs "SHINY NEEDS A PERSON: slowpoke" ];
    case "a Stop with the shiny unsaved"
      (fun () -> ended (fun () -> raise (Effects.Stop_requested "stopped")))
      [
        ends "console steps: stopped (repeats)";
        logs "UNSAVED SHINY: slowpoke";
        homes 0;
      ];
    case "a pass that is not saved"
      (fun () -> ended ~save_after_pass:false pass)
      [ ends "passed, not saved"; logs "UNSAVED SHINY: slowpoke"; homes 0 ];
    case "a pass and its save"
      (fun () -> ended pass)
      [ ends "passed, saved"; homes 0 ];
    case "no shiny: a lost daemon may be tried again"
      (fun () -> ended ~shiny:false (fun () -> raise lost))
      [ ends "session: disconnected: eof"; homes 0 ];
    case "no shiny: a save that fails stays what it was"
      (fun () -> ended ~shiny:false ~after:(S.Start_menu 4) pass)
      [ logs "save in the game"; homes 0 ];
  ]

let () = run_test_tt_main ("guarded_run" >::: tests)
