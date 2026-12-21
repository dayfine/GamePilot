(* Foe_moves.tracked: a battle reads the foe's name once per foe and checks
   only that name each turn, so the next foe out after a faint, with no
   prompt between, is read and ranked anew. *)
open OUnit2
open Matchers
open Frlg_actions

(* The foe on screen, turn by turn, and the full reads made. *)
let screen foes =
  let on = ref foes in
  let reads = ref 0 in
  let current () = match !on with f :: _ -> f | [] -> None in
  let next_turn () =
    match !on with _ :: (_ :: _ as rest) -> on := rest | _ -> ()
  in
  let read () =
    incr reads;
    current ()
  in
  let still_out foe = current () = Some foe in
  (read, still_out, next_turn, reads)

let rank foe = Some ("vs " ^ foe)
let ranks = [%show: string option list]

let turns n choose next_turn =
  List.init n (fun _ ->
      let r = choose () in
      next_turn ();
      r)

let test_reads_each_foe_once _ =
  let read, still_out, next_turn, reads =
    screen [ Some "rattata"; Some "rattata"; Some "zubat"; Some "zubat" ]
  in
  let choose = Foe_moves.tracked ~read ~still_out ~rank in
  assert_that (turns 4 choose next_turn)
    (equal_to ~printer:ranks
       [
         Some "vs rattata"; Some "vs rattata"; Some "vs zubat"; Some "vs zubat";
       ]);
  assert_that !reads (equal_to ~msg:"full reads" 2)

let test_unread_name_tried_again _ =
  let read, still_out, next_turn, reads =
    screen [ None; Some "sandshrew"; Some "sandshrew" ]
  in
  let choose = Foe_moves.tracked ~read ~still_out ~rank in
  assert_that (turns 3 choose next_turn)
    (equal_to ~printer:ranks [ None; Some "vs sandshrew"; Some "vs sandshrew" ]);
  assert_that !reads (equal_to ~msg:"full reads" 2)

let () =
  run_test_tt_main
    ("foe_tracking"
    >::: [
           "reads_each_foe_once" >:: test_reads_each_foe_once;
           "unread_name_tried_again" >:: test_unread_name_tried_again;
         ])
