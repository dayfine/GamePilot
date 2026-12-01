module Press = Frlg_overworld.Boulder_press

type game_steps = {
  press : Grid_geometry.Direction.t -> Press.read;
  clear_interrupt : unit -> bool;
}

type push = { walked : int; failure : string option }

(* A tap, and once more if it did not do what [wanted] asks and what stopped
   it was cleared. *)
let press_for steps direction wanted =
  let read = steps.press direction in
  if wanted read || not (steps.clear_interrupt ()) then read
  else steps.press direction

let pushed (r : Press.read) = (not r.scrolled) && r.boulder_moved
let walked (r : Press.read) = r.scrolled

let stopped walked tile tiles why =
  { walked; failure = Some (Printf.sprintf "tile %d of %d: %s" tile tiles why) }

(* One tile: the push tap, then the tap onto the tile the boulder left;
   [Ok ()] or how the push stopped. *)
let one_tile steps direction =
  let push_read = press_for steps direction pushed in
  if push_read.scrolled then
    Error (1, "the tap to push walked the player a tile: no boulder ahead.")
  else if not push_read.boulder_moved then
    Error
      ( 0,
        "the tap to push moved nothing: the boulder is stuck, or Strength is \
         off." )
  else if not (walked (press_for steps direction walked)) then
    Error (0, "the tap onto the tile the boulder left did not move the player.")
  else Ok ()

let push_tiles steps direction tiles =
  let rec from tile walked_so_far =
    if tile > tiles then { walked = walked_so_far; failure = None }
    else
      match one_tile steps direction with
      | Ok () -> from (tile + 1) (walked_so_far + 1)
      | Error (extra, why) -> stopped (walked_so_far + extra) tile tiles why
  in
  from 1 0

let still_poll_ms = 100
let still_polls = 5

let still_shot ~shot ~pause =
  let rec poll last n =
    if n >= still_polls then last
    else (
      pause ();
      match shot () with
      | None -> last
      | Some now when Press.still last now -> now
      | Some now -> poll now (n + 1))
  in
  Option.map (fun first -> poll first 0) (shot ())

let walked_to (at : Pokemon_engine.Pose.observed) direction n =
  let rec on tile k =
    if k = 0 then tile
    else on (Grid_geometry.Tile_pos.next tile direction) (k - 1)
  in
  { at with at_tile = on at.at_tile n; faces = Some direction }
