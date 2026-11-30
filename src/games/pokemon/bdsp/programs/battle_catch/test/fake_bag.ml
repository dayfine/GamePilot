(* A stand-in for the in-battle Bag's Medicine pocket as console A showed it
   (2026-11-29, battle-catch-testing-10): the items held top to bottom, seven
   rows shown, a row of context kept above and below the cursor while the list
   scrolls, and the cursor where the last heal of the battle left it. A list
   that wraps at its ends (console A's does, 2026-11-30) and one that stops
   there are both faked. The probes are
   Bdsp_readers.Medicine_list's: an outline on the cursor's row (grey under the
   item's Use menu) and each icon's score on every row. *)

type t = {
  mutable items : (string * int) list;
  mutable cursor : int;
  mutable top : int;
  wraps : bool;
}

let rows = 7

(* Console A's Medicine pocket, one used up leaves the list. *)
let console_a =
  [
    ("Potion", 5);
    ("Fresh Water", 3);
    ("Super Potion", 4);
    ("Hyper Potion", 2);
    ("Max Potion", 2);
    ("Full Restore", 1);
    ("Revive", 3);
    ("Max Revive", 4);
    ("Moomoo Milk", 1);
    ("Antidote", 3);
    ("Paralyze Heal", 7);
    ("Burn Heal", 7);
    ("Ice Heal", 5);
    ("Awakening", 5);
    ("Full Heal", 33);
    ("Ether", 2);
  ]

let make ?(wraps = false) ?(cursor = 0) items =
  let n = List.length items in
  { items; cursor; top = max 0 (min (cursor - 1) (n - rows)); wraps }

let length t = List.length t.items

(* Keep a row above and below the cursor in view while the list can scroll. *)
let scroll t =
  let max_top = max 0 (length t - rows) in
  if t.cursor < t.top + 1 then t.top <- max 0 (t.cursor - 1)
  else if t.cursor > t.top + rows - 2 then
    t.top <- min max_top (t.cursor - rows + 2)

let move t delta =
  let n = length t in
  let c = t.cursor + delta in
  t.cursor <-
    (if c < 0 then if t.wraps then n - 1 else 0
     else if c >= n then if t.wraps then 0 else n - 1
     else c);
  scroll t

let highlighted t = Option.map fst (List.nth_opt t.items t.cursor)

(* One of the highlighted item used: gone at its last, the rows below move
   up and the cursor stays on its row. *)
let use t =
  match List.nth_opt t.items t.cursor with
  | None -> failwith "used a row past the Medicine pocket"
  | Some (item, count) ->
      t.items <-
        (if count = 1 then List.remove_assoc item t.items
         else
           List.map
             (fun (name, n) -> if name = item then (name, n - 1) else (name, n))
             t.items);
      t.cursor <- min t.cursor (length t - 1);
      scroll t;
      item

let icons = [ ("Full Restore", "full_restore"); ("Max Potion", "max_potion") ]

(* Stand-in PNG bytes for Battle_catch.run: the fake's upload takes any. *)
let icon_pngs = List.map (fun (name, _) -> (name, "png")) icons
let own_score = 0.0005
let other_score = 0.03

let row_probes t ~under_menu k =
  let index = t.top + k in
  let item = Option.map fst (List.nth_opt t.items index) in
  let outline =
    if index <> t.cursor then 0. else if under_menu then 0.3 else 0.5
  in
  ( Printf.sprintf "bdsp_medicine_outline_%d" k,
    Wire.Color_count { fraction = outline; mean = None } )
  :: List.map
       (fun (name, slug) ->
         let score = if item = Some name then own_score else other_score in
         ( Printf.sprintf "bdsp_medicine_icon_%s_%d" slug k,
           Wire.Template_match { score; x = 0.; y = 0. } ))
       icons

let probes t ~under_menu =
  List.concat_map (row_probes t ~under_menu) (List.init rows Fun.id)
