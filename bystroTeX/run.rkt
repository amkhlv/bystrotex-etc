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

;; HTML renderer used by the `bystrotex` command:
;;
;;     racket -l- bystroTeX/run [option ...] file.scrbl
;;
;; It accepts the subset of the `scribble` command-line options relevant to
;; HTML output, and renders with `bystro-fast-collect-mixin` (see below).

(require racket/class
         racket/cmdline
         scribble/render
         (prefix-in html: scribble/html-render)
         compiler/cm)

(provide bystro-fast-collect-mixin)

;; When collecting link targets, the HTML renderer calls
;; `path->collects-relative` on the output file, once for every part tag and
;; every target element (each page, label, elemtag ...).  That function
;; probes, for every suffix of the output path, whether the file belongs to
;; an installed collection: about 1700 failing `stat` calls (~16ms) each time,
;; and the result is not cached.  For a long multipage document this takes
;; most of the rendering time.  The output of BystroTeX is never inside a
;; collection, so the answer is always "no"; with the collection search
;; paths empty, the same answer comes immediately.  The parameterization is
;; limited to the two methods that record targets.
(define (bystro-fast-collect-mixin %)
  (class %
    (super-new)
    (define-syntax-rule (without-collection-search e)
      (parameterize ([current-library-collection-links '()]
                     [current-library-collection-paths '()])
        e))
    (define/override (collect-part-tags d ci number)
      (without-collection-search (super collect-part-tags d ci number)))
    (define/override (collect-target-element i ci)
      (without-collection-search (super collect-target-element i ci)))))

(define (run args)
  (define multi? #f)
  (define dest-dir #f)
  (define dest-name #f)
  (define style-file #f)
  (define style-extra-files '())
  (define prefix-file #f)
  (define extra-files '())
  (define doc-args '())
  (define quiet? #f)
  (define make? #f)
  (command-line
   #:program "bystrotex-render"
   #:argv args
   #:once-any
   [("--html") "generate HTML-format output file (the default)" (set! multi? #f)]
   [("--htmls") "generate HTML-format output directory" (set! multi? #t)]
   #:once-each
   [("--dest") dir "write output in <dir>" (set! dest-dir dir)]
   [("--dest-name") name "write output as <name>" (set! dest-name name)]
   [("--style") file "use given base .css file" (set! style-file file)]
   [("--prefix") file "use given .html prefix (for doctype)" (set! prefix-file file)]
   [("--quiet") "suppress output-file and undefined-tag reporting" (set! quiet? #t)]
   [("--make" "-y") "enable automatic update of compiled files" (set! make? #t)]
   #:multi
   [("++style") file "add given .css file after others"
    (set! style-extra-files (cons file style-extra-files))]
   [("++extra") file "add given file" (set! extra-files (cons file extra-files))]
   [("++arg") arg "add <arg> to current-command-line-arguments"
    (set! doc-args (cons arg doc-args))]
   #:args (file)
   (define doc
     (parameterize ([current-command-line-arguments (list->vector (reverse doc-args))]
                    [current-load/use-compiled
                     (if make?
                         (make-compilation-manager-load/use-compiled-handler)
                         (current-load/use-compiled))])
       (define mp `(file ,file))
       (if (module-declared? `(submod ,mp doc) #t)
           (dynamic-require `(submod ,mp doc) 'doc)
           (dynamic-require mp 'doc))))
   (define-values (base name dir?) (split-path file))
   (render (list doc)
           (list (or dest-name name))
           #:dest-dir dest-dir
           #:render-mixin
           (if multi?
               (lambda (%) (bystro-fast-collect-mixin
                            (html:render-multi-mixin (html:render-mixin %))))
               (lambda (%) (bystro-fast-collect-mixin (html:render-mixin %))))
           #:prefix-file prefix-file
           #:style-file style-file
           #:style-extra-files (reverse style-extra-files)
           #:extra-files (reverse extra-files)
           #:quiet? quiet?)))

(module+ main
  (run (current-command-line-arguments)))
