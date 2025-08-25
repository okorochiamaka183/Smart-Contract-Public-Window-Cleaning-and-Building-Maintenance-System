;; Building Maintenance Certification Contract
;; Manages licenses for janitorial and facility maintenance companies

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-CERT-NOT-FOUND (err u201))
(define-constant ERR-CERT-EXPIRED (err u202))
(define-constant ERR-INVALID-INPUT (err u203))
(define-constant ERR-CERT-EXISTS (err u204))
(define-constant ERR-INVALID-RATING (err u205))

;; Data Variables
(define-data-var next-cert-id uint u1)
(define-data-var total-certifications uint u0)

;; Data Maps
(define-map certifications
  { cert-id: uint }
  {
    company-name: (string-ascii 100),
    service-type: (string-ascii 50),
    issue-date: uint,
    expiry-date: uint,
    is-active: bool,
    quality-rating: uint,
    completed-jobs: uint
  }
)

(define-map company-certifications
  { company-name: (string-ascii 100) }
  { cert-ids: (list 10 uint) }
)

(define-map service-providers
  { service-type: (string-ascii 50) }
  { provider-count: uint }
)

;; Public Functions

;; Issue a new maintenance certification
(define-public (issue-certification (company-name (string-ascii 100)) (service-type (string-ascii 50)) (validity-days uint))
  (let
    (
      (cert-id (var-get next-cert-id))
      (current-block block-height)
      (expiry-block (+ current-block validity-days))
      (existing-certs (default-to (list) (get cert-ids (map-get? company-certifications { company-name: company-name }))))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> (len company-name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len service-type) u0) ERR-INVALID-INPUT)
    (asserts! (> validity-days u0) ERR-INVALID-INPUT)

    (map-set certifications
      { cert-id: cert-id }
      {
        company-name: company-name,
        service-type: service-type,
        issue-date: current-block,
        expiry-date: expiry-block,
        is-active: true,
        quality-rating: u5,
        completed-jobs: u0
      }
    )

    (map-set company-certifications
      { company-name: company-name }
      { cert-ids: (unwrap! (as-max-len? (append existing-certs cert-id) u10) ERR-INVALID-INPUT) }
    )

    (let
      (
        (current-providers (default-to { provider-count: u0 } (map-get? service-providers { service-type: service-type })))
      )
      (map-set service-providers
        { service-type: service-type }
        { provider-count: (+ (get provider-count current-providers) u1) }
      )
    )

    (var-set next-cert-id (+ cert-id u1))
    (var-set total-certifications (+ (var-get total-certifications) u1))

    (ok cert-id)
  )
)

;; Update quality rating
(define-public (update-quality-rating (cert-id uint) (rating uint))
  (let
    (
      (cert-data (unwrap! (map-get? certifications { cert-id: cert-id }) ERR-CERT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= rating u1) (<= rating u5)) ERR-INVALID-RATING)

    (map-set certifications
      { cert-id: cert-id }
      (merge cert-data { quality-rating: rating })
    )

    (ok rating)
  )
)

;; Record completed job
(define-public (record-completed-job (cert-id uint))
  (let
    (
      (cert-data (unwrap! (map-get? certifications { cert-id: cert-id }) ERR-CERT-NOT-FOUND))
      (current-jobs (get completed-jobs cert-data))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active cert-data) ERR-CERT-EXPIRED)

    (map-set certifications
      { cert-id: cert-id }
      (merge cert-data { completed-jobs: (+ current-jobs u1) })
    )

    (ok (+ current-jobs u1))
  )
)

;; Renew certification
(define-public (renew-certification (cert-id uint) (additional-days uint))
  (let
    (
      (cert-data (unwrap! (map-get? certifications { cert-id: cert-id }) ERR-CERT-NOT-FOUND))
      (current-expiry (get expiry-date cert-data))
      (new-expiry (+ current-expiry additional-days))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> additional-days u0) ERR-INVALID-INPUT)

    (map-set certifications
      { cert-id: cert-id }
      (merge cert-data { expiry-date: new-expiry, is-active: true })
    )

    (ok new-expiry)
  )
)

;; Suspend certification
(define-public (suspend-certification (cert-id uint))
  (let
    (
      (cert-data (unwrap! (map-get? certifications { cert-id: cert-id }) ERR-CERT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (map-set certifications
      { cert-id: cert-id }
      (merge cert-data { is-active: false })
    )

    (ok true)
  )
)

;; Read-only Functions

;; Get certification details
(define-read-only (get-certification (cert-id uint))
  (map-get? certifications { cert-id: cert-id })
)

;; Get company certifications
(define-read-only (get-company-certifications (company-name (string-ascii 100)))
  (map-get? company-certifications { company-name: company-name })
)

;; Check if certification is valid
(define-read-only (is-certification-valid (cert-id uint))
  (match (map-get? certifications { cert-id: cert-id })
    cert-data
      (and
        (get is-active cert-data)
        (> (get expiry-date cert-data) block-height)
      )
    false
  )
)

;; Get service provider count
(define-read-only (get-service-provider-count (service-type (string-ascii 50)))
  (default-to { provider-count: u0 } (map-get? service-providers { service-type: service-type }))
)

;; Get total certifications
(define-read-only (get-total-certifications)
  (var-get total-certifications)
)
