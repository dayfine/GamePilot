open Sv_rules.Walk_args
module F = Json_field

let ( let* ) = F.( let* )

let dodge_pokemon ~where args ~wild path =
  let* on = F.bool_or ~where ~default:false "dodge_pokemon" args in
  match (on, path, (wild : wild)) with
  | false, _, _ | true, Timed_sticks _, Flee_and_go -> Ok on
  | true, _, _ ->
      F.error
        "%s\"dodge_pokemon\" needs \"timed_sticks\" and \"wild\": \
         \"flee_and_go\"."
        where

let lanes ~where args ~wild path =
  let* on = F.bool_or ~where ~default:false "lanes" args in
  match (on, path, (wild : wild)) with
  | false, _, _ | true, Timed_sticks _, Flee_and_go -> Ok on
  | true, _, _ ->
      F.error
        "%s\"lanes\" needs \"timed_sticks\" and \"wild\": \"flee_and_go\"."
        where

let no_dialog ~where args ~wild path =
  let* on = F.bool_or ~where ~default:false "no_dialog" args in
  match (on, path, (wild : wild)) with
  | false, _, _ | true, Timed_sticks _, Flee_and_go -> Ok on
  | true, _, _ ->
      F.error
        "%s\"no_dialog\" needs \"timed_sticks\" and \"wild\": \"flee_and_go\"."
        where

let rim ~where args ~lanes =
  let* side = F.string_opt ~where "rim" args in
  match (side, lanes) with
  | None, _ -> Ok 0.
  | Some "right", true -> Ok 1.
  | Some "left", true -> Ok (-1.)
  | Some _, true -> F.error "%s\"rim\" is \"right\" or \"left\"." where
  | Some _, false -> F.error "%s\"rim\" needs \"lanes\": true." where

let follow ~where args ~wild path =
  let* obj = F.object_opt ~where "follow" args in
  match (obj, path, (wild : wild)) with
  | None, _, _ -> Ok None
  | Some obj, Timed_sticks _, Flee_and_go -> (
      let module L = Engine_plan_format.Landmark_decode in
      let where = where ^ "follow." in
      let* () =
        Engine_plan_format.Plan_fields.known_fields_only ~where L.fields obj
      in
      let* landmark =
        L.landmark ~readers:Sv_rules.landmark_readers ~where obj
      in
      match Camera_aim.check_tolerance Sv_rules.camera_tap_rate landmark with
      | Ok () -> Ok (Some landmark)
      | Error detail -> F.error "%s%s" where detail)
  | Some _, _, _ ->
      F.error
        "%s\"follow\" needs \"timed_sticks\" and \"wild\": \"flee_and_go\"."
        where
