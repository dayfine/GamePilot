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

let no_dialog ~where args ~wild path =
  let* on = F.bool_or ~where ~default:false "no_dialog" args in
  match (on, path, (wild : wild)) with
  | false, _, _ | true, Timed_sticks _, Flee_and_go -> Ok on
  | true, _, _ ->
      F.error
        "%s\"no_dialog\" needs \"timed_sticks\" and \"wild\": \"flee_and_go\"."
        where
