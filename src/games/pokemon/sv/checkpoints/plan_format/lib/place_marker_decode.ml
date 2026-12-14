open Engine_plan_format.Plan_fields
module F = Json_field
module A = Sv_rules.Action

let ( let* ) = F.( let* )
let num = Stick_move_decode.num_of_json
let in_unit = Stick_move_decode.in_unit
let in_frame f = Float.is_finite f && f >= 0. && f <= 1.

let at ~where args =
  match List.assoc_opt "at" args with
  | Some (`List [ a; b ]) -> (
      match (num a, num b) with
      | Some x, Some y when in_frame x && in_frame y -> Ok (x, y)
      | _ -> F.error "%sat must be [x, y] fractions of the frame." where)
  | _ -> F.error "%sat must be [x, y] fractions of the frame." where

let nudge ~where args =
  match List.assoc_opt "nudge" args with
  | None -> Ok ((0., 0.), 0)
  | Some (`List [ a; b; `Int ms ]) when ms >= 0 -> (
      match (num a, num b) with
      | Some x, Some y when in_unit x && in_unit y -> Ok ((x, y), ms)
      | _ -> F.error "%snudge must be [x, y, ms], x and y in [-1, 1]." where)
  | Some _ -> F.error "%snudge must be [x, y, ms], x and y in [-1, 1]." where

let flypoint ~where args =
  let* name = F.string_opt ~where "flypoint" args in
  match name with
  | None -> Ok Sv_rules.Fly_route.Pokecenter
  | Some n -> (
      match Sv_rules.Fly_route.flypoint_of_name n with
      | Some f -> Ok f
      | None ->
          F.error "%sflypoint must be \"pokecenter\" or \"fast_travel\"." where)

let zoom ~where args =
  let* name = F.string_opt ~where "zoom" args in
  match name with
  | None | Some "keep" -> Ok A.Keep_zoom
  | Some "in" -> Ok A.Zoom_in
  | Some "out" -> Ok A.Zoom_out
  | Some other ->
      F.error "%sunknown zoom %S (expected keep, in, or out)." where other

let place_marker ~where args =
  let* () =
    known_fields_only ~where [ "flypoint"; "zoom"; "nudge"; "at" ] args
  in
  let* flypoint = flypoint ~where args in
  let* zoom = zoom ~where args in
  let* nudge_stick, nudge_ms = nudge ~where args in
  let* at = at ~where args in
  Ok (A.Place_marker { flypoint; zoom; nudge_stick; nudge_ms; at })
