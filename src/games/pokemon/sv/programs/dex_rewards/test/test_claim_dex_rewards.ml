(* Sv_dex_rewards.Claim_dex_rewards through a simulated Pokédex: [fake_game_steps]
   reads the screen of a small model of the game (the overworld, the home, a
   book per entry of [books], each book's rewards panel and its messages), which
   moves on the buttons pressed (Fake_console) as the console did on 2026-12-05:
   Minus opens the home, A the first book, X the panel, A takes a finished
   message, B goes back to the book and from the book to the overworld, R to the
   next book and round to the first. A message prints over [slow] reads before
   its arrow shows (Violet's Slow text). An A on any screen but a finished
   message is recorded as blind. *)

open OUnit2
open Matchers
module C = Sv_dex_rewards.Claim_dex_rewards
module Dex = Sv_readers.Pokedex_screen

type book = { caught : int; title : float; rewards : int }

type place =
  | Overworld
  | Home
  | Book of int
  | Panel of { book : int; left : int; printing : int; delay : int }
  | Stray  (** a screen none of the readers know *)

type game = {
  books : book array;
  slow : int;
  mutable place : place;
  mutable blind_a : int;
  stray_after : int option;  (** messages taken before a stray screen *)
  mutable taken : int;
}

let counts (b : book) : Dex.counts =
  { caught = Some b.caught; battled = Some (b.caught + 4) }

let screen g : C.screen =
  let book i = g.books.(i) in
  match g.place with
  | Overworld -> { C.nothing with overworld = true }
  | Home ->
      {
        C.nothing with
        dex = Home { counts = counts (book 0); books = Array.length g.books };
      }
  | Stray -> C.nothing
  | Book i ->
      let b = book i in
      {
        C.nothing with
        dex =
          Book
            {
              counts = counts b;
              title_ink = b.title;
              rewards_waiting = b.rewards > 0;
            };
      }
  | Panel ({ left; printing; delay; _ } as p) ->
      let dialog : Sv_readers.Dialog_box.t =
        if delay > 0 || left = 0 then No_dialog
        else if printing > 0 then Printing
        else Finished
      in
      if delay > 0 then g.place <- Panel { p with delay = delay - 1 }
      else if left > 0 && printing > 0 then
        g.place <- Panel { p with printing = printing - 1 };
      { C.nothing with dex = Rewards { rewards_waiting = left > 0 }; dialog }

let press g (b : Wire.button) =
  match (g.place, b) with
  | Overworld, Minus -> g.place <- Home
  | Home, A -> g.place <- Book 0
  | Book i, X when g.books.(i).rewards > 0 ->
      g.place <-
        Panel
          { book = i; left = g.books.(i).rewards; printing = g.slow; delay = 2 }
  | Book i, R -> g.place <- Book ((i + 1) mod Array.length g.books)
  | Book _, B -> g.place <- Overworld
  | Panel ({ left; printing = 0; delay = 0; book } as p), A when left > 0 ->
      g.taken <- g.taken + 1;
      if left = 1 then g.books.(book) <- { (g.books.(book)) with rewards = 0 };
      g.place <-
        (if g.stray_after = Some g.taken then Stray
         else Panel { p with left = left - 1; printing = g.slow })
  | Panel { book; _ }, B -> g.place <- Book book
  | _, A -> g.blind_a <- g.blind_a + 1
  | _ -> ()

let game ?(slow = 0) ?stray_after books =
  {
    books = Array.of_list books;
    slow;
    place = Overworld;
    blind_a = 0;
    stray_after;
    taken = 0;
  }

let fake_game_steps ?(log = ignore) g =
  let console = Fake_console.make () in
  let steps : C.game_steps =
    {
      read_screen = (fun () -> screen g);
      submit = Fake_console.submit console ~on_press:(press g);
      now = Fake_console.now console;
      keep_frame = ignore;
      log;
    }
  in
  (steps, console)

let paldea = { caught = 238; title = 0.112; rewards = 3 }
let kitakami = { caught = 125; title = 0.078; rewards = 0 }
let blueberry = { caught = 40; title = 0.150; rewards = 2 }

let messages = function
  | Ok claims -> Ok (List.map (fun (c : C.book_claim) -> c.messages) claims)
  | Error (e : Engine_run.Failure.cause) -> Error e.code

let show_messages = [%show: (int list, string) result]

let claims_every_book _ =
  let g = game [ paldea; kitakami; blueberry ] in
  let steps, _ = fake_game_steps g in
  assert_that
    (messages (C.run steps))
    (equal_to ~printer:show_messages (Ok [ 3; 0; 2 ]))

(* The home's shelf as logged, and the book count R went round. *)
let logged_shelf books =
  let lines = ref [] in
  let steps, _ =
    fake_game_steps ~log:(fun l -> lines := l :: !lines) (game books)
  in
  ignore (C.run steps : (C.book_claim list, Engine_run.Failure.cause) result);
  List.filter
    (fun l -> String.starts_with ~prefix:"Pokédex" l)
    (List.rev !lines)

let logs_the_shelf _ =
  assert_that
    (logged_shelf [ paldea; kitakami; blueberry ])
    (equal_to ~printer:[%show: string list]
       [
         "Pokédex: 238 caught, 242 battled, 3 books on the shelf.";
         "Pokédex rewards: 3 book(s), 5 reward message(s).";
       ])

let slow_text_gets_one_a_per_message _ =
  let g = game ~slow:6 [ paldea; kitakami ] in
  let steps, console = fake_game_steps g in
  ignore (C.run steps : (C.book_claim list, Engine_run.Failure.cause) result);
  assert_that
    (List.length (List.filter (( = ) Wire.A) (Fake_console.pressed console)))
    (equal_to ~printer:string_of_int (1 + 3))

let slow_text_presses_no_blind_a _ =
  let g = game ~slow:6 [ paldea; kitakami ] in
  let steps, _ = fake_game_steps g in
  ignore (C.run steps : (C.book_claim list, Engine_run.Failure.cause) result);
  assert_that g.blind_a (equal_to ~printer:string_of_int 0)

let book_with_no_rewards_gets_no_x _ =
  let g = game [ kitakami ] in
  let steps, console = fake_game_steps g in
  ignore (C.run steps : (C.book_claim list, Engine_run.Failure.cause) result);
  assert_that
    (Fake_console.pressed console)
    (equal_to ~printer:Fake_console.show_buttons [ Minus; A; R; B ])

let ends_on_the_overworld _ =
  let g = game [ paldea; kitakami ] in
  let steps, _ = fake_game_steps g in
  ignore (C.run steps : (C.book_claim list, Engine_run.Failure.cause) result);
  assert_that (g.place = Overworld) (equal_to ~printer:string_of_bool true)

let stray_screen_fails _ =
  let g = game ~stray_after:1 [ paldea ] in
  let steps, _ = fake_game_steps g in
  assert_that
    (messages (C.run steps))
    (equal_to ~printer:show_messages (Error "dex_rewards_failed"))

let stray_screen_gets_no_a _ =
  let g = game ~stray_after:1 [ paldea ] in
  let steps, _ = fake_game_steps g in
  ignore (C.run steps : (C.book_claim list, Engine_run.Failure.cause) result);
  assert_that g.blind_a (equal_to ~printer:string_of_int 0)

let () =
  run_test_tt_main
    ("SV Pokédex rewards claim"
    >::: [
           "claims every book once round" >:: claims_every_book;
           "logs the shelf's books" >:: logs_the_shelf;
           "slow text: one A per message" >:: slow_text_gets_one_a_per_message;
           "slow text: no A on a printing message"
           >:: slow_text_presses_no_blind_a;
           "a book with no rewards gets no X" >:: book_with_no_rewards_gets_no_x;
           "ends on the overworld" >:: ends_on_the_overworld;
           "a stray screen fails the claim" >:: stray_screen_fails;
           "a stray screen gets no A" >:: stray_screen_gets_no_a;
         ])
