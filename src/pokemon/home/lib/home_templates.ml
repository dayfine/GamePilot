let home_assets = "src/pokemon/home/assets/"
let digit_path d = Printf.sprintf "%sbox-digit-%d.png" home_assets d
let ( let* ) = Result.bind
let digit_count = 10

let digits () =
  List.filter_map
    (fun d ->
      Option.map
        (fun png -> (d, png))
        (Result.to_option (Repo_io.Repo_files.read_bytes (digit_path d))))
    (List.init digit_count Fun.id)

let load ~game_icon_path : (Home_bank.templates, string) result =
  let* home_art =
    Repo_io.Repo_files.read_bytes (home_assets ^ "switch-home-tile.png")
  in
  let* home_title =
    Repo_io.Repo_files.read_bytes
      (home_assets ^ "switch-home-title-pokemon-home.png")
  in
  let* slash =
    Repo_io.Repo_files.read_bytes (home_assets ^ "box-counter-slash-300.png")
  in
  let* no_entry_mark =
    Repo_io.Repo_files.read_bytes (home_assets ^ "box-no-entry-mark.png")
  in
  let* no_entry_shield =
    Repo_io.Repo_files.read_bytes (home_assets ^ "box-no-entry-shield.png")
  in
  let* refusal_text =
    Repo_io.Repo_files.read_bytes (home_assets ^ "message-cannot.png")
  in
  let* game_icon = Repo_io.Repo_files.read_bytes game_icon_path in
  Ok
    Home_bank.
      {
        home_art;
        home_title;
        game_icon;
        slash;
        digits = digits ();
        no_entry_mark;
        no_entry_shield;
        refusal_text;
      }
