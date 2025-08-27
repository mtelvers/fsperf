type workload_config = { num_files : int; num_dirs : int; file_size_range : int * int; dir_depth : int; num_domains : int }

type test_result = {
  total_time : float;
  files_created : int;
  dirs_created : int;
  files_per_second : float;
  dirs_per_second : float;
  total_ops_per_second : float;
}

type workload_type = RandomFiles of workload_config | DeepDirectories of workload_config | ManySmallFiles of workload_config | LargeFiles of workload_config

val run_workload : string -> workload_type -> test_result
val benchmark_filesystem : string -> workload_type list -> (workload_type * test_result) list
