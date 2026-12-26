module L = Frlg_rng.Unown_letter

let unown = "unown"
let letters_box = 7
let first_letter_pos = 5
let marks_box = 2
let first_mark_pos = 28
let last_letter = 25
let a_slot = Living_dex_later.slot unown

(* B to Z fill Box 7 after the living dex's last five; ! and ? do not fit. *)
let slot_at i =
  if i = 0 then a_slot
  else if i <= last_letter then Some (letters_box, first_letter_pos + i - 1)
  else Some (marks_box, first_mark_pos + i - last_letter - 1)

let slots = List.mapi (fun i l -> (l, slot_at i)) L.all
let slot letter = Option.join (List.assoc_opt letter slots)
let of_species species = Option.bind (L.of_species species) slot

let letter_at ~box ~pos =
  List.find_map
    (fun (l, s) -> if s = Some (box, pos) then Some l else None)
    slots

let shown species = if L.of_species species = None then species else unown
