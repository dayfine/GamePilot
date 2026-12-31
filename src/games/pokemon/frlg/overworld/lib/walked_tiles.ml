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

(* A jogger is on the tile ahead for half of his way there and back (1067 ms on
   Kindle Road), and holds again in step with him all meet him. Six with gaps
   growing by 150 ms cannot, however long one hold and its count take. *)
let max_retries = 6
let first_gap_ms = 350
let gap_step_ms = 150
let retry_gap_ms n = first_gap_ms + (gap_step_ms * (n - 1))

let pause ms =
  ignore (Effects.await ~timeout_ms:ms (fun _ -> false) : Effects.awaited)

type reading = All | Short of int | Unclear

(* A count of {!most_tiles} on a longer leg says only "at least that many":
   the shots cannot tell more, so it is no count. *)
let reading (spec : Grid_walker.Leg_spec.t) before after =
  match (before, after) with
  | Some before, Some after -> (
      match
        tiles_walked ~before ~after spec.direction ~max_tiles:spec.tiles
      with
      | Some walked when walked >= spec.tiles -> All
      | Some walked when walked < most_tiles spec.direction -> Short walked
      | Some _ | None -> Unclear)
  | _ -> Unclear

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
   the player is not on. *)
let counts (leg : Connected_maps.place Grid_planning.Leg.t) = not leg.warps

let may_be_blocked w (leg : Connected_maps.place Grid_planning.Leg.t) =
  List.exists (Frlg_steps.may_wander_onto w) (Walked_trail.leg_tiles w leg)

let hopped ?tiles (leg : Connected_maps.place Grid_planning.Leg.t) =
  match tiles with
  | Some t when leg.start.map = leg.finish.map ->
      abs (leg.finish.tile.x - leg.start.tile.x)
      + abs (leg.finish.tile.y - leg.start.tile.y)
      <> t
  | Some _ | None -> false

let before_hold ?tiles leg =
  if counts leg && not (hopped ?tiles leg) then shot () else None

type verdict =
  | Walked_all
  | At_wall
  | Hold_rest of int
  | Stopped_short of Pokemon_engine.Failure.cause

let short_cause (spec : Grid_walker.Leg_spec.t) walked =
  Pokemon_engine.Failure.cause "walk_short"
    (Printf.sprintf
       "%s: the screen moved %d of %d tiles: the walk ended short of the leg's \
        end, and no one wanders onto it."
       (Grid_walker.Leg_spec.to_string spec)
       walked spec.tiles)

let uncounted_cause (spec : Grid_walker.Leg_spec.t) =
  Pokemon_engine.Failure.cause "walk_uncounted"
    (Printf.sprintf
       "%s: a battle seen late may have cut the leg short, and the screen does \
        not tell how many tiles were walked."
       (Grid_walker.Leg_spec.to_string spec))

(* A hold to a wall that ends short may have started nearer the wall than
   reckoned: the rest is held again, and a hold again that moves nothing is at
   the wall, the leg's end (the fork's judge_movement takes such a bump as
   walked). Where someone wanders, only the last hold again says so: until then
   a person may stand in the way. The rest of a leg with wild battles is held
   again too: a battle mid-leg whose tiles [measured] cannot count is placed by
   its flash's timing, which the Switch's video lag (about 200 ms) puts a tile
   too far on a running leg. *)
let short_verdict ~may_be_blocked ~wild ~holds (spec : Grid_walker.Leg_spec.t)
    walked =
  let sure_after = if may_be_blocked then max_retries else 1 in
  if walked = 0 && spec.to_wall && holds > sure_after then At_wall
  else if may_be_blocked || wild || spec.to_wall then Hold_rest walked
  else Stopped_short (short_cause spec walked)

(* With no clear count a leg is taken as walked, but not an open one after a
   battle seen late: that battle may have started on any of its tiles, or on
   the turn before them. *)
let verdict ~may_be_blocked ~wild ~late_battle ~holds
    (spec : Grid_walker.Leg_spec.t) = function
  | Unclear when late_battle && not spec.to_wall ->
      Stopped_short (uncounted_cause spec)
  | All | Unclear -> Walked_all
  | Short walked -> short_verdict ~may_be_blocked ~wild ~holds spec walked

(* How far a leg got, counted from the last still shot on it. *)
type count = { from : Boulder_press.image option; walked : int }

let count_from from = ref { from; walked = 0 }

let measured_now count (spec : Grid_walker.Leg_spec.t) =
  let ( let* ) = Option.bind in
  let left = spec.tiles - !count.walked in
  let* before = !count.from in
  let* after = shot () in
  let* n = tiles_walked ~before ~after spec.direction ~max_tiles:left in
  if n < most_tiles spec.direction || n = left then (
    let walked = !count.walked + n in
    count := { from = Some after; walked };
    Some walked)
  else None

let measured count spec : Grid_trace.Leg_record.Interrupt.t -> int option =
  function
  | Wild_battle -> measured_now count spec
  | Dialogue | Trainer | Scene | Blocked -> None

type held = {
  spec : Grid_walker.Leg_spec.t;
  before : Boulder_press.image option;
  holds : int;
}

let held_from count spec =
  { spec = rest_of spec ~walked:!count.walked; before = !count.from; holds = 1 }

(* A bump's walk in place: 32 frames (pokefirered PlayerNotOnBikeCollide).
   Until it ends the player counts as moving, and the next leg's turn tap
   steps a tile instead of turning (CheckMovementInputNotOnBike). *)
let bump_ms = 550

let count_hold ~log ~may_be_blocked ~wild ~late_battle ~hold
    { spec; before; holds } =
  let after = Option.bind before (fun _ -> shot ()) in
  let reading = reading spec before after in
  match verdict ~may_be_blocked ~wild ~late_battle ~holds spec reading with
  | Walked_all -> Ok None
  | At_wall ->
      pause bump_ms;
      Ok None
  | Stopped_short cause -> Error cause
  | Hold_rest walked when holds > max_retries ->
      Error (blocked_cause spec walked)
  | Hold_rest walked ->
      log (held_again_line spec walked holds);
      pause (retry_gap_ms holds);
      let rest = rest_of spec ~walked in
      hold rest;
      Ok (Some { spec = rest; before = after; holds = holds + 1 })

let walk_rest ~log ~may_be_blocked ~wild ~late_battle ~hold held =
  let rec go ~late_battle held =
    match count_hold ~log ~may_be_blocked ~wild ~late_battle ~hold held with
    | Ok None -> Ok ()
    | Ok (Some held) -> go ~late_battle:false held
    | Error cause -> Error cause
  in
  go ~late_battle held
