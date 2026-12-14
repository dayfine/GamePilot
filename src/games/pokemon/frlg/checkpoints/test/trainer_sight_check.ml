(* Unwatched trainer sightline check for FireRed plan routes (Fault_sweep):
   flags any route with fight_trainers = false whose clean walk steps into a
   trainer's sightline (stationary, spinner, wanderer, or loop-walker, via
   Trainer_sight.seeing). *)

open Grid_maps
open Frlg_overworld
module Frlg_world = Frlg_overworld_fixtures.Frlg_world

let class_name = "unwatched trainer sightline"

let trainer_label (world : Frlg_steps.world) (t : Trainer_sight.trainer) =
  let map = Connected_maps.map world.maps t.map in
  let pos = Printf.sprintf "(%d, %d)" t.at.x t.at.y in
  match
    List.find_opt
      (fun (o : Map_features.map_object) -> o.object_pos = t.at)
      map.objects
  with
  | Some o when o.object_name <> "" ->
      Printf.sprintf "%s at %s %s" o.object_name map.name pos
  | _ -> Printf.sprintf "trainer at %s %s" map.name pos

let check (planned : Sim_walk.planned)
    (steps : Connected_maps.place Grid_planning.Leg.step list) =
  if planned.fight_trainers then []
  else
    let rec scan idx = function
      | [] -> []
      | (s : Connected_maps.place Grid_planning.Leg.step) :: rest -> (
          if s.warped then scan (idx + 1) rest
          else
            match Trainer_sight.seeing planned.world ~beaten:[] s.next with
            | [] -> scan (idx + 1) rest
            | trainer :: _ ->
                let tile = Frlg_world.place_text planned.world s.next in
                let who = trainer_label planned.world trainer in
                [
                  ( Printf.sprintf "step %d (%s)" idx tile,
                    Sim_walk.Failed (Printf.sprintf "seen by %s" who) );
                ])
    in
    scan 1 steps

let sweep_entry planned steps =
  if planned.Sim_walk.fight_trainers then (None, (class_name, 0, 0))
  else
    match check planned steps with
    | [] -> (None, (class_name, 1, 0))
    | (name, outcome) :: _ ->
        let line =
          Printf.sprintf "%s: 1 variants, 1 fail; first: %s: %s" class_name name
            (Sim_walk.outcome_text outcome)
        in
        (Some line, (class_name, 1, 1))
