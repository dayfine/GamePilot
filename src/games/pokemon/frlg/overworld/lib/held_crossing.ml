open Grid_maps
open Grid_geometry

type leg = Trainer_crossing.leg
type cause = Pokemon_engine.Failure.cause

type held =
  | Held_whole
  | Wild_stop of { tiles : int }
  | Trainer_text of {
      elapsed_ms : int;
      tile_ms : int;
      fought : (unit, cause) result;
    }

type after = Quiet | Trainer_after of (unit, cause) result

type game_steps = {
  hold_leg : leg -> (held, cause) result;
  watch_after : unit -> after;
  log : string -> unit;
}

type candidate = {
  steps : int;
  place : Connected_maps.place;
  trainers : Trainer_sight.trainer list;
  earliest_ms : int;
  latest_ms : int option;
}

let leg_tiles (leg : leg) =
  match leg.kind with Walk { tiles; _ } -> tiles | Special_step _ | Face -> 0

(* The leg's start, then each tile a step lands on, before a warp. *)
let stands w (leg : leg) =
  let steps = Trainer_crossing.leg_steps w leg (leg_tiles leg) in
  let rec before_warp i = function
    | (s : _ Grid_planning.Leg.step) :: rest when not s.warped ->
        (i, s.next) :: before_warp (i + 1) rest
    | _ -> []
  in
  (0, leg.start) :: before_warp 1 steps

let text_window ~tile_ms ~tiles ~steps distances =
  let text d = Trainer_sight.text_shows_ms ~distance:d in
  let near = List.fold_left min max_int distances
  and far = List.fold_left max 0 distances in
  let at = steps * tile_ms in
  if steps = 0 then (0, Some (text far))
  else if steps >= tiles then (at + text near, None)
  else (at + text near, Some (at + text far))

let candidate w ~beaten ~tile_ms ~tiles (steps, place) =
  match Trainer_sight.seeing w ~beaten place with
  | [] -> None
  | trainers ->
      let distances =
        List.concat_map (fun tr -> Trainer_sight.distances w tr place) trainers
      in
      let earliest_ms, latest_ms =
        text_window ~tile_ms ~tiles ~steps distances
      in
      Some { steps; place; trainers; earliest_ms; latest_ms }

(* Up to the first a trainer always sees: the player is stopped there at the
   latest. *)
let rec up_to_certain w = function
  | [] -> []
  | c :: rest ->
      if
        List.exists
          (fun tr -> Trainer_sight.always_sees w tr c.place)
          c.trainers
      then [ c ]
      else c :: up_to_certain w rest

let candidates w ~beaten ~tile_ms leg =
  let tiles = leg_tiles leg in
  stands w leg
  |> List.filter_map (candidate w ~beaten ~tile_ms ~tiles)
  |> up_to_certain w

let watched w ~beaten leg = candidates w ~beaten ~tile_ms:0 leg <> []
let passing_preferred_ms = 60

(* How far [elapsed_ms] falls outside the candidate's window; the leg's end,
   where any text late enough fits, by {!passing_preferred_ms} more. *)
let miss_ms ~elapsed_ms c =
  if elapsed_ms < c.earliest_ms then c.earliest_ms - elapsed_ms
  else
    match c.latest_ms with
    | Some latest when elapsed_ms > latest -> elapsed_ms - latest
    | Some _ -> 0
    | None -> passing_preferred_ms

let stopped_on w ~beaten ~tile_ms ~elapsed_ms leg =
  List.fold_left
    (fun best c ->
      match best with
      | Some b when miss_ms ~elapsed_ms b <= miss_ms ~elapsed_ms c -> best
      | _ -> Some c)
    None
    (candidates w ~beaten ~tile_ms leg)

let tile_text (p : Connected_maps.place) = Tile_pos.to_string p.tile

let window_text c =
  Printf.sprintf "%dms%s" c.earliest_ms
    (match c.latest_ms with
    | Some l -> Printf.sprintf "-%dms" l
    | None -> " on")

let stop_after_text g w ~beaten ~tile_ms ~elapsed_ms leg fought =
  Result.bind fought @@ fun () ->
  match stopped_on w ~beaten ~tile_ms ~elapsed_ms leg with
  | None ->
      Error
        (Pokemon_engine.Failure.cause "trainer_unplaced"
           (Printf.sprintf
              "a trainer's text %dms into the hold from %s, where no trainer \
               is reckoned to see"
              elapsed_ms (tile_text leg.start)))
  | Some c ->
      g.log
        (Printf.sprintf
           "Route: a trainer's text %dms into the hold: stopped on %s, %d of \
            %d tiles (text due %s)."
           elapsed_ms (tile_text c.place) c.steps (leg_tiles leg)
           (window_text c));
      Ok (Trainer_crossing.after_trainer ~log:g.log w c.place c.trainers)

(* The rest of [leg] from the [tiles]th step on. *)
let rest_of w (leg : leg) tiles : leg option =
  let total = leg_tiles leg in
  let steps = Trainer_crossing.leg_steps w leg total in
  match
    (leg.kind, if tiles > 0 then List.nth_opt steps (tiles - 1) else None)
  with
  | Walk { to_wall; _ }, Some (s : _ Grid_planning.Leg.step) when tiles < total
    ->
      Some
        {
          leg with
          start = s.next;
          kind = Walk { tiles = total - tiles; to_wall };
        }
  | Walk _, None when tiles <= 0 -> Some leg
  | _ -> None

let rec walk g w ~beaten (leg : leg) =
  match g.hold_leg leg with
  | Error _ as e -> e
  | Ok Held_whole -> (
      match g.watch_after () with
      | Quiet -> Ok Trainer_crossing.Walked
      | Trainer_after fought ->
          g.log
            ("Route: a trainer's text on the leg's end, " ^ tile_text leg.finish
           ^ ".");
          Result.map
            (fun () ->
              Trainer_crossing.after_trainer ~log:g.log w leg.finish
                (Trainer_sight.seeing w ~beaten leg.finish))
            fought)
  | Ok (Wild_stop { tiles }) -> (
      match rest_of w leg tiles with
      | Some rest -> walk g w ~beaten rest
      | None -> Ok Trainer_crossing.Walked)
  | Ok (Trainer_text { elapsed_ms; tile_ms; fought }) ->
      stop_after_text g w ~beaten ~tile_ms ~elapsed_ms leg fought
