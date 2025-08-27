type filesystem_type = XFS | EXT4 | ZFS | BTRFS
type format_options = { force : bool; block_size : int option; label : string option; extra_args : string list }
type mount_options = { mount_point : string; options : string list }

module type FILESYSTEM_BACKEND = sig
  val fs_type : filesystem_type
  val format_command : string -> format_options -> string list
  val mount_command : string -> mount_options -> string list
  val umount_command : string -> string list
  val cleanup_command : string -> string list
  val probe_command : string -> string list
  val supports_snapshots : bool
  val create_snapshot : string -> string -> (unit, string) result
  val delete_snapshot : string -> (unit, string) result
  val list_snapshots : unit -> (string list, string) result
end

module type FILESYSTEM = sig
  include FILESYSTEM_BACKEND

  val format : string -> format_options -> (unit, string) result
  val mount : string -> mount_options -> (unit, string) result
  val umount : string -> (unit, string) result
  val cleanup : string -> (unit, string) result
  val is_formatted : string -> (bool, string) result
end

let run_command cmd =
  let ic = Unix.open_process_in (String.concat " " cmd) in
  let output = In_channel.input_all ic in
  match Unix.close_process_in ic with
  | WEXITED 0 -> Ok output
  | WEXITED n -> Error (Printf.sprintf "Command failed with exit code %d: %s" n (String.concat " " cmd))
  | WSIGNALED n -> Error (Printf.sprintf "Command killed by signal %d: %s" n (String.concat " " cmd))
  | WSTOPPED n -> Error (Printf.sprintf "Command stopped by signal %d: %s" n (String.concat " " cmd))

module Make_filesystem (Backend : FILESYSTEM_BACKEND) : FILESYSTEM = struct
  include Backend

  let format device options =
    let cmd = format_command device options in
    run_command cmd |> Result.map (fun _ -> ())

  let mount device mount_opts =
    let cmd = mount_command device mount_opts in
    run_command cmd |> Result.map (fun _ -> ())

  let umount device =
    let cmd = umount_command device in
    run_command cmd |> Result.map (fun _ -> ())

  let cleanup device =
    let cmd = cleanup_command device in
    run_command cmd |> Result.map (fun _ -> ())

  let is_formatted device =
    let cmd = probe_command device in
    run_command cmd |> Result.map (fun output -> String.length (String.trim output) > 0) |> Result.value ~default:false |> Result.ok
end
