open Engine_plan_format.Plan_fields
module F = Json_field
module Glide = Sv_rules.Glide

let ( let* ) = F.( let* )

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

let glide ~where args =
  let* () =
    known_fields_only ~where [ "face"; "pre_ms"; "open_ms"; "total_ms" ] args
  in
  let* face_deg = face ~where args in
  let* pre_ms = pre_ms ~where args in
  let* open_ms = F.int ~where "open_ms" args in
  let* total_ms = F.int ~where "total_ms" args in
  match Glide.make ~face_deg ~pre_ms ~open_ms ~total_ms with
  | Ok g -> Ok (Sv_rules.Action.Glide g)
  | Error e -> F.error "%s%s" where e
