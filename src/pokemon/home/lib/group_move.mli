(** A group of Pokémon carried from one box to the same slots of the other, and
    what happens when HOME refuses it ({!Home_message.refused}: a Pokémon in it
    can't enter the game, whatever badge it shows or none). A answers the
    refusal and leaves the group held; B puts it back; then each Pokémon goes
    alone, and one refused alone stays, as a marked one does ({!Partial_box}).
    Errors end "; Pokémon HOME left open, unsaved". GamePilot's own. *)

type game_steps = {
  drop_single : Box_view.slot -> (Home_message.settled, string) result;
      (** Select the Pokémon in the slot alone, carry it to the same slot of the
          other box, drop it and settle the drop ({!Home_message.settle_drop}).
      *)
  expect_moved :
    from:Box_view.slot list ->
    into:Box_view.slot list ->
    string ->
    (unit, string) result;
      (** [from] reads empty and [into] holds Pokémon, or the message is the
          error. *)
  dismiss_message : unit -> bool;
      (** Press A on the message box; whether it is gone after it. *)
  cancel_hold : unit -> unit;
      (** Press B: HOME puts the held group back in its slots. *)
  log : string -> unit;  (** Log a status line. *)
}
(** What {!move} and {!put_back} read and do on the box screen. *)

val other : Box_view.pane -> Box_view.pane
(** The other box. *)

val on : Box_view.pane -> Box_view.slot list -> Box_view.slot list
(** The same rows and columns on [pane]. *)

val slots_text : Box_view.slot list -> string
(** The slots as the user numbers them, 1 to 30 row by row ("1, 7, 21"), or
    "none". *)

val put_back :
  game_steps ->
  what:string ->
  back:(unit -> (unit, string) result) ->
  (unit, string) result
(** After a refusal: A until the message is gone ({!Home_message.max_presses} at
    most), B, then [back] checks the group is in its slots again. *)

val move :
  game_steps ->
  what:string ->
  drop:(unit -> (Home_message.settled, string) result) ->
  Box_view.slot list ->
  (Box_view.slot list, string) result
(** [drop] carries the group from these slots (all on one box) and settles its
    drop; then the group landed in the same slots of the other box, or, HOME
    refusing it, it is put back and goes again by {!singles}. The slots HOME
    refused, which stayed. *)

val singles :
  game_steps ->
  what:string ->
  Box_view.slot list ->
  (Box_view.slot list, string) result
(** Each slot's Pokémon carried alone ({!game_steps.drop_single}), in order; one
    HOME refuses is put back, logged by slot and stays. The slots HOME refused.
*)
