let env = "GAMEPILOT_OWNER"
let unknown = "unknown"
let non_empty = function Some "" | None -> None | Some s -> Some s

let current ?(getenv = Sys.getenv_opt) ?flag () =
  let from_env name = non_empty (getenv name) in
  List.find_map Fun.id
    [ non_empty flag; from_env env; from_env "USER"; from_env "USERNAME" ]
  |> Option.value ~default:unknown
