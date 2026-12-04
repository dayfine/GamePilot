let dir = "src/games/pokemon/swsh/maps"

let load area =
  Result.bind
    (Repo_io.Repo_files.require (Filename.concat dir (area ^ ".json")))
    Pokemon_waypoint.Decode.of_file
