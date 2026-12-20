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

let status_text (st : S.t) =
  List.map
    (fun (s : S.entry_state) ->
      Printf.sprintf "%s=%s/%d" s.id
        (match s.status with
        | S.Pending -> "pending"
        | S.Following i -> "following" ^ string_of_int i
        | S.Passed -> "passed"
        | S.Spent -> "spent")
        s.tries)
    st.entries
  |> String.concat " "

let run_text script () =
  let steps, log, _ = fake script in
  let st, ending = Runner.run steps queue (S.init ~run_id:"r" queue) in
  Printf.sprintf "%s | %s | %s" (ending_text ending)
    (String.concat "," (List.rev !log))
    (status_text st)

let miss = S.Miss
let hard = S.Hard "exit 1: walk: blocked"

(* Stops on a hard failure of b, then resumes from the progress saved (read
   back from its JSON) with b passing. *)
let resume_text () =
  let steps, _, saved = fake [ ("c-a", [ miss ]); ("c-b", [ miss; hard ]) ] in
  let _ = Runner.run steps queue (S.init ~run_id:"r" queue) in
  let saved = Option.get !saved in
  let back = Result.get_ok (S.of_json (S.to_json saved)) in
  let steps2, log2, _ = fake [ ("c-a", [ miss ]) ] in
  let st, ending = Runner.run steps2 queue back in
  Printf.sprintf "%s | %s | %s" (ending_text ending)
    (String.concat "," (List.rev !log2))
    (status_text st)

let classify_text exit endings () =
  match S.classify ~miss_reasons:[ "wild_rng_not_shiny" ] ~exit ~endings with
  | S.Pass -> "pass"
  | S.Miss -> "miss"
  | S.Hard why -> "hard: " ^ why
  | S.Stop_asked -> "stop"

let () =
  Table_test.run "program_queue"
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
      case "classify pass" (classify_text 0 []) "pass";
      case "classify miss on the last ending"
        (classify_text 1 [ "walk: x"; "catch: wild_rng_not_shiny (seed 3)" ])
        "miss";
      case "classify hard"
        (classify_text 1
           [ "catch: wild_rng_not_shiny"; "fly: fly_unavailable" ])
        "hard: exit 1: fly: fly_unavailable";
      case "classify hard without endings" (classify_text 2 []) "hard: exit 2";
      case "all pass: follow-ups after the egg" (run_text [])
        "done | egg,deposit,out,c-a,c-b | egg=passed/1 a=passed/1 b=passed/1";
      case "round-robin: a spends 2x2, b passes in round 2"
        (run_text [ ("c-a", [ miss ]); ("c-b", [ miss; miss; S.Pass ]) ])
        "done | egg,deposit,out,c-a,c-a,c-b,c-b,c-a,c-a,c-b | egg=passed/1 \
         a=spent/4 b=passed/3";
      case "hard failure stops; later entries untouched"
        (run_text [ ("c-a", [ miss; hard ]) ])
        "hard(a: exit 1: walk: blocked) | egg,deposit,out,c-a,c-a | \
         egg=passed/1 a=pending/1 b=pending/0";
      case "failed follow-up stops at that follow-up"
        (run_text [ ("out", [ hard ]) ])
        "hard(egg on_pass 2: exit 1: walk: blocked) | egg,deposit,out | \
         egg=following1/1 a=pending/0 b=pending/0";
      case "resume keeps the tries and the round" resume_text
        "done | c-b,c-a,c-a | egg=passed/1 a=spent/4 b=passed/2";
    ];
  Table_test.finish ()
