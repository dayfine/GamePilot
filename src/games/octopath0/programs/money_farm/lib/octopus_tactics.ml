module Turn = Octopath0_actions.Battle_turn
module Member = Octopath0_readers.Party_member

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

let pass_bp : Turn.skill =
  {
    name = "BP傳遞";
    list = Learned_skills;
    row = 0;
    boost = As_far_as_it_goes;
    target = Ally (Member.home Collector);
  }

let collect : Turn.skill =
  {
    name = "收錢";
    list = Learned_skills;
    row = 1;
    boost = Only_at_max;
    target = Marked_target;
  }

let before_the_money : Member.t option -> move = function
  | Some Decoy -> Use taunt
  | Some Netter -> Use net
  | Some Healer -> Use pass_bp
  | Some Collector -> Use collect
  | Some (Reviver | Netter_reserve | Thief | Collector_reserve) | None -> Defend

let after_the_money ~fallen ~acting_row (actor : Member.t option) =
  let thief_row = (Member.home Thief).row in
  let down = List.filter (fun (p : Member.place) -> p.row = thief_row) fallen in
  match (actor, down) with
  | _, _ :: _ :: _ | Some Thief, _ -> Escape
  | Some Decoy, [] when acting_row = thief_row -> Bring_reserve
  | Some Decoy, _ -> Escape
  | Some Netter, _ -> Use net
  | _ -> Defend

let move ~paid ~fallen ~acting_row actor =
  if paid then after_the_money ~fallen ~acting_row actor
  else before_the_money actor

let takes_money = function
  | Use skill -> skill = collect
  | Bring_reserve | Escape | Defend -> false

let text = function
  | Use skill -> skill.name
  | Bring_reserve -> "ZR"
  | Escape -> "脫逃"
  | Defend -> "防禦"
