;;; Scene: Assembler  (port of Scenes/Assembler.cs)

(library (scenes assembler)
  (export make-assembler)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-assembler)
    (define-tags
      [lids-conveyor        bit "Lids conveyor"         output]
      [move-x               bit "Move X"                output]
      [move-z               bit "Move Z"                output]
      [grab                 bit "Grab"                  output]
      [bases-conveyor       bit "Bases conveyor"        output]
      [clamp-lid            bit "Clamp lid"             output]
      [pos-raise-lid        bit "Pos. raise (lids)"     output]
      [clamp-base           bit "Clamp base"            output]
      [pos-raise-base       bit "Pos. raise (bases)"    output]
      [counter              int "Counter"               output]
      [lid-at-place         bit "Lid at place"          input]
      [base-at-place        bit "Base at place"         input]
      [part-leaving         bit "Part leaving"          input]
      [item-detected        bit "Item detected"         input]
      [moving-z             bit "Moving Z"              input]
      [moving-x             bit "Moving X"              input]
      [lid-clamped          bit "Lid clamped"           input]
      [pos-at-limit-lids    bit "Pos. at limit (lids)"  input]
      [base-clamped         bit "Base clamped"          input]
      [pos-at-limit-bases   bit "Pos. at limit (bases)" input])

    (define ft-lid-at-place (make-ftrig))
    (define ft-base-at-place (make-ftrig))
    (define ft-moving-z (make-ftrig))
    (define ft-moving-x (make-ftrig))
    (define rt-mxmz (make-rtrig))
    (define ft-part-leaving (make-ftrig))

    (define state-lids 0)
    (define state-bases 0)

    (set! lids-conveyor #f)
    (set! bases-conveyor #t)
    (set! move-z #f)
    (set! move-x #f)
    (set! grab #f)
    (set! clamp-lid #f)
    (set! pos-raise-lid #f)
    (set! clamp-base #f)
    (set! pos-raise-base #f)
    (set! counter 0)

    (lambda (elapsed-ms)
      (ftrig-clk! ft-lid-at-place lid-at-place)
      (ftrig-clk! ft-moving-z moving-z)
      (ftrig-clk! ft-moving-x moving-x)
      (rtrig-clk! rt-mxmz (and moving-z moving-x))

      ;; Lids
      (case state-lids
        [(0) (set! lids-conveyor #t)
             (when (ftrig-q ft-lid-at-place) (set! state-lids 1))]
        [(1) (set! lids-conveyor #f)
             (set! clamp-lid #t)
             (when lid-clamped (set! state-lids 2))]
        [(2) (set! move-z #t)
             (when (ftrig-q ft-moving-z) (set! state-lids 3))]
        [(3) (when item-detected (set! state-lids 4))]
        [(4) (set! grab #t)
             (set! move-z #f)
             (set! clamp-lid #f)
             (when (ftrig-q ft-moving-z) (set! state-lids 5))]
        [(5) (set! move-x #t)
             (when (ftrig-q ft-moving-x) (set! state-lids 6))]
        [(6) (set! move-z #t)
             (when (ftrig-q ft-moving-z) (set! state-lids 7))]
        [(7) (set! grab #f)
             (set! move-z #f)
             (set! state-bases 2)
             (when (and (ftrig-q ft-moving-z) (not item-detected))
               (set! counter (+ counter 1))
               (set! state-lids 8))]
        [(8) (unless item-detected (set! state-lids 9))]
        [(9) (set! move-x #f)
             (when (ftrig-q ft-moving-x) (set! state-lids 0))])

      ;; Bases
      (ftrig-clk! ft-base-at-place base-at-place)
      (ftrig-clk! ft-part-leaving part-leaving)

      (case state-bases
        [(0) (set! bases-conveyor #t)
             (set! pos-raise-base #f)
             (when (ftrig-q ft-base-at-place) (set! state-bases 1))]
        [(1) (set! bases-conveyor #f)
             (set! clamp-base #t)]
        [(2) (set! bases-conveyor #t)
             (set! clamp-base #f)
             (set! pos-raise-base #t)
             (when (or (ftrig-q ft-part-leaving) base-at-place)
               (set! state-bases 0))]))))
