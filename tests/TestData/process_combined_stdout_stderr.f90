#include <app.inc> 
console(process_combined_stdout_stderr)
    main(args)
		use, intrinsic :: iso_fortran_env, only: stdout => output_unit, &
												stderr => error_unit
		!each write is flushed: the units are buffered separately, and the order in the
		!combined pipe would otherwise depend on the runtime (ifx flushes at exit)
		write(stdout, '(A)', advance='no') "Hello,"
		flush(stdout)
		write(stderr, '(A)', advance='no') "It's me!"
		flush(stderr)
		write(stdout, '(A)', advance='no') "world!"
		flush(stdout)
		write(stderr, '(A)', advance='no') "Yay!"
		flush(stderr)
    endmain
end