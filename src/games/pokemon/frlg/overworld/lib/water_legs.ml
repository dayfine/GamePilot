open Grid_maps
open Grid_geometry

type leg = { direction : Direction.t; tiles : int }

let walk_tile_ms d = Move_mechanics.along Move_mechanics.frlg.walk.tile d

let spec leg =
  Grid_walker.Leg_spec.make ~to_wall:true
    ~tile_ms:(walk_tile_ms leg.direction)
    leg.direction leg.tiles

let to_string leg =
  Printf.sprintf "%s %d" (Direction.name leg.direction) leg.tiles

(* As a walk's wild leg: watched past the release, so a battle its last steps
   set off is seen by its flashes. *)
let mover direction hold_ms =
  Route_legs.mover ~running:false direction hold_ms
  @ [ Wire.Wait { wait_ms = Walk_interrupts.flash_watch_ms } ]

let walker ~delays ~flee ~log : Grid_walker.Leg_walker.t =
  {
    mover;
    interrupts = Walk_interrupts.for_leg ~delays ~flee ~wild:true;
    log;
    tracer = None;
  }

let hold_to_wall ~delays ~flee ~log leg =
  let walker = walker ~delays ~flee ~log in
  Walk_interrupts.watched (fun () ->
      ignore (Grid_walker.Leg_walker.walk_leg walker (spec leg));
      ignore
        (Grid_walker.Leg_walker.clear_late_interrupts walker
           ~watch_ms:Route_walk.after_wild_leg_watch_ms))
