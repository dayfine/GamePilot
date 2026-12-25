(* Box_to_party: fake_game_steps over MOVE POKéMON's box screen and party
   panel, laid out as pret's HandleInput_* moves the hand (as
   Test_party_to_box's), with the grid of occupied slots, each slot's held
   item, and Box 1's Stars wallpaper. Console B's failures of 2026-12-15: the
   PC opened on Box 8 (living dex #1-30) and the withdraw of a spare Weedle
   took the living-dex Weedle there; opened on Box 7 (the legendaries) it
   walked from Box 7 toward Box 6's living-dex Larvitar while the spares sat
   in Box 1. *)

open OUnit2
open Matchers
open Frlg_actions
module P = Living_dex_plan
module W = Pc_withdraw_steps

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
  mutable read : (int * int) list;  (** Slots PKMN DATA was read on. *)
  party : string option array;
  board : (int * int, string) Hashtbl.t;
  items : (int * int) list;  (** Slots whose Pokémon holds an item. *)
  stars : bool;  (** Box 1 shows the Stars wallpaper. *)
}

let make ?(items = []) ?(stars = true) ~start_box ~party boxed =
  let board = Hashtbl.create 32 in
  List.iter (fun (b, p, sp) -> Hashtbl.replace board (b, p) sp) boxed;
  let party = Array.init 6 (fun i -> List.nth_opt party i) in
  {
    area = In_box 0;
    cur_box = start_box;
    holding = None;
    menu_open = false;
    closed = false;
    read = [];
    party;
    board;
    items;
    stars;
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

let turn st d = st.cur_box <- ((st.cur_box - 1 + d + 14) mod 14) + 1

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

let read_species st () =
  (match st.area with
  | In_box p -> st.read <- (st.cur_box, p) :: st.read
  | _ -> ());
  match st.holding with Some _ -> st.holding | None -> occupant st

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

let grid st () =
  match st.area with
  | Title -> Some (List.init 30 (fun p -> Hashtbl.mem st.board (st.cur_box, p)))
  | _ -> None

let holds_item st () =
  match st.area with
  | In_box p when Hashtbl.mem st.board (st.cur_box, p) ->
      Some (List.mem (st.cur_box, p) st.items)
  | _ -> Some false

let steps st : Box_to_party.game_steps =
  {
    move =
      {
        open_move_pokemon = (fun () -> st.area <- In_box 0);
        press = press st;
        is_stars = (fun () -> st.stars && st.area = Title && st.cur_box = 1);
        title_box = (fun () -> None);
        wait_again = ignore;
        read_species = read_species st;
        read_menu_row0 = read_menu_row0 st;
        close = (fun () -> st.closed <- st.area = Title && st.holding = None);
      };
    read_grid = grid st;
    holds_item = holds_item st;
  }

(* Console B's living-dex slots of the species these tests withdraw
   (Living_dex_plan: dex #11 and #13 in Box 8, Larvitar past #151 in Box 6). *)
let living_dex_slot = function
  | "metapod" -> Some { P.box = 8; pos = 10 }
  | "weedle" -> Some { P.box = 8; pos = 12 }
  | "larvitar" -> Some { P.box = 6; pos = 28 }
  | _ -> None

let request ?box ?(from_living_dex = false) ?(slots = []) species :
    Box_to_party.request =
  {
    picks = List.map W.of_species species;
    box;
    from_living_dex;
    living_dex_slot;
    slots = List.map (fun (box, pos) -> { P.box; pos }) slots;
  }

let run st req = Box_to_party.run ~log:ignore (steps st) req
let opt = Option.fold ~none:"None" ~some:Fun.id
let flag = string_of_bool

let party_text st =
  String.concat ", " (List.filter_map Fun.id (Array.to_list st.party))

let took ~party ~left st result =
  (match result with
  | Ok _ -> ()
  | Error c -> assert_failure (Pokemon_engine.Failure.cause_to_string c));
  List.iter
    (fun (b, p, sp) ->
      assert_that
        (Hashtbl.find_opt st.board (b, p))
        (equal_to
           ~printer:(fun o ->
             Printf.sprintf "Box %d pos %d: %s" b (p + 1) (opt o))
           (Some sp)))
    left;
  assert_that (party_text st) (equal_to ~printer:Fun.id party);
  assert_that st.closed (equal_to ~printer:flag true)

let fails code st result =
  (match result with
  | Error (f : Pokemon_engine.Failure.cause) ->
      assert_that f.code (equal_to ~printer:Fun.id code)
  | Ok taken ->
      assert_failure
        (Printf.sprintf "expected %s, took %s" code (String.concat ", " taken)));
  assert_that st.holding (equal_to ~printer:opt None);
  assert_that st.closed (equal_to ~printer:flag true)

let party = [ "blastoise"; "haunter" ]

(* Box 1 on console B (2026-12-15): the spares; Box 8: the living dex. *)
let box_one =
  [
    (1, 0, "rattata");
    (1, 1, "paras");
    (1, 18, "larvitar");
    (1, 19, "larvitar");
    (1, 20, "gloom");
    (1, 24, "poliwag");
    (1, 25, "metapod");
    (1, 26, "weedle");
  ]

let box_eight =
  [
    (8, 0, "bulbasaur");
    (8, 10, "metapod");
    (8, 12, "weedle");
    (8, 14, "beedrill");
  ]

let cases =
  [
    ( "PC on Box 8: the spare Weedle in Box 1, not the living dex's" >:: fun _ ->
      let st = make ~start_box:8 ~party (box_one @ box_eight) in
      took ~party:"blastoise, haunter, weedle"
        ~left:[ (8, 12, "weedle"); (8, 10, "metapod") ]
        st
        (run st (request [ "weedle" ])) );
    ( "PC on Box 8: the spare Metapod in Box 1, not the living dex's"
    >:: fun _ ->
      let st = make ~start_box:8 ~party (box_one @ box_eight) in
      took ~party:"blastoise, haunter, metapod"
        ~left:[ (8, 10, "metapod") ]
        st
        (run st (request [ "metapod" ])) );
    ( "PC on Box 7: Box 1's first spare Larvitar (pos 19), not Box 6's"
    >:: fun _ ->
      let st =
        make ~start_box:7 ~party
          (box_one @ [ (7, 0, "lugia"); (6, 28, "larvitar") ])
      in
      took ~party:"blastoise, haunter, larvitar"
        ~left:[ (6, 28, "larvitar"); (1, 19, "larvitar") ]
        st
        (run st (request [ "larvitar" ])) );
    ( "the living-dex slot passed wherever the walk meets it" >:: fun _ ->
      let st = make ~start_box:8 ~party (box_eight @ [ (9, 3, "weedle") ]) in
      took ~party:"blastoise, haunter, weedle"
        ~left:[ (8, 12, "weedle") ]
        st
        (run st (request [ "weedle" ])) );
    ( "from_living_dex: the living-dex Weedle may go" >:: fun _ ->
      let st = make ~start_box:8 ~party box_eight in
      took ~party:"blastoise, haunter, weedle" ~left:[] st
        (run st (request ~from_living_dex:true [ "weedle" ]));
      assert_that
        (Hashtbl.find_opt st.board (8, 12))
        (equal_to ~printer:opt None) );
    ( "only the living-dex one: none taken" >:: fun _ ->
      let st = make ~start_box:8 ~party box_eight in
      fails "no_withdraw_match" st (run st (request [ "weedle" ]));
      assert_that (party_text st)
        (equal_to ~printer:Fun.id "blastoise, haunter") );
    ( "a box named: walked first" >:: fun _ ->
      let st =
        make ~start_box:3 ~party
          [ (1, 5, "oddish"); (11, 7, "oddish"); (11, 9, "gloom") ]
      in
      took ~party:"blastoise, haunter, oddish"
        ~left:[ (1, 5, "oddish") ]
        st
        (run st (request ~box:11 [ "oddish" ])) );
    ( "empty slots are not visited" >:: fun _ ->
      let st = make ~start_box:8 ~party box_one in
      took ~party:"blastoise, haunter, weedle" ~left:[] st
        (run st (request [ "weedle" ]));
      let visited =
        List.sort_uniq compare
          (List.map snd (List.filter (fun (b, _) -> b = 1) st.read))
      in
      assert_that visited
        (equal_to
           ~printer:(fun l -> String.concat " " (List.map string_of_int l))
           [ 0; 1; 18; 19; 20; 24; 25; 26 ]) );
    ( "two picks, one session, party order as found" >:: fun _ ->
      let st = make ~start_box:8 ~party box_one in
      took ~party:"blastoise, haunter, larvitar, weedle" ~left:[] st
        (run st (request [ "weedle"; "larvitar" ])) );
    ( "holding an item: passed for a pick of nothing held" >:: fun _ ->
      let st = make ~start_box:1 ~party ~items:[ (1, 18) ] box_one in
      took ~party:"blastoise, haunter, larvitar"
        ~left:[ (1, 18, "larvitar") ]
        st
        (run st (request [ "larvitar" ])) );
    ( "no room in the party: nothing grabbed" >:: fun _ ->
      let st =
        make ~start_box:8 ~party:[ "a"; "b"; "c"; "d"; "e"; "f" ] box_one
      in
      fails "party_full" st (run st (request [ "weedle" ])) );
    ( "no Stars wallpaper: box_one_unread, the PC closed" >:: fun _ ->
      let st = make ~stars:false ~start_box:8 ~party box_one in
      fails "box_one_unread" st (run st (request [ "weedle" ])) );
  ]

(* Named slots (pc_withdraw's "from"): the hand goes straight to each slot,
   nothing else in the boxes is read. *)
let boxes_read st =
  List.sort_uniq compare (List.map fst st.read)
  |> List.map string_of_int |> String.concat " "

let mismatch why st result =
  fails "withdraw_slot_mismatch" st result;
  match result with
  | Error (f : Pokemon_engine.Failure.cause) ->
      assert_that f.detail (equal_to ~printer:Fun.id why)
  | Ok _ -> ()

let slot_cases =
  [
    ( "a named slot: Box 6's Metapod taken, no other box read" >:: fun _ ->
      let st =
        make ~start_box:8 ~party
          (box_one @ box_eight @ [ (6, 1, "qwilfish"); (6, 2, "metapod") ])
      in
      took ~party:"blastoise, haunter, metapod"
        ~left:[ (6, 1, "qwilfish"); (8, 10, "metapod"); (1, 25, "metapod") ]
        st
        (run st (request ~slots:[ (6, 2) ] [ "metapod" ]));
      assert_that (boxes_read st) (equal_to ~printer:Fun.id "6");
      assert_that
        (Hashtbl.find_opt st.board (6, 2))
        (equal_to ~printer:opt None) );
    ( "a named slot may be the living-dex slot" >:: fun _ ->
      let st = make ~start_box:1 ~party box_eight in
      took ~party:"blastoise, haunter, weedle" ~left:[] st
        (run st (request ~slots:[ (8, 12) ] [ "weedle" ])) );
    ( "several named slots, one session, in the order named" >:: fun _ ->
      let st =
        make ~start_box:4 ~party
          (box_one @ [ (10, 29, "pikachu"); (6, 2, "metapod") ])
      in
      took ~party:"blastoise, haunter, pikachu, metapod, gloom" ~left:[] st
        (run st
           (request
              ~slots:[ (10, 29); (6, 2); (1, 20) ]
              [ "pikachu"; "metapod"; "gloom" ]));
      assert_that (boxes_read st) (equal_to ~printer:Fun.id "1 6 10") );
    ( "another species on the slot: none taken, the PC closed" >:: fun _ ->
      let st = make ~start_box:8 ~party [ (6, 2, "scyther") ] in
      mismatch "Box 6 pos 2 (from 0): expected metapod, read scyther" st
        (run st (request ~slots:[ (6, 2) ] [ "metapod" ]));
      assert_that
        (Hashtbl.find_opt st.board (6, 2))
        (equal_to ~printer:opt (Some "scyther"));
      assert_that (party_text st)
        (equal_to ~printer:Fun.id "blastoise, haunter") );
    ( "an empty slot: none taken" >:: fun _ ->
      let st = make ~start_box:8 ~party box_eight in
      mismatch "Box 8 pos 11 (from 0): expected weedle, read an empty slot" st
        (run st (request ~slots:[ (8, 11) ] [ "weedle" ])) );
    ( "the second slot wrong: the first stays taken, the PC closed" >:: fun _ ->
      let st = make ~start_box:1 ~party box_one in
      mismatch "Box 1 pos 1 (from 0): expected gloom, read paras" st
        (run st (request ~slots:[ (1, 26); (1, 1) ] [ "weedle"; "gloom" ]));
      assert_that (party_text st)
        (equal_to ~printer:Fun.id "blastoise, haunter, weedle") );
    ( "holding an item: refused for a pick of nothing held" >:: fun _ ->
      let st = make ~start_box:1 ~party ~items:[ (1, 18) ] box_one in
      mismatch
        "Box 1 pos 18 (from 0): the larvitar there may hold an item (holding: \
         anything takes it)"
        st
        (run st (request ~slots:[ (1, 18) ] [ "larvitar" ])) );
    ( "no room in the party: nothing grabbed" >:: fun _ ->
      let st =
        make ~start_box:8 ~party:[ "a"; "b"; "c"; "d"; "e"; "f" ] box_one
      in
      fails "party_full" st (run st (request ~slots:[ (1, 26) ] [ "weedle" ]))
    );
  ]

let () = run_test_tt_main ("box to party" >::: cases @ slot_cases)
