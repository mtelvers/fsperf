open Test_engine
open Filesystem_backend

type benchmark_run = { filesystem : filesystem_type; device : string; timestamp : float; workloads : (workload_type * test_result) list }

type comparison_result = {
  workload_name : string;
  results : (filesystem_type * test_result) list;
  best_performer : filesystem_type;
  performance_ratios : (filesystem_type * float) list;
}

let filesystem_name = function XFS -> "XFS" | EXT4 -> "EXT4" | ZFS -> "ZFS" | BTRFS -> "BTRFS"

let workload_name = function
  | RandomFiles _ -> "Random Files"
  | DeepDirectories _ -> "Deep Directories"
  | ManySmallFiles _ -> "Many Small Files"
  | LargeFiles _ -> "Large Files"

let print_test_result workload result =
  Printf.printf "\n=== %s Results ===\n" (workload_name workload);
  Printf.printf "Total time: %.2f seconds\n" result.total_time;
  Printf.printf "Files created: %d\n" result.files_created;
  Printf.printf "Directories created: %d\n" result.dirs_created;
  Printf.printf "Files/second: %.2f\n" result.files_per_second;
  Printf.printf "Directories/second: %.2f\n" result.dirs_per_second;
  Printf.printf "Total operations/second: %.2f\n" result.total_ops_per_second;
  Printf.printf "───────────────────────────────────\n"

let print_benchmark_run run =
  let time_str =
    let tm = Unix.gmtime run.timestamp in
    Printf.sprintf "%04d-%02d-%02d %02d:%02d:%02d UTC" (tm.tm_year + 1900) (tm.tm_mon + 1) tm.tm_mday tm.tm_hour tm.tm_min tm.tm_sec
  in

  Printf.printf "\n🔥 FILESYSTEM BENCHMARK RESULTS 🔥\n";
  Printf.printf "Filesystem: %s\n" (filesystem_name run.filesystem);
  Printf.printf "Device: %s\n" run.device;
  Printf.printf "Timestamp: %s\n" time_str;
  Printf.printf "═══════════════════════════════════════════════════════════\n";

  List.iter (fun (workload, result) -> print_test_result workload result) run.workloads

let save_results_csv filename runs =
  let oc = open_out filename in

  Printf.fprintf oc "filesystem,device,timestamp,workload,total_time,files_created,dirs_created,files_per_second,dirs_per_second,total_ops_per_second\n";

  List.iter
    (fun run ->
      List.iter
        (fun (workload, result) ->
          Printf.fprintf oc "%s,%s,%.0f,%s,%.2f,%d,%d,%.2f,%.2f,%.2f\n" (filesystem_name run.filesystem) run.device run.timestamp (workload_name workload)
            result.total_time result.files_created result.dirs_created result.files_per_second result.dirs_per_second result.total_ops_per_second)
        run.workloads)
    runs;

  close_out oc;
  Printf.printf "\n📊 Results saved to: %s\n" filename

let compare_filesystems runs =
  let workload_groups =
    List.fold_left
      (fun acc run ->
        List.fold_left
          (fun acc2 (workload, result) ->
            let wname = workload_name workload in
            let existing = try List.assoc wname acc2 with Not_found -> [] in
            (wname, (run.filesystem, result) :: existing) :: List.remove_assoc wname acc2)
          acc run.workloads)
      [] runs
  in

  List.map
    (fun (wname, fs_results) ->
      let sorted_results = List.sort (fun (_, r1) (_, r2) -> compare r2.total_ops_per_second r1.total_ops_per_second) fs_results in

      let best_performer = fst (List.hd sorted_results) in
      let best_ops = (snd (List.hd sorted_results)).total_ops_per_second in

      let performance_ratios = List.map (fun (fs, result) -> (fs, result.total_ops_per_second /. best_ops)) sorted_results in

      { workload_name = wname; results = sorted_results; best_performer; performance_ratios })
    workload_groups

let print_comparison comparisons =
  Printf.printf "\n📈 FILESYSTEM PERFORMANCE COMPARISON 📈\n";
  Printf.printf "═══════════════════════════════════════════════════════════\n";

  List.iter
    (fun comp ->
      Printf.printf "\n🎯 %s:\n" comp.workload_name;
      Printf.printf "Best performer: %s\n\n" (filesystem_name comp.best_performer);

      Printf.printf "Ranking:\n";
      List.iteri
        (fun i (fs, result) ->
          let ratio = List.assoc fs comp.performance_ratios in
          Printf.printf "%d. %s: %.2f ops/sec (%.1f%% of best)\n" (i + 1) (filesystem_name fs) result.total_ops_per_second (ratio *. 100.0))
        comp.results;
      Printf.printf "───────────────────────────────────\n")
    comparisons
