(* Replays the first live FireRed run recorded through GamePilot: mg-04's first
   event, the walk from Lavender's Center to Pokemon Tower 5F (8, 9), which
   fled two wild battles and cleared the PurifiedZone message on the way.

   Re-record: a plans folder holding 04-grind-farfetchd (mg-04 then) cut to its
   first event, its postconditions emptied, run on mGBA with
   run/run_checkpoints_on_mgba.sh (--mode testing --speed 4
   --no-save-after-pass) from 04-grind-farfetchd.start.ss (formerly
   mg04_start.ss; a save state, not committed); from the run's wire.jsonl keep
   the program's connection, drop the event state's backend.save_state (this
   test keeps none) and renumber the request ids after it, rewrite the
   load_state path to "mg04_start.ss" (replay does not compare it) and gzip -9n
   it to mg04_walk_two_fled_battles.wire.jsonl.gz. Last re-recorded when
   the flee settled on the closed-menu rule's 0.5 s quiet, again two wild
   battles fled.

   Edited since, not re-recorded: when Party_menu moved its party.edge,
   party.double_selected1 and party.double_selected2 boxes (the double battle
   layout), the log's two subscribes were given the new boxes by hand. The
   measurements the log holds under those three ids are still the old boxes';
   this walk never opens the party, so no step of it turns on them. The next
   re-record replaces them. When Route_walk took its shot before a leg's turn
   tap instead of after it, each such shot (its subscribe to its unsubscribe)
   was moved before the tap by hand. The frames in each such stretch keep the
   log's own frame numbers and times, in their new order; the request ids are
   in order again. The tap only turns the player, whom the count leaves out. *)

open Frlg_checkpoints

let wire_log = "mg04_walk_two_fled_battles.wire.jsonl"

(* The left foe's HP box, read since the log was recorded: only the Mail Glitch
   double battle turns on it, never this walk. *)
let new_probes =
  Replay.Allowed [ "battle.foe_left.top"; "battle.foe_left.body" ]

(* The state path as the committed log names it. *)
let start_state = "mg04_start.ss"

(* 04-grind-farfetchd with only its first event, the walk the log recorded. *)
let walk_plan () =
  let p =
    Result.get_ok
      (Frlg_checkpoints.Plan_file.load "04-grind-farfetchd.plan.json")
  in
  let first = List.hd p.checkpoint.events in
  let postconditions =
    Option.map
      (fun (promised : Pokemon_engine.Postconditions.t) ->
        {
          promised with
          party = None;
          money = None;
          items = [];
          knows = [];
          levels = [];
        })
      p.postconditions
  in
  Pokemon_engine.Plan.update
    ~checkpoint:{ p.checkpoint with events = [ first ] }
    ~postconditions p

let fled line = String.starts_with ~prefix:"Wild battle: fled" line

(* The checkpoint's outcome under replay and how many wild battles it fled. *)
let replayed_walk () =
  let lines = ref [] in
  let options : Checkpoint_run.options =
    {
      state = Some start_state;
      party = Some (Frlg_actions.Party_roster.of_string "");
      center = None;
      grind_cap = None;
      gait = Running;
      end_check_only = false;
      program_options = Run_options.none;
      default_frame_model = Frlg_actions.Wild_rng_plan.default_frame_model;
      rng_reset_mode = Frlg_actions.Rng_reset.Mgba;
      console_id = None;
      open_stage = Fun.const (Error "no living dex");
      log = (fun line -> lines := line :: !lines);
    }
  in
  let world = Result.get_ok (Checkpoint_run.load_world ()) in
  let outcome =
    match
      Replay.run ~new_probes
        (Result.get_ok (Replay.log_of_file wire_log))
        (fun () -> Checkpoint_run.run options world (walk_plan ()))
    with
    | Ok _ -> "PASSED"
    | Error failure -> "FAILED " ^ Pokemon_engine.Failure.to_string failure
    | exception Replay.Divergence e -> "DIVERGED " ^ e
  in
  Printf.sprintf "%s; fled %d wild battles" outcome
    (List.length (List.filter fled !lines))

let () =
  Table_test.run "mg04_walk_replay"
    [
      {
        name = "Lavender Center to Tower 5F, two wild battles fled";
        input = replayed_walk;
        expectation = "PASSED; fled 2 wild battles";
      };
    ]
