;;; Scene: Sorting by Height (Basic)  (port of Scenes/SortingHeightBasic.cs)

(library (scenes sorting-height-basic)
  (export make-sorting-height-basic)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-sorting-height-basic)
    (define-tags
      [conv-entry      bit "Conveyor entry"  output]
      [load            bit "Load"            output]
      [transf-right    bit "Transf. right"   output]
      [transf-left     bit "Transf. left"    output]
      [conveyor-right  bit "Conveyor right"  output]
      [conveyor-left   bit "Conveyor left"   output]
      [counter-display int "Counter"         output]
      [pallet-sensor   bit "Pallet sensor"   input]
      [low-sensor      bit "Low sensor"      input]
      [high-sensor     bit "High sensor"     input]
      [loaded          bit "Loaded"          input]
      [at-right-entry  bit "At right entry"  input]
      [at-left-entry   bit "At left entry"   input])

    (define rt-pallet-sensor (make-rtrig))
    (define rt-low-sensor (make-rtrig))
    (define rt-high-sensor (make-rtrig))
    (define rt-loaded (make-rtrig))
    (define rt-right-entry (make-rtrig))
    (define rt-left-entry (make-rtrig))

    (define load-mem #f)
    (define transfer-busy #f)
    (define transf-right-mem #f)
    (define transf-left-mem #f)
    (define conveyor-right-mem #f)
    (define conveyor-left-mem #f)
    (define send-left #f)
    (define counter 0)

    (set! conv-entry #f)
    (set! load #f)
    (set! transf-right #f)
    (set! transf-left #f)
    (set! conveyor-right #f)
    (set! conveyor-left #f)

    (lambda (elapsed-ms)
      (rtrig-clk! rt-pallet-sensor pallet-sensor)
      (rtrig-clk! rt-low-sensor low-sensor)
      (rtrig-clk! rt-high-sensor high-sensor)
      (rtrig-clk! rt-loaded loaded)
      (rtrig-clk! rt-right-entry at-right-entry)
      (rtrig-clk! rt-left-entry at-left-entry)

      ;; Entry conveyor
      (when (and (rtrig-q rt-pallet-sensor) (not transfer-busy))
        (set! load-mem #t))

      ;; Height measure
      (when (rtrig-q rt-low-sensor) (set! send-left #t))
      (when (rtrig-q rt-high-sensor) (set! send-left #f))

      ;; Transfer
      (when (rtrig-q rt-loaded)
        (set! load-mem #f)
        (if send-left
            (begin (set! transf-left-mem #t)
                   (set! conveyor-left-mem #t))
            (begin (set! transf-right-mem #t)
                   (set! conveyor-right-mem #t)))
        (set! transfer-busy #t))

      (when (rtrig-q rt-left-entry)
        (set! transf-left-mem #f)
        (when pallet-sensor (set! load-mem #t))
        (set! counter (+ counter 1))
        (set! counter-display counter))

      (when (rtrig-q rt-right-entry)
        (set! transf-right-mem #f)
        (when pallet-sensor (set! load-mem #t))
        (set! counter (+ counter 1))
        (set! counter-display counter))

      (set! conv-entry (or (not pallet-sensor) (and pallet-sensor load-mem)))
      (set! load load-mem)
      (set! transf-right transf-right-mem)
      (set! transf-left transf-left-mem)
      (set! conveyor-right conveyor-right-mem)
      (set! conveyor-left conveyor-left-mem))))
