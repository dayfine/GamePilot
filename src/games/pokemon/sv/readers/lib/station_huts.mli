(** A research station's white huts by their shape. A hut is a plain box, so its
    walls and doors show as pale flat panels: four straight sides, the left and
    right ones upright, about as wide as tall or narrower. Huts are read where
    two or more such panels stand side by side where the grass ends, with at
    most the width of one wall between two of them. Other things make such a row
    now and then (a pale rock wall, subtitle letters, an alert mark's bubble,
    fence posts), so one reading is no proof. GamePilot's own. *)

type row = {
  box : Switch.Native_box.t;  (** around the panels read *)
  panels : Wire.Upright_quads.quad list;  (** two or more, left to right *)
}
(** Huts in view, in pixels of the 1920x1080 frame: the panels that were read,
    often not every wall. *)

val probe_id : string
(** {!probe}'s id. *)

val probe : picture:Wire.box -> Grass_edge.line -> Wire.probe_spec list
(** The pale four-sided panels near this edge of the grass, looked for far
    enough round it that they are found when the edge has moved in the picture.
*)

val read : Grass_edge.line -> Effects.measurements -> row option
(** The huts in view on this edge ({!probe}'s, or where the camera's turn moved
    it) or on grass seen past a rock the edge stops at; [None] when no two
    panels make a row there, when half or more of what is right above the row is
    grass, or without the probe. *)

val degrees_right : row -> float
(** The direction to the middle of the panels read, in degrees right of the
    picture's middle; negative to its left. Walls that were not read pull it
    aside: under 5 degrees in most test pictures, 13 at worst. *)
