;;; Scene: Filling Tank  (port of Scenes/FillingTank.cs)

(library (scenes filling-tank)
  (export make-filling-tank)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-filling-tank)
    (define-tags
      [fill-valve        bit "Fill valve"      output]
      [discharge-valve   bit "Discharge valve" output]
      [fill-button       bit "Fill"            input]
      [discharge-button  bit "Discharge"       input]
      [filling-light     bit "Filling"         output]
      [discharging-light bit "Discharging"     output]
      [timer             int "Timer"           output])

    (define tof-fill (make-tof 8000))
    (define tof-disch (make-tof 8000))

    (set! fill-valve #f)
    (set! discharge-valve #f)
    (set! filling-light #f)
    (set! discharging-light #f)

    (lambda (elapsed-ms)
      ;; Fill
      (tof-in! tof-fill fill-button)
      (set! fill-valve (tof-q tof-fill))
      (set! filling-light (tof-q tof-fill))

      ;; Discharge
      (tof-in! tof-disch (not discharge-button))
      (set! discharge-valve (tof-q tof-disch))
      (set! discharging-light (tof-q tof-disch))

      ;; HMI
      (set! timer
        (if (tof-q tof-fill)
            (- 8 (quotient (tof-et tof-fill) 1000))
            (- 8 (quotient (tof-et tof-disch) 1000)))))))
