type points = { now : int; most : int }
type card = { member : Character.t; hp : points; sp : points }

(* The boxes of the first card; the others are a pitch away. *)
type layout = {
  name : Switch.Native_box.t;
  hp : Switch.Native_box.t;
  sp : Switch.Native_box.t;
  back_dx : int;
  row_dy : int;
}

let layout =
  {
    name = { x = 1370; y = 100; w = 130; h = 42 };
    hp = { x = 1395; y = 204; w = 184; h = 29 };
    sp = { x = 1395; y = 242; w = 184; h = 28 };
    back_dx = 312;
    row_dy = 204;
  }

let money_box : Switch.Native_box.t = { x = 1720; y = 62; w = 180; h = 34 }
let money_id = "octopath0.cards.money"

let on_card (p : Party_place.t) box =
  let dx = match p.side with Front -> 0 | Back -> layout.back_dx in
  Switch.Native_box.shifted ~dx ~dy:(p.row * layout.row_dy) box

let id what (p : Party_place.t) =
  Printf.sprintf "octopath0.cards.%s.%d.%s" what p.row
    (match p.side with Front -> "front" | Back -> "back")

let name_id p member =
  id (Screen_template.file (Screen_template.Card_name member)) p

let name_probes ~(cast : Party_cast.t) ~names ~picture =
  let name p member =
    Screen_template.probe ~names ~picture ~id:(name_id p member)
      (Card_name member) (on_card p layout.name)
  in
  List.concat_map
    (fun p -> List.concat_map (name p) cast.members)
    Party_place.all

let pixels ~picture id box =
  match Switch.Native_box.probe_box ~picture box with
  | Some box -> [ Wire.gray_pixels_probe ~id ~box ~delivery:Latest ]
  | None -> []

let money_probe ~picture = pixels ~picture money_id money_box

let number_probes ~picture =
  money_probe ~picture
  @ List.concat_map
      (fun p ->
        pixels ~picture (id "hp" p) (on_card p layout.hp)
        @ pixels ~picture (id "sp" p) (on_card p layout.sp))
      Party_place.all

let picture m id : Card_digits.picture option =
  match Effects.probe m id with
  | Some (Wire.Gray_pixels { width; height; pixels }) ->
      Some { width; height; pixels }
  | _ -> None

(* [Some] of all the values, or [None] when one is missing. *)
let all_of read places =
  let found =
    List.filter_map (fun p -> Option.map (fun v -> (p, v)) (read p)) places
  in
  if List.length found = List.length places then Some found else None

let member_at ~(cast : Party_cast.t) m p =
  match
    List.filter
      (fun who -> Screen_template.shows m (name_id p who))
      cast.members
  with
  | [ who ] -> Some who
  | _ -> None

let members ~(cast : Party_cast.t) m =
  let everyone found =
    List.for_all
      (fun who -> List.exists (fun (_, w) -> w = who) found)
      cast.members
  in
  match all_of (member_at ~cast m) Party_place.all with
  | Some found when everyone found -> Some found
  | _ -> None

let points m id =
  Option.map
    (fun (now, most) -> { now; most })
    (Option.bind (picture m id) Card_digits.out_of)

let cards ~cast m =
  let card members p =
    match
      (List.assoc_opt p members, points m (id "hp" p), points m (id "sp" p))
    with
    | Some member, Some hp, Some sp -> Some { member; hp; sp }
    | _ -> None
  in
  Option.bind (members ~cast m) (fun members ->
      all_of (card members) Party_place.all)

(* In battle a member's HP stands in the money's box, so the cards must show. *)
let money ~cast m =
  Option.bind (members ~cast m) (fun _ ->
      Option.bind (picture m money_id) Card_digits.number)
