let resolve ~ids ~find species =
  Option.to_result (find species)
    ~none:
      (Printf.sprintf "target %s is not one of %s" species
         (String.concat ", " ids))

let ( let* ) = Result.bind

let arg ~ids ~find ~options ~where args =
  let* key = Json_field.string_opt ~where "species_option" args in
  let* species = Json_field.string ~where "species" args in
  match key with
  | None -> Ok (species, None)
  | Some key -> (
      let species =
        Option.value ~default:species (Run_options.find options key)
      in
      match resolve ~ids ~find species with
      | Ok t -> Ok (species, Some t)
      | Error e -> Json_field.error "%s%s" where e)
