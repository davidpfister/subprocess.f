!> A long-running child: writes a line every 50 ms, for 30 s at most.
!! Replaces a network command (ping) in the tests of asynchronous processes.
program process_ticker
    use, intrinsic :: iso_fortran_env, only: stdout => output_unit
    use, intrinsic :: iso_c_binding, only: c_int, c_long
    implicit none

    interface
#ifdef _WIN32
        subroutine sleep_ms(ms) bind(c, name='Sleep')
            import :: c_long
            integer(c_long), value :: ms
        end subroutine
#else
        integer(c_int) function usleep(us) bind(c, name='usleep')
            import :: c_int
            integer(c_int), value :: us
        end function
#endif
    end interface

    integer :: i

    do i = 1, 600
        write(stdout, '(A, I0)') 'tick ', i
        flush(stdout)
#ifdef _WIN32
        call sleep_ms(50_c_long)
#else
        if (usleep(50000_c_int) /= 0) exit
#endif
    end do
end program
