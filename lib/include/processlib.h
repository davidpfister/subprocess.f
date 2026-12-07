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

#define SUBPROCESS_CAST(type, x) static_cast<type>(x)
#define SUBPROCESS_PTR_CAST(type, x) reinterpret_cast<type>(x)
#define SUBPROCESS_CONST_CAST(type, x) const_cast<type>(x)
#define SUBPROCESS_NULL NULL

#if !defined(_WIN32)
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <stdlib.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <errno.h>
#include <poll.h>
#endif

#if defined(_WIN32)
#include <windows.h>
#if (_MSC_VER < 1920)
#ifdef _WIN64
	typedef __int64 subprocess_intptr_t;
	typedef unsigned __int64 subprocess_size_t;
#else
	typedef int subprocess_intptr_t;
	typedef unsigned int subprocess_size_t;
#endif
#else
#include <inttypes.h>

	typedef intptr_t subprocess_intptr_t;
	typedef size_t subprocess_size_t;
#endif

#ifdef __clang__
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wreserved-identifier"
#endif

	typedef struct _PROCESS_INFORMATION* LPPROCESS_INFORMATION;
	typedef struct _SECURITY_ATTRIBUTES* LPSECURITY_ATTRIBUTES;
	typedef struct _STARTUPINFOA* LPSTARTUPINFOA;
	typedef struct _OVERLAPPED* LPOVERLAPPED;

#ifdef __clang__
#pragma clang diagnostic pop
#endif

#ifdef _MSC_VER
#pragma warning(push, 1)
#endif
#ifdef __MINGW32__
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wpedantic"
#endif

	struct subprocess_subprocess_information_s {
		void* hProcess;
		void* hThread;
		unsigned long dwProcessId;
		unsigned long dwThreadId;
	};

	struct subprocess_security_attributes_s {
		unsigned long nLength;
		void* lpSecurityDescriptor;
		int bInheritHandle;
	};

	struct subprocess_startup_info_s {
		unsigned long cb;
		char* lpReserved;
		char* lpDesktop;
		char* lpTitle;
		unsigned long dwX;
		unsigned long dwY;
		unsigned long dwXSize;
		unsigned long dwYSize;
		unsigned long dwXCountChars;
		unsigned long dwYCountChars;
		unsigned long dwFillAttribute;
		unsigned long dwFlags;
		unsigned short wShowWindow;
		unsigned short cbReserved2;
		unsigned char* lpReserved2;
		void* hStdInput;
		void* hStdOutput;
		void* hStdError;
	};

	struct subprocess_overlapped_s {
		uintptr_t Internal;
		uintptr_t InternalHigh;
		union {
			struct {
				unsigned long Offset;
				unsigned long OffsetHigh;
			} DUMMYSTRUCTNAME;
			void* Pointer;
		} DUMMYUNIONNAME;

		void* hEvent;
	};

#ifdef __MINGW32__
#pragma GCC diagnostic pop
#endif
#ifdef _MSC_VER
#pragma warning(pop)
#endif

	__declspec(dllimport) unsigned long __stdcall GetLastError(void);
	__declspec(dllimport) int __stdcall SetHandleInformation(void*, unsigned long,
		unsigned long);
	__declspec(dllimport) int __stdcall CreatePipe(void**, void**,
		LPSECURITY_ATTRIBUTES,
		unsigned long);
	__declspec(dllimport) void* __stdcall CreateNamedPipeA(
		const char*, unsigned long, unsigned long, unsigned long, unsigned long,
		unsigned long, unsigned long, LPSECURITY_ATTRIBUTES);
	__declspec(dllimport) int __stdcall ReadFile(void*, void*, unsigned long,
		unsigned long*, LPOVERLAPPED);
	__declspec(dllimport) unsigned long __stdcall GetCurrentProcessId(void);
	__declspec(dllimport) unsigned long __stdcall GetCurrentThreadId(void);
	__declspec(dllimport) void* __stdcall CreateFileA(const char*, unsigned long,
		unsigned long,
		LPSECURITY_ATTRIBUTES,
		unsigned long, unsigned long,
		void*);
	__declspec(dllimport) void* __stdcall CreateEventA(LPSECURITY_ATTRIBUTES, int,
		int, const char*);
	__declspec(dllimport) int __stdcall CreateProcessA(
		const char*, char*, LPSECURITY_ATTRIBUTES, LPSECURITY_ATTRIBUTES, int,
		unsigned long, void*, const char*, LPSTARTUPINFOA, LPPROCESS_INFORMATION);
	__declspec(dllimport) int __stdcall CloseHandle(void*);
	__declspec(dllimport) unsigned long __stdcall WaitForSingleObject(
		void*, unsigned long);
	__declspec(dllimport) int __stdcall GetExitCodeProcess(
		void*, unsigned long* lpExitCode);
	__declspec(dllimport) int __stdcall TerminateProcess(void*, unsigned int);
	__declspec(dllimport) unsigned long __stdcall WaitForMultipleObjects(
		unsigned long, void* const*, int, unsigned long);
	__declspec(dllimport) int __stdcall GetOverlappedResult(void*, LPOVERLAPPED,
		unsigned long*, int);
	__declspec(dllimport) int __stdcall CancelIo(void*);
#if defined(_DLL)
#define SUBPROCESS_DLLIMPORT __declspec(dllimport)
#else
#define SUBPROCESS_DLLIMPORT
#endif

#ifdef __clang__
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wreserved-identifier"
#endif

	SUBPROCESS_DLLIMPORT int __cdecl _fileno(FILE*);
	SUBPROCESS_DLLIMPORT int __cdecl _close(int);
	SUBPROCESS_DLLIMPORT int __cdecl _open_osfhandle(subprocess_intptr_t, int);
	SUBPROCESS_DLLIMPORT subprocess_intptr_t __cdecl _get_osfhandle(int);

#ifndef __MINGW32__
	void* __cdecl _alloca(subprocess_size_t);
#else
#include <malloc.h>
#endif

#ifdef __clang__
#pragma clang diagnostic pop
#endif

#else
	typedef size_t subprocess_size_t;
#endif

#ifdef __clang__
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wpadded"
#endif
	struct subprocess_s {
		FILE* stdin_file;
		FILE* stdout_file;
		FILE* stderr_file;

#if defined(_WIN32)
		void* hProcess;
		void* hStdInput;
		void* hEventOutput;
		void* hEventError;
#else
		pid_t child;
		int return_status;
#endif

		int alive;
	};
#ifdef __clang__
#pragma clang diagnostic pop
#endif

#if defined(__clang__)
#if __has_warning("-Wunsafe-buffer-usage")
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunsafe-buffer-usage"
#endif
#endif

#if defined(_WIN32)
	int subprocess_create_named_pipe_helper(void** rd, void** wr);
	int subprocess_create_named_pipe_helper(void** rd, void** wr) {
		const unsigned long pipeAccessInbound = 0x00000001;
		const unsigned long fileFlagOverlapped = 0x40000000;
		const unsigned long pipeTypeByte = 0x00000000;
		const unsigned long pipeWait = 0x00000000;
		const unsigned long pipeNoWait = 0x00000001;
		const unsigned long genericWrite = 0x40000000;
		const unsigned long openExisting = 3;
		const unsigned long fileAttributeNormal = 0x00000080;
		const void* const invalidHandleValue =
			SUBPROCESS_PTR_CAST(void*, ~(SUBPROCESS_CAST(subprocess_intptr_t, 0)));
		struct subprocess_security_attributes_s saAttr = { sizeof(saAttr),
														  SUBPROCESS_NULL, 1 };
		char name[256] = { 0 };
		static subprocess_tls long index = 0;
		const long unique = index++;

#if defined(_MSC_VER) && _MSC_VER < 1900
#pragma warning(push, 1)
#pragma warning(disable : 4996)
		_snprintf(name, sizeof(name) - 1,
			"\\\\.\\pipe\\sheredom_subprocess_h.%08lx.%08lx.%ld",
			GetCurrentProcessId(), GetCurrentThreadId(), unique);
#pragma warning(pop)
#else
		snprintf(name, sizeof(name) - 1,
			"\\\\.\\pipe\\sheredom_subprocess_h.%08lx.%08lx.%ld",
			GetCurrentProcessId(), GetCurrentThreadId(), unique);
#endif

		* rd =
			CreateNamedPipeA(name, pipeAccessInbound | fileFlagOverlapped,
				pipeTypeByte | pipeWait, 1, 4096, 4096, SUBPROCESS_NULL,
				SUBPROCESS_PTR_CAST(LPSECURITY_ATTRIBUTES, &saAttr));

		if (invalidHandleValue == *rd) {
			*rd = SUBPROCESS_NULL;
			*wr = SUBPROCESS_NULL;
			return -1;
		}

		*wr = CreateFileA(name, genericWrite, SUBPROCESS_NULL,
			SUBPROCESS_PTR_CAST(LPSECURITY_ATTRIBUTES, &saAttr),
			openExisting, fileAttributeNormal, SUBPROCESS_NULL);

		if (invalidHandleValue == *wr) {
			CloseHandle(*rd);
			*rd = SUBPROCESS_NULL;
			*wr = SUBPROCESS_NULL;
			return -1;
		}

		return 0;
	}
#endif

#if !defined(_WIN32)
	// Splits a command line into an argv array, with the rules of the Microsoft
	// Universal C runtime (UCRT), so that a command line gives the same arguments
	// on every platform:
	// - arguments are separated by blanks (space, tab);
	// - a double quoted section may contain blanks, "" inside quotes is a literal quote;
	// - 2n backslashes followed by a quote give n backslashes and toggle the quotes;
	// - 2n+1 backslashes followed by a quote give n backslashes and a literal quote;
	// - other backslashes are literal.
	// On success, *out_argv is a NULL-terminated array of pointers into *out_storage.
	// Both must be released with free(). Returns 0 on success, -1 on failure or for
	// an empty command line.
	static const char subprocess_backslash = 0x5C;

	static int subprocess_split_command_line(const char* commandLine,
		char*** out_argv, char** out_storage) {
		const size_t len = strlen(commandLine);
		const char* p = commandLine;
		char* storage;
		char* d;
		char** argv;
		size_t argc = 0;
		size_t n;
		size_t k;
		int quoted;

		*out_argv = SUBPROCESS_NULL;
		*out_storage = SUBPROCESS_NULL;

		// The arguments are never longer than the command line, and an argument
		// consumes at least two characters (itself and a separator, or "").
		storage = SUBPROCESS_CAST(char*, malloc(len + 1));
		argv = SUBPROCESS_CAST(char**, malloc((len / 2 + 2) * sizeof(char*)));
		if (!storage || !argv) {
			free(storage);
			free(argv);
			return -1;
		}

		d = storage;
		for (;;) {
			while (*p == ' ' || *p == '\t') {
				p++;
			}
			if ('\0' == *p) {
				break;
			}

			argv[argc++] = d;
			quoted = 0;
			for (;;) {
				if (subprocess_backslash == *p) {
					n = 0;
					while (subprocess_backslash == *p) {
						n++;
						p++;
					}
					if ('"' == *p) {
						for (k = 0; k < n / 2; k++) {
							*d++ = subprocess_backslash;
						}
						if (n % 2) {
							*d++ = '"';
							p++;
						}
					}
					else {
						for (k = 0; k < n; k++) {
							*d++ = subprocess_backslash;
						}
					}
				}
				else if ('"' == *p) {
					if (quoted && '"' == p[1]) {
						*d++ = '"';
						p += 2;
					}
					else {
						quoted = !quoted;
						p++;
					}
				}
				else if ('\0' == *p || (!quoted && (*p == ' ' || *p == '\t'))) {
					break;
				}
				else {
					*d++ = *p++;
				}
			}
			*d++ = '\0';
		}
		argv[argc] = SUBPROCESS_NULL;

		if (0 == argc) {
			free(storage);
			free(argv);
			return -1;
		}

		*out_argv = argv;
		*out_storage = storage;
		return 0;
	}
#endif

	int subprocess_create(char* commandLine, int options,
		struct subprocess_s* out_process) {
		return subprocess_create_ex(commandLine, options, SUBPROCESS_NULL,
			out_process);
	}

	int subprocess_create_ex(char* commandLine, int options,
		const char* const environment[],
		struct subprocess_s* out_process) {
		if (SUBPROCESS_NULL == out_process) {
			return -1;
		}
#if defined(_WIN32)
		int fd;
		void* rd = SUBPROCESS_NULL;
		void* wr = SUBPROCESS_NULL;
		subprocess_size_t len;
		int i;
		int j;
		unsigned long flags = 0;
		const unsigned long startFUseStdHandles = 0x00000100;
		const unsigned long handleFlagInherit = 0x00000001;
		const unsigned long createNoWindow = 0x08000000;
		struct subprocess_subprocess_information_s processInfo;
		struct subprocess_security_attributes_s saAttr = { sizeof(saAttr),
														  SUBPROCESS_NULL, 1 };
		char* used_environment = SUBPROCESS_NULL;
		struct subprocess_startup_info_s startInfo = { 0,
													  SUBPROCESS_NULL,
													  SUBPROCESS_NULL,
													  SUBPROCESS_NULL,
													  0,
													  0,
													  0,
													  0,
													  0,
													  0,
													  0,
													  0,
													  0,
													  0,
													  SUBPROCESS_NULL,
													  SUBPROCESS_NULL,
													  SUBPROCESS_NULL,
													  SUBPROCESS_NULL };

		startInfo.cb = sizeof(startInfo);
		startInfo.dwFlags = startFUseStdHandles;

		out_process->stdin_file = SUBPROCESS_NULL;
		out_process->stdout_file = SUBPROCESS_NULL;
		out_process->stderr_file = SUBPROCESS_NULL;
		out_process->hProcess = SUBPROCESS_NULL;
		out_process->hStdInput = SUBPROCESS_NULL;
		out_process->hEventOutput = SUBPROCESS_NULL;
		out_process->hEventError = SUBPROCESS_NULL;
		out_process->alive = 0;

		if (subprocess_option_no_window == (options & subprocess_option_no_window)) {
			flags |= createNoWindow;
		}

		if (subprocess_option_inherit_environment !=
			(options & subprocess_option_inherit_environment)) {
			if (SUBPROCESS_NULL != environment) {
				// We always end with two null terminators.
				len = 2;

				for (i = 0; environment[i]; i++) {
					for (j = 0; '\0' != environment[i][j]; j++) {
						len++;
					}

					// For the null terminator too.
					len++;
				}

				used_environment = SUBPROCESS_CAST(char*, _alloca(len));

				// Re-use len for the insertion position
				len = 0;

				for (i = 0; environment[i]; i++) {
					for (j = 0; '\0' != environment[i][j]; j++) {
						used_environment[len++] = environment[i][j];
					}

					used_environment[len++] = '\0';
				}

				// End with the two null terminators.
				used_environment[len++] = '\0';
				used_environment[len++] = '\0';
			}
			else {
				used_environment = SUBPROCESS_CAST(char*, _alloca(2));
				used_environment[0] = '\0';
				used_environment[1] = '\0';
			}
		}
		else {
			if (SUBPROCESS_NULL != environment) {
				return -1;
			}
		}

		// Every resource acquired below is owned either by a local (rd, wr), by
		// startInfo (child ends of the pipes) or by out_process (parent ends and
		// events), so that the failure path can release all of them.
		if (!CreatePipe(&rd, &wr, SUBPROCESS_PTR_CAST(LPSECURITY_ATTRIBUTES, &saAttr),
			0)) {
			rd = SUBPROCESS_NULL;
			wr = SUBPROCESS_NULL;
			goto fail;
		}

		startInfo.hStdInput = rd;
		rd = SUBPROCESS_NULL;

		if (!SetHandleInformation(wr, handleFlagInherit, 0)) {
			goto fail;
		}

		fd = _open_osfhandle(SUBPROCESS_PTR_CAST(subprocess_intptr_t, wr), 0);
		if (-1 == fd) {
			goto fail;
		}
		wr = SUBPROCESS_NULL; // now owned by fd

		out_process->stdin_file = _fdopen(fd, "wb");
		if (SUBPROCESS_NULL == out_process->stdin_file) {
			_close(fd);
			goto fail;
		}

		if (options & subprocess_option_enable_async) {
			if (subprocess_create_named_pipe_helper(&rd, &wr)) {
				goto fail;
			}
		}
		else {
			if (!CreatePipe(&rd, &wr,
				SUBPROCESS_PTR_CAST(LPSECURITY_ATTRIBUTES, &saAttr), 0)) {
				rd = SUBPROCESS_NULL;
				wr = SUBPROCESS_NULL;
				goto fail;
			}
		}

		startInfo.hStdOutput = wr;
		wr = SUBPROCESS_NULL;

		if (!SetHandleInformation(rd, handleFlagInherit, 0)) {
			goto fail;
		}

		fd = _open_osfhandle(SUBPROCESS_PTR_CAST(subprocess_intptr_t, rd), 0);
		if (-1 == fd) {
			goto fail;
		}
		rd = SUBPROCESS_NULL; // now owned by fd

		out_process->stdout_file = _fdopen(fd, "rb");
		if (SUBPROCESS_NULL == out_process->stdout_file) {
			_close(fd);
			goto fail;
		}

		if (subprocess_option_combined_stdout_stderr ==
			(options & subprocess_option_combined_stdout_stderr)) {
			out_process->stderr_file = out_process->stdout_file;
			startInfo.hStdError = startInfo.hStdOutput;
		}
		else {
			if (options & subprocess_option_enable_async) {
				if (subprocess_create_named_pipe_helper(&rd, &wr)) {
					goto fail;
				}
			}
			else {
				if (!CreatePipe(&rd, &wr,
					SUBPROCESS_PTR_CAST(LPSECURITY_ATTRIBUTES, &saAttr), 0)) {
					rd = SUBPROCESS_NULL;
					wr = SUBPROCESS_NULL;
					goto fail;
				}
			}

			startInfo.hStdError = wr;
			wr = SUBPROCESS_NULL;

			if (!SetHandleInformation(rd, handleFlagInherit, 0)) {
				goto fail;
			}

			fd = _open_osfhandle(SUBPROCESS_PTR_CAST(subprocess_intptr_t, rd), 0);
			if (-1 == fd) {
				goto fail;
			}
			rd = SUBPROCESS_NULL; // now owned by fd

			out_process->stderr_file = _fdopen(fd, "rb");
			if (SUBPROCESS_NULL == out_process->stderr_file) {
				_close(fd);
				goto fail;
			}
		}

		if (options & subprocess_option_enable_async) {
			out_process->hEventOutput =
				CreateEventA(SUBPROCESS_PTR_CAST(LPSECURITY_ATTRIBUTES, &saAttr), TRUE, FALSE,
					SUBPROCESS_NULL);
			out_process->hEventError =
				CreateEventA(SUBPROCESS_PTR_CAST(LPSECURITY_ATTRIBUTES, &saAttr), TRUE, FALSE,
					SUBPROCESS_NULL);
			if (SUBPROCESS_NULL == out_process->hEventOutput ||
				SUBPROCESS_NULL == out_process->hEventError) {
				goto fail;
			}
		}

		if (!CreateProcessA(
			SUBPROCESS_NULL,
			commandLine,		 // command line
			SUBPROCESS_NULL,     // process security attributes
			SUBPROCESS_NULL,     // primary thread security attributes
			1,                   // handles are inherited
			flags,               // creation flags
			used_environment,    // used environment
			SUBPROCESS_NULL,     // use parent's current directory
			SUBPROCESS_PTR_CAST(LPSTARTUPINFOA, &startInfo), // STARTUPINFO pointer
			SUBPROCESS_PTR_CAST(LPPROCESS_INFORMATION, &processInfo))) {
			goto fail;
		}

		out_process->hProcess = processInfo.hProcess;

		out_process->hStdInput = startInfo.hStdInput;

		// We don't need the handle of the primary thread in the called process.
		CloseHandle(processInfo.hThread);

		if (SUBPROCESS_NULL != startInfo.hStdOutput) {
			CloseHandle(startInfo.hStdOutput);

			if (startInfo.hStdError != startInfo.hStdOutput) {
				CloseHandle(startInfo.hStdError);
			}
		}

		out_process->alive = 1;

		return processInfo.dwProcessId;

	fail:
		if (rd) {
			CloseHandle(rd);
		}
		if (wr) {
			CloseHandle(wr);
		}
		if (startInfo.hStdInput) {
			CloseHandle(startInfo.hStdInput);
		}
		if (startInfo.hStdOutput) {
			CloseHandle(startInfo.hStdOutput);
		}
		if (startInfo.hStdError && startInfo.hStdError != startInfo.hStdOutput) {
			CloseHandle(startInfo.hStdError);
		}
		if (out_process->stdin_file) {
			fclose(out_process->stdin_file);
		}
		if (out_process->stdout_file) {
			fclose(out_process->stdout_file);
		}
		if (out_process->stderr_file &&
			out_process->stderr_file != out_process->stdout_file) {
			fclose(out_process->stderr_file);
		}
		if (out_process->hEventOutput) {
			CloseHandle(out_process->hEventOutput);
		}
		if (out_process->hEventError) {
			CloseHandle(out_process->hEventError);
		}
		out_process->stdin_file = SUBPROCESS_NULL;
		out_process->stdout_file = SUBPROCESS_NULL;
		out_process->stderr_file = SUBPROCESS_NULL;
		out_process->hEventOutput = SUBPROCESS_NULL;
		out_process->hEventError = SUBPROCESS_NULL;
		return -1;
#else
		int stdinfd[2] = { -1, -1 };
		int stdoutfd[2] = { -1, -1 };
		int stderrfd[2] = { -1, -1 };
		int actions_initialized = 0;
		int k;
		int fd, fd_flags;
		pid_t child;
		extern char** environ;
		char* const empty_environment[1] = { SUBPROCESS_NULL };
		posix_spawn_file_actions_t actions;
		char* const* used_environment;
		char** argv = SUBPROCESS_NULL;
		char* argv_storage = SUBPROCESS_NULL;

		if (subprocess_option_inherit_environment ==
			(options & subprocess_option_inherit_environment)) {
			if (SUBPROCESS_NULL != environment) {
				return -1;
			}
		}

		out_process->stdin_file = SUBPROCESS_NULL;
		out_process->stdout_file = SUBPROCESS_NULL;
		out_process->stderr_file = SUBPROCESS_NULL;
		out_process->child = 0;
		out_process->return_status = 0;
		out_process->alive = 0;

		if (0 != subprocess_split_command_line(commandLine, &argv, &argv_storage)) {
			goto fail;
		}

		if (0 != pipe(stdinfd)) {
			stdinfd[0] = stdinfd[1] = -1;
			goto fail;
		}

		if (0 != pipe(stdoutfd)) {
			stdoutfd[0] = stdoutfd[1] = -1;
			goto fail;
		}

		if (subprocess_option_combined_stdout_stderr !=
			(options & subprocess_option_combined_stdout_stderr)) {
			if (0 != pipe(stderrfd)) {
				stderrfd[0] = stderrfd[1] = -1;
				goto fail;
			}
		}

		if (environment) {
#ifdef __clang__
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wcast-qual"
#pragma clang diagnostic ignored "-Wold-style-cast"
#endif
			used_environment = SUBPROCESS_CONST_CAST(char* const*, environment);
#ifdef __clang__
#pragma clang diagnostic pop
#endif
		}
		else if (subprocess_option_inherit_environment ==
			(options & subprocess_option_inherit_environment)) {
			used_environment = environ;
		}
		else {
			used_environment = empty_environment;
		}

		if (0 != posix_spawn_file_actions_init(&actions)) {
			goto fail;
		}
		actions_initialized = 1;

		// Close the stdin write end
		if (0 != posix_spawn_file_actions_addclose(&actions, stdinfd[1])) {
			goto fail;
		}

		// Map the read end to stdin
		if (0 !=
			posix_spawn_file_actions_adddup2(&actions, stdinfd[0], STDIN_FILENO)) {
			goto fail;
		}

		// Close the stdout read end
		if (0 != posix_spawn_file_actions_addclose(&actions, stdoutfd[0])) {
			goto fail;
		}

		// Map the write end to stdout
		if (0 !=
			posix_spawn_file_actions_adddup2(&actions, stdoutfd[1], STDOUT_FILENO)) {
			goto fail;
		}

		if (subprocess_option_combined_stdout_stderr ==
			(options & subprocess_option_combined_stdout_stderr)) {
			if (0 != posix_spawn_file_actions_adddup2(&actions, STDOUT_FILENO,
				STDERR_FILENO)) {
				goto fail;
			}
		}
		else {
			// Close the stderr read end
			if (0 != posix_spawn_file_actions_addclose(&actions, stderrfd[0])) {
				goto fail;
			}
			// Map the write end to stdout
			if (0 != posix_spawn_file_actions_adddup2(&actions, stderrfd[1],
				STDERR_FILENO)) {
				goto fail;
			}
		}

#ifdef __clang__
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wcast-qual"
#pragma clang diagnostic ignored "-Wold-style-cast"
#endif
		if (subprocess_option_search_user_path ==
			(options & subprocess_option_search_user_path)) {
			if (0 != posix_spawnp(&child, argv[0], &actions, SUBPROCESS_NULL,
				argv,
				used_environment)) {
				goto fail;
			}
		}
		else {
			if (0 != posix_spawn(&child, argv[0], &actions, SUBPROCESS_NULL,
				argv,
				used_environment)) {
				goto fail;
			}
		}
#ifdef __clang__
#pragma clang diagnostic pop
#endif

		// The child is running from here on: hand the parent ends over.
		// Close the stdin read end
		close(stdinfd[0]);
		stdinfd[0] = -1;
		// Store the stdin write end
		out_process->stdin_file = fdopen(stdinfd[1], "wb");
		if (out_process->stdin_file) {
			stdinfd[1] = -1;
		}

		// Close the stdout write end
		close(stdoutfd[1]);
		stdoutfd[1] = -1;
		// Store the stdout read end
		out_process->stdout_file = fdopen(stdoutfd[0], "rb");
		if (out_process->stdout_file) {
			stdoutfd[0] = -1;
			// Set non blocking if we are async
			if (options & subprocess_option_enable_async) {
				fd = fileno(out_process->stdout_file);
				fd_flags = fcntl(fd, F_GETFL, 0);
				fcntl(fd, F_SETFL, fd_flags | O_NONBLOCK);
			}
		}

		if (subprocess_option_combined_stdout_stderr ==
			(options & subprocess_option_combined_stdout_stderr)) {
			out_process->stderr_file = out_process->stdout_file;
		}
		else {
			// Close the stderr write end
			close(stderrfd[1]);
			stderrfd[1] = -1;
			// Store the stderr read end
			out_process->stderr_file = fdopen(stderrfd[0], "rb");
			if (out_process->stderr_file) {
				stderrfd[0] = -1;
				// Set non blocking if we are async
				if (options & subprocess_option_enable_async) {
					fd = fileno(out_process->stderr_file);
					fd_flags = fcntl(fd, F_GETFL, 0);
					fcntl(fd, F_SETFL, fd_flags | O_NONBLOCK);
				}
			}
		}

		if (stdinfd[1] != -1 || stdoutfd[0] != -1 || stderrfd[0] != -1) {
			// fdopen failed: the child cannot be talked to, stop it and clean up
			kill(child, 9);
			waitpid(child, SUBPROCESS_NULL, 0);
			goto fail;
		}

		// Store the child's pid
		out_process->child = child;

		out_process->alive = 1;

		posix_spawn_file_actions_destroy(&actions);
		free(argv);
		free(argv_storage);
		return (int)child;

	fail:
		free(argv);
		free(argv_storage);
		if (actions_initialized) {
			posix_spawn_file_actions_destroy(&actions);
		}
		for (k = 0; k < 2; k++) {
			if (stdinfd[k] != -1) {
				close(stdinfd[k]);
			}
			if (stdoutfd[k] != -1) {
				close(stdoutfd[k]);
			}
			if (stderrfd[k] != -1) {
				close(stderrfd[k]);
			}
		}
		if (out_process->stdin_file) {
			fclose(out_process->stdin_file);
		}
		if (out_process->stdout_file) {
			fclose(out_process->stdout_file);
		}
		if (out_process->stderr_file &&
			out_process->stderr_file != out_process->stdout_file) {
			fclose(out_process->stderr_file);
		}
		out_process->stdin_file = SUBPROCESS_NULL;
		out_process->stdout_file = SUBPROCESS_NULL;
		out_process->stderr_file = SUBPROCESS_NULL;
		return -1;
#endif
	}

	FILE* subprocess_stdin(struct subprocess_s* process) {
		return process->stdin_file;
	}

	FILE* subprocess_stdout(struct subprocess_s* process) {
		return process->stdout_file;
	}

	FILE* subprocess_stderr(struct subprocess_s* process) {
		if (process->stdout_file != process->stderr_file) {
			return process->stderr_file;
		}
		else {
			return SUBPROCESS_NULL;
		}
	}

	int subprocess_join(struct subprocess_s* process,
		int* out_return_code) {
#if defined(_WIN32)
		const unsigned long infinite = 0xFFFFFFFF;

		if (process->stdin_file) {
			fclose(process->stdin_file);
			process->stdin_file = SUBPROCESS_NULL;
		}

		if (process->hStdInput) {
			CloseHandle(process->hStdInput);
			process->hStdInput = SUBPROCESS_NULL;
		}

		WaitForSingleObject(process->hProcess, infinite);

		if (out_return_code) {
			if (!GetExitCodeProcess(
				process->hProcess,
				SUBPROCESS_PTR_CAST(unsigned long*, out_return_code))) {
				return -1;
			}
		}

		process->alive = 0;

		return 0;
#else
		int status;

		if (process->stdin_file) {
			fclose(process->stdin_file);
			process->stdin_file = SUBPROCESS_NULL;
		}

		if (process->child) {
			if (process->child != waitpid(process->child, &status, 0)) {
				return -1;
			}

			process->child = 0;

			if (WIFEXITED(status)) {
				process->return_status = WEXITSTATUS(status);
			}
			else {
				process->return_status = EXIT_FAILURE;
			}

			process->alive = 0;
		}

		if (out_return_code) {
			*out_return_code = process->return_status;
		}

		return 0;
#endif
	}

	int subprocess_destroy(struct subprocess_s* process) {
		if (process->stdin_file) {
			fclose(process->stdin_file);
			process->stdin_file = SUBPROCESS_NULL;
		}

		if (process->stdout_file) {
			fclose(process->stdout_file);

			if (process->stdout_file != process->stderr_file) {
				fclose(process->stderr_file);
			}

			process->stdout_file = SUBPROCESS_NULL;
			process->stderr_file = SUBPROCESS_NULL;
		}

#if defined(_WIN32)
		if (process->hProcess) {
			CloseHandle(process->hProcess);
			process->hProcess = SUBPROCESS_NULL;

			if (process->hStdInput) {
				CloseHandle(process->hStdInput);
				process->hStdInput = SUBPROCESS_NULL;
			}

			if (process->hEventOutput) {
				CloseHandle(process->hEventOutput);
				process->hEventOutput = SUBPROCESS_NULL;
			}
			if (process->hEventError) {
				CloseHandle(process->hEventError);
				process->hEventError = SUBPROCESS_NULL;
			}
		}
#endif

		return 0;
	}

	int subprocess_terminate(struct subprocess_s* process) {
#if defined(_WIN32)
		unsigned int killed_process_exit_code;
		int success_terminate;
		int windows_call_result;

		killed_process_exit_code = 99;
		windows_call_result =
			TerminateProcess(process->hProcess, killed_process_exit_code);
		success_terminate = (windows_call_result == 0) ? 1 : 0;
		return success_terminate;
#else
		int result;
		result = kill(process->child, 9);
		return result;
#endif
	}

	unsigned subprocess_read_stdout(struct subprocess_s* process,
		char* const buffer, unsigned size) {
#if defined(_WIN32)
		void* handle;
		unsigned long bytes_read = 0;
		struct subprocess_overlapped_s overlapped = { 0, 0, {{0, 0}}, SUBPROCESS_NULL };
		overlapped.hEvent = process->hEventOutput;

		handle = SUBPROCESS_PTR_CAST(void*,
			_get_osfhandle(_fileno(process->stdout_file)));

		if (!ReadFile(handle, buffer, size, &bytes_read,
			SUBPROCESS_PTR_CAST(LPOVERLAPPED, &overlapped))) {
			const unsigned long errorIoPending = 997;
			unsigned long error = GetLastError();

			// Means we've got an async read!
			if (error == errorIoPending) {
				if (!GetOverlappedResult(handle,
					SUBPROCESS_PTR_CAST(LPOVERLAPPED, &overlapped),
					&bytes_read, 0)) {
					// No data yet: cancel the read. The cancellation is asynchronous
					// and the read may still complete meanwhile, writing to buffer and
					// overlapped, which live in the caller's frame. Wait until the
					// request is over, and keep the bytes if it completed after all.
					CancelIo(handle);
					bytes_read = 0;
					if (!GetOverlappedResult(handle,
						SUBPROCESS_PTR_CAST(LPOVERLAPPED, &overlapped),
						&bytes_read, 1)) {
						return 0;
					}
				}
			}
		}

		return SUBPROCESS_CAST(unsigned, bytes_read);
#else
		const int fd = fileno(process->stdout_file);
		const ssize_t bytes_read = read(fd, buffer, size);

		if (bytes_read < 0) {
			return 0;
		}

		return SUBPROCESS_CAST(unsigned, bytes_read);
#endif
	}

	unsigned subprocess_read_stderr(struct subprocess_s* process,
		char* const buffer, unsigned size) {
#if defined(_WIN32)
		void* handle;
		unsigned long bytes_read = 0;
		struct subprocess_overlapped_s overlapped = { 0, 0, {{0, 0}}, SUBPROCESS_NULL };
		overlapped.hEvent = process->hEventError;

		handle = SUBPROCESS_PTR_CAST(void*,
			_get_osfhandle(_fileno(process->stderr_file)));

		if (!ReadFile(handle, buffer, size, &bytes_read,
			SUBPROCESS_PTR_CAST(LPOVERLAPPED, &overlapped))) {
			const unsigned long errorIoPending = 997;
			unsigned long error = GetLastError();

			// Means we've got an async read!
			if (error == errorIoPending) {
				if (!GetOverlappedResult(handle,
					SUBPROCESS_PTR_CAST(LPOVERLAPPED, &overlapped),
					&bytes_read, 0)) {
					// No data yet: cancel the read. The cancellation is asynchronous
					// and the read may still complete meanwhile, writing to buffer and
					// overlapped, which live in the caller's frame. Wait until the
					// request is over, and keep the bytes if it completed after all.
					CancelIo(handle);
					bytes_read = 0;
					if (!GetOverlappedResult(handle,
						SUBPROCESS_PTR_CAST(LPOVERLAPPED, &overlapped),
						&bytes_read, 1)) {
						return 0;
					}
				}
			}
		}

		return SUBPROCESS_CAST(unsigned, bytes_read);
#else
		const int fd = fileno(process->stderr_file);
		const ssize_t bytes_read = read(fd, buffer, size);

		if (bytes_read < 0) {
			return 0;
		}

		return SUBPROCESS_CAST(unsigned, bytes_read);
#endif
	}

	int subprocess_alive(struct subprocess_s* process) {
		int is_alive = SUBPROCESS_CAST(int, process->alive);

		if (!is_alive) {
			return 0;
		}
#if defined(_WIN32)
		{
			const unsigned long zero = 0x0;
			const unsigned long wait_object_0 = 0x00000000L;

			is_alive = wait_object_0 != WaitForSingleObject(process->hProcess, zero);
		}
#else
		{
			int status;
			is_alive = 0 == waitpid(process->child, &status, WNOHANG);

			// If the process was successfully waited on we need to cleanup now.
			if (!is_alive) {
				if (WIFEXITED(status)) {
					process->return_status = WEXITSTATUS(status);
				}
				else {
					process->return_status = EXIT_FAILURE;
				}

				// Since we've already successfully waited on the process, we need to wipe
				// the child now.
				process->child = 0;

				if (subprocess_join(process, SUBPROCESS_NULL)) {
					return -1;
				}
			}
		}
#endif

		if (!is_alive) {
			process->alive = 0;
		}

		return is_alive;
	}

	// Shared by subprocess_wait_stdout and subprocess_wait_stderr.
	static int subprocess_wait_file(FILE* file, int timeout_ms) {
		if (!file) {
			return -1;
		}

#if defined(_WIN32)
		{
			void* handle = SUBPROCESS_PTR_CAST(void*, _get_osfhandle(_fileno(file)));
			const ULONGLONG start = GetTickCount64();

			// The events of the overlapped reads are only meaningful while a read is
			// pending: check the pipe itself, without consuming data.
			for (;;) {
				unsigned long available = 0;

				if (!PeekNamedPipe(handle, SUBPROCESS_NULL, 0, SUBPROCESS_NULL,
					&available, SUBPROCESS_NULL)) {
					return -1; // ERROR_BROKEN_PIPE: end of the stream
				}
				if (available > 0) {
					return 1;
				}
				if (timeout_ms >= 0 &&
					GetTickCount64() - start >= SUBPROCESS_CAST(ULONGLONG, timeout_ms)) {
					return 0;
				}
				Sleep(1);
			}
		}
#else
		{
			struct pollfd pfd;
			int ret;
			int available = 0;

			pfd.fd = fileno(file);
			pfd.events = POLLIN;
			pfd.revents = 0;

			do {
				ret = poll(&pfd, 1, timeout_ms < 0 ? -1 : timeout_ms);
			} while (ret < 0 && EINTR == errno);

			if (ret == 0) {
				return 0;
			}
			if (ret < 0 || (pfd.revents & POLLNVAL)) {
				return -1;
			}
			// Readable means data or end of stream (POLLHUP, or POLLIN on some
			// systems): tell them apart without reading.
			if (0 != ioctl(pfd.fd, FIONREAD, &available)) {
				return -1;
			}
			return available > 0 ? 1 : -1;
		}
#endif
	}

	int subprocess_wait_stdout(struct subprocess_s* process, int timeout_ms) {
		if (!process) {
			return -1;
		}
		return subprocess_wait_file(process->stdout_file, timeout_ms);
	}

	int subprocess_wait_stderr(struct subprocess_s* process, int timeout_ms) {
		if (!process) {
			return -1;
		}
		return subprocess_wait_file(process->stderr_file, timeout_ms);
	}

	struct subprocess_s* subprocess_alloc(void) {
		return SUBPROCESS_CAST(struct subprocess_s*,
			calloc(1, sizeof(struct subprocess_s)));
	}

	void subprocess_free(struct subprocess_s* process) {
		free(process);
	}

	void subprocess_close_stdin(struct subprocess_s* process) {
		if (process && process->stdin_file) {
			fclose(process->stdin_file);
			process->stdin_file = SUBPROCESS_NULL;
		}
	}

	int subprocess_is_windows(void) {
#if defined(_WIN32)
		return 1;
#else
		return 0;
#endif
	}

	int subprocess_available(struct subprocess_s* process, int which) {
		FILE* file;

		if (!process) {
			return 0;
		}

		if (1 == which) {
			file = process->stdout_file;
		}
		else if (2 == which && process->stderr_file != process->stdout_file) {
			file = process->stderr_file;
		}
		else {
			return 0;
		}

		if (!file) {
			return 0;
		}

#if defined(_WIN32)
		{
			unsigned long available = 0;
			void* handle = SUBPROCESS_PTR_CAST(void*, _get_osfhandle(_fileno(file)));

			// Fails once the pipe is broken and empty, i.e. at the end of the stream.
			if (!PeekNamedPipe(handle, SUBPROCESS_NULL, 0, SUBPROCESS_NULL, &available,
				SUBPROCESS_NULL)) {
				return 0;
			}
			return available > 0x7FFFFFFF ? 0x7FFFFFFF : SUBPROCESS_CAST(int, available);
		}
#else
		{
			int available = 0;

			if (0 != ioctl(fileno(file), FIONREAD, &available)) {
				return 0;
			}
			return available;
		}
#endif
	}

	unsigned subprocess_read_wait(struct subprocess_s* process, int which,
		char* const buffer, unsigned size, int timeout_ms) {
		FILE* file;

		if (!process || !buffer || 0 == size) {
			return 0;
		}

		if (1 == which) {
			file = process->stdout_file;
		}
		else if (2 == which && process->stderr_file != process->stdout_file) {
			file = process->stderr_file;
		}
		else {
			return 0;
		}

		if (!file) {
			return 0;
		}

#if defined(_WIN32)
		{
			void* handle = SUBPROCESS_PTR_CAST(void*, _get_osfhandle(_fileno(file)));
			void* event = (1 == which) ? process->hEventOutput : process->hEventError;
			unsigned long bytes_read = 0;
			OVERLAPPED overlapped;

			if (!event) {
				return 0; // not an asynchronous process
			}

			memset(&overlapped, 0, sizeof(overlapped));
			overlapped.hEvent = event;

			// A read on a pipe completes as soon as some data is available.
			if (ReadFile(handle, buffer, size, &bytes_read, &overlapped)) {
				return SUBPROCESS_CAST(unsigned, bytes_read);
			}
			if (ERROR_IO_PENDING != GetLastError()) {
				return 0; // ERROR_BROKEN_PIPE: end of the stream
			}

			if (WAIT_OBJECT_0 != WaitForSingleObject(event,
				timeout_ms < 0 ? INFINITE : SUBPROCESS_CAST(unsigned long, timeout_ms))) {
				// Timeout: cancel the read. The cancellation is asynchronous and the
				// read may still complete meanwhile, writing to buffer and overlapped:
				// wait until the request is over, and keep the bytes if it completed.
				CancelIo(handle);
			}
			bytes_read = 0;
			if (!GetOverlappedResult(handle, &overlapped, &bytes_read, TRUE)) {
				return 0;
			}
			return SUBPROCESS_CAST(unsigned, bytes_read);
		}
#else
		{
			struct pollfd pfd;
			ssize_t bytes_read;
			int ret;

			pfd.fd = fileno(file);
			pfd.events = POLLIN;
			pfd.revents = 0;

			do {
				ret = poll(&pfd, 1, timeout_ms < 0 ? -1 : timeout_ms);
			} while (ret < 0 && EINTR == errno);

			// POLLHUP without data: read returns 0 at the end of the stream.
			if (ret <= 0 || 0 == (pfd.revents & (POLLIN | POLLHUP | POLLERR))) {
				return 0;
			}

			bytes_read = read(pfd.fd, buffer, size);
			if (bytes_read < 0) {
				return 0;
			}
			return SUBPROCESS_CAST(unsigned, bytes_read);
		}
#endif
	}

#if defined(__clang__)
#if __has_warning("-Wunsafe-buffer-usage")
#pragma clang diagnostic pop
#endif
#endif

#if defined(_WIN32)
	// https://docs.microsoft.com/en-us/windows/win32/api/synchapi/nf-synchapi-sleep
	extern void c_sleep(int milliseconds) {
		Sleep(milliseconds);
	}

#else

	// https://linux.die.net/man/3/usleep
	extern void c_sleep(int milliseconds)
	{
		int ierr = usleep(milliseconds * 1000);
	}

#endif
#ifdef __cplusplus
} // extern "C"
#endif