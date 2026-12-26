let width m =
  Pack_pieces.find (Standout_pokemon.blobs m)
  |> Option.map (fun (pack : Pack_pieces.across_and_top) -> pack.across)
