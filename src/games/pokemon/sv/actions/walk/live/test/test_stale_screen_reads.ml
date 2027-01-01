(* Live stale-frame reads through {!Sv_walk_live.Live_walk_and_talk}:
   1. {!Sv_walk.Lead_auto_heal}: the main menu closes after Minus onto ground
      whose bar pixel reads either olive-brown (fainted) or green (standing).
      {!Sv_walk.Lead_auto_heal.live_read_lead_card} reads the menu and the bar
      on the same frame, so it re-opens the menu instead of misreading ground;
      a single missed frame passes over to the next menu frame.
   2. {!Sv_walk.Overworld_menu.fly} / {!Sv_walk.Pokecenter_snap}: the map closes
      before icon probes are read (or while zoomed out), with a false-positive
      icon blob in the overworld. {!Sv_walk_live.Live_overworld} checks the map
      on the same frame as the icons, failing [map_failed] with no stick moves,
      no stray ZL/ZR, and no A in the overworld. *)

open OUnit2
open Matchers

let frame_ms = 33.
let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }
let recorded = Image_probe_fixtures.read_image_probes "ride_row_frames.jsonl"
let menu_standing = List.assoc "menu-riding" recorded
let ground = List.assoc "ground" recorded
let bar_id = "sv.main_menu_party0_bar"
let pc_id = "sv.map_pokecenter_icons"
let ft_id = "sv.map_fast_travel_icons"

let templates : Sv_walk_live.Live_overworld.templates =
  {
    north = "north";
    exit = "exit";
    rotate = "rotate";
    pokecenter = "pokecenter";
    fast_travel = "fast-travel";
    gym_ice = "gym-ice";
    objective_marker = "objective-marker";
    wild_ball = "wild-ball";
  }

let solid (r, g, b) =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = 1.; g = 1.; b = 1. } }

let with_probe id v probes = (id, v) :: List.remove_assoc id probes

(* Olive-brown ground at party0_bar reads as fainted without a menu check;
   green ground reads as standing. *)
let olive_ground = with_probe bar_id (solid (80., 86., 50.)) ground
let green_ground = with_probe bar_id (solid (34., 222., 31.)) ground
let menu_fainted = with_probe bar_id (solid (80., 86., 50.)) menu_standing

type menu_drop = Menu_stays | Menu_closes_once | Menu_misses_one_frame

type heal_game = {
  drop : menu_drop;
  field : (string * Wire.probe_result) list;
  card_after_heal : (string * Wire.probe_result) list;
  mutable frame : int;
  mutable menu_open : bool;
  mutable healed : bool;
  mutable closed_once : bool;
  mutable miss_at : int option;
  mutable pressed : Wire.button list;
}

let heal_probes g =
  if not g.menu_open then g.field
  else
    let open_now =
      match (g.drop, g.miss_at) with
      | Menu_misses_one_frame, Some at when g.frame = at -> false
      | _ -> true
    in
    if not open_now then g.field
    else if g.healed then g.card_after_heal
    else menu_fainted

let run_effect ~(now : unit -> float)
    ~(read : unit -> Effects.measurements option)
    ~(await : (Effects.measurements -> bool) -> int -> Effects.awaited)
    ~(submit : Wire.command list -> Wire.batch_done)
    ~(subscribe : Wire.probe_spec list -> string list) run =
  let effc : type a.
      a Effect.t -> ((a, 'b) Effect.Deep.continuation -> 'b) option =
   fun eff ->
    let answer : (unit -> a) option =
      match eff with
      | Effects.Now -> Some now
      | Effects.Read -> Some read
      | Effects.Await (pred, ms) -> Some (fun () -> await pred ms)
      | Effects.Submit cs -> Some (fun () -> submit cs)
      | Effects.Subscribe probes -> Some (fun () -> subscribe probes)
      | Effects.Unsubscribe ids -> Some (fun () -> ids)
      | Effects.Upload_template name -> Some (fun () -> name)
      | _ -> None
    in
    Option.map (fun f k -> Effect.Deep.continue k (f ())) answer
  in
  Effect.Deep.try_with run () { effc }

let run_heal ~drop ~field ~card_after_heal =
  let g =
    {
      drop;
      field;
      card_after_heal;
      frame = 0;
      menu_open = false;
      healed = false;
      closed_once = false;
      miss_at = None;
      pressed = [];
    }
  in
  let now () = float_of_int g.frame *. frame_ms in
  let advance ms =
    g.frame <- g.frame + max 1 (int_of_float (ceil (ms /. frame_ms)))
  in
  let measure () : Effects.measurements =
    { seq = g.frame; t_ms = now (); probes = heal_probes g }
  in
  let rec await pred ~until : Effects.awaited =
    let m = measure () in
    if pred m then Holds m
    else if now () >= until then Timeout
    else (
      advance frame_ms;
      await pred ~until)
  in
  let press button =
    g.pressed <- g.pressed @ [ button ];
    match button with
    | Wire.X -> g.menu_open <- true
    | Wire.B -> g.menu_open <- false
    | Wire.Minus ->
        g.healed <- true;
        if g.drop = Menu_misses_one_frame then g.miss_at <- Some (g.frame + 2)
    | _ -> ()
  in
  let submit cs =
    List.iter
      (function
        | Wire.Wait { wait_ms } -> advance (float_of_int wait_ms)
        | Press { buttons; hold_ms; cooldown_ms; _ } ->
            List.iter press buttons;
            advance (float_of_int (hold_ms + cooldown_ms)))
      cs;
    { Wire.batch_id = "b"; seq = g.frame; t_ms = now () }
  in
  let subscribe (probes : Wire.probe_spec list) =
    advance frame_ms;
    List.map (fun (p : Wire.probe_spec) -> p.id) probes
  in
  let play steps =
    let menu = Sv_walk.Walk_and_talk_steps.menu_steps steps ~name:"heal" in
    let read_screen () =
      let s = menu.read_screen () in
      if
        s.menu_open && g.healed && g.drop = Menu_closes_once
        && not g.closed_once
      then (
        g.closed_once <- true;
        g.menu_open <- false);
      s
    in
    Sv_walk.Lead_auto_heal.run
      {
        menu = { menu with read_screen };
        move_to_lead_card = (fun () -> Ok ());
        read_lead_card = steps.read_lead_card;
      }
  in
  let res =
    run_effect ~now
      ~read:(fun () -> Some (measure ()))
      ~await:(fun pred ms -> await pred ~until:(now () +. float_of_int ms))
      ~submit ~subscribe
      (fun () ->
        Sv_walk_live.Live_walk_and_talk.run
          ~delays:Sv_motion.Loop_delays.on_console ~picture ~log:ignore
          templates play)
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  (res, g.pressed)

let buttons_printer bs = String.concat " " (List.map Wire.string_of_button bs)

let test_heal_stays_open_standing _ =
  let res, pressed =
    run_heal ~drop:Menu_stays ~field:olive_ground ~card_after_heal:menu_standing
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that pressed (equal_to ~printer:buttons_printer [ Wire.X; Minus; B ])

let test_heal_olive_ground_reopens _ =
  let res, pressed =
    run_heal ~drop:Menu_closes_once ~field:olive_ground
      ~card_after_heal:menu_standing
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that pressed
    (equal_to ~printer:buttons_printer [ Wire.X; Minus; X; B ])

let test_heal_green_ground_reopens_and_catches_faint _ =
  let res, pressed =
    run_heal ~drop:Menu_closes_once ~field:green_ground
      ~card_after_heal:menu_fainted
  in
  assert_that res (is_error_and_holds (equal_to "lead_fainted"));
  assert_that pressed (equal_to ~printer:buttons_printer [ Wire.X; Minus; X ])

let test_heal_misses_one_frame_reads_next _ =
  let res, pressed =
    run_heal ~drop:Menu_misses_one_frame ~field:olive_ground
      ~card_after_heal:menu_standing
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that pressed (equal_to ~printer:buttons_printer [ Wire.X; Minus; B ])

(* Map icon fixtures: a Pokémon Center blob or a fast-travel blob at (960, 540)
   or shifted east by 30 px (990, 540), plus a map frame with exit matched and
   a place menu with Fly here. *)
let pc_blob ~x ~y : Wire.Blob_find.blob =
  {
    x = x -. 18.;
    y = y -. 18.;
    w = 36.;
    h = 36.;
    fill = 0.49;
    stray = None;
    score = Some 20.;
    overlap = None;
    ground = None;
    filter = 0;
  }

let ft_blob ~x ~y : Wire.Blob_find.blob =
  {
    x = x -. 11.5;
    y = y -. 10.5;
    w = 23.;
    h = 21.;
    fill = 0.30;
    stray = None;
    score = Some 20.;
    overlap = None;
    ground = None;
    filter = 0;
  }

let map_exit_on = Wire.Template_match { score = 0.02; x = 0.8; y = 0.14 }
let map_exit_off = Wire.Template_match { score = 0.60; x = 0.8; y = 0.14 }
let white = solid (240., 240., 240.)
let yellow_share fraction = Wire.Color_count { fraction; mean = None }

let map_probes ~exit ~icons =
  ("sv.map_exit", exit)
  :: ("sv.map_rotate", map_exit_off)
  :: ("sv.map_footer", solid (45., 78., 87.))
  :: icons

let place_menu_probes =
  [
    ("sv.map_exit", map_exit_off);
    ("sv.map_place_menu_middle", white);
    ("sv.map_place_menu_top", white);
    ("sv.map_place_menu_bottom", white);
    ("sv.map_place_menu_bar", yellow_share 1.);
    ("sv.map_place_menu_under_bar", yellow_share 0.);
  ]

type map_stage = Field | On_map | Place_menu | Confirm_prompt
type map_drop = Map_stays | Map_closes_on_read of int | Map_misses_one_frame

type fly_game = {
  flypoint : Sv_rules.Fly_route.flypoint;
  drop : map_drop;
  mutable frame : int;
  mutable stage : map_stage;
  mutable icon_x : float;
  mutable icon_subscribes : int;
  mutable close_after_frame : int option;
  mutable miss_frame : int option;
  mutable pressed : Wire.button list;
  mutable sticks : int;
}

let icon_probes g ~on_map =
  match (g.flypoint, on_map, g.drop) with
  | Pokecenter, true, Map_closes_on_read 2 when g.icon_subscribes = 1 ->
      [ (pc_id, Wire.Find { blobs = [] }) ]
  | Pokecenter, _, _ ->
      [ (pc_id, Wire.Find { blobs = [ pc_blob ~x:g.icon_x ~y:540. ] }) ]
  | Fast_travel, _, _ ->
      [
        (pc_id, Wire.Find { blobs = [] });
        (ft_id, Wire.Find { blobs = [ ft_blob ~x:g.icon_x ~y:540. ] });
      ]

let fly_probes g =
  let map_hidden =
    match (g.close_after_frame, g.miss_frame) with
    | Some at, _ when g.frame > at -> true
    | _, Some at when g.frame = at -> true
    | _ -> false
  in
  match g.stage with
  | On_map when not map_hidden ->
      map_probes ~exit:map_exit_on ~icons:(icon_probes g ~on_map:true)
  | On_map ->
      map_probes ~exit:map_exit_off ~icons:(icon_probes g ~on_map:false)
      @ ground
  | Place_menu -> place_menu_probes
  | Confirm_prompt -> [ ("sv.map_exit", map_exit_off) ]
  | Field -> ground

let fly_route flypoint : Sv_rules.Fly_route.t =
  {
    switch_to = None;
    east_px = 0.;
    north_px = 0.;
    pulses = [];
    snap_to = flypoint;
  }

let run_fly ~flypoint ~drop =
  let g =
    {
      flypoint;
      drop;
      frame = 0;
      stage = Field;
      icon_x = 990.;
      icon_subscribes = 0;
      close_after_frame = None;
      miss_frame = None;
      pressed = [];
      sticks = 0;
    }
  in
  let now () = float_of_int g.frame *. frame_ms in
  let advance ms =
    g.frame <- g.frame + max 1 (int_of_float (ceil (ms /. frame_ms)))
  in
  let measure () : Effects.measurements =
    { seq = g.frame; t_ms = now (); probes = fly_probes g }
  in
  let rec await pred ~until : Effects.awaited =
    let m = measure () in
    if pred m then Holds m
    else if now () >= until then Timeout
    else (
      advance frame_ms;
      await pred ~until)
  in
  let press button =
    g.pressed <- g.pressed @ [ button ];
    match (g.stage, button) with
    | Field, Wire.Y -> g.stage <- On_map
    | On_map, Wire.A -> g.stage <- Place_menu
    | Place_menu, Wire.A -> g.stage <- Confirm_prompt
    | Confirm_prompt, Wire.A -> g.stage <- Field
    | _ -> ()
  in
  let submit cs =
    List.iter
      (function
        | Wire.Wait { wait_ms } -> advance (float_of_int wait_ms)
        | Press { buttons; left_stick; hold_ms; cooldown_ms; _ } ->
            if Option.is_some left_stick then (
              g.sticks <- g.sticks + 1;
              g.icon_x <- 960.);
            List.iter press buttons;
            advance (float_of_int (hold_ms + cooldown_ms)))
      cs;
    { Wire.batch_id = "b"; seq = g.frame; t_ms = now () }
  in
  let subscribe (probes : Wire.probe_spec list) =
    let ids = List.map (fun (p : Wire.probe_spec) -> p.id) probes in
    advance frame_ms;
    if List.mem pc_id ids || List.mem ft_id ids then (
      g.icon_subscribes <- g.icon_subscribes + 1;
      match g.drop with
      | Map_closes_on_read n when g.icon_subscribes = n ->
          g.close_after_frame <- Some g.frame
      | Map_misses_one_frame when g.icon_subscribes = 1 ->
          g.miss_frame <- Some (g.frame + 1)
      | _ -> ());
    ids
  in
  let play steps =
    Sv_walk.Overworld_menu.fly
      (Sv_walk.Walk_and_talk_steps.menu_steps steps ~name:"fly")
      ~zoom:Keep_zoom ~route:(fly_route flypoint)
  in
  let res =
    run_effect ~now
      ~read:(fun () -> Some (measure ()))
      ~await:(fun pred ms -> await pred ~until:(now () +. float_of_int ms))
      ~submit ~subscribe
      (fun () ->
        Sv_walk_live.Live_walk_and_talk.run
          ~delays:Sv_motion.Loop_delays.on_console ~picture ~log:ignore
          templates play)
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  (res, g.pressed, g.sticks)

let test_fly_stays_open_snaps_and_flies _ =
  let res, pressed, sticks = run_fly ~flypoint:Pokecenter ~drop:Map_stays in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that sticks (equal_to ~printer:string_of_int 1);
  assert_that pressed (equal_to ~printer:buttons_printer [ Wire.Y; A; A; A ])

let test_fly_closed_map_pokecenter_no_move _ =
  let res, pressed, sticks =
    run_fly ~flypoint:Pokecenter ~drop:(Map_closes_on_read 1)
  in
  assert_that res (is_error_and_holds (equal_to "map_failed"));
  assert_that sticks (equal_to ~printer:string_of_int 0);
  assert_that pressed (equal_to ~printer:buttons_printer [ Wire.Y ])

let test_fly_closed_map_fast_travel_no_move _ =
  let res, pressed, sticks =
    run_fly ~flypoint:Fast_travel ~drop:(Map_closes_on_read 1)
  in
  assert_that res (is_error_and_holds (equal_to "map_failed"));
  assert_that sticks (equal_to ~printer:string_of_int 0);
  assert_that pressed (equal_to ~printer:buttons_printer [ Wire.Y ])

let test_fly_misses_one_frame_snaps_and_flies _ =
  let res, pressed, sticks =
    run_fly ~flypoint:Pokecenter ~drop:Map_misses_one_frame
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that sticks (equal_to ~printer:string_of_int 1);
  assert_that pressed (equal_to ~printer:buttons_printer [ Wire.Y; A; A; A ])

let test_fly_closed_while_zoomed_out_no_zr _ =
  let res, pressed, sticks =
    run_fly ~flypoint:Pokecenter ~drop:(Map_closes_on_read 2)
  in
  assert_that res (is_error_and_holds (equal_to "map_failed"));
  assert_that sticks (equal_to ~printer:string_of_int 0);
  assert_that pressed (equal_to ~printer:buttons_printer [ Wire.Y; ZL ])

let () =
  run_test_tt_main
    ("SV live stale screen reads"
    >::: [
           "auto heal: menu stays open, reads standing and exits with B"
           >:: test_heal_stays_open_standing;
           "auto heal: menu closes onto olive ground, re-opens and succeeds"
           >:: test_heal_olive_ground_reopens;
           "auto heal: menu closes onto green ground, re-opens and fails faint"
           >:: test_heal_green_ground_reopens_and_catches_faint;
           "auto heal: one missed menu frame reads the next without X"
           >:: test_heal_misses_one_frame_reads_next;
           "fly: map stays open, snaps onto Center and flies"
           >:: test_fly_stays_open_snaps_and_flies;
           "fly: map closes before Center snap: map_failed, no stick or ZL/A"
           >:: test_fly_closed_map_pokecenter_no_move;
           "fly: map closes before fast-travel snap: map_failed, no stick/ZL/A"
           >:: test_fly_closed_map_fast_travel_no_move;
           "fly: one missed map frame reads icons on the next and flies"
           >:: test_fly_misses_one_frame_snaps_and_flies;
           "fly: map closes while zoomed out: map_failed, no ZR or A"
           >:: test_fly_closed_while_zoomed_out_no_zr;
         ])
