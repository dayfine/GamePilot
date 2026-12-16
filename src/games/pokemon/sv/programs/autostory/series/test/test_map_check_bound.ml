(* Map_check_bound: how many map checks a route's walk can take, on made-up
   routes (ride physics: 4 corrections, 13.3 px/s) and on every waypoint walk
   of the program's plans, which must leave most of Map_check_budget.per_walk
   to the fallback checks. Prints each walk's bound. *)

open OUnit2
open Matchers
module Bound = Sv_walk.Map_check_bound
module MW = Sv_walk.Map_walk
module Walk = Sv_rules.Walk_args

let pt x y : Stick_walk.Map_leg.point = { x; y }

let wp name x y : Stick_walk.Map_leg.waypoint =
  { name; pin = pt x y; stop_radius = 0. }

let ride = MW.ride_physics

(* 5 counted holds, each with 2 estimate holds: 15 holds of 3 checks, and
   the arrival's. *)
let plain_leg = (15 * 3) + 1

let one_plain_waypoint _ =
  assert_that
    (Bound.route ride ~start:(pt 0. 0.) ~confirm:[] [ wp "a" 0. 100. ])
    (equal_to
       ({
          planned = 0;
          clean = plain_leg;
          per_restart = 1 + plain_leg + plain_leg;
          restarts = MW.max_resumes;
        }
         : Bound.t))

let no_start_adds_the_far_start_check _ =
  assert_that (Bound.route ride ~confirm:[] [ wp "a" 0. 100. ]).clean
    (equal_to (plain_leg + 1))

(* 80 px at 26.6 px per 2 s hold: 4 capped holds more, and 3 arrival checks. *)
let a_confirm_waypoint _ =
  let confirm_leg = ((15 + 4) * 3) + 3 in
  assert_that
    (Bound.route ride ~start:(pt 0. 0.) ~confirm:[ "b" ]
       [ wp "a" 0. 100.; wp "b" 0. 180. ])
    (equal_to
       ({
          planned = 3;
          clean = plain_leg + confirm_leg;
          per_restart = 1 + plain_leg + confirm_leg;
          restarts = 2 * MW.max_resumes;
        }
         : Bound.t))

(* An aim point's confirm is one map check of where its hold got to, not a
   confirm arrival's three. *)
let an_aim_confirm_is_one_planned_check _ =
  let route = [ wp "a" 0. 100.; wp "b" 0. 180.; wp "c" 0. 260. ] in
  let planned aim =
    (Bound.route ride ~start:(pt 0. 0.) ~aim ~confirm:[ "b"; "c" ] route)
      .planned
  in
  assert_that (planned []) (equal_to ~printer:string_of_int 6);
  assert_that (planned [ "b" ]) (equal_to ~printer:string_of_int 4);
  assert_that (planned [ "a"; "b"; "c" ]) (equal_to ~printer:string_of_int 2)

let plan_dir = "../../plans"

let load_plans () =
  let module Folder = Engine_series.Plan_folder in
  let load id =
    match Sv_engine.Plan_decode.load (Folder.plan_file ~plan_dir id) with
    | Ok p -> p
    | Error e -> assert_failure e
  in
  match Folder.checkpoint_ids plan_dir with
  | Error e -> assert_failure e
  | Ok ids -> List.map load ids

(* Each waypoint walk of a plan: checkpoint, event, bound. *)
let route_walks (plan : Sv_engine.Plan.t) =
  List.filter_map
    (fun (e : Sv_engine.Plan.event) ->
      match e.kind with
      | Game (Move (Walk { by; path = Route r; _ })) -> (
          match Bound.of_plan_route ~by r with
          | Ok b -> Some (plan.checkpoint.checkpoint_id, e.id, b)
          | Error m -> assert_failure m)
      | _ -> None)
    plan.checkpoint.events

let print_row (id, event, (b : Bound.t)) =
  Printf.printf "%-44s %-26s %7d %5d %11d %8d %6d\n" id event b.planned b.clean
    b.per_restart b.restarts (Bound.worst b)

(* The plan's own checks fit in half the budget: the rest is for misreads. *)
let program_plans_fit_the_budget _ =
  let walks = List.concat_map route_walks (load_plans ()) in
  Printf.printf "%-44s %-26s %7s %5s %11s %8s %6s\n" "checkpoint" "event"
    "planned" "clean" "per_restart" "restarts" "worst";
  List.iter print_row walks;
  let over =
    List.filter
      (fun (_, _, (b : Bound.t)) ->
        b.planned > Sv_walk.Map_check_budget.per_walk / 2)
      walks
  in
  assert_that
    (List.map (fun (id, event, _) -> id ^ " " ^ event) over)
    (equal_to [])

let () =
  run_test_tt_main
    ("SV map check bound"
    >::: [
           "one plain waypoint" >:: one_plain_waypoint;
           "no start adds the far start's check"
           >:: no_start_adds_the_far_start_check;
           "a confirm waypoint" >:: a_confirm_waypoint;
           "an aim confirm is one planned check"
           >:: an_aim_confirm_is_one_planned_check;
           "the program's plans fit the budget" >:: program_plans_fit_the_budget;
         ])
