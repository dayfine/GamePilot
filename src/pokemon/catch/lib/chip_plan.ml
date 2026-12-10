type hit_share = { share : float; chance : float }

type move = {
  slot : int;
  move_slot : int;
  least : float;
  most : float;
  hits : hit_share list;
}

type t = {
  moves : move list;
  hp_error : float;
  ko_risk : float;
  ko_budget : float;
  require_status : bool;
}

let ko_chance m hp =
  if hp <= 0.0 then 1.0
  else
    List.fold_left
      (fun acc h -> if h.share >= hp then acc +. h.chance else acc)
      0.0 m.hits
