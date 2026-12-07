!> Writes each argument between brackets, as received by the runtime
!! (get_command_argument), so that quoting can be checked on every platform.
program process_stdout_args
    use, intrinsic :: iso_fortran_env, only: stdout => output_unit
    implicit none
    integer :: i, n
    character(:), allocatable :: arg

    do i = 1, command_argument_count()
        call get_command_argument(i, length=n)
        allocate(character(n) :: arg)
        if (n > 0) call get_command_argument(i, arg)
        write(stdout, '(3A)', advance='no') '[', arg, ']'
        deallocate(arg)
    end do
end program
