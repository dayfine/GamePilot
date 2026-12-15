open Sv_rules.Walk_args
module F = Json_field

let ( let* ) = F.( let* )

let wide_berth ~where args ~wild path =
  let* on = F.bool_or ~where ~default:false "wide_berth" args in
  match (on, path, (wild : wild)) with
  | false, _, _ | true, Timed_sticks _, Flee_and_go -> Ok on
  | true, _, _ ->
      F.error
        "%s\"wide_berth\" needs \"timed_sticks\" and \"wild\": \"flee_and_go\"."
        where
