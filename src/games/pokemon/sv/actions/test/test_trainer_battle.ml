(* Sv_actions.Battle_steps & Trainer_battle: verifies scripted trainer battle
   execution over SV's Battle_menu / Battle_move_menu / Battle_party_menu /
   Overworld probes, including:
   - normal move selection and battle completion;
   - disabled move that backs out to the action menu returning [Refused] and
     rotating to the next fallback move slot (regression for Venonat Disable);
   - forced switch-in on faint selecting party slot 1;
   - an evolution scene after the battle let run with A, never B
     (Battle_level_up_steps through Pokemon_battle.Level_up);
   - Titan_battle's live steps: a phase that ends at the talk inside the
     battle, "Use next Pokemon?" answered Yes, and the talk cleared with A
     until the battle menu.

   Fakes: [run_scripted] handles [Effects] ([Submit], [Read], [Now],
   [Add_probes], [Clear_probes]) with an in-memory screen state machine,
   standing in for the live Switch daemon. *)

open OUnit2
open Matchers
open Sv_actions
module B = Pokemon_battle.Battle

let stats (r, g, b) sd : Wire.probe_result =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = sd; g = sd; b = sd } }

let yellow = stats (245.0, 205.0, 10.0) 5.0
let navy = stats (40.0, 62.0, 82.0) 2.0

let overworld_m : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      [
        ("sv.overworld_ball", Wire.Color_count { fraction = 0.135; mean = None });
      ];
  }

let menu_m prefix count selected : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      List.init count (fun i ->
          ( Printf.sprintf "%s.%d" prefix i,
            if i = selected then yellow else navy ));
  }

let battle_menu_m slot = menu_m "sv.battle_menu" 4 slot
let move_menu_m slot = menu_m "sv.battle_move_menu" 4 slot
let party_menu_m slot = menu_m "sv.battle_party_menu" 6 slot
let blank_m : Effects.measurements = { seq = 1; t_ms = 0.; probes = [] }
let green_hp = stats (39.0, 215.0, 36.0) 2.0
let yellow_hp = stats (247.0, 153.0, 11.0) 2.0
let red_hp = stats (169.0, 74.0, 83.0) 2.0

let with_hp hp (m : Effects.measurements) =
  { m with probes = ("sv.battle_hp_left", hp) :: m.probes }

(* Every probe id the last scripted run subscribed. *)
let subscribed = ref []

let run_scripted ~on_submit ~current_frame f =
  subscribed := [];
  let clock = ref 0. in
  let seq = ref 0 in
  let effc : type a.
      a Effect.t -> ((a, 'b) Effect.Deep.continuation -> 'b) option = function
    | Effects.Now -> Some (fun k -> Effect.Deep.continue k !clock)
    | Effects.Subscribe specs ->
        Some
          (fun k ->
            subscribed :=
              !subscribed @ List.map (fun (p : Wire.probe_spec) -> p.id) specs;
            Effect.Deep.continue k [])
    | Effects.Unsubscribe _ -> Some (fun k -> Effect.Deep.continue k [])
    | Effects.Submit cmds ->
        Some
          (fun k ->
            clock := !clock +. 100.;
            on_submit cmds;
            Effect.Deep.continue k
              { Wire.batch_id = "1"; seq = !seq; t_ms = !clock })
    | Effects.Read ->
        Some
          (fun k ->
            incr seq;
            let m = current_frame () in
            Effect.Deep.continue k (Some { m with seq = !seq; t_ms = !clock }))
    | Effects.Await (pred, _) ->
        Some
          (fun k ->
            incr seq;
            let m = { (current_frame ()) with seq = !seq; t_ms = !clock } in
            let res = if pred m then Effects.Holds m else Effects.Timeout in
            Effect.Deep.continue k res)
    | _ -> None
  in
  Effect.Deep.try_with f () { effc }

let first_button = function
  | [ Wire.Press { buttons = b :: _; _ } ] -> Some b
  | _ -> None

(* A move menu whose [refused] slot is turned down (A, then B back to the
   action menu) and any other slot ends the battle; the slots pressed, in order.
*)
let slots_used ?moves ~refused () =
  let state = ref `Battle_menu in
  let move_cursor = ref 0 in
  let used_slots = ref [] in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A ->
        move_cursor := 0;
        state := `Move_menu
    | `Move_menu, Some Wire.Down -> move_cursor := min 3 (!move_cursor + 1)
    | `Move_menu, Some Wire.Up -> move_cursor := max 0 (!move_cursor - 1)
    | `Move_menu, Some Wire.A ->
        used_slots := !move_cursor :: !used_slots;
        if !move_cursor = refused then state := `Disabled_msg
        else state := `Overworld
    | `Disabled_msg, Some Wire.B -> state := `Battle_menu
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m !move_cursor
    | `Disabled_msg -> blank_m
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ?moves ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  List.rev !used_slots

(* One attack from the action menu ends the battle; [ball] puts the wild
   ball button's X under the menu (its search scoring 0.0, as on a wild
   battle's menu). The battle is run with the button's template. *)
let one_attack_battle ~ball =
  let state = ref `Battle_menu in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A -> state := `Overworld
    | _ -> ()
  in
  let x_mark (m : Effects.measurements) =
    let score = if ball then 0.0 else 0.13 in
    {
      m with
      probes =
        ( "sv.wild_ball_button",
          Wire.Template_match { score; x = 0.49; y = 0.86 } )
        :: m.probes;
    }
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> x_mark (battle_menu_m 0)
    | `Move_menu -> move_menu_m 0
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~wild_template:"wild-x" ~picture ~log:ignore ())
  in
  (res, !state)

(* A wild battle met where the trainer's was due is fought to the overworld,
   then fails: never taken for the trainer's. *)
let test_wild_battle_fought_then_fails _ =
  let res, state = one_attack_battle ~ball:true in
  assert_that (state = `Overworld) (equal_to true);
  assert_that res (is_error_and_holds (contains_substring "a wild one"))

(* No ball button under the menu: the trainer's battle, as before. *)
let test_no_ball_button_is_the_trainers _ =
  let res, _ = one_attack_battle ~ball:false in
  assert_that res (equal_to (Ok ()))

(* Simulates Venonat disabling slot 0: slot 2 is next and ends the battle. *)
let test_disabled_move_backs_out_and_rotates _ =
  assert_that (slots_used ~refused:0 ()) (equal_to [ 0; 2 ])

(* A plan's moves [3; 1]: slot 3 first, slot 1 once it is refused. *)
let test_plan_moves_in_order _ =
  assert_that (slots_used ~moves:[ 3; 1 ] ~refused:3 ()) (equal_to [ 3; 1 ])

(* Simulates forced switch-in on faint: party menu appears at slot 0, steps to
   slot 1, confirms, then battle finishes in overworld. *)
let test_forced_switch_in _ =
  let state = ref `Party_menu in
  let party_cursor = ref 0 in
  let confirmed_slot = ref (-1) in
  let a_count = ref 0 in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Party_menu, Some Wire.Down -> party_cursor := min 5 (!party_cursor + 1)
    | `Party_menu, Some Wire.Up -> party_cursor := max 0 (!party_cursor - 1)
    | `Party_menu, Some Wire.A ->
        incr a_count;
        if !a_count >= 2 then (
          confirmed_slot := !party_cursor;
          state := `Overworld)
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Party_menu -> party_menu_m !party_cursor
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that !confirmed_slot (equal_to ~printer:string_of_int 1)

(* Simulates an arena intro pan falsely matching the overworld probe before
   Turn 1 starts: next_event must ignore overworld until a battle or party
   menu has been seen. *)
let test_ignores_overworld_before_first_menu _ =
  let state = ref `Intro_pan in
  let intro_b = ref 0 in
  let attacked = ref false in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Intro_pan, Some Wire.B ->
        incr intro_b;
        if !intro_b >= 2 then state := `Battle_menu
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A ->
        attacked := true;
        state := `Overworld
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Intro_pan | `Overworld -> overworld_m
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that !attacked (equal_to ~printer:string_of_bool true)

(* The wait for the battle's next event is the caller's: a screen with no
   battle fails once it has passed. *)
let test_event_timeout_is_the_callers _ =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted
      ~on_submit:(fun _ -> ())
      ~current_frame:(fun () -> blank_m)
      (fun () ->
        Trainer_battle.run ~event_timeout_ms:5_000 ~picture ~log:ignore ())
  in
  assert_that res
    (is_error_and_holds (contains_substring "no battle event within 5000 ms"))

(* A stray A left the move list open before the first action menu: B backs
   out to the action menu, which then attacks. *)
let test_backs_out_of_an_open_move_list _ =
  let state = ref `Stray_move_menu in
  let backed_out = ref false in
  let attacked = ref false in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Stray_move_menu, Some Wire.B ->
        backed_out := true;
        state := `Battle_menu
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A ->
        attacked := true;
        state := `Overworld
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Stray_move_menu | `Move_menu -> move_menu_m 0
    | `Battle_menu -> battle_menu_m 0
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~confirm_intro:true ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that !backed_out (equal_to ~printer:string_of_bool true);
  assert_that !attacked (equal_to ~printer:string_of_bool true)

let magenta_badge = Wire.Color_count { fraction = 0.2; mean = None }

module Icons = Sv_readers.Battle_bag_icons

(* The recorded icons, from the repo's asset. *)
let bag_icons =
  match
    Icons.of_json
      (Yojson.Safe.from_file "../../assets/battle-bag/item-icons.json")
  with
  | Ok t -> t
  | Error e -> failwith e

(* Each row's icon cells: the recorded colours of the item [held] on it, the
   list's dark blue elsewhere. *)
let icon_cells held =
  List.concat
    (List.init Sv_readers.Battle_bag.rows (fun row ->
         let cells =
           match if row < Array.length held then held.(row) else None with
           | Some item -> Icons.recorded bag_icons item
           | None -> []
         in
         List.concat
           (List.init 6 (fun i ->
                List.init 4 (fun j ->
                    let { Wire.r; g; b } =
                      Option.value
                        ~default:{ Wire.r = 40.; g = 62.; b = 82. }
                        (List.assoc_opt (i, j) cells)
                    in
                    (Icons.cell_id ~row i j, stats (r, g, b) 2.0))))))

(* The battle's Bag, as Sv_readers.Battle_bag reads it: its header, the list's
   lit [row] and the Use box beside [box]; with [held], the rows' icons. *)
let bag_m ?box ?(held = [||]) row : Effects.measurements =
  let share on =
    Wire.Color_count { fraction = (if on then 1.0 else 0.0); mean = None }
  in
  {
    seq = 1;
    t_ms = 0.;
    probes =
      ("sv.battle_bag.header", stats (217.0, 99.0, 4.0) 3.0)
      :: List.concat
           (List.init Sv_readers.Battle_bag.rows (fun i ->
                [
                  (Printf.sprintf "sv.battle_bag.row%d" i, share (Some i = row));
                  (Printf.sprintf "sv.battle_bag.use%d" i, share (Some i = box));
                  ( Printf.sprintf "sv.battle_bag.cancel%d" i,
                    share (Some i = box) );
                ]))
      @ icon_cells held;
  }

type bag_battle = {
  rows_used : int list;  (** the Bag rows whose item was used, in order *)
  attacked : bool;
  lines : string list;
}

(* A trainer battle whose lead shows [hp] and, while [poisoned], the poison
   badge; the Bag holds [stock.(r)] items on row r (an empty row opens no Use
   box: A there does nothing). An item on row [potion_row] restores the HP, any
   other cures the poison. The list opens on row [opens_on]. The game drops
   the first [dropped_as] A presses on the list (no Use box opens). The battle
   ends at the first attack. *)
let run_bag_battle ?(opens_on = 0) ?(potion_row = 0) ?(held = [||])
    ?(dropped_as = 0) ~stock ~hp ~poisoned heal =
  let stock = Array.copy stock in
  let dropped_as = ref dropped_as in
  let state = ref `Battle_menu in
  let menu_cursor = ref 0 and bag_row = ref 0 in
  let hp = ref hp and poisoned = ref poisoned in
  let rows_used = ref [] and attacked = ref false and lines = ref [] in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.Down -> menu_cursor := min 3 (!menu_cursor + 1)
    | `Battle_menu, Some Wire.Up -> menu_cursor := max 0 (!menu_cursor - 1)
    | `Battle_menu, Some Wire.A when !menu_cursor = 2 ->
        bag_row := opens_on;
        state := `Bag
    | `Battle_menu, Some Wire.A when !menu_cursor = 0 -> state := `Move_menu
    | `Bag, Some Wire.Down -> bag_row := min 5 (!bag_row + 1)
    | `Bag, Some Wire.Up -> bag_row := max 0 (!bag_row - 1)
    | `Bag, Some Wire.A when !dropped_as > 0 -> decr dropped_as
    | `Bag, Some Wire.A when stock.(!bag_row) > 0 -> state := `Use_box
    | `Bag, Some Wire.B -> state := `Battle_menu
    | `Use_box, Some Wire.A -> state := `Party_column
    | `Use_box, Some Wire.B -> state := `Bag
    | `Party_column, Some Wire.B -> state := `Bag
    | `Party_column, Some Wire.A ->
        let r = !bag_row in
        stock.(r) <- stock.(r) - 1;
        rows_used := r :: !rows_used;
        if r = potion_row then hp := green_hp else poisoned := false;
        menu_cursor := 0;
        state := `Battle_menu
    | `Move_menu, Some Wire.A ->
        attacked := true;
        state := `Overworld
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu ->
        let m = with_hp !hp (battle_menu_m !menu_cursor) in
        if !poisoned then
          {
            m with
            probes = ("sv.battle_status_badge", magenta_badge) :: m.probes;
          }
        else m
    | `Bag -> bag_m ~held (Some !bag_row)
    | `Use_box -> bag_m ~held ~box:!bag_row (Some !bag_row)
    | `Party_column -> bag_m None
    | `Move_menu -> move_menu_m 0
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~heal ~bag_icons ~picture
          ~log:(fun l -> lines := l :: !lines)
          ())
  in
  assert_that res (equal_to (Ok ()));
  {
    rows_used = List.rev !rows_used;
    attacked = !attacked;
    lines = List.rev !lines;
  }

let rows_printer l = String.concat "," (List.map string_of_int l)

let assert_bag_battle ~rows (b : bag_battle) =
  assert_that b.rows_used (equal_to ~printer:rows_printer rows);
  assert_that b.attacked (equal_to ~printer:string_of_bool true)

(* Low HP: a Potion from row 0 (Use box, then the lead) before the attack. *)
let test_heals_when_hp_low _ =
  run_bag_battle ~stock:[| 3; 0; 0; 0; 0; 0 |] ~hp:yellow_hp ~poisoned:false
    (Heal_policy.Heal_rule.of_max_uses 5)
  |> assert_bag_battle ~rows:[ 0 ]

(* An empty Medicine row opens no Use box: B back to the action menu, and
   the lead attacks. *)
let test_heal_unavailable_falls_through _ =
  run_bag_battle ~stock:[| 0; 0; 0; 0; 0; 0 |] ~hp:red_hp ~poisoned:false
    (Heal_policy.Heal_rule.of_max_uses 5)
  |> assert_bag_battle ~rows:[]

(* The HP bar on the action menu's card, [hp] of [max_hp] lit (green over half,
   warm below), and its left tip's colour; with [read] false, the tip only (the
   bar's share not read). *)
let with_bar ~read ~hp ~max_hp (m : Effects.measurements) =
  let share = Float.max 0. (hp /. max_hp) in
  let count f = Wire.Color_count { fraction = f; mean = None } in
  let green = share > 0.5 in
  let tip = ("sv.battle_hp_left", if green then green_hp else yellow_hp) in
  let bar =
    [
      ("sv.battle_hp_bar_green", count (if green then share else 0.));
      ("sv.battle_hp_bar_warm", count (if green then 0. else share));
    ]
  in
  { m with probes = (tip :: (if read then bar else [])) @ m.probes }

(* A trainer battle of turns: the lead, [start] of [max_hp] HP, uses a Super
   Potion (row 0, [heal] HP) or attacks, then the foe hits for [hit]. The
   battle is won at the lead's [wins]th attack; at 0 HP the lead faints (the
   overworld shows, as a test stand-in for the loss). The lead's actions, in
   order: [H] a heal, [A] an attack, [X] the faint. After an attack
   [turn_frames] frames show no menu (the turn playing, longer than the steps'
   refusal check), so the move is taken as chosen. Below [unread_below] HP the
   bar's share is not read, only its tip. The foe's [n]th hit is [hits]'s
   [n]th, [hit] past its end. Each menu's first [slide_in] frames light part of
   the bar ([n] of [slide_in + 1] of the HP), as the card slides in. *)
let turn_frames = 400

let run_hp_battle ?(unread_below = 0.) ?(hits = []) ?(slide_in = 0)
    ?(zero_menus = []) ~max_hp ~start ~hit ~heal ~wins rules =
  let state = ref `Battle_menu and menu_cursor = ref 0 and bag_row = ref 0 in
  let hp = ref start and attacks = ref 0 and actions = ref [] in
  let lines = ref [] and turn_reads = ref 0 and foe_turns = ref 0 in
  let menu_frames = ref 0 and on_menu = ref false and menu_num = ref 1 in
  let foe_turn ~next =
    let hit = Option.value ~default:hit (List.nth_opt hits !foe_turns) in
    incr foe_turns;
    incr menu_num;
    hp := !hp -. hit;
    menu_cursor := 0;
    if !hp <= 0. then (
      actions := 'X' :: !actions;
      state := `Overworld)
    else state := next
  in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.Down -> menu_cursor := min 3 (!menu_cursor + 1)
    | `Battle_menu, Some Wire.Up -> menu_cursor := max 0 (!menu_cursor - 1)
    | `Battle_menu, Some Wire.A when !menu_cursor = 2 ->
        bag_row := 0;
        state := `Bag
    | `Battle_menu, Some Wire.A when !menu_cursor = 0 -> state := `Move_menu
    | `Bag, Some Wire.A when !bag_row = 0 -> state := `Use_box
    | `Bag, Some Wire.B -> state := `Battle_menu
    | `Use_box, Some Wire.A -> state := `Party_column
    | `Party_column, Some Wire.A ->
        actions := 'H' :: !actions;
        hp := Float.min max_hp (!hp +. heal);
        foe_turn ~next:`Battle_menu
    | `Move_menu, Some Wire.A ->
        actions := 'A' :: !actions;
        incr attacks;
        if !attacks >= wins then state := `Overworld else foe_turn ~next:`Turn
    | _ -> ()
  in
  let shown_hp () =
    if not !on_menu then menu_frames := 0;
    incr menu_frames;
    if List.mem !menu_num zero_menus then 0.
    else if !menu_frames > slide_in then !hp
    else !hp *. float_of_int !menu_frames /. float_of_int (slide_in + 1)
  in
  let current_frame () =
    let frame =
      match !state with
      | `Battle_menu ->
          with_bar ~read:(!hp >= unread_below) ~hp:(shown_hp ()) ~max_hp
            (battle_menu_m !menu_cursor)
      | `Turn ->
          incr turn_reads;
          if !turn_reads >= turn_frames then (
            turn_reads := 0;
            state := `Battle_menu);
          blank_m
      | `Bag -> bag_m (Some !bag_row)
      | `Use_box -> bag_m ~box:!bag_row (Some !bag_row)
      | `Party_column -> bag_m None
      | `Move_menu -> move_menu_m 0
      | `Overworld -> overworld_m
    in
    on_menu := !state = `Battle_menu;
    frame
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~heal:rules ~bag_icons ~picture
          ~log:(fun l -> lines := l :: !lines)
          ())
  in
  assert_that res (equal_to (Ok ()));
  (String.of_seq (List.to_seq (List.rev !actions)), List.rev !lines)

let potion_below percent : Heal_policy.Heal_rule.t list =
  [
    {
      item = Row 0;
      trigger = Hp_below;
      max_uses = 10;
      stock = None;
      hp_below = Some percent;
    };
  ]

let actions_are expected = equal_to ~printer:Fun.id expected

(* Kofu's loop (Scarlet, 2026-12-09, hp_below 80): each hit takes what a
   Super Potion heals. Two heals, then attacks: the last hit (40) is not
   outpaced by the potion's measured heal (40). *)
let test_heal_loop_broken _ =
  let actions, lines =
    run_hp_battle ~max_hp:100. ~start:50. ~hit:40. ~heal:40. ~wins:2
      (potion_below 80)
  in
  assert_that actions (actions_are "HHAA");
  assert_that (String.concat "\n" lines)
    (contains_substring "attack: 2 medicine turns in a row, never a third")

(* Kofu's Tera-Water Crabominable (testing-3, hp_below 58): Crabhammer takes
   80 of 136, a Super Potion heals 60. One heal (its gain unknown), then the
   lead attacks instead of healing every menu. *)
let test_potion_skipped_when_hit_over_heal _ =
  let actions, lines =
    run_hp_battle ~max_hp:136. ~start:136. ~hit:80. ~heal:60. ~wins:2
      (potion_below 58)
  in
  assert_that actions (actions_are "AHA");
  assert_that (String.concat "\n" lines)
    (contains_substring "does not outpace the last hit")

(* A Super Potion (60) over hits of 20: the heal is used again once it is
   measured to outpace the hit. *)
let test_heal_used_when_it_outpaces _ =
  let actions, _ =
    run_hp_battle ~max_hp:100. ~start:40. ~hit:20. ~heal:60. ~wins:3
      (potion_below 50)
  in
  assert_that actions (actions_are "HAAHA")

(* A yellow-bar rule after the potion (40) was measured short of the hit (45),
   and the lead attacked: once the bar's share can't be read (below 20 HP) the
   HP is unknown, so the rule heals again, twice, then the lead attacks. *)
let test_unread_bar_heals _ =
  let rules : Heal_policy.Heal_rule.t list =
    [
      {
        item = Row 0;
        trigger = Hp_yellow;
        max_uses = 10;
        stock = None;
        hp_below = None;
      };
    ]
  in
  let actions, lines =
    run_hp_battle ~unread_below:20. ~max_hp:200. ~start:200. ~hit:45. ~heal:40.
      ~wins:5 rules
  in
  assert_that actions (actions_are "AAAHAHHA");
  assert_that (String.concat "\n" lines)
    (contains_substring "attack: 2 medicine turns in a row, never a third")

(* The first menu, no hit measured yet: the rule heals, as before the guards.
*)
let test_first_turn_unknown_hit _ =
  let actions, _ =
    run_hp_battle ~max_hp:100. ~start:30. ~hit:40. ~heal:60. ~wins:1
      (potion_below 50)
  in
  assert_that actions (actions_are "HA")

(* A heal turn the foe hits far harder than before (90 after 30) measures the
   potion's 60 as no gain at all. That is no measurement: the potion has no
   heal known, so at 10 HP the next menu heals again, and once measured (60
   over 30) it keeps healing. *)
let test_heal_measured_at_no_gain _ =
  let actions, _ =
    run_hp_battle ~max_hp:100. ~start:100. ~hit:30. ~hits:[ 30.; 30.; 90. ]
      ~heal:60. ~wins:4 (potion_below 70)
  in
  assert_that actions (actions_are "AAHHAHHA")

(* The HP bar slides in with the card, its first frames lit short of the HP.
   The bar is read once it holds still, so a full bar is not taken for a low
   one (no potion at full HP) and the potion's measured heal is its own: the
   same turns as with no slide. The slide is 12 frames: the fake's menu checks
   take the first 9, so a read on the first menu frame would catch it
   mid-slide. *)
let test_bar_read_once_slid_in _ =
  let actions, lines =
    run_hp_battle ~slide_in:12 ~max_hp:100. ~start:100. ~hit:30. ~heal:60.
      ~wins:4 (potion_below 70)
  in
  let unslid, _ =
    run_hp_battle ~max_hp:100. ~start:100. ~hit:30. ~heal:60. ~wins:4
      (potion_below 70)
  in
  assert_that actions (actions_are unslid);
  assert_that actions (actions_are "AAHAHA");
  assert_that (String.concat "\n" lines) (not_ (contains_substring "held back"))

(* Every action menu logs the HP read, even when no heal is used or held back. *)
let test_menu_hp_logged_every_menu _ =
  let actions, lines =
    run_hp_battle ~max_hp:100. ~start:100. ~hit:20. ~heal:60. ~wins:3
      (potion_below 50)
  in
  let hp_lines =
    List.filter
      (fun l -> String.starts_with ~prefix:"SV battle: action menu HP " l)
      lines
  in
  assert_that actions (actions_are "AAA");
  assert_that hp_lines
    (equal_to
       [
         "SV battle: action menu HP 1.00";
         "SV battle: action menu HP 0.80";
         "SV battle: action menu HP 0.60";
       ])

(* A 0.00 HP bar read at an action menu (e.g. covered card) is logged as unread
   and does not poison the heal guard on that menu or the following menu. *)
let test_zero_hp_menu_does_not_poison_guard _ =
  let actions, lines =
    run_hp_battle ~zero_menus:[ 3 ] ~max_hp:100. ~start:100. ~hit:25. ~heal:60.
      ~wins:4 (potion_below 60)
  in
  let hp_lines =
    List.filter
      (fun l -> String.starts_with ~prefix:"SV battle: action menu HP " l)
      lines
  in
  assert_that actions (actions_are "AAAHA");
  assert_that hp_lines
    (equal_to
       [
         "SV battle: action menu HP 1.00";
         "SV battle: action menu HP 0.75";
         "SV battle: action menu HP unread";
         "SV battle: action menu HP 0.25";
         "SV battle: action menu HP 0.60";
       ]);
  assert_that (String.concat "\n" lines) (not_ (contains_substring "held back"))

(* A rule by item kind is not found in SV's Bag yet: it drops without opening
   the Bag, and the lead attacks. *)
let test_kind_rule_drops _ =
  run_bag_battle ~stock:[| 3; 0; 0; 0; 0; 0 |] ~hp:yellow_hp ~poisoned:false
    [
      {
        item = Kind Hp_restore;
        trigger = Hp_yellow;
        max_uses = 2;
        stock = None;
        hp_below = None;
      };
    ]
  |> assert_bag_battle ~rows:[]

(* A poisoned lead with yellow HP, two rules: a Super Potion first (row 0, one
   in the Bag), then a Full Heal on poison (row 2 at the start). The potion
   heals at menu 1 and runs out, so the Full Heal is on row 1 at menu 2; the
   lead attacks at menu 3. *)
let test_heal_rules_poison_after_potion _ =
  let heal : Heal_policy.Heal_rule.t list =
    [
      {
        item = Row 0;
        trigger = Hp_yellow;
        max_uses = 1;
        stock = Some 1;
        hp_below = None;
      };
      {
        item = Row 2;
        trigger = Poisoned;
        max_uses = 1;
        stock = None;
        hp_below = None;
      };
    ]
  in
  let b =
    run_bag_battle ~stock:[| 1; 1; 0; 0; 0; 0 |] ~hp:yellow_hp ~poisoned:true
      heal
  in
  assert_bag_battle ~rows:[ 0; 1 ] b;
  assert_that
    (List.mem "sv.battle_status_badge" !subscribed)
    (equal_to ~printer:string_of_bool true)

(* 05.21's plan: a Full Heal on row 2 when poisoned, first. Its Use box shows
   beside row 2 (where the party list's boxes never read), so the heal is
   used, and then the Super Potion on row 0 for the yellow HP. *)
let atticus_rules : Heal_policy.Heal_rule.t list =
  [
    {
      item = Row 2;
      trigger = Poisoned;
      max_uses = 2;
      stock = None;
      hp_below = None;
    };
    {
      item = Row 0;
      trigger = Hp_yellow;
      max_uses = 3;
      stock = Some 3;
      hp_below = None;
    };
  ]

let test_full_heal_on_row_2 _ =
  run_bag_battle ~potion_row:0 ~stock:[| 3; 3; 3; 3; 0; 0 |] ~hp:yellow_hp
    ~poisoned:true atticus_rules
  |> assert_bag_battle ~rows:[ 2; 0 ]

(* The Bag reopens on the row last used: the cursor steps up to row 0. *)
let test_bag_reopens_on_a_lower_row _ =
  run_bag_battle ~opens_on:2 ~potion_row:0 ~stock:[| 3; 3; 3; 3; 0; 0 |]
    ~hp:yellow_hp ~poisoned:false atticus_rules
  |> assert_bag_battle ~rows:[ 0 ]

(* Row 2 holds nothing, so the poison rule fails: it alone is dropped (logged),
   and the HP rule still heals from row 0 at the next menu. *)
let test_failed_rule_drops_only_itself _ =
  let b =
    run_bag_battle ~potion_row:0 ~stock:[| 3; 3; 0; 3; 0; 0 |] ~hp:yellow_hp
      ~poisoned:true atticus_rules
  in
  assert_bag_battle ~rows:[ 0 ] b;
  assert_that
    (String.concat "\n" b.lines)
    (contains_substring "row 2 when poisoned x2 (0 used) dropped after 2")

(* 05.21's Violet run: the game dropped the A on the Super Potion's row. The
   list still lights the row, so A is pressed again and the potion is used. *)
let test_use_box_on_second_a _ =
  let b =
    run_bag_battle ~dropped_as:1 ~stock:[| 3; 0; 0; 0; 0; 0 |] ~hp:yellow_hp
      ~poisoned:false
      (Heal_policy.Heal_rule.of_max_uses 5)
  in
  assert_bag_battle ~rows:[ 0 ] b;
  assert_that
    (String.concat "\n" b.lines)
    (contains_substring "no Use box beside row 0 after A 1 of 3")

(* Every A of one menu dropped: the rule is kept (not dropped for the battle)
   and the next menu uses the potion. *)
let test_failed_use_tried_next_menu _ =
  let b =
    run_bag_battle ~dropped_as:3 ~stock:[| 3; 0; 0; 0; 0; 0 |] ~hp:yellow_hp
      ~poisoned:false
      (Heal_policy.Heal_rule.of_max_uses 5)
  in
  assert_bag_battle ~rows:[ 0 ] b;
  assert_that
    (String.concat "\n" b.lines)
    (all_of
       [
         contains_substring "failed (1 of 2); tried again at the next menu";
         not_ (contains_substring "dropped");
       ])

(* 05.21's rules by kind: a poison cure when poisoned, then an HP item when
   HP turns yellow, whatever rows the Bag holds them on. *)
let kind_rules : Heal_policy.Heal_rule.t list =
  [
    {
      item = Kind Poison_cure;
      trigger = Poisoned;
      max_uses = 2;
      stock = None;
      hp_below = None;
    };
    {
      item = Kind Hp_restore;
      trigger = Hp_yellow;
      max_uses = 3;
      stock = None;
      hp_below = None;
    };
  ]

(* Scarlet's Bag: Super Potion, Revive, Full Heal, Ether. The Full Heal's row
   (2) for the poison, then the Super Potion's (0). *)
let test_kinds_on_scarlet_bag _ =
  run_bag_battle ~potion_row:0
    ~held:[| Some Icons.Super_potion; Some Revive; Some Full_heal; Some Ether |]
    ~stock:[| 3; 3; 3; 3; 0; 0 |] ~hp:yellow_hp ~poisoned:true kind_rules
  |> assert_bag_battle ~rows:[ 2; 0 ]

(* Violet's Bag: Potion, Super Potion, Revive, Ether, no Full Heal. The poison
   rule finds no cure and is dropped (never the Revive on row 2); the HP rule
   takes the Super Potion on row 1 over the Potion. *)
let test_kinds_on_violet_bag _ =
  let b =
    run_bag_battle ~potion_row:1
      ~held:[| Some Icons.Potion; Some Super_potion; Some Revive; Some Ether |]
      ~stock:[| 2; 3; 3; 3; 0; 0 |] ~hp:yellow_hp ~poisoned:true kind_rules
  in
  assert_bag_battle ~rows:[ 1 ] b;
  assert_that
    (String.concat "\n" b.lines)
    (all_of
       [
         contains_substring "no poison_cure item read in the Bag";
         contains_substring "super_potion for hp on row 1";
       ])

(* A Bag with both poison cures: the Antidote, a cure for poison only, comes
   before the Full Heal, whatever their rows. *)
let test_poison_cure_prefers_antidote _ =
  assert_that
    (Heal_item_choice.row_for Poison_cure
       [ (0, Icons.Super_potion); (1, Full_heal); (2, Antidote) ])
    (equal_to (Some (2, Icons.Antidote)))

(* Without an Antidote, the Full Heal. *)
let test_poison_cure_full_heal_alone _ =
  assert_that
    (Heal_item_choice.row_for Poison_cure
       [ (0, Icons.Super_potion); (1, Revive); (2, Full_heal) ])
    (equal_to (Some (2, Icons.Full_heal)))

(* Neither cure: no row, so the battle drops the rule. *)
let test_poison_cure_none _ =
  assert_that
    (Heal_item_choice.row_for Poison_cure
       [ (0, Icons.Potion); (1, Super_potion); (2, Revive) ])
    (equal_to None)

(* A poisoned lead and a Bag of Super Potion, Full Heal, Antidote: the
   Antidote's row (2) for the poison, then the Super Potion's (0). *)
let test_kinds_use_antidote_first _ =
  run_bag_battle ~potion_row:0
    ~held:
      [| Some Icons.Super_potion; Some Full_heal; Some Antidote; Some Ether |]
    ~stock:[| 3; 3; 3; 3; 0; 0 |] ~hp:yellow_hp ~poisoned:true kind_rules
  |> assert_bag_battle ~rows:[ 2; 0 ]

(* A battle with only the older heal_max_uses rule subscribes no badge probe,
   so its replays read what they read before. *)
let test_hp_rule_reads_no_badge _ =
  let state = ref `Battle_menu in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A -> state := `Overworld
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> with_hp green_hp (battle_menu_m 0)
    | `Move_menu -> move_menu_m 0
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run
          ~heal:(Heal_policy.Heal_rule.of_max_uses 3)
          ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that
    ( List.mem "sv.battle_status_badge" !subscribed,
      List.mem "sv.battle_hp_left" !subscribed )
    (equal_to
       ~printer:(fun (a, b) -> Printf.sprintf "badge %b, hp %b" a b)
       (false, true))

(* Simulates terastallize:true over two turns: presses R before A on turn 1
   and does not press R again on turn 2. *)
let test_terastallizes_once_on_turn_1 _ =
  let state = ref `Battle_menu in
  let attacks = ref 0 in
  let anim_b = ref 0 in
  let move_buttons = ref [] in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.R -> move_buttons := "R" :: !move_buttons
    | `Move_menu, Some Wire.A ->
        move_buttons := "A" :: !move_buttons;
        incr attacks;
        state := if !attacks = 1 then `Animating else `Overworld
    | `Animating, Some Wire.B ->
        incr anim_b;
        if !anim_b >= 2 then state := `Battle_menu
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `Animating -> blank_m
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~terastallize:true ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that (List.rev !move_buttons)
    (equal_to ~printer:(String.concat ", ") [ "R"; "A"; "A" ])

(* Simulates a single blank camera-cut/fade frame during step_cursor on the
   move menu: step_cursor retries briefly instead of refusing slot 0. *)
let test_move_cursor_survives_single_none_frame _ =
  let state = ref `Battle_menu in
  let move_reads = ref 0 in
  let used_slots = ref [] in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A ->
        used_slots := 0 :: !used_slots;
        state := `Overworld
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu ->
        incr move_reads;
        if !move_reads = 2 then blank_m else move_menu_m 0
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that (List.rev !used_slots) (equal_to [ 0 ])

(* Simulates a single-frame Battle_party_menu yellow flash during a Terastallize
   animation: Switch_in debounce waits settle_ms, re-reads a blank frame, and
   retries instead of switching the active Pokemon out. *)
let test_switch_in_debounce_ignores_single_frame_flash _ =
  let state = ref `Battle_menu in
  let attacks = ref 0 in
  let flash_reads = ref 0 in
  let anim_b = ref 0 in
  let switched = ref false in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A ->
        incr attacks;
        state := if !attacks = 1 then `Tera_flash else `Overworld
    | `Tera_flash, Some Wire.A -> switched := true
    | `Tera_flash, Some Wire.B ->
        incr anim_b;
        if !anim_b >= 2 then state := `Battle_menu
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `Tera_flash ->
        incr flash_reads;
        if !flash_reads = 1 then party_menu_m 0 else blank_m
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that !switched (equal_to ~printer:string_of_bool false);
  assert_that !attacks (equal_to ~printer:string_of_int 2)

(* Simulates an A-only Gym Victory photo card after the battle: next_event
   presses B for the first 65 s, then switches to A so the card advances to the
   overworld. *)
let test_post_battle_presses_a_after_65s _ =
  let state = ref `Battle_menu in
  let b_during_card = ref 0 in
  let a_during_card = ref 0 in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A -> state := `Victory_card
    | `Victory_card, Some Wire.B -> incr b_during_card
    | `Victory_card, Some Wire.A ->
        incr a_during_card;
        state := `Overworld
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `Victory_card -> blank_m
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that (!b_during_card >= 650) (equal_to ~printer:string_of_bool true);
  assert_that !a_during_card (equal_to ~printer:string_of_int 1)

(* A Titan's talk: a teal dialog box, printing, then with its arrow. *)
let talk_m ~arrow : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      [
        ("sv.dialog_band", stats (20.0, 40.0, 45.0) 0.5);
        ( "sv.dialog_arrow",
          Wire.Color_count
            { fraction = (if arrow then 0.17 else 0.); mean = None } );
      ];
  }

(* "Use next Pokemon?" with Yes highlighted. *)
let use_next_m : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      [ ("sv.yes_row", yellow); ("sv.no_row", stats (242.0, 242.0, 242.0) 1.0) ];
  }

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

(* The black court after a battle: every party-row and action-menu box at the
   loss's measured black (21 summed, no spread), each made [shade] of it, plus
   [extra] probes on top. *)
let black_m ?(shade = fun (c : float) -> c) extra : Effects.measurements =
  let box = stats (shade 7.0, shade 7.0, shade 7.0) 0.0 in
  {
    seq = 1;
    t_ms = 0.;
    probes =
      extra
      @ List.init 6 (fun i -> (Printf.sprintf "sv.battle_party_menu.%d" i, box))
      @ List.init 4 (fun i -> (Printf.sprintf "sv.battle_menu.%d" i, box));
  }

(* The loss line on the black screen: a person's light grey box, printing. *)
let loss_line = [ ("sv.dialog_band", stats (242.0, 242.0, 242.0) 0.0) ]

(* [m] as the daemon measures it: only the probes the run subscribed. *)
let measured (m : Effects.measurements) =
  {
    m with
    probes = List.filter (fun (id, _) -> List.mem id !subscribed) m.probes;
  }

(* One attack, then [after] frames for [ms_each] of clock each (past the
   move's 3.2 s refusal check), then the overworld; the battle's result. Each
   frame carries only the probes the battle subscribed ({!measured}). *)
let battle_then ?(ms_each = 4_000) after =
  let state = ref `Battle_menu in
  let since = ref 0. in
  let rest = ref after in
  let clock = ref 0. in
  let on_submit cmds =
    clock := !clock +. 100.;
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A ->
        since := !clock;
        state := `After
    | _ -> ()
  in
  let rec current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `After -> (
        match !rest with
        | [] -> overworld_m
        | m :: tl ->
            if !clock -. !since >= float_of_int ms_each then (
              since := !clock;
              rest := tl;
              current_frame ())
            else m)
  in
  run_scripted ~on_submit
    ~current_frame:(fun () -> measured (current_frame ()))
    (fun () -> Trainer_battle.run ~picture ~log:ignore ())

(* A loss: the fade to black, the loss line on black, black again, then the
   overworld at the Pokecenter. The overworld is not taken for a won battle,
   in a battle without [confirm_intro] too (Katy's, Carmine's).
   The black reads the same at 0.9x and 1.1x brightness, every channel +12 and
   10% contrast toward grey. *)
let test_loss_fails_the_battle _ =
  List.iter
    (fun shade ->
      let res =
        battle_then [ black_m ~shade []; black_m ~shade loss_line; black_m [] ]
      in
      assert_that res
        (is_error_and_holds (contains_substring "the battle was lost")))
    [
      Fun.id;
      (fun c -> c *. 0.9);
      (fun c -> c *. 1.1);
      (fun c -> c +. 12.);
      (fun c -> c +. (0.1 *. (128. -. c)));
    ]

(* A win's fade to a cutscene: black with no dialog box (3.2 s at the Poison
   base's gate), then the overworld: the battle is over. *)
let test_win_black_without_talk_is_over _ =
  assert_that (battle_then ~ms_each:3_200 [ black_m [] ]) (equal_to (Ok ()))

let titan_phase () =
  (Titan_battle.live_game_steps ~moves:Sv_rules.Action.default_move_slots
     ~picture ~log:ignore)
    .play_phase
    ~end_on_dialog:true ~double:false

(* A Titan phase to its talk: a move, then the talk prints (nothing pressed)
   and ends the phase once its arrow shows, the talk left for the next step. *)
let test_titan_phase_ends_at_talk _ =
  let state = ref `Battle_menu in
  let presses_during_talk = ref 0 in
  let printing_reads = ref 0 in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A -> state := `Turn
    (* The B after a move's A (a refusal's message closed). *)
    | `Turn, Some Wire.B -> state := `Printing
    | (`Printing | `Talk), Some _ -> incr presses_during_talk
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `Turn -> blank_m
    | `Printing ->
        incr printing_reads;
        if !printing_reads > 3 then state := `Talk;
        talk_m ~arrow:false
    | `Talk -> talk_m ~arrow:true
  in
  let res = run_scripted ~on_submit ~current_frame titan_phase in
  assert_that res (equal_to (Ok ()));
  assert_that !presses_during_talk (equal_to ~printer:string_of_int 0)

(* The lead faints: "Use next Pokemon?" is answered Yes (A), the party list
   sends in slot 1, and the phase goes on to the talk. *)
let test_titan_faint_sends_in_next _ =
  let state = ref `Battle_menu in
  let party_cursor = ref 0 in
  let party_a = ref 0 in
  let sent_in = ref (-1) in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A -> state := `Use_next
    | `Use_next, Some Wire.A -> state := `Party_menu
    | `Party_menu, Some Wire.Down -> party_cursor := min 5 (!party_cursor + 1)
    | `Party_menu, Some Wire.A ->
        incr party_a;
        if !party_a >= 2 then (
          sent_in := !party_cursor;
          state := `Talk)
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `Use_next -> use_next_m
    | `Party_menu -> party_menu_m !party_cursor
    | `Talk -> talk_m ~arrow:true
  in
  let res = run_scripted ~on_submit ~current_frame titan_phase in
  assert_that res (equal_to (Ok ()));
  assert_that !sent_in (equal_to ~printer:string_of_int 1)

(* Between two phases: A on each line of the talk until the battle menu is
   back. *)
let test_titan_talk_cleared_to_battle_menu _ =
  let lines = ref 3 in
  let on_submit cmds =
    match first_button cmds with
    | Some Wire.A when !lines > 0 -> decr lines
    | _ -> ()
  in
  let current_frame () =
    if !lines > 0 then talk_m ~arrow:true else battle_menu_m 0
  in
  let res =
    run_scripted ~on_submit ~current_frame
      (Titan_battle.live_game_steps ~moves:Sv_rules.Action.default_move_slots
         ~picture ~log:ignore)
        .resume_after_talk
  in
  assert_that res (equal_to (Ok ()));
  assert_that !lines (equal_to ~printer:string_of_int 0)

(* The evolution scene's backdrop, as Sv_readers.Evolution_scene reads it off
   the menus' probes: the party rows cyan and the action menu's first rows
   lavender before the evolution, then bright and peach after the flash. *)
let scene_m ~left ~right : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      List.init 6 (fun i -> (Printf.sprintf "sv.battle_party_menu.%d" i, left))
      @ List.init 2 (fun i -> (Printf.sprintf "sv.battle_menu.%d" i, right));
  }

let before_m =
  scene_m
    ~left:(stats (60., 250., 255.) 8.)
    ~right:(stats (200., 200., 240.) 8.)

let lit_m =
  scene_m
    ~left:(stats (210., 240., 160.) 8.)
    ~right:(stats (255., 190., 170.) 8.)

(* After the winning move: the battle's last line (B), then the evolution
   scene (before and after the flash), then the overworld. The scene is let
   run with A, never B (B would cancel it), and the battle ends in the
   overworld. *)
let test_evolution_after_battle_runs _ =
  let state = ref `Battle_menu in
  let ticks = ref 0 in
  let scene_presses = ref [] in
  let lines = ref [] in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A -> state := `Turn
    (* The B after a move's A, then the first B on the battle's last line. *)
    | `Turn, Some Wire.B -> state := `Last_line
    | `Last_line, Some Wire.B -> state := `Scene
    | `Scene, b ->
        Option.iter
          (fun b -> scene_presses := Wire.string_of_button b :: !scene_presses)
          b;
        incr ticks
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `Turn | `Last_line -> blank_m
    | `Scene when !ticks < 5 -> before_m
    | `Scene when !ticks < 9 -> lit_m
    | `Scene -> overworld_m
  in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~picture ~log:(fun l -> lines := l :: !lines) ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that
    (List.mem "B" !scene_presses)
    (equal_to ~printer:string_of_bool false);
  assert_that
    (List.mem "A" !scene_presses)
    (equal_to ~printer:string_of_bool true);
  assert_that
    (String.concat "\n" (List.rev !lines))
    (contains_substring "Level up: slot 1: evolving, let it run.")

(* Closed-Bag frames are ignored by Battle_bag_use.read_rows even if their
   icon cells match an item: the battle backs out and attacks instead of
   acting on a closed-Bag read. *)
let test_closed_bag_frames_ignored_by_read_rows _ =
  let state = ref `Battle_menu in
  let menu_cursor = ref 0 and attacked = ref false and lines = ref [] in
  let closed_with_icons : Effects.measurements =
    {
      seq = 1;
      t_ms = 0.;
      probes =
        ("sv.battle_bag.header", stats (40., 60., 80.) 3.0)
        :: icon_cells [| Some Icons.Super_potion |];
    }
  in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.Down -> menu_cursor := min 3 (!menu_cursor + 1)
    | `Battle_menu, Some Wire.Up -> menu_cursor := max 0 (!menu_cursor - 1)
    | `Battle_menu, Some Wire.A when !menu_cursor = 2 -> state := `Bag_closed
    | `Battle_menu, Some Wire.A when !menu_cursor = 0 -> state := `Move_menu
    | `Bag_closed, Some Wire.B ->
        menu_cursor := 0;
        state := `Battle_menu
    | `Move_menu, Some Wire.A ->
        attacked := true;
        state := `Overworld
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> with_hp yellow_hp (battle_menu_m !menu_cursor)
    | `Bag_closed -> closed_with_icons
    | `Move_menu -> move_menu_m 0
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~heal:kind_rules ~bag_icons ~picture
          ~log:(fun l -> lines := l :: !lines)
          ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that !attacked (equal_to ~printer:string_of_bool true);
  assert_that
    (String.concat "\n" (List.rev !lines))
    (contains_substring "no hp item read in the Bag")

let () =
  run_test_tt_main
    ("Sv_actions.Trainer_battle"
    >::: [
           "a wild battle is fought, then fails"
           >:: test_wild_battle_fought_then_fails;
           "no ball button: the trainer's battle"
           >:: test_no_ball_button_is_the_trainers;
           "disabled move backing out to action menu rotates to slot 2"
           >:: test_disabled_move_backs_out_and_rotates;
           "a plan's moves are tried in its order" >:: test_plan_moves_in_order;
           "the wait for the next event is the caller's"
           >:: test_event_timeout_is_the_callers;
           "forced switch-in selects party slot 1" >:: test_forced_switch_in;
           "heals from Bag when active HP is low" >:: test_heals_when_hp_low;
           "guards: a heal loop broken after two heals"
           >:: test_heal_loop_broken;
           "guards: the potion skipped when the hit is over its heal"
           >:: test_potion_skipped_when_hit_over_heal;
           "guards: the potion used when it outpaces the hit"
           >:: test_heal_used_when_it_outpaces;
           "guards: an unread bar heals, two in a row at most"
           >:: test_unread_bar_heals;
           "guards: the first turn, no hit known, heals"
           >:: test_first_turn_unknown_hit;
           "guards: a heal measured at no gain is no measurement"
           >:: test_heal_measured_at_no_gain;
           "guards: the HP bar read once it has slid in"
           >:: test_bar_read_once_slid_in;
           "guards: every action menu logs the HP read"
           >:: test_menu_hp_logged_every_menu;
           "guards: a 0.00 HP bar read does not poison the guard"
           >:: test_zero_hp_menu_does_not_poison_guard;
           "ignores overworld false positive before first menu"
           >:: test_ignores_overworld_before_first_menu;
           "backs out of an open move list"
           >:: test_backs_out_of_an_open_move_list;
           "backs out of empty Bag and attacks"
           >:: test_heal_unavailable_falls_through;
           "heal rules: potion, then Full Heal on its shifted row"
           >:: test_heal_rules_poison_after_potion;
           "a Full Heal on row 2, then a potion on row 0"
           >:: test_full_heal_on_row_2;
           "by kind on Scarlet's Bag: Full Heal, then Super Potion"
           >:: test_kinds_on_scarlet_bag;
           "by kind on Violet's Bag: no cure, the Super Potion"
           >:: test_kinds_on_violet_bag;
           "the Bag reopening on row 2 steps up to row 0"
           >:: test_bag_reopens_on_a_lower_row;
           "a rule by item kind drops, for now" >:: test_kind_rule_drops;
           "a poison cure prefers the Antidote"
           >:: test_poison_cure_prefers_antidote;
           "a poison cure falls back to the Full Heal"
           >:: test_poison_cure_full_heal_alone;
           "no poison cure in the Bag gives no row" >:: test_poison_cure_none;
           "kind rules use the Antidote before the Full Heal"
           >:: test_kinds_use_antidote_first;
           "closed Bag frames are ignored when reading item icons"
           >:: test_closed_bag_frames_ignored_by_read_rows;
           "a failed heal rule drops only itself"
           >:: test_failed_rule_drops_only_itself;
           "a dropped A on the list is pressed again"
           >:: test_use_box_on_second_a;
           "a failed use is tried again at the next menu"
           >:: test_failed_use_tried_next_menu;
           "the older HP rule subscribes no badge probe"
           >:: test_hp_rule_reads_no_badge;
           "terastallizes once on turn 1 and not turn 2"
           >:: test_terastallizes_once_on_turn_1;
           "step_cursor survives a single None frame on move menu"
           >:: test_move_cursor_survives_single_none_frame;
           "switch_in debounce ignores single-frame party menu flash"
           >:: test_switch_in_debounce_ignores_single_frame_flash;
           "post-battle presses A after 65 s to clear A-only victory card"
           >:: test_post_battle_presses_a_after_65s;
           "a Titan phase ends at its talk, pressing nothing on it"
           >:: test_titan_phase_ends_at_talk;
           "a Titan battle's faint: Use next Yes, then slot 1 sent in"
           >:: test_titan_faint_sends_in_next;
           "a Titan's talk between phases: A until the battle menu"
           >:: test_titan_talk_cleared_to_battle_menu;
           "an evolution after the battle runs with A, never B"
           >:: test_evolution_after_battle_runs;
           "a loss (a talk on a black screen) fails the battle"
           >:: test_loss_fails_the_battle;
           "a win's black fade without a talk ends the battle"
           >:: test_win_black_without_talk_is_over;
         ])
