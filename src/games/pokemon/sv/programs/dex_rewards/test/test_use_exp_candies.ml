(* Sv_dex_rewards.Use_exp_candies through a simulated main menu and Bag:
   [fake_game_steps] reads the screen of a small model of the game, which moves
   on the buttons pressed (Fake_console) as the console did on 2026-12-05. X
   opens the menu on the row it was left on (Right from the party card goes to
   row 2 here), Up moves up a row, A on the Bag row opens the Bag on Medicines,
   Left and Right change pocket, A on the top item opens its submenu, A on Use
   the party column, Down moves its cursor, A on a member the quantity box, A
   there plays the use's [script], B steps back out. The top items are [items],
   candies first. A script's messages print over [slow] reads; its quiet steps
   show no message for some reads, with the Bag or (an evolution) without it.
   An A anywhere else is recorded as blind, and one on an item other than a
   candy as used. *)

open OUnit2
open Matchers
module U = Sv_dex_rewards.Use_exp_candies
module Bag = Sv_readers.Bag_screen

type step = Message of { bag : bool } | Quiet of { bag : bool; reads : int }

type place =
  | Overworld
  | Menu of int  (** -1: the party card *)
  | List
  | Submenu
  | Party of int
  | Quantity
  | Playing of { steps : step list; printing : int }
  | Stray

type game = {
  mutable items : string list;
  script : step list;
  slow : int;
  mutable place : place;
  mutable menu_row : int;
  mutable pocket : int;
  mutable used_on : int list;
  mutable blind_a : int;
  mutable other_items_used : string list;
  stray_after_use : bool;
}

let top_candy g = match g.items with "candy" :: _ -> true | _ -> false

let bag_at g : Bag.t =
  {
    Bag.closed with
    pocket = Some g.pocket;
    row = Some 0;
    top_candy = top_candy g;
  }

let dimmed g = { (bag_at g) with row = None }

let finish_use g =
  g.items <- List.tl g.items;
  g.place <- (if g.stray_after_use then Stray else List)

let rec playing g ~steps ~printing : U.screen =
  match steps with
  | [] ->
      finish_use g;
      screen g
  | Message { bag } :: _ ->
      if printing > 0 then g.place <- Playing { steps; printing = printing - 1 };
      {
        U.nothing with
        dialog = (if printing > 0 then Printing else Finished);
        bag = (if bag then dimmed g else Bag.closed);
      }
  | Quiet { bag; reads } :: rest ->
      g.place <-
        Playing
          {
            steps =
              (if reads <= 1 then rest
               else Quiet { bag; reads = reads - 1 } :: rest);
            printing = g.slow;
          };
      {
        U.nothing with
        bag = (if bag then dimmed g else Bag.closed);
        overworld = not bag;
      }

and screen g : U.screen =
  match g.place with
  | Overworld -> { U.nothing with overworld = true }
  | Menu -1 -> { U.nothing with menu = Some (Sv_readers.Menu_rows.Party 0) }
  | Menu r -> { U.nothing with menu = Some (Row r) }
  | List -> { U.nothing with bag = bag_at g }
  | Submenu ->
      { U.nothing with bag = { (bag_at g) with submenu_on_use = true } }
  | Party c ->
      {
        U.nothing with
        dialog = Printing;
        bag = { (dimmed g) with party_cursor = Some c };
      }
  | Quantity -> { U.nothing with bag = { (dimmed g) with quantity_box = true } }
  | Playing { steps; printing } -> playing g ~steps ~printing
  | Stray -> U.nothing

let press_playing g ~steps (b : Wire.button) =
  match (steps, b) with
  | Message _ :: rest, Wire.A ->
      g.place <- Playing { steps = rest; printing = g.slow }
  | _, A -> g.blind_a <- g.blind_a + 1
  | _ -> ()

let press_bag g (b : Wire.button) =
  match (g.place, b) with
  | List, A -> (
      match g.items with
      | "candy" :: _ -> g.place <- Submenu
      | item :: _ -> g.other_items_used <- item :: g.other_items_used
      | [] -> g.blind_a <- g.blind_a + 1)
  | List, Right -> g.pocket <- min 9 (g.pocket + 1)
  | List, Left -> g.pocket <- max 0 (g.pocket - 1)
  | List, B -> g.place <- Menu g.menu_row
  | Submenu, A -> g.place <- Party 1
  | Party c, Down -> g.place <- Party (min 6 (c + 1))
  | Party c, A ->
      g.used_on <- c :: g.used_on;
      g.place <- Quantity
  | Quantity, A -> g.place <- Playing { steps = g.script; printing = g.slow }
  | Playing { steps; _ }, _ -> press_playing g ~steps b
  | _, A -> g.blind_a <- g.blind_a + 1
  | _ -> ()

let press g (b : Wire.button) =
  match (g.place, b) with
  | Overworld, X -> g.place <- Menu g.menu_row
  | Menu -1, Right ->
      g.menu_row <- 2;
      g.place <- Menu 2
  | Menu r, Up when r > 0 ->
      g.menu_row <- r - 1;
      g.place <- Menu (r - 1)
  | Menu 0, A -> g.place <- List
  | Menu _, B -> g.place <- Overworld
  | (Overworld | Menu _), A -> g.blind_a <- g.blind_a + 1
  | (Overworld | Menu _), _ -> ()
  | _ -> press_bag g b

let game ?(slow = 0) ?(menu_row = -1) ?(stray_after_use = false) ~script items =
  {
    items;
    script;
    slow;
    place = Overworld;
    menu_row;
    pocket = 0;
    used_on = [];
    blind_a = 0;
    other_items_used = [];
    stray_after_use;
  }

let fake_game_steps g =
  let console = Fake_console.make () in
  let steps : U.game_steps =
    {
      read_screen = (fun () -> screen g);
      submit = Fake_console.submit console ~on_press:(press g);
      now = Fake_console.now console;
      log = ignore;
    }
  in
  (steps, console)

let level_up = [ Message { bag = true } ]

let evolution =
  [
    Message { bag = true };
    Quiet { bag = false; reads = 3 };
    Message { bag = false };
    Quiet { bag = false; reads = 8 };
    Message { bag = false };
    Message { bag = false };
    Quiet { bag = false; reads = 4 };
  ]

let evolutions = function
  | Ok outcomes ->
      Ok
        (List.map
           (fun (o : Pokemon_battle.Level_up.outcome) ->
             Pokemon_battle.Level_up.evolution_name o.evolution)
           outcomes)
  | Error (e : Engine_run.Failure.cause) -> Error e.code

let show_evolutions = [%show: (string list, string) result]
let run g = U.run (fst (fake_game_steps g))

let uses_every_candy _ =
  let g = game ~script:level_up [ "candy"; "candy"; "pp-up" ] in
  assert_that
    (evolutions (run g ~slot:1))
    (equal_to ~printer:show_evolutions (Ok [ "none"; "none" ]))

let lets_an_evolution_run _ =
  let g = game ~slow:3 ~script:evolution [ "candy"; "pp-up" ] in
  assert_that
    (evolutions (run g ~slot:1))
    (equal_to ~printer:show_evolutions (Ok [ "evolved" ]))

let evolution_gets_no_b _ =
  let g = game ~slow:3 ~script:evolution [ "candy"; "pp-up" ] in
  let steps, console = fake_game_steps g in
  ignore (U.run steps ~slot:1 : _ result);
  (* Two Bs leave the Bag and the menu; any other would be the scene's. *)
  assert_that
    (List.length (List.filter (( = ) Wire.B) (Fake_console.pressed console)))
    (equal_to ~printer:string_of_int 2)

let evolution_gets_no_blind_a _ =
  let g = game ~slow:3 ~script:evolution [ "candy"; "pp-up" ] in
  ignore (run g ~slot:1 : _ result);
  assert_that g.blind_a (equal_to ~printer:string_of_int 0)

let no_candies _ =
  let g = game ~script:level_up [ "pp-up"; "moon-stone" ] in
  assert_that
    (evolutions (run g ~slot:1))
    (equal_to ~printer:show_evolutions (Ok []))

let no_candies_uses_nothing _ =
  let g = game ~script:level_up [ "pp-up"; "moon-stone" ] in
  ignore (run g ~slot:1 : _ result);
  assert_that g.other_items_used (equal_to ~printer:[%show: string list] [])

let candies_go_to_the_slot _ =
  let g = game ~script:level_up [ "candy"; "candy" ] in
  ignore (run g ~slot:3 : _ result);
  assert_that g.used_on (equal_to ~printer:[%show: int list] [ 3; 3 ])

let ends_on_the_overworld _ =
  let g = game ~menu_row:4 ~script:level_up [ "candy" ] in
  ignore (run g ~slot:1 : _ result);
  assert_that (g.place = Overworld) (equal_to ~printer:string_of_bool true)

let stray_screen_fails _ =
  let g = game ~stray_after_use:true ~script:level_up [ "candy"; "candy" ] in
  assert_that
    (evolutions (run g ~slot:1))
    (equal_to ~printer:show_evolutions (Error "exp_candies_failed"))

let stray_screen_gets_no_a _ =
  let g = game ~stray_after_use:true ~script:level_up [ "candy"; "candy" ] in
  ignore (run g ~slot:1 : _ result);
  assert_that g.blind_a (equal_to ~printer:string_of_int 0)

let () =
  run_test_tt_main
    ("SV Exp. Candies"
    >::: [
           "uses every candy, stops at a PP Up" >:: uses_every_candy;
           "lets an evolution run" >:: lets_an_evolution_run;
           "an evolution gets no B" >:: evolution_gets_no_b;
           "an evolution gets no blind A" >:: evolution_gets_no_blind_a;
           "no candies: no use" >:: no_candies;
           "no candies: no other item used" >:: no_candies_uses_nothing;
           "the candies go to the slot asked" >:: candies_go_to_the_slot;
           "from a remembered row, back to the overworld"
           >:: ends_on_the_overworld;
           "a stray screen fails the uses" >:: stray_screen_fails;
           "a stray screen gets no A" >:: stray_screen_gets_no_a;
         ])
