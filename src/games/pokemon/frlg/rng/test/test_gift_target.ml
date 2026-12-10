(* Gift_target.find with [roaming]: the same shiny seed, advance and PID as the
   plain search (the roamer bug changes only the IVs), with the roamer's IVs:
   HP and 3 bits of Attack from one byte, the rest 0. *)

open Frlg_rng

let check_eq ~show name expected actual =
  if expected <> actual then (
    Printf.eprintf "FAIL %s\n  expected: %s\n  actual:   %s\n%!" name
      (show expected) (show actual);
    exit 1)

let () =
  let seed = 0x1168 and advance = 4021 in
  let pid =
    (Pokemon_generation.pokemon_of_state
       (Rng_state.of_seed ~seed ~advance Method1))
      .pid
  in
  (* The trainer whose ID xor SID makes this PID a square shiny. *)
  let tid_xor_sid = (pid lsr 16) lxor (pid land 0xffff) in
  let find ~roaming =
    Option.get
      (Gift_target.find ~roaming ~timing:Rng_timings.roamer Rng_timings.switch
         ~delays:[| 50920 |] ~seeds:[| seed |] ~tid_xor_sid ~min_advance:advance
         ~max_advance:(advance + 10))
  in
  let plain = find ~roaming:false and roamer = find ~roaming:true in
  let show = string_of_int in
  check_eq ~show "same advance" plain.advance roamer.advance;
  check_eq ~show "found the advance" advance roamer.advance;
  check_eq ~show "same PID" plain.pokemon.pid roamer.pokemon.pid;
  check_eq ~show "roamer HP IV" plain.pokemon.ivs.hp roamer.pokemon.ivs.hp;
  check_eq ~show "roamer attack IV"
    (plain.pokemon.ivs.attack land 7)
    roamer.pokemon.ivs.attack;
  check_eq ~show "roamer speed IV" 0 roamer.pokemon.ivs.speed;
  check_eq ~show "roamer defense IV" 0 roamer.pokemon.ivs.defense;
  print_endline "gift_target: all passed"
