(** Fast initial-screen check for Switch programs and [--preflight]: before a
    program's first step or soft reset, {!check} reads the screen without
    pressing any button and classifies it. A screen that stays black, the card's
    no-signal bars or no frame fail instead of retrying soft resets; HOME and
    the user select follow the caller's {!expectation}. *)

(** What the Switch screen shows when a program starts. *)
type screen =
  | Black
      (** A black or flat-dark picture ({!Home_screen.black} or
          {!Black_screen.shown}): the console appears asleep, off, or the
          capture card shows a black screen. *)
  | Home of { cursor : int option; game_tile : int option }
      (** The Switch HOME menu (lit), with the cursor slot and the target game's
          tile slot among the four visible tiles when known. *)
  | Home_dimmed  (** The Switch HOME menu, dimmed after sitting idle. *)
  | User_select  (** The Switch "Who is using the software?" screen. *)
  | No_signal
      (** The capture card's no-signal colour bars ({!No_signal.shown}): the
          console is asleep, off or undocked, or the HDMI cable is out. *)
  | In_game
      (** Neither black, the card's bars nor a Switch system menu: a game (or
          another screen). *)
  | No_frame  (** No frame arrived from the daemon within the read timeout. *)

(** What screen a Switch program expects when it starts. *)
type expectation =
  | In_game_read_only
      (** Must already be in a game; fail on a screen that stays black, the
          card's bars, no frame, HOME, dimmed HOME, or user select without
          pressing any button. *)
  | In_game_or_resume of Home_screen.tile_color option
      (** Must be in the target game. With a tile colour, HOME or the user
          select resumes or launches it ({!Console_park.resume}) and any other
          screen (maybe another game) goes through HOME to check its tile first.
          With [None], as {!In_game_read_only}. *)
  | In_game_or_home
      (** May start either in the game or on HOME / user select (e.g. programs
          that navigate from HOME themselves); fail on a screen that stays
          black, the card's bars or no frame. *)

val classify : Effects.measurements -> screen
(** Classifies one frame's {!Home_screen}, {!Black_screen} and {!No_signal}
    measurements. *)

val read : picture:Wire.box -> ?tile:Home_screen.tile_color -> unit -> screen
(** Subscribes to {!Home_screen}, {!Black_screen} and {!No_signal} probes over
    [picture], waits briefly for a frame, and returns {!classify} of that frame
    (or {!No_frame} on timeout). A black frame is waited out for a few seconds,
    until another screen holds: a game's intro cuts to black between scenes.
    Presses nothing. *)

val check :
  log:(string -> unit) ->
  picture:Wire.box ->
  expectation ->
  (unit, string) result
(** Reads the current screen via {!read}, logs it, and checks it against
    [expectation]. Returns [Ok ()] when the console is ready for the program,
    else [Error reason] explaining what screen the console is on. *)

val check_unless_chained :
  already_at_start:bool ->
  log:(string -> unit) ->
  picture:Wire.box ->
  expectation ->
  (unit, string) result
(** When [already_at_start] is [false], runs {!check}; when [true] (continuing
    directly from a previous passing checkpoint or round), logs that the check
    is skipped and returns [Ok ()] without reading a frame or pressing any
    button. *)

val screen_to_string : screen -> string
(** Human-readable description of a {!screen} reading, for logs and errors. *)
