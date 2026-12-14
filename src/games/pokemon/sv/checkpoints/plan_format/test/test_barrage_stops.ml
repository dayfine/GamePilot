(* A barrage's Let's Go stops: what each stop expands to, the stops refused,
   and, for each plan rewritten from steps to stops, proof that the rewrite
   plays the same barrage. barrages_as_steps/ keeps each plan's barrage args as
   they were. The rewritten plan must expand to the same steps and waits, each
   turn sending the same commands over the wire (Camera_wire: headings rounded
   to whole degrees must turn the camera exactly as before), and the steps must
   come to the same Step_effect, each turn facing where the camera ends. *)

open OUnit2
open Matchers
module Step = Sv_rules.Barrage_step

let where = "f: checkpoint.events[1].args."

type barrage = { steps : Step.t list; lets_go_wait_ms : int; end_wait_ms : int }

let barrage_text b =
  Printf.sprintf "lets_go_wait_ms %d, end_wait_ms %d, steps:\n%s"
    b.lets_go_wait_ms b.end_wait_ms
    (String.concat "\n" (List.map Step.to_string b.steps))

let barrage_of = function
  | Sv_rules.Action.Star_barrage { steps; lets_go_wait_ms; end_wait_ms } ->
      Ok { steps; lets_go_wait_ms; end_wait_ms }
  | _ -> Error "not a star_barrage"

let decode fields =
  match Sv_plan_format.action_of_plan ~game:"sv" "star_barrage" with
  | None -> Error "star_barrage is not an SV event kind"
  | Some read -> Result.bind (read ~where fields) barrage_of

let decode_text args =
  match Yojson.Safe.from_string args with
  | `Assoc fields -> decode fields
  | _ -> Error "args are not an object"

let expands_to args expected _ =
  assert_that (decode_text args)
    (is_ok_and_holds (equal_to ~printer:barrage_text expected))

let refused args message _ =
  assert_that (decode_text args)
    (is_error_and_holds (equal_to ~printer:Fun.id (where ^ message)))

let fork_waits steps = { steps; lets_go_wait_ms = 6000; end_wait_ms = 20000 }

let expand_cases =
  [
    "a stop: turn, walk, one Let's Go ahead"
    >:: expands_to {|{"lets_go_stops": [{"walk": [125, 6000]}]}|}
          (fork_waits [ Face 125.; Hold 6000; Lets_go ]);
    "a walk ahead, then a turn and a walk"
    >:: expands_to
          {|{"lets_go_stops": [{"ahead_ms": 2000, "walk": [85, 2000]}]}|}
          (fork_waits [ Hold 2000; Face 85.; Hold 2000; Lets_go ]);
    "an aim: a turn and the fork's 80 ms step"
    >:: expands_to {|{"lets_go_stops": [{"ahead_ms": 2000, "aim": 188.1}]}|}
          (fork_waits [ Hold 2000; Face 188.1; Hold 80; Lets_go ]);
    "a paragraph with no Let's Go"
    >:: expands_to
          {|{"lets_go_stops": [{"walk": [349, 3200], "lets_go": false},
                               {"walk": [313, 3200]}]}|}
          (fork_waits [ Face 349.; Hold 3200; Face 313.; Hold 3200; Lets_go ]);
    "a stop turning to each Let's Go"
    >:: expands_to {|{"lets_go_stops": [{"lets_go_at": [28.9, 73]}]}|}
          (fork_waits [ Face 28.9; Lets_go; Face 73.; Lets_go ]);
    "a stop's longer wait after each Let's Go"
    >:: expands_to
          {|{"lets_go_stops": [{"ahead_ms": 800, "lets_go_at": [10, 20],
                                "wait_ms": 8000}]}|}
          (fork_waits
             [
               Hold 800;
               Face 10.;
               Lets_go;
               Wait 2000;
               Face 20.;
               Lets_go;
               Wait 2000;
             ]);
    "a stop with no Let's Go waits"
    >:: expands_to
          {|{"lets_go_stops": [{"lets_go": false, "wait_ms": 30000}],
             "lets_go_wait_ms": 0}|}
          { steps = [ Wait 30000 ]; lets_go_wait_ms = 0; end_wait_ms = 20000 };
    "a stop's wait equal to the barrage's"
    >:: expands_to {|{"lets_go_stops": [{"ahead_ms": 400, "wait_ms": 6000}]}|}
          (fork_waits [ Hold 400; Lets_go ]);
  ]

let stop_refused stop message =
  refused ({|{"lets_go_stops": [|} ^ stop ^ "]}") ("lets_go_stops[0]." ^ message)

let refused_cases =
  [
    "steps and stops together"
    >:: refused {|{"steps": [["lets_go"]], "lets_go_stops": [{}]}|}
          "steps and lets_go_stops do not go together.";
    "neither steps nor stops"
    >:: refused {|{}|} "a barrage needs steps or lets_go_stops.";
    "no stops"
    >:: refused {|{"lets_go_stops": []}|}
          "lets_go_stops must be a list of at least one stop.";
    "a walk as a list of moves"
    >:: stop_refused {|{"walk": [[90, 1000]]}|} "walk must be [heading, ms].";
    "a walk of no time"
    >:: stop_refused {|{"walk": [90, 0]}|} "walk must be [heading, ms].";
    "a walk ahead of no time"
    >:: stop_refused {|{"ahead_ms": 0}|} "ahead_ms must be a positive integer.";
    "an aim with lets_go_at"
    >:: stop_refused {|{"aim": 10, "lets_go_at": [20]}|}
          "aim does not go with lets_go_at or lets_go.";
    "an empty lets_go_at"
    >:: stop_refused {|{"lets_go_at": []}|}
          "lets_go_at must be a list of at least one heading.";
    "lets_go_at with lets_go"
    >:: stop_refused {|{"lets_go_at": [1], "lets_go": false}|}
          "lets_go_at and lets_go do not go together.";
    "a stop that does nothing"
    >:: stop_refused {|{"lets_go": false}|}
          "a stop must walk, Let's Go or wait.";
    "a stop's wait shorter than the barrage's"
    >:: stop_refused {|{"wait_ms": 100}|}
          "wait_ms must be at least the barrage's lets_go_wait_ms (6000).";
    "a bad heading"
    >:: stop_refused {|{"lets_go_at": ["n"]}|}
          "lets_go_at must be a list of headings.";
    "an unknown stop field"
    >:: stop_refused {|{"run": true}|} "run is not a known field.";
  ]

(* What the barrage does in the game (Sv_actions.Star_barrage): a hold walks
   forward, then lets the stick go for 800 ms; a Let's Go is R, then the
   barrage's wait. *)
let walk_release_ms = 800

let moves b =
  List.concat_map
    (function
      | Step.Hold ms -> Step_effect.[ Walk ms; Wait walk_release_ms ]
      | Step.Face d -> [ Step_effect.Face d ]
      | Step.Lets_go -> Step_effect.[ Act "lets_go"; Wait b.lets_go_wait_ms ]
      | Step.Wait ms -> [ Step_effect.Wait ms ])
    b.steps

(* The camera's start: the barrage begins facing the base, here south. *)
let start_heading = 180.

(* Each turn of the script as Camera_wire plays it, one after another: the
   plan's heading, the commands sent and the heading the camera ends at. *)
let turns b =
  let _, turns =
    List.fold_left
      (fun (from, acc) -> function
        | Step.Face d ->
            let sent, ends = Camera_wire.commands ~from d in
            (ends, (d, sent, ends) :: acc)
        | Step.Hold _ | Step.Lets_go | Step.Wait _ -> (from, acc))
      (start_heading, []) b.steps
  in
  List.rev turns

(* The effect, each turn facing where the camera ends. *)
let barrage_effect b =
  let ends = ref (List.map (fun (_, _, e) -> e) (turns b)) in
  let ended = function
    | Step_effect.Face _ -> (
        match !ends with
        | e :: rest ->
            ends := rest;
            Step_effect.Face e
        | [] -> Step_effect.Face Float.nan)
    | m -> m
  in
  Step_effect.of_moves (List.map ended (moves b))

let plans = "../../../programs/autostory/plans/"
let as_steps = "barrages_as_steps/"
let ( let* ) = Result.bind

let plan_barrage id =
  let* plan = Sv_engine.Plan_decode.load (plans ^ id ^ ".plan.json") in
  let barrages =
    List.filter_map
      (fun (e : Sv_engine.Plan.event) ->
        match e.kind with
        | Game a -> Result.to_option (barrage_of a)
        | _ -> None)
      plan.checkpoint.events
  in
  match barrages with
  | [ b ] -> Ok b
  | _ -> Error (id ^ ": not one star_barrage")

let old_barrage id =
  match Yojson.Safe.from_file (as_steps ^ id ^ ".args.json") with
  | `Assoc fields -> decode fields
  | _ -> Error (id ^ ": the old args are not an object")

let both id =
  match (old_barrage id, plan_barrage id) with
  | Ok old, Ok stops -> (old, stops)
  | Error e, _ | _, Error e -> assert_failure e

(* The script with every heading left out, to compare all but the turns. *)
let shape b =
  {
    b with
    steps = List.map (function Step.Face _ -> Step.Face 0. | x -> x) b.steps;
  }

let turn_text (a, b) = Printf.sprintf "%g -> %g" a b

let headings b =
  List.filter_map (function Step.Face d -> Some d | _ -> None) b.steps

(* Each new heading turned from where the old script's camera stood before
   that turn: a turn sending other commands is listed. *)
let same_steps id _ =
  let old, stops = both id in
  assert_that (shape stops) (equal_to ~printer:barrage_text (shape old));
  let old_turns = turns old in
  let starts = start_heading :: List.map (fun (_, _, ends) -> ends) old_turns in
  let differing =
    List.filter_map
      (fun ((from, (a, sent_a, _)), b) ->
        if fst (Camera_wire.commands ~from b) = sent_a then None else Some (a, b))
      (List.combine
         (List.combine
            (List.filteri (fun i _ -> i < List.length old_turns) starts)
            old_turns)
         (headings stops))
  in
  assert_that differing
    (equal_to ~printer:(fun l -> String.concat ", " (List.map turn_text l)) [])

let same_effect id _ =
  let old, stops = both id in
  assert_that (barrage_effect stops)
    (equal_to
       ~cmp:(Step_effect.equal ~epsilon:1e-6)
       ~printer:Step_effect.to_string (barrage_effect old))

(* Plans whose barrage was rewritten from steps to stops. *)
let rewritten =
  [
    "02.28-segin-star-barrage";
    "05.02-fire-base-barrage-mela";
    "05.21-poison-base-barrage-atticus";
  ]

let plan_cases =
  List.concat_map
    (fun id ->
      [
        id ^ ": the stops send the old steps' commands" >:: same_steps id;
        id ^ ": the stops have the old steps' effect" >:: same_effect id;
      ])
    rewritten

let () =
  run_test_tt_main
    ("SV barrage stops" >::: expand_cases @ refused_cases @ plan_cases)
