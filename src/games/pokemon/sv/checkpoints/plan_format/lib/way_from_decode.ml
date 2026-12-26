open Sv_rules.Walk_args
open Engine_plan_format.Plan_fields
module F = Json_field

let ( let* ) = F.( let* )

(* A route is a folder of the program's: its name leads nowhere else. *)
let is_folder_name name =
  name <> ""
  && String.for_all
       (function 'a' .. 'z' | '0' .. '9' | '-' -> true | _ -> false)
       name

let path ~where args =
  let* obj = F.object_opt ~where "way_from" args in
  let where = where ^ "way_from." in
  let obj = Option.value obj ~default:[] in
  let* () = known_fields_only ~where [ "route" ] obj in
  let* route = F.string ~where "route" obj in
  if is_folder_name route then Ok (Way_from { route })
  else F.error "%sroute is a name of small letters, digits and \"-\"." where

(* It asks its way until a talk, and off again after a flee. *)
let check ~where ~by ~until ~wild path =
  match (path, by, until, wild) with
  | Way_from _, On_foot, None, Flee_and_go -> Ok ()
  | Way_from _, _, _, _ ->
      F.error
        "%s\"way_from\" is on foot, with \"wild\": \"flee_and_go\" and no \
         \"end\"."
        where
  | _ -> Ok ()
