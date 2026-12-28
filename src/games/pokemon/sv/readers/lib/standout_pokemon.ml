type area = {
  id : string;
  search : (Wire.Blob_find.params, string) result;
  pokemon : Wire.Blob_find.blob list -> Overworld_pokemon.sighting list;
  doubtful : Wire.Blob_find.blob list -> Overworld_pokemon.sighting list;
}

let whole_frame =
  Switch.Native_box.of_fractions
    { left = 0.; top = 0.; width = 1.; height = 1. }

let probes area ~picture =
  Switch.Find_probe.probe ~picture ~id:area.id whole_frame area.search

let looked area m = Option.is_some (Effects.probe m area.id)
let blobs area m = Switch.Find_probe.read m area.id

let nearer (a : Overworld_pokemon.sighting) (b : Overworld_pokemon.sighting) =
  compare (b.y +. b.h) (a.y +. a.h)

let sightings area m = List.sort nearer (area.pokemon (blobs area m))
let doubtful area m = area.doubtful (blobs area m)
