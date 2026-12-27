(* Sv_dodging.Batch_turn: the turn sent and the turn asked for, over the batches of
   a walk. *)
open OUnit2
open Matchers
open Sv_dodging.Batch_turn

type turn = t = private {
  deg : float;
  want : float;
  since_ms : float;
  off_its_way : bool;
  asked_ms : float option;
}
[@@deriving test_matcher, show]

let is ~deg ~want ~since_ms ~off_its_way ~asked_ms t =
  assert_that t
    (match_turn ~deg:(float_equal deg) ~want:(float_equal want)
       ~since_ms:(float_equal since_ms)
       ~off_its_way:(equal_to ~printer:string_of_bool off_its_way)
       ~asked_ms:(equal_to ~printer:[%show: float option] asked_ms))

let never = Float.neg_infinity

(* Turned by 30 at 1 s, and a frame has since asked for -45. *)
let turning = wants (turned (wants start 30.) ~at_ms:1_000.) (-45.)

let starts _ =
  is start ~deg:0. ~want:0. ~since_ms:never ~off_its_way:false ~asked_ms:None

let a_frame_asks _ =
  is turning ~deg:30. ~want:(-45.) ~since_ms:1_000. ~off_its_way:true
    ~asked_ms:(Some 1_000.)

let a_batch_asks_for_its_own_turn _ =
  is (goes_out turning) ~deg:30. ~want:30. ~since_ms:1_000. ~off_its_way:true
    ~asked_ms:(Some 1_000.)

(* Back on its line's heading, it is still beside the line. *)
let turned_back_is_off_its_way _ =
  is
    (turned (wants turning 0.) ~at_ms:2_000.)
    ~deg:0. ~want:0. ~since_ms:2_000. ~off_its_way:true ~asked_ms:(Some 2_000.)

let no_turn_keeps_its_way _ =
  is
    (turned start ~at_ms:2_000.)
    ~deg:0. ~want:0. ~since_ms:2_000. ~off_its_way:false ~asked_ms:(Some 2_000.)

let the_same_turn_anew _ =
  is
    (as_it_ran turning ~at_ms:2_000.)
    ~deg:30. ~want:30. ~since_ms:1_000. ~off_its_way:true
    ~asked_ms:(Some 2_000.)

let once_the_sticks_let_go _ =
  is (by turning ~deg:10.) ~deg:10. ~want:10. ~since_ms:1_000. ~off_its_way:true
    ~asked_ms:None;
  is (by start ~deg:10.) ~deg:10. ~want:10. ~since_ms:never ~off_its_way:false
    ~asked_ms:None

let sticks_that_run_on _ =
  is
    (held_on (by turning ~deg:10.) ~at_ms:2_000.)
    ~deg:10. ~want:10. ~since_ms:2_000. ~off_its_way:true
    ~asked_ms:(Some 2_000.)

let onto_a_new_line _ =
  let onto = onto_way turning ~deg:5. ~off_its_way:false ~at_ms:2_000. in
  is (onto ~turn_due:true) ~deg:5. ~want:5. ~since_ms:2_000. ~off_its_way:false
    ~asked_ms:(Some 2_000.);
  is (onto ~turn_due:false) ~deg:5. ~want:5. ~since_ms:1_000. ~off_its_way:false
    ~asked_ms:(Some 2_000.)

let onto_a_line_it_is_off _ =
  is
    (onto_way start ~deg:5. ~off_its_way:true ~at_ms:2_000. ~turn_due:true)
    ~deg:5. ~want:5. ~since_ms:2_000. ~off_its_way:true ~asked_ms:(Some 2_000.)

let a_stand_forgets _ =
  is (calm turning) ~deg:0. ~want:0. ~since_ms:1_000. ~off_its_way:false
    ~asked_ms:None

let a_battle_counts_as_a_change _ =
  is
    (fought turning ~now:9_000.)
    ~deg:0. ~want:0. ~since_ms:9_000. ~off_its_way:false ~asked_ms:None

let () =
  run_test_tt_main
    ("batch turn"
    >::: [
           "starts" >:: starts;
           "a frame asks" >:: a_frame_asks;
           "a batch asks for its own turn" >:: a_batch_asks_for_its_own_turn;
           "turned back is off its way" >:: turned_back_is_off_its_way;
           "no turn keeps its way" >:: no_turn_keeps_its_way;
           "the same turn anew" >:: the_same_turn_anew;
           "once the sticks let go" >:: once_the_sticks_let_go;
           "sticks that run on" >:: sticks_that_run_on;
           "onto a new line" >:: onto_a_new_line;
           "onto a line it is off" >:: onto_a_line_it_is_off;
           "a stand forgets" >:: a_stand_forgets;
           "a battle counts as a change" >:: a_battle_counts_as_a_change;
         ])
