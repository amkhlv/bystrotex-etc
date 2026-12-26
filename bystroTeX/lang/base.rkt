#lang racket/base
;; The module language of `#lang bystroTeX`: the same as `#lang scribble/base`,
;; but with the linear-time `#%module-begin` from bystroTeX/doclang.
(require bystroTeX/doclang scribble/base)
(provide (all-from-out bystroTeX/doclang
                       scribble/base))
(module configure-runtime racket/base (require scribble/base/lang/configure-runtime))
