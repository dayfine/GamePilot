open Grid_maps
open Grid_geometry

type sighting = Spoke | Wild_battle | Nobody
type piece_end = Whole | Held_again
type text_end = Trainer_fought | Message_closed

type game_steps = {
  walk_piece : seen:bool -> Connected_maps.place Grid_planning.Leg.t -> unit;
  count_piece : unit -> (piece_end, Pokemon_engine.Failure.cause) result;
  await_trainer : watch_ms:int -> sighting;
  flee : unit -> (unit, Pokemon_engine.Failure.cause) result;
  answer_text : unit -> (text_end, Pokemon_engine.Failure.cause) result;
  log : string -> unit;
}

type outcome =
  | Walked
  | Stopped_by_trainer of {
      world : Frlg_steps.world;
      at : Connected_maps.place;
      fought : Trainer_sight.trainer list;
    }

type leg = Connected_maps.place Grid_planning.Leg.t
type step = Connected_maps.place Grid_planning.Leg.step

let walk_tiles (leg : leg) =
  match leg.kind with
  | Walk { tiles; to_wall } -> Some (tiles, to_wall)
  | Special_step _ | Face -> None

let leg_steps w (leg : leg) tiles =
  let rec go place i acc =
    if i > tiles then List.rev acc
    else
      match Frlg_steps.press w place leg.direction with
      | None -> List.rev acc
      | Some (s : step) -> go s.next (i + 1) (s :: acc)
  in
  go leg.start 1 []

(* The first of [steps] onto a tile a trainer not beaten may see, as its
   count from 1 and its step; the fork's crossing keeps them all. *)
let first_seen w ~beaten steps =
  let seen (s : step) =
    (not s.warped) && Trainer_sight.seeing w ~beaten s.next <> []
  in
  let rec find i = function
    | [] -> None
    | s :: rest -> if seen s then Some (i, s) else find (i + 1) rest
  in
  find 1 steps

let crosses w ~beaten leg =
  match walk_tiles leg with
  | Some (tiles, _) -> first_seen w ~beaten (leg_steps w leg tiles) <> None
  | None -> false

let rec take n = function
  | x :: rest when n > 0 -> x :: take (n - 1) rest
  | _ -> []

let piece (leg : leg) steps ~count ~tiles ~to_wall : leg =
  let taken = take count steps in
  let last = count >= tiles in
  let finish =
    match List.rev taken with (s : step) :: _ -> s.next | [] -> leg.start
  in
  {
    leg with
    kind = Walk { tiles = count; to_wall = last && to_wall };
    warps = last && leg.warps;
    wild = List.exists (fun (s : step) -> s.wild) taken;
    facing_after = (if last then leg.facing_after else leg.direction);
    finish;
  }

(* Whether the text closed on [tile] was a trainer's, said in the log. *)
let was_trainer g tile = function
  | Trainer_fought ->
      g.log ("Route: a trainer saw the player on " ^ tile ^ ": their battle.");
      true
  | Message_closed ->
      g.log ("Route: a message on " ^ tile ^ " that no battle followed.");
      false

(* After a step onto [at]: the trainers' "!", walk up and text, watched for
   as long as the farthest of them takes; a wild battle is fled, a text no
   battle follows is closed, and the watch begins again. Whether a trainer was
   fought. *)
let rec trainer_fought g w ~beaten at =
  let sight = Trainer_sight.sight_onto w ~beaten at in
  let watch_ms = Trainer_sight.full_watch_ms ~approach_tiles:sight in
  let tile = Tile_pos.to_string at.Connected_maps.tile in
  match g.await_trainer ~watch_ms with
  | Nobody ->
      g.log
        (Printf.sprintf "Route: no trainer spoke on %s in %dms." tile watch_ms);
      Ok false
  | Wild_battle ->
      g.log ("Route: a wild battle on " ^ tile ^ ", fled.");
      Result.bind (g.flee ()) (fun () -> trainer_fought g w ~beaten at)
  | Spoke ->
      Result.bind (g.answer_text ()) (fun ended ->
          if was_trainer g tile ended then Ok true
          else trainer_fought g w ~beaten at)

let tiles_text places =
  String.concat " or "
    (List.map
       (fun (p : Connected_maps.place) -> Tile_pos.to_string p.tile)
       places)

let after_trainer ~log w at trainers =
  let stands =
    List.concat_map (fun tr -> Trainer_sight.walked_up w tr at) trainers
  in
  log
    (Printf.sprintf "Route: the trainer stands on %s; on from %s."
       (tiles_text stands)
       (Tile_pos.to_string at.Connected_maps.tile));
  (* Of several who may have come, any may still be at home. *)
  let w =
    match trainers with [ tr ] -> Trainer_sight.away_from_home w tr | _ -> w
  in
  Stopped_by_trainer
    { world = Frlg_steps.with_walked_up w stands; at; fought = trainers }

let ( let* ) = Result.bind

(* Whether a trainer was fought by the end of a seen piece. A step someone
   stood in the way of is known only once no text covers the screen; held
   again, it may be seen this time. *)
let rec fought_by_end g w ~beaten at =
  let* fought = trainer_fought g w ~beaten at in
  if fought then Ok true
  else
    let* piece_end = g.count_piece () in
    match piece_end with
    | Whole -> Ok false
    | Held_again -> fought_by_end g w ~beaten at

let rec walk_pieces g w ~beaten (leg : leg) ~tiles ~to_wall =
  let steps = leg_steps w leg tiles in
  match first_seen w ~beaten steps with
  | None ->
      g.walk_piece ~seen:false (piece leg steps ~count:tiles ~tiles ~to_wall);
      Ok Walked
  | Some (count, s) ->
      let trainers = Trainer_sight.seeing w ~beaten s.next in
      g.walk_piece ~seen:true (piece leg steps ~count ~tiles ~to_wall);
      let* fought = fought_by_end g w ~beaten s.next in
      if fought then Ok (after_trainer ~log:g.log w s.next trainers)
      else if count >= tiles then Ok Walked
      else
        let rest = tiles - count in
        walk_pieces g w ~beaten
          { leg with start = s.next; kind = Walk { tiles = rest; to_wall } }
          ~tiles:rest ~to_wall

let walk g w ~beaten leg =
  match walk_tiles leg with
  | Some (tiles, to_wall) -> walk_pieces g w ~beaten leg ~tiles ~to_wall
  | None ->
      g.walk_piece ~seen:false leg;
      Ok Walked

let await_on_screen ~watch_ms =
  let up m =
    Frlg_readers.Dialog.dialog_up m || Frlg_readers.Battle_screen.battle_shows m
  in
  match Effects.await ~timeout_ms:watch_ms up with
  | Timeout -> Nobody
  | Holds m when Frlg_readers.Dialog.dialog_up m -> Spoke
  | Holds _ -> Wild_battle

let answer_on_screen ~message_ms ~fight_trainer () =
  let battle = ref None in
  let fight () =
    battle := Some (fight_trainer ());
    Ok ()
  in
  (Walk_interrupts.message ~delay_ms:message_ms ~fight_trainer:fight ()).clear
    ();
  match !battle with
  | None -> Ok Message_closed
  | Some fought -> Result.map (fun () -> Trainer_fought) fought
