(* GamePilot's own egg miss calibration, per side. *)

type side = { boot_offset_ms : int; ingame_offset : int }

let zero = { boot_offset_ms = 0; ingame_offset = 0 }

let side_change ~delay_of ~(aimed : Rng_state.t) ~(landed : Rng_state.t) =
  if aimed.seed = landed.seed then
    (* Landing late shortens the in-game wait, landing early lengthens it. *)
    { zero with ingame_offset = aimed.advance - landed.advance }
  else
    match (delay_of aimed.seed, delay_of landed.seed) with
    | Some a, Some l ->
        (* A later seed means the title press came late: press earlier. *)
        { zero with boot_offset_ms = a - l }
    | _ -> zero

type change = { held : side; pickup : side }

let of_hit ~delay_of (target : Egg_target.t) (hit : Egg_miss_search.hit) =
  {
    held = side_change ~delay_of ~aimed:target.held ~landed:hit.held;
    pickup = side_change ~delay_of ~aimed:target.pickup ~landed:hit.pickup;
  }

let add a b =
  {
    boot_offset_ms = a.boot_offset_ms + b.boot_offset_ms;
    ingame_offset = a.ingame_offset + b.ingame_offset;
  }

let format_side name ~before ~after =
  Printf.sprintf "%s boot_offset_ms %d -> %d, ingame_offset %d -> %d" name
    before.boot_offset_ms after.boot_offset_ms before.ingame_offset
    after.ingame_offset
