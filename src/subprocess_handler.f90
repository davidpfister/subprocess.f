!> @file
!! @defgroup group_subprocess_handler Handler
!! Provides the binding and wrapper functions to the processlib C library.
!! @note
!! The binding is obtained using the `iso_c_binding` intrinsic module.
!! If the compiler does not provide such intrinsic module then the
!! compilation will fail.
module subprocess_handler
    use, intrinsic :: iso_c_binding
    use subprocess_sleep, only: sleep

    implicit none; private

    public  ::  internal_run,           &
            internal_runasync,      &
            internal_finalize,      &
            internal_assign,        &
            internal_wait,          &
            internal_writeto_stdin, &
            internal_read_stdout,   &
            internal_read_stderr,   &
            internal_isalive,       &
            internal_terminate,     &
            is_windows,             &
            sleep

    public ::   option_none,                     &
            option_combined_stdout_stderr,   &
            option_inherit_environment,      &
            option_enable_async,             &
            option_no_window,                &
            option_search_user_path,         &
            option_no_inherit_environment,   &
            option_enum

    character(*), parameter :: CR = char(13)
    character(*), parameter :: LF = char(10)
    character(*), parameter :: SPACE = char(32)

    integer, parameter :: BUFFER_SIZE = 4095

    !> A derived type wrapping a subprocess handle to manage its lifecycle.
    !! The subprocess is identified by a slot of the module registry and a generation
    !! number. The registry holds an opaque pointer to the C `subprocess_s` structure,
    !! which is allocated and released by the C library: its layout is platform dependent
    !! and never accessed from Fortran, so that no platform macro is needed.
    !!
    !! Copies made with internal_assign (i.e. by the defined assignment of the process type)
    !! share the subprocess. The registry records the address of every handle_pointer that
    !! holds it, and the subprocess is released when its last holder is released. Copies made
    !! by the compiler without assignment (e.g. the temporaries of an array constructor or
    !! function results) are not holders: finalizing them has no effect.
    !! A copy of a released subprocess has a stale generation and behaves as an exited
    !! process with no output.
    !! @ingroup group_subprocess_handler
    type, public :: handle_pointer
        private
        !> Slot of the subprocess in the registry (0 if none).
        integer :: slot = 0
        !> Generation of the slot when the subprocess was registered.
        integer :: generation = 0
    end type

    !> Entry of the registry of subprocesses.
    type :: registry_entry
        !> Opaque pointer to the C structure (null if the slot is free).
        type(c_ptr) :: handle = c_null_ptr
        !> Incremented whenever the slot is registered or released.
        integer :: generation = 0
        !> Addresses of the handle_pointer objects holding the subprocess.
        integer(c_intptr_t), allocatable :: holders(:)
        !> Standard output collected while a synchronous process was running.
        character(:), allocatable :: stdout_buffer
        !> Standard error collected while a synchronous process was running.
        character(:), allocatable :: stderr_buffer
    end type

    !> Registry of the subprocesses.
    type(registry_entry), allocatable :: registry(:)

    !> Option enumerator type
    !! @li **option_none**                      : default options only (see below).
    !! @li **option_combined_stdout_stderr**    : stdout and stderr are the same FILE.
    !! @li **option_inherit_environment**       : The child process should inherit the environment variables of the parent.
    !! @li **option_enable_async**              : Enable asynchronous reading of stdout/stderr before it has completed.
    !! @li **option_no_window**                 : Enable the child process to be spawned with no window visible if supported by the platform.
    !! @li **option_search_user_path**          : Search for program names in the PATH variable. Always enabled on Windows. @note
    !! this will **not** search for paths in any provided custom environment and instead uses the PATH of the spawning process.
    !! @li **option_no_inherit_environment**    : The child process starts with an empty environment.
    !!
    !! By default, the child process inherits the environment and the program is looked up in PATH.
    !! The options given are added to these defaults: they combine with `ior()` or as an array,
    !! and option_none adds nothing. option_no_inherit_environment removes the inheritance of
    !! the environment.
    !! @ingroup group_subprocess_handler
    enum, bind(c)
        enumerator :: option_none = 0
        enumerator :: option_combined_stdout_stderr = 1
        enumerator :: option_inherit_environment = 2
        enumerator :: option_enable_async = 4
        enumerator :: option_no_window = 8
        enumerator :: option_search_user_path = 16
        enumerator :: option_no_inherit_environment = 32
    end enum

    integer, parameter :: option_enum = kind(option_none)

    !> Options used when none are given: inherit the environment and look the program up in PATH.
    integer(option_enum), parameter :: DEFAULT_OPTIONS = ior(option_inherit_environment, option_search_user_path)

    interface
        integer(c_int) function subprocess_create_c(cmd, options, process) bind(C, name='subprocess_create')
            import
            implicit none
            character(c_char), intent(in) :: cmd(*)
            integer(c_int), intent(in), value :: options
            type(c_ptr), value :: process
        end function

        type(c_ptr) function subprocess_stdin_c(process) bind(C, name='subprocess_stdin')
            import
            implicit none
            type(c_ptr), value :: process
        end function

        type(c_ptr) function subprocess_stdout_c(process) bind(C, name='subprocess_stdout')
            import
            implicit none
            type(c_ptr), value :: process
        end function

        type(c_ptr) function subprocess_stderr_c(process) bind(C, name='subprocess_stderr')
            import
            implicit none
            type(c_ptr), value :: process
        end function

        integer(c_int) function subprocess_join_c(process, exit_code) bind(C, name='subprocess_join')
            import
            implicit none
            type(c_ptr), value :: process
            integer(c_int), intent(out) :: exit_code
        end function

        integer(c_int) function subprocess_destroy_c(process) bind(C, name='subprocess_destroy')
            import
            implicit none
            type(c_ptr), value :: process
        end function

        integer(c_int) function subprocess_terminate_c(process) bind(C, name='subprocess_terminate')
            import
            implicit none
            type(c_ptr), value :: process
        end function

        integer(c_int) function subprocess_read_wait_c(process, which, buffer, size, timeout) bind(C, name='subprocess_read_wait')
            import
            implicit none
            type(c_ptr), value :: process
            integer(c_int), value :: which
            character(c_char), intent(inout) :: buffer(*)
            integer(c_int), value :: size
            integer(c_int), value :: timeout
        end function

        integer(c_int) function subprocess_read_stdout_c(process, buffer, size) bind(C, name='subprocess_read_stdout')
            import
            implicit none
            type(c_ptr), value :: process
            character(c_char), intent(inout) :: buffer(*)
            integer(c_int), value :: size
        end function

        integer(c_int) function subprocess_read_stderr_c(process, buffer, size) bind(C, name='subprocess_read_stderr')
            import
            implicit none
            type(c_ptr), value :: process
            character(c_char), intent(inout) :: buffer(*)
            integer(c_int), value :: size
        end function

        integer(c_int) function subprocess_alive_c(process) bind(C, name='subprocess_alive')
            import
            implicit none
            type(c_ptr), value :: process
        end function

        integer(c_int) function fputs_c(buf, handle) bind(C, name='fputs')
            import
            implicit none
            character(c_char), intent(in) :: buf(*)
            type(c_ptr), value :: handle
        end function

        function fflush_c(handle) bind(C, name='fflush')
            import
            implicit none
            integer(c_int) :: fflush_c
            type(c_ptr), value :: handle
        end function

        function fclose_c(handle) bind(C, name='fclose')
            import
            implicit none
            integer(c_int) :: fclose_c
            type(c_ptr), value :: handle
        end function

        integer(c_int) function subprocess_available_c(process, which) bind(C, name='subprocess_available')
            import
            implicit none
            type(c_ptr), value :: process
            integer(c_int), value :: which
        end function

        type(c_ptr) function subprocess_alloc_c() bind(C, name='subprocess_alloc')
            import
            implicit none
        end function

        subroutine subprocess_free_c(process) bind(C, name='subprocess_free')
            import
            implicit none
            type(c_ptr), value :: process
        end subroutine

        subroutine subprocess_close_stdin_c(process) bind(C, name='subprocess_close_stdin')
            import
            implicit none
            type(c_ptr), value :: process
        end subroutine

        integer(c_int) function subprocess_is_windows_c() bind(C, name='subprocess_is_windows')
            import
            implicit none
        end function
    end interface

    integer(c_int), parameter :: STDOUT_STREAM = 1_c_int
    integer(c_int), parameter :: STDERR_STREAM = 2_c_int

    !> Interface for synchronously running a subprocess.
    !! This generic interface provides a single procedure for executing a command synchronously,
    !! waiting for its completion, and retrieving its exit code.
    !! @ingroup group_subprocess_handler
    interface internal_run
        module procedure :: internal_run_default,           &
                internal_run_with_options
    end interface

    !> Interface for asynchronously running a subprocess.
    !! This generic interface provides a single procedure for executing a command asynchronously,
    !! allowing it to run in the background without waiting for completion.
    !! @ingroup group_subprocess_handler
    interface internal_runasync
        module procedure :: internal_runasync_default,      &
                internal_runasync_with_options
    end interface

contains

    !> Executes a command synchronously and waits for its completion.
    !! This function creates a subprocess, runs the specified command, and waits for it to finish,
    !! returning the process ID and setting the exit code.
    !! @param[in] cmd The command line string to execute (e.g., "ls -l" or "dir").
    !! @param[in,out] fp The handle pointer to manage the subprocess.
    !! @param[out] excode The exit code of the subprocess (0 typically indicates success).
    !! @return pid The process ID of the created subprocess, or a negative value on error.
    !! @ingroup group_subprocess_handler
    integer function internal_run_default(cmd, fp, excode) result(pid)
        character(*), intent(in)                :: cmd
        type(handle_pointer), intent(inout)     :: fp
        integer(c_int), intent(out)             :: excode
        !private
        integer :: ierr

        !release the handles of a previous run, if any
        call internal_destroy(fp)
        call internal_register(fp)
        pid = subprocess_create_c(cmd // c_null_char, DEFAULT_OPTIONS, handle_of(fp))
        if (pid < 0) then
            write(*, *) '*run* ERROR: Could not create process!'
            excode = -1
            !the handle content is undefined after a failed creation: drop it
            call internal_unregister(fp)
            return
        end if

        call internal_join_draining(fp, excode)
    end function

    !> Executes a command synchronously and waits for its completion.
    !! This function creates a subprocess, runs the specified command, and waits for it to finish,
    !! returning the process ID and setting the exit code.
    !! @param[in] cmd The command line string to execute (e.g., "ls -l" or "dir").
    !! @param[in] options Integer option
    !! @param[in,out] fp The handle pointer to manage the subprocess.
    !! @param[out] excode The exit code of the subprocess (0 typically indicates success).
    !! @return pid The process ID of the created subprocess, or a negative value on error.
    !! @ingroup group_subprocess_handler
    integer function internal_run_with_options(cmd, options, fp, excode) result(pid)
        character(*), intent(in)                :: cmd
        integer(option_enum), intent(in)        :: options(..)
        type(handle_pointer), intent(inout)     :: fp
        integer(c_int), intent(out)             :: excode
        !private
        integer :: ierr
        integer(option_enum) :: opt

        opt = resolve_options(options, .false.)

        !release the handles of a previous run, if any
        call internal_destroy(fp)
        call internal_register(fp)
        pid = subprocess_create_c(cmd // c_null_char, opt, handle_of(fp))
        if (pid < 0) then
            write(*, *) '*run* ERROR: Could not create process!'
            excode = -1
            !the handle content is undefined after a failed creation: drop it
            call internal_unregister(fp)
            return
        end if

        call internal_join_draining(fp, excode)
    end function

    !> Executes a command asynchronously without waiting for completion.
    !! This function creates a subprocess with asynchronous capabilities and returns immediately,
    !! allowing the command to run in the background.
    !! @param[in] cmd The command line string to execute (e.g., "notepad.exe").
    !! @param[in,out] fp The handle pointer to manage the subprocess.
    !! @param[out] excode The initial exit code (set to -1 if creation fails).
    !! @return pid The process ID of the created subprocess, or a negative value on error.
    !! @ingroup group_subprocess_handler
    function internal_runasync_default(cmd, fp, excode) result(pid)
        character(*), intent(in)                :: cmd
        type(handle_pointer), intent(inout)     :: fp
        integer(c_int), intent(out)             :: excode
        !private
        integer :: pid

        !release the handles of a previous run, if any
        call internal_destroy(fp)
        call internal_register(fp)

        pid = subprocess_create_c(cmd // c_null_char, ior(option_enable_async, DEFAULT_OPTIONS), handle_of(fp))
        if (pid < 0) then
            write(*, *) '*runasync* ERROR: Could not create process!'
            excode = -1
            !the handle content is undefined after a failed creation: drop it
            call internal_unregister(fp)
        end if
    end function

    !> Executes a command asynchronously without waiting for completion.
    !! This function creates a subprocess with asynchronous capabilities and returns immediately,
    !! allowing the command to run in the background.
    !! @param[in] cmd The command line string to execute (e.g., "notepad.exe").
    !! @param[in] options Integer option
    !! @param[in,out] fp The handle pointer to manage the subprocess.
    !! @param[out] excode The initial exit code (set to -1 if creation fails).
    !! @return pid The process ID of the created subprocess, or a negative value on error.
    !! @ingroup group_subprocess_handler
    integer function internal_runasync_with_options(cmd, options, fp, excode) result(pid)
        character(*), intent(in)                :: cmd
        integer(option_enum), intent(in)        :: options(..)
        type(handle_pointer), intent(inout)     :: fp
        integer(c_int), intent(out)             :: excode
        !private
        integer :: ierr
        integer(option_enum) :: opt

        opt = resolve_options(options, .true.)

        !release the handles of a previous run, if any
        call internal_destroy(fp)
        call internal_register(fp)

        pid = subprocess_create_c(cmd // c_null_char, opt, handle_of(fp))

        if (pid < 0) then
            write(*, *) '*runasync* ERROR: Could not create process!'
            excode = -1
            !the handle content is undefined after a failed creation: drop it
            call internal_unregister(fp)
        end if
    end function

    !> Computes the options passed to the C library.
    !! The options given are added to DEFAULT_OPTIONS; option_none adds nothing and
    !! option_no_inherit_environment, which is not known to the C library, removes
    !! option_inherit_environment. The program is looked up in PATH on every platform,
    !! as Windows always does.
    !! @param[in] options A scalar option or an array of options.
    !! @param[in] async .true. to enable asynchronous reads.
    !! @return opt The options for subprocess_create.
    function resolve_options(options, async) result(opt)
        integer(option_enum), intent(in)    :: options(..)
        logical, intent(in)                 :: async
        integer(option_enum) :: opt
        !private
        integer(option_enum) :: given
        integer :: i

        given = option_none
        select rank (o => options)
        rank(0)
            given = o
        rank(1)
            do i = 1, size(o)
                given = ior(given, o(i))
            end do
        end select

        opt = ior(DEFAULT_OPTIONS, given)
        if (iand(given, option_no_inherit_environment) /= 0) then
            opt = iand(opt, not(ior(option_inherit_environment, option_no_inherit_environment)))
        end if
        opt = ior(opt, option_search_user_path)
        if (async) opt = ior(opt, option_enable_async)
    end function

    !> Writes a message to the standard input of a subprocess.
    !! This subroutine sends the provided message to the stdin of the subprocess if it is active.
    !! @param[in] fp The handle pointer to the subprocess.
    !! @param[in] msg The message to write to stdin.
    !! @ingroup group_subprocess_handler
    subroutine internal_writeto_stdin(fp, msg)
        type(handle_pointer), intent(in) :: fp
        character(*), intent(in)         :: msg
        !private
        integer(c_int) :: ierr
        type(c_ptr) :: stdin_file

        if (c_associated(handle_of(fp))) then
            stdin_file = subprocess_stdin_c(handle_of(fp))
            if (c_associated(stdin_file)) then
                ierr = fputs_c(msg // c_null_char, stdin_file)
                ierr = fflush_c(stdin_file)
            end if
        end if
    end subroutine

    !> Reads the standard output from a subprocess.
    !! After a synchronous run, the whole output collected while the process ran is returned,
    !! without its final end of line (LF or CR LF, whatever the platform). For an asynchronous
    !! process, the next chunk available is returned as written by the child, waiting at most
    !! `timeout` milliseconds for it.
    !! Apart from the final end of line, the output is returned unchanged: leading and
    !! trailing blanks are kept.
    !! @param[in,out] fp The handle pointer to the subprocess.
    !! @param[in] isasync .true. if the process runs asynchronously, .false. overwise.
    !! @param[in] timeout Asynchronous processes only: the longest time to wait for data, in
    !! milliseconds (default 0: do not wait; negative: wait until data arrives or the stream ends).
    !! @return output The captured stdout as an allocatable character string (empty if no output or handle not allocated).
    !! @ingroup group_subprocess_handler
    function internal_read_stdout(fp, isasync, timeout) result(output)
        type(handle_pointer), intent(inout)     :: fp
        logical, intent(in)                     :: isasync
        integer, intent(in), optional           :: timeout
        character(:), allocatable :: output

        output = internal_read(fp, isasync, STDOUT_STREAM, timeout)
    end function

    !> Reads the standard error from a subprocess.
    !! After a synchronous run, the whole error output collected while the process ran is returned,
    !! without its final end of line (LF or CR LF, whatever the platform). For an asynchronous
    !! process, the next chunk available is returned as written by the child, waiting at most
    !! `timeout` milliseconds for it.
    !! Apart from the final end of line, the output is returned unchanged: leading and
    !! trailing blanks are kept.
    !! @param[in,out] fp The handle pointer to the subprocess.
    !! @param[in] isasync .true. if the process runs asynchronously, .false. overwise.
    !! @param[in] timeout Asynchronous processes only: the longest time to wait for data, in
    !! milliseconds (default 0: do not wait; negative: wait until data arrives or the stream ends).
    !! @return output The captured stderr as an allocatable character string (empty if no output or handle not allocated).
    !! @ingroup group_subprocess_handler
    function internal_read_stderr(fp, isasync, timeout) result(output)
        type(handle_pointer), intent(inout)     :: fp
        logical, intent(in)                     :: isasync
        integer, intent(in), optional           :: timeout
        character(:), allocatable :: output

        output = internal_read(fp, isasync, STDERR_STREAM, timeout)
    end function

    !> Reads the standard output or error of a subprocess.
    !! @param[in,out] fp The handle pointer to the subprocess.
    !! @param[in] isasync .true. to return the next chunk available, unchanged.
    !! @param[in] stream STDOUT_STREAM or STDERR_STREAM.
    !! @param[in] timeout The longest time to wait for a chunk, in milliseconds (asynchronous reads only).
    !! @return output The output read.
    function internal_read(fp, isasync, stream, timeout) result(output)
        type(handle_pointer), intent(inout)     :: fp
        logical, intent(in)                     :: isasync
        integer(c_int), intent(in)              :: stream
        integer, intent(in), optional           :: timeout
        character(:), allocatable :: output
        !private
        integer(c_int) :: l, wait_time
        character(BUFFER_SIZE) :: buf
        integer :: n

        wait_time = 0_c_int
        if (present(timeout)) wait_time = int(timeout, c_int)

        allocate(character(0) :: output)
        if (.not. c_associated(handle_of(fp))) return

        if (stream == STDOUT_STREAM .and. allocated(registry(fp%slot)%stdout_buffer)) then
            !output collected by a synchronous run
            call move_alloc(registry(fp%slot)%stdout_buffer, output)
        else if (stream == STDERR_STREAM .and. allocated(registry(fp%slot)%stderr_buffer)) then
            call move_alloc(registry(fp%slot)%stderr_buffer, output)
        else if (isasync) then
            !the next chunk, as soon as it is available
            l = subprocess_read_wait_c(handle_of(fp), stream, buf, int(BUFFER_SIZE, c_int), wait_time)
            if (l > 0) output = buf(:l)
            return
        else
            do
                if (stream == STDOUT_STREAM) then
                    l = subprocess_read_stdout_c(handle_of(fp), buf, int(BUFFER_SIZE, c_int))
                else
                    l = subprocess_read_stderr_c(handle_of(fp), buf, int(BUFFER_SIZE, c_int))
                end if
                if (l <= 0) exit
                output = output // buf(:l)
            end do
        end if

        !remove the final end of line (LF or CR LF, whatever the platform)
        n = len(output)
        if (n > 0) then
            if (output(n:n) == LF) then
                n = n - 1
                if (n > 0) then
                    if (output(n:n) == CR) n = n - 1
                end if
                output = output(:n)
            end if
        end if
    end function

    !> Tells whether the library runs on Windows.
    !! @return .true. on Windows, .false. otherwise.
    !! @ingroup group_subprocess_handler
    logical function is_windows()
        is_windows = subprocess_is_windows_c() /= 0
    end function

    !> Waits for a synchronous subprocess while collecting its output.
    !! The standard output and error are drained into buffers while the process runs,
    !! so that a child writing more than the pipe capacity cannot block. As with
    !! `subprocess_join`, the standard input of the child is closed first so that a child
    !! reading it gets the end of file.
    !! @param[in,out] fp The handle pointer to the subprocess.
    !! @param[out] excode The exit code of the subprocess.
    !! @ingroup group_subprocess_handler
    subroutine internal_join_draining(fp, excode)
        type(handle_pointer), intent(inout)     :: fp
        integer(c_int), intent(out)             :: excode
        !private
        integer(c_int) :: ierr
        integer :: nout, nerr
        logical :: running
        character(:), allocatable :: out, err

        call subprocess_close_stdin_c(handle_of(fp))

        out = ''
        err = ''
        do
            !check first: whatever the child wrote before exiting is drained below
            running = subprocess_alive_c(handle_of(fp)) /= 0
            call internal_drain(fp, STDOUT_STREAM, out, nout)
            call internal_drain(fp, STDERR_STREAM, err, nerr)
            if (.not. running) exit
            if (nout + nerr == 0) call sleep(1)
        end do

        excode = 0
        ierr = subprocess_join_c(handle_of(fp), excode)
        call move_alloc(out, registry(fp%slot)%stdout_buffer)
        call move_alloc(err, registry(fp%slot)%stderr_buffer)
    end subroutine

    !> Reads all the data currently available on a stream, without blocking.
    !! @param[in,out] fp The handle pointer to the subprocess.
    !! @param[in] stream `STDOUT_STREAM` or `STDERR_STREAM`.
    !! @param[in,out] buffer The buffer the data is appended to.
    !! @param[out] nread The number of bytes read.
    !! @ingroup group_subprocess_handler
    subroutine internal_drain(fp, stream, buffer, nread)
        type(handle_pointer), intent(inout)         :: fp
        integer(c_int), intent(in)                  :: stream
        character(:), allocatable, intent(inout)    :: buffer
        integer, intent(out)                        :: nread
        !private
        integer(c_int) :: available
        integer(c_int) :: l
        character(BUFFER_SIZE) :: buf

        nread = 0
        do
            available = subprocess_available_c(handle_of(fp), stream)
            if (available <= 0) exit
            if (stream == STDOUT_STREAM) then
                l = subprocess_read_stdout_c(handle_of(fp), buf, min(available, int(BUFFER_SIZE, c_int)))
            else
                l = subprocess_read_stderr_c(handle_of(fp), buf, min(available, int(BUFFER_SIZE, c_int)))
            end if
            if (l <= 0) exit
            buffer = buffer // buf(:l)
            nread = nread + int(l)
        end do
    end subroutine

    !> Checks if a subprocess is still running.
    !! This function queries the subprocess's alive status and returns a logical value.
    !! @param[in,out] fp The handle pointer to the subprocess.
    !! @return alive True if the subprocess is still running, false otherwise.
    !! @ingroup group_subprocess_handler
    function internal_isalive(fp) result(alive)
        type(handle_pointer), intent(inout)     :: fp
        logical :: alive
        !private
        integer(c_int) :: status

        status = 0_c_int
        if (c_associated(handle_of(fp))) then
            status = subprocess_alive_c(handle_of(fp))
        end if
        alive = (status /= 0)
    end function

    !> Waits for a subprocess to complete and retrieves its exit code.
    !! This subroutine blocks until the subprocess finishes and updates the provided exit code.
    !! @param[in,out] fp The handle pointer to the subprocess.
    !! @param[in,out] excode The exit code of the subprocess (0 typically indicates success). Unchanged if there is no process to wait for.
    !! @ingroup group_subprocess_handler
    subroutine internal_wait(fp, excode)
        type(handle_pointer), intent(inout)     :: fp
        integer(c_int), intent(inout)           :: excode
        !private
        integer :: ierr

        ierr = 0
        if (c_associated(handle_of(fp))) then
            ierr = subprocess_join_c(handle_of(fp), excode)
        end if
    end subroutine

    !> Terminates a running subprocess.
    !! This subroutine attempts to terminate the subprocess and optionally returns an error status.
    !! @param[in,out] fp The handle pointer to the subprocess.
    !! @param[out] ierr Optional error status (0 indicates success, non-zero indicates failure).
    !! @ingroup group_subprocess_handler
    subroutine internal_terminate(fp, ierr)
        type(handle_pointer), intent(inout)     :: fp
        integer, intent(out), optional          :: ierr
        !private
        integer :: istat
        integer(c_int) :: rcode

        istat = 0
        if (c_associated(handle_of(fp))) then
            istat = subprocess_terminate_c(handle_of(fp))
        end if
        if (present(ierr)) ierr = istat
    end subroutine

    !> Releases a reference to a subprocess, terminating it if it is still running.
    !! The subprocess is terminated and its resources are released only when the last
    !! reference (i.e. the last copy of the process object) is released.
    !! @param[in,out] fp The handle pointer to the subprocess.
    !! @ingroup group_subprocess_handler
    subroutine internal_finalize(fp)
        type(handle_pointer), intent(inout) :: fp

        call internal_release(fp, .true.)
    end subroutine

    !> Releases a reference to a subprocess, without terminating it.
    !! Its resources are released when the last reference is released; a subprocess still
    !! running then outlives its handle.
    !! @param[in,out] fp The handle pointer to the subprocess.
    !! @ingroup group_subprocess_handler
    subroutine internal_destroy(fp)
        type(handle_pointer), intent(inout) :: fp

        call internal_release(fp, .false.)
    end subroutine

    !> Releases the hold of a handle pointer on its subprocess.
    !! When the last holder is released, the subprocess is (optionally) terminated and its
    !! resources are released. A handle pointer that does not hold its subprocess (a stale
    !! copy, or a copy made by the compiler without assignment) is only detached.
    !! @param[in,out] fp The handle pointer to the subprocess. It is detached on return.
    !! @param[in] terminate Whether a running subprocess is terminated when its last holder is released.
    !! @ingroup group_subprocess_handler
    subroutine internal_release(fp, terminate)
        type(handle_pointer), intent(inout), target :: fp
        logical, intent(in)                         :: terminate
        !private
        integer(c_int) :: ierr
        integer(c_intptr_t) :: me

        if (c_associated(handle_of(fp))) then
            me = address_of(fp)
            associate(e => registry(fp%slot))
                if (any(e%holders == me)) then
                    e%holders = pack(e%holders, e%holders /= me)
                    if (size(e%holders) == 0) then
                        if (terminate) then
                            if (internal_isalive(fp)) call internal_terminate(fp)
                        end if
                        ierr = subprocess_destroy_c(e%handle)
                        call internal_unregister(fp)
                    end if
                end if
            end associate
        end if
        fp%slot = 0
        fp%generation = 0
    end subroutine

    !> Registers a new C structure for a handle pointer, which becomes its only holder.
    !! @param[in,out] fp The handle pointer (detached on entry).
    !! @ingroup group_subprocess_handler
    subroutine internal_register(fp)
        type(handle_pointer), intent(inout), target :: fp
        !private
        integer :: i

        if (.not. allocated(registry)) allocate(registry(0))
        fp%slot = 0
        do i = 1, size(registry)
            if (.not. c_associated(registry(i)%handle)) then
                fp%slot = i
                exit
            end if
        end do
        if (fp%slot == 0) then
            registry = [registry, registry_entry()]
            fp%slot = size(registry)
        end if
        associate(e => registry(fp%slot))
            e%handle = subprocess_alloc_c()
            e%generation = e%generation + 1
            e%holders = [address_of(fp)]
            if (allocated(e%stdout_buffer)) deallocate(e%stdout_buffer)
            if (allocated(e%stderr_buffer)) deallocate(e%stderr_buffer)
            fp%generation = e%generation
        end associate
    end subroutine

    !> Frees the C structure of a handle pointer and its registry slot.
    !! The process must have been destroyed (or never created).
    !! @param[in,out] fp The handle pointer. It is detached on return.
    !! @ingroup group_subprocess_handler
    subroutine internal_unregister(fp)
        type(handle_pointer), intent(inout) :: fp

        if (fp%slot > 0 .and. allocated(registry)) then
            if (fp%slot <= size(registry)) then
                associate(e => registry(fp%slot))
                    if (e%generation == fp%generation) then
                        call subprocess_free_c(e%handle)
                        e%handle = c_null_ptr
                        e%generation = e%generation + 1
                        if (allocated(e%holders)) deallocate(e%holders)
                        if (allocated(e%stdout_buffer)) deallocate(e%stdout_buffer)
                        if (allocated(e%stderr_buffer)) deallocate(e%stderr_buffer)
                    end if
                end associate
            end if
        end if
        fp%slot = 0
        fp%generation = 0
    end subroutine

    !> Returns the C structure of a handle pointer.
    !! @param[in] fp The handle pointer.
    !! @return The opaque pointer, or a null pointer if the handle pointer is detached or stale.
    !! @ingroup group_subprocess_handler
    function handle_of(fp) result(handle)
        type(handle_pointer), intent(in) :: fp
        type(c_ptr) :: handle

        handle = c_null_ptr
        if (fp%slot > 0 .and. allocated(registry)) then
            if (fp%slot <= size(registry)) then
                if (registry(fp%slot)%generation == fp%generation) handle = registry(fp%slot)%handle
            end if
        end if
    end function

    !> Returns the address of a handle pointer, which identifies it as a holder.
    !! @param[in] fp The handle pointer.
    !! @return The address.
    !! @ingroup group_subprocess_handler
    function address_of(fp) result(address)
        type(handle_pointer), intent(in), target :: fp
        integer(c_intptr_t) :: address

        address = transfer(c_loc(fp), address)
    end function

    !> Makes a handle pointer share the subprocess of another one.
    !! Must be called with the actual objects (not copies), so that the holder is identified.
    !! @param[in,out] lhs The handle pointer assigned to. Its previous subprocess is released.
    !! @param[in] rhs The handle pointer to share.
    !! @ingroup group_subprocess_handler
    subroutine internal_assign(lhs, rhs)
        type(handle_pointer), intent(inout), target :: lhs
        type(handle_pointer), intent(in)            :: rhs

        !slot and generation are passed by value: rhs may be associated with lhs
        call internal_share(lhs, rhs%slot, rhs%generation)
    end subroutine

    !> Makes a handle pointer hold the subprocess of a registry slot.
    !! @param[in,out] fp The handle pointer. Its previous subprocess is released.
    !! @param[in] slot The registry slot of the subprocess to share.
    !! @param[in] generation The generation of the slot.
    !! @ingroup group_subprocess_handler
    subroutine internal_share(fp, slot, generation)
        type(handle_pointer), intent(inout), target :: fp
        integer, value                              :: slot
        integer, value                              :: generation
        !private
        integer(c_intptr_t) :: me

        me = address_of(fp)
        if (fp%slot == slot .and. fp%generation == generation .and. c_associated(handle_of(fp))) then
            !same subprocess (self-assignment, or fp already a bitwise copy of the source)
            if (.not. any(registry(slot)%holders == me)) registry(slot)%holders = [registry(slot)%holders, me]
            return
        end if

        call internal_release(fp, .true.)
        fp%slot = slot
        fp%generation = generation
        if (c_associated(handle_of(fp))) then
            registry(slot)%holders = [registry(slot)%holders, me]
        else
            fp%slot = 0
            fp%generation = 0
        end if
    end subroutine
end module
