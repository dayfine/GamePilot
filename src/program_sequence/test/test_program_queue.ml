(* Queue runner tests (docs/design/Queue-Runner.md): the FRLG example file
   decodes, outcome classification, and the loop over a fake runner: passes
   with follow-ups, round-robin budgets spent, a hard failure stopping the
   queue, and a resume from the saved progress. Pure: no daemon or console. *)

module Q = Program_sequence.Queue_format
module S = Program_sequence.Queue_state
module Runner = Program_sequence.Queue_runner

let case name input expectation = { Table_test.name; input; expectation }
let example_path = "../../games/pokemon/frlg/queues/dex-example.queue.json"

let example_text () =
  match Q.load example_path with
  | Error e -> "error: " ^ e
  | Ok q ->
      Q.entries q
      |> List.map (fun (e : Q.entry) ->
             Printf.sprintf "%s:%d:%d:%s" e.id e.attempts
               (List.length e.on_pass)
               (Option.value ~default:"-"
                  (List.assoc_opt "ball" e.step.options)))
      |> String.concat " "

let json_of text = Yojson.Safe.from_string text

let decode_error text () =
  match Q.of_json (json_of text) with Ok _ -> "ok" | Error e -> e

let entry id =
  Printf.sprintf
    {|{"id": "%s", "program": "p", "checkpoint": "c-%s", "attempts": 2}|} id id

let queue_text =
  Printf.sprintf
    {|{"format": "gamepilot-queue/1", "id": "q", "title": "t",
       "miss_reasons": ["not_shiny"],
       "items": [
         {"id": "egg", "program": "p", "checkpoint": "egg",
          "on_pass": [{"program": "p", "checkpoint": "deposit"},
                      {"program": "p", "checkpoint": "out"}]},
         {"rounds": 2, "entries": [%s, %s]}]}|}
    (entry "a") (entry "b")

let queue = Result.get_ok (Q.of_json (json_of queue_text))

(* A fake runner: each checkpoint's outcomes in turn (the last repeats), the
   checkpoints run in order, and the last progress saved. *)
let fake script =
  let log = ref [] and saved = ref None and left = ref script in
  let run_step _ (step : Q.step) =
    log := step.checkpoint :: !log;
    match List.assoc_opt step.checkpoint !left with
    | Some (o :: (_ :: _ as rest)) ->
        left :=
          (step.checkpoint, rest) :: List.remove_assoc step.checkpoint !left;
        o
    | Some [ o ] -> o
    | Some [] | None -> S.Pass
  in
  let steps : Runner.game_steps =
    {
      run_step;
      save_progress = (fun st -> saved := Some st);
      stop_requested = (fun () -> false);
    }
  in
  (steps, log, saved)

let ending_text = function
  | Runner.All_done -> "done"
  | Runner.Hard_stop why -> "hard(" ^ why ^ ")"
  | Runner.Stopped -> "stopped"

let entry_text (s : S.entry_state) =
  Printf.sprintf "%s/%d"
    (match s.status with
    | S.Pending -> "pending"
    | S.Following i -> "following" ^ string_of_int i
    | S.Passed -> "passed"
    | S.Spent -> "spent")
    s.tries

(* What one queue run left: how it ended, the checkpoints it ran in order, and
   its final progress. *)
type outcome = { ending : Runner.ending; trace : string list; final : S.t }

let run_outcome script =
  let steps, log, _ = fake script in
  let final, ending = Runner.run steps queue (S.init ~run_id:"r" queue) in
  { ending; trace = List.rev !log; final }

let miss = S.Miss
let hard = S.Hard "exit 1: walk: blocked"

(* Stops on a hard failure of b, then resumes from the progress saved (read
   back from its JSON) with b passing. *)
let resume_outcome () =
  let steps, _, saved = fake [ ("c-a", [ miss ]); ("c-b", [ miss; hard ]) ] in
  let _ = Runner.run steps queue (S.init ~run_id:"r" queue) in
  let saved = Option.get !saved in
  let back = Result.get_ok (S.of_json (S.to_json saved)) in
  let steps2, log2, _ = fake [ ("c-a", [ miss ]) ] in
  let final, ending = Runner.run steps2 queue back in
  { ending; trace = List.rev !log2; final }

(* One case per fact of a scenario: how it ended, the checkpoints run, and each
   entry's status as [status/tries]. *)
let scenario name outcome ~ending ~trace ~statuses =
  let entry id () =
    let o = outcome () in
    entry_text
      (List.find (fun (s : S.entry_state) -> s.id = id) o.final.S.entries)
  in
  case (name ^ ": ending") (fun () -> ending_text (outcome ()).ending) ending
  :: case
       (name ^ ": checkpoints run")
       (fun () -> String.concat "," (outcome ()).trace)
       trace
  :: List.map
       (fun (id, status) -> case (name ^ ": " ^ id) (entry id) status)
       statuses

let pid_text json () =
  match S.of_json json with
  | Ok { pid = Some pid; _ } -> string_of_int pid
  | Ok { pid = None; _ } -> "no pid"
  | Error e -> "error: " ^ e

let fresh_state = S.init ~run_id:"r" queue

let titles_text () =
  match
    Q.of_json
      (json_of
         {|{"format": "gamepilot-queue/1", "id": "q", "title": "t",
            "items": [{"program": "p", "checkpoint": "x", "title": "Catch X"},
                      {"program": "p", "checkpoint": "y"}]}|})
  with
  | Error e -> "error: " ^ e
  | Ok q ->
      Q.entries q
      |> List.map (fun (e : Q.entry) -> Option.value e.title ~default:"none")
      |> String.concat ", "

let classify_text exit endings () =
  match S.classify ~miss_reasons:[ "wild_rng_not_shiny" ] ~exit ~endings with
  | S.Pass -> "pass"
  | S.Miss -> "miss"
  | S.Hard why -> "hard: " ^ why
  | S.Stop_asked -> "stop"

let () =
  let cases =
    [
      case "example decodes with merged options" example_text
        "egg-squirtle:4:2:luxury-ball voltorb:2:0:ultra-ball \
         drowzee:2:0:luxury-ball";
      case "refuses a duplicate id"
        (decode_error
           {|{"format": "gamepilot-queue/1", "id": "q", "title": "t",
              "items": [{"program": "p", "checkpoint": "x"},
                        {"program": "p", "checkpoint": "x"}]}|})
        "queue.json: entry id \"x\" is used twice";
      case "refuses program and plan_dir together"
        (decode_error
           {|{"format": "gamepilot-queue/1", "id": "q", "title": "t",
              "items": [{"program": "p", "plan_dir": "d", "checkpoint": "x"}]}|})
        "queue.json: items[0].give one of program or plan_dir";
      case "refuses zero attempts"
        (decode_error
           {|{"format": "gamepilot-queue/1", "id": "q", "title": "t",
              "items": [{"program": "p", "checkpoint": "x", "attempts": 0}]}|})
        "queue.json: items[0].attempts must be at least 1";
      case "an entry's title is optional" titles_text "Catch X, none";
      case "the producer's pid is saved"
        (pid_text (S.to_json (S.run_by ~pid:42 fresh_state)))
        "42";
      case "progress without a pid still reads"
        (pid_text (S.to_json fresh_state))
        "no pid";
      case "classify pass" (classify_text 0 []) "pass";
      case "classify miss on the last ending"
        (classify_text 1 [ "walk: x"; "catch: wild_rng_not_shiny (seed 3)" ])
        "miss";
      case "classify hard"
        (classify_text 1
           [ "catch: wild_rng_not_shiny"; "fly: fly_unavailable" ])
        "hard: exit 1: fly: fly_unavailable";
      case "classify hard without endings" (classify_text 2 []) "hard: exit 2";
    ]
    @ scenario "all pass: follow-ups after the egg"
        (fun () -> run_outcome [])
        ~ending:"done" ~trace:"egg,deposit,out,c-a,c-b"
        ~statuses:[ ("egg", "passed/1"); ("a", "passed/1"); ("b", "passed/1") ]
    @ scenario "round-robin: a spends 2x2, b passes in round 2"
        (fun () ->
          run_outcome [ ("c-a", [ miss ]); ("c-b", [ miss; miss; S.Pass ]) ])
        ~ending:"done" ~trace:"egg,deposit,out,c-a,c-a,c-b,c-b,c-a,c-a,c-b"
        ~statuses:[ ("egg", "passed/1"); ("a", "spent/4"); ("b", "passed/3") ]
    @ scenario "hard failure stops; later entries untouched"
        (fun () -> run_outcome [ ("c-a", [ miss; hard ]) ])
        ~ending:"hard(a: exit 1: walk: blocked)"
        ~trace:"egg,deposit,out,c-a,c-a"
        ~statuses:
          [ ("egg", "passed/1"); ("a", "pending/1"); ("b", "pending/0") ]
    @ scenario "failed follow-up stops at that follow-up"
        (fun () -> run_outcome [ ("out", [ hard ]) ])
        ~ending:"hard(egg on_pass 2: exit 1: walk: blocked)"
        ~trace:"egg,deposit,out"
        ~statuses:
          [ ("egg", "following1/1"); ("a", "pending/0"); ("b", "pending/0") ]
    @ scenario "resume keeps the tries and the round" resume_outcome
        ~ending:"done" ~trace:"c-b,c-a,c-a"
        ~statuses:[ ("egg", "passed/1"); ("a", "spent/4"); ("b", "passed/2") ]
  in
  Table_test.run "program_queue" cases;
  Table_test.finish ()
