(** The minimap's rotation (the N's angle, as {!Radar_north.read} gives it),
    found by matching the minimap against the map at each angle near where the
    player is believed to be: for when the N itself is hidden. *)

val read :
  Minimap_position.reference ->
  around:Minimap_position.point ->
  Effects.measurements ->
  float option
(** [read reference ~around m]: the N's angle in radians, [0, 2 pi), whose
    masked match ({!Minimap_position.read_masked_match}) within 32 px of
    [around] is best, tried every 10 degrees and then every degree within 5 of
    the best. [None] unless the best scores 0.35 or more and beats every angle
    over 30 degrees from it by 0.05. *)
