module Walk = Sv_rules.Walk_args
module Input = Sv_actions.Story_input

type stop = Battle of Timed_sticks.cut | Turn of float

type game_steps = {
  race :
    Wire.command list ->
    turn:(t_ms:float -> Sv_readers.Meadow_pokemon.sighting list -> bool) ->
    stop option;
  check_interrupt :
    unit -> (Map_walk.interrupt, Engine_run.Failure.cause) result;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let ( let* ) = Result.bind
let max_battles = 3

(* A turn is held at least this long: a sighting that flickers must not make
   the stick flutter. *)
let min_turn_ms = 300.

(* A stick this small is a pause in the recording: nothing is run at. *)
let still = 0.2

type state = { berth : Wide_berth.t; deg : float; battles : int }

let turned_move deg (m : Walk.stick_move) =
  let x, y = Wide_berth.turned deg (m.x, m.y) in
  { m with x; y }

(* The stick the recording holds [ms] into the moves. *)
let rec stick_at ~ms = function
  | [] -> (0., 0.)
  | (m : Walk.stick_move) :: rest ->
      if ms < m.hold_ms then (m.x, m.y) else stick_at ~ms:(ms - m.hold_ms) rest

let pokemon_along stick sightings =
  if Float.hypot (fst stick) (snd stick) < still then []
  else
    List.filter_map Wide_berth.ground_position sightings
    |> List.map (Wide_berth.along ~stick)

let presses deg rest =
  List.filter_map
    (fun m -> Input.stick_move_press ~release_ms:0 (turned_move deg m))
    rest

(* What a batch's frames add up to: the walk's place off its line, and the
   turn the last frame asked for. *)
type watch = {
  mutable berth : Wide_berth.t;
  mutable seen_at : float;
  mutable want : float;
}

(* A frame of a batch sent at [start] and turned by [deg]: whether to stop it
   for another turn. *)
let on_frame w ~start ~deg rest ~t_ms sightings =
  w.berth <- Wide_berth.moved w.berth ~dt_ms:(t_ms -. w.seen_at) ~deg;
  w.seen_at <- t_ms;
  let stick = stick_at ~ms:(int_of_float (t_ms -. start)) rest in
  w.want <- Wide_berth.turn w.berth (pokemon_along stick sightings);
  w.want <> deg && t_ms -. start >= min_turn_ms

let log_turn steps w ~left =
  steps.log
    (Printf.sprintf
       "wide berth: turning %.0f deg (%.1f s off the line), %d ms left." w.want
       (Wide_berth.off_line w.berth)
       left)

let too_many_battles steps =
  steps.failed "leg_interrupted"
    (Printf.sprintf
       "%d wild battles cut the wide-berth sticks; the Pokémon there are not \
        being passed."
       max_battles)

let rec play_from steps moves ~hold_ms (state : state) =
  let rest = Timed_sticks.last ~hold_ms moves in
  match presses state.deg rest with
  | [] -> Ok ()
  | batch ->
      let start = steps.now () in
      let w = { berth = state.berth; seen_at = start; want = state.deg } in
      let turn = on_frame w ~start ~deg:state.deg rest in
      let left at_ms =
        hold_ms - max 0 (min hold_ms (int_of_float (at_ms -. start)))
      in
      after_stop steps moves ~left state w (steps.race batch ~turn)

and after_stop steps moves ~left state w = function
  | None -> Ok ()
  | Some (Turn at_ms) ->
      log_turn steps w ~left:(left at_ms);
      play_from steps moves ~hold_ms:(left at_ms)
        { state with berth = w.berth; deg = w.want }
  | Some (Battle cut) ->
      let* intr = steps.check_interrupt () in
      after_battle steps moves ~left:(left cut.at_ms) state intr

(* A battle leaves the player somewhere near: the line starts again there. *)
and after_battle steps moves ~left state (intr : Map_walk.interrupt) =
  match intr with
  | Talk_started | Battle_started -> Ok ()
  | (Continue | Battle_over) when left <= 0 -> Ok ()
  | (Continue | Battle_over) when state.battles >= max_battles ->
      Error (too_many_battles steps)
  | Continue | Battle_over ->
      steps.log
        (Printf.sprintf "wide berth: going on after a wild battle, %d ms left."
           left);
      play_from steps moves ~hold_ms:left
        { berth = Wide_berth.on_line; deg = 0.; battles = state.battles + 1 }

let play steps moves =
  play_from steps moves
    ~hold_ms:(Timed_sticks.total_ms moves)
    { berth = Wide_berth.on_line; deg = 0.; battles = 0 }
