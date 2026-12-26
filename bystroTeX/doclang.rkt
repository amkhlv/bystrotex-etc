#lang racket/base
#|
Copyright 2026 Andrei Mikhailov

This file is part of bystroTeX.

bystroTeX is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

bystroTeX is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with bystroTeX.  If not, see <http://www.gnu.org/licenses/>.
|#

;; A drop-in replacement for `scribble/doclang` whose `#%module-begin`
;; expands a document in linear time.
;;
;; Scribble's own `doc-begin` processes the document body one top-level
;; form at a time, and at every step re-emits the whole list of forms
;; processed so far.  The cost of that grows quadratically with the number
;; of top-level forms (every @f{...}, @bold{...}, @page[...] is one), and
;; dominates the build time of long documents.
;;
;; Here every top-level form is partially expanded exactly once.  Forms that
;; are definitions, requires, provides, submodules etc. are left in the
;; module body; all other forms are stashed, already expanded, in a
;; compile-time table, and emitted at the end as one
;;     (define doc (post-process (decode (list e ...))))
;; This is the same code that `scribble/doclang` generates, so the document
;; is evaluated in the same way: all expressions run in order, after all
;; definitions.

(require scribble/decode
         (for-syntax racket/base syntax/kerncase))

(provide (except-out (all-from-out racket/base) #%module-begin)
         (rename-out [*module-begin #%module-begin]))

(begin-for-syntax
  ;; per-module key (an uninterned symbol) -> reversed list of expanded forms
  (define stash (make-hasheq))
  (define (stash! key e)
    (hash-set! stash key (cons (syntax-local-introduce e) (hash-ref stash key)))))

(define-syntax (*module-begin stx)
  (syntax-case stx ()
    [(_ id post-process (pre ...) body ...)
     (let ([key (string->uninterned-symbol "bystro-doc")])
       (hash-set! stash key '())
       (with-syntax ([key key])
         #'(#%module-begin
            (module configure-runtime racket/base
              (require scribble/base/lang/configure-runtime))
            (doc-form key body) ...
            (doc-finish key id post-process (pre ...)))))]))

(define-syntax (doc-form stx)
  (syntax-case stx ()
    [(_ key form)
     (string? (syntax-e #'form))
     (begin (stash! (syntax-e #'key) #'form) #'(begin))]
    [(_ key form)
     (let ([e (local-expand #'form 'module
                            (append (kernel-form-identifier-list)
                                    (syntax->list #'(provide require))))])
       (syntax-case e (begin)
         [(begin f ...) #'(begin (doc-form key f) ...)]
         [(hd . _)
          (and (identifier? #'hd)
               (ormap (lambda (kw) (free-identifier=? #'hd kw))
                      (syntax->list #'(require provide define-values define-syntaxes
                                       begin-for-syntax module module*
                                       #%require #%provide #%declare))))
          e]
         [_
          (begin
            (stash! (syntax-e #'key)
                    (with-syntax ([loc (datum->syntax #f 'loc #'form)])
                      #`(check-pre-part #,e (quote-syntax loc))))
            #'(begin))]))]))

(define-syntax (doc-finish stx)
  (syntax-case stx ()
    [(_ key id post-process (pre ...))
     (let ([exprs (map syntax-local-introduce
                       (reverse (hash-ref stash (syntax-e #'key))))])
       (hash-remove! stash (syntax-e #'key))
       (with-syntax ([(e ...) exprs])
         #'(begin
             (define id (post-process (decode (list pre ... e ...))))
             (provide id))))]))

(define (check-pre-part v loc-stx)
  (unless (pre-part? v)
    (error
     (format
      "~a: not valid in document body (need a pre-part for decode) in: ~e"
      (cond
        [(and (syntax-source loc-stx) (syntax-line loc-stx))
         (format "~a:~a:~a" (syntax-source loc-stx) (syntax-line loc-stx) (syntax-column loc-stx))]
        [(and (syntax-source loc-stx) (syntax-position loc-stx))
         (format "~a:::~a" (syntax-source loc-stx) (syntax-position loc-stx))]
        [else 'document])
      v)))
  v)
