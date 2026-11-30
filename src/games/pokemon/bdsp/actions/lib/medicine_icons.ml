type t = {
  pngs : (string * string) list;
  mutable uploaded : (string * Effects.template_hash) list;
}

let make pngs = { pngs; uploaded = [] }

let no_template name =
  Error
    (Printf.sprintf
       "BDSP: no icon template for %s, so the Bag cannot be checked for it; \
        nothing used"
       name)

let template t name =
  match List.assoc_opt name t.uploaded with
  | Some hash -> Ok hash
  | None -> (
      match List.assoc_opt name t.pngs with
      | None -> no_template name
      | Some png ->
          let hash = Effects.upload_template png in
          t.uploaded <- (name, hash) :: t.uploaded;
          Ok hash)
