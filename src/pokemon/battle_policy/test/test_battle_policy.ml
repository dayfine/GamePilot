open Battle_policy

let failed = ref 0

let check name cond =
  if cond then Printf.printf "ok battle_policy - %s\n" name
  else (
    incr failed;
    Printf.eprintf "FAIL battle_policy - %s\n" name)

let item_of = function
  | Turn_policy.Use_item { item; _ } -> Some item
  | Attack _ -> None

let is_attack = function Turn_policy.Attack _ -> true | Use_item _ -> false

let dewgong =
  {
    Turn_policy.speed = 93;
    likely = 17.0;
    mean = 10.0;
    max_hit = 37.0;
    normal_max = 30.0;
    lowers_accuracy = false;
    explodes = false;
    phazes = false;
    charges = false;
  }

let cloyster =
  {
    Turn_policy.speed = 91;
    likely = 0.0;
    mean = 0.0;
    max_hit = 0.0;
    normal_max = 12.0;
    lowers_accuracy = false;
    explodes = false;
    phazes = false;
    charges = true;
  }

let onix_roar =
  {
    Turn_policy.speed = 81;
    likely = 26.0;
    mean = 16.0;
    max_hit = 63.0;
    normal_max = 31.0;
    lowers_accuracy = false;
    explodes = false;
    phazes = true;
    charges = false;
  }

let machamp =
  {
    Turn_policy.speed = 83;
    likely = 0.0;
    mean = 40.0;
    max_hit = 150.0;
    normal_max = 75.0;
    lowers_accuracy = false;
    explodes = false;
    phazes = false;
    charges = false;
  }

let pidgeot =
  {
    Turn_policy.speed = 130;
    likely = 35.0;
    mean = 24.0;
    max_hit = 75.0;
    normal_max = 37.0;
    lowers_accuracy = true;
    explodes = false;
    phazes = false;
    charges = false;
  }

let full_bag =
  [
    ("potion", 4);
    ("super-potion", 6);
    ("full-restore", 9);
    ("full-heal", 4);
    ("awakening", 1);
    ("antidote", 1);
    ("parlyz-heal", 1);
    ("x-special", 15);
    ("x-speed", 5);
    ("x-accuracy", 3);
    ("guard-spec", 2);
    ("elixir", 1);
  ]

let mk_view ?(hp = 160.0) ?(max_hp = 160.0) ?(status = Turn_policy.Healthy)
    ?(lead_speed = 95) ?(foe_index = 0) ?(foe_name = "dewgong")
    ?(foe_fill = 1.0) ?(foe_charging = false) ?(surf_empty = false) () =
  {
    Turn_policy.hp;
    max_hp;
    status;
    lead_speed;
    foe_index;
    foe_name;
    foe_fill;
    foe_charging;
    sun_turns = 0;
    surf_empty;
  }

let test_budget () =
  let b =
    Fight_budget.make ~full_restore:1 ~x_special:2 ~elixir:1 ~hyper_potion:1 ()
  in
  check "budget left for full-restore"
    (Fight_budget.left b "full-restore" = Some 1);
  check "max-elixir aliases elixir" (Fight_budget.left b "max-elixir" = Some 1);
  check "max-potion aliases hyper-potion"
    (Fight_budget.left b "max-potion" = Some 1);
  check "super-potion is unbudgeted" (Fight_budget.left b "super-potion" = None);
  let b1 = Fight_budget.spend b "full-restore" in
  let b2 = Fight_budget.spend b1 "full-restore" in
  check "spend floors at 0" (b2.full_restore = 0);
  check "within false when budget spent"
    (not (Fight_budget.within ~bag:full_bag ~budget:(Some b1) "full-restore"));
  check "within true for unbudgeted super-potion"
    (Fight_budget.within ~bag:full_bag ~budget:(Some b1) "super-potion")

let test_medicine_sizing () =
  let policy =
    {
      Turn_policy.goals = Turn_policy.make_setup_goals ();
      foes = [ dewgong; machamp ];
      badge_speed_mult = 1.1;
    }
  in
  let st =
    Turn_policy.start ~budget:(Fight_budget.make ~full_restore:1 ()) ()
  in
  (* Dewgong D=30, mean=10 -> D+mean=40 <= 50: Super Potion wins over Full Restore! *)
  let _, d1 =
    Turn_policy.choose policy ~bag:full_bag st
      (mk_view ~hp:25.0 ~foe_index:0 ())
  in
  check "KO risk vs Dewgong picks super-potion (not full-restore)"
    (item_of d1 = Some "super-potion");
  (* Machamp D=75, mean=40 -> D+mean=115 > 50: Full Restore chosen. *)
  let _, d2 =
    Turn_policy.choose policy ~bag:full_bag st
      (mk_view ~hp:60.0 ~foe_index:1 ~foe_name:"machamp" ())
  in
  check "KO risk vs Machamp picks full-restore"
    (item_of d2 = Some "full-restore");
  (* Respects full-restore budget cap on KO risk: falls back to super-potion. *)
  let st0 = Turn_policy.start ~budget:Fight_budget.empty () in
  let _, d3 =
    Turn_policy.choose policy ~bag:full_bag st0
      (mk_view ~hp:60.0 ~foe_index:1 ~foe_name:"machamp" ())
  in
  check "KO risk respects full-restore budget (falls back to super-potion)"
    (item_of d3 = Some "super-potion");
  (* D >= max_hp: no medicine helps -> attack. *)
  let lethal = { machamp with normal_max = 170.0 } in
  let p_lethal = { policy with foes = [ lethal ] } in
  let _, d4 =
    Turn_policy.choose p_lethal ~bag:full_bag st (mk_view ~hp:100.0 ())
  in
  check "D >= max_hp attacks instead of futile heal" (is_attack d4);
  (* Outspeeding a red-HP foe (<= 25%) finishes it instead of healing. *)
  let _, d5 =
    Turn_policy.choose policy ~bag:full_bag st
      (mk_view ~hp:40.0 ~foe_index:1 ~foe_name:"machamp" ~foe_fill:0.17 ())
  in
  check "KO risk attacks to finish red-HP foe when faster" (is_attack d5);
  (* Outspeeding a foe with likely=0 (e.g. Rhydon 4x weak to Surf) attacks at once. *)
  let rhydon = { machamp with speed = 70; likely = 0.0; normal_max = 91.0 } in
  let p_rhydon = { policy with foes = [ rhydon ] } in
  let st_spa2 = { st with spa = 2 } in
  let _, d6 =
    Turn_policy.choose p_rhydon ~bag:full_bag st_spa2
      (mk_view ~hp:80.0 ~foe_index:0 ~foe_name:"rhydon" ~foe_fill:1.0 ())
  in
  check "KO risk attacks when faster and foe likely=0 (1HKO)" (is_attack d6)

let test_reserve_heal_and_setup () =
  let policy =
    {
      Turn_policy.goals = Turn_policy.make_setup_goals ~spa:4 ();
      foes = [ dewgong ];
      badge_speed_mult = 1.1;
    }
  in
  let budget = Fight_budget.make ~full_restore:1 ~x_special:4 () in
  let st = Turn_policy.start ~budget () in
  (* reserve = min(120, 30 + 3*10) = 60. At 90 HP -> use x-special directly! *)
  let _, d1 =
    Turn_policy.choose policy ~bag:full_bag st (mk_view ~hp:90.0 ())
  in
  check "HP >= reserve uses x-special without healing"
    (item_of d1 = Some "x-special");
  (* At 50 HP (< reserve 60): potion gives 70 - 10 = 60 >= 60 -> potion! *)
  let _, d2a =
    Turn_policy.choose policy ~bag:full_bag st (mk_view ~hp:50.0 ())
  in
  check "HP < reserve picks potion when +20 clears reserve"
    (item_of d2a = Some "potion");
  (* At 45 HP (< reserve 60): potion gives 55 < 60, super-potion gives 85 >= 60 -> super-potion! *)
  let _, d2 =
    Turn_policy.choose policy ~bag:full_bag st (mk_view ~hp:45.0 ())
  in
  check "HP < reserve picks super-potion when potion is too small"
    (item_of d2 = Some "super-potion");
  (* Against Machamp (D=75, mean=40, reserve=120) at 80 HP with FR budget 0 -> drops setup! *)
  let p_m = { policy with foes = [ machamp ] } in
  let st_no_fr =
    Turn_policy.start ~budget:(Fight_budget.make ~x_special:4 ()) ()
  in
  let _, d3 =
    Turn_policy.choose p_m ~bag:full_bag st_no_fr
      (mk_view ~hp:80.0 ~foe_name:"machamp" ())
  in
  check "over-budget reserve heal drops setup and attacks" (is_attack d3)

let test_status_and_poison () =
  let policy =
    {
      Turn_policy.goals = Turn_policy.make_setup_goals ();
      foes = [ dewgong ];
      badge_speed_mult = 1.1;
    }
  in
  let st = Turn_policy.start () in
  (* Asleep at safe HP -> awakening, never full-restore. *)
  let _, d1 =
    Turn_policy.choose policy ~bag:full_bag st
      (mk_view ~hp:120.0 ~status:Asleep ())
  in
  check "asleep at safe HP uses awakening" (item_of d1 = Some "awakening");
  (* Paralyzed at safe HP -> parlyz-heal. *)
  let _, d2 =
    Turn_policy.choose policy ~bag:full_bag st
      (mk_view ~hp:120.0 ~status:Paralyzed ())
  in
  check "paralyzed at safe HP uses parlyz-heal" (item_of d2 = Some "parlyz-heal");
  (* An antidote does nothing for a burn. *)
  let _, d_either =
    Turn_policy.choose policy ~bag:full_bag st
      (mk_view ~hp:120.0 ~status:Poisoned_or_burned ())
  in
  check "poisoned or burned at safe HP uses full-heal"
    (item_of d_either = Some "full-heal");
  let _, d_no_full_heal =
    Turn_policy.choose policy
      ~bag:(List.remove_assoc "full-heal" full_bag)
      st
      (mk_view ~hp:120.0 ~status:Poisoned_or_burned ())
  in
  check "poisoned or burned at safe HP attacks without a full-heal"
    (is_attack d_no_full_heal);
  (* Poisoned at HP=45 <= D (30 + 20 poison = 50) -> full-restore (status + KO risk). *)
  let _, d3 =
    Turn_policy.choose policy ~bag:full_bag st
      (mk_view ~hp:45.0 ~status:Poisoned ())
  in
  check "poisoned at KO risk (including 1/8 residual) uses full-restore"
    (item_of d3 = Some "full-restore")

let test_escalation_guard () =
  let policy =
    {
      Turn_policy.goals = Turn_policy.make_setup_goals ();
      foes = [ dewgong ];
      badge_speed_mult = 1.1;
    }
  in
  let v = mk_view ~hp:25.0 ~foe_fill:1.0 () in
  let st = Turn_policy.start () in
  let st = Turn_policy.item_used st v "super-potion" in
  let st = Turn_policy.item_used st v "super-potion" in
  (* 2 super-potions in a row with foe bar unmoved at KO risk -> escalate to full-restore. *)
  let _, d1 = Turn_policy.choose policy ~bag:full_bag st v in
  check "2 super-potions at KO risk escalates to full-restore"
    (item_of d1 = Some "full-restore");
  (* After full-restore, 3rd medicine turn at KO risk -> attacks (no loop). *)
  let st = Turn_policy.item_used st v "full-restore" in
  let _, d2 = Turn_policy.choose policy ~bag:full_bag st v in
  check "no 3rd medicine after full-restore -> attacks" (is_attack d2);
  (* Setup item resets medicine streak! *)
  let st_reset = Turn_policy.item_used st v "x-special" in
  check "setup item resets medicine_streak" (st_reset.medicine_streak = 0)

let test_special_foes () =
  let policy =
    {
      Turn_policy.goals =
        Turn_policy.make_setup_goals ~spa:2 ~outspeed:true ~guard_accuracy:true
          ();
      foes = [ onix_roar; cloyster; pidgeot ];
      badge_speed_mult = 1.1;
    }
  in
  let st = Turn_policy.start () in
  (* Onix phazes -> skips setup and attacks. *)
  let _, d1 =
    Turn_policy.choose policy ~bag:full_bag st
      (mk_view ~hp:160.0 ~foe_index:0 ~foe_name:"onix" ())
  in
  check "phazing foe skips setup" (is_attack d1);
  (* Cloyster Dive: charges=true, not charging -> D=0 -> at 10 HP no KO risk, sets up if HP>=0. *)
  let _, d2 =
    Turn_policy.choose policy ~bag:full_bag st
      (mk_view ~hp:10.0 ~foe_index:1 ~foe_name:"cloyster" ~foe_charging:false ())
  in
  check "charging foe not charging has D=0" (item_of d2 = Some "x-special");
  (* Pidgeot lowers_accuracy -> Guard Spec first, then X Special while Mist active. *)
  let st, d3 =
    Turn_policy.choose policy ~bag:full_bag st
      (mk_view ~hp:160.0 ~foe_index:2 ~foe_name:"pidgeot" ())
  in
  check "accuracy-lowering foe gets guard-spec first"
    (item_of d3 = Some "guard-spec");
  let st = Turn_policy.item_used st (mk_view ~foe_index:2 ()) "guard-spec" in
  let _, d4 =
    Turn_policy.choose policy ~bag:full_bag st
      (mk_view ~hp:160.0 ~foe_index:2 ~foe_name:"pidgeot" ())
  in
  check "next turn under Mist uses x-special" (item_of d4 = Some "x-special");
  let count ?same_menu st =
    fst
      (Turn_policy.choose ?same_menu policy ~bag:full_bag st
         (mk_view ~foe_index:2 ~foe_name:"pidgeot" ()))
  in
  let menu = count st in
  let again = count ~same_menu:true (count ~same_menu:true menu) in
  check "a menu takes one turn off Mist" (menu.mist_turns = st.mist_turns - 1);
  check "asked again at the menu, Mist keeps its turns"
    (again.mist_turns = menu.mist_turns);
  check "the next menu counts again"
    ((count again).mist_turns = menu.mist_turns - 1);
  (* Surf empty -> uses elixir. *)
  let _, d5 =
    Turn_policy.choose policy ~bag:full_bag st
      (mk_view ~hp:160.0 ~foe_index:0 ~surf_empty:true ())
  in
  check "surf_empty uses elixir" (item_of d5 = Some "elixir")

let test_between_fights () =
  let reserve = [ ("full-restore", 7); ("super-potion", 2) ] in
  (* Missing 35 HP -> 1 super-potion, NOT full-restore. *)
  let p1 =
    Between_fights.plan ~reserve
      { hp = 125; max_hp = 160; status = Healthy; bag = full_bag }
  in
  check "missing 35 HP uses 1 super-potion" (p1 = [ "super-potion" ]);
  (* Missing 85 HP with 4 spare super-potions -> 2 super-potions. *)
  let p2 =
    Between_fights.plan ~reserve
      { hp = 75; max_hp = 160; status = Healthy; bag = full_bag }
  in
  check "missing 85 HP uses 2 super-potions"
    (p2 = [ "super-potion"; "super-potion" ]);
  (* Missing 147 HP with 0 spare full-restores and 4 spare super-potions -> 3 super-potions! *)
  let p3b =
    Between_fights.plan
      ~reserve:[ ("full-restore", 9); ("super-potion", 2) ]
      { hp = 13; max_hp = 160; status = Healthy; bag = full_bag }
  in
  check "missing 147 HP with 0 spare FR uses 3 super-potions to full"
    (p3b = [ "super-potion"; "super-potion"; "super-potion" ]);
  (* Missing 130 HP -> 1 full-restore. *)
  let p3 =
    Between_fights.plan ~reserve
      { hp = 30; max_hp = 160; status = Healthy; bag = full_bag }
  in
  check "missing 130 HP uses full-restore" (p3 = [ "full-restore" ]);
  (* Poisoned + missing 130 HP -> single full-restore (no separate antidote). *)
  let p4 =
    Between_fights.plan ~reserve
      { hp = 30; max_hp = 160; status = Poisoned; bag = full_bag }
  in
  check "poisoned + missing 130 HP uses single full-restore"
    (p4 = [ "full-restore" ]);
  (* Poisoned + missing 30 HP -> antidote + super-potion. *)
  let p5 =
    Between_fights.plan ~reserve
      { hp = 130; max_hp = 160; status = Poisoned; bag = full_bag }
  in
  check "poisoned + missing 30 HP uses antidote + super-potion"
    (p5 = [ "antidote"; "super-potion" ]);
  let burned bag =
    Between_fights.plan ~reserve
      { hp = 130; max_hp = 160; status = Poisoned_or_burned; bag }
  in
  check "poisoned or burned uses a full-heal, not an antidote"
    (burned full_bag = [ "full-heal"; "super-potion" ]);
  check "without full-heals no other status's cure is spent"
    (burned (List.remove_assoc "full-heal" full_bag) = [ "super-potion" ]);
  (* Champion with need_elixir -> appends elixir. *)
  let p6 =
    Between_fights.plan ~need_elixir:true ~reserve:[]
      { hp = 120; max_hp = 160; status = Healthy; bag = full_bag }
  in
  check "champion top-up appends elixir" (p6 = [ "super-potion"; "elixir" ]);
  (* Contract check pass & fail. *)
  check "contract passes when bag meets requirements"
    (Between_fights.check_contract ~bag:full_bag
       ~contract:[ ("full-restore", 9); ("x-special", 15) ]
    = Ok ());
  check "contract reports exact shortages"
    (Between_fights.check_contract ~bag:full_bag
       ~contract:[ ("full-restore", 10); ("elixir", 2) ]
    = Error [ "full-restore 9/10"; "elixir 1/2" ])

let () =
  test_budget ();
  test_medicine_sizing ();
  test_reserve_heal_and_setup ();
  test_status_and_poison ();
  test_escalation_guard ();
  test_special_foes ();
  test_between_fights ();
  if !failed > 0 then exit 1
