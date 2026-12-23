let load_asset name =
  let rel = "src/hub/web/" ^ name in
  match Repo_io.Repo_files.locate rel with
  | None -> Error ("hub web asset not found: " ^ rel)
  | Some path -> Ok (In_channel.with_open_bin path In_channel.input_all)

let index_html () = load_asset "index.html"
let style_css () = load_asset "style.css"
let app_js () = load_asset "app.js"
let manual_js () = load_asset "manual.js"
let view_js () = load_asset "view.js"
let sequences_js () = load_asset "sequences.js"
let queues_js () = load_asset "queues.js"
