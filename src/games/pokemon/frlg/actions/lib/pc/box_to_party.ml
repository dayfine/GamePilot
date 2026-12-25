(* Box 1 is found by its Stars wallpaper (Move_pokemon.find_box1), so every
   box is known by number; the boxes are walked from the named box (else Box
   1) on to the right. In each, only the slots Pc_box_occupancy reads as
   holding a Pokémon are visited, row-major, the hand moved the shortest way
   (Box_hand). A Pokémon a pick still open takes is grabbed (MOVE), carried to
   the party panel and placed in its first free slot (PLACE), the party's room
   checked first. Slots named, the hand goes straight to each instead, PKMN
   DATA checked before the grab. *)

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

(* Box 3's position 0 holds 0x0351: never visited (Move_pokemon). *)
let ace_box = 3

(* Reads of a box's grid until two read alike. *)
let grid_reads = 6

let settled_grid steps =
  let rec go last tries =
    match steps.read_grid () with
    | Some g when last = Some g -> Some g
    | _ when tries <= 1 -> None
    | g -> go g (tries - 1)
  in
  go None grid_reads

(* The slots to visit in [box], row-major (the first of a species in the box
   is the one taken), with the hand on its title; every slot when the grid does
   not read. *)
let targets steps box =
  let grid = settled_grid steps in
  List.sort compare (R.targets ~grid ~hand:R.Title)
  |> List.filter (fun p -> not (box = ace_box && p = 0))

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

type walk = {
  remaining : W.pick list;
  taken : string list;
  hand : Box_hand.spot;
}

(* [pick] met on [pos]: the Pokémon into the party, the hand then on the
   box's position 0. *)
let take ~log steps ~box ~pos w pick species =
  let* () = Box_grab.grab ~log steps.move ~box ~pos species in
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
  match Option.bind (Box_grab.read_species steps.move) meets with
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

let refused fmt = Printf.ksprintf (fun why -> Error why) fmt

(* A named slot: the species of the Pokémon there when it is what the pick
   asks for, else why not. *)
let slot_shows steps (pick : W.pick) ~where =
  let want = Option.value pick.species ~default:"a Pokemon" in
  match Box_grab.read_species steps.move with
  | None -> refused "%s: expected %s, read an empty slot" where want
  | Some got when not (takes got None { pick with holding = W.Anything }) ->
      refused "%s: expected %s, read %s" where want got
  | Some got when takes got (steps.holds_item ()) pick -> Ok got
  | Some got ->
      refused "%s: the %s there may hold an item (holding: anything takes it)"
        where got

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
      let* () =
        Box_grab.grab ~log steps.move ~box:slot.box ~pos:slot.pos species
      in
      let* () = M.from_pos_to_title steps.move ~box:slot.box 0 in
      Ok (slot.box, species)

(* Each pick from its slot, in order ({!Pc_withdraw_args} pairs them). *)
let rec take_all ~log steps ~cur taken picks slots =
  match (picks, slots) with
  | pick :: picks, slot :: slots ->
      let* cur, species = take_from_slot ~log steps ~cur (pick, slot) in
      take_all ~log steps ~cur (species :: taken) picks slots
  | _ -> Ok (List.rev taken)

let slot_session ~log steps req =
  let* taken = take_all ~log steps ~cur:1 [] req.picks req.slots in
  steps.move.close ();
  Ok taken

let session ~log steps req =
  let* () = Box_grab.check_room steps.move (List.length req.picks) in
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
