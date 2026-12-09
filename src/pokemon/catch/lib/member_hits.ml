open Catch_state

let few_moves = 2

(* Hits of this size or less are reading noise, not damage: a pixel of
   FireRed's 48-pixel HP bar is 0.021, and 0.03 leaves room for its blur. *)
let no_hit = 0.03

let hits_survived ~hp ~hit =
  if hp <= no_hit then 0 else int_of_float (Float.ceil (hp /. hit))

let estimate state ~slot ~hp ~on_field =
  match List.assoc_opt slot state.largest_hit with
  | Some hit when hit > no_hit ->
      let hp = if on_field then hp else hp -. hit in
      Some (hits_survived ~hp ~hit)
  | Some _ | None -> None

let moves_left state slot =
  let on_field = slot = state.active_slot in
  let hp =
    if on_field then state.active_hp_ratio
    else List.assoc_opt slot state.hp_seen
  in
  Option.bind hp (fun hp -> estimate state ~slot ~hp ~on_field)

let moves_left_at state ~slot ~hp = estimate state ~slot ~hp ~on_field:false

type seen = { hp_seen : (int * float) list; largest_hit : (int * float) list }

let nothing_seen = { hp_seen = []; largest_hit = [] }
let set slot v l = (slot, v) :: List.remove_assoc slot l

let record_hit seen ~slot hit =
  match List.assoc_opt slot seen.largest_hit with
  | Some largest when largest >= hit -> seen.largest_hit
  | (Some _ | None) when hit > no_hit -> set slot hit seen.largest_hit
  | Some _ | None -> seen.largest_hit

let on_field seen ~slot ~hp =
  let largest_hit =
    match List.assoc_opt slot seen.hp_seen with
    | Some last -> record_hit seen ~slot (last -. hp)
    | None -> seen.largest_hit
  in
  { hp_seen = set slot hp seen.hp_seen; largest_hit }

let fainted seen ~slot =
  let largest_hit =
    match List.assoc_opt slot seen.hp_seen with
    | Some last -> record_hit seen ~slot last
    | None -> seen.largest_hit
  in
  { hp_seen = set slot 0.0 seen.hp_seen; largest_hit }

let healed seen ~slot =
  { seen with hp_seen = List.remove_assoc slot seen.hp_seen }

let revived seen ~slot ~hp = { seen with hp_seen = set slot hp seen.hp_seen }
