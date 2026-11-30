type user = { slot : int; species : string }
type t = (string * user) list

let empty = []
let forget t move = List.filter (fun (m, _) -> m <> move) t

(* Sorted by move, as the fork's std::map. *)
let record t ~move ~slot ~species =
  List.sort
    (fun (a, _) (b, _) -> String.compare a b)
    ((move, { slot; species }) :: forget t move)

let find t move = List.assoc_opt move t

let to_text t =
  String.concat ","
    (List.map
       (fun (move, u) -> Printf.sprintf "%s=%d:%s" move u.slot u.species)
       t)

type parsed = { users : t; rejected : string list }

(* The game's party: slots 1 to 6 in the text. *)
let party_slots = 6

(* A move or species slug: lower-case letters, digits and '-'. *)
let is_slug s =
  String.for_all
    (fun c -> (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c = '-')
    s

let slot_of text =
  match int_of_string_opt text with
  | Some slot
    when slot >= 1 && slot <= party_slots
         && String.for_all (fun c -> c >= '0' && c <= '9') text ->
      Some slot
  | Some _ | None -> None

(* The text either side of the first [c]; nothing if there is none. *)
let split_at c s =
  Option.map
    (fun i ->
      (String.sub s 0 i, String.sub s (i + 1) (String.length s - i - 1)))
    (String.index_opt s c)

let readable move species slot =
  if move <> "" && is_slug move && is_slug species then
    Option.map (fun slot -> (move, slot, species)) (slot_of slot)
  else None

(* "move=slot:species" as its move and user; nothing if it is not readable. *)
let parse_entry entry =
  Option.bind (split_at '=' entry) (fun (move, rest) ->
      Option.bind (split_at ':' rest) (fun (slot, species) ->
          readable (String.trim move) (String.trim species) (String.trim slot)))

let add parsed entry =
  match parse_entry entry with
  | Some (move, slot, species) ->
      { parsed with users = record parsed.users ~move ~slot ~species }
  | None -> { parsed with rejected = entry :: parsed.rejected }

let parse text =
  let entries =
    List.filter (( <> ) "")
      (List.map String.trim (String.split_on_char ',' text))
  in
  let parsed = List.fold_left add { users = empty; rejected = [] } entries in
  { parsed with rejected = List.rev parsed.rejected }
