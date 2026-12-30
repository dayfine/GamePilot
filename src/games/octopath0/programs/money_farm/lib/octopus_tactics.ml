module Turn = Octopath0_actions.Battle_turn
module Place = Octopath0_readers.Party_place

type move = Use of Turn.skill | Bring_reserve | Escape | Defend

let taunt : Turn.skill =
  {
    name = "挑釁";
    list = Own_skills;
    row = 3;
    boost = No_boost;
    target = Marked_target;
  }

let net : Turn.skill =
  {
    name = "黏著捕網";
    list = Own_skills;
    row = 3;
    boost = No_boost;
    target = Marked_target;
  }

let pass_bp (party : Farm_party.t) : Turn.skill =
  {
    name = "BP傳遞";
    list = Learned_skills;
    row = 0;
    boost = As_far_as_it_goes;
    target = Ally (party Collector).home;
  }

let collect : Turn.skill =
  {
    name = "收錢";
    list = Learned_skills;
    row = 1;
    boost = Only_at_max;
    target = Marked_target;
  }

let before_the_money party : Farm_party.role option -> move = function
  | Some Decoy -> Use taunt
  | Some Netter -> Use net
  | Some Healer -> Use (pass_bp party)
  | Some Collector -> Use collect
  | Some (Reviver | Netter_reserve | Thief | Collector_reserve) | None -> Defend

let after_the_money (party : Farm_party.t) ~fallen ~acting_row
    (actor : Farm_party.role option) =
  let thief_row = (party Thief).home.row in
  let down = List.filter (fun (p : Place.t) -> p.row = thief_row) fallen in
  match (actor, down) with
  | _, _ :: _ :: _ | Some Thief, _ -> Escape
  | Some Decoy, [] when acting_row = thief_row -> Bring_reserve
  | Some Decoy, _ -> Escape
  | Some Netter, _ -> Use net
  | _ -> Defend

let move ~party ~paid ~fallen ~acting_row actor =
  if paid then after_the_money party ~fallen ~acting_row actor
  else before_the_money party actor

let takes_money = function
  | Use skill -> skill = collect
  | Bring_reserve | Escape | Defend -> false

let text = function
  | Use skill -> skill.name
  | Bring_reserve -> "ZR"
  | Escape -> "脫逃"
  | Defend -> "防禦"
