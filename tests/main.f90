module test_subs
    use subprocess, only: process, process_io, sleep
    
    implicit none; private
    
    public :: write_stdout,     &
              output, stdin,    &
              dirpath, incpath, &
              setvar, chomp,    &
              fortran_compiler, &
              runtime_flags

#ifndef _FPM
    character(*), parameter :: dirpath = 'TestData/'
    character(*), parameter :: incpath = '../include'
#else
    character(*), parameter :: dirpath = 'tests/TestData/'
    character(*), parameter :: incpath = 'include'
#endif
    
    character(:), allocatable :: output
    procedure(process_io), pointer :: stdin => null()
    
    contains
    
    subroutine write_stdout(sender, msg)
        class(process), intent(in)  :: sender
        character(*), intent(in)    :: msg
    
        output = trim(msg)
    end subroutine

    !> The Fortran compiler that builds the test helpers: the one chosen for fpm
    !! (FPM_FC), else FC, else gfortran. It must accept gfortran options.
    function fortran_compiler() result(fc)
        character(:), allocatable :: fc
        character(*), parameter :: names(2) = [character(6) :: 'FPM_FC', 'FC']
        integer :: i, n

        do i = 1, size(names)
            call get_environment_variable(trim(names(i)), length=n)
            if (n > 0) then
                allocate(character(n) :: fc)
                call get_environment_variable(trim(names(i)), fc)
                return
            end if
        end do
        fc = 'gfortran'
    end function

    !> The options that link the runtime of the compiler statically, where needed for
    !! the helpers to start with an empty environment. On Linux the Intel runtime
    !! (libimf.so...) is only found through LD_LIBRARY_PATH.
    function runtime_flags(fc) result(flags)
        character(*), intent(in) :: fc
        character(:), allocatable :: flags

        flags = ''
        if (index(fc, 'ifx') > 0 .or. index(fc, 'ifort') > 0) flags = ' -static-intel'
    end function

    !> Removes the line endings and the blanks around a raw output.
    function chomp(str) result(res)
        character(*), intent(in) :: str
        character(:), allocatable :: res
        integer :: n

        n = len(str)
        do while (n > 0)
            if (str(n:n) /= achar(10) .and. str(n:n) /= achar(13)) exit
            n = n - 1
        end do
        res = trim(adjustl(str(:n)))
    end function

    subroutine setvar(name, value, ierr)
        use iso_c_binding
        character(*), intent(in)        :: name
        character(*), intent(in)        :: value
        integer, intent(out), optional  :: ierr

        interface
#ifdef _WIN32
        integer(c_int) function putenv_c(name, value) bind(c, name='_putenv_s')
            import
            implicit none
            character(kind=c_char, len=1), intent(in) :: name(*)
            character(kind=c_char, len=1), intent(in) :: value(*)
        end function
#else
        integer(c_int) function setenv_c(name, value, overwrite) bind(c, name='setenv')
            import
            implicit none
            character(kind=c_char, len=1), intent(in) :: name(*)
            character(kind=c_char, len=1), intent(in) :: value(*)
            integer(c_int), value :: overwrite
        end function
#endif
    end interface

        !private
        integer(c_int) :: res, overwrite
        overwrite = 1
#ifdef _WIN32
        res = putenv_c(name//c_null_char, value//c_null_char)
#else
        res = setenv_c(name//c_null_char, value//c_null_char, overwrite)
#endif
        if (present(ierr)) ierr = res
    end subroutine
end module
    
!> A user type with a process component. It defines its own assignment, as gfortran
!! would otherwise apply the assignment of the component to a temporary (see process).
module test_wrappers
    use subprocess, only: process
    implicit none; private

    type, public :: job
        type(process) :: p
        integer :: id = 0
    contains
        procedure, pass(lhs) :: job_assign
        generic :: assignment(=) => job_assign
    end type
contains
    impure elemental subroutine job_assign(lhs, rhs)
        class(job), intent(inout)   :: lhs
        type(job), intent(in)       :: rhs

        lhs%p = rhs%p
        lhs%id = rhs%id
    end subroutine
end module

#include <assertion.inc>
TESTPROGRAM(main)

    TEST('test_gfortran')
        use subprocess, only: process, run, read_stderr, read_stdout
        use test_subs

        type(process) :: p1
        character(:), allocatable :: files
        character(:), allocatable :: file
        character(*), parameter :: extension = '.f90'
        integer :: idx, code, start
        character(:), allocatable :: errmsg
        integer :: prev
        character(*), parameter :: blanks = ' ' // achar(9) // achar(10) // achar(13)

#ifdef _WIN32
        p1 = process('cmd')
        call run(p1, '/c dir "'//dirpath//'" *'//extension)
#else
        !space separated list of the file names, as parsed below
        p1 = process('sh')
        call run(p1, '-c', '"cd '//dirpath//' && echo *'//extension//'"')
#endif
       
        call read_stdout(p1, files)
        EXPECT_TRUE(len_trim(files) > 0)
        
        !each name ends with the extension and starts after a blank (Windows: dir lines;
        !elsewhere: names separated by spaces, the last one ending the output)
        prev = 1
        do
            idx = index(files(prev:), extension)
            if (idx == 0) exit
            idx = idx + prev - 1
            start = scan(files(prev:idx-1), blanks, back=.true.) + prev
            file = files(start:idx-1)
            prev = idx + len(extension)
            if (len_trim(file) == 0 .or. file == 'main') cycle

            block
                type(process) :: pg
                logical :: exists
#ifdef COMPILE_EXAMPLES
                exists = .false.
#else
                inquire(file=dirpath//file//'.exe', exist=exists)
#endif
                if (.not. exists) then
                    pg = process(fortran_compiler())
                    !the static options are necessary to test the program without passing the 
                    !parent environmental variables (especially the PATH variable)
                    !-J: the module of app.inc goes next to the helpers, not to the working directory
#ifdef _WIN32
                    call run(pg, dirpath//file//extension, '-o '//dirpath//file, '-cpp -D_WIN32 -I'//incpath//' -J'//dirpath, & 
                             '-static-libgcc -Wl,-Bstatic,--whole-archive -lwinpthread -Wl,--no-whole-archive')
#else
                    call run(pg, dirpath//file//extension, '-o '//dirpath//file, &
                             '-cpp -I'//incpath//' -J'//dirpath//runtime_flags(fortran_compiler()))
#endif
                    code = pg%exit_code()
                    EXPECT_TRUE(code == 0)
                    if (code /= 0) then 
                        call read_stderr(pg, errmsg)
                        print *, errmsg
                    end if
                else
                    EXPECT_TRUE(exists)
                end if
            end block
        end do
    END_TEST

    TEST('test_hello_world')
        use subprocess
        use test_subs

        type(process) :: p
    
        p = process(dirpath//'hello_world', stdout=write_stdout)
        call run(p)
    
        EXPECT_TRUE(p%exit_code() == 0)
        EXPECT_STREQ(trim(adjustl(output)), 'Hello from child!')
    END_TEST
    
    TEST('process_return_zero')
        use subprocess
        use test_subs

        type(process) :: p
        character(*), parameter :: commandline = 'process_return_zero'

        p = process(dirpath//commandline)
        call runasync(p, '0')
        EXPECT_TRUE(p%pid /= 0)
        call wait(p)
        EXPECT_TRUE(p%exit_code() == 0)
        EXPECT_TRUE(p%has_exited())
    END_TEST
    
    TEST('subprocess_return_fortytwo')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res
        character(*), parameter :: commandline = 'process_return_fortytwo'

        p = process(dirpath//commandline)
        call run(p)
        call read_stdout(p, res)
        EXPECT_TRUE(p%exit_code() == 0)
        EXPECT_STREQ(trim(adjustl(res)), '42')
    END_TEST
    
    TEST('subprocess_return_argc')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res
        character(*), parameter :: commandline = 'process_return_argc'

        p = process(dirpath//commandline)
        call run(p, 'foo', 'bar', 'baz', 'faz')
        call read_stdout(p, res)
        EXPECT_TRUE(p%exit_code() == 0)
        EXPECT_STREQ(trim(adjustl(res)), '4')
    END_TEST
    
    TEST('subprocess_return_argv')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res
        character(*), parameter :: commandline = 'process_return_argv'

        p = process(dirpath//commandline)
        call run(p, char(10)//char(13)//char(10)//'13')
        call read_stdout(p, res)
        EXPECT_TRUE(p%exit_code() == 0)
        EXPECT_STREQ(trim(adjustl(res)), '13')
    END_TEST
    
    TEST('subprocess_return_stdin')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res
        character(*), parameter :: commandline = 'process_return_stdin'
        character(*), parameter :: msg = 'abba_are_great!'
        integer :: i

        !the child echoes each line of its standard input until it reads '!'
        p = process(dirpath//commandline, stdin=stdin)
        call runasync(p)

        do i = 1, len(msg)
            EXPECT_FALSE(p%has_exited())
            call stdin(p, msg(i:i) // new_line('a'))
            call read_stdout(p, res, timeout=5000)
            EXPECT_STREQ(res, msg(i:i))
        end do

        call wait(p)
        EXPECT_TRUE(p%has_exited())
        EXPECT_EQ(p%exit_code(), 0)
    END_TEST
    
    TEST('subprocess_return_stdin_count')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res
        character(*), parameter :: commandline = 'process_return_stdin_count'
        character(*), parameter :: temp = "Wee, sleekit, cow'rin, tim'rous beastie!"

        p = process(dirpath//commandline, stdin=stdin)
        call runasync(p)

        call stdin(p, temp)
        call wait(p)
        call read_stdout(p, res)
        EXPECT_EQ(chomp(res), '40')
    END_TEST
    
    TEST('subprocess_long_running')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res
        integer :: i, nticks

        !a child that keeps writing: its output is read while it runs, then it is killed
        p = process(dirpath//'process_ticker')
        call runasync(p)

        nticks = 0
        do i = 1, 100
            call read_stdout(p, res, timeout=1000)
            if (index(res, 'tick') > 0) nticks = nticks + 1
            if (nticks >= 5) exit
        end do
        EXPECT_TRUE(nticks >= 5)
        EXPECT_FALSE(p%has_exited())

        call kill(p)
        call wait(p)
        EXPECT_TRUE(p%has_exited())
    END_TEST
    
    TEST('subprocess_stdout_argc')
        use subprocess
        use test_subs

        type(process) :: p
        character(*), parameter :: commandline = 'process_stdout_argc'
        character(:), allocatable :: res

        p = process(dirpath//commandline)
        call run(p, 'foo', 'bar', 'baz', 'faz')

        EXPECT_TRUE(p%exit_code() == 0)
        call read_stdout(p, res)
        EXPECT_STREQ(res, '4')
    END_TEST
    
    TEST('subprocess_stdout_argc_with_empty_strings')
        use subprocess
        use test_subs

        type(process) :: p
        character(*), parameter :: commandline = 'process_stdout_argc'
        character(:), allocatable :: res

        p = process(dirpath//commandline)
        call run(p, '', '', '', '')

        EXPECT_TRUE(p%exit_code() == 0)
        call read_stdout(p, res)
        EXPECT_STREQ(res, '0')
    END_TEST
    
    TEST('subprocess_stdout_argv')
        use subprocess
        use test_subs

        type(process) :: p
        character(*), parameter :: commandline = 'process_stdout_argv'
        character(:), allocatable :: res

        p = process(dirpath//commandline)
        call run(p, 'foo', 'bar', 'baz', 'faz')

        EXPECT_TRUE(p%exit_code() == 0)
        call read_stdout(p, res)
        EXPECT_STREQ(res, 'foo bar baz faz')
    END_TEST
    
    TEST('subprocess_stderr_argc')
        use subprocess
        use test_subs

        type(process) :: p
        character(*), parameter :: commandline = 'process_stderr_argc'
        character(:), allocatable :: res

        p = process(dirpath//commandline)
        call run(p, 'foo', 'bar', 'baz', 'faz')

        EXPECT_TRUE(p%exit_code() == 0)
        call read_stderr(p, res)
        EXPECT_STREQ(res, '4')
    END_TEST
    
    TEST('subprocess_stderr_argc_with_empty_strings')
        use subprocess
        use test_subs

        type(process) :: p
        character(*), parameter :: commandline = 'process_stderr_argc'
        character(:), allocatable :: res

        p = process(dirpath//commandline)
        call run(p, '', '', '', '')

        EXPECT_TRUE(p%exit_code() == 0)
        call read_stderr(p, res)
        EXPECT_STREQ(res, '0')
    END_TEST
    
    TEST('subprocess_stderr_argv')
        use subprocess
        use test_subs

        type(process) :: p
        character(*), parameter :: commandline = 'process_stderr_argv'
        character(:), allocatable :: res

        p = process(dirpath//commandline)
        call run(p, 'foo', 'bar', 'baz', 'faz')

        EXPECT_TRUE(p%exit_code() == 0)
        call read_stderr(p, res)
        EXPECT_STREQ(res, 'foo bar baz faz')
    END_TEST

    TEST('process_return_lpcmdline')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res
        character(*), parameter :: commandline = 'process_return_lpcmdline'
        character(*), parameter :: compare = 'noquotes "should be quoted"'

        p = process(dirpath//commandline)
        call run(p, 'noquotes', '"""should be quoted"""')

        EXPECT_TRUE(p%exit_code() == 0)
        call read_stdout(p, res)

        EXPECT_STREQ(res, compare)
    END_TEST

    TEST('process_combined_stdout_stderr')
        use subprocess
        use test_subs

        character(*), parameter :: commandline = 'process_combined_stdout_stderr'
        type(process) :: p
        character(:), allocatable :: res
        character(*), parameter :: compare = "Hello,It's me!world!Yay!"

        p = process(dirpath//commandline)
        call run(p, option_combined_stdout_stderr)

        EXPECT_TRUE(p%exit_code() == 0)

        call read_stdout(p, res)

        EXPECT_STREQ(res, compare);
    END_TEST

    TEST('process_not_inherit_environment')
        use subprocess
        use test_subs

        character(*), parameter :: commandline = 'process_inherit_environment'
        type(process) :: p
        character(:), allocatable :: res
        integer :: ierr

        call setvar('PROCESS_ENV_TEST', '1', ierr)
        EXPECT_EQ(ierr, 0)
        p = process(dirpath//commandline)

        call run(p, option_no_inherit_environment)
        call read_stdout(p, res)
        EXPECT_STREQ(trim(adjustl(res)), '0')

        EXPECT_TRUE(p%exit_code() == 0)
    END_TEST

    TEST('process_inherit_environment')
        use subprocess
        use test_subs

        character(*), parameter :: commandline = 'process_inherit_environment'
        type(process) :: p
        integer :: ierr
        character(:), allocatable :: res
        
        call setvar('PROCESS_ENV_TEST', '42', ierr)
        EXPECT_EQ(ierr, 0)
        p = process(dirpath//commandline)
        
        call run(p, option_inherit_environment)
        call read_stdout(p, res)
        EXPECT_STREQ(trim(adjustl(res)), '42')
        
        EXPECT_TRUE(p%exit_code() == 0)
    END_TEST

    TEST('process_fail_divzero')
        use subprocess
        use test_subs

        character(*), parameter :: commandline = 'process_fail_divzero'
        type(process) :: p

        p = process(dirpath//commandline)
        call run(p)

        ! On AArch64 systems divide by zero does not cause a failure.
#if !((defined(__arm64__) && defined(__APPLE__)) || defined(__aarch64__))
        EXPECT_NE(p%exit_code(), 0)
#endif
    END_TEST

    TEST('process_fail_divzero_async')
        use subprocess
        use test_subs

        character(*), parameter :: commandline = 'process_fail_divzero'
        type(process) :: p

        p = process(dirpath//commandline)
        call runasync(p)
        call wait(p)

        EXPECT_TRUE(p%has_exited())
#if !((defined(__arm64__) && defined(__APPLE__)) || defined(__aarch64__))
        EXPECT_NE(p%exit_code(), 0)
#endif
    END_TEST

    TEST('process_stdout_short')
        use subprocess
        use test_subs

        character(*), parameter :: commandline = 'process_stdout_short'
        type(process) :: p
        character(:), allocatable :: res

        p = process(dirpath//commandline)
        call run(p)

        EXPECT_TRUE(p%exit_code() == 0)
        call read_stdout(p, res)
        EXPECT_STREQ(res, '7')
    END_TEST

    TEST('process_create_fail')
        use subprocess
        use test_subs

        character(*), parameter :: commandline = 'process_that_does_not_exist'
        type(process) :: p
        character(:), allocatable :: res

        p = process(dirpath//commandline)
        call run(p)

        EXPECT_TRUE(p%pid < 0)
        EXPECT_TRUE(p%has_exited())
        EXPECT_EQ(p%exit_code(), -1)
        call read_stdout(p, res)
        EXPECT_EQ(len(res), 0)
    END_TEST

    TEST('process_create_fail_async')
        use subprocess
        use test_subs

        character(*), parameter :: commandline = 'process_that_does_not_exist'
        type(process) :: p

        p = process(dirpath//commandline)
        call runasync(p)
        call wait(p)

        EXPECT_TRUE(p%pid < 0)
        EXPECT_TRUE(p%has_exited())
        EXPECT_EQ(p%exit_code(), -1)
    END_TEST

    TEST('process_forward_slashes')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res

        !executable path given with forward slashes and quotes
        p = process('"tests/TestData/hello_world"')
        call run(p)

        EXPECT_EQ(p%exit_code(), 0)
        call read_stdout(p, res)
        EXPECT_STREQ(trim(adjustl(res)), 'Hello from child!')
    END_TEST

    TEST('process_large_output')
        use subprocess
        use test_subs

        character(*), parameter :: commandline = 'process_stdout_large'
        type(process) :: p
        character(:), allocatable :: out, err
        integer :: i, no_out, ne_out, no_err, ne_err

        !the child writes much more than the pipe buffers can hold, on both streams
        p = process(dirpath//commandline)
        call run(p)

        EXPECT_EQ(p%exit_code(), 0)
        call read_stdout(p, out)
        call read_stderr(p, err)
        no_out = 0; ne_out = 0; no_err = 0; ne_err = 0
        do i = 1, len(out)
            if (out(i:i) == 'o') no_out = no_out + 1
            if (out(i:i) == 'e') ne_out = ne_out + 1
        end do
        do i = 1, len(err)
            if (err(i:i) == 'o') no_err = no_err + 1
            if (err(i:i) == 'e') ne_err = ne_err + 1
        end do
        EXPECT_EQ(no_out, 630000)
        EXPECT_EQ(ne_out, 0)
        EXPECT_EQ(ne_err, 630000)
        EXPECT_EQ(no_err, 0)
    END_TEST

    TEST('process_async_read_no_loss')
        use subprocess
        use test_subs

        character(*), parameter :: commandline = 'process_stdout_chunks'
        type(process) :: p
        character(:), allocatable :: chunk
        integer :: i, nx, polls

        !poll the output of a child writing many small chunks: no byte may be lost
        p = process(dirpath//commandline)
        call runasync(p)
        nx = 0
        polls = 0
        do
            call read_stdout(p, chunk)
            polls = polls + 1
            do i = 1, len(chunk)
                if (chunk(i:i) == 'x') nx = nx + 1
            end do
            if (len(chunk) == 0) then
                if (p%has_exited()) exit
            end if
        end do
        !collect what is left after the exit
        do
            call read_stdout(p, chunk)
            if (len(chunk) == 0) exit
            do i = 1, len(chunk)
                if (chunk(i:i) == 'x') nx = nx + 1
            end do
        end do

        EXPECT_EQ(p%exit_code(), 0)
        EXPECT_EQ(nx, 150000)
        EXPECT_TRUE(polls > 1)
    END_TEST

    TEST('process_copy_shares_child')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res

        p = process(dirpath//'hello_world')
        call runasync(p)
        block
            type(process) :: q
            q = p !the copy is finalized at the end of the block
        end block

        !the original still owns the child
        call wait(p)
        EXPECT_TRUE(p%has_exited())
        EXPECT_EQ(p%exit_code(), 0)
        call read_stdout(p, res)
        EXPECT_STREQ(chomp(res), 'Hello from child!')
    END_TEST

    TEST('process_copy_waitall')
        use subprocess
        use test_subs

        type(process) :: p1, p2
        type(process) :: procs(2)

        p1 = process(dirpath//'process_return_zero')
        p2 = process(dirpath//'process_fail_divzero')
        call runasync(p1)
        call runasync(p2)
        procs(1) = p1
        procs(2) = p2
        call waitall(procs)

        EXPECT_TRUE(p1%has_exited())
        EXPECT_TRUE(p2%has_exited())
        EXPECT_EQ(procs(1)%exit_code(), 0)
        EXPECT_EQ(p1%exit_code(), 0)
#if !((defined(__arm64__) && defined(__APPLE__)) || defined(__aarch64__))
        EXPECT_NE(procs(2)%exit_code(), 0)
        EXPECT_NE(p2%exit_code(), 0)
#endif
    END_TEST

    TEST('process_copy_array_constructor')
        use subprocess
        use test_subs

        type(process) :: p1
        type(process), allocatable :: procs(:)
        character(:), allocatable :: res

        !the temporaries of the array constructor are finalized: the child must survive them
        p1 = process(dirpath//'hello_world')
        call runasync(p1)
        allocate(procs(1)) !defined assignment: the left-hand side must be allocated
        procs = [p1]
        call wait(procs(1))
        EXPECT_EQ(procs(1)%exit_code(), 0)
        EXPECT_EQ(p1%exit_code(), 0)
        call read_stdout(procs(1), res)
        EXPECT_STREQ(chomp(res), 'Hello from child!')
    END_TEST

    TEST('process_copy_temporaries_keep_child')
        use subprocess
        use test_subs

        type(process) :: p
        type(process) :: procs(2)

        !the child blocks on its standard input: it is alive until killed
        p = process(dirpath//'process_return_stdin')
        call runasync(p)
        procs = [p, p] !the array constructor temporaries are finalized here
        EXPECT_FALSE(p%has_exited())
        EXPECT_FALSE(procs(1)%has_exited())
        EXPECT_FALSE(procs(2)%has_exited())
        !killing one copy kills the shared child (termination is asynchronous)
        call kill(procs(2))
        call wait(p)
        EXPECT_TRUE(p%has_exited())
        EXPECT_TRUE(procs(1)%has_exited())
    END_TEST

    TEST('process_self_assignment')
        use subprocess
        use test_subs

        type(process) :: p

        !must not crash; with gfortran the left-hand side is finalized first,
        !which releases the child, and p is then an exited process
        p = process(dirpath//'hello_world')
        call runasync(p)
        p = p
        call wait(p)
        EXPECT_TRUE(p%has_exited())
    END_TEST

    TEST('process_wrapper_with_assignment')
        use subprocess
        use test_subs
        use test_wrappers

        type(job) :: j1, j2

        j1%p = process(dirpath//'hello_world')
        j1%id = 7
        call runasync(j1%p)
        j2 = j1
        EXPECT_EQ(j2%id, 7)

        !the copy shares the child of the original
        call wait(j2%p)
        EXPECT_EQ(j2%p%exit_code(), 0)
        EXPECT_TRUE(j1%p%has_exited())
        EXPECT_EQ(j1%p%exit_code(), 0)
    END_TEST

#ifdef _WIN32
    TEST('process_wrapper_no_handle_leak')
        use subprocess
        use test_subs
        use test_wrappers
        use iso_c_binding, only: c_int, c_ptr

        interface
            function GetCurrentProcess() bind(c, name='GetCurrentProcess') result(h)
                import
                implicit none
                type(c_ptr) :: h
            end function
            function GetProcessHandleCount(h, n) bind(c, name='GetProcessHandleCount') result(ok)
                import
                implicit none
                type(c_ptr), value :: h
                integer(c_int), intent(out) :: n
                integer(c_int) :: ok
            end function
        end interface

        integer(c_int) :: before, after, ok
        integer :: i

        !copies of a user type with its own assignment, released in any order
        ok = GetProcessHandleCount(GetCurrentProcess(), before)
        do i = 1, 20
            block
                type(job) :: j1, j2
                j1%p = process(dirpath//'hello_world')
                call runasync(j1%p)
                j2 = j1
                call wait(j2%p)
            end block
        end do
        ok = GetProcessHandleCount(GetCurrentProcess(), after)
        EXPECT_EQ(after, before)
    END_TEST
#endif

#ifdef _WIN32
    TEST('process_no_handle_leak')
        use subprocess
        use test_subs
        use iso_c_binding, only: c_int, c_ptr

        interface
            function GetCurrentProcess() bind(c, name='GetCurrentProcess') result(h)
                import
                implicit none
                type(c_ptr) :: h
            end function
            function GetProcessHandleCount(h, n) bind(c, name='GetProcessHandleCount') result(ok)
                import
                implicit none
                type(c_ptr), value :: h
                integer(c_int), intent(out) :: n
                integer(c_int) :: ok
            end function
        end interface

        type(process) :: p
        integer(c_int) :: before, after, ok
        integer :: i

        !failed creations, synchronous and asynchronous
        p = process(dirpath//'process_that_does_not_exist')
        call run(p) !warm-up
        ok = GetProcessHandleCount(GetCurrentProcess(), before)
        do i = 1, 20
            call run(p)
            call runasync(p)
            call wait(p)
        end do
        ok = GetProcessHandleCount(GetCurrentProcess(), after)
        EXPECT_EQ(after, before)

        !successful runs reusing the same process object
        p = process(dirpath//'hello_world')
        call run(p) !warm-up
        ok = GetProcessHandleCount(GetCurrentProcess(), before)
        do i = 1, 20
            call run(p)
        end do
        ok = GetProcessHandleCount(GetCurrentProcess(), after)
        EXPECT_EQ(after, before)

        !copies of started processes, released in any order
        ok = GetProcessHandleCount(GetCurrentProcess(), before)
        do i = 1, 20
            block
                type(process) :: q, r
                q = process(dirpath//'hello_world')
                call runasync(q)
                r = q
                call wait(r)
            end block
        end do
        ok = GetProcessHandleCount(GetCurrentProcess(), after)
        EXPECT_EQ(after, before)
    END_TEST
#endif

    TEST('process_output_exact')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res, expected

        !leading blanks and blanks at the boundaries of the 4 KB read chunks are kept,
        !only the final end of line is removed
        expected = '  lead' // repeat(' ', 9000) // 'x  '
        p = process(dirpath//'process_stdout_blanks')
        call run(p)
        call read_stdout(p, res)
        EXPECT_EQ(len(res), len(expected))
        EXPECT_TRUE(res == expected)
    END_TEST

    TEST('process_quote')
        use subprocess
        use test_subs

        character, parameter :: bs = achar(92)

        EXPECT_STREQ(quote('abc'), 'abc')
        EXPECT_STREQ(quote(''), '""')
        EXPECT_STREQ(quote('a b'), '"a b"')
        EXPECT_STREQ(quote('a "b"'), '"a ' // bs // '"b' // bs // '""')
        EXPECT_STREQ(quote('d ' // bs), '"d ' // bs // bs // '"')
        EXPECT_STREQ(quote('a' // bs // bs // '"'), '"a' // repeat(bs, 5) // '""')
        EXPECT_EQ(len(quote('a ')), 4)
    END_TEST

    TEST('process_quoted_arguments')
        use subprocess
        use test_subs

        character, parameter :: bs = achar(92)
        type(process) :: p
        character(:), allocatable :: res, expected

        expected = '[a b][][say "hi"][d ' // bs // '][x][y][e' // bs // bs // '"]'
        p = process(dirpath//'process_stdout_args')

        !raw pieces are split by the child, quoted arguments reach it unchanged
        call run(p, quote('a b'), quote(''), quote('say "hi"'), quote('d ' // bs), 'x y ' // quote('e' // bs // bs // '"'))
        call read_stdout(p, res)
        EXPECT_STREQ(res, expected)

        !the same command line is built for asynchronous runs
        call runasync(p, quote('a b'), quote(''), quote('say "hi"'), quote('d ' // bs), 'x y ' // quote('e' // bs // bs // '"'))
        call wait(p)
        call read_stdout(p, res)
        EXPECT_STREQ(res, expected)
    END_TEST

    TEST('process_async_arguments_line_feeds')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res

        !line feeds and carriage returns are replaced by spaces, as in synchronous runs
        p = process(dirpath//'process_return_argv')
        call runasync(p, char(10)//char(13)//char(10)//'13')
        call wait(p)
        EXPECT_EQ(p%exit_code(), 0)
        call read_stdout(p, res)
        EXPECT_STREQ(chomp(res), '13')
    END_TEST

    TEST('process_options_combine')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res
        integer :: ierr

        call setvar('PROCESS_ENV_TEST', '7', ierr)
        EXPECT_EQ(ierr, 0)
        p = process(dirpath//'process_inherit_environment')

        !option_none keeps the defaults: the environment is inherited
        call run(p, option_none)
        call read_stdout(p, res)
        EXPECT_STREQ(trim(adjustl(res)), '7')

        !the opt-out combines with other flags
        call run(p, ior(option_no_inherit_environment, option_combined_stdout_stderr))
        call read_stdout(p, res)
        EXPECT_STREQ(trim(adjustl(res)), '0')

        !other flags do not drop the inheritance
        call run(p, option_combined_stdout_stderr)
        call read_stdout(p, res)
        EXPECT_STREQ(trim(adjustl(res)), '7')

        call runasync(p, option_no_inherit_environment)
        call wait(p)
        call read_stdout(p, res)
        EXPECT_STREQ(chomp(res), '0')
    END_TEST

    TEST('process_exit_time')
        use subprocess
        use test_subs

        type(process) :: p
        real(kind(1.d0)) :: t

        p = process(dirpath//'hello_world')
        call run(p)
        t = p%exit_time()
        EXPECT_TRUE(t >= 0)
        EXPECT_TRUE(t < 60000)
    END_TEST

    TEST('process_exit_code_running')
        use subprocess
        use test_subs

        type(process) :: p

        !the child waits for its standard input
        p = process(dirpath//'process_return_stdin')
        call runasync(p)
        EXPECT_EQ(p%exit_code(), 259)
        call kill(p)
        call wait(p)
        EXPECT_FALSE(p%exit_code() == 259)
    END_TEST

    TEST('process_writeto_keeps_blanks')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res

        p = process(dirpath//'process_stdin_length', stdin=stdin)
        call runasync(p)
        call stdin(p, 'ab   ')
        call stdin(p, 'c' // new_line('a'))
        call wait(p)
        call read_stdout(p, res)
        EXPECT_STREQ(chomp(res), '6')
    END_TEST

    TEST('process_sleep_default')
        use subprocess
        use test_subs
        use, intrinsic :: iso_fortran_env, only: int64

        integer(int64) :: c0, c1, rate

        call system_clock(c0, rate)
        call sleep() !100 ms by default
        call system_clock(c1)
        EXPECT_TRUE((c1 - c0) * 1000 >= 50 * rate)
    END_TEST

    TEST('process_read_timeout_expires')
        use subprocess
        use test_subs
        use, intrinsic :: iso_fortran_env, only: int64

        type(process) :: p
        character(:), allocatable :: res
        integer(int64) :: c0, c1, rate

        !the child waits for its standard input and writes nothing
        p = process(dirpath//'process_return_stdin')
        call runasync(p)

        call system_clock(c0, rate)
        call read_stdout(p, res, timeout=200)
        call system_clock(c1)
        EXPECT_EQ(len(res), 0)
        EXPECT_TRUE((c1 - c0) * 1000 >= 150 * rate)

        !without timeout, the read does not wait
        call system_clock(c0, rate)
        call read_stdout(p, res)
        call system_clock(c1)
        EXPECT_EQ(len(res), 0)
        EXPECT_TRUE((c1 - c0) * 1000 < 150 * rate)

        call kill(p)
        call wait(p)
    END_TEST

    TEST('process_read_timeout_end_of_stream')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res

        !a read without time limit returns once the child closes the stream by exiting
        p = process(dirpath//'process_return_zero')
        call runasync(p, '0')
        call read_stdout(p, res, timeout=-1)
        EXPECT_EQ(len(res), 0)
        call wait(p)
        EXPECT_EQ(p%exit_code(), 0)
    END_TEST

    TEST('process_read_timeout_stderr')
        use subprocess
        use test_subs

        type(process) :: p
        character(:), allocatable :: res

        p = process(dirpath//'process_stderr_argv')
        call runasync(p, 'foo', 'bar')
        call read_stderr(p, res, timeout=5000)
        EXPECT_TRUE(index(res, 'foo') == 1)
        call wait(p)
    END_TEST

END_TESTPROGRAM
