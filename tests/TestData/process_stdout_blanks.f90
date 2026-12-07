!> Writes a line with leading blanks and blanks across the 4 KB read chunks.
program process_stdout_blanks
    use, intrinsic :: iso_fortran_env, only: stdout => output_unit
    implicit none

    write(stdout, '(A)') '  lead' // repeat(' ', 9000) // 'x  '
end program
