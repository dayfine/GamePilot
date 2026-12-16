(* A barrage's Let's Go stops: what each stop expands to, the stops refused,
   and, for each plan rewritten from steps to stops, proof that the rewrite
   plays the same barrage. barrages_as_steps/ keeps each plan's barrage args as
   they were. The rewritten plan must expand to the same walks, waits and
   Let's Gos in the same order (a Let's Go's wait counted with the Wait steps
   after it), each heading within the plan's stated
   tolerance of the old one (none where headings stay as written), and the
   steps must come to the same Step_effect within that tolerance, each turn
   facing where the camera ends (Camera_wire). *)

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
  | Sv_rules.Action.Minigame
      (Star_barrage { steps; lets_go_wait_ms; end_wait_ms }) ->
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
   heading the camera ends at. *)
let turn_ends b =
  let _, ends =
    List.fold_left
      (fun (from, acc) -> function
        | Step.Face d ->
            let _, ends = Camera_wire.commands ~from d in
            (ends, ends :: acc)
        | Step.Hold _ | Step.Lets_go | Step.Wait _ -> (from, acc))
      (start_heading, []) b.steps
  in
  List.rev ends

(* The effect, each turn facing where the camera ends. *)
let barrage_effect b =
  let ends = ref (turn_ends b) in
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

(* The script with each Let's Go's wait written out as a Wait after it (and
   waits in a row as one), so a barrage-wide lets_go_wait_ms and a stop's own
   wait_ms compare the same. *)
let waits_written_out b =
  let after_lets_go =
    List.concat_map
      (function
        | Step.Lets_go when b.lets_go_wait_ms > 0 ->
            [ Step.Lets_go; Step.Wait b.lets_go_wait_ms ]
        | s -> [ s ])
      b.steps
  in
  let joined =
    List.fold_left
      (fun acc s ->
        match (s, acc) with
        | Step.Wait later, Step.Wait earlier :: rest ->
            Step.Wait (earlier + later) :: rest
        | _ -> s :: acc)
      [] after_lets_go
  in
  { b with steps = List.rev joined; lets_go_wait_ms = 0 }

(* The script with every heading left out, to compare all but the turns. *)
let shape b =
  let b = waits_written_out b in
  {
    b with
    steps = List.map (function Step.Face _ -> Step.Face 0. | x -> x) b.steps;
  }

let turn_text (a, b) = Printf.sprintf "%g -> %g" a b

let headings b =
  List.filter_map (function Step.Face d -> Some d | _ -> None) b.steps

let full_turn_deg = 360.

let heading_gap a b =
  let d = Float.rem (Float.abs (a -. b)) full_turn_deg in
  Float.min d (full_turn_deg -. d)

(* How far a rewrite may stray from its old steps. [aim_deg]: each plan
   heading from the old one. [facing_deg] and [walk_ms]: the effect's facings
   (where the camera ends, not the aim) and places. *)
type tolerance = { aim_deg : float; facing_deg : float; walk_ms : float }

(* Headings as written: the same aims, so the same turns and effect. *)
let exact = { aim_deg = 0.; facing_deg = 1e-6; walk_ms = 1e-6 }

(* 05.21's Let's Go headings rounded to whole degrees (user's review on #1622):
   327.2 -> 327 and the sweep's 28.9, 73.9, ... -> 30, 75, ..., each aim within
   1.1 degrees, so 1.5. Camera_turn stops within 0.6 degrees of its aim, so a
   reached facing moves by more than the aim: the second sweep's 30 ends at
   30.29 where 28.9 stayed at 28.66, 1.63 apart; hence 2 degrees. Places:
   327's turn ends at 327.22, 327.2's at 327.42, and the 5600 ms walk ahead
   after it (5600 x sin 0.2 degrees) sets every later place about 20 walk-ms
   from the old, under a third of the fork's 80 ms aim step; hence 25. *)
let rounded = { aim_deg = 1.5; facing_deg = 2.; walk_ms = 25. }

(* 18.02's fork headings (140.1, 145.8, 338.8, ...) rounded to whole degrees,
   each aim within 0.2, so 0.5; reached facings within 0.84, so 1. Each rounded
   heading shifts the walks after it, and over the script's 28 stops (about
   47 000 walk-ms) places drift up to 71 walk-ms, under the fork's 80 ms aim
   step; hence 75. *)
let rounded_long = { aim_deg = 0.5; facing_deg = 1.; walk_ms = 75. }

(* The same steps, waits, Let's Gos and order, each heading within
   [tol.aim_deg] of the old one: a heading further off is listed. *)
let same_steps (id, tol) _ =
  let old, stops = both id in
  assert_that (shape stops) (equal_to ~printer:barrage_text (shape old));
  let differing =
    List.filter
      (fun (a, b) -> heading_gap a b > tol.aim_deg)
      (List.combine (headings old) (headings stops))
  in
  assert_that differing
    (equal_to ~printer:(fun l -> String.concat ", " (List.map turn_text l)) [])

(* Step_effect.equal checks places (and facings) within its epsilon, the same
   actions in the same order and the same time; facings are then held to
   [tol.facing_deg]. *)
let near_effect tol (a : Step_effect.t) (b : Step_effect.t) =
  let facings (e : Step_effect.t) =
    e.facing :: List.map (fun (x : Step_effect.act) -> x.facing) e.acts
  in
  Step_effect.equal ~epsilon:(Float.max tol.walk_ms tol.facing_deg) a b
  && List.for_all2
       (fun x y -> heading_gap x y <= tol.facing_deg)
       (facings a) (facings b)

let same_effect (id, tol) _ =
  let old, stops = both id in
  assert_that (barrage_effect stops)
    (equal_to ~cmp:(near_effect tol) ~printer:Step_effect.to_string
       (barrage_effect old))

(* Plans whose barrage was rewritten from steps to stops. *)
let rewritten =
  [
    ("02.28-segin-star-barrage", exact);
    ("05.02-fire-base-barrage-mela", exact);
    ("05.21-poison-base-barrage-atticus", rounded);
    (* Its 4.5 s after each Let's Go moved from a Wait step to the barrage's
       lets_go_wait_ms: the same waits (waits_written_out), but the runner reads
       the minimap before each step, so the read between a Let's Go and its wait
       goes and the next turn's read sees a won barrage. *)
    ("14.03-ruchbah-base-barrage-ortega", exact);
    (* Its 3 s after each Let's Go is the barrage's lets_go_wait_ms. *)
    ("18.02-caph-base-barrage-eri", rounded_long);
  ]

let plan_cases =
  List.concat_map
    (fun ((id, _) as plan) ->
      [
        id ^ ": the stops play the old steps" >:: same_steps plan;
        id ^ ": the stops have the old steps' effect" >:: same_effect plan;
      ])
    rewritten

let () =
  run_test_tt_main
    ("SV barrage stops" >::: expand_cases @ refused_cases @ plan_cases)
