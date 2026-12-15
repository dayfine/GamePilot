open Checkpoint_state
open Checkpoint_battles
open Checkpoint_walks
module J = Json_field
module Failure = Pokemon_engine.Failure

let ( let* ) = Result.bind

type request = {
  slot : int;
  level : int;
  encounters : int;
  pace : Grid_geometry.Direction.t;
  heal_every : int;
  nurse : Pokemon_engine.Pose.grid option;
  round : bool;
}

let handles args = J.has "slot" args

let int_or ~where ~default key args =
  match J.find key args with
  | None | Some `Null -> Ok default
  | Some (`Int n) -> Ok n
  | Some _ -> Error (where ^ key ^ " must be an integer")

let bool_or ~where ~default key args =
  match J.find key args with
  | None | Some `Null -> Ok default
  | Some (`Bool b) -> Ok b
  | Some _ -> Error (where ^ key ^ " must be a boolean")

let decode_tile ~where = function
  | `List [ `Int x; `Int y ] -> Ok { Grid_geometry.Tile_pos.x; y }
  | _ -> Error (where ^ "tile must be [x, y]")

let decode_grid_pose ~where obj : (Pokemon_engine.Pose.grid, string) result =
  let* map = J.string ~where "map" obj in
  let* raw_tiles = J.list_opt ~where "tiles" obj in
  let* tiles =
    match raw_tiles with
    | None | Some [] -> Error (where ^ "tiles is missing")
    | Some xs -> J.map_list (decode_tile ~where) xs
  in
  let* facing =
    match J.find "facing" obj with
    | None | Some `Null -> Ok None
    | Some _ ->
        Result.map Option.some
          (Grid_maps.Grid_field.direction ~where "facing" obj)
  in
  Ok { Pokemon_engine.Pose.map; tiles; facing }

let default_encounters = 20
let default_heal_every = 25

let decode args =
  let where = "grind." in
  let* slot = J.int ~where "slot" args in
  let* level = J.int ~where "level" args in
  let* encounters =
    int_or ~where ~default:default_encounters "encounters" args
  in
  let* pace = Grid_maps.Grid_field.direction ~where "pace" args in
  let* heal_every =
    int_or ~where ~default:default_heal_every "heal_every" args
  in
  let* nurse_obj = J.object_opt ~where "nurse" args in
  let* nurse =
    match nurse_obj with
    | None -> Ok None
    | Some obj ->
        Result.map Option.some (decode_grid_pose ~where:"grind.nurse." obj)
  in
  let* round = bool_or ~where ~default:false "round" args in
  Ok { slot; level; encounters; pace; heal_every; nurse; round }

let read_level ~log slot =
  let members =
    Party_summary.read ~log
      ~read_level:(fun _ -> true)
      ~read_moves:(fun _ -> false)
      ()
  in
  match
    List.find_opt (fun (m : Room_policy.member) -> m.slot = slot) members
  with
  | Some { level = Some lv; _ } -> lv
  | _ -> Menu_input.fail "level_unread" "Story grind: could not read lead level"

let heal_trip t ~log nurse back_pose =
  Menu_input.raise_error (walk_to t nurse);
  Heal_and_save.heal_at_nurse ~log ();
  Menu_input.raise_error (walk_to t back_pose)

let maybe_heal t ~log req back_pose since_heal =
  match req.nurse with
  | Some nurse when req.heal_every > 0 && since_heal >= req.heal_every ->
      log "Story grind: healing at nurse.";
      heal_trip t ~log nurse back_pose;
      0
  | _ -> since_heal

let on_encounters_done ~log req ~fought lv =
  if req.round then
    log
      (Printf.sprintf
         "Story grind: round done (%d encounters, slot %d is Lv%d/%d)." fought
         req.slot lv req.level)
  else
    Menu_input.fail "grind_out_of_encounters"
      (Printf.sprintf "slot %d is Lv%d after %d encounters (wanted %d)" req.slot
         lv fought req.encounters)

let run_battles t req script (start : Pokemon_engine.Pose.observed) back_pose ()
    =
  let log = t.config.log in
  let rec loop ~fought ~since_heal lv =
    if lv >= req.level then
      log
        (Printf.sprintf "Story grind: slot %d reached Lv%d (target %d)."
           req.slot lv req.level)
    else if fought >= req.encounters then on_encounters_done ~log req ~fought lv
    else
      let since_heal = maybe_heal t ~log req back_pose since_heal in
      let find = find_battle t ~pace:req.pace ~patch:start.at_tile in
      find ();
      Menu_input.raise_error
        (Trainer_battles.play ~script ~log ~fight:(battle t) ~battles:1 ());
      Menu_input.raise_error (cure_statuses t);
      let lv = read_level ~log req.slot in
      log
        (Printf.sprintf "Story grind: battle %d/%d, slot %d is Lv%d/%d."
           (fought + 1) req.encounters req.slot lv req.level);
      loop ~fought:(fought + 1) ~since_heal:(since_heal + 1) lv
  in
  let lv = read_level ~log req.slot in
  log
    (Printf.sprintf "Story grind: slot %d starts at Lv%d (target %d)." req.slot
       lv req.level);
  loop ~fought:0 ~since_heal:0 lv;
  Menu_input.raise_error (walk_to t back_pose)

let level_check_tolerance = 2

let check t (_ : Pokemon_engine.Plan.event) args =
  let log = t.config.log in
  match J.int ~where:"grind_check." "slot" args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok slot ->
      Menu_input.run (fun () ->
          let lv = read_level ~log slot in
          log (Printf.sprintf "Grind check: slot %d is Lv%d." slot lv))

let read_level_for_check t ~log slot =
  let need_moves = t.party_moves = None in
  let members =
    Party_summary.read ~log
      ~read_level:(fun _ -> true)
      ~read_moves:(fun _ -> need_moves)
      ()
  in
  if need_moves && members <> [] then t.party_moves <- Some members;
  match
    List.find_opt (fun (m : Room_policy.member) -> m.slot = slot) members
  with
  | Some { level = Some lv; _ } -> lv
  | _ -> Menu_input.fail "level_unread" "Story grind: could not read lead level"

let check_level t ~log slot min_lv () =
  let lv = read_level_for_check t ~log slot in
  if lv >= min_lv then
    log (Printf.sprintf "Level: slot %d is Lv%d, at least %d." slot lv min_lv)
  else if lv + level_check_tolerance >= min_lv then
    log
      (Printf.sprintf "Level: slot %d is Lv%d, within %d of %d: going on." slot
         lv level_check_tolerance min_lv)
  else
    Menu_input.fail "level_below"
      (Printf.sprintf "slot %d is Lv%d, below %d" slot lv min_lv)

let decode_level args =
  let* slot = J.int ~where:"level." "slot" args in
  let* min_lv = J.int ~where:"level." "min" args in
  Ok (slot, min_lv)

let level t (_ : Pokemon_engine.Plan.event) args =
  match decode_level args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok (slot, min_lv) ->
      Menu_input.run (check_level t ~log:t.config.log slot min_lv)

let run t (_ : Pokemon_engine.Plan.event) args =
  match decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok req ->
      let start = Paced_battle.reckoned t.at in
      let back_pose = Paced_battle.back_on_patch ~pace:req.pace start in
      let* party = Trainer_attackers.read ~log:t.config.log in
      let* plan = Trainer_attackers.plan party in
      let script = Trainer_battles.damage_script plan in
      Menu_input.run (run_battles t req script start back_pose)
