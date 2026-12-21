(* Foe_moves: a battle reads the foe's name only when a foe comes out (its HP
   box gone from the battle screen and back), so the next foe after a faint,
   with no prompt between, is read and ranked anew, and a bag or party list
   over the battle is not taken for a new foe. *)
open OUnit2
open Matchers
open Frlg_actions

let battle_screen ~foe =
  { Frlg_battle.Battle_look.nothing with player_box = true; foe_box = foe }

let party_list = { Frlg_battle.Battle_look.nothing with party_list = true }
let rank foe = Some ("vs " ^ foe)
let ranks = [%show: string option list]

(* Turns, each the foe on screen and the frames seen before its choice. *)
let play turns =
  let w = Foe_moves.watch () in
  let on = ref None in
  let reads = ref 0 in
  let read () =
    incr reads;
    !on
  in
  let choose = Foe_moves.tracked ~read ~came_out:(Foe_moves.came_out w) ~rank in
  let chosen =
    List.map
      (fun (foe, frames) ->
        List.iter (Foe_moves.see w) frames;
        on := foe;
        choose ())
      turns
  in
  (chosen, !reads)

let foe_up = battle_screen ~foe:true
let foe_gone = battle_screen ~foe:false

let test_reads_when_a_foe_comes_out _ =
  let chosen, reads =
    play
      [
        (Some "rattata", [ foe_up ]);
        (Some "rattata", [ foe_up ]);
        (Some "zubat", [ foe_gone; foe_up ]);
        (Some "zubat", [ foe_up ]);
      ]
  in
  assert_that chosen
    (equal_to ~printer:ranks
       [
         Some "vs rattata"; Some "vs rattata"; Some "vs zubat"; Some "vs zubat";
       ]);
  assert_that reads (equal_to ~msg:"reads" 2)

let test_party_list_is_no_new_foe _ =
  let _, reads =
    play
      [ (Some "geodude", [ foe_up ]); (Some "geodude", [ party_list; foe_up ]) ]
  in
  assert_that reads (equal_to ~msg:"reads" 1)

let test_unread_name_tried_again _ =
  let chosen, reads =
    play
      [
        (None, [ foe_up ]);
        (Some "sandshrew", [ foe_up ]);
        (Some "sandshrew", []);
      ]
  in
  assert_that chosen
    (equal_to ~printer:ranks [ None; Some "vs sandshrew"; Some "vs sandshrew" ]);
  assert_that reads (equal_to ~msg:"reads" 2)

let () =
  run_test_tt_main
    ("foe_tracking"
    >::: [
           "reads_when_a_foe_comes_out" >:: test_reads_when_a_foe_comes_out;
           "party_list_is_no_new_foe" >:: test_party_list_is_no_new_foe;
           "unread_name_tried_again" >:: test_unread_name_tried_again;
         ])
