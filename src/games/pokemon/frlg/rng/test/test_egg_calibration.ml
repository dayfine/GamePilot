(* Egg_calibration: a miss's nearest pair moves each side's offsets on its
   own; the aimed seed moves advances, another seed moves the boot offset by
   the two table delays. *)

open Frlg_rng

let check name ok =
  if not ok then (
    Printf.eprintf "FAIL %s\n%!" name;
    exit 1)

let st seed advance = Rng_state.of_seed ~seed ~advance Any

(* Table delays: seed 0x10 at 30000 ms, 0x20 at 30017 ms. *)
let delay_of = function 0x10 -> Some 30000 | 0x20 -> Some 30017 | _ -> None

let target : Egg_target.t =
  { held = st 0x10 1000; pickup = st 0x20 3000; pid = 0; shiny = Star }

let hit ~held ~pickup : Egg_miss_search.hit =
  let egg = Egg_search.generate ~held ~pickup in
  {
    held;
    pickup;
    egg;
    held_delta = held.advance - target.held.advance;
    pickup_delta = pickup.advance - target.pickup.advance;
    shiny = Normal;
  }

let side boot_offset_ms ingame_offset : Egg_calibration.side =
  { boot_offset_ms; ingame_offset }

let test_aimed_seeds () =
  (* Held 12 late, pickup 30 early, both on their aimed seeds. *)
  let c =
    Egg_calibration.of_hit ~delay_of target
      (hit ~held:(st 0x10 1012) ~pickup:(st 0x20 2970))
  in
  check "held late: wait 12 fewer" (c.held = side 0 (-12));
  check "pickup early: wait 30 more" (c.pickup = side 0 30)

let test_other_seed () =
  (* Held on the later seed: press 17 ms earlier, advance untouched; pickup
     on the earlier seed: 17 ms later. *)
  let c =
    Egg_calibration.of_hit ~delay_of target
      (hit ~held:(st 0x20 900) ~pickup:(st 0x10 3500))
  in
  check "held seed late" (c.held = side (-17) 0);
  check "pickup seed early" (c.pickup = side 17 0);
  check "a seed off the table moves nothing"
    (Egg_calibration.side_change ~delay_of ~aimed:target.held
       ~landed:(st 0x99 1000)
    = Egg_calibration.zero)

let test_add_and_format () =
  let after = Egg_calibration.add (side 5 (-40)) (side 0 30) in
  check "add" (after = side 5 (-10));
  check "format"
    (Egg_calibration.format_side "pickup" ~before:(side 5 (-40)) ~after
    = "pickup boot_offset_ms 5 -> 5, ingame_offset -40 -> -10")

let () =
  test_aimed_seeds ();
  test_other_seed ();
  test_add_and_format ();
  print_endline "test_egg_calibration: ok"
