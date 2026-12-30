module Character = Octopath0_readers.Character
module Place = Octopath0_readers.Party_place
module Party = Scripted_party
module Cards = Octopath0_readers.Party_cards
module Menu = Octopath0_readers.Ship_menu
module Item = Octopath0_readers.Healing_item

type member =
  (Character.t
  [@printer fun out (who : Character.t) -> Format.pp_print_string out who.name])
[@@deriving show]

type place =
  (Place.t[@printer fun out at -> Format.pp_print_string out (Place.text at)])
[@@deriving show]

type item =
  (Item.t[@printer fun out it -> Format.pp_print_string out (Item.name it)])
[@@deriving show]

type action =
  | Casts of member
  | Uses of item * place
  | Swaps of place * place
  | Presses_plus
[@@deriving show { with_path = false }]

type screen =
  | Ship
  | Main of int
  | Healers of Character.t
  | Skill of Character.t
  | Targets of Character.t
  | Tabs of bool  (** the healing tab is chosen *)
  | Bag of int
  | Item_target of { item : Item.t; hand : Place.t }
  | Formation of { hand : Place.t; picked : Place.t option }

type game = {
  mutable screen : screen;
  mutable main_row : int;
  mutable party : Octopath0_actions.Healing_plan.party;
  bag : (Item.t * int) list;  (** the items' rows *)
  swaps_work : bool;
  mutable did : action list;  (** the last first *)
}

let most_hp = 2000
let most_sp = 160
let items_row = 3
let main_rows = 10
let healed = 730
let revived = 600

let start ?(hp = []) ?(sp = []) ?(at = []) ?(swaps_work = true)
    ?(bag = [ (Item.Sp_plum, 6); (Revive_olive, 11) ]) () =
  let card (member, home) =
    let of_ given most : Cards.points =
      { now = Option.value ~default:most (List.assoc_opt member given); most }
    in
    let place = Option.value ~default:home (List.assoc_opt member at) in
    (place, { Cards.member; hp = of_ hp most_hp; sp = of_ sp most_sp })
  in
  {
    screen = Ship;
    main_row = items_row;
    party = List.map card Party.setup.homes;
    bag;
    swaps_work;
    did = [];
  }

let note game action = game.did <- action :: game.did
let down (_, (c : Cards.card)) = c.hp.now = 0

let marked game who =
  let first_down =
    match List.find_opt down game.party with Some (p, _) -> [ p ] | None -> []
  in
  let hurt ((p : Place.t), (c : Cards.card)) =
    p.side = Front && c.hp.now < c.hp.most
  in
  if who = Party.reviver then first_down
  else List.map fst (List.filter hurt game.party)

let change game place f =
  game.party <-
    List.map (fun (p, c) -> (p, if p = place then f c else c)) game.party

let cast game who =
  let gain = if who = Party.reviver then revived else healed in
  let cost = if who = Party.reviver then 24 else 12 in
  let targets = marked game who in
  let pay (c : Cards.card) =
    if c.member = who then { c with sp = { c.sp with now = c.sp.now - cost } }
    else c
  in
  let heal (c : Cards.card) =
    { c with hp = { c.hp with now = Int.min c.hp.most (c.hp.now + gain) } }
  in
  game.party <- List.map (fun (p, c) -> (p, pay c)) game.party;
  List.iter (fun p -> change game p heal) targets;
  note game (Casts who);
  if marked game who = [] then game.screen <- Skill who

let exchange game a b =
  note game (Swaps (a, b));
  let place p = if p = a then b else if p = b then a else p in
  if game.swaps_work then
    game.party <- List.map (fun (p, c) -> (place p, c)) game.party

let plum_sp = 40

let use game (item : Item.t) at =
  note game (Uses (item, at));
  change game at (fun c ->
      match item with
      | Sp_plum ->
          { c with sp = { c.sp with now = min c.sp.most (c.sp.now + plum_sp) } }
      | Revive_olive -> { c with hp = { c.hp with now = revived } })

let press_a game =
  match game.screen with
  | Main r when r = Menu.recovery_row -> game.screen <- Healers Party.healer
  | Healers who -> game.screen <- Skill who
  | Skill who -> if marked game who <> [] then game.screen <- Targets who
  | Targets who -> cast game who
  | Formation { hand; picked = None } ->
      game.screen <- Formation { hand; picked = Some hand }
  | Formation { hand; picked = Some first } ->
      exchange game first hand;
      game.screen <- Formation { hand; picked = None }
  | Main r when r = Menu.items_row -> game.screen <- Tabs false
  | Tabs true -> game.screen <- Bag 0
  | Bag row ->
      List.iter
        (fun (item, at) ->
          if at = row then
            game.screen <-
              Item_target { item; hand = { row = 0; side = Front } })
        game.bag
  | Item_target { item; hand } -> use game item hand
  | Tabs false | Main _ | Ship -> ()

let press_b game =
  match game.screen with
  | Main _ -> game.screen <- Ship
  | Healers _ | Formation _ | Tabs _ -> game.screen <- Main game.main_row
  | Skill who -> game.screen <- Healers who
  | Targets who -> game.screen <- Skill who
  | Bag _ -> game.screen <- Tabs true
  | Item_target _ -> game.screen <- Bag 0
  | Ship -> ()

let turn_row by count row = (row + by + count) mod count
let bag_rows = 19

let press_card (hand : Place.t) by = function
  | Wire.Left -> { hand with side = Place.Front }
  | Right -> { hand with side = Back }
  | _ -> { hand with row = turn_row by 4 hand.row }

let press_arrow game (button : Wire.button) =
  let by = if button = Up then -1 else 1 in
  match game.screen with
  | Main r ->
      game.main_row <- turn_row by main_rows r;
      game.screen <- Main game.main_row
  | Healers who ->
      game.screen <-
        Healers (if who = Party.healer then Party.reviver else Party.healer)
  | Formation { hand; picked } ->
      game.screen <- Formation { hand = press_card hand by button; picked }
  | Item_target { item; hand } ->
      game.screen <- Item_target { item; hand = press_card hand by button }
  | Tabs _ -> game.screen <- Tabs (button = Down)
  | Bag row -> game.screen <- Bag (turn_row by bag_rows row)
  | Skill _ | Targets _ | Ship -> ()

let press game (button : Wire.button) =
  match (button, game.screen) with
  | A, _ -> press_a game
  | B, _ -> press_b game
  | X, Ship -> game.screen <- Main game.main_row
  | Y, Main _ ->
      game.screen <-
        Formation { hand = { row = 0; side = Front }; picked = None }
  | (Up | Down | Left | Right), _ -> press_arrow game button
  | Plus, _ -> note game Presses_plus
  | _ -> ()

let shown game : Menu.t =
  let page ?main_row ?healer ?(on_first_skill = false) ?(card_hands = [])
      ?(healing_tab = false) ?item_row page =
    {
      Menu.page;
      main_row;
      healer;
      on_first_skill;
      card_hands;
      healing_tab;
      item_row;
    }
  in
  match game.screen with
  | Ship -> page None
  | Main main_row -> page ~main_row (Some Main)
  | Healers healer -> page ~healer (Some Recovery)
  | Skill healer -> page ~healer ~on_first_skill:true (Some Recovery)
  | Targets healer ->
      page ~healer ~card_hands:(marked game healer) (Some Recovery)
  | Tabs healing_tab -> page ~healing_tab (Some Items)
  | Bag item_row -> page ~healing_tab:true ~item_row (Some Items)
  | Item_target { hand; _ } ->
      page ~healing_tab:true ~card_hands:[ hand ] (Some Items)
  | Formation { hand; picked } ->
      let left_behind =
        List.filter (fun at -> at <> hand) (Option.to_list picked)
      in
      page ~card_hands:(left_behind @ [ hand ]) (Some Formation)

let numbers game value =
  match game.screen with
  | Main _ | Healers _ | Skill _ | Targets _ | Tabs _ | Bag _ | Item_target _ ->
      Ok (value ())
  | Ship | Formation _ -> Error "no numbers on this page"

let steps game : Octopath0_actions.Ship_healing.game_steps =
  let await ~timeout_ms:_ holds =
    let s = shown game in
    if holds s then Some s else None
  in
  {
    menu = { await; press = press game; wait = ignore; log = ignore };
    read_party = (fun () -> numbers game (fun () -> game.party));
    read_members =
      (fun () ->
        Ok (List.map (fun (p, (c : Cards.card)) -> (p, c.member)) game.party));
    read_money = (fun () -> numbers game (fun () -> 298991));
    read_items =
      (fun () ->
        match game.screen with
        | Bag _ -> Ok game.bag
        | _ -> Error "no items on this page");
  }

let actions game = List.rev game.did
let closed game = game.screen = Ship
