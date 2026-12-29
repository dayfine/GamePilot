module type Reader = Landmark_reader.S

type landmark =
  | Landmark : {
      name : string;
      reader : (module Reader with type t = 'seen);
      seen : 'seen;
      told_ms : float;  (** of the last sight given as news *)
    }
      -> landmark

type t = landmark list

let start readers landmarks =
  let landmark ({ name; read_by; _ } : Sv_rules.Route_legs.landmark) =
    let finds (module Reader : Reader) = read_by = Reader.read_by in
    let begun (module Reader : Reader) =
      Landmark
        {
          name;
          reader = (module Reader);
          seen = Reader.none;
          told_ms = Float.neg_infinity;
        }
    in
    Option.map begun (List.find_opt finds readers)
  in
  List.filter_map landmark landmarks

let begins t =
  let begins (Landmark ({ reader = (module Reader); seen; _ } as l)) =
    Landmark { l with seen = Reader.begins seen }
  in
  List.map begins t

let is_named named (Landmark { name; _ }) = List.mem name named

let probes t ~named ~picture =
  let probes (Landmark { reader = (module Reader); seen; _ }) =
    Reader.probes seen ~picture
  in
  List.filter (is_named named) t |> List.concat_map probes

let look t ~named ~camera m =
  let look (Landmark ({ reader = (module Reader); seen; _ } as l)) =
    Landmark { l with seen = Reader.look seen ~camera m }
  in
  List.map (fun l -> if is_named named l then look l else l) t

let news t =
  let tell (Landmark ({ reader = (module Reader); seen; told_ms; name } as l)) =
    match Reader.last seen with
    | Some sight when sight.at_ms > told_ms ->
        (Some (name, sight), Landmark { l with told_ms = sight.at_ms })
    | Some _ | None -> (None, Landmark l)
  in
  let told, t = List.split (List.map tell t) in
  (List.filter_map Fun.id told, t)
