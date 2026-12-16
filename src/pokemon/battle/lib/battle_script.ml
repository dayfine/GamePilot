type 'pocket command =
  | Move of { slot : int; target : Battle.target; name : string option }
  | Switch of int
  | Item of 'pocket Battle.item
  | Run

type backup = { slot : int; move_slots : int list }

type fallback =
  | Attack of {
      slots : int list;
      target : Battle.target;
      backups : backup list;
    }
  | Best_of of {
      slots : int list;
      target : Battle.target;
      backups : backup list;
    }
  | Flee
  | Stop

type send_in = { slot : int; then_ : fallback option }
type 'pocket heal = { item : 'pocket Battle.item; max_uses : int }

type 'pocket t = {
  opening : 'pocket command list;
  fallback : fallback;
  send_ins : send_in list;
  switch_refused : fallback option;
  level_up : Level_up_policy.t;
  use_next : bool;
  heal : 'pocket heal option;
  max_menus : int;
  event_timeout_ms : int;
}

let default_max_menus = 40
let default_event_timeout_ms = 60_000
let default_level_up = Level_up_policy.for_everyone Level_up_policy.decline_all

let make ?(opening = []) ?(send_ins = []) ?switch_refused
    ?(level_up = default_level_up) ?(use_next = false) ?heal
    ?(max_menus = default_max_menus)
    ?(event_timeout_ms = default_event_timeout_ms) fallback =
  {
    opening;
    fallback;
    send_ins;
    switch_refused;
    level_up;
    use_next;
    heal;
    max_menus;
    event_timeout_ms;
  }

let describe_command = function
  | Move { slot; target; name } ->
      Printf.sprintf "move %d (%s%s)" slot
        (Battle.target_name target)
        (match name with Some n -> ", " ^ n | None -> "")
  | Switch slot -> Printf.sprintf "switch to %d" slot
  | Item { row; on_slot; _ } ->
      Printf.sprintf "item row %d%s" row
        (match on_slot with Some s -> Printf.sprintf " on %d" s | None -> "")
  | Run -> "run"
