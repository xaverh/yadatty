;;;; Development environment for the Chicken program.
;;;;
;;;;   guix shell -m manifest.scm
;;;;
;;;; Guix's chicken package is CHICKEN 6. This program is written for
;;;; 5.4, so the compiler below is that release, built the same way Guix
;;;; used to build it.
;;;;
;;;; libghostty-vt is not in Guix, and the Zig here would be the wrong
;;;; minor version. Build the library with Zig 0.17, then point
;;;; PKG_CONFIG_PATH at its pkg-config directory before make.

(use-modules (gnu packages)
             (guix base32)
             (guix build-system gnu)
             (guix download)
             (guix gexp)
             (guix packages)
             (guix profiles)
             (guix search-paths)
             ((guix licenses) #:prefix license:))

(define chicken-5.4
  (package
    (name "chicken")
    (version "5.4.0")
    (source (origin
              (method url-fetch)
              (uri (string-append "https://code.call-cc.org/releases/"
                                  version "/chicken-" version ".tar.gz"))
              (sha256
               (base32
                "0pzcrnzkjw2sa44vy59wbygvlc3nva8zisprkdnvyrqi3jk4lp9w"))))
    (build-system gnu-build-system)
    (arguments
     (list
      ;; No configure script. Skip the test suite: this pin exists so
      ;; the environment has csc 5.4, not so Guix can certify CHICKEN.
      #:phases
      #~(modify-phases %standard-phases
          (delete 'configure)
          (delete 'check))
      #:make-flags
      #~(list "PLATFORM=linux"
              (string-append "PREFIX=" #$output)
              (string-append "VARDIR=" #$output "/var/lib"))
      ;; The makefile does not support parallel builds.
      #:parallel-build? #f))
    (native-search-paths
     (list (search-path-specification
            (variable "CHICKEN_REPOSITORY_PATH")
            ;; Binary compatibility version of CHICKEN 5.
            (files '("var/lib/chicken/11")))))
    ;; csc looks up gcc on PATH. Resolve the toolchain lazily; importing
    ;; (gnu packages commencement) from the top level cycles.
    (propagated-inputs
     (list (module-ref (resolve-interface '(gnu packages commencement))
                       'gcc-toolchain)))
    (home-page "https://www.call-cc.org/")
    (synopsis "Scheme compiler, version 5.4.0")
    (description
     "CHICKEN Scheme 5.4.0, the compiler yadatty is written against.")
    (license license:bsd-3)))

(packages->manifest
 (cons chicken-5.4
       (map specification->package
            '("make" "pkg-config" "mesa" "libx11"))))
