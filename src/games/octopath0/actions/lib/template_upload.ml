module Template = Octopath0_readers.Screen_template

let ( let* ) = Result.bind

let upload_one t =
  let path = Filename.concat Template.folder (Template.file t) in
  let* png = Repo_io.Repo_files.read_bytes path in
  Ok (t, Effects.upload_template png)

let upload ~cast =
  let add uploaded t =
    let* uploaded = uploaded in
    let* one = upload_one t in
    Ok (one :: uploaded)
  in
  let* hashes = List.fold_left add (Ok []) (Template.all cast) in
  Ok (fun t -> Option.value ~default:"" (List.assoc_opt t hashes))
