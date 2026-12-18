type 'a found = Found of 'a | Unknown | Ambiguous of 'a list

let id_prefix = "console-"

let forms ~id ~name typed =
  let low = String.lowercase_ascii typed in
  let lower s = String.lowercase_ascii s in
  [
    (fun c -> id c = typed);
    (fun c -> lower (id c) = low);
    (fun c -> lower (id c) = id_prefix ^ low);
    (fun c -> lower (name c) = low);
  ]

let named items form =
  match List.filter form items with
  | [] -> None
  | [ c ] -> Some (Found c)
  | several -> Some (Ambiguous several)

let find ~id ~name items typed =
  Option.value ~default:Unknown
    (List.find_map (named items) (forms ~id ~name typed))

let ids ~id items = String.concat ", " (List.map id items)

let unknown ~id items typed =
  match items with
  | [] ->
      Printf.sprintf
        "unknown console %S (none configured; run: gamepilot setup)" typed
  | _ ->
      Printf.sprintf "unknown console %S (configured: %s)" typed (ids ~id items)

let lookup ~id ~name items typed =
  match find ~id ~name items typed with
  | Found c -> Ok c
  | Unknown -> Error (unknown ~id items typed)
  | Ambiguous several ->
      Error
        (Printf.sprintf "console %S is ambiguous: %s" typed (ids ~id several))
