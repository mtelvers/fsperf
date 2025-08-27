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

let random_string len =
  let chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789" in
  let chars_len = String.length chars in
  String.init len (fun _ -> chars.[Random.int chars_len])

let random_bytes min_size max_size =
  let size = min_size + Random.int (max_size - min_size + 1) in
  Bytes.create size

let create_file path size =
  let oc = open_out_bin path in
  let data = random_bytes size size in
  output_bytes oc data;
  close_out oc

let create_directory path = Unix.mkdir path 0o755

let rec create_path_components base_path components =
  match components with
  | [] -> ()
  | dir :: rest ->
      let path = Filename.concat base_path dir in
      (try create_directory path with Unix.Unix_error (EEXIST, _, _) -> ());
      create_path_components path rest

let domain_worker base_path config domain_id =
  Random.init (domain_id + int_of_float (Unix.gettimeofday ()));
  let files_per_domain = config.num_files / config.num_domains in
  let dirs_per_domain = config.num_dirs / config.num_domains in
  let min_size, max_size = config.file_size_range in

  let domain_dir = Printf.sprintf "domain_%d" domain_id in
  let domain_path = Filename.concat base_path domain_dir in

  (try create_directory domain_path with Unix.Unix_error (EEXIST, _, _) -> ());

  (* Create directories using tail-recursive function *)
  let rec create_dirs n acc =
    if n <= 0 then acc
    else
      let dir_components = List.init config.dir_depth (fun _ -> random_string 8) in
      create_path_components domain_path dir_components;
      create_dirs (n - 1) (acc + 1)
  in
  let dirs_created = create_dirs dirs_per_domain 0 in

  (* Create files using tail-recursive function *)
  let rec create_files n acc =
    if n <= 0 then acc
    else
      let depth = Random.int config.dir_depth in
      let path_components = List.init depth (fun _ -> random_string 8) in
      let dir_path = List.fold_left Filename.concat domain_path path_components in

      (try create_path_components domain_path path_components with _ -> ());

      let filename = random_string 12 ^ ".dat" in
      let file_path = Filename.concat dir_path filename in
      let file_size = min_size + Random.int (max_size - min_size + 1) in

      create_file file_path file_size;
      create_files (n - 1) (acc + 1)
  in
  let files_created = create_files files_per_domain 0 in

  (files_created, dirs_created)

let run_workload_impl base_path config =
  let start_time = Mtime_clock.now () in

  let test_dir = Filename.concat base_path "fsperf_test" in
  (try Unix.rmdir test_dir with _ -> ());
  (try create_directory test_dir with Unix.Unix_error (EEXIST, _, _) -> ());

  let domains = Array.init config.num_domains (fun domain_id -> Domain.spawn (fun () -> domain_worker test_dir config domain_id)) in

  let results = Array.map Domain.join domains in
  let end_time = Mtime_clock.now () in

  let total_files = Array.fold_left (fun acc (files, _) -> acc + files) 0 results in
  let total_dirs = Array.fold_left (fun acc (_, dirs) -> acc + dirs) 0 results in
  let total_time = Mtime.Span.to_float_ns (Mtime.span start_time end_time) /. 1e9 in

  (* Cleanup test directory after completion *)
  let rec remove_directory_recursive dir =
    try
      let entries = Sys.readdir dir in
      Array.iter
        (fun entry ->
          let path = Filename.concat dir entry in
          if Sys.is_directory path then remove_directory_recursive path else Sys.remove path)
        entries;
      Unix.rmdir dir
    with _ -> ()
  in
  remove_directory_recursive test_dir;

  {
    total_time;
    files_created = total_files;
    dirs_created = total_dirs;
    files_per_second = float_of_int total_files /. total_time;
    dirs_per_second = float_of_int total_dirs /. total_time;
    total_ops_per_second = float_of_int (total_files + total_dirs) /. total_time;
  }

let run_workload base_path workload =
  match workload with RandomFiles config | DeepDirectories config | ManySmallFiles config | LargeFiles config -> run_workload_impl base_path config

let benchmark_filesystem base_path workloads =
  List.map
    (fun workload ->
      let result = run_workload base_path workload in
      (workload, result))
    workloads
