type count = Swsh_readers.Wooloo_board.count
type mode = Herding | Searching

type t = {
  first : count option;
  last : count option;
  pending : count option;
  since_read : int;
  since_gain : int;
  mode : mode;
}

let start =
  {
    first = None;
    last = None;
    pending = None;
    since_read = 0;
    since_gain = 0;
    mode = Herding;
  }

let stale_steps = 60

(* Read every 4 looks and on every look with the mat in view. A count at or
   above the one held holds at once; a drop (a Yamper drove Wooloo off the mat)
   only once read twice in a row. *)
let read_every = 4

let due t ~mat_in_view =
  mat_in_view || t.pending <> None || t.since_read + 1 >= read_every

let read_line (c : count) =
  Printf.sprintf "SwSh herd: board %d/%d, %d left." c.herded c.total
    (c.total - c.herded)

let unconfirmed_line (c : count) =
  Printf.sprintf "SwSh herd: board %d/%d read once; waiting for a second read."
    c.herded c.total

let confirmed t c =
  let first = if t.first = None then Some c else t.first in
  let gained =
    match t.last with Some l -> c.herded > l.herded | None -> true
  in
  let since_gain = if gained then 0 else t.since_gain in
  ( { t with first; last = Some c; pending = None; since_gain },
    Some (read_line c) )

(* Counts only go up in normal play: a read below the count held (a Yamper
   drove Wooloo off the mat) needs a second read to hold. *)
let drop t (c : count) =
  match t.last with Some l -> c.herded < l.herded | None -> false

let read t count =
  let t = { t with since_read = 0 } in
  match count with
  | Some c when t.pending = Some c || not (drop t c) -> confirmed t c
  | Some c -> ({ t with pending = Some c }, Some (unconfirmed_line c))
  | None -> (t, None)

let board t ~mat_in_view ~read:read_board =
  if due t ~mat_in_view then read t (read_board ()) else (t, None)

let left t = Option.map (fun (c : count) -> c.total - c.herded) t.last

type change = Search | Stale | Found

let wool_left t = match left t with Some n -> n > 0 | None -> false

let looked t ~wool_in_view ~to_south_end =
  let since_gain = if t.last = None then 0 else t.since_gain + 1 in
  let t = { t with since_read = t.since_read + 1; since_gain } in
  match t.mode with
  | Herding when wool_left t && since_gain >= stale_steps ->
      ({ t with mode = Searching; since_gain = 0 }, Some Stale)
  | Searching when wool_in_view && not to_south_end ->
      ({ t with mode = Herding }, Some Found)
  | _ -> (t, None)

let swept t ~saw_wool =
  if wool_left t && not saw_wool then ({ t with mode = Searching }, Some Search)
  else (t, None)

let left_text t =
  match left t with Some n -> string_of_int n | None -> "unknown"

let change_line t = function
  | Search ->
      Printf.sprintf
        "SwSh herd: search, %s left and the sweep saw no wool: sweeping again \
         from the south end."
        (left_text t)
  | Stale ->
      Printf.sprintf
        "SwSh herd: search, %s left and the board has not gained in %d steps: \
         sweeping again from the south end."
        (left_text t) stale_steps
  | Found ->
      Printf.sprintf "SwSh herd: wool in view, herding (%s left)." (left_text t)
