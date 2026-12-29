let rec twice = function
  | [] -> None
  | name :: rest -> if List.mem name rest then Some name else twice rest

let check ~kind names =
  match twice names with
  | Some name -> Error (Printf.sprintf "two %s are named %S" kind name)
  | None -> Ok ()
