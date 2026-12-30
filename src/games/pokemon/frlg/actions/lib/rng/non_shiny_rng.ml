open Checkpoint_state

let ( let* ) = Result.bind
let is_shiny options = Run_options.find options "shiny" <> Some "false"
let default_ball = "ultra-ball"
let default_balls = 20
let default_encounters = 100
let max_ball_bound = 999
let max_encounter_bound = 9999
let max_fishing_casts = 20
let fishing_bite_timeout_ms = 6000
let fishing_battle_wait_ms = 4000

let ball_of ~where args =
  let* ball = Json_field.string_opt ~where "ball" args in
  match ball with
  | None -> Ok default_ball
  | Some b when List.mem b Capture_plan.balls -> Ok b
  | Some b ->
      Json_field.error "%sball is %s, not %s" where b
        (String.concat ", " Capture_plan.balls)

let pace_of ~where args =
  if Json_field.has "pace" args then
    Grid_maps.Grid_field.direction ~where "pace" args
  else Ok Grid_geometry.Direction.East

let read_wild ~options ~where args =
  let* species = Json_field.string ~where "species" args in
  if species = "" then Json_field.error "%sspecies is empty" where
  else
    let* planned = Wild_rng_plan.encounter_method ~where args in
    let* location = Json_field.string_opt ~where "location" args in
    let* method_ =
      match location with
      | None -> Ok planned
      | Some location ->
          Wild_encounter_method.at_location ~where ~location planned
    in
    let* ball = ball_of ~where args in
    let* max_balls =
      Wild_rng_plan.opt_int ~where ~default:default_balls ~low:1
        ~high:max_ball_bound "balls" args
    in
    let* max_encounters =
      Wild_rng_plan.opt_int ~where ~default:default_encounters ~low:1
        ~high:max_encounter_bound "encounters" args
    in
    let* pace = pace_of ~where args in
    let plan : Capture_plan.t =
      {
        target = Species species;
        catches = 1;
        fewest = 1;
        max_encounters;
        max_balls;
        ball;
        pace;
        sweet_scent_slot = None;
        skip_other_shinies = false;
      }
    in
    Ok (method_, Capture_plan.apply_options options plan)

let decode_wild ?(options = Run_options.none) args =
  Action_args.decode ~action:"wild_rng" (read_wild ~options) args

let cast_once ~log =
  Menu_input.press ~cooldown_ms:0 Wire.Select;
  ignore
    (Effects.await ~timeout_ms:fishing_bite_timeout_ms
       Frlg_readers.Dialog.advance_arrow);
  Menu_input.press ~cooldown_ms:0 Wire.A;
  match
    Effects.await ~timeout_ms:fishing_battle_wait_ms
      Frlg_readers.Battle_screen.battle_shows
  with
  | Holds _ -> true
  | Timeout ->
      Menu_input.settle_back ~label:"fishing miss" ~log;
      false

let find_fishing_encounter ~log () =
  let rec go cast =
    if cast > max_fishing_casts then false
    else if cast_once ~log then true
    else go (cast + 1)
  in
  go 1

let after_wild t ~encounter_method (plan : Capture_plan.t) (spot : Pacing.spot)
    result =
  t.party := Capture.party_after !(t.party) result;
  if not (Wild_rng_plan.is_fishing encounter_method) then
    let stands (at : Pokemon_engine.Pose.observed) =
      let at_tile = Pacing.stands_on ~pace:plan.pace spot at.at_tile in
      { at with at_tile; faces = spot.facing }
    in
    t.at <- Option.map stands t.at

let safari_end t (plan : Capture_plan.t) (r : Safari_wild_catch.result) =
  let species = Capture_plan.target_name plan.target in
  let message =
    Printf.sprintf "Safari (shiny=false): %s after %d encounters."
      (Safari_wild_catch.end_name r.end_)
      r.encounters
  in
  t.config.log message;
  match r.end_ with
  | All_caught -> t.party := Party_roster.add !(t.party) species
  | end_ ->
      Menu_input.fail ("capture_" ^ Safari_wild_catch.end_name end_) message

let safari_destination t : Capture.destination =
  if Party_roster.size !(t.party) >= Capture.party_size then Pc else Party

let run_safari_catch t route (plan : Capture_plan.t) (policy, config) =
  let log = t.config.log in
  let species = Capture_plan.target_name plan.target in
  let steps =
    Safari_wild_catch.area_game_steps ~log ~destination:(safari_destination t)
      route plan ~policy ~config
  in
  let r =
    Effects.with_probes Frlg_battle.Battle_look.probes (fun () ->
        Safari_wild_catch.run steps ~species ~max_encounters:plan.max_encounters)
  in
  t.at <- None;
  safari_end t plan r

let run_safari t route (plan : Capture_plan.t) =
  let species = Capture_plan.target_name plan.target in
  match
    Wild_encounter_method.safari_catch ~where:"wild_rng: " ~species plan
      (Safari route)
  with
  | Ok (Some catch) -> run_safari_catch t route plan catch
  | Ok None -> Menu_input.fail "bad_args" "not a Safari Zone target"
  | Error e -> Menu_input.fail "bad_args" e

let run_wild_capture t ~encounter_method (plan : Capture_plan.t) =
  let log = t.config.log in
  log ("Wild RNG (shiny=false): " ^ Capture_plan.describe plan ^ ".");
  let spot = ref (Pacing.on_patch (Option.bind t.at (fun at -> at.faces))) in
  let base_steps = Capture_steps.make ~log ~spot plan in
  let game_steps =
    if Wild_rng_plan.is_fishing encounter_method then
      { base_steps with find_encounter = find_fishing_encounter ~log }
    else base_steps
  in
  let result =
    Effects.with_probes Frlg_battle.Battle_look.probes (fun () ->
        Capture.run game_steps plan ~party:(Party_roster.size !(t.party)))
  in
  after_wild t ~encounter_method plan !spot result;
  let message = Capture.message plan result in
  log message;
  match result.end_ with
  | All_caught -> ()
  | end_ -> Menu_input.fail ("capture_" ^ Capture.end_name end_) message

let run_wild t ~encounter_method (plan : Capture_plan.t) () =
  match (encounter_method : Wild_rng_plan.encounter_method) with
  | Safari route ->
      t.config.log
        ("Wild RNG (shiny=false): " ^ Capture_plan.describe plan ^ ".");
      run_safari t route plan
  | Grass | Surf | Good_rod | Super_rod ->
      run_wild_capture t ~encounter_method plan

let run_gift t ~species ~dialog ~prize_row () =
  if dialog <> Gift_dialog.Prize_counter then
    Menu_input.fail ~repeats:true "gift_rng_non_shiny_unsupported"
      ("shiny=false direct claim only supports Game Corner prizes, not "
      ^ Gift_dialog.to_string dialog)
  else if Party_roster.size !(t.party) >= Capture.party_size then
    Menu_input.fail "gift_rng_party_full"
      "Gift RNG (shiny=false): the party is full."
  else (
    Game_corner.check_prize_coins ~options:t.config.program_options
      ~log:t.config.log prize_row;
    Game_corner.redeem_prize_mon ~log:t.config.log prize_row;
    t.party := Party_roster.add !(t.party) species;
    t.config.log ("Gift RNG (shiny=false): claimed " ^ species ^ "."))
