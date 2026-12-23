(* The soonest shiny Day Care egg over two seed lists and advance ranges. *)

module G = Pokemon_generation
module Int_map = Map.Make (Int)

type t = {
  held : Rng_state.t;
  pickup : Rng_state.t;
  pid : int;
  shiny : G.shiny_type;
  shiny_advances : int list;
}

type aim = Single | Pair

let aim_name = function Single -> "single" | Pair -> "pair"

let aim_of_name = function
  | "single" -> Ok Single
  | "pair" -> Ok Pair
  | other -> Error (Printf.sprintf "aim is %s, not single or pair" other)

let half_bits = 16
let high_half state = state lsr half_bits

(* A PID is shiny when its halves xor to within 7 of TID xor SID: the
   pickup halves that make one with [low]. *)
let star_spread = 8

let shiny_highs ~tid_xor_sid low =
  List.init star_spread (fun k -> low lxor tid_xor_sid lxor k)

(* Every state of [range], seed by seed in list order, advances rising. *)
let fold_states (range : Egg_search.range) f init =
  let rec walk acc ~seed_index (st : Rng_state.t) =
    if st.advance > range.max_advance then acc
    else walk (f acc ~seed_index st) ~seed_index (Rng_state.next st)
  in
  List.fold_left
    (fun (acc, seed_index) seed ->
      let st = Rng_state.of_seed ~seed ~advance:range.min_advance Any in
      (walk acc ~seed_index st, seed_index + 1))
    (init, 0) range.seeds
  |> fst

(* Each pickup high half's first state: fewest advances, then the earlier
   seed. *)
let first_pickups range =
  fold_states range
    (fun acc ~seed_index (st : Rng_state.t) ->
      let key = high_half st.s0 in
      let better (old_index, (old : Rng_state.t)) =
        st.advance < old.advance
        || (st.advance = old.advance && seed_index < old_index)
      in
      match Int_map.find_opt key acc with
      | Some old when not (better old) -> acc
      | _ -> Int_map.add key (seed_index, st) acc)
    Int_map.empty

(* What decides "soonest": total advances, then held advances, then the
   held and pickup seeds' places in their lists. *)
let rank ~held_index (held : Rng_state.t) (pickup_index, (pickup : Rng_state.t))
    =
  (held.advance + pickup.advance, held.advance, held_index, pickup_index)

let make ~tid_xor_sid ~shiny_advances held (pickup : Rng_state.t) =
  let pid =
    (high_half pickup.s0 lsl half_bits) lor Egg_search.held_pid_low held
  in
  let shiny = G.shiny_type_of_pid pid ~tid_xor_sid in
  { held; pickup; pid; shiny; shiny_advances }

let candidate ~tid_xor_sid ~held_index held pickup_entry =
  let pickup : Rng_state.t = snd pickup_entry in
  ( rank ~held_index held pickup_entry,
    make ~tid_xor_sid ~shiny_advances:[ pickup.advance ] held pickup )

let sooner best next =
  match best with
  | Some (key, _) when compare key (fst next) <= 0 -> best
  | _ -> Some next

let held_best ~tid_xor_sid pickups best ~held_index held =
  let low = Egg_search.held_pid_low held in
  shiny_highs ~tid_xor_sid low
  |> List.filter_map (fun high -> Int_map.find_opt high pickups)
  |> List.map (candidate ~tid_xor_sid ~held_index held)
  |> List.fold_left sooner best

let find compatibility ~tid_xor_sid ~held ~pickup =
  let pickups = first_pickups pickup in
  fold_states held
    (fun best ~seed_index st ->
      if Egg_search.egg_held compatibility st then
        held_best ~tid_xor_sid pickups best ~held_index:seed_index st
      else best)
    None
  |> Option.map snd

let shiny_name = function
  | G.Square -> "square"
  | Star -> "star"
  | Normal -> "not shiny"

(* Only a target with other shiny advances than its aim names them. *)
let shiny_advances_text t =
  if t.shiny_advances = [ t.pickup.advance ] then ""
  else
    "; shiny at pickup advance "
    ^ String.concat ", " (List.map string_of_int t.shiny_advances)

let describe t =
  Printf.sprintf "held %04X advance %d, pickup %04X advance %d: PID %08X, %s%s"
    t.held.seed t.held.advance t.pickup.seed t.pickup.advance t.pid
    (shiny_name t.shiny) (shiny_advances_text t)
