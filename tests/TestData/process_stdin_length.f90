!> Reads one line from stdin and writes its length, trailing blanks included.
program process_stdin_length
    use, intrinsic :: iso_fortran_env, only: stdout => output_unit, stdin => input_unit
    implicit none
    character(200) :: buf
    integer :: n, ios

    n = 0
    read(stdin, '(A)', advance='no', size=n, iostat=ios) buf
    write(stdout, '(I0)') n
end program
