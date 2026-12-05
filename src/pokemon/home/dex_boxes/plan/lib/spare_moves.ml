type move = {
  target : Dex_layout.target;
  source : Home_box.place;
  pokemon : Home_box.pokemon;
}

type blocked = { target : Dex_layout.target; occupant : Home_box.pokemon }

type t = {
  moves : move list;
  available : int;
  blocked : blocked list;
  placed : int;
  unread : int;
  padding : (Home_box.place * Home_box.pokemon) list;
}

(* Every Pokémon in the source boxes by species, in [source_boxes] order and
   slot order within a box. *)
let add_spare by_species observed box slot =
  let place : Home_box.place = { box; slot } in
  match Home_box.observe observed place with
  | Empty | Unknown -> ()
  | Occupied pokemon ->
      let later =
        Option.value (Hashtbl.find_opt by_species pokemon.national) ~default:[]
      in
      Hashtbl.replace by_species pokemon.national ((place, pokemon) :: later)

let spares_by_species ~source_boxes observed =
  let by_species = Hashtbl.create Home_box.capacity in
  let add_box box =
    List.iter
      (add_spare by_species observed box)
      (List.rev Home_box.slot_numbers)
  in
  List.iter add_box (List.rev source_boxes);
  by_species

let spare_finder ~source_boxes observed =
  let by_species = spares_by_species ~source_boxes observed in
  fun (target : Dex_layout.target) ->
    Option.bind
      (Hashtbl.find_opt by_species target.national)
      (List.find_opt (fun (_, pokemon) -> Dex_layout.fits target pokemon))

type found = {
  found_moves : move list;
  found_blocked : blocked list;
  found_placed : int;
  found_unread : int;
}

let check_target observed find_spare found (target : Dex_layout.target) =
  match Home_box.observe observed target.place with
  | Unknown -> { found with found_unread = found.found_unread + 1 }
  | Occupied pokemon when Dex_layout.fits target pokemon ->
      { found with found_placed = found.found_placed + 1 }
  | Occupied occupant ->
      { found with found_blocked = { target; occupant } :: found.found_blocked }
  | Empty -> (
      match find_spare target with
      | Some (source, pokemon) ->
          let move = { target; source; pokemon } in
          { found with found_moves = move :: found.found_moves }
      | None -> found)

(* The Pokémon at [box], [slot] when no target uses that slot. *)
let off_target observed planned box slot =
  let place : Home_box.place = { box; slot } in
  match Home_box.observe observed place with
  | Occupied pokemon when not (List.mem place planned) -> Some (place, pokemon)
  | _ -> None

let padding observed (selection : Dex_layout.selection) =
  let planned =
    List.map (fun (t : Dex_layout.target) -> t.place) selection.all_targets
  in
  let in_box box =
    List.filter_map (off_target observed planned box) Home_box.slot_numbers
  in
  List.concat_map in_box selection.boxes

let find ~source_boxes observed (selection : Dex_layout.selection) ~limit =
  let find_spare = spare_finder ~source_boxes observed in
  let empty =
    { found_moves = []; found_blocked = []; found_placed = 0; found_unread = 0 }
  in
  let found =
    List.fold_left (check_target observed find_spare) empty selection.targets
  in
  let moves = List.rev found.found_moves in
  let available = List.length moves in
  let limit = Option.value limit ~default:available in
  {
    moves = List.filteri (fun i _ -> i < limit) moves;
    available;
    blocked = List.rev found.found_blocked;
    placed = found.found_placed;
    unread = found.found_unread;
    padding = padding observed selection;
  }
