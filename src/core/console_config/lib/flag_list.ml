let rec value key = function
  | [] | [ _ ] -> None
  | a :: (b :: _ as tail) -> if a = key then Some b else value key tail

let has key args = List.exists (fun a -> a = key) args

let extract key args =
  let rec loop found acc = function
    | [] -> Ok (found, List.rev acc)
    | [ k ] when k = key -> Error (key ^ " needs a console id")
    | k :: v :: rest when k = key -> (
        match found with
        | Some _ -> Error (key ^ " given twice")
        | None -> loop (Some v) acc rest)
    | a :: rest -> loop found (a :: acc) rest
  in
  loop None [] args

(* On for a live Switch run unless --no-watch (docs/design/Console-Control.md). *)
let watch_active args =
  let watchless = [ "--no-watch"; "--preflight"; "--replay" ] in
  has "--watch" args || has "--listen" args
  || value "--backend" args = Some "switch"
     && not (List.exists (Fun.flip has args) watchless)

let has_watch_port args = has "--watch-port" args
let backend_flags = [ "--backend"; "--capture"; "--mgba-port"; "--replay" ]
let names_backend args = List.exists (Fun.flip has args) backend_flags
