(* Every route, ready and legs event of the FireRed program plans walked on the overworld sim
   (Frlg_overworld_fixtures.Overworld_sim) with no faults, for the golden test
   (plan_walks.golden), then under each fault (Fault_sweep, plan_faults.golden):
   one line per route event, the plans under the directory given (the build
   tree's copy of src/games/pokemon/frlg/programs), each loaded as FireRed
   loads it (Plan_file) on the maps the runner loads
   (Checkpoint_run.load_world). A route is planned and walked as the runner
   does (Sim_walk), from the pose the plan gives before it, and passes when the
   sim's player ends on its target where the walker reckons it, and on the
   event's declared_after when it has one. A route the sim cannot walk yet is
   listed with why. The sim's trainers stand as if beaten, so a route that
   fights trainers is walked as one whose trainers all are (and marked so); a
   Strength push leaves the player behind the boulder, and the walks after it
   are planned round the boulder where it stands, as the runner reckons them
   (Strength_push); the pose after the Seagallop is its landing. *)

open Frlg_checkpoints
open Frlg_overworld
open Sim_walk
module Plan = Pokemon_engine.Plan
module Pose = Pokemon_engine.Pose

let loaded_world =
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
    "check_deposit_slot";
    "check_party_marks";
    "read_caught";
    "heal_party";
    "save_game";
    "evolve_catch";
    "evolve_tyrogue";
    "candy_level";
    "use_evolution_stone";
    "release_box";
    "tour_living_dex";
    "level";
    "league_top_up";
    "teach";
    "relearn_move";
    "wait_free_control";
  ]

(* An item used from the bag: all but an Escape Rope leave the player where
   they stand. *)
let item_stays args =
  Json_field.string_opt ~where:"" "item" args <> Ok (Some "escape-rope")

(* The events that never move the player: the pose carries over them. *)
let stays (event : Plan.event) =
  match (event.kind, event.way) with
  | (Talk | Answer _ | Save | Game Heal), _ -> true
  | Named_action args, Some "use_item" -> item_stays args
  | Named_action _, Some way -> List.mem way menu_actions
  | (Scene | Named_action _ | Game _ | Branch _), _ -> false

(* The pose after a non-route event: its single-tile declared end (the facing
   kept on the same tile when it names none, as the runner adopts it), else
   the pose before for an event that never moves the player. *)
let after_declared pose (event : Plan.event) =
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

(* After the Seagallop: the landing the runner adopts (Seagallop.arrival), for
   the island its args name from the harbor the player stands in. *)
let after_ferry pose (event : Plan.event) args =
  let from = match pose with Known at -> Some at.at_map | Unknown _ -> None in
  match Frlg_actions.Seagallop.trip_of_args ~from args with
  | Ok trip -> Known (Frlg_actions.Seagallop.arrival trip)
  | Error cause ->
      Unknown
        (event.id ^ " (ferry): " ^ Pokemon_engine.Failure.cause_to_string cause)

let after_event pose (event : Plan.event) =
  match (event.kind, event.way) with
  | Named_action args, Some "ferry" when event.declared_after = None ->
      after_ferry pose event args
  | _ -> after_declared pose event

(* A route planned and walked clean, with its fault sweep's lines,
   tallies, and clean-walk steps. *)
let walk_route ?declared world (route : Pokemon_engine.Pokemon_action.route)
    from =
  match Sim_walk.plan ?declared world route from with
  | Error e -> (Not_walked e, [], [], [])
  | Ok planned -> Fault_sweep.sweep planned

(* A walk with no faults comes to the same from the same start, past the
   same boulders, to the same declared end: plans share their walks (to a
   Center's PC, to its nurse), and each is planned once. *)
let walked = Hashtbl.create 64

let walk_once ?declared (world : Frlg_steps.world) route from =
  let key = (route, from, world.boulders, declared) in
  match Hashtbl.find_opt walked key with
  | Some outcome -> outcome
  | None ->
      let outcome = walk_route ?declared world route from in
      Hashtbl.add walked key outcome;
      outcome

let route_outcome ?declared world pose
    (route : Pokemon_engine.Pokemon_action.route) =
  match pose with
  | Unknown why -> (Not_walked ("no start pose: " ^ why), [], [], [])
  | Known from -> (
      match walk_once ?declared world route from with
      | Walked at, lines, tallies, steps when route.fight_trainers ->
          (Walked_past_trainers at, lines, tallies, steps)
      | walk -> walk)

(* After a Strength push from a known pose: the player walked behind the
   boulder, then [tiles] that way, behind the boulder, and the world with the boulder moved. *)
let after_push world pose (event : Plan.event) args =
  match (pose, Frlg_actions.Strength_push.args_of args) with
  | Known (start : Pose.observed), Ok a -> (
      let from = Frlg_actions.Strength_push.behind_boulder start a in
      match Route_target.place_of world from with
      | Ok place ->
          let at =
            List.fold_left
              (fun p _ -> Grid_geometry.Tile_pos.next p a.direction)
              from.at_tile (List.init a.tiles Fun.id)
          in
          ( Frlg_steps.with_boulder_pushed world place a.direction a.tiles,
            Known { from with at_tile = at; faces = Some a.direction } )
      | Error e -> (world, Unknown e))
  | _ -> (world, after_event pose event)

(* The pose after a route: where the walker reckons a walked one, as the
   runner takes it; after one not walked or failed, its target when that is
   one tile and a facing, else unknown. *)
let after_route id (route : Pokemon_engine.Pokemon_action.route) = function
  | Walked at | Walked_past_trainers at -> Known at
  | Failed _ | Not_walked _ -> (
      match route.target with
      | { map; tiles = [ at_tile ]; facing = Some _ as faces } ->
          Known { at_map = map; at_tile; faces }
      | _ -> Unknown (id ^ " was not walked, and its end has no one pose"))

(* After a [step]: one press from a known pose, as the runner reckons it
   (Route_step), unless the event declares its end. *)
let after_step world pose (event : Plan.event) direction =
  match (event.declared_after, pose) with
  | None, Known from -> (
      match Route_target.place_of world from with
      | Ok place -> (
          match Frlg_steps.press world place direction with
          | Some s ->
              Known (Route_target.observed_of world s.next (Some s.facing))
          | None -> Unknown (event.id ^ " (step) goes nowhere"))
      | Error e -> Unknown e)
  | _ -> after_event pose event

(* A plan's [legs], walked clean and swept as a route is. *)
let legs_outcome ?declared world pose legs =
  match pose with
  | Unknown why -> (Not_walked ("no start pose: " ^ why), [], [], [])
  | Known from -> (
      match Sim_walk.plan_legs ?declared world legs from with
      | Error outcome -> (outcome, [], [], [])
      | Ok planned -> Fault_sweep.sweep planned)

let after_legs id = function
  | Walked at | Walked_past_trainers at -> Known at
  | Failed _ | Not_walked _ -> Unknown (id ^ " (legs) was not walked")

(* A [ready] walks to its pose as a route does (Checkpoint_walks.walk_to). *)
let ready_route target : Pokemon_engine.Pokemon_action.route =
  { target; fight_wild = false; fight_trainers = false; avoid_holes = true }

let route_of_event (event : Plan.event) =
  match event.kind with
  | Game (Route route) -> Some route
  | Game (Ready target) -> Some (ready_route target)
  | _ -> None

let same_known_map p1 p2 =
  match (p1, p2) with
  | Known (a : Pokemon_engine.Pose.observed), Known b -> a.at_map = b.at_map
  | _ -> false

let apply_repel ~world ~fight_wild repel (outcome, lines, tallies, steps) =
  match outcome with
  | Walked _ | Walked_past_trainers _ ->
      let was_active = repel <> Repel_budget.Inactive in
      let report = Repel_budget.advance repel ~world ~fight_wild steps in
      let lines = lines @ Option.to_list (Repel_budget.format_line report) in
      let tallies = tallies @ Repel_budget.tally ~was_active report in
      (report.state, (outcome, lines, tallies))
  | Failed _ | Not_walked _ -> (repel, (outcome, lines, tallies))

let repel_after_use_item repel args =
  match Json_field.string_opt ~where:"" "item" args with
  | Ok (Some item) -> (
      match Repel_budget.steps_of_item item with
      | Some steps -> Repel_budget.Active steps
      | None -> repel)
  | _ -> repel

let push_tiles args =
  match Frlg_actions.Strength_push.args_of args with
  | Ok a -> a.tiles
  | Error _ -> 0

(* Each route, ready and legs event's id, outcome, sweep lines and sweep
   tallies. Both arms of a [Branch] are walked from the pre-branch pose and
   checked to converge before the next event. *)
let walk_plan (plan : Plan.t) =
  let rec go world pose repel walks = function
    | [] -> (world, pose, repel, walks)
    | (event : Plan.event) :: rest -> (
        let walked route =
          let raw =
            route_outcome ?declared:event.declared_after world pose route
          in
          let repel, ((outcome, _, _) as walk) =
            apply_repel ~world ~fight_wild:route.fight_wild repel raw
          in
          go world
            (after_route event.id route outcome)
            repel
            ((event.id, walk) :: walks)
            rest
        in
        match event.kind with
        | Game (Route route) -> walked route
        | Game (Ready target) -> walked (ready_route target)
        | Game (Legs { legs; _ }) ->
            let raw =
              legs_outcome ?declared:event.declared_after world pose legs
            in
            let repel, ((outcome, _, _) as walk) =
              apply_repel ~world ~fight_wild:false repel raw
            in
            go world
              (after_legs event.id outcome)
              repel
              ((event.id, walk) :: walks)
              rest
        | Game (Step direction) ->
            go world
              (after_step world pose event direction)
              (Repel_budget.decrement repel 1)
              walks rest
        | Named_action args when event.way = Some "push_boulder" ->
            let world, pose = after_push world pose event args in
            let repel = Repel_budget.decrement repel (push_tiles args) in
            go world pose repel walks rest
        | Named_action args when event.way = Some "use_item" ->
            let repel = repel_after_use_item repel args in
            go world (after_event pose event) repel walks rest
        | Branch { then_; else_; _ } ->
            walk_branch world pose repel walks event then_ else_ rest
        | _ -> go world (after_event pose event) repel walks rest)
  and walk_branch world pose repel walks event then_ else_ rest =
    let world_t, pose_t, repel_t, walks = go world pose repel walks then_ in
    let _world_e, pose_e, repel_e, walks = go world pose repel walks else_ in
    let merged_repel = Repel_budget.merge repel_t repel_e in
    if event.declared_after <> None then
      go world_t (after_event pose_t event) merged_repel walks rest
    else if pose_t = pose_e then go world_t pose_t merged_repel walks rest
    else
      match rest with
      | [] -> (world_t, pose_t, merged_repel, walks)
      | next :: after_next when same_known_map pose_t pose_e -> (
          match route_of_event next with
          | Some route ->
              let raw_t =
                route_outcome ?declared:next.declared_after world_t pose_t route
              in
              let raw_e =
                route_outcome ?declared:next.declared_after world_t pose_e route
              in
              let repel_t', ((o_t, _, _) as w_t) =
                apply_repel ~world:world_t ~fight_wild:route.fight_wild repel_t
                  raw_t
              in
              let repel_e', ((o_e, _, _) as w_e) =
                apply_repel ~world:world_t ~fight_wild:route.fight_wild repel_e
                  raw_e
              in
              let walks =
                (next.id, w_e) :: (next.id ^ " [then]", w_t) :: walks
              in
              let end_pose =
                match (o_t, o_e) with
                | (Walked _ | Walked_past_trainers _), _ ->
                    after_route next.id route o_e
                | _ -> Unknown (next.id ^ " [then] was not walked")
              in
              go world_t end_pose
                (Repel_budget.merge repel_t' repel_e')
                walks after_next
          | None -> diverge world_t merged_repel walks event rest)
      | _ -> diverge world_t merged_repel walks event rest
  and diverge world repel walks event rest =
    let fail =
      (event.id, (Failed "branch arms end at different poses", [], []))
    in
    go world (Unknown (event.id ^ " arms diverge")) repel (fail :: walks) rest
  in
  let _, _, _, walks =
    go loaded_world
      (start_pose plan.checkpoint)
      Repel_budget.Inactive [] plan.checkpoint.events
  in
  List.rev walks

let plan_files dir =
  Sys.readdir dir |> Array.to_list
  |> List.filter (fun name -> Filename.check_suffix name ".plan.json")
  |> List.sort compare

(* src/games/pokemon/frlg/programs/**/plans/*.plan.json, named by the
   path under programs/ ("dex/collection/plans/<file>") with "/" on every OS. *)
let rec program_plans ?(under = "") dir =
  Sys.readdir dir |> Array.to_list |> List.sort compare
  |> List.concat_map (fun name ->
         let path = Filename.concat dir name and under = under ^ name ^ "/" in
         if not (Sys.is_directory path) then []
         else if name = "plans" then
           List.map
             (fun file -> (under ^ file, Filename.concat path file))
             (plan_files path)
         else program_plans ~under path)

let kind_of = function
  | Walked _ | Walked_past_trainers _ -> "ok"
  | Failed _ -> "failed"
  | Not_walked _ -> "not walked"

(* A plan's walks to [walks_out], its sweep to [faults_out]: the outcomes and
   the sweep's tallies. *)
let print_plan ~walks_out ~faults_out (name, path) =
  let header out = Printf.fprintf out "== %s\n" name in
  match Plan_file.load path with
  | Error message ->
      header walks_out;
      Printf.fprintf walks_out "error: %s\n" message;
      ([], [])
  | Ok plan ->
      let walks = walk_plan plan in
      if walks <> [] then (
        header walks_out;
        List.iter
          (fun (id, (o, _, _)) ->
            Printf.fprintf walks_out "%s: %s\n" id (outcome_text o))
          walks);
      if List.exists (fun (_, (_, lines, _)) -> lines <> []) walks then (
        header faults_out;
        List.iter
          (fun (id, (_, lines, _)) ->
            List.iter (Printf.fprintf faults_out "%s: %s\n" id) lines)
          walks);
      ( List.map (fun (_, (o, _, _)) -> o) walks,
        List.concat_map (fun (_, (_, _, tallies)) -> tallies) walks )

(* walk_plans.exe <programs> <walks file> <faults file> *)
let () =
  let walks_out = open_out Sys.argv.(2)
  and faults_out = open_out Sys.argv.(3) in
  let printed =
    List.map (print_plan ~walks_out ~faults_out) (program_plans Sys.argv.(1))
  in
  let outcomes = List.concat_map fst printed in
  let count kind =
    List.length (List.filter (fun o -> kind_of o = kind) outcomes)
  in
  Printf.fprintf walks_out
    "== %d route events: %d ok, %d failed, %d not walked\n"
    (List.length outcomes) (count "ok") (count "failed") (count "not walked");
  List.iter
    (Printf.fprintf faults_out "%s\n")
    (Fault_sweep.totals (List.concat_map snd printed));
  close_out walks_out;
  close_out faults_out
