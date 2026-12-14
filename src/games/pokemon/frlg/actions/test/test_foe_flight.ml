(* The roamer's flight watch: "Wild RAIKOU fled!" read on the battle's first
   message line on two frames, never a move's line ("Wild RAIKOU used ROAR!"). *)

open OUnit2
open Matchers
open Frlg_actions

(* The flight's watch on frames whose first message line scores each
   candidate as given (a template match's fraction of differing pixels). *)
let line_frame scores : Effects.measurements =
  {
    Wire.seq = 1;
    t_ms = 0.;
    probes =
      List.map
        (fun (text, score) ->
          ( "battle_message.0/" ^ text,
            Wire.Template_match { score; x = 0.; y = 0. } ))
        scores;
  }

let fled_frame =
  line_frame
    [
      (Foe_flight.fled_line "RAIKOU", 0.005);
      (Foe_flight.used_line "RAIKOU", 0.08);
    ]

let used_frame =
  line_frame
    [
      (Foe_flight.fled_line "RAIKOU", 0.07);
      (Foe_flight.used_line "RAIKOU", 0.004);
    ]

let watched frames =
  let w = Foe_flight.of_probes ~shown_name:"RAIKOU" [] in
  List.iter (Foe_flight.see w) frames;
  Foe_flight.fled w

let flight_tests =
  [
    ( "the flight's line on two frames: fled" >:: fun _ ->
      assert_that
        (watched [ fled_frame; used_frame; fled_frame ])
        (equal_to true) );
    ( "one frame is not enough" >:: fun _ ->
      assert_that (watched [ used_frame; fled_frame ]) (equal_to false) );
    ( "Wild RAIKOU used (ROAR!): not fled" >:: fun _ ->
      assert_that (watched [ used_frame; used_frame ]) (equal_to false) );
    ( "a flight read on line frames alone: no asleep HP" >:: fun _ ->
      let w = Foe_flight.of_probes ~shown_name:"RAIKOU" [] in
      List.iter (Foe_flight.see w) [ fled_frame; fled_frame ];
      assert_that (Foe_flight.fled_asleep w) (equal_to None) );
    ( "nothing read: not fled" >:: fun _ ->
      assert_that (watched [ line_frame [] ]) (equal_to false) );
  ]

let () = run_test_tt_main ("foe_flight" >::: flight_tests)
