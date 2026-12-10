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
  ]

let () = run_test_tt_main ("gift_target" >::: tests)
