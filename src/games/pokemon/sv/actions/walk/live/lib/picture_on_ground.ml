let alert ~place pokemon mark : Sv_avoid.Things_seen.alert =
  {
    bearing_deg = Sv_walk.Alert_escape.bearing mark;
    under = Option.map place (Marked_pokemon.under mark pokemon);
  }

let sides (g : Sv_readers.Walkable_ground.reading) : Sv_avoid.Free_way.look =
  { left_blocked = g.left_hazard; right_blocked = g.right_hazard }

(* A "?" with no Pokémon read under it is believed the first time it is read:
   many show in one look alone. *)
let things ~tilt ?(pokemon = []) ?(marks = []) ?(doubtful = []) ?(curious = [])
    ?walkable_ground () : Sv_avoid.Things_seen.t =
  let place = Tilted_camera.ground_position ~tilt in
  {
    pokemon = List.map place pokemon;
    certain =
      List.filter_map (Marked_pokemon.under_curious ~tilt pokemon) curious;
    doubtful = List.map place doubtful;
    alert = List.nth_opt marks 0 |> Option.map (alert ~place pokemon);
    sides = Option.map sides walkable_ground;
  }
