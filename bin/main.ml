open Fsperf
open Cmdliner

type filesystem_choice = XFS | EXT4 | ZFS | BTRFS

let filesystem_of_string = function "xfs" -> Some XFS | "ext4" -> Some EXT4 | "zfs" -> Some ZFS | "btrfs" -> Some BTRFS | _ -> None
let string_of_filesystem = function XFS -> "xfs" | EXT4 -> "ext4" | ZFS -> "zfs" | BTRFS -> "btrfs"

let run_benchmark device filesystem num_files num_dirs file_size_min file_size_max dir_depth num_domains force_unmount output_csv =
  Printf.printf "🚀 Starting filesystem performance benchmark\n";
  Printf.printf "Device: %s\n" device;
  Printf.printf "Filesystem: %s\n" (string_of_filesystem filesystem);
  Printf.printf "Files to create: %d\n" num_files;
  Printf.printf "Directories to create: %d\n" num_dirs;
  Printf.printf "Domains: %d\n" num_domains;
  Printf.printf "═══════════════════════════════════════════════════════════\n";

  match Device_safety.validate_device_safe device force_unmount with
  | Error err ->
      (match err with
      | Device_safety.DeviceNotFound d -> Printf.eprintf "❌ Device not found: %s\n" d
      | Device_safety.NotBlockDevice d -> Printf.eprintf "❌ Not a block device: %s\n" d
      | Device_safety.DeviceMounted (d, mps) ->
          Printf.eprintf "❌ Device mounted: %s at %s\n" d (String.concat ", " mps);
          Printf.eprintf "Use --force-unmount to automatically unmount\n"
      | Device_safety.InsufficientPermissions d -> Printf.eprintf "❌ Insufficient permissions: %s\n" d
      | Device_safety.DeviceInUse d -> Printf.eprintf "❌ Device in use: %s\n" d);
      exit 1
  | Ok () -> (
      match Device_safety.get_device_info device with
      | Error _ ->
          Printf.eprintf "❌ Failed to get device information\n";
          exit 1
      | Ok device_info ->
          if device_info.is_mounted then (
            Printf.printf "📤 Unmounting device...\n";
            match Device_safety.unmount_all device with
            | Error msg ->
                Printf.eprintf "❌ Failed to unmount: %s\n" msg;
                exit 1
            | Ok () -> Printf.printf "✅ Device unmounted\n");

          if not (Device_safety.confirm_destructive_operation device device_info) then (
            Printf.printf "🚫 Operation cancelled by user\n";
            exit 0);

          let format_options =
            Filesystem_backend.
              {
                force = true;
                block_size = None;
                label = Some "fsperf_pool";
                (* Consistent pool name for ZFS *)
                extra_args = [];
              }
          in

          let mount_options = Filesystem_backend.{ mount_point = "/mnt/fsperf_test"; options = [] } in

          Printf.printf "🔄 Formatting device with %s...\n" (string_of_filesystem filesystem);

          let format_result =
            match filesystem with
            | XFS -> Xfs_backend.XFS.format device format_options
            | EXT4 -> Ext4_backend.EXT4.format device format_options
            | ZFS -> Zfs_backend.ZFS.format device format_options
            | BTRFS -> Btrfs_backend.BTRFS.format device format_options
          in

          (match format_result with
          | Error msg ->
              Printf.eprintf "❌ Format failed: %s\n" msg;
              exit 1
          | Ok () -> Printf.printf "✅ Format completed\n");

          (try Unix.mkdir mount_options.mount_point 0o755 with Unix.Unix_error (EEXIST, _, _) -> ());

          Printf.printf "📂 Mounting filesystem...\n";
          let mount_result =
            match filesystem with
            | XFS -> Xfs_backend.XFS.mount device mount_options
            | EXT4 -> Ext4_backend.EXT4.mount device mount_options
            | ZFS -> Zfs_backend.ZFS.mount device mount_options
            | BTRFS -> Btrfs_backend.BTRFS.mount device mount_options
          in
          (match mount_result with
          | Error msg ->
              Printf.eprintf "❌ Mount failed: %s\n" msg;
              exit 1
          | Ok () -> Printf.printf "✅ Filesystem mounted at %s\n" mount_options.mount_point);

          let workload_config = Test_engine.{ num_files; num_dirs; file_size_range = (file_size_min, file_size_max); dir_depth; num_domains } in

          let workloads =
            [
              Test_engine.RandomFiles workload_config;
              Test_engine.DeepDirectories workload_config;
              Test_engine.ManySmallFiles { workload_config with file_size_range = (1024, 4096) };
              Test_engine.LargeFiles { workload_config with file_size_range = (1024 * 1024, 10 * 1024 * 1024) };
            ]
          in

          Printf.printf "🧪 Running benchmark workloads...\n";
          let results = Test_engine.benchmark_filesystem mount_options.mount_point workloads in

          let benchmark_run =
            Results.
              {
                filesystem = Filesystem_backend.(match filesystem with XFS -> XFS | EXT4 -> EXT4 | ZFS -> ZFS | BTRFS -> BTRFS);
                device;
                timestamp = Unix.gettimeofday ();
                workloads = results;
              }
          in

          Results.print_benchmark_run benchmark_run;

          (match output_csv with Some filename -> Results.save_results_csv filename [ benchmark_run ] | None -> ());

          Printf.printf "📤 Unmounting filesystem...\n";
          let umount_result =
            match filesystem with
            | XFS -> Xfs_backend.XFS.umount mount_options.mount_point
            | EXT4 -> Ext4_backend.EXT4.umount mount_options.mount_point
            | ZFS -> Zfs_backend.ZFS.umount mount_options.mount_point
            | BTRFS -> Btrfs_backend.BTRFS.umount mount_options.mount_point
          in
          (match umount_result with Error msg -> Printf.eprintf "⚠️  Unmount failed: %s\n" msg | Ok () -> Printf.printf "✅ Filesystem unmounted\n");

          (* Cleanup filesystem-specific resources (e.g., ZFS pools) *)
          Printf.printf "🧹 Cleaning up filesystem resources...\n";
          let cleanup_result =
            match filesystem with
            | XFS -> Xfs_backend.XFS.cleanup device
            | EXT4 -> Ext4_backend.EXT4.cleanup device
            | ZFS -> Zfs_backend.ZFS.cleanup device
            | BTRFS -> Btrfs_backend.BTRFS.cleanup device
          in
          (match cleanup_result with Error msg -> Printf.eprintf "⚠️  Cleanup warning: %s\n" msg | Ok () -> Printf.printf "✅ Cleanup completed\n");

          (* Cleanup mount directory *)
          (try Unix.rmdir mount_options.mount_point
           with Unix.Unix_error _ -> Printf.printf "⚠️  Could not remove mount directory %s\n" mount_options.mount_point);

          Printf.printf "🎉 Benchmark completed successfully!\n")

let device_arg =
  let doc = "Block device to benchmark (e.g., /dev/sdc)" in
  Arg.(required & pos 0 (some string) None & info [] ~docv:"DEVICE" ~doc)

let filesystem_arg =
  let doc = "Filesystem type to test" in
  let filesystem_conv =
    let parse s =
      match filesystem_of_string (String.lowercase_ascii s) with
      | Some fs -> Ok fs
      | None -> Error (`Msg "Invalid filesystem. Supported: xfs, ext4, zfs, btrfs")
    in
    let print fmt fs = Format.fprintf fmt "%s" (string_of_filesystem fs) in
    Arg.conv (parse, print)
  in
  Arg.(required & pos 1 (some filesystem_conv) None & info [] ~docv:"FILESYSTEM" ~doc)

let num_files_arg =
  let doc = "Number of files to create per workload" in
  Arg.(value & opt int 10000 & info [ "files" ] ~docv:"NUM" ~doc)

let num_dirs_arg =
  let doc = "Number of directories to create per workload" in
  Arg.(value & opt int 1000 & info [ "dirs" ] ~docv:"NUM" ~doc)

let file_size_min_arg =
  let doc = "Minimum file size in bytes" in
  Arg.(value & opt int 1024 & info [ "min-size" ] ~docv:"BYTES" ~doc)

let file_size_max_arg =
  let doc = "Maximum file size in bytes" in
  Arg.(value & opt int (64 * 1024) & info [ "max-size" ] ~docv:"BYTES" ~doc)

let dir_depth_arg =
  let doc = "Maximum directory depth" in
  Arg.(value & opt int 5 & info [ "depth" ] ~docv:"NUM" ~doc)

let num_domains_arg =
  let doc = "Number of OCaml domains (threads)" in
  Arg.(value & opt int 4 & info [ "domains" ] ~docv:"NUM" ~doc)

let force_unmount_arg =
  let doc = "Automatically unmount mounted devices" in
  Arg.(value & flag & info [ "force-unmount" ] ~doc)

let output_csv_arg =
  let doc = "Save results to CSV file" in
  Arg.(value & opt (some string) None & info [ "output" ] ~docv:"FILE.csv" ~doc)

let fsperf_cmd =
  let doc = "Multithreaded filesystem performance testing tool" in
  let info = Cmd.info "fsperf" ~doc ~version:"1.0.0" in
  Cmd.v info
    Term.(
      const run_benchmark $ device_arg $ filesystem_arg $ num_files_arg $ num_dirs_arg $ file_size_min_arg $ file_size_max_arg $ dir_depth_arg $ num_domains_arg
      $ force_unmount_arg $ output_csv_arg)

let () = exit (Cmd.eval fsperf_cmd)
