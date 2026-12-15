type t =
  | Disconnected of string
  | Stop_requested of string
  | Rpc_error of Wire.error
  | Protocol_error of string
  | Connect_failed of Unix.error * string
  | Divergence of string

let catch f =
  match f () with
  | v -> Ok v
  | exception Effects.Disconnected why -> Error (Disconnected why)
  | exception Effects.Stop_requested reason -> Error (Stop_requested reason)
  | exception Effects.Rpc_error e -> Error (Rpc_error e)
  | exception Session.Protocol_error e -> Error (Protocol_error e)
  | exception Unix.Unix_error (e, fn, _) -> Error (Connect_failed (e, fn))
  | exception Replay.Divergence e -> Error (Divergence e)

let describe = function
  | Disconnected why -> "disconnected: " ^ why
  | Stop_requested reason -> "stopped: " ^ reason
  | Rpc_error e -> Wire.Lease.describe_error e
  | Protocol_error e -> "protocol error: " ^ e
  | Connect_failed (e, _) -> "no daemon: " ^ Unix.error_message e
  | Divergence e -> "diverged: " ^ e
