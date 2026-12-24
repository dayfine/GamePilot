let key = "max_rare_candies"
let most = 50

let declared : Run_options.declared =
  {
    key;
    value = Int_range (0, most);
    presence = Optional;
    doc =
      "Rare Candies a Switch calibration may use on a missed catch whose \
       reading matches several RNG states, to tell them apart; the soft reset \
       gives them back, except for a catch kept by keep_plain (default 0: \
       none)";
  }

let read ~where ~options args =
  match Run_options.int options key with
  | Some n when n >= 0 && n <= most -> Ok n
  | _ -> Wild_rng_plan.opt_int ~where ~default:0 ~low:0 ~high:most key args

let of_args ~options args =
  Result.value ~default:0 (read ~where:"" ~options args)
