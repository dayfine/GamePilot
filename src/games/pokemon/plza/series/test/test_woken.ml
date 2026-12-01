(* Checkpoint_series.woken: the attempt runs after the screen wake's commands
   (Switch.Stick_wake), submitted once and first, and its outcome is the
   attempt's. A scripted handler answers every Submit (and the watch page's plan). *)

module S = Plza_checkpoint_series.Checkpoint_series
module A = Plza_checkpoint_series.Run_attempts

let case name input expectation = { Table_test.name; input; expectation }

let plan =
  match
    Plza_engine.Plan_decode.decode ~source:"test.plan.json"
      (Yojson.Safe.from_string
         {|{"format": "gamepilot-checkpoint/1", "game": "plza", "execution": {},
            "checkpoint": {"id": "01.02-platform-to-plaza", "title": "t",
              "events": []}}|})
  with
  | Ok p -> p
  | Error e -> failwith e

let batch_done = { Wire.batch_id = "b"; seq = 0; t_ms = 0. }

(* What ran, in order: "wake" for a submit of the wake's commands, "submit"
   for any other, "attempt" for the attempt itself. *)
let ran outcome =
  let trace = ref [] in
  let attempt ~log:_ ~picture:_ ~reload:_ ~save_end:_ _report _plan =
    trace := "attempt" :: !trace;
    ignore (Effects.submit [ Wire.Wait { wait_ms = 1 } ] : Wire.batch_done);
    outcome
  in
  let effc : type a.
      a Effect.t ->
      ((a, A.outcome) Effect.Deep.continuation -> A.outcome) option = function
    | Effects.Submit commands ->
        Some
          (fun k ->
            trace :=
              (if commands = Switch.Stick_wake.commands then "wake"
               else "submit")
              :: !trace;
            Effect.Deep.continue k batch_done)
    | Effects.Show_plan _ -> Some (fun k -> Effect.Deep.continue k ())
    | _ -> None
  in
  let picture = { Wire.x = 0.; y = 0.; w = 1.; h = 1. } in
  let result =
    Effect.Deep.try_with
      (fun () ->
        let report =
          Watch_report.create ~checkpoint:"01.02-platform-to-plaza" []
        in
        S.woken attempt ~log:ignore ~picture ~reload:true ~save_end:false report
          plan)
      () { effc }
  in
  (String.concat ", " (List.rev !trace), result)

let order () = fst (ran A.Passed)

let failed_at () =
  match snd (ran (S.failed "start" "off")) with
  | A.Passed -> "passed"
  | A.Failed f -> "failed at " ^ f.at

let cases =
  [
    case "the wake is submitted first, once, then the attempt runs" order
      "wake, attempt, submit";
    case "the attempt's outcome is the woken attempt's" failed_at
      "failed at start";
  ]

let () = Table_test.run "plza woken attempt" cases
