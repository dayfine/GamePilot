(* Rng_timings: prepare_timings' formula for the Sweet Scent target, worked by
   hand from PokemonFRLG_RngCalibration.cpp for the Switch, and the mGBA run
   that hit a shiny Ekans on Route 10 (press 30740 ms after reset, advance
   1555: a 3348 ms continue screen and a 19622 ms in-game wait). *)

open Frlg_rng

let text = function
  | Ok (t : Rng_timings.t) ->
      Printf.sprintf "seed %d csf %d recap %d teachy %d ingame %d total %d"
        t.seed_delay_ms t.csf_delay_ms t.recap_delay_ms t.teachy_delay_ms
        t.ingame_delay_ms
        (Rng_timings.total_delay_ms t)
  | Error why -> "error: " ^ why

let case name model ~seed ~advances ?(teachy = false)
    ?(calibrations = Rng_timings.no_calibrations) expectation =
  {
    Table_test.name;
    input =
      (fun () ->
        text
          (Rng_timings.sweet_scent model ~seed_delay_ms:seed ~advances
             ~use_teachy_tv:teachy calibrations));
    expectation;
  }

let gift_case name model ~seed ~advances ?(teachy = false)
    ?(calibrations = Rng_timings.no_calibrations) expectation =
  {
    Table_test.name;
    input =
      (fun () ->
        text
          (Rng_timings.gift model ~seed_delay_ms:seed ~advances
             ~use_teachy_tv:teachy calibrations));
    expectation;
  }

let static_case name model ~seed ~advances ?(teachy = false)
    ?(calibrations = Rng_timings.no_calibrations) expectation =
  {
    Table_test.name;
    input =
      (fun () ->
        text
          (Rng_timings.static model ~seed_delay_ms:seed ~advances
             ~use_teachy_tv:teachy calibrations));
    expectation;
  }

let snorlax_case name model ~seed ~advances ?(teachy = false)
    ?(calibrations = Rng_timings.no_calibrations) expectation =
  {
    Table_test.name;
    input =
      (fun () ->
        text
          (Rng_timings.snorlax model ~seed_delay_ms:seed ~advances
             ~use_teachy_tv:teachy calibrations));
    expectation;
  }

let hooh_case name model ~seed ~advances expectation =
  {
    Table_test.name;
    input =
      (fun () ->
        text
          (Rng_timings.hooh model ~seed_delay_ms:seed ~advances
             ~use_teachy_tv:false Rng_timings.no_calibrations));
    expectation;
  }

let roamer_case name ~advances expectation =
  {
    Table_test.name;
    input =
      (fun () ->
        text
          (Rng_timings.roamer Rng_timings.switch ~seed_delay_ms:50920 ~advances
             ~use_teachy_tv:false Rng_timings.no_calibrations));
    expectation;
  }

let mewtwo_case name model ~seed ~advances expectation =
  {
    Table_test.name;
    input =
      (fun () ->
        text
          (Rng_timings.mewtwo model ~seed_delay_ms:seed ~advances
             ~use_teachy_tv:false Rng_timings.no_calibrations));
    expectation;
  }

let () =
  Table_test.run "rng_timings"
    [
      (* (1555 - 200 - 352) * 16.6667 / 2 = 8358; 50920 - 845; 200 frames. *)
      case "switch, no calibration" Rng_timings.switch ~seed:50920
        ~advances:1555
        "seed 50075 csf 3333 recap 1450 teachy 0 ingame 8358 total 61766";
      (* +3 seed frames, -4 CSF frames (shifts recap, not csf), +10 advances. *)
      case "switch, calibrated" Rng_timings.switch ~seed:50920 ~advances:1555
        ~calibrations:
          { seed_offset = 3.0; csf_offset = -4.0; ingame_offset = 10.0 }
        "seed 50125 csf 3333 recap 1383 teachy 0 ingame 8441 total 61832";
      (* Odd vs even target parity on Switch (2 adv/frame in-game): csf_offset=1
         shifts recap_delay_ms by +1 frame (+17 ms) while preserving
         seed_delay_ms and csf_delay_ms. *)
      case "switch, even target parity (csf_offset = 0)" Rng_timings.switch
        ~seed:50920 ~advances:1554
        "seed 50075 csf 3333 recap 1450 teachy 0 ingame 8350 total 61758";
      case "switch, odd target parity (csf_offset = 1)" Rng_timings.switch
        ~seed:50920 ~advances:1554
        ~calibrations:{ Rng_timings.no_calibrations with csf_offset = 1.0 }
        "seed 50075 csf 3333 recap 1467 teachy 0 ingame 8350 total 61775";
      gift_case "switch gift, odd parity (csf_offset = 1) shifts recap only"
        Rng_timings.switch ~seed:50920 ~advances:1554
        ~calibrations:{ Rng_timings.no_calibrations with csf_offset = 1.0 }
        "seed 50075 csf 3333 recap 1467 teachy 0 ingame 12616 total 66041";
      (* Console B Switch runs (TID 15287, SID 51290, 59.999977 fps):
         1. Static Electrode #1 odd target 5217/1015 (FR_Eng delay 30754 ms;
            observed indoor Power Plant parity lock at even advances 1014/1016):
            csf_offset = 1 shifts recap_delay_ms from 1450 to 1467 (+17 ms) and
            total_delay_ms by +17 ms while seed_delay_ms and csf_delay_ms stay
            identical. *)
      static_case "console B static Electrode #1 odd 5217/1015 (csf_offset = 0)"
        Rng_timings.switch ~seed:30754 ~advances:1015
        "seed 29909 csf 3333 recap 1450 teachy 0 ingame 8125 total 41367";
      static_case "console B static Electrode #1 odd 5217/1015 (csf_offset = 1)"
        Rng_timings.switch ~seed:30754 ~advances:1015
        ~calibrations:{ Rng_timings.no_calibrations with csf_offset = 1.0 }
        "seed 29909 csf 3333 recap 1467 teachy 0 ingame 8125 total 41384";
      (* 2. Static Electrode #1 even target A91A/1040 (FR_Eng delay 30620 ms;
            caught on attempt 2/25 on Console B). *)
      static_case
        "console B static Electrode #1 even A91A/1040 (csf_offset = 0)"
        Rng_timings.switch ~seed:30620 ~advances:1040
        "seed 29775 csf 3333 recap 1450 teachy 0 ingame 8333 total 41441";
      (* 3. Wild Electabuzz target 4ADF/1732 (FR_Eng delay 35187 ms; caught on
            attempt 2/25 on Console B via Sweet Scent). *)
      case "console B wild Electabuzz 4ADF/1732 (csf_offset = 0)"
        Rng_timings.switch ~seed:35187 ~advances:1732
        "seed 34342 csf 3333 recap 1450 teachy 0 ingame 9833 total 47508";
      case "console B wild Electabuzz 4ADF/1732 (csf_offset = 1)"
        Rng_timings.switch ~seed:35187 ~advances:1732
        ~calibrations:{ Rng_timings.no_calibrations with csf_offset = 1.0 }
        "seed 34342 csf 3333 recap 1467 teachy 0 ingame 9833 total 47525";
      (* 29448 advances: floor((29448 - 12000 + 7500) / 313) * 313 = 24727 on
         Teachy TV, (29448 - 24727) * 16.6667 / 2 - 14067 in game. *)
      case "switch, Teachy TV" Rng_timings.switch ~seed:50920 ~advances:30000
        ~teachy:true
        "seed 50075 csf 3333 recap 1450 teachy 1316 ingame 25274 total 79998";
      case "teachy TV unused under its buffer" Rng_timings.switch ~seed:50920
        ~advances:1555 ~teachy:true
        "seed 50075 csf 3333 recap 1450 teachy 0 ingame 8358 total 61766";
      case "mgba, the shiny Ekans run" Rng_timings.mgba ~seed:30740
        ~advances:1555
        "seed 30740 csf 3348 recap 1450 teachy 0 ingame 19622 total 53710";
      case "too few advances for Sweet Scent's presses" Rng_timings.mgba
        ~seed:30740 ~advances:700
        "error: The in-game delay is too short for the Sweet Scent presses.";
      case "seed before the title screen" Rng_timings.mgba ~seed:20000
        ~advances:1555
        "error: The title screen delay cannot be less than 30s. Check your \
         seed delay and calibration.";
      case "recap delay too short" Rng_timings.switch ~seed:50920 ~advances:1555
        ~calibrations:{ Rng_timings.no_calibrations with csf_offset = -70.0 }
        "error: The Recap delay cannot be less than 300ms. Check your Continue \
         Screen calibration.";
      case "negative advances" Rng_timings.switch ~seed:50920 ~advances:300
        "error: In-game advances cannot be negative. Check your in-game \
         advances and calibration.";
      (* A gift keeps 2 s after its 8200 ms of presses (gift_min_wait_ms,
         GamePilot's own floor), not the C++'s 300 ms press gap. *)
      gift_case "gift, switch at the 10200 ms floor" Rng_timings.switch
        ~seed:50920 ~advances:1264
        "seed 50075 csf 3333 recap 1450 teachy 0 ingame 10200 total 63608";
      gift_case "gift, switch one advance under the floor" Rng_timings.switch
        ~seed:50920 ~advances:1263
        "error: The in-game delay is too short for the gift presses.";
      (* Static encounter: (1555 - 200 + 160) * 16.6667 / 2 = 12625 on Switch. *)
      static_case "static, switch, no calibration" Rng_timings.switch
        ~seed:50920 ~advances:1555
        "seed 50075 csf 3333 recap 1450 teachy 0 ingame 12625 total 66033";
      (* Static encounter calibrated: +3 seed frames, -4 CSF (shifts recap, not
         csf), +10 advances. *)
      static_case "static, switch, calibrated" Rng_timings.switch ~seed:50920
        ~advances:1555
        ~calibrations:
          { seed_offset = 3.0; csf_offset = -4.0; ingame_offset = 10.0 }
        "seed 50125 csf 3333 recap 1383 teachy 0 ingame 12708 total 66099";
      (* Static encounter on mGBA: (1555 - 200 + 0) * 1000 / 59.7275 = 22686. *)
      static_case "static, mgba" Rng_timings.mgba ~seed:30740 ~advances:1555
        "seed 30740 csf 3348 recap 1450 teachy 0 ingame 22686 total 56774";
      (* Static encounter allows ingame_delay_ms = 5000 (min_wait = 0). *)
      static_case "static, switch at 5000 ms floor" Rng_timings.switch
        ~seed:50920 ~advances:640
        "seed 50075 csf 3333 recap 1450 teachy 0 ingame 5000 total 58408";
      static_case "static, too few advances" Rng_timings.switch ~seed:50920
        ~advances:600
        "error: The in-game delay is too short for the static encounter \
         presses.";
      (* Snorlax: (2500 - 200 + 160) * 16.6667 / 2 = 20500 on Switch. *)
      snorlax_case "snorlax, switch, no calibration" Rng_timings.switch
        ~seed:50920 ~advances:2500
        "seed 50075 csf 3333 recap 1450 teachy 0 ingame 20500 total 73908";
      (* Snorlax's floor: 15700 ms of presses + the 300 ms press gap. *)
      snorlax_case "snorlax, switch at 16000 ms floor" Rng_timings.switch
        ~seed:50920 ~advances:1960
        "seed 50075 csf 3333 recap 1450 teachy 0 ingame 16000 total 69408";
      snorlax_case "snorlax, one advance under the floor" Rng_timings.switch
        ~seed:50920 ~advances:1959
        "error: The in-game delay is too short for the Snorlax presses.";
      (* Ho-Oh: the static offset, the same 20500 ms at 2500 advances. *)
      hooh_case "ho-oh, switch, no calibration" Rng_timings.switch ~seed:50920
        ~advances:2500
        "seed 50075 csf 3333 recap 1450 teachy 0 ingame 20500 total 73908";
      (* Its floor: 4000 ms, the save load and recap only. *)
      hooh_case "ho-oh, switch at its 4000 ms floor" Rng_timings.switch
        ~seed:50920 ~advances:520
        "seed 50075 csf 3333 recap 1450 teachy 0 ingame 4000 total 57408";
      hooh_case "ho-oh, one advance under the floor" Rng_timings.switch
        ~seed:50920 ~advances:519
        "error: The in-game delay is too short for the Ho-Oh presses.";
      (* Mewtwo: the static offset too; its floor 4200 ms plus the 300 ms gap. *)
      mewtwo_case "mewtwo, switch, no calibration" Rng_timings.switch
        ~seed:50920 ~advances:2500
        "seed 50075 csf 3333 recap 1450 teachy 0 ingame 20500 total 73908";
      mewtwo_case "mewtwo, switch at its 4500 ms floor" Rng_timings.switch
        ~seed:50920 ~advances:580
        "seed 50075 csf 3333 recap 1450 teachy 0 ingame 4500 total 57908";
      mewtwo_case "mewtwo, one advance under the floor" Rng_timings.switch
        ~seed:50920 ~advances:579
        "error: The in-game delay is too short for the Mewtwo presses.";
      (* The roamer: the static offset, (5000 - 200 + 160) * 16.6667 / 2. *)
      roamer_case "roamer, switch, no calibration" ~advances:5000
        "seed 50075 csf 3333 recap 1450 teachy 0 ingame 41333 total 94741";
      (* Its floor: Celio's 26700 ms of lines + the 300 ms press gap. *)
      roamer_case "roamer, switch at its 27000 ms floor" ~advances:3280
        "seed 50075 csf 3333 recap 1450 teachy 0 ingame 27000 total 80408";
      roamer_case "roamer, one advance under the floor" ~advances:3279
        "error: The in-game delay is too short for the roaming legendary \
         presses.";
    ]
