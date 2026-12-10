(* A test's effect handler in place of a daemon: its own clock, a frame per
   [frame_ms], the screen whatever the test shows from a time on, switched by
   a script reacting to each press. The screen, its probes and a press's menu
   moves are the game's ({!game}). *)

type press = {
  buttons : Wire.button list;
  at_ms : int;
  hold_ms : int;
  index : int;
}

type 'screen t = {
  game : 'screen game;
  frame_ms : int;  (** The clock's step from one frame to the next. *)
  input_delay_ms : int;
      (** A menu takes no cursor tap until it has shown this long. *)
  capture_latencies_ms : int list;
      (** A cursor move reaches the frames this long after its tap, taps taking
          these in turn, as the Switch's capture card shows them (console B,
          2026-11-23: about 160 or about 335 ms, p99 336). *)
  mutable clock_ms : int;
  mutable seq : int;
  mutable shows : (int * 'screen) list;  (** From a time on, newest first. *)
  mutable presses : press list;  (** Newest first. *)
  mutable react : 'screen t -> press -> unit;
  mutable subscribed : string list;
      (** Probe ids the code under test subscribed, for the text lines. *)
  mutable more_probes :
    subscribed:string list -> 'screen -> (string * Wire.probe_result) list;
      (** Probes a sim adds from its own state, such as the map under its
          player: none unless it sets them. *)
}

(* What a game gives the timeline. *)
and 'screen game = {
  initial : 'screen;  (** On screen before anything else shows. *)
  probes :
    subscribed:string list -> 'screen -> (string * Wire.probe_result) list;
      (** The screen's probes, given the ids the code under test subscribed. *)
  on_press : 'screen t -> press -> unit;
      (** What the game does with a press before the script reacts: a menu's
          cursor moves. *)
}

let create ~game ?(react = fun _ _ -> ()) ?(frame_ms = 1) ?(input_delay_ms = 0)
    ?(capture_latencies_ms = [ 0 ]) () =
  {
    game;
    frame_ms;
    input_delay_ms;
    capture_latencies_ms;
    clock_ms = 0;
    seq = 0;
    shows = [ (0, game.initial) ];
    presses = [];
    react;
    subscribed = [];
    more_probes = (fun ~subscribed:_ _ -> []);
  }

let show t ~at_ms screen = t.shows <- (at_ms, screen) :: t.shows

let screen_at t ms =
  let current =
    List.fold_left
      (fun best (from, s) ->
        match best with
        | Some (f, _) when f >= from -> best
        | _ when from <= ms -> Some (from, s)
        | _ -> best)
      None t.shows
  in
  Option.fold ~none:t.game.initial ~some:snd current

(* When the menu on screen at [ms] showed, its cursor moves aside: [same]
   tells two screens of one menu. *)
let shown_since t ~same ms =
  let now = screen_at t ms in
  let rec back since = function
    | (from, s) :: rest when same s now -> back from rest
    | _ -> since
  in
  List.filter (fun (from, _) -> from <= ms) t.shows
  |> List.stable_sort (fun (a, _) (b, _) -> compare b a)
  |> back ms

(* How late the frames show what this press did. *)
let latency_of t (p : press) =
  let latencies = t.capture_latencies_ms in
  List.nth latencies (p.index mod List.length latencies)

let frame t : Wire.frame =
  let screen = screen_at t t.clock_ms in
  {
    seq = t.seq;
    t_ms = float_of_int t.clock_ms;
    probes =
      t.game.probes ~subscribed:t.subscribed screen
      @ t.more_probes ~subscribed:t.subscribed screen;
  }

let tick t =
  t.clock_ms <- t.clock_ms + t.frame_ms;
  t.seq <- t.seq + 1;
  frame t

(* Frames for [ms] ms; the first on which [stop] holds, if one does. *)
let rec run_frames t ms stop =
  if ms <= 0 then None
  else
    let f = tick t in
    if stop f then Some f else run_frames t (ms - t.frame_ms) stop

let start_command t (command : Wire.command) =
  match command with
  | Press { buttons; hold_ms; cooldown_ms; _ } ->
      let press =
        { buttons; at_ms = t.clock_ms; hold_ms; index = List.length t.presses }
      in
      t.presses <- press :: t.presses;
      t.game.on_press t press;
      t.react t press;
      hold_ms + cooldown_ms
  | Wait { wait_ms } -> wait_ms

let done_ t : Wire.batch_done =
  { batch_id = "scripted"; seq = t.seq; t_ms = float_of_int t.clock_ms }

let race t commands stop : Effects.raced =
  let rec go = function
    | [] -> Effects.Finished (done_ t)
    | command :: rest -> (
        match run_frames t (start_command t command) stop with
        | Some f -> Effects.Stopped f
        | None -> go rest)
  in
  go commands

let submit t commands =
  match race t commands (fun _ -> false) with
  | Finished d -> d
  | Stopped _ -> done_ t

let await t pred timeout_ms : Effects.awaited =
  let now = frame t in
  if pred now then Holds now
  else
    match run_frames t timeout_ms pred with
    | Some f -> Holds f
    | None -> Timeout

let run t f =
  let open Effect.Deep in
  try_with f ()
    {
      effc =
        (fun (type a) (eff : a Effect.t) ->
          let answer (v : unit -> a) =
            Some (fun (k : (a, _) continuation) -> continue k (v ()))
          in
          match eff with
          | Effects.Submit commands -> answer (fun () -> submit t commands)
          | Effects.Race (commands, stop) ->
              answer (fun () -> race t commands stop)
          | Effects.Await (pred, timeout_ms) ->
              answer (fun () -> await t pred timeout_ms)
          | Effects.Now -> answer (fun () -> float_of_int t.clock_ms)
          | Effects.Read -> answer (fun () -> Some (frame t))
          | Effects.Subscribe probes ->
              answer (fun () ->
                  let ids =
                    List.map (fun (p : Wire.probe_spec) -> p.id) probes
                  in
                  t.subscribed <- ids @ t.subscribed;
                  ids)
          | Effects.Unsubscribe ids ->
              answer (fun () ->
                  t.subscribed <-
                    List.filter (fun id -> not (List.mem id ids)) t.subscribed;
                  ids)
          | Effects.Upload_template png ->
              answer (fun () -> Digest.to_hex (Digest.string png))
          | _ -> None);
    }

let button_text = function
  | Wire.Up -> "up"
  | Down -> "down"
  | Left -> "left"
  | Right -> "right"
  | b -> Wire.string_of_button b

let press_text p =
  let buttons = String.concat "+" (List.map button_text p.buttons) in
  if p.hold_ms <= 160 then buttons else Printf.sprintf "%s %d" buttons p.hold_ms

(* Runs of one press: ["B x3"]. *)
let rec runs = function
  | [] -> []
  | first :: rest ->
      let rec count n = function
        | x :: tail when x = first -> count (n + 1) tail
        | tail -> (n, tail)
      in
      let n, tail = count 1 rest in
      (if n > 1 then Printf.sprintf "%s x%d" first n else first) :: runs tail

(* The presses, oldest first: ["down 801"] for a hold, ["a"] for a tap of
   160 ms or less, a run of one press counted. *)
let presses_text t =
  List.rev_map press_text t.presses |> runs |> String.concat ", "

let is_dpad = function Wire.Up | Down | Left | Right -> true | _ -> false
let holds_dpad p = List.exists is_dpad p.buttons
