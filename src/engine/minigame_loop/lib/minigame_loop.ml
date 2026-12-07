type progress = { done_ : int; total : int; budget_left : int option }
type mode = Act | Search | Recover
type 'action decision = Move of mode * 'action | Done
type 'observation sighting = Playing of 'observation | Ended of string
type 'press input = Press of 'press | Wait_ms of int

module type MINIGAME = sig
  type look
  type observation
  type memory
  type action
  type press

  val observe : memory -> step:int -> look -> observation sighting
  val progress : memory -> observation -> progress
  val decide : memory -> stalled:bool -> observation -> action decision
  val notes : memory -> step:int -> observation -> action -> string list
  val inputs : memory -> observation -> action -> press input list
  val remember : memory -> observation -> action -> memory
end

module Make (M : MINIGAME) = struct
  type game_steps = {
    look : unit -> (M.look, string) result;
    act : M.press -> unit;
    wait : int -> unit;
    now : unit -> float;
    log : string -> unit;
  }

  type ending = Game_ended of string | Goal_met | Step_cap

  type outcome = {
    steps : int;
    ending : ending;
    memory : M.memory;
    progress : progress option;
    stalls : int;
    elapsed_ms : float;
    slowest_step_ms : float;
  }

  type state = {
    step : int;
    mem : M.memory;
    last : progress option;
    misses : int;
    stall_count : int;
    started_ms : float;
    slowest_ms : float;
  }

  (* After one look: the run is over, or it plays on from [state]. *)
  type next = Over of outcome | Play_on of state

  let finish (steps : game_steps) ending st =
    {
      steps = st.step;
      ending;
      memory = st.mem;
      progress = st.last;
      stalls = st.stall_count;
      elapsed_ms = steps.now () -. st.started_ms;
      slowest_step_ms = st.slowest_ms;
    }

  (* A miss: the progress read after a move is no higher than before it. The
     first look has no move before it. *)
  let misses_after st (now : progress) =
    match st.last with
    | Some before when now.done_ <= before.done_ -> st.misses + 1
    | Some _ | None -> 0

  let is_stalled stall_after misses =
    match stall_after with Some n -> misses >= n | None -> false

  let send (steps : game_steps) = function
    | Press p -> steps.act p
    | Wait_ms ms -> steps.wait ms

  let make_move (steps : game_steps) st obs action =
    List.iter steps.log (M.notes st.mem ~step:st.step obs action);
    List.iter (send steps) (M.inputs st.mem obs action);
    M.remember st.mem obs action

  let play_look ~stall_after (steps : game_steps) st ~look_ms obs =
    let read = M.progress st.mem obs in
    let misses = misses_after st read in
    let stalled = is_stalled stall_after misses in
    let st = { st with last = Some read; misses } in
    match M.decide st.mem ~stalled obs with
    | Done -> Over (finish steps Goal_met st)
    | Move (_, action) ->
        let mem = make_move steps st obs action in
        let took = steps.now () -. look_ms in
        Play_on
          {
            st with
            step = st.step + 1;
            mem;
            misses = (if stalled then 0 else misses);
            stall_count = st.stall_count + Bool.to_int stalled;
            slowest_ms = Float.max st.slowest_ms took;
          }

  let step_once ~stall_after (steps : game_steps) st =
    let look_ms = steps.now () in
    Result.map
      (fun look ->
        match M.observe st.mem ~step:st.step look with
        | Ended why ->
            steps.log why;
            Over (finish steps (Game_ended why) st)
        | Playing obs -> play_look ~stall_after steps st ~look_ms obs)
      (steps.look ())

  let rec go ~stall_after ~max_steps steps st =
    if st.step >= max_steps then Ok (finish steps Step_cap st)
    else
      match step_once ~stall_after steps st with
      | Error e -> Error e
      | Ok (Over outcome) -> Ok outcome
      | Ok (Play_on st) -> go ~stall_after ~max_steps steps st

  let run ?stall_after ~max_steps (steps : game_steps) memory =
    go ~stall_after ~max_steps steps
      {
        step = 0;
        mem = memory;
        last = None;
        misses = 0;
        stall_count = 0;
        started_ms = steps.now ();
        slowest_ms = 0.;
      }
end
