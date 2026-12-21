(* Gift_target.find with [roaming]: the same shiny seed, advance and PID as the
   plain search (the roamer bug changes only the IVs), with the roamer's IVs:
   HP and 3 bits of Attack from one byte, the rest 0. *)

open OUnit2
open Matchers
open Frlg_rng

let seed = 0x1168
let advance = 4021

let pid =
  (Pokemon_generation.pokemon_of_state
     (Rng_state.of_seed ~seed ~advance Method1))
    .pid

(* The trainer whose ID xor SID makes this PID a square shiny. *)
let tid_xor_sid = (pid lsr 16) lxor (pid land 0xffff)

let find ~roaming =
  Gift_target.find ~roaming ~timing:Rng_timings.roamer Rng_timings.switch
    ~delays:[| 50920 |] ~seeds:[| seed |] ~tid_xor_sid ~min_advance:advance
    ~max_advance:(advance + 10)

let int = equal_to ~printer:string_of_int

let both f =
  match (find ~roaming:false, find ~roaming:true) with
  | Some plain, Some roamer -> f plain roamer
  | _ -> assert_failure "no shiny target found"

let shiny_tid_xor_sid ~advance =
  let p =
    (Pokemon_generation.pokemon_of_state
       (Rng_state.of_seed ~seed ~advance Method1))
      .pid
  in
  (p lsr 16) lxor (p land 0xffff)

let find_parity ?advance_parity ~tid_xor_sid ~min_advance ~max_advance () =
  Gift_target.find ?advance_parity ~timing:Rng_timings.snorlax
    Rng_timings.switch ~delays:[| 50920 |] ~seeds:[| seed |] ~tid_xor_sid
    ~min_advance ~max_advance

let even_advance = advance + 1
let even_tid_xor_sid = shiny_tid_xor_sid ~advance:even_advance

let tests =
  [
    ( "the roamer's target is the plain one's advance" >:: fun _ ->
      both (fun _ (roamer : Gift_target.t) ->
          assert_that roamer.advance (int advance)) );
    ( "the roamer's PID is the plain one's" >:: fun _ ->
      both (fun (plain : Gift_target.t) (roamer : Gift_target.t) ->
          assert_that roamer.pokemon.pid (int plain.pokemon.pid)) );
    ( "the roamer keeps HP and three bits of Attack" >:: fun _ ->
      both (fun (plain : Gift_target.t) (roamer : Gift_target.t) ->
          assert_that
            (roamer.pokemon.ivs.hp, roamer.pokemon.ivs.attack)
            (equal_to (plain.pokemon.ivs.hp, plain.pokemon.ivs.attack land 7)))
    );
    ( "the roamer's other IVs are 0" >:: fun _ ->
      both (fun _ (roamer : Gift_target.t) ->
          let ivs = roamer.pokemon.ivs in
          assert_that
            [ ivs.defense; ivs.spatk; ivs.spdef; ivs.speed ]
            (each (int 0))) );
    ( "advance_parity Odd accepts the odd shiny advance" >:: fun _ ->
      match
        find_parity ~advance_parity:Odd ~tid_xor_sid ~min_advance:advance
          ~max_advance:(advance + 10) ()
      with
      | Some tgt -> assert_that tgt.advance (int advance)
      | None -> assert_failure "expected odd shiny target" );
    ( "advance_parity Even skips the odd shiny advance" >:: fun _ ->
      assert_that
        (find_parity ~advance_parity:Even ~tid_xor_sid ~min_advance:advance
           ~max_advance:(advance + 10) ())
        (equal_to None) );
    ( "advance_parity Even accepts an even shiny advance" >:: fun _ ->
      match
        find_parity ~advance_parity:Even ~tid_xor_sid:even_tid_xor_sid
          ~min_advance:even_advance ~max_advance:(even_advance + 10) ()
      with
      | Some tgt -> assert_that tgt.advance (int even_advance)
      | None -> assert_failure "expected even shiny target" );
    ( "advance_parity Odd skips an even shiny advance" >:: fun _ ->
      assert_that
        (find_parity ~advance_parity:Odd ~tid_xor_sid:even_tid_xor_sid
           ~min_advance:even_advance ~max_advance:(even_advance + 10) ())
        (equal_to None) );
    ( "min_delay_ms after the seed's delay leaves the seed out" >:: fun _ ->
      assert_that
        (Gift_target.find ~min_delay_ms:50921 ~timing:Rng_timings.roamer
           Rng_timings.switch ~delays:[| 50920 |] ~seeds:[| seed |] ~tid_xor_sid
           ~min_advance:advance ~max_advance:(advance + 10))
        (equal_to None) );
    ( "min_delay_ms at the seed's delay keeps it" >:: fun _ ->
      assert_that
        (Option.map
           (fun (t : Gift_target.t) -> t.advance)
           (Gift_target.find ~min_delay_ms:50920 ~timing:Rng_timings.roamer
              Rng_timings.switch ~delays:[| 50920 |] ~seeds:[| seed |]
              ~tid_xor_sid ~min_advance:advance ~max_advance:(advance + 10)))
        (equal_to (Some advance)) );
  ]

let () = run_test_tt_main ("gift_target" >::: tests)
