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

(* The 1080p frame's width, in which a landmark's x is read. *)
let frame_width = 1920

let arrive_x_px ~where args ~follow =
  let* x =
    if F.has "arrive_x_px" args then
      Result.map Option.some (F.int ~where "arrive_x_px" args)
    else Ok None
  in
  match (x, follow) with
  | None, _ -> Ok None
  | Some x, Some _ when x > 0 && x < frame_width -> Ok (Some x)
  | Some _, Some _ -> F.error "%s\"arrive_x_px\" is between 1 and 1919." where
  | Some _, None -> F.error "%s\"arrive_x_px\" needs \"follow\"." where

let corridor ~where args ~wild path =
  let* name = F.string_opt ~where "corridor" args in
  match (name, path, (wild : wild)) with
  | None, _, _ -> Ok None
  | Some "grass", Timed_sticks _, Flee_and_go -> Ok (Some Grass)
  | Some "rock_trail", Timed_sticks _, Flee_and_go -> Ok (Some Rock_trail)
  | Some "cave_stone", Timed_sticks _, Flee_and_go -> Ok (Some Cave_stone)
  | Some s, Timed_sticks _, Flee_and_go ->
      F.error
        "%s\"corridor\" %S is not \"grass\", \"rock_trail\" or \"cave_stone\"."
        where s
  | Some _, _, _ ->
      F.error
        "%s\"corridor\" needs \"timed_sticks\" and \"wild\": \"flee_and_go\"."
        where
