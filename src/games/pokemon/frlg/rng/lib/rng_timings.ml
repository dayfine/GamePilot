(* Port of the timing preparation in PokemonFRLG_RngCalibration.cpp for the
   Sweet Scent target, with the frame model as a value. *)

type frame_model = {
  frame_duration_ms : float;
  ingame_advances_per_frame : float;
  fixed_seed_offset_ms : int;
  sweet_scent_advances_offset : int;
  gift_advances_offset : int;
  static_advances_offset : int;
  super_rod_advances_offset : int;
  egg_held_advances_offset : int;
  egg_pickup_advances_offset : int;
}

let switch_framerate = 59.999977
let gba_framerate = 59.7275
let ms_per_second = 1000.0

let switch =
  {
    frame_duration_ms = ms_per_second /. switch_framerate;
    ingame_advances_per_frame = 2.0;
    fixed_seed_offset_ms = -845;
    sweet_scent_advances_offset = -352;
    gift_advances_offset = 160;
    static_advances_offset = 160;
    super_rod_advances_offset = 160;
    egg_held_advances_offset = 135;
    egg_pickup_advances_offset = -246;
  }

(* Measured on mGBA FireRed 1.1 after a reset: the seed is set by the press on
   the delay's own frame (the mGBA seed table holds press times). *)
let mgba =
  {
    frame_duration_ms = ms_per_second /. gba_framerate;
    ingame_advances_per_frame = 1.0;
    fixed_seed_offset_ms = 0;
    sweet_scent_advances_offset = -183;
    gift_advances_offset = 0;
    static_advances_offset = 0;
    super_rod_advances_offset = 0;
    egg_held_advances_offset = 0;
    egg_pickup_advances_offset = 0;
  }

let continue_screen_frames = 200
let recap_base_delay_ms = 1450

(* Each in-game sequence's own share of the in-game wait, in ms, as
   PokemonFRLG_BlindNavigation.cpp fixes them. *)
type fixed_durations = {
  sweet_scent : int;
  safari_sweet_scent : int;
  gift : int;
  static_encounter : int;
  snorlax : int;
  hooh : int;
  mewtwo : int;
  super_rod : int;
  roamer : int;
  egg_held : int;
  egg_pickup : int;
}

let fixed_durations =
  {
    sweet_scent = 7400;
    safari_sweet_scent = 7900;
    gift = 8200;
    static_encounter = 5000;
    snorlax = 15700;
    hooh = 4000;
    mewtwo = 4200;
    super_rod = 4200;
    roamer = 26700;
    egg_held = 4000;
    egg_pickup = 12000;
  }

let sweet_scent_fixed_duration_ms = fixed_durations.sweet_scent

(* SAFARI_SWEET_SCENT_FIXED_DURATION: the Safari Start menu's RETIRE row adds
   one press. *)
let safari_sweet_scent_fixed_duration_ms = fixed_durations.safari_sweet_scent
let gift_fixed_duration_ms = fixed_durations.gift
let static_fixed_duration_ms = fixed_durations.static_encounter
let snorlax_fixed_duration_ms = fixed_durations.snorlax
let hooh_fixed_duration_ms = fixed_durations.hooh
let mewtwo_fixed_duration_ms = fixed_durations.mewtwo
let super_rod_fixed_duration_ms = fixed_durations.super_rod

(* 5500 + 4 x 1500 + 3500 + 5500 + 4 x 1500 + 200 ms, the fork's sum. *)
let roamer_fixed_duration_ms = fixed_durations.roamer
let super_rod_max_rng_wait_ms = 1000
let egg_held_fixed_duration_ms = fixed_durations.egg_held

(* 4000 + 500 + 500 + 6000 + 1000 ms, the fork's sum. *)
let egg_pickup_fixed_duration_ms = fixed_durations.egg_pickup

type calibrations = {
  seed_offset : float;
  csf_offset : float;
  ingame_offset : float;
}

let no_calibrations =
  { seed_offset = 0.0; csf_offset = 0.0; ingame_offset = 0.0 }

type t = {
  seed_delay_ms : int;
  csf_delay_ms : int;
  recap_delay_ms : int;
  teachy_delay_ms : int;
  ingame_delay_ms : int;
}

let total_delay_ms t =
  t.seed_delay_ms + t.csf_delay_ms
  + (t.recap_delay_ms - recap_base_delay_ms)
  + t.teachy_delay_ms + t.ingame_delay_ms

(* Teachy TV: 313 advances a frame while it plays, kept for a margin of 12000
   advances, and 14067 ms of opening and closing it. *)
let teachy_advances_per_frame = 313.0
let teachy_tv_buffer = 12000.0
let teachy_tv_rounding = 7500.0
let teachy_tv_overhead_ms = 14067.0

(* The minimums of the C++'s timing check (PokemonFRLG_BlindNavigation.cpp). *)
let min_csf_delay_ms = 3200
let min_seed_delay_ms = 29650
let min_press_gap_ms = 300

(* GamePilot's own floor for a gift's wait between selecting the prize and the
   claim's A: on the Switch the C++'s 300 ms (and even 358 ms) puts the A on
   the still-printing "So, you want the DRATINI?", where it is lost. *)
let gift_min_wait_ms = 2000

let teachy_advances ~use_teachy_tv modified =
  if use_teachy_tv && modified > teachy_tv_buffer then
    Float.floor
      ((modified -. teachy_tv_buffer +. teachy_tv_rounding)
      /. teachy_advances_per_frame)
    *. teachy_advances_per_frame
  else 0.0

let checked ~fixed_duration_ms ~min_wait_ms ~label t =
  if t.csf_delay_ms < min_csf_delay_ms then
    Error
      "The Continue Screen delay cannot be less than 3200ms (192 advances). \
       Check your Continue Screen calibration."
  else if t.recap_delay_ms < min_press_gap_ms then
    Error
      "The Recap delay cannot be less than 300ms. Check your Continue Screen \
       calibration."
  else if t.seed_delay_ms < min_seed_delay_ms then
    Error
      "The title screen delay cannot be less than 30s. Check your seed delay \
       and calibration."
  else if t.ingame_delay_ms < fixed_duration_ms + min_wait_ms then
    Error ("The in-game delay is too short for the " ^ label ^ " presses.")
  else Ok t

let compute ~advances_offset ~fixed_duration_ms ~min_wait_ms ~label m
    ~seed_delay_ms ~advances ~use_teachy_tv c =
  let dur = m.frame_duration_ms in
  let modified =
    float_of_int (advances - continue_screen_frames + advances_offset)
    +. c.ingame_offset
  in
  let teachy = teachy_advances ~use_teachy_tv modified in
  let seed =
    float_of_int seed_delay_ms +. (c.seed_offset *. dur)
    +. float_of_int m.fixed_seed_offset_ms
  in
  let csf = float_of_int continue_screen_frames *. dur in
  (* The C++ shifts the continue screen's wait, which on the Switch adds no
     advance; the recap's wait is a true 1-advance-a-frame window. *)
  let recap = float_of_int recap_base_delay_ms +. (c.csf_offset *. dur) in
  let ingame =
    ((modified -. teachy) *. dur /. m.ingame_advances_per_frame)
    -. if teachy > 0.0 then teachy_tv_overhead_ms else 0.0
  in
  if modified < 0.0 then
    Error
      "In-game advances cannot be negative. Check your in-game advances and \
       calibration."
  else if seed < 0.0 || csf < 0.0 || recap < 0.0 || ingame < 0.0 then
    Error "A delay cannot be negative. Check your calibration values."
  else
    checked ~fixed_duration_ms ~min_wait_ms ~label
      {
        seed_delay_ms = int_of_float seed;
        csf_delay_ms = int_of_float csf;
        recap_delay_ms = int_of_float (Float.round recap);
        teachy_delay_ms =
          int_of_float (teachy *. dur /. teachy_advances_per_frame);
        ingame_delay_ms = int_of_float ingame;
      }

let sweet_scent m ~seed_delay_ms ~advances ~use_teachy_tv c =
  compute ~advances_offset:m.sweet_scent_advances_offset
    ~fixed_duration_ms:sweet_scent_fixed_duration_ms
    ~min_wait_ms:min_press_gap_ms ~label:"Sweet Scent" m ~seed_delay_ms
    ~advances ~use_teachy_tv c

(* The fork's Safari Zone targets: the gate's dialog and the walk come out of
   the in-game wait before Sweet Scent's own presses. *)
let safari_sweet_scent ~route_ms m ~seed_delay_ms ~advances ~use_teachy_tv c =
  compute ~advances_offset:m.sweet_scent_advances_offset
    ~fixed_duration_ms:(route_ms + safari_sweet_scent_fixed_duration_ms)
    ~min_wait_ms:min_press_gap_ms ~label:"Safari Zone Sweet Scent" m
    ~seed_delay_ms ~advances ~use_teachy_tv c

let gift_sequence ~fixed_duration_ms ~min_wait_ms ~label m ~seed_delay_ms
    ~advances ~use_teachy_tv c =
  compute ~advances_offset:m.gift_advances_offset ~fixed_duration_ms
    ~min_wait_ms ~label m ~seed_delay_ms ~advances ~use_teachy_tv c

let gift m =
  gift_sequence ~fixed_duration_ms:gift_fixed_duration_ms
    ~min_wait_ms:gift_min_wait_ms ~label:"gift" m

let static m ~seed_delay_ms ~advances ~use_teachy_tv c =
  compute ~advances_offset:m.static_advances_offset
    ~fixed_duration_ms:static_fixed_duration_ms ~min_wait_ms:0
    ~label:"static encounter" m ~seed_delay_ms ~advances ~use_teachy_tv c

let snorlax m ~seed_delay_ms ~advances ~use_teachy_tv c =
  compute ~advances_offset:m.static_advances_offset
    ~fixed_duration_ms:snorlax_fixed_duration_ms ~min_wait_ms:min_press_gap_ms
    ~label:"Snorlax" m ~seed_delay_ms ~advances ~use_teachy_tv c

let hooh m ~seed_delay_ms ~advances ~use_teachy_tv c =
  compute ~advances_offset:m.static_advances_offset
    ~fixed_duration_ms:hooh_fixed_duration_ms ~min_wait_ms:0 ~label:"Ho-Oh" m
    ~seed_delay_ms ~advances ~use_teachy_tv c

let mewtwo m ~seed_delay_ms ~advances ~use_teachy_tv c =
  compute ~advances_offset:m.static_advances_offset
    ~fixed_duration_ms:mewtwo_fixed_duration_ms ~min_wait_ms:min_press_gap_ms
    ~label:"Mewtwo" m ~seed_delay_ms ~advances ~use_teachy_tv c

let super_rod m ~seed_delay_ms ~advances ~use_teachy_tv c =
  compute ~advances_offset:m.super_rod_advances_offset
    ~fixed_duration_ms:(super_rod_fixed_duration_ms + super_rod_max_rng_wait_ms)
    ~min_wait_ms:min_press_gap_ms ~label:"Super Rod" m ~seed_delay_ms ~advances
    ~use_teachy_tv c

let roamer m ~seed_delay_ms ~advances ~use_teachy_tv c =
  compute ~advances_offset:m.static_advances_offset
    ~fixed_duration_ms:roamer_fixed_duration_ms ~min_wait_ms:min_press_gap_ms
    ~label:"roaming legendary" m ~seed_delay_ms ~advances ~use_teachy_tv c

let egg_held m ~seed_delay_ms ~advances ~use_teachy_tv c =
  compute ~advances_offset:m.egg_held_advances_offset
    ~fixed_duration_ms:egg_held_fixed_duration_ms ~min_wait_ms:0
    ~label:"Day Care held step" m ~seed_delay_ms ~advances ~use_teachy_tv c

let egg_pickup m ~seed_delay_ms ~advances ~use_teachy_tv c =
  compute ~advances_offset:m.egg_pickup_advances_offset
    ~fixed_duration_ms:egg_pickup_fixed_duration_ms ~min_wait_ms:0
    ~label:"Day Care egg pickup" m ~seed_delay_ms ~advances ~use_teachy_tv c
