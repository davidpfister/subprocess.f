/*
   The latest version of this library is available on GitHub;
   https://github.com/sheredom/subprocess.h
*/

/*
   This is free and unencumbered software released into the public domain.

   Anyone is free to copy, modify, publish, use, compile, sell, or
   distribute this software, either in source code form or as a compiled
   binary, for any purpose, commercial or non-commercial, and by any
   means.

   In jurisdictions that recognize copyright laws, the author or authors
   of this software dedicate any and all copyright interest in the
   software to the public domain. We make this dedication for the benefit
   of the public at large and to the detriment of our heirs and
   successors. We intend this dedication to be an overt act of
   relinquishment in perpetuity of all present and future rights to this
   software under copyright law.

   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
   EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
   MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
   IN NO EVENT SHALL THE AUTHORS BE LIABLE FOR ANY CLAIM, DAMAGES OR
   OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
   ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
   OTHER DEALINGS IN THE SOFTWARE.

   For more information, please refer to <http://unlicense.org/>
*/

/*
   Public interface of the process library. The implementation is in
   src/processlib.cpp: keep it there, as fpm rebuilds a C/C++ object only when
   its source file changes, not when a header it includes does.
*/

#ifndef PROCESSLIB_H
#define PROCESSLIB_H

#if defined(_MSC_VER)
#pragma warning(push, 1)

/* disable warning: '__cplusplus' is not defined as a preprocessor macro,
 * replacing with '0' for '#if/#elif' */
#pragma warning(disable : 4668)
#endif

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(_MSC_VER)
#pragma warning(pop)
#endif

#if defined(__TINYC__)
#define SUBPROCESS_ATTRIBUTE(a) __attribute((a))
#else
#define SUBPROCESS_ATTRIBUTE(a) __attribute__((a))
#endif

#if defined(_MSC_VER)
#define subprocess_pure
#define subprocess_tls __declspec(thread)
#elif defined(__MINGW32__)
#define subprocess_pure SUBPROCESS_ATTRIBUTE(pure)
#define subprocess_tls __thread
#elif defined(__clang__) || defined(__GNUC__) || defined(__TINYC__)
#define subprocess_pure SUBPROCESS_ATTRIBUTE(pure)
#define subprocess_tls __thread
#else
#error Non clang, non gcc, non MSVC compiler found!
#endif

#if defined(_WIN32)
#define SUBPROCESS_API __declspec(dllexport)
#define SUBPROCESS_CDECL __cdecl
#else
#define SUBPROCESS_API SUBPROCESS_ATTRIBUTE(visibility("default"))
#define SUBPROCESS_CDECL
#endif

#ifdef __cplusplus
extern "C" {
#endif

	/// @brief A child process. The structure is opaque: obtain one with
	/// subprocess_alloc and release it with subprocess_free.
	struct subprocess_s;

	enum subprocess_option_e {
		// stdout and stderr are the same FILE.
		subprocess_option_combined_stdout_stderr = 0x1,

		// The child process should inherit the environment variables of the parent.
		subprocess_option_inherit_environment = 0x2,

		// Enable asynchronous reading of stdout/stderr before it has completed.
		subprocess_option_enable_async = 0x4,

		// Enable the child process to be spawned with no window visible if supported
		// by the platform.
		subprocess_option_no_window = 0x8,

		// Search for program names in the PATH variable. Always enabled on Windows.
		// Note: this will **not** search for paths in any provided custom environment
		// and instead uses the PATH of the spawning process.
		subprocess_option_search_user_path = 0x10
	};

	SUBPROCESS_API void SUBPROCESS_CDECL c_sleep(int milliseconds);

	/// @brief Create a process.
	/// @param command_line The command line to execute, as a single null-terminated
	/// string: the program followed by its arguments. On Windows it is passed as is
	/// to CreateProcess; elsewhere it is split into arguments with the rules of the
	/// Microsoft C runtime (see subprocess_split_command_line). The memory backing
	/// this parameter only needs to persist until this function returns.
	/// @param options A bit field of subprocess_option_e's to pass.
	/// @param out_process The newly created process.
	/// @return On success the process identifier (PID) of the child, which is
	/// positive; on failure -1.
	SUBPROCESS_API int SUBPROCESS_CDECL subprocess_create(char* command_line,
		int options,
		struct subprocess_s* out_process);

	/// @brief Create a process (extended create).
	/// @param command_line The command line to execute, as a single null-terminated
	/// string: the program followed by its arguments. On Windows it is passed as is
	/// to CreateProcess; elsewhere it is split into arguments with the rules of the
	/// Microsoft C runtime (see subprocess_split_command_line). The memory backing
	/// this parameter only needs to persist until this function returns.
	/// @param options A bit field of subprocess_option_e's to pass.
	/// @param environment An optional array of strings for the environment to use
	/// for a child process (each element of the form FOO=BAR). The last element
	/// must be NULL to signify the end of the array.
	/// @param out_process The newly created process.
	/// @return On success the process identifier (PID) of the child, which is
	/// positive; on failure -1 (also when `out_process` is NULL).
	///
	/// If `options` contains `subprocess_option_inherit_environment`, then
	/// `environment` must be NULL.
	SUBPROCESS_API int SUBPROCESS_CDECL
		subprocess_create_ex(char* command_line, int options,
			const char* const environment[],
			struct subprocess_s* out_process);

	/// @brief Get the standard input file for a process.
	/// @param process The process to query.
	/// @return The file for standard input of the process.
	///
	/// The file returned can be written to by the parent process to feed data to
	/// the standard input of the process.
	SUBPROCESS_API subprocess_pure FILE* SUBPROCESS_CDECL
		subprocess_stdin(struct subprocess_s* process);

	/// @brief Get the standard output file for a process.
	/// @param process The process to query.
	/// @return The file for standard output of the process.
	///
	/// The file returned can be read from by the parent process to read data from
	/// the standard output of the child process.
	SUBPROCESS_API subprocess_pure FILE* SUBPROCESS_CDECL
		subprocess_stdout(struct subprocess_s* process);

	/// @brief Get the standard error file for a process.
	/// @param process The process to query.
	/// @return The file for standard error of the process.
	///
	/// The file returned can be read from by the parent process to read data from
	/// the standard error of the child process.
	///
	/// If the process was created with the subprocess_option_combined_stdout_stderr
	/// option bit set, this function will return NULL, and the subprocess_stdout
	/// function should be used for both the standard output and error combined.
	SUBPROCESS_API subprocess_pure FILE* SUBPROCESS_CDECL
		subprocess_stderr(struct subprocess_s* process);

	/// @brief Wait for a process to finish execution.
	/// @param process The process to wait for.
	/// @param out_return_code The return code of the returned process (can be
	/// NULL).
	/// @return On success zero is returned.
	///
	/// Joining a process will close the stdin pipe to the process.
	SUBPROCESS_API int SUBPROCESS_CDECL subprocess_join(struct subprocess_s* process,
		int* const out_return_code);

	/// @brief Destroy a previously created process.
	/// @param process The process to destroy.
	/// @return On success zero is returned.
	///
	/// If the process to be destroyed had not finished execution, it may out live
	/// the parent process.
	SUBPROCESS_API int SUBPROCESS_CDECL subprocess_destroy(struct subprocess_s* process);

	/// @brief Terminate a previously created process.
	/// @param process The process to terminate.
	/// @return On success zero is returned.
	///
	/// If the process to be destroyed had not finished execution, it will be
	/// terminated (i.e killed).
	SUBPROCESS_API int SUBPROCESS_CDECL subprocess_terminate(struct subprocess_s* process);

	/// @brief Read the standard output from the child process.
	/// @param process The process to read from.
	/// @param buffer The buffer to read into.
	/// @param size The maximum number of bytes to read.
	/// @return The number of bytes actually read into buffer. Can only be 0 if the
	/// process has complete.
	///
	/// The only safe way to read from the standard output of a process during it's
	/// execution is to use the `subprocess_option_enable_async` option in
	/// conjunction with this method.
	SUBPROCESS_API unsigned SUBPROCESS_CDECL
		subprocess_read_stdout(struct subprocess_s* process, char* const buffer,
			unsigned size);

	/// @brief Read the standard error from the child process.
	/// @param process The process to read from.
	/// @param buffer The buffer to read into.
	/// @param size The maximum number of bytes to read.
	/// @return The number of bytes actually read into buffer. Can only be 0 if the
	/// process has complete.
	///
	/// The only safe way to read from the standard error of a process during it's
	/// execution is to use the `subprocess_option_enable_async` option in
	/// conjunction with this method.
	SUBPROCESS_API unsigned SUBPROCESS_CDECL
		subprocess_read_stderr(struct subprocess_s* process, char* const buffer,
			unsigned size);

	/// @brief Returns if the subprocess is currently still alive and executing.
	/// @param process The process to check.
	/// @return If the process is still alive non-zero is returned.
	SUBPROCESS_API int SUBPROCESS_CDECL subprocess_alive(struct subprocess_s* process);

	/// @brief Wait until data can be read from the standard output of the child
	/// process, without reading it.
	/// @param process The process to wait on.
	/// @param timeout_ms The longest time to wait, in milliseconds: 0 does not wait,
	/// a negative value waits without limit.
	/// @return 1 if data is available, 0 on timeout, -1 at the end of the stream
	/// (the child closed it and all data was read) or on error.
	///
	/// Works with and without `subprocess_option_enable_async`. On Windows the pipe
	/// is checked every millisecond (within the resolution of the system timer).
	SUBPROCESS_API int SUBPROCESS_CDECL subprocess_wait_stdout(struct subprocess_s* process,
		int timeout_ms);

	/// @brief Wait until data can be read from the standard error of the child
	/// process, without reading it.
	/// @param process The process to wait on.
	/// @param timeout_ms The longest time to wait, in milliseconds: 0 does not wait,
	/// a negative value waits without limit.
	/// @return 1 if data is available, 0 on timeout, -1 at the end of the stream
	/// or on error. When the standard error is combined with the standard output,
	/// waits on the standard output.
	SUBPROCESS_API int SUBPROCESS_CDECL subprocess_wait_stderr(struct subprocess_s* process,
		int timeout_ms);

	/// @brief Number of bytes that can be read from the child process without blocking.
	/// @param process The process to query.
	/// @param which 1 for the standard output, 2 for the standard error.
	/// @return The number of bytes available. 0 if no data is available, at the
	/// end of the stream, on error, or for the standard error when it is combined
	/// with the standard output.
	SUBPROCESS_API int SUBPROCESS_CDECL subprocess_available(struct subprocess_s* process,
		int which);

	/// @brief Read from the child process, waiting a limited time for data.
	/// @param process The process to read from.
	/// @param which 1 for the standard output, 2 for the standard error.
	/// @param buffer The buffer to read into.
	/// @param size The maximum number of bytes to read.
	/// @param timeout_ms The longest time to wait for the first byte, in milliseconds:
	/// 0 does not wait, a negative value waits until data arrives or the stream ends.
	/// @return The number of bytes read, as soon as at least one is available.
	/// 0 on timeout, at the end of the stream (the child closed it, e.g. by exiting),
	/// on error, or for the standard error when it is combined with the standard output.
	///
	/// On Windows the process must have been created with
	/// `subprocess_option_enable_async`.
	SUBPROCESS_API unsigned SUBPROCESS_CDECL subprocess_read_wait(
		struct subprocess_s* process, int which, char* const buffer, unsigned size,
		int timeout_ms);

	/// @brief Allocate a zero-initialized process structure, for callers that
	/// cannot know its platform-dependent layout (e.g. Fortran).
	/// @return The new structure, or NULL if out of memory.
	SUBPROCESS_API struct subprocess_s* SUBPROCESS_CDECL subprocess_alloc(void);

	/// @brief Release a structure obtained from subprocess_alloc. The process must
	/// have been destroyed first.
	/// @param process The structure to release (can be NULL).
	SUBPROCESS_API void SUBPROCESS_CDECL subprocess_free(struct subprocess_s* process);

	/// @brief Close the standard input of the child process, which then reads the
	/// end of file.
	/// @param process The process.
	SUBPROCESS_API void SUBPROCESS_CDECL subprocess_close_stdin(struct subprocess_s* process);

	/// @brief Tell whether the library was built for Windows.
	/// @return 1 on Windows, 0 otherwise.
	SUBPROCESS_API int SUBPROCESS_CDECL subprocess_is_windows(void);

#ifdef __cplusplus
} // extern "C"
#endif

#endif // PROCESSLIB_H
