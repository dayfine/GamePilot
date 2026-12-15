(* Sv_actions.Pick_place_in_academy.pick: with the list shown, A once the place reads
   highlighted on two reads, Down until then; a failure when the list never
   shows or the place is not reached within max_presses Downs.

   Fakes: [fake_game_steps] is a list whose highlighted row starts at 0 and
   moves one row on each Down ([moves_per_down] rows for a cursor that
   overshoots); the place is on [place_row]. It records the presses. *)

open OUnit2
open Matchers
module P = Sv_actions.Pick_place_in_academy

let fake_game_steps ?(shown = true) ?(moves_per_down = 1) ~place_row () =
  let row = ref 0 and presses = ref [] in
  let record b = presses := b :: !presses in
  let steps : P.game_steps =
    {
      wait_list_shown = (fun ~timeout_ms:_ -> shown);
      read_described = (fun () -> shown && !row = place_row);
      press_down =
        (fun () ->
          record Wire.Down;
          row := !row + moves_per_down);
      press_a = (fun () -> record Wire.A);
      wait = ignore;
    }
  in
  (steps, fun () -> List.rev !presses)

let buttons bs = String.concat " " (List.map Wire.string_of_button bs)
let downs n = List.init n (fun _ -> Wire.Down)

let picks name ~place_row want =
  name >:: fun _ ->
  let steps, presses = fake_game_steps ~place_row () in
  assert_that
    (P.pick steps ~place:"schoolyard" ~max_presses:15)
    (equal_to (Ok ()));
  assert_that (presses ()) (equal_to ~printer:buttons want)

let fails name ?shown ?moves_per_down ~place_row ~max_presses message presses_ =
  name >:: fun _ ->
  let steps, presses = fake_game_steps ?shown ?moves_per_down ~place_row () in
  assert_that
    (P.pick steps ~place:"schoolyard" ~max_presses)
    (equal_to (Error message));
  assert_that (presses ()) (equal_to ~printer:buttons presses_)

let () =
  run_test_tt_main
    ("Pick_place_in_academy"
    >::: [
           picks "already on the place: A, no Down" ~place_row:0 [ Wire.A ];
           picks "the place after 3 Downs: 3 Downs, then A" ~place_row:3
             (downs 3 @ [ Wire.A ]);
           fails "a cursor that skips past the place fails after max_presses"
             ~moves_per_down:2 ~place_row:3 ~max_presses:5
             "schoolyard is not highlighted on the place list after 5 Downs."
             (downs 5);
           fails "a list that never shows fails with no press" ~shown:false
             ~place_row:0 ~max_presses:15
             "the place list did not show within 8000 ms." [];
         ])
