(* Ported from the fork's AutoStory/PokemonFRLG_AutoStoryTrashCans.cpp and
   open_gym_door / talk_and_count_pages in AutoStoryEvents / AutoStoryActions. *)

open Checkpoint_state
open Checkpoint_walks
open Frlg_readers
module Failure = Pokemon_engine.Failure

let ( let* ) = Result.bind
let cols = 5
let rows = 3
let top_can_y = 10
let max_checks = 120
let talk_hold_ms = 160
let talk_open_timeout_ms = 3000
let page_read_wait_ms = 1500
let page_advance_cooldown_ms = 1200

type pages = One | Two

let row_order row =
  let base = (row * cols) + 1 in
  let xs = List.init cols (fun i -> base + i) in
  if row mod 2 = 1 then List.rev xs else xs

let search_order = List.concat (List.init rows row_order)

let can_tile can =
  let idx = can - 1 in
  {
    Grid_geometry.Tile_pos.x = 1 + (2 * (idx mod cols));
    y = top_can_y + (2 * (idx / cols));
  }

let can_stand can : Pokemon_engine.Pose.grid =
  let tile = can_tile can in
  {
    map = "VermilionCity_Gym";
    tiles = [ { tile with y = tile.y - 1 } ];
    facing = Some Grid_geometry.Direction.South;
  }

let neighbors can =
  let col = (can - 1) mod cols in
  let acc = [] in
  let acc = if col > 0 then (can - 1) :: acc else acc in
  let acc = if can <= cols * (rows - 1) then (can + cols) :: acc else acc in
  let acc = if col < cols - 1 then (can + 1) :: acc else acc in
  if can > cols then (can - cols) :: acc else acc

let index_in_order can =
  let rec loop i = function
    | [] -> 0
    | x :: _ when x = can -> i
    | _ :: tl -> loop (i + 1) tl
  in
  loop 0 search_order

let order_at i = List.nth search_order (i mod List.length search_order)

let guess_beside first =
  let beside = neighbors first in
  let at = index_in_order first in
  let n = List.length search_order in
  let rec loop c =
    if c >= n then List.hd beside
    else
      let cand = order_at (at + c) in
      if List.mem cand beside then cand else loop (c + 1)
  in
  loop 1

let advance_and_count ~log () =
  let cmds =
    [
      Wire.Wait { wait_ms = page_read_wait_ms };
      Wire.press ~hold_ms:talk_hold_ms ~cooldown_ms:page_advance_cooldown_ms
        [ Wire.A ];
    ]
  in
  ignore (Effects.submit cmds);
  let still_up =
    Option.fold ~none:false ~some:Dialog.dialog_up (Effects.read ())
  in
  let result = if still_up then Two else One in
  log (Printf.sprintf "Trash cans: %d page(s)." (if still_up then 2 else 1));
  Overworld_return.mash_until_overworld ~log ();
  Some result

let talk_and_count_pages ~log () =
  let press_a = Wire.press ~hold_ms:talk_hold_ms ~cooldown_ms:0 [ Wire.A ] in
  Effects.with_probes Screen_facts.probes (fun () ->
      ignore (Effects.submit [ press_a ]);
      match Effects.await ~timeout_ms:talk_open_timeout_ms Dialog.dialog_up with
      | Effects.Timeout -> None
      | Holds _ -> advance_and_count ~log ())

let at_stand (t : Checkpoint_state.t) (stand : Pokemon_engine.Pose.grid) =
  match (t.at, stand.tiles) with
  | Some here, [ tile ] ->
      here.at_map = stand.map && here.at_tile = tile
      && here.faces = stand.facing
  | _ -> false

let walk_to_can t stand =
  if at_stand t stand then Ok ()
  else walk_to ~gait:Frlg_overworld.Route_legs.Walking t stand

let check_can t can =
  let log = t.config.log in
  let* () = walk_to_can t (can_stand can) in
  let res = ref None in
  let* () = Menu_input.run (fun () -> res := talk_and_count_pages ~log ()) in
  match !res with
  | Some p -> Ok p
  | None ->
      Error
        (Failure.cause "trash_cans_failed"
           (Printf.sprintf "can %d: no dialog" can))

let log_door_open ~log can checks resets =
  log
    (Printf.sprintf
       "Trash cans: 2nd switch under can %d; door open (%d checks, %d resets)."
       can checks resets)

let step_result ~log can checks resets next first p =
  match (first, p) with
  | None, Two ->
      log (Printf.sprintf "Trash cans: 1st switch under can %d." can);
      `Continue (checks, resets, next, Some can)
  | None, One -> `Continue (checks, resets, next + 1, None)
  | Some _, One ->
      log_door_open ~log can checks resets;
      `Done
  | Some _, Two ->
      let resets = resets + 1 in
      log (Printf.sprintf "Trash cans: reset at can %d (%d)." can resets);
      `Continue (checks, resets, index_in_order can, None)

let solve ~log check =
  let rec loop checks resets next first =
    if checks >= max_checks then
      Error
        (Failure.cause "trash_cans_gave_up"
           (Printf.sprintf "still shut after %d checks" checks))
    else
      let can = Option.fold ~none:(order_at next) ~some:guess_beside first in
      let* p = check can in
      match step_result ~log can (checks + 1) resets next first p with
      | `Done -> Ok ()
      | `Continue (c, r, n, f) -> loop c r n f
  in
  loop 0 0 0 None

let run t (_ : Pokemon_engine.Plan.event) (_ : Json_field.obj) =
  solve ~log:t.config.log (check_can t)
