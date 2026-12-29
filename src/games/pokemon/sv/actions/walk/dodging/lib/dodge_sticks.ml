module Estimate = Sv_place.Walk_estimate

type stop = Battle of float | Turn of float

type game_steps = {
  race :
    Wire.command list ->
    course:(t_ms:float -> float option) ->
    started:(float -> unit) ->
    turn:(Effects.measurements -> Sv_avoid.Seen_on_run.t -> bool) ->
    keep:(unit -> bool) option ->
    stop option;
  check_interrupt :
    unit -> (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

type scene = Must_come | May_come

open Dodge_walk
module Batch = Dodge_batch
module Next = Next_sticks
module Fail = Dodge_failures

let ( let* ) = Result.bind

(* What stays the same for the whole walk. The estimate's place is shared: a
   walk's pictures correct it from outside too. *)
type setup = {
  steps : game_steps;
  room : Sv_avoid.Free_way.measured;
  estimate : Estimate.t ref;
  scene : scene;
}

let log_turn steps (walk : state) (next : state) ~left_ms ~at_ms =
  if next.turn.deg <> walk.turn.deg then
    steps.log (Dodge_frame.turn_text walk ~left_ms ~at_ms)

let last_moving moves =
  List.fold_left
    (fun best (m : Sv_rules.Walk_args.stick_move) ->
      if Stick_turns.pushed (m.x, m.y) then Some m else best)
    None moves

let tail_msg walk ~ms =
  Printf.sprintf
    "Pokémon dodging: %d ms more to finish the detour (%.1f s off the line)." ms
    (Sv_avoid.Line_place.off_line walk.known.walk)

(* The overworld was not in the pictures for this long when the sticks ended: a
   door took the player, or a loading screen, or a battle is opening. *)
let left_overworld_ms = 300.

let left_overworld (batch : Batch.t) ~now =
  now -. Batch.last_seen_ms batch > left_overworld_ms

let say_ways steps walk =
  let news, walk = Asked_way.news walk in
  List.iter (fun n -> steps.log ("asked way: " ^ Next_way.text n)) news;
  walk

let hears setup walk event =
  let { Asked_way.due; estimate; walk } =
    Asked_way.on !(setup.estimate) walk event
  in
  setup.estimate := estimate;
  (due, walk)

let battle_begins setup walk =
  if Option.is_none walk.way then walk
  else snd (hears setup walk (Battle_began (setup.steps.now ())))

let begun setup walk ~hold_ms moves ~began_ms =
  let estimate, batch =
    Batch.start !(setup.estimate) walk ~hold_ms moves ~began_ms
  in
  setup.estimate := estimate;
  batch

(* The batch begins once at the daemon's stick start, so that probe uploads do
   not consume sticks. The race asks inside its own handler, where no step of
   the game may be taken: all of it is kept in one place until it is over. *)
let race setup walk ~hold_ms moves presses =
  let running = ref None in
  let batch_at began_ms =
    match !running with
    | Some batch -> batch
    | None ->
        let batch = begun setup walk ~hold_ms moves ~began_ms in
        running := Some batch;
        batch
  in
  let turn (m : Effects.measurements) seen =
    let batch = batch_at m.t_ms in
    let looked =
      Batch.on_frame ~room:setup.room !(setup.estimate) batch m seen
    in
    setup.estimate := looked.estimate;
    running := Some looked.now;
    looked.ends
  in
  let keep () = Option.fold ~none:true ~some:Batch.runs_on !running in
  let stop =
    setup.steps.race presses
      ~course:(fun ~t_ms -> Asked_way.course !(setup.estimate) walk ~t_ms)
      ~started:(fun ms -> ignore (batch_at ms : Batch.t))
      ~turn ~keep:(Some keep)
  in
  let ran = Option.fold ~none:walk ~some:(fun b -> b.Batch.walk) !running in
  let walk = say_ways setup.steps ran in
  let now = setup.steps.now () in
  let batch =
    match !running with
    | Some batch -> Batch.with_walk batch walk
    | None -> begun setup walk ~hold_ms moves ~began_ms:now
  in
  (stop, batch, now)

let rec play_from setup moves ~hold_ms walk =
  let steps = setup.steps in
  match
    Stick_turns.presses walk.turn.deg
      (Sv_motion.Stick_moves.last ~hold_ms moves)
  with
  | Error why -> Error (Fail.stick_refused steps.failed why)
  | Ok [] ->
      (* No sticks left is the line's end, not the walk's. *)
      finish setup (begun setup walk ~hold_ms moves ~began_ms:(steps.now ()))
  | Ok presses ->
      let stop, batch, now = race setup walk ~hold_ms moves presses in
      after_race setup batch stop ~now

and after_race setup (batch : Batch.t) stop ~now =
  let walk = batch.walk in
  match (stop, batch.hand_over) with
  | None, _ when left_overworld batch ~now -> off_the_overworld setup batch
  | Some (Turn at_ms), Some hand_over -> hand_on setup batch hand_over ~at_ms
  | Some (Turn at_ms), None ->
      Next.turned walk ~at_ms
      |> go_on setup batch ~wish:Sv_ways.Path_sticks.As_it_is ~at_ms
  | Some (Battle at_ms), _ -> into_battle setup batch at_ms
  | None, _ -> finish setup batch

and hand_on setup ({ walk; _ } as batch : Batch.t) hand_over ~at_ms =
  match hand_over with
  | Lost why -> Error (Fail.way_lost setup.steps.failed why)
  | At_the_end when setup.scene = May_come -> Ok ()
  | At_the_end -> Error (Fail.no_scene setup.steps.failed)
  | Onto_way run -> onto_way setup batch run ~at_ms
  | Camera wish ->
      (if batch.turn_due then Next.turned walk ~at_ms
       else Next.on_as_it_ran walk ~at_ms)
      |> go_on setup batch ~wish ~at_ms
  | Into_tail ms -> into_tail setup batch ~ms (Next.held_on ~at_ms)

and onto_way setup ({ batch; walk; turn_due; _ } : Batch.t) run ~at_ms =
  let starts_ms = Next.starts_ms !(setup.estimate) ~at_ms in
  let camera, walk =
    Asked_way.camera !(setup.estimate) walk ~t_ms:at_ms ~start_ms:starts_ms
  in
  let turned = Next.kept_turn batch walk ~at_ms in
  let parts, laid =
    Way_taken.on_the_run !(setup.estimate) ~at_ms ~starts_ms ~turned ~camera run
  in
  Next.onto_way batch walk ~at_ms ~turn_due parts laid
  |> play_from setup laid.moves ~hold_ms:parts.runs_ms

(* The sticks may end in a battle's opening or a scene's: what opened decides,
   not their end. A battle stopped the player where the overworld was last seen.
   A walk given whole may also end at a door, into a scene of any length. *)
and off_the_overworld setup ({ walk; _ } as batch : Batch.t) =
  match
    setup.steps.race
      [ Wire.Wait { wait_ms = Fail.unknown_screen_ms } ]
      ~course:(fun ~t_ms -> Asked_way.course !(setup.estimate) walk ~t_ms)
      ~started:ignore
      ~turn:(fun _ _ -> true)
      ~keep:None
  with
  | Some (Battle _) -> into_battle setup batch (Batch.last_seen_ms batch)
  | None when Option.is_some walk.way ->
      Error (Fail.unknown_screen setup.steps.failed)
  | None | Some (Turn _) -> stand setup walk

(* The last stick held until back on the line. *)
and into_tail setup ({ batch; walk; _ } : Batch.t) ~ms held_on =
  match last_moving batch.moves with
  | None -> stand setup walk
  | Some m ->
      setup.steps.log (tail_msg walk ~ms);
      play_from setup
        [ { m with hold_ms = ms; right_stick = (0., 0.) } ]
        ~hold_ms:ms
        (held_on (Next.tail walk ~ms))

and stand setup walk =
  match walk.stretch.parts.stands with
  | [] when Option.is_some walk.way -> Error (Fail.no_way setup.steps.failed)
  | [] -> Ok ()
  | stands ->
      let walk = Next.onto_stands walk in
      play_from setup stands ~hold_ms:walk.stretch.parts.runs_ms walk

(* A tail batch that ran out without interruption is already done. *)
and finish setup ({ walk; _ } as batch : Batch.t) =
  if walk.stretch.tail then stand setup walk
  else
    match Next.tail_ms walk ~left:0 with
    | Some ms -> into_tail setup batch ~ms Fun.id
    | None -> stand setup walk

(* The rest of the same moves, behind those already run. *)
and go_on setup (batch : Batch.t) ~wish ~at_ms next =
  let left = Batch.left_at batch at_ms in
  log_turn setup.steps batch.walk next ~left_ms:left ~at_ms;
  let estimate = !(setup.estimate) in
  let hold_ms = Next.left_after_swap estimate next left in
  let moves = batch.batch.moves in
  let ran_ms = Sv_motion.Stick_moves.total_ms moves - hold_ms in
  let rest =
    Next.moves_left estimate next moves ~hold_ms
    |> Sv_ways.Path_sticks.tilted (Estimate.motion estimate) wish
  in
  play_from setup
    (Sv_motion.Stick_moves.first ~hold_ms:ran_ms moves @ rest)
    ~hold_ms next

and into_battle setup ({ batch; walk; _ } as ran : Batch.t) at_ms =
  let left = Batch.left_at ran at_ms in
  setup.estimate := Estimate.let_go !(setup.estimate) ~at_ms;
  let walk = battle_begins setup walk in
  let* intr = setup.steps.check_interrupt () in
  match intr with
  | Battle_over
    when Option.is_some walk.way && walk.battles < Fail.battles_allowed walk ->
      after_flee setup batch walk ~left
  | _ -> after_battle setup batch walk ~left intr

(* Off the spot at once, by the source's way or as the walk ran before. *)
and after_flee setup batch walk ~left =
  let now = setup.steps.now () in
  setup.estimate := Estimate.battle_over !(setup.estimate) ~t_ms:now;
  let due, walk = hears setup walk (Fled now) in
  let estimate = !(setup.estimate) in
  let camera, walk = Asked_way.camera estimate walk ~t_ms:now ~start_ms:now in
  let parts, laid =
    match due with
    | Take run -> Way_taken.from_a_stand estimate ~now ~camera run.stretch
    | Run_on | Lost _ | At_the_end ->
        let parts = walk.stretch.parts in
        let parts, runs = Walk_stands.after_flee parts batch.moves ~left in
        (parts, Way_taken.from_here estimate ~now ~camera runs)
  in
  setup.steps.log "asked way: on after a wild battle.";
  Walk_afresh.after_flee estimate parts laid walk ~now
  |> play_from setup laid.moves ~hold_ms:parts.runs_ms

(* After a battle or a dialog the line starts again from here. *)
and after_battle setup batch walk ~left (intr : Sv_actions.Walk_interrupt.t) =
  let steps = setup.steps in
  let resume why next =
    let now = steps.now () in
    let next = next !(setup.estimate) batch walk ~now ~left in
    if left <= 0 then stand setup next
    else (
      steps.log (Printf.sprintf "Pokémon dodging: %s, %d ms left." why left);
      play_from setup batch.moves ~hold_ms:left next)
  in
  match intr with
  | Talk_started | Battle_started -> Ok ()
  | Continue -> resume "resuming after unheld dialog" Walk_afresh.calm
  | Battle_over when walk.battles >= Fail.battles_allowed walk ->
      Error (Fail.too_many_battles steps.failed walk)
  | Battle_over ->
      resume "going on after a wild battle" (fun estimate batch walk ~now ->
          let estimate = Estimate.battle_over estimate ~t_ms:now in
          setup.estimate := estimate;
          Walk_afresh.after_battle estimate batch walk ~now)

let set_off setup ~way ~now (parts : Walk_stands.t)
    (laid : Sv_ways.Path_sticks.laid) =
  Walk_afresh.first !(setup.estimate) ~way parts laid ~now
  |> play_from setup laid.moves ~hold_ms:parts.runs_ms

let play steps ~room ~estimate moves =
  let now = steps.now () in
  let parts, runs = Walk_stands.runs_then_stands moves in
  Way_taken.from_here !estimate ~now ~camera:As_it_is runs
  |> set_off { steps; room; estimate; scene = May_come } ~way:None ~now parts

let play_asking steps ~room ~estimate ~scene source opening =
  let now = steps.now () in
  let parts, laid =
    Way_taken.from_a_stand !estimate ~now ~camera:As_it_is opening
  in
  let way = Some (Next_way.make source) in
  set_off { steps; room; estimate; scene } ~way ~now parts laid
