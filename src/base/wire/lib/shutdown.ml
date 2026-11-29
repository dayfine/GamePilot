open Json_fields

type json = Yojson.Safe.t

let result_of_json j =
  let* shutting_down = field "shutdown" "shutting_down" j in
  match shutting_down with
  | `Bool b -> Ok b
  | _ -> error "shutdown.shutting_down: expected a bool"

let json_of_result b = `Assoc [ ("shutting_down", `Bool b) ]
