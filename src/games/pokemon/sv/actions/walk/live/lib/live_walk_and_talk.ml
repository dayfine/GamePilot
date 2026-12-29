open Sv_readers
open Live_minimap_position

let menu_shown m = Main_menu.cursor m <> None || Menu_highlight.shown m

let screen_of m : Sv_walk.Walk_and_talk.screen =
  {
    menu_open = menu_shown m;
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
  Option.fold ~none:Sv_walk.Walk_and_talk.nothing ~some:screen_of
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

(* A new frame that shows the main menu, waited for as {!Switch.Fresh_frame}
   waits, else the latest one: a frame that misses the menu is passed over. *)
let menu_frame () =
  let t0 = Effects.now () in
  match
    Effects.await ~timeout_ms:Switch.Fresh_frame.wait_ms
      (fun (m : Effects.measurements) -> m.t_ms > t0 && menu_shown m)
  with
  | Holds m -> Some m
  | Timeout -> Effects.read ()

(* The ride row on a frame that shows the menu too: the menu can close by
   itself once seen, and the strip then holds the ground. The row's probe only
   while a travel change reads it: walks' recorded wire logs hold none. *)
let read_ride_live ~picture () =
  Option.bind
    (Effects.with_probes (Ride_indicator.probes ~picture) menu_frame)
    (fun m -> if menu_shown m then Ride_indicator.read m else None)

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
let race_battle_live ~picture cs ~stop =
  let frame (m : Effects.measurements) : Sv_walk.Walk_and_talk_steps.raced_frame
      =
    { screen = screen_of m; measured = m; battle_slot = Battle_menu.read m }
  in
  Effects.with_probes (Battle_menu.probes ~picture) (fun () ->
      match Effects.race cs ~stop:(fun m -> stop (frame m)) with
      | Effects.Stopped _ -> true
      | Effects.Finished _ -> false)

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

let race_live cs ~stop =
  match Effects.race cs ~stop:(fun m -> stop (screen_of m)) with
  | Effects.Stopped _ -> true
  | Effects.Finished _ -> false

let no_routes ~route _ = Live_place_route.not_read ~route

let run ?(memory = memory ()) ?(listeners = []) ?(with_way = no_routes) ~delays
    ~picture ~log t play =
  let cache = Hashtbl.create 4 in
  let last_pos = ref None and last_map = ref None in
  let floor = ref Settled_floor.start in
  let steps : Sv_walk.Walk_and_talk.game_steps =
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
      move_to_lead_card = Sv_walk.Lead_auto_heal.live_move_to_lead_card;
      read_lead_fainted = Sv_walk.Lead_auto_heal.live_read_lead_fainted;
      last_flee = (fun () -> memory.last_flee_ms);
      record_flee = (fun ms -> memory.last_flee_ms <- Some ms);
      minimap_unlocked = (fun () -> memory.minimap_unlocked);
      record_minimap_unlocked = (fun () -> memory.minimap_unlocked <- true);
      delays;
      submit = (fun cs -> ignore (Effects.submit cs : Wire.batch_done));
      queue = Effects.queue;
      wait_until;
      race = race_live;
      race_battle = race_battle_live ~picture;
      race_dodging = Live_dodge_race.race ~listeners ~picture ~screen_of ~floor;
      with_way;
      race_corridor = race_corridor_live ~picture;
      on_land = on_land_live cache;
      now = Effects.now;
      log;
    }
  in
  holding_probes ~picture t (fun () -> play steps)

let olive_steps (steps : Sv_walk.Walk_and_talk.game_steps) ~name :
    Sv_walk.Olive_roll.game_steps =
  {
    read_olive =
      (fun () -> Option.bind (Effects.read ()) Sv_readers.Olive_detector.read);
    read_overworld = (fun () -> (steps.read_screen ()).overworld);
    face = Sv_walk.Walk_and_talk.face_heading steps ~name;
    submit = steps.submit;
    log = steps.log;
  }

let olive_roll steps ~picture ~name =
  Effects.with_probes (Sv_readers.Olive_detector.probes ~picture) (fun () ->
      Sv_walk.Olive_course.run (olive_steps steps ~name))

(* A save that works sends what it always did, so recorded replays match. *)
let end_save ~delays ~picture ~log t () =
  let save = Sv_actions.Live_tutorial_save.run ~picture ~log in
  let clear steps =
    Sv_walk.Walk_wild_battle.clear
      (Sv_walk.Walk_and_talk.battle_steps steps ~name:"end save")
  in
  match save () with
  | Ok () -> Ok ()
  | Error _ as failed -> (
      match run ~delays ~picture ~log t clear with
      | Ok () -> save ()
      | Error _ -> failed)
