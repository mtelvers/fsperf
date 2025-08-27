open Filesystem_backend

module EXT4_Backend : FILESYSTEM_BACKEND = struct
  let fs_type = EXT4

  let format_command device options =
    let base_cmd = [ "mkfs.ext4" ] in
    let force_args = if options.force then [ "-F" ] else [] in
    let block_size_args = match options.block_size with Some size -> [ "-b"; string_of_int size ] | None -> [] in
    let label_args = match options.label with Some label -> [ "-L"; label ] | None -> [] in
    base_cmd @ force_args @ block_size_args @ label_args @ options.extra_args @ [ device ]

  let mount_command device mount_opts =
    let base_cmd = [ "mount"; "-t"; "ext4" ] in
    let option_args = match mount_opts.options with [] -> [] | opts -> [ "-o"; String.concat "," opts ] in
    base_cmd @ option_args @ [ device; mount_opts.mount_point ]

  let umount_command device = [ "umount"; device ]

  let cleanup_command _device =
    (* EXT4 doesn't need special cleanup *)
    [ "true" ]
  (* No-op command *)

  let probe_command device = [ "tune2fs"; "-l"; device ]
  let supports_snapshots = false
  let create_snapshot _source _name = Error "EXT4 does not support built-in snapshots"
  let delete_snapshot _name = Error "EXT4 does not support built-in snapshots"
  let list_snapshots () = Error "EXT4 does not support built-in snapshots"
end

module EXT4 = Make_filesystem (EXT4_Backend)
