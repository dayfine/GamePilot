(* Every route and legs event of the BDSP program plans planned on BDSP's maps
   (Bdsp_world, Bdsp_steps), for the golden test (plan_routes.golden): one line
   per event with its legs and where they end, the plans under the directory
   given (the build tree's copy of src/games/pokemon/bdsp/programs). A route is
   planned from the pose the plan gives before it: the checkpoint's start, an
   event's declared end, a step pressed once, or the last walk's end; from each
   tile of a pose that lists several, a line each. A walk that cannot be
   planned is listed with why. *)

open Grid_maps
open Bdsp_overworld
module Plan = Pokemon_engine.Plan
module Pose = Pokemon_engine.Pose
module Leg = Grid_planning.Leg

let world =
  match Bdsp_world.load () with
  | Ok maps -> Bdsp_steps.world maps
  | Error e -> failwith e

(* Where the player may stand: one of the tiles, or a reason none is known. *)
type pose = Known of Pose.observed list | Unknown of string

let of_grid ~why : Pose.t option -> pose = function
  | Some (Grid { map; tiles = _ :: _ as tiles; facing }) ->
      Known
        (List.map
           (fun at_tile -> { Pose.at_map = map; at_tile; faces = facing })
           tiles)
  | _ -> Unknown why

let leg_text (leg : Connected_maps.place Leg.t) =
  let d = Grid_geometry.Direction.name leg.direction in
  match leg.kind with
  | Walk { tiles; to_wall } ->
      Printf.sprintf "%s %d%s" d tiles (if to_wall then " (to wall)" else "")
  | Face -> "face " ^ d
  | Special_step _ -> d ^ " (special)"

(* The legs' end, facing the last leg's way. *)
let walk_end legs =
  let last = List.nth legs (List.length legs - 1) in
  Bdsp_route.observed_of world last.Leg.finish (Some last.facing_after)

let planned label from = function
  | Error e -> (Printf.sprintf "%s: NOT PLANNED: %s" label e, None)
  | Ok [] -> (Printf.sprintf "%s: already there" label, Some from)
  | Ok legs ->
      let at = walk_end legs in
      ( Printf.sprintf "%s: %s; on %s" label
          (String.concat ", " (List.map leg_text legs))
          (Pose.observed_to_string at),
        Some at )

(* The walk from each tile the pose allows: a line each, and the ends. *)
let from_pose id pose plan_walk =
  match pose with
  | Unknown why -> ([ Printf.sprintf "%s: no start pose: %s" id why ], pose)
  | Known froms ->
      let one (from : Pose.observed) =
        let label =
          if List.length froms = 1 then id
          else id ^ " from " ^ Grid_geometry.Tile_pos.to_string from.at_tile
        in
        match Bdsp_route.place_of world from with
        | Error e -> planned label from (Error e)
        | Ok place -> planned label from (plan_walk place from)
      in
      let lines, ends = List.split (List.map one froms) in
      let ends = List.sort_uniq compare (List.filter_map Fun.id ends) in
      if List.length ends = List.length froms || List.length ends = 1 then
        (lines, Known ends)
      else (lines, Unknown (id ^ " was not planned from every tile"))

let declared pose (event : Plan.event) =
  match event.declared_after with
  | Some _ as p -> of_grid ~why:(event.id ^ " declares no tile") p
  | None -> pose

let pressed (event : Plan.event) d (from : Pose.observed) =
  Result.bind (Bdsp_route.place_of world from) (fun place ->
      match Bdsp_steps.press world place d with
      | Some s -> Ok (Bdsp_route.observed_of world s.next (Some d))
      | None -> Error (event.id ^ " (step) goes nowhere"))

let step pose (event : Plan.event) d =
  match (event.declared_after, pose) with
  | None, Known froms -> (
      match List.map (pressed event d) froms with
      | results when List.for_all Result.is_ok results ->
          Known (List.map Result.get_ok results)
      | _ -> Unknown (event.id ^ " (step) goes nowhere from a tile"))
  | _ -> declared pose event

let moves (event : Plan.event) =
  match event.kind with Talk | Game Heal -> false | _ -> true

let after_other pose (event : Plan.event) =
  match event.declared_after with
  | Some _ -> declared pose event
  | None when moves event -> Unknown (event.id ^ " declares no end")
  | None -> pose

let event_line pose (event : Plan.event) =
  match event.kind with
  | Game (Route r) ->
      from_pose event.id pose (fun place (from : Pose.observed) ->
          Bdsp_route.plan world ~from:place ~facing:from.faces r.target)
  | Game (Legs { legs; _ }) ->
      let lines, after =
        from_pose event.id pose (fun place _ ->
            Bdsp_route.plan_legs world ~from:place legs)
      in
      (lines, declared after event)
  | Game (Step d) -> ([], step pose event d)
  | _ -> ([], after_other pose event)

let print_plan path =
  match Pokemon_engine.Plan_decode.load path with
  | Error e -> print_endline ("error: " ^ e)
  | Ok plan ->
      let start =
        of_grid ~why:"the checkpoint starts on no tile" plan.checkpoint.start
      in
      ignore
        (List.fold_left
           (fun pose event ->
             let lines, after = event_line pose event in
             List.iter print_endline lines;
             after)
           start plan.checkpoint.events)

let () =
  let dir = Sys.argv.(1) in
  Sys.readdir dir |> Array.to_list
  |> List.filter (fun f -> Filename.check_suffix f ".plan.json")
  |> List.sort compare
  |> List.iter (fun file ->
         print_endline ("== " ^ file);
         print_plan (Filename.concat dir file))
