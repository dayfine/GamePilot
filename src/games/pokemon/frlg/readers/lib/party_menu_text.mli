(** Reader: how the party menu's text looks, so a later look can tell whether
    the menu still shows the same party. Each slot's name, its level (or the
    status badge over it) and its HP numbers, as grayscale game pixels; the
    icons, which bounce, and the cursor's border are outside these boxes. It
    compares looks and reads no text. Single layout only. GamePilot's own: the
    boxes follow pokefirered's single layout (slot 1 the big box, slots 2 to 6
    rows 24 pixels apart). *)

type t
(** One look at the menu: the boxes of all six slots. *)

val probes : Wire.probe_spec list
(** 18 [core.gray_pixels@1] probes (each slot's name, level and HP), about 6,100
    game pixels a frame: subscribe them only while the look is taken. Read with
    {!Party_menu.probes}. *)

(** {1 Thresholds} *)

val pixel_tolerance : int
(** 25: a pixel differs when it moved more than this many gray levels against
    its box's median (the plate). The same party on the lab Switch's captures of
    250 runs moved no pixel past 13, and shift_frame.py's nine colour shifts
    (re-encoded) none past 19. *)

val max_differing_pixels : int
(** 0: the most pixels that may differ between two looks of the same party. A
    level's last digit can change as few as 2 pixels of its box; a level-up
    changes the HP numbers too. *)

(** {1 Readers} *)

val read : Effects.measurements -> t option
(** The look, when the party menu shows in the single layout and every box read;
    [None] otherwise. *)

val differing_pixels : t -> t -> int
(** The pixels of the two looks that differ ({!pixel_tolerance}), over all
    boxes. Boxes of another size count whole. *)

val largest_move : t -> t -> int
(** The most any pixel moved between the two looks, in gray levels against its
    box's median: how close a pair came to {!pixel_tolerance}. Boxes of another
    size count 255. *)

val differing_slots : t -> t -> int list
(** The slots (1 to 6) with a box that differs, in order. *)

val same : t -> t -> bool
(** At most {!max_differing_pixels} differ. *)

(** {1 Kept looks} *)

val to_json : t -> Yojson.Safe.t
(** [[{"width", "height", "pixels"}, ...]]: the 18 boxes, slot 1's name first;
    [pixels] base64. *)

val of_json : where:string -> Yojson.Safe.t -> (t, string) result
(** {!to_json}'s inverse; [where] prefixes errors. *)
