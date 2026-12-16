open Engine_plan_format.Plan_fields
module F = Json_field
module Glide = Sv_rules.Glide

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

let face ~where args =
  let* v = F.field ~where "face" args in
  match Stick_move_decode.num_of_json v with
  | Some d -> Ok d
  | None -> F.error "%sface must be a number." where

let pre_ms ~where args =
  match List.assoc_opt "pre_ms" args with
  | None -> Ok Glide.default_pre_ms
  | Some (`Int n) -> Ok n
  | Some _ -> F.error "%spre_ms must be an integer." where

let turn ~where i = function
  | `List [ `Int at_ms; heading ] -> (
      match Stick_move_decode.num_of_json heading with
      | Some heading_deg -> Ok { Glide.at_ms; heading_deg }
      | None -> F.error "%sturns[%d] must be [at_ms, heading]." where i)
  | _ -> F.error "%sturns[%d] must be [at_ms, heading]." where i

let turns ~where args =
  let* items = F.list_opt ~where "turns" args in
  let+ turns = F.map_option (F.mapi_list (turn ~where)) items in
  Option.value turns ~default:[]

let glide ~where args =
  let* () =
    known_fields_only ~where
      [ "face"; "pre_ms"; "open_ms"; "total_ms"; "turns" ]
      args
  in
  let* face_deg = face ~where args in
  let* pre_ms = pre_ms ~where args in
  let* open_ms = F.int ~where "open_ms" args in
  let* total_ms = F.int ~where "total_ms" args in
  let* turns = turns ~where args in
  match Glide.make ~turns ~face_deg ~pre_ms ~open_ms ~total_ms () with
  | Ok g -> Ok (Sv_rules.Action.Move (Glide g))
  | Error e -> F.error "%s%s" where e
