open Test_engine
open Filesystem_backend

type benchmark_run = { filesystem : filesystem_type; device : string; timestamp : float; workloads : (workload_type * test_result) list }

type comparison_result = {
  workload_name : string;
  results : (filesystem_type * test_result) list;
  best_performer : filesystem_type;
  performance_ratios : (filesystem_type * float) list;
}

val workload_name : workload_type -> string
val print_test_result : workload_type -> test_result -> unit
val print_benchmark_run : benchmark_run -> unit
val save_results_csv : string -> benchmark_run list -> unit
val compare_filesystems : benchmark_run list -> comparison_result list
val print_comparison : comparison_result list -> unit
