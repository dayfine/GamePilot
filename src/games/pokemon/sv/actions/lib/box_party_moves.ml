type place = Sv_readers.Box_screen.place

type view = {
  cursor : place option;
  holding : bool;
  menu_open : bool;
  box : int option;
  occupied : place -> bool option;
}

type game_steps = {
  read_view : unit -> view option;
  press : Wire.button -> unit;
  settle : unit -> unit;
  log : string -> unit;
}

let ( let* ) = Result.bind
let boxes = Sv_rules.Transfer_zone.boxes
let half_ring = boxes / 2
let lead : place = Party 0
let party_slots = Sv_readers.Box_screen.party_slots

(* Each pick-up or drop pressed at most this many times: a press the game
   drops is pressed again, as the fork's [change_held_mode] does. *)
let max_tries = 3
let name = Sv_readers.Box_screen.place_to_string

let box_press ~current ~target =
  if current = target then None
  else if (target - current + boxes) mod boxes <= half_ring then Some Wire.R
  else Some Wire.L

let read steps =
  Option.to_result ~none:"the box screen is not shown." (steps.read_view ())

let read_cursor steps () = Option.bind (steps.read_view ()) (fun v -> v.cursor)

(* A cursor not read is read once more after the screen settles: a Pokémon
   just picked up still slides over the highlight. *)
let read_settled_cursor steps () =
  match read_cursor steps () with
  | Some place -> Some place
  | None ->
      steps.settle ();
      read_cursor steps ()

let cursor_steps steps : Box_cursor.game_steps =
  { read_cursor = read_settled_cursor steps; press = steps.press }

let move_cursor steps place = Box_cursor.move (cursor_steps steps) place

(* After a press: the action menu shut again with B before anything else. *)
let check_menu steps v ~at =
  if v.menu_open then (
    steps.press Wire.B;
    Error
      (Printf.sprintf "a Pokémon's action menu opened at %s; closed with B."
         (name at)))
  else Ok v

let rec press_until steps button ~at ~wanted ~tries =
  steps.press button;
  let* v = read steps in
  let* v = check_menu steps v ~at in
  if wanted v then Ok ()
  else if tries >= max_tries then
    Error
      (Printf.sprintf "%s at %s did not take after %d presses."
         (Wire.string_of_button button)
         (name at) max_tries)
  else press_until steps button ~at ~wanted ~tries:(tries + 1)

let pick_up steps at =
  let* v = read steps in
  if v.holding then Error "the cursor already carries a Pokémon."
  else press_until steps Wire.Y ~at ~wanted:(fun v -> v.holding) ~tries:1

(* A only while a read shows the cursor carrying: never on a Pokémon left in
   its slot, whose menu A would open. *)
let drop steps at =
  let* v = read steps in
  if not v.holding then
    Error (Printf.sprintf "nothing carried to drop at %s." (name at))
  else press_until steps Wire.A ~at ~wanted:(fun v -> not v.holding) ~tries:1

let carry steps ~from ~onto =
  steps.log (Printf.sprintf "box moves: %s to %s" (name from) (name onto));
  let* () = move_cursor steps from in
  let* () = pick_up steps from in
  let* () = move_cursor steps onto in
  drop steps onto

let rec goto_box steps target ~presses =
  let* v = read steps in
  match v.box with
  | None -> Error "the box screen's number is not read."
  | Some n when n = target -> Ok ()
  | Some n when presses >= boxes ->
      Error (Printf.sprintf "box %d, not %d, after %d presses." n target boxes)
  | Some n ->
      Option.iter steps.press (box_press ~current:n ~target);
      steps.settle ();
      goto_box steps target ~presses:(presses + 1)

(* The settled screen with the cursor on the lead's card. *)
let lead_view steps =
  let* () = move_cursor steps lead in
  steps.settle ();
  read steps

let rec leading_filled = function
  | true :: rest -> 1 + leading_filled rest
  | _ -> 0

(* The party's size from the cards after the lead, all read: the filled ones
   before the first empty, with none filled after it. *)
let size_of_filled filled =
  let n = leading_filled filled in
  if List.exists Fun.id (List.filteri (fun i _ -> i >= n) filled) then
    Error "the party has a gap."
  else Ok (1 + n)

let party_size v =
  let after_lead =
    List.init (party_slots - 1) (fun i -> v.occupied (Party (i + 1)))
  in
  if List.mem None after_lead then Error "a party card is not read."
  else size_of_filled (List.map (Option.value ~default:false) after_lead)

let zone_slot v (z : Sv_rules.Transfer_zone.t) col =
  v.occupied (Sv_readers.Box_screen.Cell { row = z.row; col })

let zone_cells (z : Sv_rules.Transfer_zone.t) =
  List.init z.count (fun col ->
      (Sv_readers.Box_screen.Cell { row = z.row; col } : place))

let expect_party v n =
  let* size = party_size v in
  if size = n then Ok ()
  else Error (Printf.sprintf "the party holds %d, not %d." size n)

let rec each = function
  | [] -> Ok ()
  | f :: rest ->
      let* () = f () in
      each rest

let start steps (z : Sv_rules.Transfer_zone.t) =
  let* v = lead_view steps in
  let* size = party_size v in
  let* () = goto_box steps z.box ~presses:0 in
  steps.settle ();
  let* v = read steps in
  Ok (size, v)

let finish steps z ~party ~check =
  let* v = lead_view steps in
  let* () = expect_party v party in
  check z ~slot:(zone_slot v z)

let deposit steps (z : Sv_rules.Transfer_zone.t) =
  let* size, v = start steps z in
  let* () =
    if size - 1 < z.count then
      Error
        (Printf.sprintf "the party of %d has no %d to deposit after the lead."
           size z.count)
    else Ok ()
  in
  let* () = Sv_rules.Transfer_zone.check_empty z ~slot:(zone_slot v z) in
  let* () =
    each
      (List.map
         (fun onto () -> carry steps ~from:(Party 1) ~onto)
         (zone_cells z))
  in
  finish steps z ~party:(size - z.count)
    ~check:Sv_rules.Transfer_zone.check_filled

let withdraw steps (z : Sv_rules.Transfer_zone.t) =
  let* size, v = start steps z in
  let* () =
    if size + z.count > party_slots then
      Error (Printf.sprintf "the party of %d has no room for %d." size z.count)
    else Ok ()
  in
  let* () = Sv_rules.Transfer_zone.check_filled z ~slot:(zone_slot v z) in
  let* () =
    each
      (List.mapi
         (fun i from () -> carry steps ~from ~onto:(Party (size + i)))
         (zone_cells z))
  in
  finish steps z ~party:(size + z.count)
    ~check:Sv_rules.Transfer_zone.check_empty
