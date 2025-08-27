open Filesystem_backend

module BTRFS_Backend : FILESYSTEM_BACKEND = struct
  let fs_type = BTRFS

  let format_command device options =
    let base_cmd = [ "mkfs.btrfs" ] in
    let force_args = if options.force then [ "-f" ] else [] in
    let block_size_args = match options.block_size with Some size -> [ "-s"; string_of_int size ] | None -> [] in
    let label_args = match options.label with Some label -> [ "-L"; label ] | None -> [] in
    base_cmd @ force_args @ block_size_args @ label_args @ options.extra_args @ [ device ]

  let mount_command device mount_opts =
    let base_cmd = [ "mount"; "-t"; "btrfs" ] in
    let option_args = match mount_opts.options with [] -> [] | opts -> [ "-o"; String.concat "," opts ] in
    base_cmd @ option_args @ [ device; mount_opts.mount_point ]

  let umount_command device = [ "umount"; device ]

  let cleanup_command _device =
    (* BTRFS doesn't need special cleanup beyond unmounting *)
    [ "true" ]
  (* No-op command *)

  let probe_command device = [ "btrfs"; "filesystem"; "show"; device ]
  let supports_snapshots = true

  let create_snapshot source name =
    let cmd = [ "btrfs"; "subvolume"; "snapshot"; source; name ] in
    Filesystem_backend.run_command cmd |> Result.map (fun _ -> ())

  let delete_snapshot name =
    let cmd = [ "btrfs"; "subvolume"; "delete"; name ] in
    Filesystem_backend.run_command cmd |> Result.map (fun _ -> ())

  let list_snapshots () =
    let cmd = [ "btrfs"; "subvolume"; "list"; "/" ] in
    Filesystem_backend.run_command cmd
    |> Result.map (fun output ->
           String.split_on_char '\n' output
           |> List.filter (fun line -> String.length line > 0)
           |> List.map (fun line ->
                  let parts = String.split_on_char ' ' line in
                  List.nth parts (List.length parts - 1)))
end

module BTRFS = Make_filesystem (BTRFS_Backend)
