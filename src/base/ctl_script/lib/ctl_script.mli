(** The commands of [gamepilot ctl], one per line of a script or one from the
    command line: [press A 100 800] (button, hold ms, wait ms after the
    release), [press A+RIGHT 600 200] (buttons held together),
    [dpad DOWN 160 800], [shot NAME], [wait MS]; [#] starts a comment. Buttons
    are the daemon's (protocol/v1), any case: the GBA buttons, and the Switch's
    own HOME, X, Y, ZL, ZR, PLUS, MINUS and LSTICK, which only the Switch
    backend takes (on the Switch, START and SELECT press Plus and Minus too, as
    the Switch's GBA app maps them). *)

type step =
  | Press of {
      buttons : Wire.button list;
      hold_ms : int;
      wait_ms : int;
      times : int;
    }
      (** [times] presses of [buttons] together, each held [hold_ms], then
          [wait_ms] released *)
  | Stick of {
      side : [ `Left | `Right ];
      stick : Wire.stick;
      hold_ms : int;
      wait_ms : int;
    }
      (** the [side] stick tilted for [hold_ms], then centred for [wait_ms] (the
          Switch only) *)
  | Wait of int  (** ms *)
  | Shot of string  (** a PNG path ([.png] added when it has no extension) *)
  | Read of string  (** a reader's name *)
  | Status

val default_hold_ms : int
(** 100 *)

val default_wait_ms : int
(** 500 *)

val parse_words : string list -> (step, string) result
(** One command as words: [press BUTTON[+BUTTON...] [HOLD [WAIT]]],
    [dpad DIRECTION [N]] ([N] taps) or [dpad DIRECTION HOLD WAIT],
    [stick X Y [HOLD [WAIT]]] (-1..1, +x right, +y up), each with [--hold MS]
    and [--wait MS]; [wait MS], [shot FILE], [read READER], [status]. *)

val parse_line : string -> (step option, string) result
(** One script line: [None] for a blank or comment line. *)

val sends_input : step -> bool
(** Presses, stick tilts and waits need the input lease; shots, reads and status
    do not. *)

val commands : step -> Wire.command list
(** The batch a press, a stick tilt or a wait submits; [[]] for the others. *)

type reader = {
  name : string;
  doc : string;
  read : picture:Wire.box -> (string * string) list;
}
(** A reader [read NAME] runs once on the current frame: its name, a line saying
    what it reads, and the reading as [field: value] pairs, in the effect
    context, given where the game picture sits in the frame ([hello]'s
    viewport). *)

val game_readers : game:string -> reader list -> reader list
(** A game's readers named [<game>_<name>] ([frlg_battle], [swsh_battle_menu]),
    so readers of different games never share a name in the one table
    [gamepilot ctl read] looks in, and a reader read on the console names the
    game it is for. *)

val find_reader : reader list -> string -> (reader, string) result
(** The reader of that exact name; [Error "unknown reader NAME"] when there is
    none, which also names the readers that are [NAME] behind a game's prefix
    ([battle]: [frlg_battle]). Never another game's reader by a shorter name. *)
