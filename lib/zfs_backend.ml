open Filesystem_backend

module ZFS_Backend : FILESYSTEM_BACKEND = struct
  let fs_type = ZFS

  (* Helper function to extract pool name from device or label *)
  let get_pool_name _device label_opt =
    match label_opt with
    | Some name ->
        (* Sanitize pool name - remove leading slashes and replace invalid chars *)
        let cleaned = String.map (function '/' | '-' -> '_' | c -> c) name in
        if String.starts_with ~prefix:"_" cleaned then "pool" ^ cleaned else cleaned
    | None -> "fsperf_pool"

  let format_command device options =
    let pool_name = get_pool_name device options.label in
    let base_cmd = [ "zpool"; "create" ] in
    let force_args = if options.force then [ "-f" ] else [] in
    let block_size_args =
      match options.block_size with Some size -> [ "-o"; Printf.sprintf "ashift=%d" (int_of_float (log (float_of_int size) /. log 2.0)) ] | None -> []
    in
    base_cmd @ force_args @ block_size_args @ options.extra_args @ [ pool_name; device ]

  let mount_command _device mount_opts =
    (* For ZFS, we need to use the pool name and create a filesystem, then set mountpoint *)
    let pool_name = "fsperf_pool" in
    (* ZFS mount is a bit complex - we'll use zfs mount after setting mountpoint *)
    [ "zfs"; "set"; "mountpoint=" ^ mount_opts.mount_point; pool_name ]

  let umount_command _device =
    (* For ZFS umount, we use the pool name *)
    let pool_name = "fsperf_pool" in
    [ "zfs"; "umount"; pool_name ]

  let cleanup_command _device =
    (* For ZFS, we need to destroy the pool *)
    let pool_name = "fsperf_pool" in
    [ "zpool"; "destroy"; pool_name ]

  let probe_command _device =
    (* Check if device is part of any ZFS pool *)
    [ "zpool"; "list"; "-v" ]

  let supports_snapshots = true

  let create_snapshot source name =
    let cmd = [ "zfs"; "snapshot"; source ^ "@" ^ name ] in
    Filesystem_backend.run_command cmd |> Result.map (fun _ -> ())

  let delete_snapshot name =
    let cmd = [ "zfs"; "destroy"; name ] in
    Filesystem_backend.run_command cmd |> Result.map (fun _ -> ())

  let list_snapshots () =
    let cmd = [ "zfs"; "list"; "-t"; "snapshot"; "-o"; "name"; "-H" ] in
    Filesystem_backend.run_command cmd |> Result.map (fun output -> String.split_on_char '\n' output |> List.filter (fun line -> String.length line > 0))
end

module ZFS = Make_filesystem (ZFS_Backend)
