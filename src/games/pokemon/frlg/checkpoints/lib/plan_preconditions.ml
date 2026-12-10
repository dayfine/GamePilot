module Card = Frlg_readers.Trainer_card_front

let ( let* ) = Result.bind
let where = "metadata.preconditions"

let badge_name = function
  | `String name when List.mem name Card.badge_names -> Ok name
  | `String name ->
      Error
        (Printf.sprintf "%s.badges: %S is not a badge (%s)" where name
           (String.concat ", " Card.badge_names))
  | _ -> Error (where ^ ".badges: a badge is named by a string")

let all_ok results =
  List.fold_right
    (fun r acc ->
      let* x = r in
      let* rest = acc in
      Ok (x :: rest))
    results (Ok [])

(* At least that many badges, or these by name, read off the Trainer Card. *)
let badges : Yojson.Safe.t -> (Need.t, string) result = function
  | `Int n when n >= 0 && n <= List.length Card.badge_names ->
      Ok (Need.Badges_at_least n)
  | `Int n -> Error (Printf.sprintf "%s.badges: %d is not 0 to 8" where n)
  | `List names ->
      let* names = all_ok (List.map badge_name names) in
      Ok (Need.Badges names)
  | _ -> Error (where ^ ".badges: a count or a list of badge names")

let hall_of_fame : Yojson.Safe.t -> (Need.t, string) result = function
  | `Bool true -> Ok Need.Hall_of_fame
  | _ -> Error (where ^ ".hall_of_fame: only true")

(* At most the National Pokédex's 386 (pokefirered include/constants/species.h). *)
let max_caught = 386

(* Species caught, read off the Trainer Card (pokefirered src/trainer_card.c). *)
let caught : Yojson.Safe.t -> (Need.t, string) result = function
  | `Int n when n >= 0 && n <= max_caught -> Ok (Need.Caught_at_least n)
  | `Int n ->
      Error (Printf.sprintf "%s.caught: %d is not 0 to %d" where n max_caught)
  | _ -> Error (where ^ ".caught: a count of species caught")

(* Room for a catch that must not stop on a full party (a static encounter). *)
let free_party_slots : Yojson.Safe.t -> (Need.t, string) result = function
  | `Int n when n >= 1 && n <= Party_room.party_size ->
      Ok (Need.Free_party_slots n)
  | _ -> Error (where ^ ".free_party_slots: a count of 1 to 6")

let item_name = function
  | `String item -> Ok item
  | _ -> Error (where ^ ".any_item: an item is named by a string")

(* One of these bag items held: a Super Repel or a Max Repel. *)
let any_item : Yojson.Safe.t -> (Need.t, string) result = function
  | `List (_ :: _ as items) ->
      Result.map (fun l -> Need.Any_item l) (all_ok (List.map item_name items))
  | _ -> Error (where ^ ".any_item: a list of one or more item names")

let field (key, value) =
  match key with
  | "badges" -> badges value
  | "hall_of_fame" -> hall_of_fame value
  | "caught" -> caught value
  | "free_party_slots" -> free_party_slots value
  | "any_item" -> any_item value
  | _ -> Error (Printf.sprintf "%s.%s is not a known field." where key)

let needs (plan : Pokemon_engine.Plan.t) =
  match Option.bind plan.metadata (List.assoc_opt "preconditions") with
  | None -> Ok []
  | Some (`Assoc fields) -> all_ok (List.map field fields)
  | Some _ -> Error (where ^ " is not an object.")
