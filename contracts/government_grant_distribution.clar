;; title: government_grant_distribution
;; version: 1.0.0
;; summary: Smart contract for Government Grant Distribution

;; Error codes
(define-constant ERR-NOT-FOUND (err u100))
(define-constant ERR-UNAUTHORIZED (err u101))
(define-constant ERR-INVALID-AMOUNT (err u102))
(define-constant ERR-GRANT-NOT-ACTIVE (err u103))
(define-constant ERR-ALREADY-CLAIMED (err u104))
(define-constant ERR-INSUFFICIENT-FUNDS (err u105))
(define-constant ERR-INVALID-DEADLINE (err u106))

;; Data structures
(define-map grants
  { grant-id: uint }
  {
    title: (string-ascii 256),
    description: (string-ascii 512),
    total-amount: uint,
    distributed-amount: uint,
    deadline: uint,
    created-by: principal,
    is-active: bool,
    created-at: uint,
    category: (string-ascii 64)
  }
)

(define-map applicants
  { grant-id: uint, applicant: principal }
  {
    amount-requested: uint,
    amount-approved: uint,
    status: (string-ascii 32),
    application-date: uint,
    claim-date: (optional uint),
    has-claimed: bool,
    proposal: (string-ascii 512)
  }
)

(define-map grant-administrators
  { admin: principal }
  { is-active: bool }
)

(define-data-var next-grant-id uint u1)
(define-data-var contract-owner principal tx-sender)
(define-data-var total-distributed uint u0)

;; Grant creation function
(define-public (create-grant
  (title (string-ascii 256))
  (description (string-ascii 512))
  (total-amount uint)
  (deadline uint)
  (category (string-ascii 64))
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-UNAUTHORIZED)
    (asserts! (> total-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (> deadline burn-block-height) ERR-INVALID-DEADLINE)
    
    (let ((grant-id (var-get next-grant-id)))
      (map-set grants
        { grant-id: grant-id }
        {
          title: title,
          description: description,
          total-amount: total-amount,
          distributed-amount: u0,
          deadline: deadline,
          created-by: tx-sender,
          is-active: true,
          created-at: burn-block-height,
          category: category
        }
      )
      (var-set next-grant-id (+ grant-id u1))
      (ok grant-id)
    )
  )
)

;; Submit grant application
(define-public (apply-for-grant
  (grant-id uint)
  (amount-requested uint)
  (proposal (string-ascii 512))
)
  (begin
    (let ((grant (map-get? grants { grant-id: grant-id })))
      (asserts! (is-some grant) ERR-NOT-FOUND)
      (asserts! (get is-active (unwrap-panic grant)) ERR-GRANT-NOT-ACTIVE)
      (asserts! (< burn-block-height (get deadline (unwrap-panic grant))) ERR-GRANT-NOT-ACTIVE)
      (asserts! (> amount-requested u0) ERR-INVALID-AMOUNT)
      (asserts! (<=
        amount-requested
        (-
          (get total-amount (unwrap-panic grant))
          (get distributed-amount (unwrap-panic grant))
        )
      ) ERR-INSUFFICIENT-FUNDS)
      
      (map-set applicants
        { grant-id: grant-id, applicant: tx-sender }
        {
          amount-requested: amount-requested,
          amount-approved: u0,
          status: "pending",
          application-date: burn-block-height,
          claim-date: none,
          has-claimed: false,
          proposal: proposal
        }
      )
      (ok true)
    )
  )
)

;; Approve grant application
(define-public (approve-application
  (grant-id uint)
  (applicant principal)
  (approved-amount uint)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-UNAUTHORIZED)
    (let ((application (map-get? applicants { grant-id: grant-id, applicant: applicant })))
      (asserts! (is-some application) ERR-NOT-FOUND)
      (asserts! (> approved-amount u0) ERR-INVALID-AMOUNT)
      
      (map-set applicants
        { grant-id: grant-id, applicant: applicant }
        (merge
          (unwrap-panic application)
          {
            amount-approved: approved-amount,
            status: "approved"
          }
        )
      )
      (ok true)
    )
  )
)

;; Claim approved grant
(define-public (claim-grant (grant-id uint))
  (begin
    (let (
      (application (map-get? applicants { grant-id: grant-id, applicant: tx-sender }))
      (grant (map-get? grants { grant-id: grant-id }))
    )
      (asserts! (is-some application) ERR-NOT-FOUND)
      (asserts! (is-some grant) ERR-NOT-FOUND)
      (asserts! (is-eq (get status (unwrap-panic application)) "approved") ERR-UNAUTHORIZED)
      (asserts! (not (get has-claimed (unwrap-panic application))) ERR-ALREADY-CLAIMED)
      
      (let ((approved-amount (get amount-approved (unwrap-panic application))))
        (map-set applicants
          { grant-id: grant-id, applicant: tx-sender }
          (merge
            (unwrap-panic application)
            {
              has-claimed: true,
              claim-date: (some burn-block-height),
              status: "claimed"
            }
          )
        )
        (map-set grants
          { grant-id: grant-id }
          (merge
            (unwrap-panic grant)
            {
              distributed-amount: (+ (get distributed-amount (unwrap-panic grant)) approved-amount)
            }
          )
        )
        (var-set total-distributed (+ (var-get total-distributed) approved-amount))
        (ok true)
      )
    )
  )
)

;; Deactivate grant
(define-public (deactivate-grant (grant-id uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-UNAUTHORIZED)
    (let ((grant (map-get? grants { grant-id: grant-id })))
      (asserts! (is-some grant) ERR-NOT-FOUND)
      
      (map-set grants
        { grant-id: grant-id }
        (merge (unwrap-panic grant) { is-active: false })
      )
      (ok true)
    )
  )
)

;; Read-only: Get grant details
(define-read-only (get-grant-details (grant-id uint))
  (map-get? grants { grant-id: grant-id })
)

;; Read-only: Get application details
(define-read-only (get-application-details (grant-id uint) (applicant principal))
  (map-get? applicants { grant-id: grant-id, applicant: applicant })
)

;; Read-only: Get total distributed amount
(define-read-only (get-total-distributed)
  (var-get total-distributed)
)

;; Read-only: Get next grant ID
(define-read-only (get-next-grant-id)
  (var-get next-grant-id)
)
