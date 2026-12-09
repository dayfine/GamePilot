module Rule = Heal_rule

type t = { rules : Rule.t array; uses : int array; dropped : bool array }

let make rules =
  let rules = Array.of_list rules in
  let n = Array.length rules in
  { rules; uses = Array.make n 0; dropped = Array.make n false }

let total_uses t =
  Array.fold_left (fun n (r : Rule.t) -> n + r.max_uses) 0 t.rules

let reads trigger rules =
  List.exists (fun (r : Rule.t) -> r.trigger = trigger) rules

let reads_status = reads Rule.Poisoned
let reads_hp = reads Rule.Hp_yellow

let reads_hp_fraction rules =
  List.exists (fun (r : Rule.t) -> Option.is_some r.hp_below) rules

(* No bar read: a rule with an HP limit waits. *)
let under ~hp_fraction (r : Rule.t) =
  match (r.hp_below, hp_fraction) with
  | None, _ -> true
  | Some p, Some f -> f *. 100. < float_of_int p
  | Some _, None -> false

let holds ~poisoned ~hp_low ~hp_fraction (r : Rule.t) =
  under ~hp_fraction r
  &&
  match r.trigger with
  | Poisoned -> poisoned
  | Hp_yellow -> hp_low
  | Hp_below -> Option.is_some r.hp_below

let pick ?hp_fraction t ~poisoned ~hp_low =
  let n = Array.length t.rules in
  let rec from i =
    if i >= n then None
    else if
      (not t.dropped.(i))
      && t.uses.(i) < t.rules.(i).max_uses
      && holds ~poisoned ~hp_low ~hp_fraction t.rules.(i)
    then Some i
    else from (i + 1)
  in
  from 0

let on_row row (r : Rule.t) = r.item = Rule.Row row

(* Heals used from [row], by every rule on it. *)
let used_from t row =
  let n = ref 0 in
  Array.iteri
    (fun i (r : Rule.t) -> if on_row row r then n := !n + t.uses.(i))
    t.rules;
  !n

(* The least stock any rule gives [row]. *)
let stock_of t row =
  Array.fold_left
    (fun acc (r : Rule.t) ->
      match (r.stock, acc) with
      | Some s, Some a when on_row row r -> Some (min s a)
      | Some s, None when on_row row r -> Some s
      | _ -> acc)
    None t.rules

let run_out t row =
  match stock_of t row with Some s -> used_from t row >= s | None -> false

let row_now t plan_row =
  let gone = ref 0 in
  for q = 0 to plan_row - 1 do
    if run_out t q then incr gone
  done;
  plan_row - !gone

let item t i =
  match t.rules.(i).item with
  | Rule.Row plan_row -> Rule.Row (row_now t plan_row)
  | Rule.Kind _ as kind -> kind

let used t i =
  let uses = Array.copy t.uses in
  uses.(i) <- uses.(i) + 1;
  { t with uses }

let drop t i =
  let dropped = Array.copy t.dropped in
  dropped.(i) <- true;
  { t with dropped }

let describe t i =
  Printf.sprintf "%s (%d used)" (Rule.to_string t.rules.(i)) t.uses.(i)
