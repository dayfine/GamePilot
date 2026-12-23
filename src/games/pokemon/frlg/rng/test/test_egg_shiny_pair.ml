(* Egg_shiny_pair: the chance of an aim between shiny advances, the aims the
   Switch's calibrated seeds offer console B's trainer at each compatibility,
   and a held advance refused because the game rolls no egg on it. *)

open OUnit2
open Matchers
open Frlg_rng

let tid_xor_sid = 15287 lxor 51290

let range seeds min_advance max_advance =
  { Egg_search.seeds; min_advance; max_advance }

let find ?(pickup = range [ 0x4AA3; 0x9177; 0x4D22 ] 2000 6000) compatibility
    held =
  Egg_shiny_pair.find compatibility ~tid_xor_sid ~held ~pickup

let whole = range [ 0x2EC0 ] 600 4000
let only advance = range [ 0x2EC0 ] advance advance
let string = equal_to ~printer:Fun.id
let bool = equal_to ~printer:string_of_bool
let described = function None -> "none" | Some t -> Egg_target.describe t

let percent = function
  | None -> "none"
  | Some t ->
      Printf.sprintf "%.1f%%"
        (100. *. Egg_shiny_pair.chance ~spread:Egg_shiny_pair.default_spread t)

let low_target =
  "held 2EC0 advance 2474, pickup 4D22 advance 4473: PID AE45717F, not shiny; \
   shiny at pickup advance 4472, 4475"

let is_shiny_at held (pickup : Egg_target.t) advance =
  let pickup = Rng_state.of_seed ~seed:pickup.pickup.seed ~advance Any in
  let t = Egg_target.make ~tid_xor_sid ~shiny_advances:[] held pickup in
  t.shiny <> Normal

(* The advances round the aim whose egg, generated in full, is shiny. *)
let shiny_near (t : Egg_target.t) =
  List.init 17 (fun k -> t.pickup.advance - 8 + k)
  |> List.filter (is_shiny_at t.held t)

let is_egg compatibility advance =
  Egg_search.egg_held compatibility
    (Rng_state.of_seed ~seed:0x2EC0 ~advance Any)

let tests =
  [
    ( "low: an aim that is not shiny, between two that are" >:: fun _ ->
      assert_that (described (find Low whole)) (string low_target) );
    ( "low: that aim's chance" >:: fun _ ->
      assert_that (percent (find Low whole)) (string "24.3%") );
    ( "medium: two shiny advances side by side, the soonest such" >:: fun _ ->
      assert_that
        (described (find Medium whole))
        (string
           "held 2EC0 advance 1896, pickup 4D22 advance 4012: PID B66F4585, \
            star; shiny at pickup advance 4012, 4013") );
    ( "medium: that aim's chance" >:: fun _ ->
      assert_that (percent (find Medium whole)) (string "27.5%") );
    ( "the old target's chance" >:: fun _ ->
      assert_that
        (percent
           (Egg_target.find Low ~tid_xor_sid ~held:(only 602)
              ~pickup:(range [ 0x4AA3 ] 2000 2001)))
        (string "14.2%") );
    ( "the shiny advances are those whose egg is shiny" >:: fun _ ->
      match find Low whole with
      | None -> assert_failure "no target"
      | Some t -> assert_that (t.shiny_advances = shiny_near t) (bool true) );
    ( "a held advance the game rolls no egg on is refused" >:: fun _ ->
      assert_that (described (find High (only 2618))) (string "none") );
    ( "2618 rolls no egg at high, 2474 one at low" >:: fun _ ->
      assert_that ((not (is_egg High 2618)) && is_egg Low 2474) (bool true) );
    ( "2794 is refused at low" >:: fun _ ->
      assert_that (described (find Low (only 2794))) (string "none") );
    ( "a lone shiny advance is aimed at itself" >:: fun _ ->
      assert_that
        (described (find ~pickup:(range [ 0x4AA3 ] 2000 6000) Low (only 602)))
        (string
           "held 2EC0 advance 602, pickup 4AA3 advance 2001: PID 2825DBC8, \
            square") );
    ( "a tight spread aims at a shiny advance itself" >:: fun _ ->
      match
        Egg_shiny_pair.find ~spread:0.5 Low ~tid_xor_sid ~held:(only 2474)
          ~pickup:(range [ 0x4D22 ] 4400 4500)
      with
      | None -> assert_failure "no target"
      | Some t -> assert_that (t.shiny <> Normal) (bool true) );
  ]

let () = run_test_tt_main ("egg_shiny_pair" >::: tests)
