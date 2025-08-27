type device_info = { path : string; size_bytes : int64; is_mounted : bool; mount_points : string list; filesystem_type : string option; is_block_device : bool }

type safety_error =
  | DeviceNotFound of string
  | NotBlockDevice of string
  | DeviceMounted of string * string list
  | InsufficientPermissions of string
  | DeviceInUse of string

exception UnsafeOperation of safety_error

val get_device_info : string -> (device_info, safety_error) result
val validate_device_safe : string -> bool -> (unit, safety_error) result
val is_mounted : string -> bool
val get_mount_points : string -> string list
val unmount_all : string -> (unit, string) result
val confirm_destructive_operation : string -> device_info -> bool
