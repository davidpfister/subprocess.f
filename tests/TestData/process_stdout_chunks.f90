#include <app.inc>
console(process_stdout_chunks)
    main(args)
        use, intrinsic :: iso_fortran_env, only: stdout => output_unit
        integer :: i
        do i = 1, 3000
            write(stdout, '(A)') repeat('x', 50)
            flush(stdout)
        end do
    endmain
end
