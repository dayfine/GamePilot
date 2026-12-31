(* Structural contract across every static legendary chain in frlg.legendaries:
   each group starts anywhere outdoors, walks to a pose matching its static_rng
   catch checkpoint (after heal_party and save_game), leaves from its last catch
   pose depositing every caught species to end outside a Kanto Pokemon Center,
   and every static legendary is wired in shiny_living_dex.json. *)

open OUnit2
open Matchers
open Frlg_checkpoints
module Plan = Pokemon_engine.Plan
module Pose = Pokemon_engine.Pose

let plans_dir =
  Result.get_ok
    (Repo_io.Repo_files.require
       "src/games/pokemon/frlg/programs/dex/legendaries/plans")

let plan_path id = Filename.concat plans_dir (id ^ ".plan.json")
let load id = Result.get_ok (Plan_file.load (plan_path id))

let all_plan_ids =
  Sys.readdir plans_dir |> Array.to_list
  |> List.filter (fun name -> Filename.check_suffix name ".plan.json")
  |> List.sort String.compare
  |> List.map (fun name -> Filename.chop_suffix name ".plan.json")

type catch_stop = { species : string; to_spot : string; catch : string }

type chain = {
  name : string;
  start_id : string;
  catches : catch_stop list;
  leave : string;
}

let chains =
  [
    {
      name = "zapdos";
      start_id = "00-to-power-plant";
      catches =
        [
          {
            species = "zapdos";
            to_spot = "01-zapdos-front";
            catch = "02-zapdos";
          };
        ];
      leave = "03-leave-power-plant";
    };
    {
      name = "articuno";
      start_id = "10-seafoam-west-entrance";
      catches =
        [
          {
            species = "articuno";
            to_spot = "15-seafoam-articuno-front";
            catch = "16-articuno";
          };
        ];
      leave = "17-leave-seafoam";
    };
    {
      name = "moltres";
      start_id = "20-to-mt-ember";
      catches =
        [
          {
            species = "moltres";
            to_spot = "21-mt-ember-moltres-front";
            catch = "22-moltres";
          };
        ];
      leave = "23-leave-mt-ember";
    };
    {
      name = "mewtwo";
      start_id = "30-to-cerulean-cave";
      catches =
        [
          {
            species = "mewtwo";
            to_spot = "31-mewtwo-front";
            catch = "32-mewtwo";
          };
        ];
      leave = "33-leave-cerulean-cave";
    };
    {
      name = "ho-oh/lugia";
      start_id = "40-to-navel-rock";
      catches =
        [
          { species = "ho-oh"; to_spot = "41-ho-oh-front"; catch = "42-ho-oh" };
          { species = "lugia"; to_spot = "43-lugia-front"; catch = "44-lugia" };
        ];
      leave = "45-leave-navel-rock";
    };
    {
      name = "deoxys";
      start_id = "50-to-birth-island";
      catches =
        [
          {
            species = "deoxys";
            to_spot = "51-triangle-puzzle";
            catch = "52-deoxys";
          };
        ];
      leave = "53-leave-birth-island";
    };
  ]

let grid_pose_of_event (event : Plan.event) =
  match (event.declared_after, event.kind) with
  | Some (Pose.Grid g), _ -> Some g
  | None, Plan.Game (Route r) -> Some r.target
  | None, Plan.Game (Ready g) -> Some g
  | _ -> None

let last_grid_pose (plan : Plan.t) =
  let events = Plan.flatten_events plan.checkpoint.events in
  List.fold_left
    (fun acc ev ->
      match grid_pose_of_event ev with Some g -> Some g | None -> acc)
    None events

let start_grid (plan : Plan.t) =
  match plan.checkpoint.start with Some (Pose.Grid g) -> Some g | _ -> None

let end_grid_after_catch (plan : Plan.t) =
  match last_grid_pose plan with Some g -> Some g | None -> start_grid plan

let pose_eq = equal_to ~printer:Pose.grid_to_string

let static_rng_species (event : Plan.event) =
  match (event.way, event.kind) with
  | Some "static_rng", Plan.Named_action args ->
      Result.to_option (Json_field.string ~where:"" "species" args)
  | _ -> None

let deposited_species (plan : Plan.t) =
  let of_event (event : Plan.event) =
    match (event.way, event.kind) with
    | Some "pc_deposit", Plan.Named_action args -> (
        match Json_field.list_opt ~where:"" "species" args with
        | Ok (Some items) ->
            Result.value ~default:[] (Json_field.strings "" (`List items))
        | _ -> [])
    | _ -> []
  in
  List.concat_map of_event (Plan.flatten_events plan.checkpoint.events)

let index_of pred xs =
  let rec go i = function
    | [] -> None
    | x :: rest -> if pred x then Some i else go (i + 1) rest
  in
  go 0 xs

let precedes a b = match (a, b) with Some i, Some j -> i < j | _ -> false

let is_adjacent a b =
  let rec go = function
    | x :: (y :: _ as rest) -> (x = a && y = b) || go rest
    | _ -> false
  in
  go all_plan_ids

let pose_of_place (p : Frlg_places.Place_table.place) : Pose.grid =
  { map = p.map; tiles = [ p.stand ]; facing = Some p.facing }

let kanto_center_outside_poses =
  let table = Result.get_ok (Frlg_places.Place_table.load ()) in
  Frlg_places.Towns.towns (Frlg_places.Place_table.towns table)
  |> List.filter_map (fun (t : Frlg_places.Towns.town) ->
         Option.map
           (fun name ->
             pose_of_place
               (Result.get_ok (Frlg_places.Place_table.find table name)))
           t.outside)

let test_group_start (c : chain) _ =
  let plan = load c.start_id in
  assert_that plan.checkpoint.start
    (is_some_and
       (equal_to ~printer:Pose.to_string (Pose.Anywhere Pose.Outdoors)))

let test_catch_stop (stop : catch_stop) _ =
  assert_bool
    (Printf.sprintf "%s immediately precedes %s" stop.to_spot stop.catch)
    (is_adjacent stop.to_spot stop.catch);
  let to_spot = load stop.to_spot and catch = load stop.catch in
  let catch_start = Option.get (start_grid catch) in
  assert_that (last_grid_pose to_spot) (is_some_and (pose_eq catch_start));
  let events = Plan.flatten_events catch.checkpoint.events in
  let heal_idx =
    index_of (fun (e : Plan.event) -> e.way = Some "heal_party") events
  and save_idx =
    index_of (fun (e : Plan.event) -> e.way = Some "save_game") events
  and rng_idx =
    index_of (fun e -> static_rng_species e = Some stop.species) events
  in
  assert_bool
    (stop.catch ^ ": heal_party precedes save_game")
    (precedes heal_idx save_idx);
  assert_bool
    (stop.catch ^ ": save_game precedes static_rng for " ^ stop.species)
    (precedes save_idx rng_idx)

let test_chain_leave (c : chain) _ =
  let last_catch = List.nth c.catches (List.length c.catches - 1) in
  let catch_plan = load last_catch.catch and leave_plan = load c.leave in
  let expected_start = Option.get (end_grid_after_catch catch_plan) in
  assert_that (start_grid leave_plan) (is_some_and (pose_eq expected_start));
  let deposits = deposited_species leave_plan in
  List.iter
    (fun (stop : catch_stop) ->
      assert_bool
        (Printf.sprintf "%s deposits %s" c.leave stop.species)
        (List.mem stop.species deposits))
    c.catches;
  let end_pose = Option.get (last_grid_pose leave_plan) in
  assert_bool
    (Printf.sprintf "%s ends outside a Kanto Pokemon Center (got %s)" c.leave
       (Pose.grid_to_string end_pose))
    (List.mem end_pose kanto_center_outside_poses)

let test_all_static_rng_covered _ =
  let plan_species =
    List.concat_map
      (fun id ->
        Plan.flatten_events (load id).checkpoint.events
        |> List.filter_map static_rng_species)
      all_plan_ids
    |> List.sort String.compare
  in
  let chain_species =
    List.concat_map (fun c -> List.map (fun s -> s.species) c.catches) chains
    |> List.sort String.compare
  in
  assert_that plan_species
    (equal_to ~printer:(String.concat ", ") chain_species)

let living_dex_checkpoints () =
  let json =
    Result.get_ok
      (Repo_io.Repo_files.read_json Frlg_actions.Living_dex_evolutions.asset)
  in
  let open Yojson.Safe.Util in
  json |> member "needs" |> to_list
  |> List.map (fun entry ->
         ( entry |> member "species" |> to_string,
           entry |> member "checkpoint" |> to_string_option ))

let test_living_dex_wiring _ =
  let wired = living_dex_checkpoints () in
  let all_stops = List.concat_map (fun c -> c.catches) chains in
  List.iter
    (fun (stop : catch_stop) ->
      let expected = Some ("frlg.legendaries " ^ stop.catch) in
      assert_that
        (List.assoc_opt stop.species wired |> Option.join)
        (equal_to ~printer:(Option.value ~default:"null") expected))
    all_stops

let chain_tests (c : chain) =
  (c.name ^ ": starts anywhere outdoors" >:: test_group_start c)
  :: List.map
       (fun s -> s.species ^ ": to-spot matches catch" >:: test_catch_stop s)
       c.catches
  @ [
      c.name ^ ": leave deposits catch and ends outside Center"
      >:: test_chain_leave c;
    ]

let suite =
  "legendaries_chains"
  >::: List.concat_map chain_tests chains
       @ [
           "every static_rng legendary in frlg.legendaries is tested"
           >:: test_all_static_rng_covered;
           "every static legendary in shiny_living_dex.json points to its catch"
           >:: test_living_dex_wiring;
         ]

let () = run_test_tt_main suite
