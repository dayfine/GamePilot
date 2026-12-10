(* Every route and legs event of a BDSP program plan planned on BDSP's maps
   (Bdsp_world, Bdsp_steps), from the pose the plan gives before it: the
   checkpoint's start, an event's declared end, a step pressed once, or the
   last walk's end; from each tile of a pose that lists several, a walk each.
   Read by plan_routes (the planned legs) and sim_walks (those legs walked on
   the overworld sim). *)

open Grid_maps
open Bdsp_overworld
module Plan = Pokemon_engine.Plan
module Pose = Pokemon_engine.Pose
module Leg = Grid_planning.Leg

let world =
  match Bdsp_world.load () with
  | Ok maps -> Bdsp_steps.world maps
  | Error e -> failwith e

(* One walk planned: its event (and start tile, when the pose lists several),
   where it starts, and its legs or why there are none. *)
type walk = {
  label : string;
  from : Pose.observed;
  legs : (Connected_maps.place Leg.t list, string) result;
}

type entry = Walk of walk | No_start of { id : string; why : string }

(* Where the player may stand: one of the tiles, or a reason none is known. *)
type pose = Known of Pose.observed list | Unknown of string

let of_grid ~why : Pose.t option -> pose = function
  | Some (Grid { map; tiles = _ :: _ as tiles; facing }) ->
      Known
        (List.map
           (fun at_tile -> { Pose.at_map = map; at_tile; faces = facing })
           tiles)
  | _ -> Unknown why

(* The legs' end, facing the last leg's way. *)
let walk_end legs =
  let last = List.nth legs (List.length legs - 1) in
  Bdsp_route.observed_of world last.Leg.finish (Some last.facing_after)

(* Where a walk leaves the player, if it was planned. *)
let walk_after w =
  match w.legs with
  | Error _ -> None
  | Ok [] -> Some w.from
  | Ok legs -> Some (walk_end legs)

(* The walk from each tile the pose allows, and the ends. *)
let from_pose id pose plan_walk =
  match pose with
  | Unknown why -> ([ No_start { id; why } ], pose)
  | Known froms ->
      let one (from : Pose.observed) =
        let label =
          if List.length froms = 1 then id
          else id ^ " from " ^ Grid_geometry.Tile_pos.to_string from.at_tile
        in
        let legs =
          Result.bind (Bdsp_route.place_of world from) (fun place ->
              plan_walk place from)
        in
        { label; from; legs }
      in
      let walks = List.map one froms in
      let ends = List.sort_uniq compare (List.filter_map walk_after walks) in
      let after =
        if List.length ends = List.length froms || List.length ends = 1 then
          Known ends
        else Unknown (id ^ " was not planned from every tile")
      in
      (List.map (fun w -> Walk w) walks, after)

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

let event_entries pose (event : Plan.event) =
  match event.kind with
  | Game (Route r) ->
      from_pose event.id pose (fun place (from : Pose.observed) ->
          Bdsp_route.plan world ~from:place ~facing:from.faces r.target)
  | Game (Legs { legs; _ }) ->
      let entries, after =
        from_pose event.id pose (fun place _ ->
            Bdsp_route.plan_legs world ~from:place legs)
      in
      (entries, declared after event)
  | Game (Step d) -> ([], step pose event d)
  | _ -> ([], after_other pose event)

let of_plan (plan : Plan.t) =
  let start =
    of_grid ~why:"the checkpoint starts on no tile" plan.checkpoint.start
  in
  let _, entries =
    List.fold_left
      (fun (pose, acc) event ->
        let entries, after = event_entries pose event in
        (after, List.rev_append entries acc))
      (start, []) plan.checkpoint.events
  in
  List.rev entries

(* Each plan file under [dir], in name order, with its walks or why it does
   not load. *)
let of_dir dir =
  Sys.readdir dir |> Array.to_list
  |> List.filter (fun f -> Filename.check_suffix f ".plan.json")
  |> List.sort compare
  |> List.map (fun file ->
         ( file,
           Result.map of_plan
             (Pokemon_engine.Plan_decode.load (Filename.concat dir file)) ))
