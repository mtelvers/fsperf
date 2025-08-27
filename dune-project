(lang dune 3.19)

(name fsperf)

(generate_opam_files true)

(source
 (github mtelvers/fsperf))

(authors "Mark Elvers <mark.elvers@tunbury.org>")

(maintainers "Mark Elvers <mark.elvers@tunbury.org>")

(license MIT)

(documentation https://github.com/mtelvers/fsperf)

(package
 (name fsperf)
 (synopsis "Multithreaded filesystem performance testing tool")
 (description "A tool to compare filesystem overhead by creating thousands of files and directories using OCaml Domains for multithreaded testing")
 (depends 
  ocaml 
  dune 
  cmdliner
  mtime
  unix)
 (tags
  ("filesystem" "performance" "benchmarking" "testing")))

; See the complete stanza docs at https://dune.readthedocs.io/en/stable/reference/dune-project/index.html
