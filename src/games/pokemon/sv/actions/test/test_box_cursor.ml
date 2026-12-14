(* Box_cursor.step's press toward a place, and move over a fake box screen
   whose cursor moves as the Switch's does between the party column and the
   grid, from wherever the game left it. *)

open OUnit2
open Matchers
module C = Sv_actions.Box_cursor

let cell row col : C.place = Cell { row; col }
let party k : C.place = Party k
let button = Option.fold ~none:"none" ~some:Wire.string_of_button

let press name ~at ~target want =
  name >:: fun _ ->
  assert_that (C.step ~at ~target) (equal_to ~printer:button want)

(* The grid's 5 rows by 6 columns beside the party's 6 cards; Right from card
   5 lands on the last row. [moves] false: presses do nothing. *)
let fake_game_steps ?(moves = true) start =
  let at = ref start and presses = ref [] in
  let move (b : Wire.button) (p : C.place) : C.place =
    match (b, p) with
    | Up, Party k -> Party (max 0 (k - 1))
    | Down, Party k -> Party (min 5 (k + 1))
    | Right, Party k -> Cell { row = min k 4; col = 0 }
    | Left, Cell { row; col = 0 } -> Party row
    | Left, Cell c -> Cell { c with col = c.col - 1 }
    | Right, Cell c -> Cell { c with col = min 5 (c.col + 1) }
    | Up, Cell c -> Cell { c with row = max 0 (c.row - 1) }
    | Down, Cell c -> Cell { c with row = min 4 (c.row + 1) }
    | _ -> p
  in
  let press b =
    presses := b :: !presses;
    if moves then at := move b !at
  in
  let steps : C.game_steps = { read_cursor = (fun () -> Some !at); press } in
  (steps, fun () -> List.rev !presses)

let buttons bs = String.concat " " (List.map Wire.string_of_button bs)

let moves name ~from ~target want =
  name >:: fun _ ->
  let steps, presses = fake_game_steps from in
  assert_that (C.move steps target) (equal_to (Ok ()));
  assert_that (presses ()) (equal_to ~printer:buttons want)

let stuck _ =
  let steps, presses = fake_game_steps ~moves:false (cell 2 3) in
  assert_that
    (C.move steps (party 0))
    (equal_to
       (Error "the box screen's cursor is not on party 0 after 30 presses."));
  assert_that (List.length (presses ())) (equal_to ~printer:string_of_int 30)

let unread _ =
  let steps : C.game_steps =
    { read_cursor = (fun () -> None); press = ignore }
  in
  assert_that
    (C.move steps (party 0))
    (equal_to (Error "the box screen's cursor is not read."))

let () =
  run_test_tt_main
    ("SV box screen's cursor"
    >::: [
           press "at the target" ~at:(cell 1 1) ~target:(cell 1 1) None;
           press "party up" ~at:(party 3) ~target:(party 1) (Some Up);
           press "party to its row's slot" ~at:(party 2) ~target:(cell 2 4)
             (Some Right);
           press "party into the grid at once" ~at:(party 5) ~target:(cell 0 0)
             (Some Right);
           press "slot to its row's card" ~at:(cell 3 0) ~target:(party 3)
             (Some Left);
           press "last row to card 5 goes left" ~at:(cell 4 2) ~target:(party 5)
             (Some Left);
           press "across first" ~at:(cell 0 5) ~target:(cell 3 0) (Some Left);
           press "then down" ~at:(cell 0 0) ~target:(cell 3 0) (Some Down);
           moves "slot to the lead" ~from:(cell 3 4) ~target:(party 0)
             [ Up; Up; Up; Left; Left; Left; Left; Left ];
           moves "slot to card 5" ~from:(cell 1 1) ~target:(party 5)
             [ Down; Down; Down; Left; Left; Down ];
           moves "card to a slot: along the row below, then up" ~from:(party 1)
             ~target:(cell 0 4)
             [ Right; Right; Right; Right; Right; Up ];
           moves "card 1 to slot 0,1 passes not over slot 0,0" ~from:(party 1)
             ~target:(cell 0 1) [ Right; Right; Up ];
           "a cursor that does not move" >:: stuck;
           "no cursor read" >:: unread;
         ])
