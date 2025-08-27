type filesystem_type = XFS | EXT4 | ZFS | BTRFS
type format_options = { force : bool; block_size : int option; label : string option; extra_args : string list }
type mount_options = { mount_point : string; options : string list }

val run_command : string list -> (string, string) result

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

module Make_filesystem (Backend : FILESYSTEM_BACKEND) : FILESYSTEM
