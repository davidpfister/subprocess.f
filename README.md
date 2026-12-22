<!--! @mainpage -->
<h1 class="title">
    <span class="name">Subprocess.f</span>
    <br>
    <span class="text">Spawning processes seamlessly</span>
    <br>
    <span class="tagline">
    A crossplatform library to create, wait and redirect child processes.
    </span>
</h1>
<br>

<div class="actions">
    <div class="action">
        <a class="button medium brand" href="#autotoc_md2">Get Started</a>
    </div>
    <div class="action">
        <a class="button medium alt" href="topics.html">API</a>
    </div>
    <div class="action">
        <a class="button medium alt" href="https://github.com/davidpfister/subprocess.f" target="_blank" rel="noreferrer">View on GitHub</a>
    </div>
</div>


# Introduction
<!-- ABOUT THE PROJECT -->
## About the Project
<div style="text-align: center;">
  <img src="https://github.com/davidpfister/subprocess.f/blob/master/.dox/images/logo.png?raw=true" width="512" height="512">
</div>

This project aims at providing an easy and comprehensive API to spawn child processes in Fortran. <br>
The development of this repo is linked to the discussion on the Fortran discourse about the [Stdlib system interaction API](https://fortran-lang.discourse.group/t/stdlib-system-interaction-api-call-for-feedback/9037)

* [![fpm][fpm]][fpm-url]
* [![ifort][ifort]][ifort-url]
* [![gfortran][gfortran]][gfortran-url]

<!-- GETTING STARTED -->
## Installation

### Requirements

To build that library you need

- a Fortran 2008 compliant compiler, or better, a Fortran 2018 compliant compiler.

The following compilers are tested on the default branch of _subprocess.f_:

<center>

| Name |	Version	| Platform	| Architecture |
|:--:|:--:|:--:|:--:|
| GCC Fortran (MinGW) | 14 | Windows 11 | x86_64 |
| Intel oneAPI classic	| 2021.5	| Windows 11 |	x86_64 |
| Intel oneAPI classic	| 2021.13	| Windows 11 |	x86_64 |

</center>

- a preprocessor. The units tests of _subprocess.f_ use quite some preprocessor macros. It is known to work both with intel `fpp` and `cpp`.  
Unit test rely on the the files [`assertion.inc`](https://github.com/davidpfister/fortiche/tree/master/src/assertion) and [`app.inc`](https://github.com/davidpfister/fortiche/tree/master/src/app). 

The unit tests need no network access. They build small helper programs from `tests/TestData` with the Fortran compiler named by `FPM_FC`, else `FC`, else `gfortran`. That compiler must accept gfortran options and be on `PATH`.


#### Get the code
```bash
git clone https://github.com/davidpfister/subprocess.f
cd subprocess.f
```

#### Build with fpm

The repo is compatible with fpm projects. It can be build using _fpm_
```bash
fpm build
```

Building with ifort requires to specify the compiler name (gfortran by default)
```cmd
fpm build --compiler ifort
```
Alternatively, the compiler can be set using fpm environment variables.
```cmd
set FPM_FC=ifort
```

On Windows with MSYS2's gfortran, build from PowerShell, `cmd` or an MSYS2 MINGW64 shell. Git Bash puts Git's own `ucrt64\bin` first on `PATH`; it holds DLLs with the same names as MSYS2's (`libgcc_s_seh-1.dll`, `libstdc++-6.dll`, `zlib1.dll`, ...), built for another C runtime. The compiler then loads them and crashes with an *internal compiler error*. In Git Bash, put MSYS2 first:
```bash
export PATH="/c/msys64/mingw64/bin:$PATH"
```
Do not also prepend `C:\msys64\usr\bin`: its shell tools break fpm.

Besides the build command, several commands are also available:
```bash
@prettify
system codee format ./src
system fortitude check ./src --fix
option run --list

@clean
option clean --all

@rebuild
system rmdir /s /q build
option build --flag '-ffree-line-length-none'

@build
option build --flag '-ffree-line-length-none'

@test
options test --flag '-ffree-line-length-none'

@doc
system cd ./.dox & doxygen ./Doxyfile.in & cd ..
system powershell ./tools/Fix-Doxygen.ps1 -Path "./docs"
option run --list
```

The preprocessor settings are specified in the toml file.

```toml
[preprocess]
cpp.suffixes = ["F90", "f90"]
cpp.macros = ["_FPM"]

[features]
platform.windows.preprocess.cpp.macros = ["_WIN32"]

[profiles]
default = ["platform"]
```
The `_FPM` macro is used to differentiate the build when compiling with _fpm_ or _Visual Studio_. This is mostly present to adapt the hard coded paths that differs in both cases.

The library itself does not need any platform macro: it builds unchanged on Windows, Linux and macOS, also as a dependency of another project.
Only the unit tests use the `_WIN32` macro, which gfortran does not predefine. It is set on Windows by the `platform` feature, which requires _fpm_ 0.13 or later.

#### Build with Visual Studio 2019

The project was originally developed on Windows with Visual Studio 2019. The repo contains the solution file (_subprocess.f.sln_) to get you started with Visual Studio 2019. 
<!-- USAGE EXAMPLES -->
## Quick Start

The easiest way to invoke a subprocess is to call the `run` subroutine. 

```fortran
type(process) :: p

p = process('gfortran')
call p%run('hello_world.f90 -o hello_world')
...
```

The library is written in both functional and oop style meaning that most subroutine can be invoked both as as classical subroutine or attached procedures. For instance, the previous example would write as follows:

```fortran
type(process) :: p

p = process('gfortran')
call run(p, 'hello_world.f90', '-o hello_world')
...
```

The process can also run asynchronously by invoking the `runasync` procedure.

```fortran
type(process) :: p

p = process('gfortran')
call runasync(p, 'hello_world.f90', '-o hello_world')
!...
call wait(p)
...
```

### Copying processes

Copies of a `process` share the same child process: waiting for, reading from or killing any copy acts on that child, which is released (and terminated if still running) together with its last copy.

```fortran
type(process) :: p, q

p = process('gfortran')
call runasync(p, 'hello_world.f90', '-o hello_world')
q = p          ! q and p share the child
call wait(q)   ! p sees it as exited too
...
```

**User types holding a process need their own assignment.** For an intrinsic assignment such as `j2 = j1`, gfortran calls the assignment of the `process` component on a hidden temporary instead of `j2`. The child process and its handles are then never released (a leak, not a crash). Give the type a defined assignment that assigns the component itself; do the same in every type that contains such a type.

```fortran
type :: job
    type(process) :: p
    integer :: id = 0
contains
    procedure, pass(lhs) :: job_assign
    generic :: assignment(=) => job_assign
end type
...
impure elemental subroutine job_assign(lhs, rhs)
    class(job), intent(inout) :: lhs
    type(job), intent(in)     :: rhs

    lhs%p = rhs%p   ! the assignment of process, applied to the real component
    lhs%id = rhs%id
end subroutine
...
```

## Contributing

Contributions are what make the open source community such an amazing place to learn, inspire, and create. Any contributions you make are **greatly appreciated**. So, thank you for considering contributing to _benchmark.f_.
Please review and follow these [guidelines](https://github.com/davidpfister/subprocess.f/tree/master?tab=contributing-ov-file) to make the contribution process simple and effective for all involved. In return, the developers will help address your problem, evaluate changes, and guide you through your pull requests.

By contributing to _benchmark.f_, you certify that you own or are allowed to share the content of your contribution under the same license.
<!-- LICENSE -->
## License

Distributed under the MIT License.

[![Contributors][contributors-shield]][contributors-url]
[![Forks][forks-shield]][forks-url]
[![Stargazers][stars-shield]][stars-url]
[![Issues][issues-shield]][issues-url]
[![MIT License][license-shield]][license-url]

<!-- MARKDOWN LINKS & IMAGES -->
[contributors-shield]: https://img.shields.io/github/contributors/davidpfister/subprocess.f.svg?style=for-the-badge
[contributors-url]: https://github.com/davidpfister/subprocess.f/graphs/contributors
[forks-shield]: https://img.shields.io/github/forks/davidpfister/subprocess.f.svg?style=for-the-badge
[forks-url]: https://github.com/davidpfister/subprocess.f/network/members
[stars-shield]: https://img.shields.io/github/stars/davidpfister/subprocess.f.svg?style=for-the-badge
[stars-url]: https://github.com/davidpfister/subprocess.f/stargazers
[issues-shield]: https://img.shields.io/github/issues/davidpfister/subprocess.f.svg?style=for-the-badge
[issues-url]: https://github.com/davidpfister/subprocess.f/issues
[license-shield]: https://img.shields.io/github/license/davidpfister/subprocess.f.svg?style=for-the-badge
[license-url]: https://github.com/davidpfister/subprocess.f/master/LICENSE
[gfortran]: https://img.shields.io/badge/gfortran-000000?style=for-the-badge&logo=gnu&logoColor=white
[gfortran-url]: https://gcc.gnu.org/wiki/GFortran
[ifort]: https://img.shields.io/badge/ifort-000000?style=for-the-badge&logo=Intel&logoColor=61DAFB
[ifort-url]: https://www.intel.com/content/www/us/en/developer/tools/oneapi/fortran-compiler.html
[fpm]: https://img.shields.io/badge/fpm-000000?style=for-the-badge&logo=Fortran&logoColor=734F96
[fpm-url]: https://fpm.fortran-lang.org/
