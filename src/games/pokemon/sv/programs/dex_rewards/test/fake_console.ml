(* The tests' console: a clock that the commands advance (a press by its hold
   and release, a wait by its time) and the buttons pressed, each handed to the
   game being simulated. *)

type t = { mutable clock : float; mutable pressed : Wire.button list }

let make () = { clock = 0.; pressed = [] }

let submit console ~on_press commands =
  List.iter
    (function
      | Wire.Wait { wait_ms } ->
          console.clock <- console.clock +. float_of_int wait_ms
      | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
          console.clock <- console.clock +. float_of_int (hold_ms + cooldown_ms);
          List.iter
            (fun b ->
              console.pressed <- b :: console.pressed;
              on_press b)
            buttons)
    commands

let pressed console = List.rev console.pressed
let now console () = console.clock
let show_buttons bs = String.concat " " (List.map Wire.string_of_button bs)
