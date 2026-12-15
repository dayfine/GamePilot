open Sv_rules.Walk_args
module F = Json_field

let ( let* ) = F.( let* )

let max_ratio ~where obj =
  let* () =
    Engine_plan_format.Plan_fields.known_fields_only ~where [ "max_ratio" ] obj
  in
  match Option.bind (F.find "max_ratio" obj) Stick_move_decode.num_of_json with
  | Some r when Float.is_finite r && r > 0. -> Ok r
  | _ -> F.error "%smax_ratio must be a number above 0." where

let stay_centred ~where args ~path ~until =
  match (F.find "stay_centred" args, path, until) with
  | None, _, _ -> Ok None
  | Some _, Legs _, Some Area_change ->
      F.error
        "%s\"stay_centred\" does not belong with \"end\": \"area_change\"."
        where
  | Some v, Legs _, _ ->
      let field = where ^ "stay_centred" in
      let* obj = F.as_object field v in
      let* max_ratio = max_ratio ~where:(field ^ ".") obj in
      Ok (Some { max_ratio })
  | Some _, _, _ -> F.error "%s\"stay_centred\" needs \"legs\"." where
