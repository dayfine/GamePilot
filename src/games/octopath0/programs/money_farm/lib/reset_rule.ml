type reason =
  | Collector_down
  | No_money
  | Too_many_down of int
  | Lost of string

type collecting = Not_moved of { down : bool } | Paid | Failed

let most_down = 3

let reason collecting ~down =
  match collecting with
  | Not_moved { down = true } -> Some Collector_down
  | Failed -> Some No_money
  | Not_moved { down = false } | Paid ->
      if down > most_down then Some (Too_many_down down) else None

let text = function
  | Collector_down -> "the money taker fell before moving"
  | No_money -> "taking the money failed"
  | Too_many_down n -> Printf.sprintf "%d members have fallen" n
  | Lost what -> what
