(** From the picture to the ground: what the readers of wild Pokémon, their
    marks and the walkable ground read in one picture, as
    {!Sv_avoid.Things_seen} from the player. GamePilot's own. *)

val things :
  ?downhill:bool ->
  tilt:float ->
  ?pokemon:Sv_readers.Overworld_pokemon.sighting list ->
  ?marks:Sv_readers.Alert_mark.mark list ->
  ?doubtful:Sv_readers.Overworld_pokemon.sighting list ->
  ?curious:Sv_readers.Curious_mark.mark list ->
  ?walkable_ground:Sv_readers.Walkable_ground.reading ->
  unit ->
  Sv_avoid.Things_seen.t
(** On the ground of {!Tilted_camera.ground_position}. The first of the [marks]
    ("!") is the alert; each [curious] ("?") with no Pokémon read under it shows
    one for certain. A list left out is empty; without the [walkable_ground] the
    sides are not told. *)

val ground :
  Sv_readers.Walkable_ground.reading -> Sv_avoid.Ground_centering.reading
(** How free the ground ahead and to each side is, as centring takes it. *)
