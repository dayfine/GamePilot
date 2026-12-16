(* Sv_autostory.League_interview: verifies Rika's eight interview cursor offsets
   for every game (Scarlet/Violet) and starter (Sprigatito/Fuecoco/Quaxly)
   combination, option defaults, and invalid option rejection. *)

open OUnit2
open Matchers
module LI = Sv_autostory.League_interview

let list_printer xs = "[" ^ String.concat "; " (List.map string_of_int xs) ^ "]"

let check_answers ~game ~starter expected _ =
  assert_that
    (LI.answers ~game ~starter)
    (equal_to ~printer:list_printer expected)

let opts_of pairs =
  List.fold_left
    (fun acc (k, v) -> Run_options.set acc k v)
    Run_options.none pairs

let test_of_options_defaults_to_scarlet_fuecoco _ =
  assert_that
    (LI.of_options Run_options.none)
    (is_ok_and_holds
       (equal_to ~printer:list_printer [ 0; 1; 1; 0; -1; -1; -2; 1 ]))

let test_of_options_violet_quaxly _ =
  let opts = opts_of [ ("game", "violet"); ("starter", "quaxly") ] in
  assert_that (LI.of_options opts)
    (is_ok_and_holds
       (equal_to ~printer:list_printer [ 0; 2; 1; 0; -1; -1; -2; 2 ]))

let test_of_options_rejects_unknown_game _ =
  let opts = opts_of [ ("game", "emerald") ] in
  assert_that (LI.of_options opts) is_error

let () =
  run_test_tt_main
    ("League_interview"
    >::: [
           "Scarlet + Sprigatito answers"
           >:: check_answers ~game:Scarlet ~starter:Sprigatito
                 [ 0; 1; 1; 0; -1; -1; -2; 0 ];
           "Scarlet + Fuecoco answers"
           >:: check_answers ~game:Scarlet ~starter:Fuecoco
                 [ 0; 1; 1; 0; -1; -1; -2; 1 ];
           "Scarlet + Quaxly answers"
           >:: check_answers ~game:Scarlet ~starter:Quaxly
                 [ 0; 1; 1; 0; -1; -1; -2; 2 ];
           "Violet + Sprigatito answers"
           >:: check_answers ~game:Violet ~starter:Sprigatito
                 [ 0; 2; 1; 0; -1; -1; -2; 0 ];
           "Violet + Fuecoco answers"
           >:: check_answers ~game:Violet ~starter:Fuecoco
                 [ 0; 2; 1; 0; -1; -1; -2; 1 ];
           "Violet + Quaxly answers"
           >:: check_answers ~game:Violet ~starter:Quaxly
                 [ 0; 2; 1; 0; -1; -1; -2; 2 ];
           "default options pick Scarlet + Fuecoco"
           >:: test_of_options_defaults_to_scarlet_fuecoco;
           "options pick Violet + Quaxly" >:: test_of_options_violet_quaxly;
           "unknown game option rejected"
           >:: test_of_options_rejects_unknown_game;
         ])
