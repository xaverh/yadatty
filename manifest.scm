;;; Development environment for the Chicken program.
;;;
;;;   guix shell -m manifest.scm
;;;
;;; Guix's chicken package is CHICKEN 6, which this program is written
;;; for.  That package propagates gcc, and csc looks gcc up on PATH.
;;;
;;; libghostty-vt is not a Guix package.  Guix's Zig stops at 0.16, and
;;; the 1.0.2 release needs Zig 0.17, so this file builds the library
;;; with the upstream Zig 0.17.1 binary.  Zig is a native input of that
;;; build only.  It is not installed into the profile.

(use-modules (gnu packages)
             (guix base32)
             (guix build-system gnu)
             (guix download)
             (guix gexp)
             (guix packages)
             (guix profiles)
             (guix utils)
             ((guix licenses) #:prefix license:)
             (ice-9 match))

;;; Zig looks for its standard library in ../lib relative to bin/zig.
;;; The binary is static, so the build is unpack plus install.
(define (zig-0.17)
  (let* ((version "0.17.1")
         (system (%current-system))
         (archive (match system
                    ("x86_64-linux"
                     (cons "x86_64-linux"
                           "0ymix6kx49ka6lfpjxx9d1kajgg9x7kjqs7w1v70zzdw7hz8d09m"))
                    ("aarch64-linux"
                     (cons "aarch64-linux"
                           "15bpzv9iwypf43vww2dcks40wakndg53arldj4vl867b8rb6sm51"))
                    (_
                     (error "no Zig 0.17.1 binary for system" system)))))
    (package
      (name "zig")
      (version version)
      (source
       (origin
         (method url-fetch)
         (uri (string-append "https://ziglang.org/download/" version
                             "/zig-" (car archive) "-" version ".tar.xz"))
         (sha256 (base32 (cdr archive)))))
      (build-system gnu-build-system)
      (arguments
       (list
        #:tests? #f
        #:strip-binaries? #f             ;stripping this binary breaks it
        #:phases
        #~(modify-phases %standard-phases
            (delete 'configure)
            (delete 'build)
            ;; Leave the upstream tree alone, shebangs included.
            (delete 'patch-source-shebangs)
            (delete 'patch-generated-file-shebangs)
            (delete 'patch-shebangs)
            (replace 'install
              (lambda _
                (let ((bin (string-append #$output "/bin")))
                  (copy-recursively "lib" (string-append #$output "/lib"))
                  (install-file "zig" bin)
                  (chmod (string-append bin "/zig") #o755)))))))
      (supported-systems '("x86_64-linux" "aarch64-linux"))
      (home-page "https://ziglang.org")
      (synopsis "Zig 0.17.1 compiler as published upstream")
      (description
       "This is the statically linked Zig 0.17.1 compiler from
@uref{https://ziglang.org, ziglang.org}.  Guix packages Zig through 0.16
only, which cannot build libghostty-vt 1.0.2.  The binary is a build tool
for that library and is not part of the development profile.")
      (license license:expat))))

(define libghostty-vt
  (let* ((version "1.0.2")
         (deps-dir (string-append "../libghostty-vt-" version "-deps"))
         (deps
          (origin
            (method url-fetch)
            (uri (string-append
                  "https://release.files.ghostty.org/libghostty-vt/"
                  version "/libghostty-vt-" version "-deps.tar.gz"))
            (sha256
             (base32
              "0kfaz73n0zqd3rlzkmq88ahbd4s3vx6703dz2cgzgzc2xbdmcqf5")))))
    (package
      (name "libghostty-vt")
      (version version)
      (source
       (origin
         (method url-fetch)
         (uri (string-append
               "https://release.files.ghostty.org/libghostty-vt/"
               version "/libghostty-vt-" version ".tar.gz"))
         (sha256
          (base32
           "0glb01gx7zyzjdkp264m8v2h0531vrhnwsgjyjxsdwsp6f5gmjhx"))))
      (build-system gnu-build-system)
      (arguments
       (list
        #:tests? #f
        ;; assoc-ref is how (guix build zig-utils) still finds libc.
        #:modules '((guix build gnu-build-system)
                    (guix build utils)
                    (srfi srfi-1))
        #:phases
        #~(modify-phases %standard-phases
            (delete 'configure)
            (add-after 'unpack 'unpack-dependencies
              (lambda _
                ;; Sibling of the source directory.  That is the layout
                ;; --system consumes; see PACKAGING-LIBGHOSTTY.md.
                (invoke "tar" "--no-same-owner" "-C" ".." "-xzf" #$deps)))
            (replace 'build
              (lambda* (#:key inputs target #:allow-other-keys)
                (when target
                  (error "cross-compiling libghostty-vt is not supported"))
                (let ((libc (assoc-ref inputs "libc"))
                      (cache "/tmp/zig-cache")
                      (libc-file "/tmp/guix-zig-libc-paths"))
                  (unless libc
                    (error "gnu-build-system did not provide libc"))
                  ;; Zig 0.17 aborts when this cache already holds a
                  ;; fetched archive.  It must start empty, and it must
                  ;; not be the --system directory.
                  (mkdir-p cache)
                  (setenv "ZIG_GLOBAL_CACHE_DIR" cache)
                  (setenv "ZIG_LOCAL_CACHE_DIR" cache)
                  (setenv "CC" "gcc")
                  ;; Same file (guix build zig-utils) writes.
                  (call-with-output-file libc-file
                    (lambda (port)
                      (display
                       (string-append "\
include_dir=" libc "/include
sys_include_dir=" libc "/include
crt_dir=" libc "/lib
msvc_lib_dir=
kernel32_lib_dir=
gcc_dir=")
                       port)))
                  (setenv "ZIG_LIBC" libc-file)
                  (invoke "zig" "build"
                          "--prefix" #$output
                          "--prefix-lib-dir" "lib"
                          "--prefix-include-dir" "include"
                          "--system" #$deps-dir
                          "-Doptimize=ReleaseFast"
                          "-Dcpu=baseline"))))
            ;; zig build --prefix copied the files into the output.
            (delete 'install)
            ;; lld does not set RUNPATH.  libc and libm are both in the
            ;; glibc lib directory.
            (add-after 'build 'set-library-rpath
              (lambda* (#:key inputs #:allow-other-keys)
                (let ((libc (assoc-ref inputs "libc"))
                      (libs (find-files (string-append #$output "/lib")
                                        "^libghostty-vt\\.so")))
                  (when (null? libs)
                    (error "libghostty-vt shared library was not installed"))
                  (for-each (lambda (lib)
                              (invoke "patchelf" "--set-rpath"
                                      (string-append libc "/lib")
                                      lib))
                            libs)))))))
      (native-inputs
       (list (zig-0.17)
             (specification->package "patchelf")))
      (properties '((max-silent-time . 7200)))
      (supported-systems '("x86_64-linux" "aarch64-linux"))
      (home-page "https://ghostty.org")
      (synopsis "Ghostty terminal emulation library")
      (description
       "libghostty-vt is Ghostty's terminal emulation library, built from
the 1.0.2 release.  Link it with pkg-config.")
      (license license:expat))))

(packages->manifest
 (cons libghostty-vt
       (map specification->package
            '("chicken"
              "make"
              "pkg-config"
              "mesa"
              "libx11"))))
