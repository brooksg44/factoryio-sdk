;;; Scene: Sorting Station  (port of Scenes/SortingStation.cs)

(library (scenes sorting-station)
  (export make-sorting-station)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-sorting-station)
    (define-tags
      [entry-conveyor bit "Entry conveyor" output]
      [sorter-1-turn  bit "Sorter 1 turn"  output]
      [sorter-1-belt  bit "Sorter 1 belt"  output]
      [sorter-2-turn  bit "Sorter 2 turn"  output]
      [sorter-2-belt  bit "Sorter 2 belt"  output]
      [sorter-3-turn  bit "Sorter 3 turn"  output]
      [sorter-3-belt  bit "Sorter 3 belt"  output]
      [exit-conveyor  bit "Exit conveyor"  output]
      [vision-sensor  int "Vision sensor"  input]
      [at-exit        bit "At exit"        input])

    (define ft-at-exit (make-ftrig))
    (define feeder-state 0)
    (define sorter-state 0)

    ;; Drive the three sorters: `active` is 1, 2, 3 or #f for none.
    (define (sorters! active)
      (set! sorter-1-belt (eqv? active 1))
      (set! sorter-1-turn (eqv? active 1))
      (set! sorter-2-belt (eqv? active 2))
      (set! sorter-2-turn (eqv? active 2))
      (set! sorter-3-belt (eqv? active 3))
      (set! sorter-3-turn (eqv? active 3)))

    (set! entry-conveyor #f)
    (sorters! #f)
    (set! exit-conveyor #f)

    (lambda (elapsed-ms)
      (ftrig-clk! ft-at-exit (not at-exit))

      ;; Feeder
      (case feeder-state
        [(0) (set! entry-conveyor #t)
             (unless (= vision-sensor 0)
               (if (= sorter-state 0)
                   (begin
                     (set! sorter-state
                       (case vision-sensor
                         [(1) 1]         ; blue raw material
                         [(4) 2]         ; green raw material
                         [else 3]))      ; other
                     (set! feeder-state 1))
                   (set! entry-conveyor #f)))]
        [(1) (set! entry-conveyor #t)
             (when (= vision-sensor 0) (set! feeder-state 0))])

      ;; Sorters
      (case sorter-state
        [(0) (sorters! #f)
             (set! exit-conveyor #f)]
        [(1 2 3)
         (set! exit-conveyor #t)
         (sorters! sorter-state)
         (when (ftrig-q ft-at-exit) (set! sorter-state 0))]))))
