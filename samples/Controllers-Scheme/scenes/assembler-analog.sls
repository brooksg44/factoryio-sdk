;;; Scene: Assembler (Analog)  (port of Scenes/AssemblerAnalog.cs)

(library (scenes assembler-analog)
  (export make-assembler-analog)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-assembler-analog)
    (define-tags
      [lids-conveyor-1  bit   "Lids conveyor 1"  output]
      [lids-conveyor-2  bit   "Lids conveyor 2"  output]
      [stop-blade-1     bit   "Stop blade 1"     output]
      [bases-conveyor-1 bit   "Bases conveyor 1" output]
      [bases-conveyor-2 bit   "Bases conveyor 2" output]
      [stop-blade-2     bit   "Stop blade 2"     output]
      [set-x            float "Set X"            output]
      [set-z            float "Set Z"            output]
      [grab             bit   "Grab"             output]
      [counter          int   "Counter"          output]
      [lid-at-place     bit   "Lid at place"     input]
      [base-at-place    bit   "Base at place"    input]
      [part-leaving     bit   "Part leaving"     input]
      [item-detected    bit   "Item detected"    input]
      [position-x       float "X"                input]
      [position-z       float "Z"                input])

    (define rt-lid-at-place (make-rtrig))
    (define rt-base-at-place (make-rtrig))
    (define ft-part-leaving (make-ftrig))

    (define state-lids 0)
    (define state-bases 0)

    (define grab-timer (make-ton))
    (define watch-dog-timer (make-ton))

    (set! lids-conveyor-1 #f)
    (set! lids-conveyor-2 #f)
    (set! stop-blade-1 #f)
    (set! stop-blade-2 #f)
    (set! bases-conveyor-1 #t)
    (set! bases-conveyor-2 #t)
    (set! set-x 0)
    (set! set-z 0)
    (set! grab #f)
    (set! counter 0)

    (lambda (elapsed-ms)
      (rtrig-clk! rt-lid-at-place lid-at-place)

      (case state-lids
        [(0) (set! lids-conveyor-1 #t)
             (set! stop-blade-1 #t)
             (set! set-x 1.1)
             (when (rtrig-q rt-lid-at-place) (set! state-lids 1))]
        [(1) (set! lids-conveyor-1 #f)
             (set! set-z 9)
             (when item-detected
               (ton-pt-set! grab-timer 1000)
               (ton-in! grab-timer #t)
               (set! state-lids 2))]
        [(2) (set! grab #t)
             (when (ton-q grab-timer)
               (ton-in! grab-timer #f)
               (set! state-lids 3))]
        [(3) (set! set-z 0)
             (set! set-x 8.85)
             (when (> position-x 8.84)
               (ton-pt-set! watch-dog-timer 3000)
               (ton-in! watch-dog-timer #t)
               (set! state-lids 4))]
        [(4) (set! set-z 10)
             (set! stop-blade-2 #f)
             (ton-in! watch-dog-timer #t)
             (when (or (ton-q watch-dog-timer) (> position-z 8.4))
               (unless (ton-q watch-dog-timer)
                 (set! counter (+ counter 1)))
               (ton-in! watch-dog-timer #f)
               (set! state-lids 5))]
        [(5) (set! set-z 0)
             (set! set-x 0)
             (set! grab #f)
             (unless (= state-bases 0) (set! state-bases 2))
             (when (and (< position-x 0.1) (< position-z 0.1))
               (set! state-lids 0))])

      ;; Bases
      (rtrig-clk! rt-base-at-place base-at-place)
      (ftrig-clk! ft-part-leaving part-leaving)

      (case state-bases
        [(0) (set! bases-conveyor-1 #t)
             (set! bases-conveyor-2 #f)
             (set! stop-blade-2 #t)
             (when (rtrig-q rt-base-at-place) (set! state-bases 1))]
        [(1) (set! bases-conveyor-1 #f)]
        [(2) (set! stop-blade-2 #f)
             (set! bases-conveyor-1 #t)
             (set! bases-conveyor-2 #t)
             (when (ftrig-q ft-part-leaving) (set! state-bases 0))]))))
