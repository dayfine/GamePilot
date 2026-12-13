type entry = Not_seen | Seen | Caught

let entry_name = function
  | Not_seen -> "not seen"
  | Seen -> "seen"
  | Caught -> "caught"

type shown = { row : int; number : int }

type game_steps = {
  open_list : unit -> unit;
  look : unit -> shown option;
  tap : Wire.button -> unit;
  hold_right : ms:int -> unit;
  entry_on : row:int -> name:string -> entry option;
  close_list : unit -> unit;
  log : string -> unit;
}

(* pokefirered src/pokedex_screen.c and src/list_menu.c: the list holds every
   number from No001 to the highest seen; DOWN and UP move one row, RIGHT and
   LEFT a page of nine, and the arrow stays on the last number. *)
let kanto_count = 151
let page = 9
let max_taps = 60

(* RIGHT held on console B from No001 (2026-12-12): 3 s paged 12 times; 4 s
   17, 17, 18 and 18; 4.5 s 20 and 21. A line through them: the first pages
   take about 0.9 s, then 5.67 a second. *)
let hold_pages_per_s = 5.67
let hold_lead_pages = 5.0
let ms_per_s = 1000.0

(* A hold aims two pages short, so a page more or fewer still leaves the taps
   going forward; under 12 pages, below the holds measured, only taps. *)
let hold_short_pages = 2
let min_hold_pages = 12

let hold_ms ~pages =
  int_of_float
    ((float_of_int pages +. hold_lead_pages) /. hold_pages_per_s *. ms_per_s)

let hold_for ~gap =
  let pages = (gap / page) - hold_short_pages in
  if pages >= min_hold_pages then Some (hold_ms ~pages) else None

let max_still = 2

let number_of species slug =
  let rec find i = function
    | [] -> None
    | (s, _) :: _ when s = slug -> if i <= kanto_count then Some i else None
    | _ :: rest -> find (i + 1) rest
  in
  find 1 species

(* The arrow's row on screen depends on how it got there, so each tap goes
   toward the target from the number read; a page while a page or more away. *)
let direction ~from ~target =
  let gap = target - from in
  if gap >= page then Wire.Right
  else if gap > 0 then Wire.Down
  else if gap <= -page then Wire.Left
  else Wire.Up

(* [Ok (Some row)] once the arrow is on [number]; [Ok None] when taps toward
   it below move nothing: the list ends above it. *)
let rec seek steps ~number ~taps ~still last =
  match steps.look () with
  | None -> Error "the list's arrow and number did not read"
  | Some shown when shown.number = number -> Ok (Some shown.row)
  | Some shown -> (
      let still = if last = Some shown.number then still + 1 else 0 in
      if shown.number < number && still >= max_still then Ok None
      else if taps >= max_taps then
        Error (Printf.sprintf "No%03d not reached in %d taps" number max_taps)
      else
        match (taps, hold_for ~gap:(number - shown.number)) with
        | 0, Some ms ->
            steps.hold_right ~ms;
            seek steps ~number ~taps:1 ~still:0 (Some shown.number)
        | _ -> tap_toward steps ~number ~taps ~still shown)

and tap_toward steps ~number ~taps ~still (shown : shown) =
  steps.tap (direction ~from:shown.number ~target:number);
  seek steps ~number ~taps:(taps + 1) ~still (Some shown.number)

let unread_row number name =
  Printf.sprintf "No%03d's row shows neither %s nor dashes" number name

let on_row steps ~number ~name row =
  Option.to_result (steps.entry_on ~row ~name) ~none:(unread_row number name)

let seek_number steps ~number = seek steps ~number ~taps:0 ~still:0 None

let national_number_of species slug =
  let rec find i = function
    | [] -> None
    | (s, _) :: _ when s = slug -> Some i
    | _ :: rest -> find (i + 1) rest
  in
  find 1 species

let entry steps ~number ~name =
  match seek_number steps ~number with
  | Error e -> Error e
  | Ok None -> Ok Not_seen
  | Ok (Some row) -> on_row steps ~number ~name row

let read_with steps ~number ~name =
  steps.open_list ();
  let read = entry steps ~number ~name in
  steps.log
    (match read with
    | Ok e ->
        Printf.sprintf "Pokedex: %s (No%03d) %s." name number (entry_name e)
    | Error e -> Printf.sprintf "Pokedex: %s (No%03d) unread: %s." name number e);
  steps.close_list ();
  read
