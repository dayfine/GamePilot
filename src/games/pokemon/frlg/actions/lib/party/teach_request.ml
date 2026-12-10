module J = Json_field

let ( let* ) = Result.bind

type t = {
  item : string;
  move : string;
  slot : int option;
  species : string option;
  keep : string list;
  forget : string option;
  or_forget : string list;
}

let as_string ~where key = function
  | `String s -> Ok s
  | _ -> Error (where ^ key ^ " must be strings")

let string_list ~where key args =
  match List.assoc_opt key args with
  | None -> Ok []
  | Some (`List xs) -> J.map_list (as_string ~where key) xs
  | Some _ -> Error (where ^ key ^ " must be a list")

let int_opt ~where key args =
  match J.find key args with
  | None | Some `Null -> Ok None
  | Some (`Int n) -> Ok (Some n)
  | Some _ -> Error (where ^ key ^ " must be an integer")

let decode args =
  let where = "teach." in
  let* item = J.string ~where "item" args in
  let* move = J.string ~where "move" args in
  let* slot = int_opt ~where "slot" args in
  let* species = J.string_opt ~where "species" args in
  let* keep = string_list ~where "keep" args in
  let* forget = J.string_opt ~where "forget" args in
  let* or_forget = string_list ~where "or_forget" args in
  Ok { item; move; slot; species; keep; forget; or_forget }

let find_member req (members : Room_policy.member list) =
  match (req.slot, req.species) with
  | Some slot, _ ->
      List.find_opt (fun (m : Room_policy.member) -> m.slot = slot) members
  | None, Some sp ->
      List.find_opt
        (fun (m : Room_policy.member) ->
          String.lowercase_ascii m.species = String.lowercase_ascii sp)
        members
  | None, None -> List.nth_opt members 0

let index_of move moves =
  List.find_index
    (fun m -> String.lowercase_ascii m = String.lowercase_ascii move)
    moves

let knows req moves = Option.is_some (index_of req.move moves)

let fallback_forget_order =
  [ "tail-whip"; "withdraw"; "bubble"; "tackle"; "water-gun" ]

let pick_forget req moves =
  if List.length moves < 4 then Ok None
  else if req.keep <> [] then
    let keep = List.map String.lowercase_ascii req.keep in
    match
      List.find_index
        (fun m -> not (List.mem (String.lowercase_ascii m) keep))
        moves
    with
    | Some i -> Ok (Some i)
    | None -> (
        match
          List.find_map (fun c -> index_of c moves) fallback_forget_order
        with
        | Some i -> Ok (Some i)
        | None -> Error "every known move is in keep")
  else
    let candidates = Option.to_list req.forget @ req.or_forget in
    match List.find_map (fun c -> index_of c moves) candidates with
    | Some i -> Ok (Some i)
    | None -> Error "no move to forget found in known moves"
