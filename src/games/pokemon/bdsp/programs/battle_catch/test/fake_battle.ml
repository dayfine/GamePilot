(* Stand-in battle screens driven by controller input. The scenario supplies
   effects of a turn only after the correct action is used.

   A battle ends as BDSP's do (PokemonBDSP_BasicCatcher.cpp's order): a catch
   shows the caught dialog, the party's EXP panel, then the caught Pokémon's
   blue screen with its nickname prompt (A there is Yes, which opens the
   keyboard: the fake fails), then black; a foe that faints shows its faint
   dialog, the EXP panel, then black. *)

type action =
  | Move of int * int
  | Change of int
  | Send_in of int
  | Medicine of int * string
  | Throw of string

type turn_effect =
  | Foe_hp of int
  | Rest
  | Aqua_ring
  | Sleep
  | Wake
  | Paralyze
  | Cure
  | Player_hp of int
  | Faint
  | Caught
  | Foe_faints

type screen =
  | Battle of int
  | Fight of int
  | Party of int
  | Switch of int
  | Forced_party of int
  | Forced_switch of int
  | Bag
  | Medicine_item
  | Medicine_target of float
  | Balls
  | Forced_prompt
  | Dialog
  | Fade
  | Overworld
  | End_dialog
  | Exp_panel
  | Nickname_prompt

type t = {
  mutable screen : screen;
  party : int array;
  hp : int array;
  moves : int array;
  mutable foe_hp : int;
  mutable sleeping : bool;
  mutable paralyzed : bool;
  mutable aqua_ring : bool;
  carousel : Fake_carousel.t;
  mutable fade_started : float;
  mutable now : float;
  mutable turns : (action * turn_effect list) list;
  mutable hud_slide_ms : float;
  mutable menu_since : float option;
  mutable bag : Fake_bag.t;
  mutable no_pp : (int * int) list;
      (** [(party slot, move slot)] with no PP left: A on one does nothing. *)
  mutable caught : bool;  (** The battle ends in a catch, not a faint. *)
  mutable nickname_declined : bool;  (** B answered the nickname prompt. *)
}

let active state = state.party.(0)

(* 160 HP gives Aqua Ring an exact 10 HP tick. The HUD fixture still
   provides the ten HP samples that the real reader consumes. *)
let max_foe_hp = 160
let hp_samples = 10

let open_battle ?(lead = 1) ?rows ?(foe_hp = max_foe_hp) ?(paralyzed = false)
    ?(bag = Fake_bag.make Fake_bag.console_a)
    ?(carousel = Fake_carousel.make Fake_carousel.console_a) ?(no_pp = []) ~row
    turns =
  let party = Array.init 6 (fun i -> i + 1) in
  party.(0) <- lead;
  party.(lead - 1) <- 1;
  Option.iter (List.iteri (fun i slot -> party.(i) <- slot)) rows;
  {
    screen = Battle row;
    party;
    hp = Array.make 6 10;
    moves = Array.make 6 1;
    foe_hp;
    sleeping = false;
    paralyzed;
    aqua_ring = false;
    carousel;
    fade_started = 0.;
    now = 0.;
    turns;
    hud_slide_ms = 0.;
    menu_since = None;
    bag;
    no_pp;
    caught = false;
    nickname_declined = false;
  }

let describe = function
  | Move (party, move) -> Printf.sprintf "slot %d uses move %d" party move
  | Change slot -> Printf.sprintf "switch to slot %d" slot
  | Send_in slot -> Printf.sprintf "send in slot %d" slot
  | Medicine (slot, item) -> Printf.sprintf "use %s on slot %d" item slot
  | Throw ball -> "throw " ^ ball

let apply state = function
  | Foe_hp hp -> state.foe_hp <- hp
  | Rest ->
      state.foe_hp <- max_foe_hp;
      state.sleeping <- true;
      state.paralyzed <- false
  | Aqua_ring -> state.aqua_ring <- true
  | Sleep -> state.sleeping <- true
  | Wake -> state.sleeping <- false
  | Paralyze -> state.paralyzed <- true
  | Cure -> state.paralyzed <- false
  | Player_hp hp -> state.hp.(active state - 1) <- hp
  | Faint ->
      state.hp.(active state - 1) <- 0;
      state.screen <- Forced_prompt
  | Caught ->
      state.caught <- true;
      state.screen <- End_dialog
  | Foe_faints ->
      state.foe_hp <- 0;
      state.screen <- End_dialog

let end_of_turn state action =
  match (action, state.screen) with
  | Send_in _, _ | _, End_dialog -> ()
  | _ when state.aqua_ring ->
      state.foe_hp <- min max_foe_hp (state.foe_hp + (max_foe_hp / 16))
  | _ -> ()

let finish_turn state action next =
  match state.turns with
  | (expected, effects) :: turns when expected = action ->
      state.turns <- turns;
      state.screen <- next;
      state.menu_since <- None;
      List.iter (apply state) effects;
      end_of_turn state action
  | (expected, _) :: _ ->
      failwith
        (Printf.sprintf "expected %s, got %s" (describe expected)
           (describe action))
  | [] -> failwith ("unexpected extra action: " ^ describe action)

let switch state forced row =
  let slot = state.party.(row) in
  if row = 0 || state.hp.(slot - 1) = 0 then
    failwith "sent in an invalid party member";
  state.party.(row) <- active state;
  state.party.(0) <- slot;
  finish_turn state (if forced then Send_in slot else Change slot) (Battle 0)

let throw state =
  if Fake_carousel.shown state.carousel = "Master Ball" then
    failwith "threw a Master Ball";
  finish_turn state (Throw (Fake_carousel.shown state.carousel)) Dialog

let use_medicine state =
  let item = Fake_bag.use state.bag in
  finish_turn state (Medicine (active state, item)) (Battle 0)

let fade state =
  state.fade_started <- state.now;
  state.screen <- Fade

let press state button =
  match (state.screen, button) with
  | Battle row, Wire.Up when row >= 0 -> state.screen <- Battle ((row + 3) mod 4)
  | Battle row, Wire.Down when row >= 0 ->
      state.screen <- Battle ((row + 1) mod 4)
  | Battle 0, Wire.A -> state.screen <- Fight state.moves.(active state - 1)
  | Battle 1, Wire.A -> state.screen <- Party 0
  | Battle 2, Wire.A -> state.screen <- Bag
  | Battle 3, Wire.A -> failwith "confirmed Run"
  | Battle row, Wire.X when row >= 0 -> state.screen <- Balls
  | Fight slot, Wire.Up when slot > 1 -> state.screen <- Fight (slot - 1)
  | Fight slot, Wire.Down when slot < 4 -> state.screen <- Fight (slot + 1)
  | Fight slot, Wire.A when List.mem (active state, slot) state.no_pp -> ()
  | Fight _, Wire.B -> state.screen <- Battle 0
  | Fight slot, Wire.A ->
      let party = active state in
      state.moves.(party - 1) <- slot;
      finish_turn state (Move (party, slot)) (Battle 0)
  | Party row, Wire.Down when row < 5 -> state.screen <- Party (row + 1)
  | Party row, Wire.A -> state.screen <- Switch row
  | Switch row, Wire.A -> switch state false row
  | Forced_prompt, Wire.A -> state.screen <- Forced_party 0
  | Forced_party row, Wire.Down when row < 5 ->
      state.screen <- Forced_party (row + 1)
  | Forced_party row, Wire.A -> state.screen <- Forced_switch row
  | Forced_switch row, Wire.A -> switch state true row
  | Bag, Wire.Down -> Fake_bag.move state.bag 1
  | Bag, Wire.Up -> Fake_bag.move state.bag (-1)
  | Bag, Wire.A -> state.screen <- Medicine_item
  | Medicine_item, Wire.A -> state.screen <- Medicine_target (state.now +. 700.)
  | Medicine_target ready_at, Wire.A when state.now >= ready_at ->
      use_medicine state
  | Medicine_target _, Wire.A ->
      failwith "confirmed medicine before its recipient prompt"
  | Balls, Wire.Left -> Fake_carousel.move state.carousel (-1)
  | Balls, Wire.Right -> Fake_carousel.move state.carousel 1
  | Balls, Wire.A -> throw state
  | Dialog, Wire.A ->
      state.screen <- Battle 0;
      state.menu_since <- None
  | End_dialog, Wire.A -> state.screen <- Exp_panel
  | Exp_panel, Wire.B when state.caught -> state.screen <- Nickname_prompt
  | Exp_panel, Wire.B -> fade state
  | Nickname_prompt, Wire.A ->
      failwith "answered Yes to the nickname: the keyboard opened"
  | Nickname_prompt, Wire.B ->
      state.nickname_declined <- true;
      fade state
  | (Fade | Overworld), Wire.B -> ()
  | _ -> failwith ("unexpected " ^ Wire.string_of_button button)

let color (r, g, b) (sr, sg, sb) =
  Wire.Color_stats
    { mean = { Wire.r; g; b }; stddev = { Wire.r = sr; g = sg; b = sb } }

let hp prefix filled =
  List.init hp_samples (fun index ->
      let rgb = if index < filled then (50., 210., 70.) else (35., 35., 38.) in
      (prefix ^ string_of_int index, color rgb (4., 4., 4.)))

(* For [hud_slide_ms] after the menu appears, the HP plates are still
   sliding in: console A's first menu frames (2026-11-29) read the sky behind
   the foe's bar as three tenths and the player's as one tenth. *)
let sliding_hp prefix filled =
  List.init hp_samples (fun index ->
      let rgb =
        if index < filled then (89., 245., 255.) else (170., 174., 173.)
      in
      (prefix ^ string_of_int index, color rgb (4., 4., 4.)))

let hp_bars state =
  match state.menu_since with
  | Some since when state.now < since +. state.hud_slide_ms ->
      sliding_hp "bdsp_foe_hp_" 3 @ sliding_hp "bdsp_ply_hp_" 1
  | _ ->
      hp "bdsp_foe_hp_"
        (((state.foe_hp * hp_samples) + max_foe_hp - 1) / max_foe_hp)
      @ hp "bdsp_ply_hp_" state.hp.(active state - 1)

let action_menu state row =
  let cursor =
    List.concat_map
      (fun index ->
        List.map
          (fun side ->
            let id = Printf.sprintf "bdsp_battle_cursor_%d_%s" index side in
            let share = if index = row then 0.16 else 0. in
            (id, Wire.Line_shares { rows = [ share ]; columns = [ share ] }))
          [ "l"; "r" ])
      [ 0; 1; 2; 3 ]
  in
  (* Both pill probes read the one box: the Sleep pill's blue, the drawn
     Paralysis pill's yellow (readers/test/images/status/) or the plate's
     white. *)
  let pill =
    if state.sleeping then color (121., 174., 225.) (12., 12., 12.)
    else if state.paralyzed then color (213., 187., 28.) (60., 50., 20.)
    else color (245., 245., 245.) (3., 3., 3.)
  in
  [
    ("bdsp_battle_menu_fight", color (217., 92., 91.) (20., 20., 20.));
    ("bdsp_battle_menu_run", color (76., 144., 180.) (20., 20., 20.));
    ("bdsp_foe_slp", pill);
    ("bdsp_foe_par", pill);
  ]
  @ hp_bars state @ cursor

let dialog =
  [
    ("bdsp_dlg_lw", color (250., 250., 250.) (1., 1., 1.));
    ("bdsp_dlg_rw", color (250., 250., 250.) (1., 1., 1.));
    ("bdsp_dlg_l", color (180., 180., 180.) (20., 20., 20.));
    ("bdsp_dlg_r", color (180., 180., 180.) (20., 20., 20.));
  ]

let forced_switch =
  [
    ("bdsp_fswitch_top", color (253., 253., 253.) (1., 1., 1.));
    ("bdsp_fswitch_bot", color (253., 253., 253.) (1., 1., 1.));
    ("bdsp_fswitch_l", color (186., 155., 150.) (64., 83., 87.));
    ("bdsp_fswitch_tb", color (156., 139., 136.) (66., 73., 76.));
  ]

let medicine_target =
  [
    ("bdsp_medicine_target_white", color (253., 253., 253.) (0., 0., 0.));
    ("bdsp_medicine_target_border", color (173., 173., 173.) (77., 77., 77.));
  ]

(* The party's EXP panel after a catch, as console A showed it after the
   2026-11-29 Latios catch (readers/test/images/catch/). *)
let exp_panel =
  [
    ("bdsp_exp_card", color (85., 165., 242.) (19., 19., 19.));
    ("bdsp_exp_strip", color (97., 205., 227.) (9., 9., 9.));
    ("bdsp_exp_floor", color (184., 222., 227.) (7., 7., 6.));
  ]

(* The move list as console A showed it (readers/test/images/moves/): the
   Y badge's blue, light PP cells, and a red PP number on each move of the
   Pokémon on the field with none left. *)
let move_list state =
  let cells =
    List.init 4 (fun i ->
        ( Printf.sprintf "bdsp_move_cell_%d" i,
          color (248., 248., 248.) (1., 1., 1.) ))
  in
  let numbers =
    List.init 4 (fun i ->
        let out = List.mem (active state, i + 1) state.no_pp in
        let share = if out then 0.05 else 0. in
        ( Printf.sprintf "bdsp_move_pp_%d" i,
          Wire.Line_shares { rows = [ share ]; columns = [ share ] } ))
  in
  (("bdsp_move_info_badge", color (83., 154., 225.) (8., 8., 8.)) :: cells)
  @ numbers

(* The caught Pokémon's blue screen as the fork's
   PokemonBDSP_ReceivePokemonDetector.cpp expects it (its colour's shares at a channel sum of 255), under the
   nickname prompt's white dialog box. *)
let nickname_prompt =
  [
    ("bdsp_receive_left", color (58.5, 86.9, 109.6) (3., 3., 3.));
    ("bdsp_receive_right", color (58.5, 86.9, 109.6) (3., 3., 3.));
  ]
  @ dialog

let note_menu state =
  match (state.screen, state.menu_since) with
  | Battle _, None -> state.menu_since <- Some state.now
  | Battle _, Some _ -> ()
  | _ -> state.menu_since <- None

let probes state =
  note_menu state;
  match state.screen with
  | Battle row -> action_menu state row
  | Forced_prompt -> forced_switch
  | Dialog | End_dialog -> dialog
  | Exp_panel -> exp_panel
  | Nickname_prompt -> nickname_prompt
  | Medicine_target ready_at when state.now >= ready_at -> medicine_target
  | Fight _ -> move_list state
  | Bag -> Fake_bag.probes state.bag ~under_menu:false
  | Medicine_item -> Fake_bag.probes state.bag ~under_menu:true
  | Fade when state.now < state.fade_started +. 2000. ->
      [ ("start_game.black", color (5., 5., 5.) (1., 1., 1.)) ]
  | Fade | Overworld ->
      state.screen <- Overworld;
      [ ("start_game.black", color (200., 200., 200.) (10., 10., 10.)) ]
  | Balls -> Fake_carousel.probes state.carousel
  | Party _ | Switch _ | Forced_party _ | Forced_switch _ | Medicine_target _ ->
      []

let await_frame state predicate timeout =
  let deadline = state.now +. float_of_int timeout in
  let rec poll () =
    let frame : Effects.measurements =
      {
        Wire.seq = int_of_float state.now;
        t_ms = state.now;
        probes = probes state;
      }
    in
    if predicate frame then Effects.Holds frame
    else if state.now >= deadline then Effects.Timeout
    else (
      state.now <- min deadline (state.now +. 50.);
      poll ())
  in
  poll ()

let submit state commands =
  let advance ms = state.now <- state.now +. float_of_int ms in
  List.iter
    (function
      | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
          List.iter (press state) buttons;
          advance (hold_ms + cooldown_ms)
      | Wire.Wait { wait_ms } -> advance wait_ms)
    commands;
  { Wire.batch_id = "battle"; seq = int_of_float state.now; t_ms = state.now }

let play state run =
  let effc : type a. a Effect.t -> ((a, _) Effect.Deep.continuation -> _) option
      = function
    | Effects.Subscribe specs ->
        Some
          (fun k ->
            Effect.Deep.continue k
              (List.map (fun (s : Wire.probe_spec) -> s.id) specs))
    | Effects.Unsubscribe ids -> Some (fun k -> Effect.Deep.continue k ids)
    | Effects.Now -> Some (fun k -> Effect.Deep.continue k state.now)
    | Effects.Submit cmds ->
        Some (fun k -> Effect.Deep.continue k (submit state cmds))
    | Effects.Await (predicate, timeout) ->
        Some
          (fun k ->
            Effect.Deep.continue k (await_frame state predicate timeout))
    | Effects.Show_log _ -> Some (fun k -> Effect.Deep.continue k ())
    | Effects.Upload_template _ -> Some (fun k -> Effect.Deep.continue k "icon")
    | _ -> None
  in
  Effect.Deep.try_with run () { effc }
