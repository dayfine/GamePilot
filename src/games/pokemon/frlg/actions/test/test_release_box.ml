(* Release_box: fake_game_steps over MOVE POKéMON's box screen, its Pokémon
   menu, the summary and the release's messages, as pret's Task_ReleaseMon
   shows them. *)

open OUnit2
open Matchers
open Frlg_actions
module C = Release_check

type mon = {
  species : string option;  (** [None]: PKMN DATA does not read. *)
  shiny : bool;
  item : bool;
  nickname : bool;
  needed : bool;  (** The game keeps it: the last one that knows Surf. *)
}

type screen =
  | Box
  | Menu of int  (** The cursor's row, from 0 (MOVE). *)
  | Summary
  | Ask of C.answer
  | Said of C.message
  | Came_back

type fake = {
  mutable screen : screen;
  mutable hand : Box_hand.spot;
  mutable cur_box : int;
  mutable closed : bool;
  mutable confirmed : C.answer list;  (** Where A was pressed on YES/NO. *)
  mutable presses : int;
  drops : screen -> Wire.button -> int -> bool;
      (** Whether the game misses this press, given how many came before. *)
  menu : string list;  (** The labels from row 0. *)
  board : (int * int, mon) Hashtbl.t;
}

let plain species =
  {
    species = Some species;
    shiny = false;
    item = false;
    nickname = false;
    needed = false;
  }

let wooper = plain "wooper"
let menu_rows = [ "MOVE"; "SUMMARY"; "WITHDRAW"; "MARK"; "RELEASE"; "CANCEL" ]
let slots = List.init 30 Fun.id
let full_box = List.map (fun pos -> (4, pos, wooper)) slots

(* [full_box] with [mon] at position [pos]. *)
let full_but pos mon =
  List.map (fun (b, p, m) -> (b, p, if p = pos then mon else m)) full_box

let make ?(drops = fun _ _ _ -> false) ?(menu = menu_rows) boxed =
  let board = Hashtbl.create 32 in
  List.iter (fun (b, p, mon) -> Hashtbl.replace board (b, p) mon) boxed;
  {
    screen = Box;
    hand = Slot 0;
    cur_box = 6;
    closed = false;
    confirmed = [];
    presses = 0;
    drops;
    menu;
    board;
  }

let under st =
  match st.hand with
  | Slot p -> Hashtbl.find_opt st.board (st.cur_box, p)
  | Title | Button _ -> None

(* PKMN DATA: blank from the release until the game gives the Pokémon back. *)
let shown st =
  match st.screen with Said (Released | Bye_bye) -> None | _ -> under st

let move st (b : Wire.button) =
  match (st.hand, b) with
  | Title, (Left | Right) ->
      let d = if b = Left then -1 else 1 in
      st.cur_box <- ((st.cur_box - 1 + d + 14) mod 14) + 1
  | hand, b -> Option.iter (fun s -> st.hand <- s) (Box_hand.step hand b)

let let_go st =
  match (st.hand, under st) with
  | Slot _, Some { needed = true; _ } -> st.screen <- Came_back
  | Slot p, _ ->
      Hashtbl.remove st.board (st.cur_box, p);
      st.screen <- Said Bye_bye
  | (Title | Button _), _ -> ()

let pick st row =
  match List.nth st.menu row with
  | "SUMMARY" -> st.screen <- Summary
  | "RELEASE" -> st.screen <- Ask No
  | _ -> st.screen <- Box

let press_a st =
  match st.screen with
  | Box -> if under st <> None then st.screen <- Menu 0
  | Menu row -> pick st row
  | Ask answer ->
      st.confirmed <- answer :: st.confirmed;
      st.screen <- (if answer = Yes then Said Released else Box)
  | Said Released -> let_go st
  | Said _ | Came_back -> st.screen <- Box
  | Summary -> ()

let act st (b : Wire.button) =
  match (st.screen, b) with
  | Box, B -> ()
  | Box, (Up | Down | Left | Right | Start) -> move st b
  | Menu row, Down -> st.screen <- Menu ((row + 1) mod List.length st.menu)
  | Ask _, Up -> st.screen <- Ask Yes
  | Ask _, Down -> st.screen <- Ask No
  | (Menu _ | Summary | Ask _), B -> st.screen <- Box
  | _, A -> press_a st
  | _ -> ()

let press st b =
  let dropped = st.drops st.screen b st.presses in
  st.presses <- st.presses + 1;
  if not dropped then act st b

let read_message st species : C.message option =
  let named = Option.bind (under st) (fun m -> m.species) = Some species in
  match (st.screen, under st) with
  | Menu _, Some { nickname = false; _ } when named -> Some Selected
  | Ask _, _ -> Some Question
  | Said m, _ -> Some m
  | _ -> None

let read_grid st () =
  match (st.hand, st.screen) with
  | Title, Box ->
      Some (List.map (fun p -> Hashtbl.mem st.board (st.cur_box, p)) slots)
  | _ -> None

let box_steps st : Box_to_party.game_steps =
  {
    move =
      {
        open_move_pokemon = (fun () -> st.hand <- Slot 0);
        press = press st;
        is_stars = (fun () -> st.hand = Title && st.cur_box = 1);
        title_box = (fun () -> None);
        wait_again = ignore;
        read_species =
          (fun () ->
            if st.screen = Summary then None
            else Option.bind (shown st) (fun m -> m.species));
        read_menu_row0 =
          (fun () ->
            match st.screen with Menu _ -> List.nth_opt st.menu 0 | _ -> None);
        close = (fun () -> st.closed <- st.screen <> Summary);
      };
    read_grid = read_grid st;
    holds_item = (fun () -> Option.map (fun m -> m.item) (shown st));
  }

let fake_game_steps st : C.game_steps =
  {
    box = box_steps st;
    panel_occupied = (fun () -> Some (shown st <> None));
    title_boxes = (fun () -> if st.hand = Title then [ st.cur_box ] else []);
    menu_label =
      (fun () ->
        match st.screen with
        | Menu row when row > 0 -> List.nth_opt st.menu row
        | _ -> None);
    read_message = read_message st;
    read_answer =
      (fun () -> match st.screen with Ask answer -> Some answer | _ -> None);
    read_summary =
      (fun () ->
        match (st.screen, under st) with
        | Summary, Some m -> Some { species = m.species; shiny = m.shiny }
        | _ -> None);
    wait = ignore;
  }

type outcome = {
  stopped : string option;  (** The failure's code. *)
  released : int;  (** Pokémon gone from every box. *)
  only_yes : bool;  (** A was never pressed with the cursor on NO. *)
  closed : bool;  (** The PC closed. *)
}
[@@deriving show]

let run ?steps ?(box = 4) st =
  let steps = Option.value steps ~default:(fake_game_steps st) in
  let before = Hashtbl.length st.board in
  let result =
    Release_box.run ~log:ignore steps
      { box; throwaway = [ "wooper"; "psyduck" ] }
  in
  {
    stopped =
      (match result with
      | Ok () -> None
      | Error (c : Pokemon_engine.Failure.cause) -> Some c.code);
    released = before - Hashtbl.length st.board;
    only_yes = List.for_all (( = ) C.Yes) st.confirmed;
    closed = st.closed;
  }

let is_outcome expected = equal_to ~printer:show_outcome expected

let emptied released =
  is_outcome { stopped = None; released; only_yes = true; closed = true }

let stops ?(released = 0) code =
  is_outcome { stopped = Some code; released; only_yes = true; closed = true }

let stops_on code mon = assert_that (run (make (full_but 29 mon))) (stops code)

let emptied_tests =
  [
    ( "a full box emptied, the other boxes left" >:: fun _ ->
      let others = [ (1, 0, wooper); (5, 3, plain "lugia") ] in
      let st = make (full_but 7 (plain "psyduck") @ others) in
      assert_that (run st) (emptied 30);
      assert_that (Hashtbl.length st.board) (equal_to 2) );
    ( "a box partly full" >:: fun _ ->
      let st = make [ (2, 4, wooper); (2, 17, wooper); (4, 0, wooper) ] in
      assert_that (run ~box:2 st) (emptied 2) );
    ( "a box empty already: no Pokemon menu opened" >:: fun _ ->
      assert_that (run (make [ (5, 0, wooper) ])) (emptied 0) );
  ]

let refused_tests =
  [
    ("an egg" >:: fun _ -> stops_on "release_egg" (plain Party_species.egg));
    ( "a shiny" >:: fun _ ->
      stops_on "release_shiny" { wooper with shiny = true } );
    ( "a held item" >:: fun _ ->
      stops_on "release_holds_item" { wooper with item = true } );
    ( "an unread species" >:: fun _ ->
      stops_on "release_unread" { wooper with species = None } );
    ( "a species not listed" >:: fun _ ->
      stops_on "release_not_listed" (plain "quagsire") );
    ( "a nickname" >:: fun _ ->
      stops_on "release_nicknamed" { wooper with nickname = true } );
    ( "a held-item line that does not read" >:: fun _ ->
      let st = make full_box in
      let steps = fake_game_steps st in
      let box = { steps.box with holds_item = (fun () -> None) } in
      assert_that (run ~steps:{ steps with box } st) (stops "release_unread") );
    ( "a summary of another species" >:: fun _ ->
      let st = make full_box in
      let read_summary () =
        if st.screen = Summary then
          Some { C.species = Some "ditto"; shiny = false }
        else None
      in
      assert_that
        (run ~steps:{ (fake_game_steps st) with read_summary } st)
        (stops "release_unread") );
    ( "slots that do not read" >:: fun _ ->
      let st = make full_box in
      let steps = fake_game_steps st in
      let box = { steps.box with read_grid = (fun () -> None) } in
      assert_that (run ~steps:{ steps with box } st) (stops "release_unread") );
    ( "a title that is not the box's" >:: fun _ ->
      let st = make full_box in
      assert_that
        (run
           ~steps:{ (fake_game_steps st) with title_boxes = (fun () -> [ 5 ]) }
           st)
        (stops "release_wrong_box") );
  ]

let release_tests =
  [
    ( "a cursor that stays on NO is never confirmed" >:: fun _ ->
      let drops screen b _ = screen = Ask No && b = Wire.Up in
      assert_that (run (make ~drops full_box)) (stops "release_question_unread")
    );
    ( "a menu with no RELEASE" >:: fun _ ->
      let menu = [ "MOVE"; "SUMMARY"; "WITHDRAW"; "MARK"; "CANCEL" ] in
      assert_that (run (make ~menu full_box)) (stops "release_menu_unread") );
    ( "every third press off the box screen dropped" >:: fun _ ->
      let drops screen b n = (screen <> Box || b = Wire.A) && n mod 3 = 0 in
      assert_that (run (make ~drops full_box)) (emptied 30) );
    ( "a hand press dropped: found again from the title" >:: fun _ ->
      let dropped = ref false in
      let drops screen b _ =
        let drop = screen = Box && b = Wire.Down && not !dropped in
        dropped := !dropped || drop;
        drop
      in
      assert_that
        (run (make ~drops [ (4, 2, wooper); (4, 20, wooper) ]))
        (emptied 2) );
    ( "a Pokemon the game keeps: the ones before it are gone" >:: fun _ ->
      let st = make (full_but 29 { wooper with needed = true }) in
      let got = run st in
      assert_that got.stopped
        (equal_to ~printer:[%show: string option] (Some "release_came_back"));
      assert_that (Hashtbl.mem st.board (4, 29)) (equal_to true) );
  ]

let box_full box = List.map (fun pos -> (box, pos, wooper)) slots

let held st box =
  Hashtbl.fold (fun (b, _) _ n -> if b = box then n + 1 else n) st.board 0

(* The first press on the box screen that [is_it] is missed. *)
let first_missed is_it =
  let missed = ref false in
  fun screen b _ ->
    let miss = screen = Box && (not !missed) && is_it b in
    missed := !missed || miss;
    miss

type two_boxes = { named : int; other : int; passed : bool } [@@deriving show]

(* What Box 4, the one named, and Box 2 hold after a run. *)
let left_after st =
  let got = run st in
  { named = held st 4; other = held st 2; passed = got.stopped = None }

let neighbours = [ 2; 3; 5; 6 ]

(* The runs from [n] on, each missing its own press, that lose a Pokémon of a
   box beside or pass with Box 4 not empty; until one makes fewer presses. *)
let rec bad_misses n =
  let boxed = List.concat_map box_full (4 :: neighbours) in
  let st = make ~drops:(fun _ _ k -> k = n) boxed in
  let passed = (run st).stopped = None in
  let kept = List.for_all (fun box -> held st box = List.length slots) in
  let good = kept neighbours && ((not passed) || held st 4 = 0) in
  if st.presses <= n then []
  else if good then bad_misses (n + 1)
  else n :: bad_misses (n + 1)

(* The hand after [presses], those [missed] has a bit for not made. *)
let walked ~missed ~hand presses =
  let st = { (make []) with hand; cur_box = 4 } in
  List.iteri (fun i b -> if missed land (1 lsl i) = 0 then move st b) presses;
  st

let on_slot st = match st.hand with Slot _ -> true | Title | Button _ -> false

let title_to pos =
  match Box_hand.path ~from:Title ~to_:(Slot pos) () with
  | Ok presses -> presses
  | Error e -> assert_failure e

let other_box_tests =
  [
    ( "a DOWN missed on the title: the box LEFT turns to keeps its own"
    >:: fun _ ->
      let drops = first_missed (( = ) Wire.Down) in
      assert_that
        (left_after (make ~drops [ (4, 0, wooper); (2, 0, wooper) ]))
        (equal_to ~printer:show_two_boxes
           { named = 1; other = 1; passed = false }) );
    ( "any one press missed: the boxes beside keep all, a pass empties its own"
    >:: fun _ ->
      assert_that (bad_misses 0) (equal_to ~printer:[%show: int list] []) );
    ( "from the title, whatever presses are missed, a box turned leaves the \
       hand off its slots"
    >:: fun _ ->
      let turned_onto_a_slot hand pos =
        let presses = title_to pos in
        List.exists
          (fun missed ->
            let st = walked ~missed ~hand presses in
            st.cur_box <> 4 && on_slot st)
          (List.init (1 lsl List.length presses) Fun.id)
      in
      let starts =
        Box_hand.[ Title; Button 0; Button 1 ]
        @ List.map (fun p -> Box_hand.Slot p) slots
      in
      List.iter
        (fun hand ->
          assert_that
            (List.filter (turned_onto_a_slot hand) slots)
            (equal_to ~printer:[%show: int list] []))
        starts );
    ( "a shiny the first look missed: kept by the look before its release"
    >:: fun _ ->
      let drops = first_missed (( = ) Wire.Right) in
      let shiny = { wooper with shiny = true } in
      let st = make ~drops [ (4, 2, wooper); (4, 3, shiny); (4, 4, wooper) ] in
      let got = run st in
      assert_that got.stopped
        (equal_to ~printer:[%show: string option] (Some "release_shiny"));
      assert_that (Hashtbl.mem st.board (4, 3)) (equal_to true) );
  ]

let decode ?box args =
  let declared : Run_options.declared =
    { key = "box"; value = Int_range (1, 14); presence = Optional; doc = "box" }
  in
  let given = Option.to_list (Option.map (fun b -> ("box", b)) box) in
  match
    (Run_options.check [ declared ] given, Yojson.Safe.from_string args)
  with
  | Ok options, `Assoc args ->
      Result.map
        (fun (a : Release_box_args.t) -> (a.box, a.throwaway))
        (Release_box_args.decode ~options args)
  | _ -> assert_failure "the test's own options or args"

let named = {|{"throwaway": ["wooper"]}|}

let reads box =
  is_ok_and_holds
    (equal_to ~printer:[%show: int * string list] (box, [ "wooper" ]))

let args_tests =
  [
    ( "Box 4 unless the run names 1, 2 or 4" >:: fun _ ->
      assert_that (decode named) (reads 4);
      List.iter
        (fun box ->
          assert_that (decode ~box:(string_of_int box) named) (reads box))
        [ 1; 2; 4 ] );
    ( "every other box refused" >:: fun _ ->
      List.iter
        (fun box ->
          assert_that (decode ~box:(string_of_int box) named) is_error)
        [ 3; 5; 6; 7; 8; 9; 10; 11; 12; 13; 14 ] );
    ( "no throwaway species refused" >:: fun _ ->
      assert_that (decode "{}") is_error;
      assert_that (decode {|{"throwaway": []}|}) is_error );
  ]

let () =
  run_test_tt_main
    ("release_box"
    >::: [
           "emptied" >::: emptied_tests;
           "refused, nothing released" >::: refused_tests;
           "release" >::: release_tests;
           "another box" >::: other_box_tests;
           "args" >::: args_tests;
         ])
