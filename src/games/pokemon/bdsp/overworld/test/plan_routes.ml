(* Every route and legs event of the BDSP program plans planned on BDSP's maps
   (Planned_walks), for the golden test (plan_routes.golden): one line per
   walk with its legs and where they end, the plans under the directory given
   (the build tree's copy of src/games/pokemon/bdsp/programs). A walk that
   cannot be planned is listed with why. *)

open Grid_maps
module Pose = Pokemon_engine.Pose
module Leg = Grid_planning.Leg
module W = Planned_walks

let leg_text (leg : Connected_maps.place Leg.t) =
  let d = Grid_geometry.Direction.name leg.direction in
  match leg.kind with
  | Walk { tiles; to_wall } ->
      Printf.sprintf "%s %d%s" d tiles (if to_wall then " (to wall)" else "")
  | Face -> "face " ^ d
  | Special_step _ -> d ^ " (special)"

let entry_line = function
  | W.No_start { id; why } -> Printf.sprintf "%s: no start pose: %s" id why
  | Walk { label; legs = Error e; _ } ->
      Printf.sprintf "%s: NOT PLANNED: %s" label e
  | Walk { label; legs = Ok []; _ } -> Printf.sprintf "%s: already there" label
  | Walk { label; legs = Ok legs; _ } ->
      Printf.sprintf "%s: %s; on %s" label
        (String.concat ", " (List.map leg_text legs))
        (Pose.observed_to_string (W.walk_end legs))

let () =
  List.iter
    (fun (file, entries) ->
      print_endline ("== " ^ file);
      match entries with
      | Error e -> print_endline ("error: " ^ e)
      | Ok entries -> List.iter (fun e -> print_endline (entry_line e)) entries)
    (W.of_dir Sys.argv.(1))
