module Opts = Static_rng_options
module WF = Static_rng_workflow
module ETC = Eye_template_capture

type chamber_timings = {
  press_ms : int;
  dialog_cooldown_ms : int;
  slate_cooldown_ms : int;
  wheel_cooldown_ms : int;
  bike_cooldown_ms : int;
  warp_wait_ms : int;
  walk_up_ms : int;
  walk_cooldown_ms : int;
  slate_a_presses : int;
  slate_b_presses : int;
}

let timings =
  {
    press_ms = 120;
    dialog_cooldown_ms = 500;
    slate_cooldown_ms = 1500;
    wheel_cooldown_ms = 700;
    bike_cooldown_ms = 900;
    warp_wait_ms = 8000;
    walk_up_ms = 2200;
    walk_cooldown_ms = 300;
    slate_a_presses = 4;
    slate_b_presses = 5;
  }

type reid_defaults = { threshold : float; search_min : int; search_max : int }

let reid_cfg = { threshold = 0.20; search_min = 50; search_max = 10_000 }
let rgb_max = 255

let fallback_home_tile : Switch.Home_screen.tile_color =
  { min = (0, 0, 0); max = (rgb_max, rgb_max, rgb_max) }

let log_line msg = Effects.show_log msg
let submit_presses cmds = ignore (Effects.submit cmds : Wire.batch_done)

let dismiss_dialog () =
  submit_presses
    [
      Wire.press ~hold_ms:timings.press_ms
        ~cooldown_ms:timings.dialog_cooldown_ms [ Wire.B ];
      Wire.press ~hold_ms:timings.press_ms
        ~cooldown_ms:timings.dialog_cooldown_ms [ Wire.B ];
    ]

let freeze_player () =
  dismiss_dialog ();
  submit_presses
    [
      Wire.press ~hold_ms:timings.press_ms
        ~cooldown_ms:timings.wheel_cooldown_ms [ Wire.Plus ];
      Wire.press ~hold_ms:timings.press_ms ~cooldown_ms:timings.bike_cooldown_ms
        [ Wire.Right ];
    ]

let repeat_press button count cooldown_ms =
  List.init count (fun _ ->
      Wire.press ~hold_ms:timings.press_ms ~cooldown_ms [ button ])

let enter_chamber () =
  dismiss_dialog ();
  Bdsp_actions.Overworld_actions.turn North;
  submit_presses
    (repeat_press Wire.A timings.slate_a_presses timings.slate_cooldown_ms
    @ repeat_press Wire.B timings.slate_b_presses timings.slate_cooldown_ms);
  Switch.Switch_presses.wait timings.warp_wait_ms;
  submit_presses
    [
      Wire.press ~hold_ms:timings.walk_up_ms
        ~cooldown_ms:timings.walk_cooldown_ms [ Wire.Up ];
    ];
  Bdsp_actions.Overworld_actions.turn South;
  freeze_player ();
  Ok ()

let walk_in () =
  dismiss_dialog ();
  Bdsp_actions.Overworld_actions.turn North;
  submit_presses
    [
      Wire.press ~hold_ms:timings.walk_up_ms
        ~cooldown_ms:timings.walk_cooldown_ms [ Wire.Up ];
    ];
  Ok ()

let prepare_for_trigger () =
  dismiss_dialog ();
  Bdsp_actions.Overworld_actions.turn North

let soft_reset_to_pedestal ~picture () =
  let ( let* ) = Result.bind in
  let* () =
    Switch.Game_entry.close_game ~log:log_line ~picture fallback_home_tile
  in
  let* () =
    Switch.Game_entry.start_game ~log:log_line ~picture ~game_slot:0
      ~user_slot:0 fallback_home_tile
  in
  Bdsp_actions.Game_entry.openedgame_to_ingame ~log:log_line ~picture ()

let recover_pedestal_seed ~picture ~eye ~timeout_s =
  Result.bind (ETC.target eye) (fun target ->
      let base = Pedestal_seed_finder.default_config ~picture ~target in
      Pedestal_seed_finder.run
        { base with timeout_seconds = float_of_int timeout_s })

let reid_config ~picture ~target ~base_state ~search_min ~search_max =
  let base =
    Bdsp_blink_rng.In_chamber_reidentifier.default_config ~picture ~target
      ~base_state
  in
  let bounds = { base.bounds with search_min; search_max } in
  { base with bounds; threshold = reid_cfg.threshold }

(* The final re-anchor: no longer than [timeout_seconds] (Trigger_wait's
   deadline) nor the default timeout; then [after_lock] (the late refinement)
   on the same eye subscription. *)
let reidentify_with_bounds ~picture ~target ~base_state ~search_min ~search_max
    ~timeout_seconds after_lock =
  let base = reid_config ~picture ~target ~base_state ~search_min ~search_max in
  Bdsp_blink_rng.In_chamber_reidentifier.run_then
    {
      base with
      timeout_seconds = Float.min base.timeout_seconds timeout_seconds;
    }
    after_lock

let reidentify_once ~picture ~base_state target =
  Bdsp_blink_rng.In_chamber_reidentifier.run
    (reid_config ~picture ~target ~base_state ~search_min:reid_cfg.search_min
       ~search_max:reid_cfg.search_max)

let reidentify_in_chamber ~picture ~eye ~base_state =
  Result.bind (ETC.target eye) (reidentify_once ~picture ~base_state)

let reidentify_quiet_0pk ~picture ~eye ~base_state ~npcs =
  Result.bind (ETC.target eye) (fun target ->
      Pedestal_seed_finder.reidentify_0pk ~picture ~target ~base_state ~npcs
        ~search_min:reid_cfg.search_min ~search_max:reid_cfg.search_max
        ~threshold:reid_cfg.threshold)

type frame_capture = { count : int; interval_s : int; ms_per_s : int }

let post_intro_frames = { count = 15; interval_s = 2; ms_per_s = 1000 }

let save_one_frame ~dir ~tag i =
  let sec = i * post_intro_frames.interval_s in
  let path =
    Filename.concat dir (Printf.sprintf "battle_%d_%02ds.png" tag sec)
  in
  ignore (Effects.save_frame path : int);
  if i + 1 < post_intro_frames.count then
    Switch.Switch_presses.wait
      (post_intro_frames.interval_s * post_intro_frames.ms_per_s)

let capture_frames_to ~picture dir =
  let tag = int_of_float (Effects.now ()) in
  let total_s = post_intro_frames.count * post_intro_frames.interval_s in
  log_line
    (Printf.sprintf "Saving %d battle frames (%ds) to %s (tag=%d)..."
       post_intro_frames.count total_s dir tag);
  let probes = Bdsp_readers.Battle_detector.probes ~picture in
  Effects.with_probes probes (fun () ->
      for i = 0 to post_intro_frames.count - 1 do
        save_one_frame ~dir ~tag i
      done)

let capture_post_intro_frames ~picture ~frame_dir () =
  match frame_dir with
  | None | Some "" -> ()
  | Some dir -> capture_frames_to ~picture dir

(* A shiny verdict's frame, kept for good in the run folder: run.json lists it
   and the disk cleanup keeps the folder (Effects.keep_run_frame). *)
let keep_shiny_frame ~species
    (reading : Bdsp_readers.Shiny_encounter_reader.reading) =
  if reading.verdict = Shiny then
    Option.iter
      (fun path -> log_line ("Kept the shiny's frame: " ^ path))
      (Effects.keep_run_frame ("shiny-" ^ species ^ "-encounter"))

let detect_shiny ~picture ~frame_dir ~species () =
  let reading = Bdsp_readers.Shiny_encounter_detector.detect ~picture () in
  keep_shiny_frame ~species reading;
  capture_post_intro_frames ~picture ~frame_dir ();
  reading

let trigger_with ~picture ~on_phase ~reidentify_with_bounds cfg anchor =
  Trigger_wait.run ~picture ~log:log_line ~wall_now_ms:Run_record.now_ms
    ~on_phase ~prepare_for_trigger ~walk_in ~reidentify_with_bounds cfg anchor

let no_reid_0pk ~search_min:_ ~search_max:_ ~timeout_seconds:_ _ =
  Error "unexpected 1PK re-anchor on 0PK anchor"

let trigger_chamber ~picture ~on_phase ~base_state cfg anchor target =
  let reidentify_with_bounds =
    reidentify_with_bounds ~picture ~target ~base_state
  in
  trigger_with ~picture ~on_phase ~reidentify_with_bounds cfg anchor

let trigger_encounter ~picture ~chamber_eye ~on_phase cfg anchor =
  match anchor with
  | Bdsp_blink_rng.Static_rng_trigger.Quiet_0pk _ ->
      trigger_with ~picture ~on_phase ~reidentify_with_bounds:no_reid_0pk cfg
        anchor
  | Bdsp_blink_rng.Static_rng_trigger.Chamber_1pk a ->
      Result.bind (ETC.target chamber_eye)
        (trigger_chamber ~picture ~on_phase ~base_state:a.base_state cfg anchor)

let live_game_steps ~picture ~frame_dir ~species ~pedestal_eye ~chamber_eye :
    WF.game_steps =
  {
    log = log_line;
    show_counters = Watch_report.counters;
    freeze_player;
    ready_eye =
      (fun place ->
        let eye =
          match place with
          | ETC.Pedestal -> pedestal_eye
          | ETC.Chamber -> chamber_eye
        in
        Result.map ignore (ETC.target eye));
    recover_pedestal_seed = recover_pedestal_seed ~picture ~eye:pedestal_eye;
    enter_chamber;
    walk_in;
    reidentify_quiet_0pk = reidentify_quiet_0pk ~picture ~eye:pedestal_eye;
    reidentify_in_chamber = reidentify_in_chamber ~picture ~eye:chamber_eye;
    trigger_encounter = trigger_encounter ~picture ~chamber_eye;
    detect_shiny = detect_shiny ~picture ~frame_dir ~species;
    soft_reset_to_pedestal = soft_reset_to_pedestal ~picture;
  }

let run_checked ~picture ~frame_dir (cfg : Opts.t) =
  let pedestal_eye =
    ETC.cut_on_first_use ~picture ~id:"bdsp_eye_player" ~place:ETC.Pedestal
  in
  let chamber_eye =
    ETC.cut_on_first_use ~picture ~id:"bdsp_eye_chamber" ~place:ETC.Chamber
  in
  let steps =
    live_game_steps ~picture ~frame_dir ~species:cfg.target.template.species
      ~pedestal_eye ~chamber_eye
  in
  WF.run ~steps cfg |> WF.outcome_to_result cfg

let run ~picture ~frame_dir ?(options = Run_options.none) () =
  match Opts.of_run_options options with
  | Error e -> (false, "bdsp.static_rng: invalid options: " ^ e)
  | Ok cfg -> run_checked ~picture ~frame_dir cfg

let run_action ~log ~picture ~options =
  let frame_dir = Bdsp_checkpoint_series.Static_rng_frame_dir.load () in
  let passed, line = run ~picture ~frame_dir ~options () in
  log line;
  if passed then Ok ()
  else Error (Engine_run.Failure.cause ~repeats:true "static_rng_failed" line)
