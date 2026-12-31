(* Frlg_rng.Egg_held_commit: the held frame 02-egg-held saved, per console, in
   a file under a temporary directory: written, read back, other consoles
   kept, a missing file or console is none, and the file sits beside the
   calibration file. *)

open Frlg_rng
module E = Egg_held_commit

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let check label ok = if not ok then fail label

let pichu : E.t =
  {
    species = "pichu";
    seed = 0x2EC0;
    advance = 599;
    verified = true;
    aim = Single;
  }

let squirtle : E.t =
  {
    species = "squirtle";
    seed = 0xA91A;
    advance = 594;
    verified = false;
    aim = Pair;
  }

let path =
  let dir = Filename.temp_file "egg_held_commit" "" in
  Sys.remove dir;
  Filename.concat (Filename.concat dir "nested") E.file

let () =
  check "no file: none" (E.load ~path ~console_id:"B" = Ok None);
  check "recorded" (E.record ~path ~console_id:"B" pichu = Ok ());
  check "read back" (E.load ~path ~console_id:"B" = Ok (Some pichu));
  check "another console: none" (E.load ~path ~console_id:"A" = Ok None);
  check "A recorded" (E.record ~path ~console_id:"A" squirtle = Ok ());
  check "B kept" (E.load ~path ~console_id:"B" = Ok (Some pichu));
  check "B replaced"
    (E.record ~path ~console_id:"B" { pichu with advance = 602 } = Ok ());
  check "B's new frame"
    (E.load ~path ~console_id:"B" = Ok (Some { pichu with advance = 602 }));
  check "A still kept" (E.load ~path ~console_id:"A" = Ok (Some squirtle));
  check "json round trip" (E.of_json (E.to_json squirtle) = Ok squirtle);
  check "beside the calibration file"
    (E.path_beside (Some "/x/frlg/switch_rng_calibration.json")
    = Filename.concat "/x/frlg" "egg_held_commit.json");
  check "a file from before the aim was kept is a single's"
    (E.of_json
       (Yojson.Safe.from_string
          {|{"species": "pichu", "held_seed": "2EC0", "held_advance": 599,
             "verified": true}|})
    = Ok pichu);
  check "an unknown aim does not read"
    (Result.is_error
       (E.of_json
          (Yojson.Safe.from_string
             {|{"species": "pichu", "held_seed": "2EC0", "held_advance": 599,
                "aim": "triple"}|})));
  check "describe a pair's"
    (E.describe squirtle
   = "squirtle held A91A advance 594 (unverified, for a pair)");
  check "describe" (E.describe pichu = "pichu held 2EC0 advance 599 (verified)");
  print_endline "egg_held_commit: ok"
