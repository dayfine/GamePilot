(* Party_to_box: fake_game_steps over MOVE POKéMON's box screen and party
   panel, laid out as pret's HandleInput_* moves the hand: the target slot
   checked empty, the member found from the party's last slot, grabbed, the
   party hidden, and placed; an occupied slot refused before anything is held,
   and one PKMN DATA missed refused by SHIFT with the member put back; an egg
   by its slot stored though PKMN DATA reads it blank; Box 1 found by its new
   game's name without Stars; a later store by way of Box 1 from the box the
   last one left. Deposit_slot_check on the same boxes. *)

open OUnit2
open Matchers
open Frlg_actions
module P = Living_dex_plan
module S = Pc_deposit_steps

type area =
  | Title
  | In_box of int
  | Party_button
  | Close_button
  | In_party of int

type fake = {
  mutable area : area;
  mutable cur_box : int;
  mutable holding : string option;
  mutable menu_open : bool;
  mutable closed : bool;
  mutable turns : int;  (** Boxes turned on the title. *)
  party : string option array;
  board : (int * int, string) Hashtbl.t;
  hidden : (int * int) list;  (** Occupied, but PKMN DATA does not read. *)
  blank : string list;  (** Species PKMN DATA never reads. *)
  stars : int list;  (** The boxes with the Stars wallpaper. *)
  mutable late : int;  (** The next looks at a title that show nothing. *)
  named : int -> bool;  (** Whether a box still has its new game's name. *)
}

let make ?(hidden = []) ?(blank = []) ?(stars = [ 1 ]) ?(late = 0)
    ?(named = Fun.const false) ~start_box ~party boxed =
  let board = Hashtbl.create 32 in
  List.iter (fun (b, p, sp) -> Hashtbl.replace board (b, p) sp) boxed;
  let party = Array.init 6 (fun i -> List.nth_opt party i) in
  {
    area = In_box 0;
    cur_box = start_box;
    holding = None;
    menu_open = false;
    closed = false;
    turns = 0;
    party;
    board;
    hidden;
    blank;
    stars;
    late;
    named;
  }

let occupant st =
  match st.area with
  | In_box p -> Hashtbl.find_opt st.board (st.cur_box, p)
  | In_party p when p < 6 -> st.party.(p)
  | _ -> None

let take st =
  let held = occupant st in
  (match st.area with
  | In_box p -> Hashtbl.remove st.board (st.cur_box, p)
  | In_party p when p < 6 -> st.party.(p) <- None
  | _ -> ());
  held

let put st sp =
  match st.area with
  | In_box p -> Hashtbl.replace st.board (st.cur_box, p) sp
  | In_party p -> st.party.(p) <- Some sp
  | _ -> ()

(* pret's HidePartyMenu: CompactPartySlots closes the gaps. *)
let compact st =
  let members = List.filter_map Fun.id (Array.to_list st.party) in
  Array.iteri (fun i _ -> st.party.(i) <- List.nth_opt members i) st.party

let turn st d =
  st.turns <- st.turns + 1;
  st.cur_box <- ((st.cur_box - 1 + d + 14) mod 14) + 1

let spot = function
  | Title -> Some Box_hand.Title
  | In_box p -> Some (Box_hand.Slot p)
  | Party_button -> Some (Box_hand.Button 0)
  | Close_button -> Some (Box_hand.Button 1)
  | In_party _ -> None

let area_of : Box_hand.spot -> area = function
  | Title -> Title
  | Slot p -> In_box p
  | Button 0 -> Party_button
  | Button _ -> Close_button

(* The box screen as Box_hand moves the hand; the party panel as pret's
   HandleInput_InParty. *)
let move st (b : Wire.button) =
  match (st.area, b) with
  | Title, (Left | Right) -> turn st (if b = Left then -1 else 1)
  | In_party p, Up -> st.area <- In_party (if p = 0 then 6 else p - 1)
  | In_party p, Down -> st.area <- In_party (if p = 6 then 0 else p + 1)
  | In_party p, Right when p > 0 -> st.area <- In_box 0
  | In_party _, _ -> ()
  | area, b ->
      Option.iter
        (fun s ->
          Option.iter (fun n -> st.area <- area_of n) (Box_hand.step s b))
        (spot area)

let a st =
  match (st.area, st.menu_open) with
  | Party_button, _ -> st.area <- In_party 0
  | _, false -> st.menu_open <- true
  | _, true -> (
      st.menu_open <- false;
      match st.holding with
      | None -> st.holding <- take st
      | Some sp ->
          put st sp;
          st.holding <- None)

let press st = function
  | (Wire.Up | Wire.Down | Wire.Left | Wire.Right | Wire.Start) as b ->
      move st b
  | Wire.A -> a st
  | Wire.B -> (
      if st.menu_open then st.menu_open <- false
      else
        match st.area with
        | In_party _ ->
            compact st;
            st.area <- In_box 0
        | _ -> ())
  | _ -> ()

(* While a member is held, PKMN DATA shows it (pret TrySetDisplayMonData). *)
let read_species st () =
  let shown =
    match (st.holding, st.area) with
    | Some _, _ -> st.holding
    | None, In_box p when List.mem (st.cur_box, p) st.hidden -> None
    | None, _ -> occupant st
  in
  Option.bind shown (fun s -> if List.mem s st.blank then None else Some s)

let read_menu_row0 st () =
  let occupied =
    match st.area with
    | In_box p -> Hashtbl.mem st.board (st.cur_box, p)
    | _ -> occupant st <> None
  in
  if not st.menu_open then None
  else
    match (st.holding, occupied) with
    | None, true -> Some "MOVE"
    | Some _, false -> Some "PLACE"
    | Some _, true -> Some "SHIFT"
    | None, false -> Some "CANCEL"

let steps st : Move_pokemon.game_steps =
  {
    open_move_pokemon = (fun () -> st.area <- In_box 0);
    press = press st;
    is_stars =
      (fun () -> st.late = 0 && st.area = Title && List.mem st.cur_box st.stars);
    title_box =
      (fun () ->
        if st.late = 0 && st.area = Title && st.named st.cur_box then
          Some st.cur_box
        else None);
    wait_again = (fun () -> st.late <- max 0 (st.late - 1));
    read_species = read_species st;
    read_menu_row0 = read_menu_row0 st;
    close = (fun () -> st.closed <- st.area = Title && st.holding = None);
  }

let run ?(last_box = ref None) st target to_ =
  Party_to_box.run ~log:ignore ~last_box (steps st) target to_

let target : P.slot = { box = 9; pos = 13 }
let party = [ "squirtle"; "ekans"; "pidgey"; "ekans" ]
let opt = Option.fold ~none:"None" ~some:Fun.id
let flag = string_of_bool

let fails code result =
  match result with
  | Error (f : Pokemon_engine.Failure.cause) ->
      assert_that f.code (equal_to ~printer:Fun.id code)
  | Ok slot -> assert_failure (Printf.sprintf "expected %s, got %d" code slot)

let party_text st =
  String.concat ", " (List.filter_map Fun.id (Array.to_list st.party))

let placed ~slot ~left st result =
  (match result with
  | Ok s -> assert_that s (equal_to ~printer:string_of_int slot)
  | Error c -> assert_failure (Pokemon_engine.Failure.cause_to_string c));
  assert_that
    (Hashtbl.find_opt st.board (9, 13))
    (equal_to ~printer:opt (Some "ekans"));
  assert_that (party_text st) (equal_to ~printer:Fun.id left);
  assert_that st.closed (equal_to ~printer:flag true)

let cases =
  [
    ( "by species: the last ekans, from the box the PC opened on" >:: fun _ ->
      let st = make ~start_box:13 ~party [] in
      placed ~slot:4 ~left:"squirtle, ekans, pidgey" st
        (run st (S.by_species "ekans") target) );
    ( "by slot: that member" >:: fun _ ->
      let st = make ~start_box:4 ~party [] in
      placed ~slot:2 ~left:"squirtle, pidgey, ekans" st
        (run st (S.in_slot ~slot:2 "ekans") target) );
    ( "occupied slot read: refused before anything is held" >:: fun _ ->
      let st = make ~start_box:1 ~party [ (9, 13, "rattata") ] in
      fails "deposit_slot_occupied" (run st (S.by_species "ekans") target);
      assert_that st.holding (equal_to ~printer:opt None);
      assert_that st.party.(3) (equal_to ~printer:opt (Some "ekans"));
      assert_that st.closed (equal_to ~printer:flag true) );
    ( "occupied slot not read: SHIFT refused, nothing overwritten" >:: fun _ ->
      let st =
        make ~hidden:[ (9, 13) ] ~start_box:1 ~party [ (9, 13, "rattata") ]
      in
      fails "move_slot_occupied" (run st (S.by_species "ekans") target);
      assert_that
        (Hashtbl.find_opt st.board (9, 13))
        (equal_to ~printer:opt (Some "rattata")) );
    ( "SHIFT refused: the member back in the party as its last, PC closed"
    >:: fun _ ->
      let st =
        make ~hidden:[ (9, 13) ] ~start_box:1 ~party [ (9, 13, "rattata") ]
      in
      fails "move_slot_occupied" (run st (S.in_slot ~slot:2 "ekans") target);
      assert_that st.holding (equal_to ~printer:opt None);
      assert_that (party_text st)
        (equal_to ~printer:Fun.id "squirtle, pidgey, ekans, ekans");
      assert_that st.closed (equal_to ~printer:flag true) );
    ( "SHIFT refused, a full party: the member back in slot 6" >:: fun _ ->
      let party = [ "squirtle"; "ekans"; "pidgey"; "ekans"; "abra"; "zubat" ] in
      let st =
        make ~hidden:[ (9, 13) ] ~start_box:1 ~party [ (9, 13, "rattata") ]
      in
      fails "move_slot_occupied" (run st (S.in_slot ~slot:2 "ekans") target);
      assert_that st.party.(5) (equal_to ~printer:opt (Some "ekans"));
      assert_that st.closed (equal_to ~printer:flag true) );
    ( "species not in the party: no_member, back out" >:: fun _ ->
      let st = make ~start_box:1 ~party [] in
      fails "no_member" (run st (S.by_species "voltorb") target);
      assert_that st.closed (equal_to ~printer:flag true) );
    ( "egg by slot, PKMN DATA blank (console B 12-21): stored" >:: fun _ ->
      let party = [ "squirtle"; "ekans"; "egg"; "pidgey" ] in
      let st = make ~blank:[ "egg" ] ~start_box:4 ~party [] in
      (match run st (S.in_slot ~slot:3 "egg") target with
      | Ok s -> assert_that s (equal_to ~printer:string_of_int 3)
      | Error c -> assert_failure (Pokemon_engine.Failure.cause_to_string c));
      assert_that
        (Hashtbl.find_opt st.board (9, 13))
        (equal_to ~printer:opt (Some "egg"));
      assert_that (party_text st)
        (equal_to ~printer:Fun.id "squirtle, ekans, pidgey");
      assert_that st.closed (equal_to ~printer:flag true) );
    ( "egg by slot, PKMN DATA reads EGG: stored" >:: fun _ ->
      let party = [ "squirtle"; "egg" ] in
      let st = make ~start_box:4 ~party [] in
      ignore (run st (S.in_slot ~slot:2 "egg") target : (int, _) result);
      assert_that
        (Hashtbl.find_opt st.board (9, 13))
        (equal_to ~printer:opt (Some "egg")) );
    ( "egg by slot, the slot shows another species: refused" >:: fun _ ->
      let st = make ~start_box:1 ~party [] in
      fails "move_species_mismatch" (run st (S.in_slot ~slot:3 "egg") target);
      assert_that st.holding (equal_to ~printer:opt None) );
    ( "blank PKMN DATA on a slot named ekans: still refused" >:: fun _ ->
      let st = make ~blank:[ "ekans" ] ~start_box:1 ~party [] in
      fails "move_species_mismatch" (run st (S.in_slot ~slot:2 "ekans") target);
      assert_that st.holding (equal_to ~printer:opt None) );
    ( "slot shows another species: refused before grabbing" >:: fun _ ->
      let st = make ~start_box:1 ~party [] in
      fails "move_species_mismatch" (run st (S.in_slot ~slot:3 "ekans") target);
      assert_that st.holding (equal_to ~printer:opt None) );
  ]

(* pc_deposit's "living_dex_stage": the one slot Deposit_target picks for the
   copy's stage, Kadabra meant for Alakazam (Box 10 pos 4), whatever else is
   empty; held, the deposit fails and nothing moves elsewhere. *)
let names =
  Result.get_ok
    (Frlg_text.Species_names.load
       (Result.get_ok
          (Repo_io.Repo_files.require
             "src/games/pokemon/frlg/assets/species_names_eng.txt")))

let stage_slot species stage =
  match Deposit_target.choice names species (Deposit_target.Stage stage) with
  | Ok c -> c.slot
  | Error _ -> assert_failure ("no slot for " ^ stage)

let alakazam : P.slot = { box = 10; pos = 4 }

let stage_cases =
  [
    ( "living_dex_stage: Kadabra to Alakazam's slot, Kadabra's empty"
    >:: fun _ ->
      let st = make ~start_box:4 ~party:[ "squirtle"; "kadabra" ] [] in
      let slot = stage_slot "kadabra" "alakazam" in
      assert_that slot (equal_to alakazam);
      ignore (run st (S.by_species "kadabra") slot : (int, _) result);
      assert_that
        (Hashtbl.find_opt st.board (10, 4))
        (equal_to ~printer:opt (Some "kadabra"));
      assert_that
        (Hashtbl.find_opt st.board (10, 3))
        (equal_to ~printer:opt None) );
    ( "living_dex_stage: Alakazam's slot held, nothing stored" >:: fun _ ->
      let st =
        make ~start_box:4 ~party:[ "squirtle"; "kadabra" ]
          [ (10, 4, "alakazam") ]
      in
      fails "deposit_slot_occupied"
        (run st (S.by_species "kadabra") (stage_slot "kadabra" "alakazam"));
      assert_that (party_text st) (equal_to ~printer:Fun.id "squirtle, kadabra");
      assert_that (Hashtbl.length st.board) (equal_to ~printer:string_of_int 1)
    );
  ]

(* The boxes of a save that never set a wallpaper, then ones with no mark of
   Box 1 at all: named by the player, no Stars. *)
let code_and_repeats = function
  | Ok _ -> "ok"
  | Error (c : Pokemon_engine.Failure.cause) ->
      Printf.sprintf "%s, repeats %b" c.code c.repeats

let ace_partner : P.slot = { box = 3; pos = 1 }

let check_slot ?(grid = true) st slot =
  let read_grid () =
    if grid && st.area = Title then
      Some (List.init 30 (fun p -> Hashtbl.mem st.board (st.cur_box, p)))
    else None
  in
  Deposit_slot_check.run ~log:ignore { move = steps st; read_grid } slot

let says want st result =
  assert_that (code_and_repeats result) (equal_to ~printer:Fun.id want);
  assert_that st.closed (equal_to ~printer:flag true);
  assert_that st.holding (equal_to ~printer:opt None)

let every_box = Fun.const true

(* The check, then the deposit from the box it left open: Box 3 both times,
   from every box the PC may open on. *)
let agree ~named ~stars _ =
  for start_box = 1 to Pc_box_walk.total_boxes do
    let st = make ~named ~stars ~start_box ~party [] in
    says "ok" st (check_slot st ace_partner);
    says "ok" st (run st (S.by_species "ekans") ace_partner);
    assert_that
      (Hashtbl.find_opt st.board (3, 1))
      (equal_to ~printer:opt (Some "ekans"))
  done

let box1_cases =
  [
    ( "default wallpapers and names: Box 1 by its name, stored" >:: fun _ ->
      let st = make ~stars:[] ~named:every_box ~start_box:7 ~party [] in
      placed ~slot:4 ~left:"squirtle, ekans, pidgey" st
        (run st (S.by_species "ekans") target) );
    ( "no Stars, no BOX1: stopped without a retry, PC closed" >:: fun _ ->
      let st = make ~stars:[] ~start_box:3 ~party [] in
      says "box_one_unread, repeats true" st
        (run st (S.by_species "ekans") target) );
    ( "slot check, default wallpapers: empty" >:: fun _ ->
      let st = make ~stars:[] ~named:every_box ~start_box:3 ~party [] in
      says "ok" st (check_slot st ace_partner) );
    "check, then deposit: BOX1, with Stars on BOX5"
    >:: agree ~named:every_box ~stars:[ 5 ];
    "check, then deposit: Stars on Box 1, renamed, and on BOX5"
    >:: agree ~named:(fun b -> b <> 1) ~stars:[ 1; 5 ];
    ( "BOX1, and Stars on a renamed Box 5: either may be Box 1" >:: fun _ ->
      let st =
        make ~named:(fun b -> b <> 5) ~stars:[ 5 ] ~start_box:1 ~party []
      in
      says "box_one_unread, repeats true" st (check_slot st ace_partner) );
    ( "BOX1's picture comes late: it is looked at again" >:: fun _ ->
      let st = make ~stars:[] ~named:every_box ~late:1 ~start_box:1 ~party [] in
      says "ok" st (check_slot st ace_partner) );
    ( "slot check: the slot held, PKMN DATA blank" >:: fun _ ->
      let st =
        make ~hidden:[ (3, 1) ] ~start_box:1 ~party [ (3, 1, "magikarp") ]
      in
      says "deposit_slot_occupied, repeats true" st (check_slot st ace_partner)
    );
    ( "slot check: a neighbour held is no matter" >:: fun _ ->
      let st = make ~start_box:1 ~party [ (3, 0, "abra"); (3, 2, "abra") ] in
      says "ok" st (check_slot st ace_partner) );
    ( "slot check: no Stars, no BOX1" >:: fun _ ->
      let st = make ~stars:[] ~start_box:3 ~party [] in
      says "box_one_unread, repeats true" st (check_slot st ace_partner) );
    ( "slot check: the grid unread, tried again" >:: fun _ ->
      let st = make ~start_box:3 ~party [] in
      says "deposit_slot_unread, repeats false" st
        (check_slot ~grid:false st ace_partner) );
  ]

(* The turns of a store at [pos] of Box [box], which must succeed. *)
let store_turns ~last_box st species box pos =
  st.turns <- 0;
  says "ok" st (run ~last_box st (S.by_species species) { P.box; pos });
  assert_that
    (Hashtbl.find_opt st.board (box, pos))
    (equal_to ~printer:opt (Some species));
  st.turns

let turns_are want got = assert_that got (equal_to ~printer:string_of_int want)

(* Every box looked at, then from Box 7 back to Box 4. *)
let searched_from_7_to_4 = 14 + 3

let last_box_cases =
  [
    ( "a second store in Box 4 goes by Box 1 only" >:: fun _ ->
      let st = make ~start_box:7 ~party [] in
      let last_box = ref None in
      turns_are searched_from_7_to_4 (store_turns ~last_box st "ekans" 4 0);
      turns_are 6 (store_turns ~last_box st "pidgey" 4 1);
      turns_are 6 (store_turns ~last_box st "squirtle" 12 13) );
    ( "the PC opens on another box than it was left on: all looked at"
    >:: fun _ ->
      let st = make ~start_box:7 ~party [] in
      let last_box = ref None in
      ignore (store_turns ~last_box st "ekans" 4 0 : int);
      st.cur_box <- 10;
      let turns = store_turns ~last_box st "pidgey" 4 1 in
      assert_that (turns >= 14) (equal_to ~printer:flag true) );
    ( "Box 1 not found: nothing is remembered" >:: fun _ ->
      let st = make ~stars:[] ~start_box:3 ~party [] in
      let last_box = ref (Some 3) in
      says "box_one_unread, repeats true" st
        (run ~last_box st (S.by_species "ekans") target);
      assert_that !last_box (equal_to None) );
  ]

let () =
  run_test_tt_main
    ("party to box" >::: cases @ stage_cases @ box1_cases @ last_box_cases)
