module L = Frlg_rng.Unown_letter

let unown = "unown"
let letters_box = 2
let a_slot = Living_dex_later.slot unown

(* A letter's place in the alphabet is its position: A's in Box 2 stays empty. *)
let slots =
  List.mapi
    (fun i l -> (l, if i = 0 then a_slot else Some (letters_box, i)))
    L.all

let slot letter = Option.join (List.assoc_opt letter slots)
let of_species species = Option.bind (L.of_species species) slot

let letter_at ~box ~pos =
  List.find_map
    (fun (l, s) -> if s = Some (box, pos) then Some l else None)
    slots

let shown species = if L.of_species species = None then species else unown
