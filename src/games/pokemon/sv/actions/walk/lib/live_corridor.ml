type state = {
  mutable prev_fb : Sv_readers.Gray_pgm.t option;
  mutable prev_t_ms : float;
  mutable still_streak : int;
}

let create () = { prev_fb = None; prev_t_ms = 0.; still_streak = 0 }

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

let read_surface surface m =
  Sv_readers.Corridor_surface.read (surface_of surface) m

let read_rocks _surface _m = []

let sample_interval_ms = 950.
let max_gap_ms = 5000.
let max_still_mad = 1.5
let stall_samples = 2
let min_floor_dir = 0.05
let min_floor_diff = 0.02

let open_dir_of surface fb m =
  let floor = Sv_readers.Corridor_surface.read (surface_of surface) m in
  if
    Float.max floor.left floor.right >= min_floor_dir
    && Float.abs (floor.right -. floor.left) >= min_floor_diff
  then if floor.right >= floor.left then 1. else -1.
  else Corridor_edges.far_band_open_side fb

let reset_sample s ~t_ms fb =
  s.prev_fb <- Some fb;
  s.prev_t_ms <- t_ms;
  s.still_streak <- 0;
  None

let step_still s surface fb m =
  s.still_streak <- s.still_streak + 1;
  if s.still_streak < stall_samples then None
  else
    let held = s.still_streak * int_of_float sample_interval_ms in
    s.still_streak <- 0;
    Some (held, open_dir_of surface fb m)

let step_sample s surface ~t_ms prev fb m =
  let mad = Corridor_edges.far_band_mad prev fb in
  s.prev_fb <- Some fb;
  s.prev_t_ms <- t_ms;
  if mad < max_still_mad then step_still s surface fb m
  else (
    s.still_streak <- 0;
    None)

let check_stall s surface ~t_ms m =
  match Sv_readers.Far_band.read m with
  | None -> None
  | Some fb -> (
      match s.prev_fb with
      | None -> reset_sample s ~t_ms fb
      | Some _ when t_ms < s.prev_t_ms || t_ms -. s.prev_t_ms > max_gap_ms ->
          reset_sample s ~t_ms fb
      | Some _ when t_ms -. s.prev_t_ms < sample_interval_ms -> None
      | Some prev -> step_sample s surface ~t_ms prev fb m)
