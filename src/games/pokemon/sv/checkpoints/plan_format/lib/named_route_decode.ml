open Sv_rules.Walk_args
module F = Json_field

(* What a minimap route has beside its waypoints; the file has its own. *)
let minimap_fields =
  [ "map"; "start"; "start_unread"; "dash_from_px"; "ride_speed" ]

let path ~where route args =
  match List.find_opt (fun key -> List.mem_assoc key args) minimap_fields with
  | Some key -> F.error "%s%S does not go with a named \"route\"." where key
  | None when Goal_route_decode.is_file_name route -> Ok (Named_route { route })
  | None ->
      F.error "%sroute is a name of small letters, digits and \"-\"." where

(* It asks its way until a talk or its end, and off again after a flee. *)
let check ~where ~by ~until ~wild path =
  match (path, by, until, wild) with
  | ( Named_route _,
      On_foot,
      Some (Dialog_race { mode = Directional; _ } | Dialog_if_any),
      Flee_and_go ) ->
      Ok ()
  | Named_route _, _, _, _ ->
      F.error
        "%sa named \"route\" is on foot, with \"wild\": \"flee_and_go\" and \
         \"end\": \"dialog_race\" or \"dialog_if_any\"."
        where
  | _ -> Ok ()
