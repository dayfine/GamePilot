let env = "GAMEPILOT_OWNER"
let unknown = "unknown"
let non_empty = function Some "" | None -> None | Some s -> Some s

let current ?flag () =
  let from_env name = non_empty (Sys.getenv_opt name) in
  List.find_map Fun.id
    [ non_empty flag; from_env env; from_env "USER"; from_env "USERNAME" ]
  |> Option.value ~default:unknown
