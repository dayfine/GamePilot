module Failure = Engine_run.Failure

type t = { expected : string; mutable seen : string option }

let create expected = { expected; seen = None }

type 'outcome race =
  Wire.command ->
  stop:(Walk_monitor.motion_frame -> bool) ->
  until_screen:bool ->
  'outcome

let note watch (frame : Walk_monitor.motion_frame) =
  Option.iter (fun area -> watch.seen <- Some area) frame.area

let watch_race watch race cmd ~stop ~until_screen =
  race cmd
    ~stop:(fun frame ->
      note watch frame;
      stop frame)
    ~until_screen

let seen_expected watch = watch.seen = Some watch.expected

(* The banner slides in a moment after the player enters the area, so a walk
   that ends at the border waits this long for it. *)
let late_banner_ms = 5000

let wrong_area ~seen expected =
  Failure.cause "wrong_area"
    (Printf.sprintf "banner named %s, expected %s" seen expected)

let no_area_banner expected =
  Failure.cause "no_area_banner"
    (Printf.sprintf "no banner named a known area, expected %s" expected)

let finish watch race () =
  if not (seen_expected watch) then
    ignore
      (race
         (Wire.Wait { wait_ms = late_banner_ms })
         ~stop:(fun _ -> seen_expected watch)
         ~until_screen:false);
  match watch.seen with
  | Some seen when seen = watch.expected -> Ok ()
  | Some seen -> Error (wrong_area ~seen watch.expected)
  | None -> Error (no_area_banner watch.expected)

type watch_banner =
  (unit -> (unit, Failure.cause) result) -> (unit, Failure.cause) result

let resumed watch (walk : Swsh_rules.walk) =
  if seen_expected watch then { walk with area = None } else walk

let guard race ~watch_banner (walk : Swsh_rules.walk) walk_legs =
  match walk.area with
  | None -> (walk_legs race, walk)
  | Some expected ->
      let watch = create expected in
      let race = watch_race watch race in
      let walk_and_check () =
        Result.bind (walk_legs race) (finish watch race)
      in
      let outcome = watch_banner walk_and_check in
      (outcome, resumed watch walk)
