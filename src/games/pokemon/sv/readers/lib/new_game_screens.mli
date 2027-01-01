(** Reader: SV's new-game screens after the language list (1080p):

    - the look picker, "Choose a look for yourself.": eight circles of radius
      110 centred at x 480, 800, 1120 and 1440 and y 390 and 670 (looks 1 to 4
      along the top row, 5 to 8 the bottom), light grey inside (a 8x10 patch 90
      to 98 left and 35 to 45 below each centre, clear of every face). The
      highlighted look has a yellow ring just outside its circle, read 112 to
      118 left of its centre (y -15 to 15); the others show dark blue there. As
      the picker opens none is highlighted; the first tilt of the left stick
      lights one, and each tilt after it moves one look (left, right, up, down:
      a diagonal does nothing);
    - "Are you ready to start the game with these settings?": its red warning
      line (x 55 to 900, y 125 to 170, 11% red; no other new-game screen has red
      there) and three rows, Ready!, Change hairstyle and Change look, 80 apart
      from y 230, the highlighted one yellow (a strip x 470 to 540, 15 to 65
      into the row). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The look picker's and the ready screen's probes. *)

val looks : int
(** The picker's look count (8): its two rows of four. *)

val look_picker_shown : Effects.measurements -> bool
(** Every circle's inside reads light grey, and no circle's ring does: a white
    screen is not the picker. *)

val highlighted_look : Effects.measurements -> int option
(** On the look picker, the look (1 to 8) whose ring is yellow, the others' dark
    blue; [None] while none is lit and on any other screen. *)

val ready_row : Effects.measurements -> int option
(** On the ready screen, the highlighted row: 0 Ready!, 1 Change hairstyle, 2
    Change look; [None] on any other screen. *)
