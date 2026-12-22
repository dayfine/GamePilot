type state = {
  mutable prev_fb : Sv_readers.Gray_pgm.t option;
  mutable prev_t_ms : float;
  mutable still_streak : int;
  mutable escapes_used : int;
}

type stall_action = Escape of int * float | Abort of int

let create () =
  { prev_fb = None; prev_t_ms = 0.; still_streak = 0; escapes_used = 0 }

let probes ~picture ?surface () =
  let surface_ps =
    match surface with
    | None -> []
    | Some Sv_readers.Corridor_surface.Cave_stone ->
        Sv_readers.Corridor_surface.probes ~picture Cave_stone
        @ Sv_readers.Overworld_pokemon.cave_probes ~picture
    | Some s -> Sv_readers.Corridor_surface.probes ~picture s
  in
  Sv_readers.Far_band.probes ~picture @ surface_ps

let read_surface surface m = Sv_readers.Corridor_surface.read surface m

(* 1 Hz Far_band MAD stall watch: 2 still 1 s samples (MAD < 1.5) confirm a
   stall; first stall sidesteps once toward the open side, second aborts. *)
let sample_interval_ms = 950.
let max_gap_ms = 5000.
let max_still_mad = 1.5
let stall_samples = 2
let max_escapes = 1
let min_floor_dir = 0.05
let min_floor_diff = 0.02
let escape_back_ms = 500
let escape_turn_ms = 250
let escape_forward_ms = 1000
let escape_diag = 0.7

let open_dir_of ~surface fb m =
  match surface with
  | Some s ->
      let floor = Sv_readers.Corridor_surface.read s m in
      if
        Float.max floor.left floor.right >= min_floor_dir
        && Float.abs (floor.right -. floor.left) >= min_floor_diff
      then if floor.right >= floor.left then 1. else -1.
      else Corridor_edges.far_band_open_side fb
  | None -> Corridor_edges.far_band_open_side fb

let reset_sample s ~t_ms fb =
  s.prev_fb <- Some fb;
  s.prev_t_ms <- t_ms;
  s.still_streak <- 0;
  None

let confirmed_stall s ~surface fb m held =
  if s.escapes_used >= max_escapes then Some (Abort held)
  else (
    s.escapes_used <- s.escapes_used + 1;
    s.prev_fb <- None;
    Some (Escape (held, open_dir_of ~surface fb m)))

let step_still s ~surface fb m =
  s.still_streak <- s.still_streak + 1;
  if s.still_streak < stall_samples then None
  else
    let held = s.still_streak * int_of_float sample_interval_ms in
    s.still_streak <- 0;
    confirmed_stall s ~surface fb m held

let step_sample s ~surface ~t_ms prev fb m =
  let mad = Corridor_edges.far_band_mad prev fb in
  s.prev_fb <- Some fb;
  s.prev_t_ms <- t_ms;
  if mad < max_still_mad then step_still s ~surface fb m
  else (
    s.still_streak <- 0;
    None)

let check_stall s ?surface ~t_ms m =
  match Sv_readers.Far_band.read m with
  | None -> None
  | Some fb -> (
      match s.prev_fb with
      | None -> reset_sample s ~t_ms fb
      | Some _ when t_ms < s.prev_t_ms || t_ms -. s.prev_t_ms > max_gap_ms ->
          reset_sample s ~t_ms fb
      | Some _ when t_ms -. s.prev_t_ms < sample_interval_ms -> None
      | Some prev -> step_sample s ~surface ~t_ms prev fb m)

let lstep x y hold_ms =
  match Wire.stick x y with
  | Ok s -> Some (Wire.press ~left_stick:s ~hold_ms ~cooldown_ms:0 [])
  | Error _ -> None

let rstep x hold_ms =
  match Wire.stick x 0. with
  | Ok s -> Some (Wire.press ~right_stick:s ~hold_ms ~cooldown_ms:0 [])
  | Error _ -> None

let escape_commands open_dir =
  List.filter_map Fun.id
    [
      lstep 0. (-1.) escape_back_ms;
      rstep open_dir escape_turn_ms;
      lstep (open_dir *. escape_diag) escape_diag escape_forward_ms;
    ]
