let prefix = "/api/consoles/"
let suffix = "/stop"

let console_of_path path =
  let path, force =
    match String.index_opt path '?' with
    | None -> (path, false)
    | Some i ->
        ( String.sub path 0 i,
          String.sub path (i + 1) (String.length path - i - 1) = "force=1" )
  in
  let n = String.length path
  and pl = String.length prefix
  and sl = String.length suffix in
  if
    n > pl + sl
    && String.starts_with ~prefix path
    && String.ends_with ~suffix path
  then
    let id = String.sub path pl (n - pl - sl) in
    if String.contains id '/' then None else Some (id, force)
  else None
