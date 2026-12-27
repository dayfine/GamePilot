(* Where a run on the console starts: the end carried from the checkpoint
   before it in this series, else the start proven by its kept frame, else the
   place the console's last save stands (Last_end). With none, the
   position is unknown: a start at a named place fails its check, and one
   anywhere outdoors begins (Start_check.required). *)

open Pokemon_engine

let known ~carried ~last_end =
  match carried with Some _ -> carried | None -> last_end

let at_declared (start : Pose.t option) = function
  | Some ({ at_map; at_tile; _ } : Pose.observed) -> (
      match start with
      | Some (Grid { map; tiles; _ }) -> at_map = map && List.mem at_tile tiles
      | Some (Zone _ | Anywhere _) | None -> false)
  | None -> false

let keep_frames ~carried ~last_end start =
  at_declared start (known ~carried ~last_end)

let next_starts_at_end ~(end_at : Pose.grid option) (next : Pose.t option) =
  match (next, end_at) with
  | Some (Grid start), Some end_ ->
      end_.map = start.map
      && List.for_all (fun t -> List.mem t start.tiles) end_.tiles
  | Some (Anywhere _), _ -> false
  | (Some (Grid _ | Zone _) | None), _ -> true

let position ~carried ~proven ~last_end =
  match carried with
  | Some _ -> carried
  | None when proven -> None
  | None -> last_end
