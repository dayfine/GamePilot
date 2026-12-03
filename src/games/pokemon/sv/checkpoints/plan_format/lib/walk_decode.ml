open Sv_rules.Walk_args
open Engine_plan_format.Plan_fields
module F = Json_field
module Route_decode = Engine_plan_format.Waypoint_route_decode

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

let mode_of_word ~where name =
  match mode_of_name name with
  | Some mode -> Ok mode
  | None ->
      F.error "%smode must be \"directional\" or \"directional_spam_a\"." where

let mode ~where args =
  let* name = F.string_opt ~where "mode" args in
  F.map_option (mode_of_word ~where) name

let num_of_json = function
  | `Float f -> Some f
  | `Int n -> Some (float_of_int n)
  | _ -> None

let in_unit v = Float.is_finite v && v >= -1. && v <= 1.

let decode_stick ~where = function
  | `List [ a; b ] -> (
      match (num_of_json a, num_of_json b) with
      | Some x, Some y when in_unit x && in_unit y -> Ok (x, y)
      | _ -> F.error "%sstick components must be numbers in [-1, 1]." where)
  | _ -> F.error "%sstick must be [x, y] numbers in [-1, 1]." where

let stick_opt ~where args =
  match List.assoc_opt "stick" args with
  | None -> Ok None
  | Some v ->
      let+ pair = decode_stick ~where v in
      Some pair

let build_until ~where word mode stick =
  match (word, mode, stick) with
  | Some "dialog", mode, None ->
      Ok (Some (Dialog (Option.value ~default:Directional mode)))
  | Some "dialog", _, Some _ ->
      F.error "%sstick only belongs with \"end\": \"dialog_race\"." where
  | Some "dialog_race", mode, stick ->
      let mode = Option.value ~default:Directional mode in
      let stick = Option.value ~default:(0., 1.) stick in
      Ok (Some (Dialog_race { mode; stick }))
  | Some "enter_door", None, None -> Ok (Some Enter_door)
  | Some "enter_door", _, _ ->
      F.error "%smode and stick do not belong with \"end\": \"enter_door\"."
        where
  | Some _, _, _ ->
      F.error "%send must be \"dialog\", \"dialog_race\", or \"enter_door\"."
        where
  | None, Some _, _ -> F.error "%smode needs an \"end\"." where
  | None, None, Some _ ->
      F.error "%sstick needs \"end\": \"dialog_race\"." where
  | None, None, None -> Ok None

let until ~where args =
  let* word = F.string_opt ~where "end" args in
  let* mode = mode ~where args in
  let* stick = stick_opt ~where args in
  build_until ~where word mode stick

let allowed_method ~where (by : Stick_walk.Move_method.t) =
  match by with
  | Walk -> Ok Walk
  | Ride -> Ok Ride
  | Run | Ride_dash | Glide | Fly ->
      F.error
        "%sby must be \"walk\" or \"ride\": SV walks a map route by walk or \
         ride alone."
        where

let to_walk_waypoint (w : Stick_walk.Map_leg.waypoint) : waypoint =
  {
    name = w.name;
    pin = { x = w.pin.x; y = w.pin.y };
    stop_radius = w.stop_radius;
  }

let route_path ~where args =
  let* map = F.string ~where "map" args in
  if String.trim map = "" then F.error "%smap must not be empty." where
  else
    let* { by; waypoints } = Route_decode.route ~where args in
    let+ by = allowed_method ~where by in
    Route { map; by; waypoints = List.map to_walk_waypoint waypoints }

let has_field key args = List.mem_assoc key args

let check_stick_move ~where idx a b hold_ms =
  match (num_of_json a, num_of_json b) with
  | Some x, Some y when in_unit x && in_unit y && hold_ms >= 0 ->
      Ok { x; y; hold_ms }
  | _ ->
      F.error "%ssticks[%d] must be [x, y, hold_ms] with x,y in [-1, 1]." where
        idx

let decode_stick_move ~where idx = function
  | `List [ a; b; `Int hold_ms ] -> check_stick_move ~where idx a b hold_ms
  | _ -> F.error "%ssticks[%d] must be [x, y, hold_ms]." where idx

let rec decode_stick_moves ~where idx acc = function
  | [] -> Ok (List.rev acc)
  | item :: rest ->
      let* m = decode_stick_move ~where idx item in
      decode_stick_moves ~where (idx + 1) (m :: acc) rest

let sticks_path ~where args =
  if has_field "by" args || has_field "map" args then
    F.error "%s\"by\" and \"map\" only belong with \"route\"." where
  else
    match List.assoc_opt "sticks" args with
    | Some (`List items) ->
        let+ moves = decode_stick_moves ~where 0 [] items in
        Sticks moves
    | _ -> F.error "%ssticks must be a list of [x, y, hold_ms]." where

let path ~where args =
  match
    (has_field "legs" args, has_field "route" args, has_field "sticks" args)
  with
  | true, false, false ->
      if has_field "by" args || has_field "map" args then
        F.error "%s\"by\" and \"map\" only belong with \"route\"." where
      else
        let+ legs = Engine_plan_format.Stick_leg_decode.legs ~where args in
        Legs legs
  | false, true, false -> route_path ~where args
  | false, false, true -> sticks_path ~where args
  | false, false, false ->
      F.error "%sneeds \"legs\", \"route\", or \"sticks\"." where
  | _ -> F.error "%sgive only one of \"legs\", \"route\", or \"sticks\"." where

let walk ~where args =
  let* () =
    known_fields_only ~where
      [ "legs"; "route"; "sticks"; "by"; "map"; "end"; "mode"; "stick" ]
      args
  in
  let* path = path ~where args in
  let+ until = until ~where args in
  { path; until }
