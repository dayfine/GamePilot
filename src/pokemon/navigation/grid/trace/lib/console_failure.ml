open Grid_maps
open Grid_geometry

(* A fault file:
   {"checkpoint": "01.02",
    "faults": [{"kind": "hold_through_warp", "step": "past_curtis",
                "direction": "east", "fade": "unseen", "far_pose_of": "into_oreburgh"}],
    "failed": {"step": "into_oreburgh", "error": "no_banner"},
    "frame": "failure.png"} *)
type fade = Unseen | Black | Dim | White

type overrun = {
  step : string;
  direction : Direction.t;
  tiles : int;
  fade : fade;
  far_pose_of : string option;
}

type fault =
  | Fade_missed of int
  | Banner_missed of int
  | Moved_further of overrun
  | Hold_through_warp of overrun
  | Scene_ends_further of overrun
  | Moved_less of { step : string; index : int; tiles : int }
  | Person_stands of { name : string; tile : Tile_pos.t }

let fault_kind_name = function
  | Fade_missed _ -> "fade_missed"
  | Banner_missed _ -> "banner_missed"
  | Moved_further _ -> "moved_further"
  | Hold_through_warp _ -> "hold_through_warp"
  | Scene_ends_further _ -> "scene_ends_further"
  | Moved_less _ -> "moved_less"
  | Person_stands _ -> "person_stands"

type t = {
  name : string;
  checkpoint : string;
  start : (Route_tile.t * Direction.t) option;
  faults : fault list;
  failed_step : string;
  failed_error : string;
  frame : string;
  evidence : string list;
}

(* Each record's fields are read last field first, the order in which the
   decoder that raised read them, so a file with two bad fields reports the
   same one. *)
module J = Json_field

let ( let* ) = J.( let* )
let ( let+ ) = J.( let+ )

let fade_of where = function
  | "unseen" -> Ok Unseen
  | "black" -> Ok Black
  | "dim" -> Ok Dim
  | "white" -> Ok White
  | text -> J.error "%sfade: unknown fade \"%s\"." where text

let int_or ~where ~default key obj =
  if J.has key obj then J.int ~where key obj else Ok default

let overrun ~where obj =
  let* fade = J.string_opt ~where "fade" obj in
  let fade = Option.value fade ~default:"unseen" in
  let* far_pose_of = J.string_opt ~where "far_pose_of" obj in
  let* fade = fade_of where fade in
  let* tiles = int_or ~where ~default:1 "tiles" obj in
  let* direction = Grid_field.direction ~where "direction" obj in
  let+ step = J.string ~where "step" obj in
  { step; direction; tiles; fade; far_pose_of }

let tile_of ~where obj =
  let* tile = J.field ~where "tile" obj in
  Grid_field.pair (where ^ "tile") tile

let moved_less ~where obj =
  let* tiles = J.int ~where "tiles" obj in
  let* index = J.int ~where "index" obj in
  let+ step = J.string ~where "step" obj in
  Moved_less { step; index; tiles }

let person_stands ~where obj =
  let* tile = tile_of ~where obj in
  let+ name = J.string ~where "name" obj in
  Person_stands { name; tile }

let fault ~where obj =
  let index make = Result.map make (J.int ~where "index" obj) in
  let overrun make = Result.map make (overrun ~where obj) in
  let* kind = J.string ~where "kind" obj in
  match kind with
  | "fade_missed" -> index (fun i -> Fade_missed i)
  | "banner_missed" -> index (fun i -> Banner_missed i)
  | "moved_further" -> overrun (fun o -> Moved_further o)
  | "hold_through_warp" -> overrun (fun o -> Hold_through_warp o)
  | "scene_ends_further" -> overrun (fun o -> Scene_ends_further o)
  | "moved_less" -> moved_less ~where obj
  | "person_stands" -> person_stands ~where obj
  | kind -> J.error "%skind: unknown fault kind \"%s\"." where kind

let start_of ~where start =
  let where = where ^ "start." in
  let* tile = tile_of ~where start in
  let* facing = Grid_field.direction ~where "facing" start in
  let+ map = J.string ~where "map" start in
  ({ Route_tile.map; pos = tile }, facing)

let start ~where obj =
  let* start = J.object_opt ~where "start" obj in
  J.map_option (start_of ~where) start

let evidence ~where obj =
  let* lines = J.list_opt ~where "evidence" obj in
  match lines with
  | None -> Ok []
  | Some lines -> J.strings (where ^ "evidence") (`List lines)

(* Unlike Json_field.records, the list must be there, empty or not. *)
let faults ~where obj =
  let* _ = J.field ~where "faults" obj in
  J.records ~where "faults" obj fault

let read ~name obj =
  let where = Printf.sprintf "console failure %s: " name in
  let* failed = J.field ~where "failed" obj in
  let* failed = J.as_object (where ^ "failed") failed in
  let failed_where = where ^ "failed." in
  let* evidence = evidence ~where obj in
  let* frame = J.string ~where "frame" obj in
  let* failed_error = J.string ~where:failed_where "error" failed in
  let* failed_step = J.string ~where:failed_where "step" failed in
  let* faults = faults ~where obj in
  let* start = start ~where obj in
  let+ checkpoint = J.string ~where "checkpoint" obj in
  {
    name;
    checkpoint;
    start;
    faults;
    failed_step;
    failed_error;
    frame;
    evidence;
  }

let parse ~name text =
  match Yojson.Safe.from_string text with
  | exception Yojson.Json_error why ->
      Error (Printf.sprintf "console failure %s: %s" name why)
  | json ->
      let* obj = J.as_object ("console failure " ^ name) json in
      read ~name obj
