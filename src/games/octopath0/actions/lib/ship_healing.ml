module Character = Octopath0_readers.Character
module Place = Octopath0_readers.Party_place
module Cards = Octopath0_readers.Party_cards
module Menu = Octopath0_readers.Ship_menu
module Item = Octopath0_readers.Healing_item
module Walk = Ship_menu_walk

type game_steps = {
  menu : Menu.t Game_screen.game_steps;
  read_party : unit -> (Healing_plan.party, string) result;
  read_members : unit -> ((Place.t * Character.t) list, string) result;
  read_money : unit -> (int, string) result;
  read_items : unit -> ((Item.t * int) list, string) result;
}

type result = {
  money : int;
  fallen : int;
  sp_spent : int;
  items_used : int;
  sp_found : int;
  sp_left : int;
  fit : (unit, string) Stdlib.result;
}

let ( let* ) = Result.bind

(* A cast's numbers and two cards changing places settle in this time. *)
let cast_ms = 1800
let swap_ms = 1000
let down_to target row = if row < target then Wire.Down else Up

(* A on this row of the main list. *)
let open_row steps row =
  let* () =
    Walk.move steps.menu ~what:"the main menu's hand"
      ~read:(fun s -> s.main_row)
      ~toward:(down_to row) row
  in
  steps.menu.press Wire.A;
  Ok ()

let open_healer steps who =
  let* () = open_row steps Menu.recovery_row in
  let* _ = Walk.expect steps.menu ~what:"恢復技能" (Walk.on Recovery) in
  let* () =
    Walk.move steps.menu ~what:"the healers' list"
      ~read:(fun s -> s.healer)
      ~toward:(fun _ -> Down)
      who
  in
  steps.menu.press Wire.A;
  Result.map ignore
    (Walk.expect steps.menu ~what:(who.Character.name ^ "'s first skill")
       (fun s -> s.on_first_skill))

let sp_of party who =
  List.find_map
    (fun (_, (c : Cards.card)) ->
      if c.member = who then Some c.sp.now else None)
    party

(* The healer's first skill, cast once on the targets the game marks, which
   [allowed] checks before anything is spent. *)
let cast steps ~before ~allowed who =
  let* () = open_healer steps who in
  steps.menu.press Wire.A;
  let* s =
    Walk.expect steps.menu ~what:"the skill's target" (fun s ->
        s.card_hands <> [])
  in
  if not (List.for_all allowed s.card_hands) then
    Error (who.Character.name ^ "'s skill marks a member it should not")
  else (
    steps.menu.press Wire.A;
    steps.menu.wait cast_ms;
    let* after = steps.read_party () in
    if sp_of after who < sp_of before who then Walk.back_to_main steps.menu
    else Error (who.Character.name ^ "'s skill was not cast"))

let toward (target : Place.t) (here : Place.t) =
  match (here.side, target.side) with
  | Front, Back -> Wire.Right
  | Back, Front -> Left
  | Front, Front | Back, Back -> if here.row < target.row then Down else Up

(* A picked member keeps a hand of its own, so the moving hand is the other one
   once it has left. *)
let moving_hand ~picked (s : Menu.t) =
  match s.card_hands with
  | [ at ] -> Some at
  | hands -> (
      match List.filter (fun at -> Some at <> picked) hands with
      | [ at ] -> Some at
      | _ -> None)

let pick ?picked steps place =
  let hand = moving_hand ~picked in
  let* () =
    Walk.move steps.menu ~what:"the formation's hand" ~read:hand
      ~toward:(toward place) place
  in
  steps.menu.press Wire.A;
  Ok ()

let swap steps a b =
  let* before = steps.read_members () in
  steps.menu.press Wire.Y;
  let* _ = Walk.expect steps.menu ~what:"編組隊伍" (Walk.on Formation) in
  let* () = pick steps a in
  let* () = pick ~picked:a steps b in
  steps.menu.wait swap_ms;
  let* after = steps.read_members () in
  let at place members = List.assoc_opt place members in
  if at a after = at b before && at b after = at a before then
    Walk.back_to_main steps.menu
  else Error "the two members did not change places"

(* The bag's list of healing items, with the hand in it. *)
let open_bag steps =
  let* () = open_row steps Menu.items_row in
  let* _ = Walk.expect steps.menu ~what:"道具" (Walk.on Items) in
  let tab (s : Menu.t) = if Walk.on Items s then Some s.healing_tab else None in
  let* () =
    Walk.move steps.menu ~what:"the bag's tab of healing items" ~read:tab
      ~toward:(fun _ -> Down)
      true
  in
  steps.menu.press Wire.A;
  Result.map ignore
    (Walk.expect steps.menu ~what:"the hand in the bag" (fun s ->
         s.item_row <> None))

(* What the item is for: a plum gives SP, an olive HP. *)
let worked (item : Item.t) place ~before ~after =
  let points party =
    Option.map
      (fun (c : Cards.card) ->
        match item with Sp_plum -> c.sp.now | Revive_olive -> c.hp.now)
      (List.assoc_opt place party)
  in
  points after > points before

let use_item steps ~before item place =
  let* () = open_bag steps in
  let* rows = steps.read_items () in
  match List.assoc_opt item rows with
  | None -> Error ("the bag shows no " ^ Item.name item)
  | Some row ->
      let* () =
        Walk.move steps.menu ~what:"the hand in the bag"
          ~read:(fun s -> s.item_row)
          ~toward:(down_to row) row
      in
      steps.menu.press Wire.A;
      let* () =
        Walk.move steps.menu ~what:"the item's target"
          ~read:(moving_hand ~picked:None) ~toward:(toward place) place
      in
      steps.menu.press Wire.A;
      steps.menu.wait cast_ms;
      let* after = steps.read_party () in
      if worked item place ~before ~after then Walk.back_to_main steps.menu
      else Error (Item.name item ^ " did not work")

let do_step ~(setup : Party_setup.t) steps party = function
  | Healing_plan.Revive ->
      steps.menu.log "Healing: reviving a fallen member.";
      let is_down place =
        match List.assoc_opt place party with
        | Some (c : Cards.card) -> c.hp.now = 0
        | None -> false
      in
      cast steps ~before:party ~allowed:is_down setup.reviver
  | Heal_front ->
      steps.menu.log "Healing: healing the front.";
      let in_front (p : Place.t) = p.side = Front in
      cast steps ~before:party ~allowed:in_front setup.healer
  | Use_item (item, place) ->
      steps.menu.log
        (Printf.sprintf "Healing: %s for %s." (Item.name item)
           (Place.text place));
      use_item steps ~before:party item place
  | Swap (a, b) ->
      steps.menu.log
        (Printf.sprintf "Healing: swapping %s and %s." (Place.text a)
           (Place.text b));
      swap steps a b
  | Ready -> Ok ()

(* Eight revivals, and a few heals and swaps for each member. *)
let most_steps = 40

type spent = { sp : int; items : int }

let spend spent step ~before ~after =
  match step with
  | Healing_plan.Use_item _ -> { spent with items = spent.items + 1 }
  | Revive | Heal_front | Swap _ | Ready ->
      { spent with sp = (spent.sp + Healing_plan.(sp before - sp after)) }

(* The healed party, and what healing it took beyond [spent]. *)
let rec heal_party ~setup steps ~left ~spent party =
  let* step = Healing_plan.next ~setup party in
  match step with
  | Ready -> Ok (party, spent)
  | _ when left = 0 -> Error "the party is still not healed"
  | step ->
      let* () = do_step ~setup steps party step in
      let* after = steps.read_party () in
      let spent = spend spent step ~before:party ~after in
      heal_party ~setup steps ~left:(left - 1) ~spent after

let heal ~setup steps =
  let* () = Walk.open_menu steps.menu in
  let* money = steps.read_money () in
  let* found = steps.read_party () in
  let* healed, spent =
    heal_party ~setup steps ~left:most_steps ~spent:{ sp = 0; items = 0 } found
  in
  let* () = Walk.close_menu steps.menu in
  Ok
    {
      money;
      fallen = Healing_plan.fallen found;
      sp_spent = spent.sp;
      items_used = spent.items;
      sp_found = Healing_plan.sp found;
      sp_left = Healing_plan.sp healed;
      fit = Healing_plan.check_ready ~setup healed;
    }

let most_reads = 12
let reread_ms = 300

(* A number may be read while it counts up or a card fades: two reads in a row
   must agree. *)
let agreeing_reads ~what read =
  let rec go last left =
    match Option.bind (Switch.Fresh_frame.read ()) read with
    | Some value when last = Some value -> Ok value
    | _ when left = 0 -> Error (what ^ " cannot be read")
    | value ->
        Switch.Switch_presses.wait reread_ms;
        go value (left - 1)
  in
  go None most_reads

let live_game_steps ~log ~party ~picture =
  let name_probes = Cards.name_probes ~picture in
  let number_probes = Cards.number_probes ~picture in
  let reading probes ~what read () =
    Effects.with_probes probes (fun () -> agreeing_reads ~what read)
  in
  {
    menu = Game_screen.live_game_steps ~log (Menu.read ~party);
    read_party =
      reading
        (name_probes @ number_probes)
        ~what:"the party's cards" (Cards.cards ~party);
    read_members =
      reading name_probes ~what:"the party's names" (Cards.members ~party);
    read_money =
      reading
        (name_probes @ Cards.money_probe ~picture)
        ~what:"the money" (Cards.money ~party);
    read_items =
      reading (Menu.item_probes ~picture) ~what:"the bag's items" (fun m ->
          Some (Menu.item_rows m));
  }
