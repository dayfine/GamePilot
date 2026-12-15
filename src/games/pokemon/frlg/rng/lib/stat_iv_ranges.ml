(* GamePilot's own: the IVs a stat's read value allows. *)

type range = { low : int; high : int }

type t = {
  hp : range option;
  attack : range option;
  defense : range option;
  spatk : range option;
  spdef : range option;
  speed : range option;
}

let max_iv = 31
let all_ivs = List.init (max_iv + 1) Fun.id

let uniform iv : Pokemon_generation.ivs =
  { hp = iv; attack = iv; defense = iv; spatk = iv; spdef = iv; speed = iv }

(* Each IV's stats, all six IVs alike: one stat's value depends on its IV
   only. *)
let stats_by_iv ~base ~nature ~level =
  List.map
    (fun iv ->
      (iv, Base_stats.compute_stats ~base ~nature ~ivs:(uniform iv) ~level))
    all_ivs

let range_of table get observed =
  match
    List.filter_map
      (fun (iv, stats) -> if get stats = observed then Some iv else None)
      table
  with
  | [] -> None
  | low :: _ as ivs -> Some { low; high = List.fold_left max low ivs }

let of_stats ~base ~nature ~level (read : Base_stats.stats) =
  let table = stats_by_iv ~base ~nature ~level in
  let r get = range_of table get (get read) in
  {
    hp = r (fun (s : Base_stats.stats) -> s.hp);
    attack = r (fun s -> s.atk);
    defense = r (fun s -> s.def);
    spatk = r (fun s -> s.spa);
    spdef = r (fun s -> s.spd);
    speed = r (fun s -> s.spe);
  }

let all t = [ t.hp; t.attack; t.defense; t.spatk; t.spdef; t.speed ]
let consistent t = List.for_all Option.is_some (all t)

let allows range iv =
  match range with None -> false | Some r -> r.low <= iv && iv <= r.high

let format_range = function
  | None -> "none"
  | Some r -> Printf.sprintf "%d-%d" r.low r.high

let format t =
  List.map2
    (fun name r -> name ^ " " ^ format_range r)
    [ "HP"; "Atk"; "Def"; "SpA"; "SpD"; "Spe" ]
    (all t)
  |> String.concat ", "
