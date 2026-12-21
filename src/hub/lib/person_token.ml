(* The hub's person token (Person_token.mli). *)

type t = string

let token_bytes = 16
let byte_values = 256

let create () =
  let rng = Random.State.make_self_init () in
  String.concat ""
    (List.init token_bytes (fun _ ->
         Printf.sprintf "%02x" (Random.State.int rng byte_values)))

let of_string s = s
let header = "X-Gamepilot-Person"
let matches t sent = t <> "" && String.equal t sent
let placeholder = "__GAMEPILOT_PERSON__"

let embed t page =
  let n = String.length placeholder in
  let rec go from acc =
    match Strings.Find.substring ~from page placeholder with
    | None ->
        String.concat ""
          (List.rev (String.sub page from (String.length page - from) :: acc))
    | Some i -> go (i + n) (t :: String.sub page from (i - from) :: acc)
  in
  go 0 []
