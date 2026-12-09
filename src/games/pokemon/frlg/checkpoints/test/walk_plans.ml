(* Every route event of the FireRed program plans walked on the overworld sim
   (Frlg_overworld_fixtures.Overworld_sim) with no faults, for the golden test
   (plan_walks.golden): one line per route event, the plans under the
   directory given (the build tree's copy of src/games/pokemon/frlg/programs),
   each loaded as FireRed loads it (Plan_file) on the maps the runner loads
   (Checkpoint_run.load_world). A route is planned and walked as the runner
   does (Route_target, Route_walk, running), from the pose the plan gives
   before it, and passes when the sim's player ends on its target where the
   walker reckons it. A route the sim cannot walk yet is listed with why. *)

open Frlg_checkpoints
open Frlg_overworld
module Sim = Frlg_overworld_fixtures.Overworld_sim
module Plan = Pokemon_engine.Plan
module Pose = Pokemon_engine.Pose
module Failure = Pokemon_engine.Failure

(* What came of a route event. *)
type outcome =
  | Walked of Pose.observed  (** On the target, where the walker reckons. *)
  | Failed of string
  | Not_walked of string  (** Why the sim does not walk it yet. *)

let world =
  match Checkpoint_run.load_world () with Ok w -> w | Error e -> failwith e

(* Where the player stands before the next event, as far as the plan says: a
   reason when it does not. *)
type pose = Known of Pose.observed | Unknown of string

let start_pose (checkpoint : Plan.checkpoint) =
  match Checkpoint_run.start_of checkpoint with
  | Some at -> Known at
  | None ->
      Unknown
        ("the checkpoint starts "
        ^ Option.fold ~none:"nowhere" ~some:Pose.to_string checkpoint.start)

(* Game actions in menus or in talk where the player stands, which the runner
   keeps its pose over. *)
let menu_actions =
  [
    "mart";
    "mart_sell";
    "buy_coins";
    "redeem_prize_mon";
    "ingame_trade";
    "party_swap";
    "give_bag_item";
    "register_item";
    "pc_deposit";
    "pc_withdraw";
    "check_box_slot";
    "check_party_marks";
    "read_caught";
    "heal_party";
    "save_game";
  ]

(* The events that never move the player: the pose carries over them. *)
let stays (event : Plan.event) =
  match (event.kind, event.way) with
  | (Talk | Answer _ | Save | Game Heal), _ -> true
  | Named_action _, Some way -> List.mem way menu_actions
  | (Scene | Named_action _ | Game _), _ -> false

(* The pose after a non-route event: its single-tile declared end (the facing
   kept on the same tile when it names none, as the runner adopts it), else
   the pose before for an event that never moves the player. *)
let after_event pose (event : Plan.event) =
  match (event.declared_after, pose) with
  | Some (Grid { map; tiles = [ at_tile ]; facing }), _ ->
      let faces =
        match pose with
        | Known at when facing = None && at.at_map = map && at.at_tile = at_tile
          ->
            at.faces
        | _ -> facing
      in
      Known { at_map = map; at_tile; faces }
  | _ when stays event -> pose
  | _ ->
      Unknown
        (Printf.sprintf "%s (%s) declares no single-tile end" event.id
           (Option.value event.way ~default:"scene"))

let walker sim walk_world : Route_walk.t =
  {
    world = walk_world;
    gait = Running;
    flee = Sim.flee sim;
    fight_trainer =
      (fun () ->
        Error (Failure.cause "trainer_battle" "no trainer battles on the sim"));
    watch_trainers = false;
    walked = Walked_trail.create ();
    log = ignore;
  }

let pose_text (at : Pose.observed) = Pose.observed_to_string at

(* The walk's end: the sim's player on the target, where the walker reckons. *)
let ended (sim : Sim.t) (target : Pose.grid) (at : Route_walk.at) =
  let truth = Route_target.observed_of sim.world sim.place (Some sim.facing) in
  let reckoned = Route_target.observed_of sim.world at.place at.facing in
  if at.place <> sim.place then
    Failed
      (Printf.sprintf "on %s, reckoned on %s" (pose_text truth)
         (pose_text reckoned))
  else if not (Pose.grid_matches target truth) then
    Failed (Printf.sprintf "on %s, not the target" (pose_text truth))
  else Walked reckoned

let walk_route (route : Pokemon_engine.Pokemon_action.route)
    (from : Pose.observed) =
  let walk_world =
    Frlg_steps.with_avoid_holes world ~avoid_holes:route.avoid_holes
  in
  match Route_target.place_of walk_world from with
  | Error e -> Not_walked e
  | Ok place -> (
      match
        Route_target.plan walk_world ~from:place ~facing:from.faces route.target
      with
      | Error e -> Not_walked ("no walk planned: " ^ e)
      | Ok legs -> (
          let facing = Option.value from.faces ~default:South in
          let sim = Sim.create walk_world place facing in
          let at : Route_walk.at = { place; facing = from.faces } in
          match
            Sim.run sim (fun () ->
                Route_walk.walk (walker sim walk_world) at legs)
          with
          | Ok at -> ended sim route.target at
          | Error cause -> Failed (Failure.cause_to_string cause)
          | exception e -> Failed (Printexc.to_string e)))

(* A walk with no faults comes to the same from the same start: plans share
   their walks (to a Center's PC, to its nurse), and each is planned once. *)
let walked = Hashtbl.create 64

let walk_once route from =
  match Hashtbl.find_opt walked (route, from) with
  | Some outcome -> outcome
  | None ->
      let outcome = walk_route route from in
      Hashtbl.add walked (route, from) outcome;
      outcome

let route_outcome pose (route : Pokemon_engine.Pokemon_action.route) =
  match pose with
  | _ when route.fight_trainers ->
      Not_walked "it fights trainers: no trainer sees the player on the sim"
  | Unknown why -> Not_walked ("no start pose: " ^ why)
  | Known from -> walk_once route from

let outcome_text = function
  | Walked at -> "ok, on " ^ pose_text at
  | Failed why -> "FAILED: " ^ why
  | Not_walked why -> "not walked: " ^ why

(* The pose after a route: where the walker reckons a walked one, as the
   runner takes it; after one not walked or failed, its target when that is
   one tile and a facing, else unknown. *)
let after_route id (route : Pokemon_engine.Pokemon_action.route) = function
  | Walked at -> Known at
  | Failed _ | Not_walked _ -> (
      match route.target with
      | { map; tiles = [ at_tile ]; facing = Some _ as faces } ->
          Known { at_map = map; at_tile; faces }
      | _ -> Unknown (id ^ " was not walked, and its end has no one pose"))

let walk_plan (plan : Plan.t) =
  let rec go pose outcomes = function
    | [] -> List.rev outcomes
    | (event : Plan.event) :: rest -> (
        match event.kind with
        | Game (Route route) ->
            let outcome = route_outcome pose route in
            go
              (after_route event.id route outcome)
              ((event.id, outcome) :: outcomes)
              rest
        | _ -> go (after_event pose event) outcomes rest)
  in
  go (start_pose plan.checkpoint) [] plan.checkpoint.events

let plan_files dir =
  Sys.readdir dir |> Array.to_list
  |> List.filter (fun name -> Filename.check_suffix name ".plan.json")
  |> List.sort compare

(* src/games/pokemon/frlg/programs/<program>/plans/*.plan.json, named
   "<program>/plans/<file>" with "/" on every OS. *)
let program_plans programs =
  Sys.readdir programs |> Array.to_list |> List.sort compare
  |> List.concat_map (fun program ->
         let dir = Filename.concat (Filename.concat programs program) "plans" in
         if Sys.file_exists dir then
           List.map
             (fun file ->
               ( String.concat "/" [ program; "plans"; file ],
                 Filename.concat dir file ))
             (plan_files dir)
         else [])

let kind_of = function
  | Walked _ -> "ok"
  | Failed _ -> "failed"
  | Not_walked _ -> "not walked"

let print_plan (name, path) =
  match Plan_file.load path with
  | Error message ->
      print_endline ("== " ^ name);
      print_endline ("error: " ^ message);
      []
  | Ok plan ->
      let outcomes = walk_plan plan in
      if outcomes <> [] then (
        print_endline ("== " ^ name);
        List.iter
          (fun (id, o) -> Printf.printf "%s: %s\n" id (outcome_text o))
          outcomes);
      List.map snd outcomes

let () =
  let outcomes = List.concat_map print_plan (program_plans Sys.argv.(1)) in
  let count kind =
    List.length (List.filter (fun o -> kind_of o = kind) outcomes)
  in
  Printf.printf "== %d route events: %d ok, %d failed, %d not walked\n"
    (List.length outcomes) (count "ok") (count "failed") (count "not walked")
