open Pokemon_rules
open Grid_maps
open Grid_geometry
open Engine_plan_format.Plan_fields
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

(* Each record's fields are read last field first, the order in which the
   decoder that raised read them, so a pose with two bad fields reports the
   same one. *)

let tiles path : Yojson.Safe.t -> (Tile_pos.t list, string) result = function
  | `List items ->
      F.mapi_list
        (fun i -> Grid_field.pair (Printf.sprintf "%s[%d]" path i))
        items
  | _ -> F.error "%s is not an array." path

let grid_pose ~where obj : (Pose.grid, string) result =
  let* () = known_fields_only ~where [ "map"; "tiles"; "facing" ] obj in
  let* facing = optional ~where "facing" obj Grid_field.direction in
  let* tiles =
    Option.fold ~none:(Ok [])
      ~some:(tiles (where ^ "tiles"))
      (F.find "tiles" obj)
  in
  let+ map = F.string ~where "map" obj in
  { Pose.map; tiles; facing }

let zone_pose ~where obj : (Pose.zone, string) result =
  let* () = known_fields_only ~where [ "place"; "spot"; "heading" ] obj in
  let* heading = optional ~where "heading" obj F.int in
  let* spot = F.string_opt ~where "spot" obj in
  let+ place = F.string ~where "place" obj in
  { Pose.place; spot; heading }

(* [where] ends in a dot: the error names the object. *)
let declared ~where obj : (Pose.declared, string) result =
  match (F.has "map" obj, F.has "place" obj) with
  | true, false ->
      Result.map (fun pose -> Pose.Grid pose) (grid_pose ~where obj)
  | false, true ->
      Result.map (fun pose -> Pose.Zone pose) (zone_pose ~where obj)
  | _ ->
      F.error "%s has a \"map\" or a \"place\", not both or neither."
        (String.sub where 0 (String.length where - 1))

let place_class ~where obj =
  let* () = known_fields_only ~where [ "anywhere" ] obj in
  let* name = F.string ~where "anywhere" obj in
  match Pose.place_class_of_name name with
  | Some place_class -> Ok place_class
  | None ->
      F.error "%sanywhere \"%s\" is not a class of places (\"outdoors\")." where
        name

let start ~where obj : (Pose.declared, string) result =
  if F.has "anywhere" obj then
    Result.map (fun c -> Pose.Anywhere c) (place_class ~where obj)
  else declared ~where obj
