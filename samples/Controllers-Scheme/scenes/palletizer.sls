;;; Scene: Palletizer  (port of Scenes/Palletizer.cs)

(library (scenes palletizer)
  (export make-palletizer)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-palletizer)
    (define-tags
      [pallet-feeder    bit "Pallet feeder"   output]
      [load-pallet      bit "Load pallet"     output]
      [elevator-up      bit "Elevator up"     output]
      [elevator-down    bit "Elevator down"   output]
      [move-to-limit    bit "Move to limit"   output]
      [warning-light    bit "Warning light"   output]
      [box-feeder       bit "Box feeder"      output]
      [load-belt        bit "Load belt"       output]
      [push             bit "Push"            output]
      [clamp            bit "Clamp"           output]
      [open-plate       bit "Open plate"      output]
      [exit-conveyor    bit "Exit conveyor"   output]
      [turn             bit "Turn"            output]
      [pallet-loaded    bit "Pallet loaded"   input]
      [pallet-at-entry  bit "Pallet at entry" input]
      [pallet-at-exit   bit "Pallet at exit"  input]
      [elevator-moving  bit "Elevator moving" input]
      [box-at-entry     bit "Box at entry"    input]
      [pusher-limit     bit "Pusher limit"    input]
      [clamped          bit "Clamped"         input]
      [plate-limit      bit "Plate limit"     input])

    (define loading-pallet #f)
    (define elevator-busy #f)
    (define do-layer #f)
    (define moving-to-layer 0)
    (define box-count 0)
    (define boxes-in-layer 0)
    (define palletizing-state 0)
    (define unloading-state 0)
    (define odd-even #f)

    (define ft-elevator-moving (make-ftrig))
    (define ft-at-entry (make-ftrig))
    (define rt-pusher-limit (make-rtrig))
    (define rt-plate-limit (make-rtrig))
    (define ft-pallet-at-exit (make-ftrig))
    (define ton-load-boxes (make-ton 2000))

    (set! pallet-feeder #f)
    (set! elevator-up #f)
    (set! elevator-down #f)
    (set! move-to-limit #f)
    (set! warning-light #f)
    (set! box-feeder #f)
    (set! load-belt #f)
    (set! push #f)
    (set! clamp #f)
    (set! open-plate #f)
    (set! do-layer #t)

    (lambda (elapsed-ms)
      (ftrig-clk! ft-elevator-moving elevator-moving)
      (ftrig-clk! ft-at-entry (not box-at-entry))
      (ftrig-clk! ft-pallet-at-exit (not pallet-at-exit))
      (rtrig-clk! rt-pusher-limit pusher-limit)
      (rtrig-clk! rt-plate-limit plate-limit)

      (when (and (not pallet-at-entry) (not elevator-busy))
        (set! loading-pallet #t))

      (when loading-pallet
        (set! pallet-feeder #t)
        (set! load-pallet #t)
        (set! warning-light #t)
        (when pallet-loaded
          (set! pallet-feeder #f)
          (set! load-pallet #f)
          (set! loading-pallet #f)
          (set! elevator-busy #t)
          (set! moving-to-layer 0)))

      (when elevator-busy
        (case moving-to-layer
          [(0) (set! elevator-down #f)
               (set! elevator-up #t)
               (set! move-to-limit #t)
               (when (ftrig-q ft-elevator-moving)
                 (set! elevator-up #f)
                 (set! move-to-limit #f))]
          [(3) (case unloading-state
                 [(0) (set! elevator-down #t)
                      (set! move-to-limit #t)
                      (when (ftrig-q ft-elevator-moving)
                        (set! warning-light #f)
                        (set! unloading-state 1))]
                 [(1) (set! load-pallet #t)
                      (set! exit-conveyor #t)
                      (when (ftrig-q ft-pallet-at-exit)
                        (set! load-pallet #f)
                        (set! exit-conveyor #f)
                        (set! unloading-state 0)
                        (set! elevator-busy #f)
                        (set! loading-pallet #t))])]))

      (when do-layer
        (case palletizing-state
          [(0) ;; load 3 boxes
               (set! load-belt #t)
               (when (ftrig-q ft-at-entry)
                 (set! open-plate #f)
                 (set! boxes-in-layer (+ boxes-in-layer 1))
                 (set! box-count (+ box-count 1)))
               (when (if odd-even
                         (or (= box-count 3) (= box-count 6))
                         (or (= box-count 2) (= box-count 6)))
                 (set! box-count 0)
                 (set! palletizing-state 1))]
          [(1) ;; wait
               (ton-in! ton-load-boxes #t)
               (when (ton-q ton-load-boxes)
                 (ton-in! ton-load-boxes #f)
                 (set! load-belt #f)
                 (set! palletizing-state 2))]
          [(2) ;; push
               (unless (= moving-to-layer 3)
                 (set! push #t)
                 (when (rtrig-q rt-pusher-limit)
                   (set! push #f)
                   (set! palletizing-state 3)))]
          [(3) (when (rtrig-q rt-pusher-limit)
                 (if (= boxes-in-layer 6)
                     (begin
                       (set! odd-even (not odd-even))
                       (set! palletizing-state 4))   ; 6 boxes: continue
                     (set! palletizing-state 0)))]   ; need more boxes: repeat
          [(4) ;; clamp
               (set! boxes-in-layer 0)
               (set! clamp #t)
               (when clamped (set! palletizing-state 5))]
          [(5) ;; drop
               (set! open-plate #t)
               (when (rtrig-q rt-plate-limit)
                 (set! clamp #f)
                 (set! moving-to-layer (+ moving-to-layer 1))
                 (set! palletizing-state (if (< moving-to-layer 3) 6 0)))]
          [(6) (set! elevator-up #f)
               (set! move-to-limit #f)
               (set! elevator-down #t)
               (when (ftrig-q ft-elevator-moving)
                 (set! elevator-down #f)
                 (set! open-plate #f)
                 (set! palletizing-state 0))]))

      (set! pallet-feeder (or pallet-at-entry loading-pallet))
      (set! box-feeder (or box-at-entry (= palletizing-state 0)))
      (set! turn odd-even))))
