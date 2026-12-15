(* Additional fault classes for the FireRed plan fault sweep (Fault_sweep):
   - map-seam optical-flow drop: 2-tile stall on an open, non-warp outdoor
     connection leg (models optical flow dropping frames across a map seam);
   - walk_into door-turn overshoot: 1-tile step forward on the final turn tap
     or final hold when the route ends facing a Walk_into warp. *)

open Grid_maps
open Grid_geometry
open Frlg_overworld
module Sim = Frlg_overworld_fixtures.Overworld_sim

let map_seam_class_name = "map-seam optical-flow drop"
let door_overshoot_class_name = "walk_into door-turn overshoot"
let map_seam_stall_tiles = 2

type extra_counts = {
  open_connections : (int * string) list;
  door_overshoot : (string * (unit -> Sim.faults)) list;
}

(* Step through [planned.legs] in order, counting every 1-based connection step
   and recording those on open, non-warp outdoor legs. *)
let open_connections (planned : Sim_walk.planned) =
  let world = planned.world in
  let conn_idx = ref 0 in
  let found = ref [] in
  let walk_leg (leg : Connected_maps.place Grid_planning.Leg.t) =
    match leg.kind with
    | Grid_planning.Leg.Walk { tiles; to_wall } ->
        let open_outdoor = (not to_wall) && not leg.warps in
        let rec step cur remaining =
          if remaining > 0 then
            match Frlg_steps.press world cur leg.direction with
            | None -> ()
            | Some s ->
                if s.connection then (
                  incr conn_idx;
                  let next_map = Connected_maps.map world.maps s.next.map in
                  if open_outdoor && next_map.allow_running then
                    let from_name =
                      (Connected_maps.map world.maps cur.map).name
                    in
                    let label =
                      Printf.sprintf "%s -> %s" from_name next_map.name
                    in
                    found := (!conn_idx, label) :: !found);
                step s.next (remaining - 1)
        in
        step leg.start tiles
    | Face | Special_step _ -> ()
  in
  List.iter walk_leg planned.legs;
  List.rev !found

let faces_walk_into (world : Frlg_steps.world) (place : Connected_maps.place)
    (d : Direction.t) =
  let map = Connected_maps.map world.maps place.map in
  let ahead = Tile_pos.next place.tile d in
  match Warp_steps.warp_at world.landings map ahead with
  | Some { enter = Map_features.Walk_into; _ } -> true
  | _ -> false

let last_is_face_turn (planned : Sim_walk.planned) =
  match List.rev planned.legs with
  | { kind = Grid_planning.Leg.Face; direction; _ } :: prev ->
      let before =
        match prev with
        | leg :: _ -> Some leg.facing_after
        | [] -> planned.faces
      in
      before <> Some direction
  | _ -> false

let door_overshoot (planned : Sim_walk.planned) (sim : Sim.t) =
  if not (faces_walk_into planned.world sim.place sim.facing) then []
  else if last_is_face_turn planned && sim.turn_taps > 0 then
    let k = sim.turn_taps in
    [
      ( Printf.sprintf "turn tap %d" k,
        fun () -> { Sim.no_faults with overshoots_turn_tap = (fun n -> n = k) }
      );
    ]
  else if sim.holds > 0 then
    let k = sim.holds in
    [
      ( Printf.sprintf "hold %d" k,
        fun () -> { Sim.no_faults with extra_step_on_hold = (fun n -> n = k) }
      );
    ]
  else []

let collect planned sim =
  {
    open_connections = open_connections planned;
    door_overshoot = door_overshoot planned sim;
  }

let map_seam_variants counts =
  List.map
    (fun (k, label) ->
      ( Printf.sprintf "connection step %d (%s)" k label,
        fun () ->
          {
            Sim.no_faults with
            connection_stall_tiles =
              (fun n _ -> if n = k then map_seam_stall_tiles else 0);
          } ))
    counts.open_connections

let door_overshoot_variants counts = counts.door_overshoot
