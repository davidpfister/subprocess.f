#include <app.inc>
console(process_stdout_large)
    main(args)
        use, intrinsic :: iso_fortran_env, only: stdout => output_unit, &
                                                 stderr => error_unit
        integer :: i
        do i = 1, 10000
            write(stdout, '(A)') repeat('o', 63)
            write(stderr, '(A)') repeat('e', 63)
        end do
    endmain
end
