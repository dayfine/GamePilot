(** Where {!Eye_template_cut} tries a template: for each size, the few windows
    with the largest mean change over the blink frames less the mean change over
    open frames, each frame's change lined up on the frame the template is cut
    from (the player sways), each window centred on the change it holds and kept
    [reach] pixels clear of the capture's edges (where his other eye may sit,
    cut off). Moved unchanged out of {!Eye_template_cut}. Not a port (issue
    #423). *)

val candidates :
  Eye_change_maps.t ->
  Eye_blink_frames.found ->
  source:int ->
  noise:int list ->
  reach:int ->
  (int * int) list ->
  (int * int * int * int) list
(** The windows [(x, y, w, h)], the most change first, of each of the sizes
    [(w, h)]: blinks from [found], open frames [noise], lined up on frame
    [source]. *)
