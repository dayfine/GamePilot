module Input = Sv_actions.Story_input

type game_steps = {
  read_dialog : unit -> bool;
  submit : Wire.command list -> unit;
  log : string -> unit;
}

type limits = { reads : int; stick_ms : int }

let limits = { reads = 2; stick_ms = 300 }

let rec confirmed steps reads =
  reads = 0
  ||
  (Input.stick steps.submit (0., 1.) limits.stick_ms;
   steps.read_dialog () && confirmed steps (reads - 1))

let held steps =
  if confirmed steps limits.reads then Sv_actions.Walk_interrupt.Talk_started
  else (
    steps.log "a dialog read did not hold; walking on.";
    Sv_actions.Walk_interrupt.Continue)
