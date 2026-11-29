(* The battle action menu cursor on the frames that misled the catcher on
   console A (2026-11-29, a shiny Latios in Ramanas Park, a cloudy white sky
   behind the menu): fixtures/latios_cloud_sky.wire.jsonl, frames 389 to 405
   of that run's wire log, each cut to the menu's probes. The cursor was on
   Fight throughout, but the white counted by the old cursor probes (the
   [core.color_count@1] results under the same ids) lit row 1's corners, so
   the reader said Pokémon from frame 398 and the catcher pressed Up onto Run.
   Frames are folded as the session holds them: a probe the daemon did not
   resend keeps its last result. On every frame the reader must say Fight or
   nothing, never another row. *)

open Bdsp_readers

let wire_log = "latios_cloud_sky.wire.jsonl"

let frame_of_line line =
  let msg = Yojson.Safe.from_string line |> Yojson.Safe.Util.member "msg" in
  match Wire.message_of_json msg with
  | Ok (Notification (Frame { frame; _ })) -> frame
  | Ok _ -> failwith ("not a frame: " ^ line)
  | Error e -> failwith (wire_log ^ ": " ^ e)

let read_lines path =
  In_channel.with_open_text path In_channel.input_all
  |> String.split_on_char '\n'
  |> List.filter (fun line -> String.trim line <> "")

(* The frame as the session holds it: [prev]'s results, with [next]'s. *)
let held (prev : Wire.frame) (next : Wire.frame) : Wire.frame =
  let kept =
    List.filter (fun (id, _) -> not (List.mem_assoc id next.probes)) prev.probes
  in
  { next with probes = kept @ next.probes }

let held_frames frames =
  match frames with
  | [] -> []
  | first :: rest ->
      List.rev
        (List.fold_left
           (fun acc next -> held (List.hd acc) next :: acc)
           [ first ] rest)

let check (frame : Wire.frame) =
  let name = Printf.sprintf "frame %d (t_ms %.1f)" frame.seq frame.t_ms in
  Table_test.report name
    (match Battle_hud.action_menu_row frame with
    | None | Some 0 -> Ok ()
    | Some row ->
        Error (Printf.sprintf "read row %d, the cursor is on Fight" row))

let () =
  let frames = held_frames (List.map frame_of_line (read_lines wire_log)) in
  if frames = [] then failwith (wire_log ^ ": no frames");
  List.iter check frames;
  Table_test.finish ()
