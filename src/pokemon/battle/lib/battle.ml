type target = Default | Ally | Foe_left | Foe_right

type event =
  | Action_menu
  | Switch_in
  | Level_up
  | Move_learn
  | Evolution
  | Use_next
  | Switch_offer
  | Battle_over
  | Timed_out
  | Stalled of string

type move_result =
  | Chosen
  | Refused
  | Blocked
  | Other_move of string
  | Not_done of string

type 'pocket item = { pocket : 'pocket; row : int; on_slot : int option }

type 'pocket game_steps = {
  next_event : timeout_ms:int -> event;
  use_move : slot:int -> target:target -> expect:string option -> move_result;
  switch_to : slot:int -> bool;
  send_in : slot:int -> bool;
  run : unit -> unit;
  use_item : 'pocket item -> bool;
  level_up : Level_up.game_steps;
  answer_use_next : bool -> unit;
  active_hp_low : unit -> bool;
  choose_slots : unit -> int list option;
}

let target_name = function
  | Default -> "default"
  | Ally -> "ally"
  | Foe_left -> "foe left"
  | Foe_right -> "foe right"

let event_name = function
  | Action_menu -> "action menu"
  | Switch_in -> "switch-in"
  | Level_up -> "level up"
  | Move_learn -> "move learn"
  | Evolution -> "evolution"
  | Use_next -> "use next"
  | Switch_offer -> "switch offer"
  | Battle_over -> "battle over"
  | Timed_out -> "timed out"
  | Stalled _ -> "stalled"
