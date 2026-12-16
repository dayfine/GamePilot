(* Box 1 is found by its Stars wallpaper (Move_pokemon.find_box1), so every
   box is known by number; the boxes are walked from the named box (else Box
   1) on to the right. In each, only the slots Pc_box_occupancy reads as
   holding a Pokémon are visited, row-major, the hand moved the shortest way
   (Box_hand). A Pokémon a pick still open takes is grabbed (MOVE), carried to
   the party panel and placed in its first free slot (PLACE). The party's room
   is checked before anything is grabbed. With slots named, nothing is
   walked: the title is scrolled to each slot's box, the hand taken there,
   PKMN DATA checked, and the Pokémon grabbed the same way. *)

open Frlg_readers
module M = Move_pokemon
module P = Living_dex_plan
module W = Pc_withdraw_steps
module R = Box_census_route

type game_steps = {
  move : M.game_steps;
  read_grid : unit -> bool list option;
  holds_item : unit -> bool option;
}

type request = {
  picks : W.pick list;
  box : int option;
  from_living_dex : bool;
  living_dex_slot : string -> P.slot option;
  slots : P.slot list;
}

let ( let* ) = Result.bind
let fail code detail = Error (Pokemon_engine.Failure.cause code detail)
let total_boxes = Pc_box_walk.total_boxes
let party_slots = Party_to_box.party_slots

(* Box 3's position 0 holds 0x0351: never visited (Move_pokemon). *)
let ace_box = 3

(* Reads of a box's grid until two read alike; past them every slot is
   visited. *)
let grid_reads = 6
let species_reads = 2
let slot_str box pos = Printf.sprintf "Box %d pos %d" box (pos + 1)

let rec settled_grid steps last tries =
  match steps.read_grid () with
  | Some g when last = Some g -> Some g
  | _ when tries <= 1 -> None
  | g -> settled_grid steps g (tries - 1)

(* The slots to visit in [box], row-major (the first of a species in the box
   is the one taken), with the hand on its title. *)
let targets steps box =
  let grid = settled_grid steps None grid_reads in
  List.sort compare (R.targets ~grid ~hand:R.Title)
  |> List.filter (fun p -> not (box = ace_box && p = 0))

let rec read_species (steps : M.game_steps) tries =
  match steps.read_species () with
  | Some _ as s -> s
  | None when tries > 1 -> read_species steps (tries - 1)
  | None -> None

(* This Pokémon sits in its own species' living-dex slot. *)
let in_own_slot req species box pos =
  req.living_dex_slot species = Some { P.box; pos }

(* The pick takes this species, holding an item or not (an unread item line
   is passed for a pick of nothing held). *)
let takes species holds (p : W.pick) =
  let species_ok =
    Option.fold ~none:true ~some:(String.equal species) p.species
  in
  let holding_ok =
    match p.holding with W.Anything -> true | W.Nothing -> holds = Some false
  in
  species_ok && holding_ok

(* The first pick still open that the Pokémon on this slot meets, unless it
   sits in its living-dex slot. *)
let wanted req remaining ~box ~pos species holds =
  if in_own_slot req species box pos && not req.from_living_dex then None
  else List.find_opt (takes species holds) remaining

let rec drop pick = function
  | [] -> []
  | p :: rest when p = pick -> rest
  | p :: rest -> p :: drop pick rest

(* With the hand on party slot 1, the last [n] slots (UP wraps to CANCEL,
   then 6, 5, ...) read empty. *)
let party_has_room (steps : M.game_steps) n =
  steps.press Wire.Up;
  let rec go slot left =
    if left = 0 then true
    else (
      steps.press Wire.Up;
      read_species steps species_reads = None && go (slot - 1) (left - 1))
  in
  go party_slots n

(* From the box title: the party shown (UP to PARTY POKéMON, A), its last
   slots read, then hidden again (B puts the hand on position 0) and the hand
   back on the title. *)
let check_room (steps : M.game_steps) n =
  steps.press Wire.Up;
  steps.press Wire.A;
  let room = party_has_room steps n in
  steps.press Wire.B;
  steps.press Wire.Up;
  if room then Ok ()
  else (
    steps.close ();
    fail "party_full" (Printf.sprintf "the party has no room for %d more" n))

(* Holding the Pokémon, from its slot: to the party panel, into its first
   free slot (Party_to_box.to_free_party_slot), checked, the party hidden. The
   hand ends on the box's position 0. *)
let to_party ~log (steps : M.game_steps) ~box ~pos species =
  let* () = M.from_pos_to_title steps ~box pos in
  steps.press Wire.Up;
  steps.press Wire.A;
  let* slot = Party_to_box.to_free_party_slot steps 1 in
  steps.press Wire.A;
  let where = Printf.sprintf "party slot %d" slot in
  let* () =
    M.expect_species steps ~cause:"move_place_unconfirmed" ~where species
  in
  steps.press Wire.B;
  log (Printf.sprintf "PC move: %s %s -> party." species (slot_str box pos));
  Ok ()

let grab ~log (steps : M.game_steps) ~box ~pos species =
  steps.press Wire.A;
  let* () = M.expect_grab_menu steps ~where:(slot_str box pos) in
  steps.press Wire.A;
  to_party ~log steps ~box ~pos species

type walk = {
  remaining : W.pick list;
  taken : string list;
  hand : Box_hand.spot;
}

(* [pick] met on [pos]: the Pokémon into the party, the hand then on the
   box's position 0. *)
let take ~log steps ~box ~pos w pick species =
  let* () = grab ~log steps.move ~box ~pos species in
  Ok
    {
      remaining = drop pick w.remaining;
      taken = species :: w.taken;
      hand = Box_hand.Slot 0;
    }

(* The Pokémon on [pos]: taken for a pick still open, or passed. *)
let visit ~log steps req ~box w pos =
  let* () = M.hand_to steps.move ~box ~from:w.hand ~to_:(Box_hand.Slot pos) in
  let at = { w with hand = Box_hand.Slot pos } in
  let meets species =
    wanted req w.remaining ~box ~pos species (steps.holds_item ())
    |> Option.map (fun pick -> (pick, species))
  in
  match Option.bind (read_species steps.move species_reads) meets with
  | None -> Ok at
  | Some (pick, species) -> take ~log steps ~box ~pos at pick species

let rec visit_all ~log steps req ~box w = function
  | [] -> Ok w
  | _ when w.remaining = [] -> Ok w
  | pos :: rest ->
      let* w = visit ~log steps req ~box w pos in
      visit_all ~log steps req ~box w rest

(* One box, from its title back to it. *)
let walk_box ~log steps req ~box w =
  let* w = visit_all ~log steps req ~box w (targets steps box) in
  let* () = M.hand_to steps.move ~box ~from:w.hand ~to_:Box_hand.Title in
  Ok { w with hand = Box_hand.Title }

(* The boxes in the walk's order: the first, then on to the right. *)
let order first =
  List.init total_boxes (fun i -> ((first - 1 + i) mod total_boxes) + 1)

let none_found req w first =
  let what =
    match List.find_map (fun (p : W.pick) -> p.species) w.remaining with
    | Some s -> s
    | None -> "Pokemon"
  in
  Printf.sprintf "no %s%s in Boxes %d to %d%s" what
    (if List.exists (fun (p : W.pick) -> p.holding = W.Nothing) w.remaining then
       " holding nothing"
     else "")
    first
    (((first + total_boxes - 2) mod total_boxes) + 1)
    (if req.from_living_dex then "" else " outside its living-dex slot")

let rec walk_boxes ~log steps req ~cur w = function
  | [] -> Ok (cur, w)
  | _ when w.remaining = [] -> Ok (cur, w)
  | box :: rest ->
      M.scroll_title steps.move ~from:cur ~to_:box;
      let* w = walk_box ~log steps req ~box w in
      walk_boxes ~log steps req ~cur:box w rest

let walk_session ~log steps req =
  let first = Option.value req.box ~default:1 in
  let w = { remaining = req.picks; taken = []; hand = Box_hand.Title } in
  let* _, w = walk_boxes ~log steps req ~cur:1 w (order first) in
  steps.move.close ();
  if w.remaining = [] then Ok (List.rev w.taken)
  else fail "no_withdraw_match" (none_found req w first)

(* A named slot: the species of the Pokémon there when it is what the pick
   asks for, else why not. *)
let slot_shows steps (pick : W.pick) ~where =
  let want = Option.value pick.species ~default:"a Pokemon" in
  match read_species steps.move species_reads with
  | None ->
      Error (Printf.sprintf "%s: expected %s, read an empty slot" where want)
  | Some got when not (takes got None { pick with holding = W.Anything }) ->
      Error (Printf.sprintf "%s: expected %s, read %s" where want got)
  | Some got when takes got (steps.holds_item ()) pick -> Ok got
  | Some got ->
      Error
        (Printf.sprintf
           "%s: the %s there may hold an item (\"holding\": \"anything\" takes \
            it)"
           where got)

(* The hand on the title of [cur]: to the pick's slot, the Pokémon there
   checked, then into the party and the hand back on the title. A mismatch
   leaves the slot as it was and closes the PC. *)
let take_from_slot ~log steps ~cur (pick, (slot : P.slot)) =
  M.scroll_title steps.move ~from:cur ~to_:slot.box;
  let* () = M.from_title_to_pos steps.move ~box:slot.box slot.pos in
  let where = Printf.sprintf "Box %d pos %d (from 0)" slot.box slot.pos in
  match slot_shows steps pick ~where with
  | Error why ->
      let* () = M.from_pos_to_title steps.move ~box:slot.box slot.pos in
      steps.move.close ();
      fail "withdraw_slot_mismatch" why
  | Ok species ->
      let* () = grab ~log steps.move ~box:slot.box ~pos:slot.pos species in
      let* () = M.from_pos_to_title steps.move ~box:slot.box 0 in
      Ok (slot.box, species)

let rec take_all ~log steps ~cur taken = function
  | [] -> Ok (List.rev taken)
  | named :: rest ->
      let* cur, species = take_from_slot ~log steps ~cur named in
      take_all ~log steps ~cur (species :: taken) rest

let rec paired picks slots =
  match (picks, slots) with
  | p :: ps, s :: ss -> (p, s) :: paired ps ss
  | _ -> []

let slot_session ~log steps req =
  if List.length req.slots <> List.length req.picks then (
    steps.move.close ();
    fail "bad_args"
      (Printf.sprintf "%d slots for %d picks" (List.length req.slots)
         (List.length req.picks)))
  else
    let* taken = take_all ~log steps ~cur:1 [] (paired req.picks req.slots) in
    steps.move.close ();
    Ok taken

let session ~log steps req =
  let* () = check_room steps.move (List.length req.picks) in
  if req.slots = [] then walk_session ~log steps req
  else slot_session ~log steps req

let run ~log steps req =
  steps.move.open_move_pokemon ();
  steps.move.press Wire.Up;
  match M.find_box1 steps.move (total_boxes - 1) with
  | Error _ as e ->
      steps.move.close ();
      e
  | Ok () -> session ~log steps req

(* Live game steps. *)
let look_timeout_ms = 1000

let read_frame f =
  match Effects.await ~timeout_ms:look_timeout_ms (fun _ -> true) with
  | Holds m -> f m
  | Timeout -> None

let live_grid () =
  Effects.with_probes Pc_box_occupancy.probes (fun () ->
      read_frame Pc_box_occupancy.occupied)

let live_holds_item () =
  Effects.with_probes Pc_box_screen.probes (fun () ->
      read_frame Pc_box_screen.holds_item)

let screen_game_steps ~log =
  {
    move = M.screen_game_steps ~log;
    read_grid = live_grid;
    holds_item = live_holds_item;
  }

let withdraw ~log (args : Pc_withdraw_args.t) =
  let request =
    {
      picks = args.picks;
      box = args.box;
      from_living_dex = args.from_living_dex;
      living_dex_slot = P.living_dex_slot (Text_data.species_names ());
      slots = args.slots;
    }
  in
  match run ~log (screen_game_steps ~log) request with
  | Error { code = "box_one_unread"; _ } when args.box = None && args.slots = []
    ->
      log "PC: no box shows the Stars wallpaper: WITHDRAW POKéMON instead.";
      Ok (Pc_withdraw.withdraw_all ~log args.picks)
  | result -> result
