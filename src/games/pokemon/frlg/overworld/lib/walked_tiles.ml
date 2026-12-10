open Grid_geometry
open Grid_maps

let tile = 16

(* The player's tiles in the middle of the screen, with a margin of a tile
   each way: they walk on the spot while the map scrolls. *)
let player_left = 6 * tile
let player_top = 3 * tile
let player_width = 3 * tile
let player_height = (3 * tile) + (tile / 2)

let in_player_box x y =
  x >= player_left
  && x < player_left + player_width
  && y >= player_top
  && y < player_top + player_height

(* One in [stride] pixels each way is enough to tell the shifts apart. *)
let stride = 2

(* A pixel matches when the two shots differ this much (gray) or less: the
   capture's noise, not another tile. *)
let match_tolerance = 24

(* The best shift must leave at most this share of pixels unmatched (people
   walking, flickers), and the next best at least [clear_ratio] times as many:
   a wrong shift of a textured map leaves most unmatched. A map whose tiles
   repeat along the way reads no clear shift. *)
let lined_up_share = 0.3
let clear_ratio = 2.
let least_share = 0.05
let pixel (i : Boulder_press.image) x y = Char.code i.pixels.[(y * i.width) + x]
let samples n = List.init ((n + stride - 1) / stride) (fun i -> i * stride)

(* Whether ([x], [y]) of [after] differs from [before] [off] pixels back, when
   [before] shows that pixel. *)
let unmatched_at (before : Boulder_press.image) after (ox, oy) x y =
  let bx = x + ox and by = y + oy in
  if
    bx < 0 || by < 0 || bx >= before.width || by >= before.height
    || in_player_box x y
  then None
  else Some (abs (pixel after x y - pixel before bx by) > match_tolerance)

(* The share of the pixels both show that differ between [after] and [before]
   moved [k] tiles that way. *)
let unmatched_share before (after : Boulder_press.image) direction k =
  let ({ x = dx; y = dy } : Tile_pos.t) =
    Tile_pos.next { x = 0; y = 0 } direction
  in
  let off = (dx * tile * k, dy * tile * k) in
  let compared =
    List.concat_map
      (fun y ->
        List.filter_map
          (fun x -> unmatched_at before after off x y)
          (samples after.width))
      (samples after.height)
  in
  match compared with
  | [] -> infinity
  | _ ->
      float_of_int (List.length (List.filter Fun.id compared))
      /. float_of_int (List.length compared)

(* A third of the screen still shared: 6 tiles of the 10 down, 10 of the 15
   across. *)
let rows_shared = 6
let columns_shared = 10

let most_tiles (direction : Direction.t) =
  match direction with
  | North | South -> rows_shared
  | East | West -> columns_shared

let best_two scores =
  List.sort (fun (_, a) (_, b) -> Float.compare a b) scores |> function
  | (k, a) :: (_, b) :: _ -> Some (k, a, b)
  | [ (k, a) ] -> Some (k, a, infinity)
  | [] -> None

let tiles_walked ~before ~after direction ~max_tiles =
  let max_tiles = min max_tiles (most_tiles direction) in
  List.init (max_tiles + 1) (fun k ->
      (k, unmatched_share before after direction k))
  |> best_two
  |> Option.map (fun (k, best, next) ->
         if
           best <= lined_up_share
           && next >= clear_ratio *. Float.max best least_share
         then Some k
         else None)
  |> Option.join

let still_timeout_ms = 500

(* Whether the screen in [m] matches the one before it ([last]), which it
   then replaces. *)
let settled last m =
  match Boulder_press.screen m with
  | None -> false
  | Some now ->
      let before = !last in
      last := Some now;
      Option.fold ~none:false ~some:(fun p -> Boulder_press.still p now) before

let await_still () =
  let last = ref None in
  ignore
    (Effects.await ~timeout_ms:still_timeout_ms (settled last)
      : Effects.awaited);
  !last

let shot () = Effects.with_probes Boulder_press.probes await_still

let shifted steps ~walked =
  List.filter_map
    (fun s -> if s > walked then Some (s - walked) else None)
    steps

let rest_of (spec : Grid_walker.Leg_spec.t) ~walked =
  {
    spec with
    tiles = spec.tiles - walked;
    stalled_steps = shifted spec.stalled_steps ~walked;
    slow_steps = shifted spec.slow_steps ~walked;
  }

let max_retries = 3
let first_gap_ms = 350
let gap_step_ms = 450
let retry_gap_ms n = first_gap_ms + (gap_step_ms * (n - 1))

let pause ms =
  ignore (Effects.await ~timeout_ms:ms (fun _ -> false) : Effects.awaited)

(* A count of {!most_tiles} on a longer leg says only "at least that many":
   the shots cannot tell more, so it is no count. *)
let short_by (spec : Grid_walker.Leg_spec.t) before after =
  match (before, after) with
  | Some before, Some after -> (
      match
        tiles_walked ~before ~after spec.direction ~max_tiles:spec.tiles
      with
      | Some walked when walked = most_tiles spec.direction -> None
      | Some walked when walked < spec.tiles -> Some walked
      | Some _ | None -> None)
  | _ -> None

let blocked_cause (spec : Grid_walker.Leg_spec.t) walked =
  Pokemon_engine.Failure.cause "walk_blocked"
    (Printf.sprintf
       "%d of %d tiles walked %s after %d holds again: something stands in the \
        way."
       walked spec.tiles
       (Direction.name spec.direction)
       max_retries)

let held_again_line (spec : Grid_walker.Leg_spec.t) walked n =
  Printf.sprintf
    "Route: the screen moved %d of %d tiles: a step was blocked; the other %d \
     held again after %dms."
    walked spec.tiles (spec.tiles - walked) (retry_gap_ms n)

(* Every hold with no warp is counted, as the fork judges each hold by the
   screen's movement (judge_movement, Overworld/PokemonFRLG_OverworldRecovery.cpp):
   a walk reckoned on its planned tiles that ended short goes on from a tile
   the player is not on. A hold whose end a trainer's text follows is not
   counted: the text covers the screen. *)
let counts (leg : Connected_maps.place Grid_planning.Leg.t) ~seen =
  (not leg.warps) && not seen

let may_be_blocked w (leg : Connected_maps.place Grid_planning.Leg.t) =
  List.exists (Frlg_steps.may_wander_onto w) (Walked_trail.leg_tiles w leg)

let before_hold leg ~seen = if counts leg ~seen then shot () else None

type verdict =
  | Walked_all
  | Hold_rest of int
  | Stopped_short of Pokemon_engine.Failure.cause

let short_cause (spec : Grid_walker.Leg_spec.t) walked =
  Pokemon_engine.Failure.cause "walk_short"
    (Printf.sprintf
       "%s: the screen moved %d of %d tiles: the walk ended short of the leg's \
        end, and no one wanders onto it."
       (Grid_walker.Leg_spec.to_string spec)
       walked spec.tiles)

(* A hold to a wall that ends short may have started nearer the wall than
   reckoned: the rest is held again, and a hold again that moves nothing is at
   the wall, the leg's end (the fork's judge_movement takes such a bump as
   walked). So is the rest of a leg with wild battles: a battle mid-leg is
   placed by its flash's timing, which the Switch's video lag (about 200 ms)
   puts a tile too far on a running leg. *)
let verdict ~may_be_blocked ~wild ~held_again (spec : Grid_walker.Leg_spec.t)
    ~short =
  match short with
  | None -> Walked_all
  | Some 0 when held_again && spec.to_wall -> Walked_all
  | Some walked when may_be_blocked || wild || spec.to_wall -> Hold_rest walked
  | Some walked -> Stopped_short (short_cause spec walked)

let walk_rest ~log ~may_be_blocked ~wild ~hold spec ~before =
  let rec check n (spec : Grid_walker.Leg_spec.t) before =
    let after = shot () in
    let short = short_by spec before after in
    match verdict ~may_be_blocked ~wild ~held_again:(n > 1) spec ~short with
    | Walked_all -> Ok ()
    | Stopped_short cause -> Error cause
    | Hold_rest walked when n > max_retries -> Error (blocked_cause spec walked)
    | Hold_rest walked ->
        log (held_again_line spec walked n);
        pause (retry_gap_ms n);
        let rest = rest_of spec ~walked in
        hold rest;
        check (n + 1) rest after
  in
  match before with None -> Ok () | Some _ -> check 1 spec before

(* Even pieces, so none is near the most the shots count: a south 9 is held
   as 5 and 4. *)
let pieces (spec : Grid_walker.Leg_spec.t) =
  let most = most_tiles spec.direction in
  let within size steps = List.filter (fun s -> s <= size) steps in
  let rec split (spec : Grid_walker.Leg_spec.t) k =
    if k <= 1 then [ spec ]
    else
      let size = (spec.tiles + k - 1) / k in
      {
        spec with
        tiles = size;
        to_wall = false;
        stalled_steps = within size spec.stalled_steps;
        slow_steps = within size spec.slow_steps;
      }
      :: split (rest_of spec ~walked:size) (k - 1)
  in
  split spec ((spec.tiles + most - 1) / most)

let pieces_line (spec : Grid_walker.Leg_spec.t) pieces =
  Printf.sprintf "Route: %s held in pieces of %s tiles, each counted."
    (Grid_walker.Leg_spec.to_string spec)
    (String.concat ", "
       (List.map
          (fun (p : Grid_walker.Leg_spec.t) -> string_of_int p.tiles)
          pieces))

(* Each piece walked from a new shot, the first from [before]; the first
   error ends the walk. *)
let rec walk_each ~walk before = function
  | [] -> Ok ()
  | [ piece ] -> walk piece ~before
  | piece :: rest ->
      Result.bind (walk piece ~before) (fun () ->
          walk_each ~walk (shot ()) rest)

(* A wild battle mid-leg is placed by its flash's timing, which can be a tile
   off: a count is what finds it, so a leg the shots cannot count whole is
   held in pieces they can. *)
let walk_in_pieces ~log ~wild ~walk (spec : Grid_walker.Leg_spec.t) ~before =
  match before with
  | Some _ when wild && spec.tiles > most_tiles spec.direction ->
      let pieces = pieces spec in
      log (pieces_line spec pieces);
      walk_each ~walk before pieces
  | _ -> walk spec ~before
