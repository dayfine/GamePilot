(* Where a run on the console starts: the end carried from the checkpoint
   before it in this series, else the start proven by its kept frame, else the
   end kept from the console's last saved pass (Last_end). With none, the
   position is unknown and the start check fails rather than holds. *)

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

let position ~carried ~proven ~last_end =
  match carried with
  | Some _ -> carried
  | None when proven -> None
  | None -> last_end
