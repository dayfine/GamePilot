open Sv_readers
open Live_minimap_position

let screen_of m : Walk_and_talk.screen =
  {
    menu_open = Main_menu.cursor m <> None || Menu_highlight.shown m;
    dialog = Dialog_box.read m;
    grey_box = Dialog_box.grey_box m;
    overworld = Overworld.shown m;
    yes_no = Yes_no.read m <> Yes_no.Not_shown;
    map = Map_screen.read m;
    map_region = Map_region.read m;
    place_menu = Map_place_menu.read m;
    north = Radar_north.read m;
  }

let read_screen () =
  Option.fold ~none:Walk_and_talk.nothing ~some:screen_of
    (Switch.Fresh_frame.read ())

let probes ~picture (t : Live_overworld.templates) =
  Main_menu.probes ~picture @ Yes_no.probes ~picture
  @ Dialog_box.probes ~picture @ Overworld.probes ~picture
  @ Map_screen.probes ~picture
      ~exit:(Effects.upload_template t.exit)
      ~rotate:(Effects.upload_template t.rotate)
  @ Radar_north.probes ~picture ~template:(Effects.upload_template t.north)
  @ Menu_highlight.probes ~picture

let holding_probes ~picture t f = Effects.with_probes (probes ~picture t) f

type memory = {
  position : Live_minimap_position.memory;
  mutable last_flee_ms : float option;
  mutable minimap_unlocked : bool;
}

let memory () =
  {
    position = Live_minimap_position.memory ();
    last_flee_ms = None;
    minimap_unlocked = false;
  }

(* One reader on a fresh frame, its probes held only for that read. *)
let fresh_read probes read =
  Option.bind (Effects.with_probes probes Switch.Fresh_frame.read) read

let read_battle_slot_live ~picture () =
  fresh_read (Battle_menu.probes ~picture) Battle_menu.read

let read_move_slot_live ~picture () =
  fresh_read (Battle_move_menu.probes ~picture) Battle_move_menu.read

(* The prompt's probes only on a battle screen no other reader knows: walks'
   recorded wire logs hold none. *)
let read_next_pokemon_prompt_live ~picture () =
  fresh_read (Next_pokemon_prompt.probes ~picture) Next_pokemon_prompt.read

(* The icons' probe only while a fly reads them: walks' recorded wire logs
   hold none. *)
let read_pokecenter_icons_live ~picture (t : Live_overworld.templates) () =
  let probes =
    Map_pokecenter_icons.probes ~picture
      ~template:(Effects.upload_template t.pokecenter)
  in
  Effects.with_probes probes (fun () -> Switch.Fresh_frame.read ())
  |> Option.fold ~none:[] ~some:Map_pokecenter_icons.read

(* The map window's probe only while a fly measures its move: walks' recorded
   wire logs hold none. *)
let read_map_window_live ~picture () =
  fresh_read (Map_shift.probes ~picture) Map_shift.read

(* The ride row's probe only while a travel change reads it: walks' recorded
   wire logs hold none. *)
let read_ride_live ~picture () =
  fresh_read (Ride_indicator.probes ~picture) Ride_indicator.read

(* Orthworm's probe only while a walk's end looks for it. *)
let read_orthworm_live ~picture () =
  fresh_read (Orthworm_in_sight.probes ~picture) (fun m ->
      Some (Orthworm_in_sight.shown m))
  |> Option.value ~default:false

(* The Gym icon's probe only while a walk's end steers by it. *)
let read_gym_icon_live ~picture (t : Live_overworld.templates) () =
  let template = Effects.upload_template t.gym_ice in
  fresh_read (Minimap_gym_icon.probes ~picture ~template) Minimap_gym_icon.read

(* The objective marker's probe only while a walk's end steers by it. *)
let read_objective_marker_live ~picture (t : Live_overworld.templates) () =
  let template = Effects.upload_template t.objective_marker in
  fresh_read
    (Minimap_objective_marker.probes ~picture ~template)
    Minimap_objective_marker.read

(* The ball button's probe only at a battle menu a walk's end met. *)
let read_wild_ball_live ~picture (t : Live_overworld.templates) () =
  let template = Effects.upload_template t.wild_ball in
  fresh_read (Wild_ball_button.probes ~picture ~template) (fun m ->
      Some (Wild_ball_button.shown m))
  |> Option.value ~default:false

(* The menu's probes only while a [talk_refusing_choice] reads it: walks'
   recorded wire logs hold none. *)
let read_talk_menu_live ~picture () =
  fresh_read (Talk_menu.probes ~picture) (fun m ->
      Some (Talk_menu.on_top_row m))
  |> Option.value ~default:false

(* The battle menu's probes only while timed sticks with a [wild_move] or a
   [wild] race it: walks' recorded wire logs hold none. *)
let raced_frame (m : Effects.measurements) : Walk_and_talk_steps.raced_frame =
  { screen = screen_of m; t_ms = m.t_ms; battle_slot = Battle_menu.read m }

let stopped = function Effects.Stopped _ -> true | Effects.Finished _ -> false

let race_battle_live ~picture cs ~stop =
  Effects.with_probes (Battle_menu.probes ~picture) (fun () ->
      stopped (Effects.race cs ~stop:(fun m -> stop (raced_frame m))))

(* The battle menu's and the meadow Pokémon's probes only while timed sticks
   with a [dodge_pokemon] race them. *)
let landmark_assets = "src/games/pokemon/sv/assets/landmarks/"

(* A followed landmark's probes and reader; none when its template does not
   load, so the walk goes on unfollowed. *)
let template_watch ~picture (landmark : Camera_aim.landmark) =
  match Repo_io.Repo_files.read_bytes (landmark_assets ^ landmark.template) with
  | Error _ -> None
  | Ok template_png ->
      Result.to_option
        (Switch.Landmark_aim.watch ~picture ~template_png landmark)

(* The station's huts are followed by colour: one sighting, as wide as the
   landmark's template and as sure as a match can be. *)
let huts_sighting ~width_px x : Camera_aim.sighting =
  { scale = 1.; left_px = x - (width_px / 2); width_px; score = 1. }

let huts_watch ~picture ~width_px : Switch.Landmark_aim.watch =
  let module Huts = Sv_readers.Station_huts in
  {
    probes = Huts.probes ~picture;
    read =
      (fun m ->
        Option.to_list (Option.map (huts_sighting ~width_px) (Huts.centre_x m)));
  }

(* The station huts' template as it is in the repo. *)
let huts_width_px = 435

let landmark_watch ~picture (landmark : Camera_aim.landmark) =
  match landmark.matcher with
  | Colour_reader -> Reader_landmark.watch ~picture landmark
  | Colour_mse _ | Grey_ncc _ ->
      if landmark.template = Sv_readers.Station_huts.template then
        Some (huts_watch ~picture ~width_px:huts_width_px)
      else template_watch ~picture landmark

(* A key-frame gate's probe; none when a reference does not load, so the walk
   runs out its sticks and fails [keyframe_not_reached]. *)
let keyframe_watch gate = Result.to_option (Keyframe_watch.watch gate)

let corridor_stall_state = Live_corridor.create ()

let race_meadow_live ~picture ~log ?(started = ignore) ?follow ?keyframe ?corridor
    ?stalled ?far_band ~ground cs ~stop =
  let watch = Option.bind follow (landmark_watch ~picture) in
  let keyframes = Option.bind keyframe keyframe_watch in
  let corridor_st = Option.map (fun s -> (corridor_stall_state, s)) corridor in
  let stall_escape = ref None in
  let seen m =
    match watch with
    | Some (w : Switch.Landmark_aim.watch) -> w.read m
    | None -> []
  in
  let stop (m : Effects.measurements) =
    let rf = raced_frame m in
    (if rf.screen.overworld then (
       (match far_band with
       | Some cell ->
           Option.iter (fun fb -> cell := Some fb) (Sv_readers.Far_band.read m)
       | None -> ());
       match corridor_st with
       | Some (cs_st, surface) -> (
           match Live_corridor.check_stall cs_st surface ~t_ms:m.t_ms m with
           | Some (held_ms, open_dir) ->
               stall_escape := Some (held_ms, open_dir)
           | None -> ())
       | None -> ()));
    if Option.is_some !stall_escape then true
    else
      stop rf
        {
          (* The herd reader alone. Meadow_pale_pokemon is left out until it
             passes a friends-only leg: replayed on run 99.30's first leg it saw
             flowers, the station's paving and the friends' clothes in 76 of
             135 frames, and the walk would have turned on 53. *)
          Dodge_sticks.pokemon =
            (match corridor with
            | Some Sv_rules.Walk_args.Cave_stone ->
                Overworld_pokemon.sightings m
                @ Overworld_pokemon.cave_sightings m
            | _ -> Overworld_pokemon.sightings m);
          landmark = seen m;
          ground =
            (if ground then Some (Sv_readers.Ground_ahead.read m) else None);
          marks = Sv_readers.Alert_mark.marks m;
          curious = Sv_readers.Curious_mark.marks m;
          rocks =
            Option.fold ~none:[]
              ~some:(fun s -> Live_corridor.read_rocks s m)
              corridor;
          keyframe =
            Option.bind keyframes (fun (k : Keyframe_watch.watch) -> k.read m);
          corridor =
            Option.map (fun s -> Live_corridor.read_surface s m) corridor;
        }
  in
  let lanes = if ground then Sv_readers.Ground_ahead.probes ~picture else [] in
  let corridor_ps =
    Option.fold ~none:[] ~some:(Live_corridor.probes ~picture) corridor
  in
  let followed = match watch with Some w -> w.probes | None -> [] in
  let followed =
    match keyframes with Some k -> followed @ k.probes | None -> followed
  in
  Effects.with_probes
    (Battle_menu.probes ~picture
    @ Overworld_pokemon.probes ~picture
    @ Sv_readers.Alert_mark.probes ~picture
    @ Sv_readers.Curious_mark.probes ~picture
    @ followed @ lanes @ corridor_ps)
    (fun () ->
      started (Effects.now ());
      let res = stopped (Effects.race cs ~stop) in
      (match !stall_escape with
      | Some (held_ms, open_dir) ->
          log
            (Printf.sprintf
               "SV corridor: stalled %d ms, escaping %s"
               held_ms
               (if open_dir >= 0. then "right" else "left"));
          let lstep x y hold_ms =
            match Wire.stick x y with
            | Ok s -> Some (Wire.press ~left_stick:s ~hold_ms ~cooldown_ms:0 [])
            | Error _ -> None
          and rstep x hold_ms =
            match Wire.stick x 0. with
            | Ok s -> Some (Wire.press ~right_stick:s ~hold_ms ~cooldown_ms:0 [])
            | Error _ -> None
          in
          let escape =
            List.filter_map Fun.id
              [
                lstep 0. (-1.) 500;
                rstep open_dir 250;
                lstep (open_dir *. 0.7) 0.7 1000;
              ]
          in
          ignore (Effects.submit escape : Wire.batch_done);
          Option.iter (fun r -> r := None) stalled
      | None -> ());
      res)

(* The corridor's probes only while a ["stay_centred"] walk's leg holds:
   other walks' recorded wire logs hold none. *)
let race_corridor_live ~picture cs ~stop =
  let stop_at (m : Effects.measurements) =
    stop (screen_of m) (Minimap_corridor.read m)
  in
  Effects.with_probes (Minimap_corridor.probes ~picture) (fun () ->
      match Effects.race cs ~stop:stop_at with
      | Effects.Stopped _ -> true
      | Effects.Finished _ -> false)

(* The frames up to daemon time [t]: a frame at or past it, or [t] passed. *)
let wait_until t =
  let ms = int_of_float (t -. Effects.now ()) in
  if ms > 0 then
    ignore
      (Effects.await ~timeout_ms:ms (fun (m : Effects.measurements) ->
           m.t_ms >= t)
        : Effects.awaited)

let run ?(memory = memory ()) ~picture ~log t play =
  let cache = Hashtbl.create 4 in
  let last_pos = ref None and last_map = ref None in
  let steps : Walk_and_talk.game_steps =
    {
      read_screen;
      read_position =
        read_position_live ~log ~picture ~memory:memory.position cache last_map
          last_pos;
      read_map_position = read_map_position_live ~log ~picture cache;
      read_north_by_map =
        read_north_by_map_live ~picture cache last_map last_pos;
      read_battle_slot = read_battle_slot_live ~picture;
      read_move_slot = read_move_slot_live ~picture;
      read_next_pokemon_prompt = read_next_pokemon_prompt_live ~picture;
      level_up = Sv_actions.Live_battle_level_up.game_steps ~picture ~log;
      read_pokecenter_icons = read_pokecenter_icons_live ~picture t;
      read_fast_travel_icons = Live_overworld.read_fast_travel_icons ~picture t;
      read_map_window = read_map_window_live ~picture;
      read_ride = read_ride_live ~picture;
      read_orthworm = read_orthworm_live ~picture;
      read_gym_icon = read_gym_icon_live ~picture t;
      read_objective_marker = read_objective_marker_live ~picture t;
      read_wild_ball = read_wild_ball_live ~picture t;
      read_talk_menu = read_talk_menu_live ~picture;
      move_to_lead_card = Lead_auto_heal.live_move_to_lead_card;
      read_lead_fainted = Lead_auto_heal.live_read_lead_fainted;
      last_flee = (fun () -> memory.last_flee_ms);
      record_flee = (fun ms -> memory.last_flee_ms <- Some ms);
      minimap_unlocked = (fun () -> memory.minimap_unlocked);
      record_minimap_unlocked = (fun () -> memory.minimap_unlocked <- true);
      submit = (fun cs -> ignore (Effects.submit cs : Wire.batch_done));
      queue = Effects.queue;
      wait_until;
      race =
        (fun cs ~stop ->
          match Effects.race cs ~stop:(fun m -> stop (screen_of m)) with
          | Effects.Stopped _ -> true
          | Effects.Finished _ -> false);
      race_battle = race_battle_live ~picture;
      race_meadow = race_meadow_live ~picture ~log;
      race_corridor = race_corridor_live ~picture;
      on_land = on_land_live cache;
      now = Effects.now;
      log;
    }
  in
  holding_probes ~picture t (fun () -> play steps)

let olive_steps (steps : Walk_and_talk.game_steps) ~name : Olive_roll.game_steps
    =
  {
    read_olive =
      (fun () -> Option.bind (Effects.read ()) Sv_readers.Olive_detector.read);
    read_overworld = (fun () -> (steps.read_screen ()).overworld);
    face = Walk_and_talk.face_heading steps ~name;
    submit = steps.submit;
    log = steps.log;
  }

let olive_roll steps ~picture ~name =
  Effects.with_probes (Sv_readers.Olive_detector.probes ~picture) (fun () ->
      Olive_course.run (olive_steps steps ~name))

(* A save that works sends what it always did, so recorded replays match. *)
let end_save ~picture ~log t () =
  let save = Sv_actions.Live_tutorial_save.run ~picture ~log in
  let clear steps =
    Walk_wild_battle.clear (Walk_and_talk.battle_steps steps ~name:"end save")
  in
  match save () with
  | Ok () -> Ok ()
  | Error _ as failed -> (
      match run ~picture ~log t clear with
      | Ok () -> save ()
      | Error _ -> failed)
