open Sv_rules.Walk_args
open Engine_plan_format.Plan_fields
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

let mode_of_word ~where name =
  match mode_of_name name with
  | Some mode -> Ok mode
  | None ->
      F.error "%smode must be \"directional\" or \"directional_spam_a\"." where

let mode ~where args =
  let* name = F.string_opt ~where "mode" args in
  F.map_option (mode_of_word ~where) name

let until ~where args =
  let* word = F.string_opt ~where "end" args in
  let* mode = mode ~where args in
  match (word, mode) with
  | Some "dialog", mode ->
      Ok (Some (Dialog (Option.value ~default:Directional mode)))
  | Some _, _ -> F.error "%send must be \"dialog\"." where
  | None, Some _ -> F.error "%smode needs an \"end\"." where
  | None, None -> Ok None

let walk ~where args =
  let* () = known_fields_only ~where [ "legs"; "end"; "mode" ] args in
  let* legs = Engine_plan_format.Stick_leg_decode.legs ~where args in
  let+ until = until ~where args in
  { legs; until }
