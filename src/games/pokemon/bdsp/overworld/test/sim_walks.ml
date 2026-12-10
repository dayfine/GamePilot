(* Every walk of the BDSP program plans that plans (Planned_walks) walked on the
   overworld sim with BDSP's step model (Bdsp_overworld_sim), for the golden
   test (sim_walks.golden). BDSP has no walker yet, so each planned leg is
   pressed directly: a walk held for its tiles' time (a turn's tile more when
   the player faces another way), a turn tapped. One line per walk: the
   presses, where the sim left the player, and whether that is the plan's end;
   then anything the sim noted. *)

open Grid_maps
open Bdsp_overworld
module Pose = Pokemon_engine.Pose
module Leg = Grid_planning.Leg
module G = Grid_sim_fixtures.Overworld_sim
module T = Grid_sim_fixtures.Screen_timeline
module W = Planned_walks
module S = Bdsp_overworld_sim

let tap_ms = 100
let release_ms = 100

let button_of : Grid_geometry.Direction.t -> Wire.button = function
  | North -> Up
  | South -> Down
  | West -> Left
  | East -> Right

let press d hold_ms =
  ignore
    (Effects.submit
       [ Wire.press ~hold_ms ~cooldown_ms:release_ms [ button_of d ] ])

(* A walk leg's hold: each of its steps' time, replayed from its start, and
   a tile more to turn first. *)
let hold_ms (sim : _ G.t) d tiles (start : Connected_maps.place) =
  let rec go at n acc =
    if n = 0 then acc
    else
      match Bdsp_steps.press sim.world at d with
      | None -> acc
      | Some s ->
          go s.next (n - 1)
            (acc + S.steps.step_ms sim.world ~running:false at d s.next)
  in
  let turn = if sim.facing <> d then S.tile_ms d else 0 in
  turn + go start tiles 0

let press_leg sim (leg : Connected_maps.place Leg.t) =
  match leg.kind with
  | Walk { tiles; _ } ->
      press leg.direction (hold_ms sim leg.direction tiles leg.start)
  | Face -> press leg.direction tap_ms
  | Special_step _ -> ()

let walked (w : W.walk) legs =
  match Bdsp_route.place_of W.world w.from with
  | Error e -> Printf.sprintf "%s: NOT WALKED: %s" w.label e
  | Ok place ->
      let facing =
        Option.value w.from.faces ~default:Grid_geometry.Direction.South
      in
      let sim = G.create ~game:S.game W.world place facing in
      G.run sim (fun () -> List.iter (press_leg sim) legs);
      let at = Bdsp_route.observed_of W.world sim.place (Some sim.facing) in
      let planned = W.walk_end legs in
      let verdict =
        if at = planned then "as planned"
        else "OFF PLAN: planned " ^ Pose.observed_to_string planned
      in
      String.concat "\n"
        (Printf.sprintf "%s: %s; on %s, %s" w.label
           (T.presses_text sim.screen)
           (Pose.observed_to_string at)
           verdict
        :: (List.rev_map (fun n -> "  " ^ n) sim.notes
           @ List.rev_map (fun v -> "  VIOLATION: " ^ v) sim.violations))

let entry_line = function
  | W.Walk ({ legs = Ok (_ :: _ as legs); _ } as w) -> Some (walked w legs)
  | _ -> None

let () =
  List.iter
    (fun (file, entries) ->
      print_endline ("== " ^ file);
      match entries with
      | Error e -> print_endline ("error: " ^ e)
      | Ok entries ->
          List.iter print_endline (List.filter_map entry_line entries))
    (W.of_dir Sys.argv.(1))
