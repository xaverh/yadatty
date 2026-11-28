;;;; Development environment for the Chicken program.
;;;;
;;;;   guix shell -m manifest.scm
;;;;
;;;; Guix's chicken package is CHICKEN 6, which this program is written
;;;; for. That package propagates gcc, and csc looks gcc up on PATH.
;;;;
;;;; libghostty-vt is not in Guix, and Guix's Zig is the wrong minor
;;;; version. Build the library with Zig 0.17, then point PKG_CONFIG_PATH
;;;; at its pkg-config directory before make.

(use-modules (guix profiles))

(specifications->manifest
 '("chicken"
   "make"
   "pkg-config"
   "mesa"
   "libx11"))
