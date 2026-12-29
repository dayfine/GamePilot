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
    name = { x = 1368; y = 100; w = 190; h = 44 };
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

let name_probes ~picture =
  List.concat_map
    (fun p ->
      Screen_text.probe ~picture ~id:(id "name" p) (on_card p layout.name))
    Party_place.all

(* The padlock's top on the first card, and how far off a row's may be. *)
let lock_top = 100.
let lock_reach = 10.
let sides = [ Party_place.Front; Back ]
let lock_id side = id "lock" { Party_place.row = 0; side }

(* Down the left edge of a column's four cards. *)
let lock_box side =
  on_card { row = 0; side }
    ({ x = 1290; y = 90; w = 45; h = 840 } : Switch.Native_box.t)

let player_probes ~names ~picture =
  List.concat_map
    (fun side ->
      Screen_template.probe ~names ~picture ~id:(lock_id side) Lock
        (lock_box side))
    sides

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

let locked_place m =
  let row_of (p : Party_place.t) top =
    Float.abs (top -. lock_top -. float_of_int (p.row * layout.row_dy))
    <= lock_reach
  in
  List.find_opt
    (fun (p : Party_place.t) ->
      Option.fold ~none:false ~some:(row_of p)
        (Screen_template.top m (lock_id p.side)))
    Party_place.all

let player m =
  Option.bind (locked_place m) (fun p ->
      Option.map
        (fun name -> (p, { Character.name }))
        (Screen_text.line m (id "name" p)))

let members ~party m =
  let everyone found =
    List.for_all (fun who -> List.exists (fun (_, w) -> w = who) found) party
  in
  let member_at p = Screen_text.find (Game_words.names party) m (id "name" p) in
  match all_of member_at Party_place.all with
  | Some found when everyone found -> Some found
  | _ -> None

let points m id =
  Option.map
    (fun (now, most) -> { now; most })
    (Option.bind (picture m id) Card_digits.out_of)

let cards ~party m =
  let card members p =
    match
      (List.assoc_opt p members, points m (id "hp" p), points m (id "sp" p))
    with
    | Some member, Some hp, Some sp -> Some { member; hp; sp }
    | _ -> None
  in
  Option.bind (members ~party m) (fun members ->
      all_of (card members) Party_place.all)

(* In battle a member's HP stands in the money's box, so the cards must show. *)
let money ~party m =
  Option.bind (members ~party m) (fun _ ->
      Option.bind (picture m money_id) Card_digits.number)
