#include <app.inc>
console(process_stdout_short)
    main(args)
        use, intrinsic :: iso_fortran_env, only: stdout => output_unit
        write(stdout, '(A)', advance='no') '7'
    endmain
end
