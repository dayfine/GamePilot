type state = { mutable stall : Visual_stall.t }

let create () = { stall = Visual_stall.create () }

let surface_of :
    Sv_rules.Walk_args.corridor_surface -> Sv_readers.Corridor_surface.surface =
  function
  | Grass -> Grass
  | Rock_trail -> Rock_trail
  | Cave_stone -> Cave_stone

let probes ~picture surface =
  let extra =
    match surface with
    | Sv_rules.Walk_args.Cave_stone ->
        Sv_readers.Overworld_pokemon.cave_probes ~picture
    | Grass | Rock_trail -> []
  in
  Sv_readers.Corridor_surface.probes ~picture (surface_of surface)
  @ Visual_stall.probes ~picture
  @ Sv_readers.Far_band.probes ~picture
  @ extra

let read_rocks surface m =
  Corridor_edges.rocks (Sv_readers.Corridor_surface.read (surface_of surface) m)

let check_stall s ~t_ms m =
  let stall, verdict = Visual_stall.update s.stall ~t_ms m in
  s.stall <- stall;
  match verdict with
  | Visual_stall.Moving -> None
  | Visual_stall.Stalled held_ms -> Some held_ms
