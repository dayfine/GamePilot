open Grid_maps
open Grid_geometry

let in_box (box : Map_features.tile_box) (pos : Tile_pos.t) =
  pos.x >= box.top_left.x
  && pos.x <= box.bottom_right.x
  && pos.y >= box.top_left.y
  && pos.y <= box.bottom_right.y

let wander_at ~hidden (map : Map_data.t) pos =
  List.exists
    (fun (o : Map_features.map_object) ->
      (not (hidden o))
      && match o.wander with Some box -> in_box box pos | None -> false)
    map.objects

(* Whether a trainer standing still and looking one way sees [pos]: one of the
   [sight] tiles ahead of them, up to a wall. *)
let in_line_of (map : Map_data.t) pos (o : Map_features.map_object) =
  match (o.trainer, o.wander) with
  | Some { sight; looks = [ look ] }, None ->
      let rec sees tile n =
        n > 0
        &&
        let seen = Tile_pos.next tile look in
        match Grid.find map.tiles seen with
        | Some (Wall | Outside) | None -> false
        | Some _ -> Tile_pos.equal seen pos || sees seen (n - 1)
      in
      sees o.object_pos sight
  | _ -> false

let in_trainer_line ~hidden (map : Map_data.t) pos =
  List.exists (fun o -> (not (hidden o)) && in_line_of map pos o) map.objects
