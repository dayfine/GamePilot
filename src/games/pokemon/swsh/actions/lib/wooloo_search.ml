type count = Swsh_readers.Wooloo_board.count
type mode = Herding | Searching

type t = {
  first : count option;
  last : count option;
  pending : count option;
  since_read : int;
  mode : mode;
}

let start =
  { first = None; last = None; pending = None; since_read = 0; mode = Herding }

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
  ({ t with first; last = Some c; pending = None }, Some (read_line c))

let read t count =
  let t = { t with since_read = 0 } in
  match count with
  | Some c when t.pending = Some c || t.last = Some c -> confirmed t c
  | Some c -> ({ t with pending = Some c }, Some (unconfirmed_line c))
  | None -> (t, None)

let board t ~mat_in_view ~read:read_board =
  if due t ~mat_in_view then read t (read_board ()) else (t, None)

let left t = Option.map (fun (c : count) -> c.total - c.herded) t.last

type change = Search | Found

let looked t ~wool_in_view =
  let t = { t with since_read = t.since_read + 1 } in
  match t.mode with
  | Searching when wool_in_view -> ({ t with mode = Herding }, Some Found)
  | _ -> (t, None)

let swept t ~saw_wool =
  let wool_left = match left t with Some n -> n > 0 | None -> false in
  if wool_left && not saw_wool then ({ t with mode = Searching }, Some Search)
  else (t, None)

let left_text t =
  match left t with Some n -> string_of_int n | None -> "unknown"

let change_line t = function
  | Search ->
      Printf.sprintf
        "SwSh herd: search, %s left and the sweep saw no wool: sweeping again \
         from the south end."
        (left_text t)
  | Found ->
      Printf.sprintf "SwSh herd: wool in view, herding (%s left)." (left_text t)
