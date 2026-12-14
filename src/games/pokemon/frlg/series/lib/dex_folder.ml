let default_dir () =
  Filename.concat
    (Repo_io.Repo_files.data_dir Census_cache.config_env "frlg")
    "dex"

let of_census_dir = Option.map (fun d -> Filename.concat d "dex")

let path ?dir save ~suffix =
  let dir = Option.value dir ~default:(default_dir ()) in
  Filename.concat dir (Census_cache.key save ^ suffix)
