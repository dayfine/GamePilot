(** The fork's boxes, normalized to the whole 1920x1080 frame
    (CommonFramework/ImageTools/ImageBoxes.h), as probe boxes, which the daemon
    takes relative to the game picture: the viewport its [hello] reports
    (Wire.backend's [viewport]). On the native viewport (the picture is the
    frame) a box is the fork's unchanged; on the GBA app's ([nso-gba]) it is
    clipped to the picture. *)

val native : Wire.box -> bool
(** The picture is the whole frame: the daemon's [native] viewport. *)

val clipped : picture:Wire.box -> Wire.box -> Wire.box option
(** The box's part inside the picture, relative to the picture; [None] when no
    part is inside. *)

val whole : picture:Wire.box -> Wire.box -> Wire.box option
(** The box relative to the picture when it lies wholly inside, else [None]: for
    a box whose content a clip would cut away. *)

val around_pixels :
  capture:Wire.box ->
  width:int ->
  height:int ->
  margin:int ->
  x:int ->
  y:int ->
  w:int ->
  h:int ->
  Wire.box
(** Where to look next for something found in a capture: the [w] x [h] pixel
    rectangle at [(x, y)] of a [width] x [height] pixel capture of [capture]
    ([core.gray_pixels@1]), grown by [margin] pixels on every side and kept
    inside [0..1], in [capture]'s coordinates. Locate in a large box, then track
    in a small one: a [core.template_ncc@1] box around a template cut or found
    there, a margin wider than it moves. *)
