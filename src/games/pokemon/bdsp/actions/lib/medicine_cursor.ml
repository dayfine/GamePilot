module ML = Bdsp_readers.Medicine_list

type direction = Up | Down

type game_steps = {
  read_list : unit -> ML.view option;
  press : direction -> unit;
  log : string -> unit;
}

let max_presses = 30

(* Back over the first way's presses, then as far again. *)
let turned_limit = 2 * max_presses

(* A guard on jumps that never land: every press of a search. *)
let total_limit = 4 * max_presses
let toward ~cursor_row ~item_row = if item_row > cursor_row then Down else Up
let other = function Up -> Down | Down -> Up
let direction_text = function Up -> "Up" | Down -> "Down"

let rec repeat steps dir n =
  if n > 0 then (
    steps.press dir;
    repeat steps dir (n - 1))

type search = {
  dir : direction;
  moved : int;  (** Presses this way without seeing the medicine. *)
  limit : int;  (** How many this way before turning back. *)
  turned : bool;
  total : int;
}

let no_list name =
  Error
    (Printf.sprintf "BDSP: the Medicine list did not show while looking for %s"
       name)

let not_found name total =
  Error
    (Printf.sprintf
       "BDSP: no %s on the Medicine list after %d presses both ways (used up, \
        or not in the Medicine pocket); nothing used"
       name total)

let rec go steps ~name s =
  match steps.read_list () with
  | None -> no_list name
  | Some { cursor; item = Some row } when row = cursor -> Ok ()
  | Some { cursor; item = Some row } -> jump steps ~name s ~cursor ~row
  | Some { item = None; _ } -> step steps ~name s

(* The medicine shows: move the rows between it and the cursor. *)
and jump steps ~name s ~cursor ~row =
  let n = abs (row - cursor) in
  if s.total + n > total_limit then not_found name s.total
  else
    let dir = if row > cursor then Down else Up in
    repeat steps dir n;
    go steps ~name { s with total = s.total + n }

and step steps ~name s =
  if s.moved < s.limit && s.total < total_limit then (
    steps.press s.dir;
    go steps ~name { s with moved = s.moved + 1; total = s.total + 1 })
  else if not s.turned then (
    let dir = other s.dir in
    steps.log
      (Printf.sprintf "BDSP: no %s in %d presses %s; looking %s" name s.moved
         (direction_text s.dir) (direction_text dir));
    go steps ~name
      { s with dir; moved = 0; limit = turned_limit; turned = true })
  else not_found name s.total

let select steps ~name ~first =
  go steps ~name
    { dir = first; moved = 0; limit = max_presses; turned = false; total = 0 }

let where name = function
  | Some row -> Printf.sprintf "%s is on row %d" name row
  | None -> name ^ " is not shown"

let check steps ~name =
  match steps.read_list () with
  | Some { cursor; item = Some row } when row = cursor -> Ok ()
  | Some { cursor; item } ->
      Error
        (Printf.sprintf "BDSP: the cursor is on row %d, %s; %s not used" cursor
           (where name item) name)
  | None -> no_list name

let list_timeout_ms = 5000
let list_settle_ms = 250
let read_tries = 4

let await_view name =
  match
    Effects.await ~timeout_ms:list_timeout_ms (fun m -> ML.read m name <> None)
  with
  | Effects.Holds m -> ML.read m name
  | Effects.Timeout -> None

(* Two reads [list_settle_ms] apart that agree. *)
let rec settled_view name tries =
  match await_view name with
  | None -> None
  | Some first -> (
      Switch.Switch_presses.wait list_settle_ms;
      match await_view name with
      | Some second when second = first -> Some second
      | Some _ when tries > 1 -> settled_view name (tries - 1)
      | Some _ | None -> None)

let live_game_steps ~press ~log name =
  { read_list = (fun () -> settled_view name read_tries); press; log }
