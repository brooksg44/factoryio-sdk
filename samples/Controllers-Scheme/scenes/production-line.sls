;;; Scene: Production Line  (port of Scenes/ProductionLine.cs)

(library (scenes production-line)
  (export make-production-line)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-production-line)
    (define-tags
      [lids-raw-conveyor     bit "Lids raw conveyor"      output]
      [lids-center-start     bit "Lids center (start)"    output]
      [lids-counter          int "Lids counter"           output]
      [lids-exit-conveyor-1  bit "Lids exit conveyor 1"   output]
      [lids-exit-conveyor-2  bit "Lids exit conveyor 2"   output]
      [lids-at-entry         bit "Lids at entry"          input]
      [lids-center-busy      bit "Lids center (busy)"     input]
      [lids-center-running   bit "Lids center (running)"  input]
      [bases-raw-conveyor    bit "Bases raw conveyor"     output]
      [bases-center-start    bit "Bases center (start)"   output]
      [bases-counter         int "Bases counter"          output]
      [bases-exit-conveyor-1 bit "Bases exit conveyor 1"  output]
      [bases-exit-conveyor-2 bit "Bases exit conveyor 2"  output]
      [exit-conveyor         bit "Exit conveyor"          output]
      [bases-at-entry        bit "Bases at entry"         input]
      [bases-center-busy     bit "Bases center (busy)"    input]
      [bases-center-running  bit "Bases center (running)" input])

    (define ft-lids-at-entry (make-ftrig))
    (define ft-lids-center-busy (make-ftrig))
    (define ft-bases-at-entry (make-ftrig))
    (define ft-bases-center-busy (make-ftrig))

    (define feed-lid-material #t)
    (define feed-base-material #t)

    (set! lids-raw-conveyor #f)
    (set! lids-center-start #t)
    (set! bases-raw-conveyor #f)
    (set! bases-center-start #t)
    (set! lids-counter 0)
    (set! bases-counter 0)
    (set! lids-exit-conveyor-1 #t)
    (set! lids-exit-conveyor-2 #t)
    (set! bases-exit-conveyor-1 #t)
    (set! bases-exit-conveyor-2 #t)
    (set! exit-conveyor #t)

    (lambda (elapsed-ms)
      ;; Lids
      (ftrig-clk! ft-lids-at-entry (not lids-at-entry))
      (ftrig-clk! ft-lids-center-busy lids-center-busy)
      (when (ftrig-q ft-lids-at-entry)
        (set! feed-lid-material #f))
      (when (ftrig-q ft-lids-center-busy)
        (set! feed-lid-material #t)
        (set! lids-counter (+ lids-counter 1)))
      (set! lids-raw-conveyor (and feed-lid-material (not lids-center-busy)))

      ;; Bases
      (ftrig-clk! ft-bases-at-entry (not bases-at-entry))
      (ftrig-clk! ft-bases-center-busy bases-center-busy)
      (when (ftrig-q ft-bases-at-entry)
        (set! feed-base-material #f))
      (when (ftrig-q ft-bases-center-busy)
        (set! feed-base-material #t)
        (set! bases-counter (+ bases-counter 1)))
      (set! bases-raw-conveyor (and feed-base-material (not bases-center-busy))))))
