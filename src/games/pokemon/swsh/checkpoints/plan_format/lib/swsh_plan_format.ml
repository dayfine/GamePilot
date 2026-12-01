open Engine_plan_format
open Plan_fields
module T = Swsh_rules
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )
let pose_of_plan = Zone_pose_decode.pose_of_plan
let start_of_plan = pose_of_plan

let end_event ~where args =
  let* name = F.string ~where "end" args in
  match Engine_rules.Stick_endpoint.of_name name with
  | Some event -> Ok event
  | None ->
      F.error "%send must be fade_white, fade_black, dialog or prompt." where

let steer ~where args =
  match F.string_opt ~where "style" args with
  | Ok (None | Some "steer") -> Ok ()
  | Ok (Some _) -> F.error "%sstyle must be steer." where
  | Error reason -> Error reason

let duration ~where args name =
  let* value = optional ~where name args F.int in
  let ms = Option.value ~default:0 value in
  if ms < 0 then F.error "%s%s must be nonnegative." where name else Ok ms

let bounded_legs ~where args ~earliest_end_ms =
  let* legs = Stick_leg_decode.legs ~where args in
  match List.rev legs with
  | [] -> F.error "%slegs must contain at least one leg." where
  | _ when List.exists (fun leg -> leg.Engine_rules.Stick_leg.walk_ms <= 0) legs
    ->
      F.error "%slegs must have positive durations." where
  | last :: _ when last.walk_ms < earliest_end_ms ->
      F.error "%searliest_end_ms exceeds the last leg." where
  | _ -> Ok legs

let walk ~where args =
  let* () =
    known_fields_only ~where
      [ "legs"; "end"; "style"; "wait_before_ms"; "earliest_end_ms" ]
      args
  in
  let* () = steer ~where args in
  let* endpoint = end_event ~where args in
  let* wait_before_ms = duration ~where args "wait_before_ms" in
  let* earliest_end_ms = duration ~where args "earliest_end_ms" in
  let+ legs = bounded_legs ~where args ~earliest_end_ms in
  T.Action.Walk { legs; endpoint; wait_before_ms; earliest_end_ms }

let action_of_plan ~game:_ = function "walk" -> Some walk | _ -> None

module End =
  With_position_decode.Make
    (Zone_pose_decode)
    (struct
      type t = unit

      let keys = []
      let promises_of_plan ~where:_ _ = Ok ()
    end)

let postconditions_of_plan = End.postconditions_of_plan
