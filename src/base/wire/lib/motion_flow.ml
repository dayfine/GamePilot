open Json_fields

type json = Yojson.Safe.t
type grid = { cols : int; rows : int }

type params = {
  scale : float;
  grid : grid;
  min_dt_ms : float;
  include_cells : bool;
}

type cell = { dx : float; dy : float; response : float }

type t = {
  dx : float;
  dy : float;
  speed : float;
  div : float;
  response : float;
  coherence : float;
  dt_ms : float;
  cells : cell list option;
}

let kind = "core.motion_flow@1"
let default_scale = 0.25
let min_grid_dim = 1
let max_grid_dim = 4
let default_grid_dim = 2
let default_min_dt_ms = 0.0

let default_params =
  {
    scale = default_scale;
    grid = { cols = default_grid_dim; rows = default_grid_dim };
    min_dt_ms = default_min_dt_ms;
    include_cells = false;
  }

let grid_dim_ok n = n >= min_grid_dim && n <= max_grid_dim

let check p =
  let scale_ok = Float.is_finite p.scale && p.scale > 0. && p.scale <= 1. in
  let grid_ok = grid_dim_ok p.grid.cols && grid_dim_ok p.grid.rows in
  let dt_ok = Float.is_finite p.min_dt_ms && p.min_dt_ms >= 0. in
  if not scale_ok then Error "core.motion_flow@1: scale must be in (0, 1]"
  else if not grid_ok then
    Error "core.motion_flow@1: grid cols and rows must be in 1..4"
  else if not dt_ok then
    Error "core.motion_flow@1: min_dt_ms must be finite and >= 0"
  else Ok p

let params ?(scale = default_params.scale) ?(grid = default_params.grid)
    ?(min_dt_ms = default_params.min_dt_ms)
    ?(include_cells = default_params.include_cells) () =
  check { scale; grid; min_dt_ms; include_cells }

let grid_of_json what j =
  let* rows = int_field what "rows" j in
  let+ cols = int_field what "cols" j in
  { cols; rows }

let params_of_json what j =
  let* include_cells = optional_field to_bool what "include_cells" j in
  let* min_dt_ms = optional_field to_float what "min_dt_ms" j in
  let* grid = optional_field grid_of_json what "grid" j in
  let* scale = optional_field to_float what "scale" j in
  check
    {
      scale = Option.value ~default:default_params.scale scale;
      grid = Option.value ~default:default_params.grid grid;
      min_dt_ms = Option.value ~default:default_params.min_dt_ms min_dt_ms;
      include_cells =
        Option.value ~default:default_params.include_cells include_cells;
    }

let json_of_grid { cols; rows } =
  `Assoc [ ("cols", `Int cols); ("rows", `Int rows) ]

let params_fields p =
  [
    ("scale", `Float p.scale);
    ("grid", json_of_grid p.grid);
    ("min_dt_ms", `Float p.min_dt_ms);
    ("include_cells", `Bool p.include_cells);
  ]

let cell_of_json what j =
  let* response = float_field what "response" j in
  let* dy = float_field what "dy" j in
  let+ dx = float_field what "dx" j in
  ({ dx; dy; response } : cell)

let cells_of_json what j =
  let* items = to_list what j in
  map_list (cell_of_json what) items

let of_json what j =
  let f = float_field what in
  let* cells = optional_field cells_of_json what "cells" j in
  let* dt_ms = f "dt_ms" j in
  let* coherence = f "coherence" j in
  let* response = f "response" j in
  let* div = f "div" j in
  let* speed = f "speed" j in
  let* dy = f "dy" j in
  let+ dx = f "dx" j in
  { dx; dy; speed; div; response; coherence; dt_ms; cells }

let json_of_cell ({ dx; dy; response } : cell) =
  `Assoc [ ("dx", `Float dx); ("dy", `Float dy); ("response", `Float response) ]

let to_json r =
  let cells_field =
    match r.cells with
    | None -> []
    | Some cs -> [ ("cells", `List (List.map json_of_cell cs)) ]
  in
  `Assoc
    ([
       ("kind", `String kind);
       ("dx", `Float r.dx);
       ("dy", `Float r.dy);
       ("speed", `Float r.speed);
       ("div", `Float r.div);
       ("response", `Float r.response);
       ("coherence", `Float r.coherence);
       ("dt_ms", `Float r.dt_ms);
     ]
    @ cells_field)
