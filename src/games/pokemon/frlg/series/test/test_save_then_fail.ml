(* A run that saves in the game and then fails: on the Switch the console's
   last end is where that save stands, not the end of the pass before it
   (console B, 2026-12-22: 117-exeggcute saved in the Safari gate, missed, and
   115-rhyhorn started from Vermilion's pier on paper). The plan runs through
   Checkpoint_run on a scripted screen that answers the real save; the event
   after the save always fails. Each case in a states folder of its own. *)

open OUnit2
open Matchers
open Frlg_series
open Frlg_checkpoints
open Frlg_overworld_fixtures
module S = Scripted_screen
module Pose = Pokemon_engine.Pose
module Plan = Pokemon_engine.Plan

let console_id = Some "console-b"

let switch_on serial =
  Live_run.Daemon_process.Switch { serial; frames = Capture "0" }

let switch = switch_on (Some "/dev/cu.board-b")
let dry_run = switch_on None
let mgba = Live_run.Daemon_process.Mgba { port = 0 }

let vermilion : Pose.observed =
  { at_map = "VermilionCity"; at_tile = { x = 23; y = 32 }; faces = Some South }

let house : Pose.observed =
  {
    at_map = "PalletTown_PlayersHouse_1F";
    at_tile = { x = 4; y = 6 };
    faces = Some South;
  }

let at_house : Pose.t =
  Grid { map = house.at_map; tiles = [ house.at_tile ]; facing = house.faces }

let event ?way id kind : Plan.event =
  {
    id;
    kind;
    way;
    why = id;
    skip_if = [];
    declared_after = None;
    once_per_save = false;
    time_limit_s = None;
  }

let save_game = event ~way:"save_game" "save" (Named_action [])
let save_event = event "save" Save
let hunt = event ~way:"hunt" "hunt" (Named_action [])

let missed _ _ =
  Error (Pokemon_engine.Failure.cause ~repeats:true "no_luck" "8 attempts")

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

let options : Checkpoint_run.options =
  {
    state = None;
    party = Some (Frlg_actions.Party_roster.of_list []);
    center = None;
    grind_cap = None;
    gait = Walking;
    end_check_only = false;
    program_options = Run_options.none;
    default_frame_model = "switch";
    rng_reset_mode = Frlg_actions.Rng_reset.Mgba;
    console_id;
    open_stage = Fun.const (Error "no living dex");
    log = ignore;
  }

(* The last end after [events] ran from [start] and failed, Vermilion before. *)
let last_end_after ?(after = S.Overworld) ?(start = Some at_house) backend
    events =
  let states = Filename.temp_dir "save_then_fail_" "" in
  assert_that
    (Last_end.write ~states ~console_id (Some vermilion))
    (is_ok_and_holds (equal_to ()));
  let plan =
    Plan.make ~game:"frlg"
      ~checkpoint:{ checkpoint_id = "cp"; title = "cp"; start; events }
      ~execution:[] ()
  in
  let screen = S.create ~react:(answering_save ~after) () in
  let result =
    S.run screen (fun () ->
        Checkpoint_run.run
          ~actions:[ ("hunt", missed) ]
          ?on_saved:(Last_end.on_saved ~states ~console_id ~log:ignore backend)
          options Frlg_world.pallet plan)
  in
  assert_that result is_error;
  Last_end.load ~states ~console_id

(* How a run ends whose hunt caught a shiny, then [events]; [end_at] a tile the
   walks do not reach. *)
let ended_after_shiny ?(after = S.Overworld) ?end_at ?(caught = true) events =
  let unsaved_shiny = Frlg_actions.Unsaved_shiny.create () in
  let shiny _ _ =
    if caught then Frlg_actions.Unsaved_shiny.hold unsaved_shiny "slowpoke";
    Ok ()
  in
  let catch = event ~way:"catch" "catch" (Named_action []) in
  let plan =
    Plan.make ~game:"frlg"
      ~checkpoint:
        {
          checkpoint_id = "cp";
          title = "cp";
          start = Some at_house;
          events = catch :: events;
        }
      ~execution:[] ()
  in
  let screen = S.create ~react:(answering_save ~after) () in
  S.run screen (fun () ->
      Checkpoint_run.run
        ~actions:[ ("hunt", missed); ("catch", shiny) ]
        ~unsaved_shiny ?end_at options Frlg_world.pallet plan)
  |> function
  | Ok _ -> "passed"
  | Error f -> (
      f.event_id
      ^
      match f.reason with
      | Handler { code; _ } -> ": " ^ code
      | Not_at_end _ -> ": not at the end"
      | _ -> ": another reason")

let elsewhere : Pose.grid =
  { map = house.at_map; tiles = [ { x = 1; y = 1 } ]; facing = None }

let ends text = equal_to ~printer:Fun.id text

let is_at expected =
  is_ok_and_holds
    (is_some_and (equal_to ~printer:Pose.observed_to_string expected))

let case name actual matcher = name >:: fun _ -> assert_that (actual ()) matcher

let tests =
  [
    case "save_game, then a miss: where it saved"
      (fun () -> last_end_after switch [ save_game; hunt ])
      (is_at house);
    case "a save event, then a miss: where it saved"
      (fun () -> last_end_after switch [ save_event; hunt ])
      (is_at house);
    case "a save where the player's place is unknown: unknown, not the old end"
      (fun () -> last_end_after ~start:None switch [ save_game; hunt ])
      (is_ok_and_holds is_none);
    case "a miss with no save before it: the old end"
      (fun () -> last_end_after switch [ hunt ])
      (is_at vermilion);
    case "a save the game cancelled: the old end"
      (fun () ->
        last_end_after ~after:(S.Start_menu 4) switch [ save_game; hunt ])
      (is_at vermilion);
    case "in a dry run the console's last end is not touched"
      (fun () -> last_end_after dry_run [ save_game; hunt ])
      (is_at vermilion);
    case "on mGBA the console's last end is not touched"
      (fun () -> last_end_after mgba [ save_game; hunt ])
      (is_at vermilion);
    case "a shiny, then an event fails before the save: left for a person"
      (fun () -> ended_after_shiny [ hunt ])
      (ends "hunt: needs_takeover");
    case "a shiny, then the end check fails: left for a person"
      (fun () -> ended_after_shiny ~end_at:elsewhere [])
      (ends "end: needs_takeover");
    case "a shiny whose save the game cancelled: left for a person"
      (fun () -> ended_after_shiny ~after:(S.Start_menu 4) [ save_game ])
      (ends "save: needs_takeover");
    case "a shiny saved by save_game, then a failure: an ordinary one"
      (fun () -> ended_after_shiny [ save_game; hunt ])
      (ends "hunt: no_luck");
    case "a shiny saved by a save event, then a failure: an ordinary one"
      (fun () -> ended_after_shiny [ save_event; hunt ])
      (ends "hunt: no_luck");
    case "no shiny: a failure stays what it was"
      (fun () -> ended_after_shiny ~caught:false [ hunt ])
      (ends "hunt: no_luck");
  ]

let () = run_test_tt_main ("save_then_fail" >::: tests)
