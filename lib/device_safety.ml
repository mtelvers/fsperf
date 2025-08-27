type device_info = { path : string; size_bytes : int64; is_mounted : bool; mount_points : string list; filesystem_type : string option; is_block_device : bool }

type safety_error =
  | DeviceNotFound of string
  | NotBlockDevice of string
  | DeviceMounted of string * string list
  | InsufficientPermissions of string
  | DeviceInUse of string

exception UnsafeOperation of safety_error

let run_command_safe cmd =
  try
    let ic = Unix.open_process_in cmd in
    let output = In_channel.input_all ic in
    let status = Unix.close_process_in ic in
    match status with WEXITED 0 -> Ok (String.trim output) | _ -> Error ""
  with _ -> Error ""

let get_device_size device =
  match run_command_safe (Printf.sprintf "blockdev --getsize64 %s" device) with Ok size_str -> ( try Int64.of_string size_str with _ -> 0L) | Error _ -> 0L

let get_filesystem_type device =
  match run_command_safe (Printf.sprintf "blkid -s TYPE -o value %s" device) with Ok fs_type when String.length fs_type > 0 -> Some fs_type | _ -> None

let get_mount_points device =
  match run_command_safe (Printf.sprintf "findmnt -n -o TARGET %s" device) with
  | Ok output when String.length output > 0 -> String.split_on_char '\n' output |> List.filter (fun s -> String.length s > 0)
  | _ -> []

let is_mounted device = get_mount_points device |> List.length > 0

let is_block_device path =
  try
    let stats = Unix.stat path in
    stats.st_kind = S_BLK
  with
  | Unix.Unix_error (ENOENT, _, _) -> false
  | _ -> false

let get_device_info device =
  if not (Sys.file_exists device) then Error (DeviceNotFound device)
  else if not (is_block_device device) then Error (NotBlockDevice device)
  else
    try
      let size_bytes = get_device_size device in
      let mount_points = get_mount_points device in
      let is_mounted = List.length mount_points > 0 in
      let filesystem_type = get_filesystem_type device in

      Ok { path = device; size_bytes; is_mounted; mount_points; filesystem_type; is_block_device = true }
    with
    | Unix.Unix_error (EACCES, _, _) -> Error (InsufficientPermissions device)
    | _ -> Error (DeviceInUse device)

let validate_device_safe device force_unmount =
  match get_device_info device with
  | Error err -> Error err
  | Ok info -> if info.is_mounted && not force_unmount then Error (DeviceMounted (device, info.mount_points)) else Ok ()

let unmount_all device =
  let mount_points = get_mount_points device in
  let rec unmount_points points =
    match points with
    | [] -> Ok ()
    | point :: rest -> (
        match run_command_safe (Printf.sprintf "umount %s" point) with
        | Ok _ -> unmount_points rest
        | Error _ -> Error (Printf.sprintf "Failed to unmount %s" point))
  in
  unmount_points mount_points

let confirm_destructive_operation device info =
  Printf.printf "\n⚠️  DESTRUCTIVE OPERATION WARNING ⚠️\n\n";
  Printf.printf "You are about to format the block device: %s\n" device;
  Printf.printf "Device size: %.2f GB\n" (Int64.to_float info.size_bytes /. (1024.0 *. 1024.0 *. 1024.0));

  (match info.filesystem_type with Some fs -> Printf.printf "Current filesystem: %s\n" fs | None -> Printf.printf "Current filesystem: Unknown/None\n");

  if info.is_mounted then Printf.printf "Mount points: %s\n" (String.concat ", " info.mount_points);

  Printf.printf "\n🚨 THIS WILL PERMANENTLY DESTROY ALL DATA ON THIS DEVICE! 🚨\n\n";
  Printf.printf "Type 'yes' to confirm, anything else to cancel: ";
  flush_all ();

  let response = read_line () in
  String.lowercase_ascii (String.trim response) = "yes"
