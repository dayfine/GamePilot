open Sv_rules.Walk_args
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )
let full_stick = 1.
let pitch_top_ms = 1500
let pitch_low_up_ms = 180
let pitch_level_up_ms = 420

let move ?(right_stick = (0., 0.)) (x, y) hold_ms =
  { x; y; right_stick; hold_ms; jump = false; dash = false }

let positive_ms ~where idx field = function
  | `Int ms when ms > 0 -> Ok ms
  | _ -> F.error "%ssegments[%d].%s must be a positive integer." where idx field

let decode_walk_flag ~where idx fields =
  match List.assoc_opt "walk" fields with
  | None -> Ok false
  | Some (`Bool b) -> Ok b
  | Some _ -> F.error "%ssegments[%d].walk must be a boolean." where idx

let decode_turn ~where idx fields =
  let* walk = decode_walk_flag ~where idx fields in
  match
    List.assoc_opt "turn_deg" fields |> Option.map Stick_move_decode.num_of_json
  with
  | Some (Some deg) when Float.is_finite deg && deg <> 0. ->
      let rate =
        if walk then Sv_rules.camera_yaw.running
        else Sv_rules.camera_yaw.standing
      in
      let hold_ms = int_of_float (Float.round (Float.abs deg /. rate)) in
      if hold_ms <= 0 then
        F.error "%ssegments[%d].turn_deg rounds to zero duration." where idx
      else
        let rx = if deg > 0. then full_stick else -.full_stick in
        let ly = if walk then full_stick else 0. in
        Ok [ move ~right_stick:(rx, 0.) (0., ly) hold_ms ]
  | _ ->
      F.error "%ssegments[%d].turn_deg must be a non-zero finite number." where
        idx

(* Right-stick Y = -1 hits the top-down stop; +1 tilts back up so "low"
   matches the hand-drive angled-down view (~20% horizon, 15-20 m sightline)
   instead of staring straight down at the player's feet. *)
let pitch_moves up_ms =
  [
    move ~right_stick:(0., -.full_stick) (0., 0.) pitch_top_ms;
    move ~right_stick:(0., full_stick) (0., 0.) up_ms;
  ]

let decode_pitch ~where idx = function
  | `String "low" -> Ok (pitch_moves pitch_low_up_ms)
  | `String "level" -> Ok (pitch_moves pitch_level_up_ms)
  | _ -> F.error "%ssegments[%d].pitch must be \"low\" or \"level\"." where idx

let is_turn_obj fields =
  List.mem_assoc "turn_deg" fields
  && List.for_all (fun (k, _) -> k = "turn_deg" || k = "walk") fields

let decode_obj ~where idx = function
  | [ ("walk_ms", v) ] ->
      let+ ms = positive_ms ~where idx "walk_ms" v in
      [ move (0., full_stick) ms ]
  | [ ("back_ms", v) ] ->
      let+ ms = positive_ms ~where idx "back_ms" v in
      [ move (0., -.full_stick) ms ]
  | [ ("pitch", v) ] -> decode_pitch ~where idx v
  | fields when is_turn_obj fields -> decode_turn ~where idx fields
  | fields ->
      let keys = String.concat ", " (List.map fst fields) in
      F.error
        "%ssegments[%d]: expected one of walk_ms, back_ms, turn_deg (with \
         optional walk), or pitch (got keys: %s)."
        where idx keys

let decode ~where idx = function
  | `Assoc fields -> decode_obj ~where idx fields
  | _ -> F.error "%ssegments[%d] must be a JSON object." where idx

let decode_list ~where items =
  let+ groups = F.mapi_list (decode ~where) items in
  List.concat groups
