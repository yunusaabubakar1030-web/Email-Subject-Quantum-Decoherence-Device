;; re-re-re-prefix-normalizer
;; Standardizes chaos by adding random RE/FWD stacks to email subjects

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-unauthorized (err u100))
(define-constant err-invalid-subject (err u101))
(define-constant err-subject-too-long (err u102))
(define-constant err-not-found (err u103))
(define-constant err-already-exists (err u104))

;; Maximum lengths
(define-constant max-subject-length u500)
(define-constant max-prefix-depth u50)

;; Prefix types
(define-constant prefix-re "RE: ")
(define-constant prefix-fwd "FWD: ")
(define-constant prefix-re-lower "Re: ")
(define-constant prefix-fwd-lower "Fwd: ")

;; Data Variables
(define-data-var total-subjects uint u0)
(define-data-var total-prefix-operations uint u0)

;; Data Maps
(define-map subjects
  { subject-id: uint }
  {
    original-subject: (string-ascii 500),
    current-subject: (string-ascii 500),
    prefix-depth: uint,
    entropy-score: uint,
    owner: principal,
    created-at: uint,
    last-modified: uint
  }
)

(define-map prefix-history
  { subject-id: uint, operation-id: uint }
  {
    prefix-type: (string-ascii 10),
    applied-at: uint,
    depth-after: uint,
    entropy-after: uint
  }
)

(define-map user-subjects
  { owner: principal, index: uint }
  { subject-id: uint }
)

(define-map user-subject-count
  { owner: principal }
  { count: uint }
)

(define-map prefix-statistics
  { prefix-type: (string-ascii 10) }
  { usage-count: uint }
)

;; Private Functions

(define-private (calculate-entropy (subject (string-ascii 500)))
  (let
    (
      (length (len subject))
      (base-entropy (* length u2))
    )
    (+ base-entropy (mod length u100))
  )
)

(define-private (get-random-prefix (height uint) (nonce uint))
  (let
    (
      (random-val (mod (+ height nonce) u4))
    )
    (if (is-eq random-val u0)
      prefix-re
      (if (is-eq random-val u1)
        prefix-fwd
        (if (is-eq random-val u2)
          prefix-re-lower
          prefix-fwd-lower
        )
      )
    )
  )
)

(define-private (increment-prefix-stats (prefix (string-ascii 10)))
  (let
    (
      (current-stats (default-to { usage-count: u0 } (map-get? prefix-statistics { prefix-type: prefix })))
      (new-count (+ (get usage-count current-stats) u1))
    )
    (map-set prefix-statistics { prefix-type: prefix } { usage-count: new-count })
    true
  )
)

(define-private (record-prefix-operation (subject-id uint) (operation-id uint) (prefix (string-ascii 10)) (depth uint) (entropy uint) (height uint))
  (begin
    (map-set prefix-history
      { subject-id: subject-id, operation-id: operation-id }
      {
        prefix-type: prefix,
        applied-at: height,
        depth-after: depth,
        entropy-after: entropy
      }
    )
    true
  )
)

;; Public Functions

(define-public (register-subject (subject (string-ascii 500)))
  (let
    (
      (subject-id (+ (var-get total-subjects) u1))
      (subject-length (len subject))
      (initial-entropy (calculate-entropy subject))
      (sender tx-sender)
      (user-count (default-to { count: u0 } (map-get? user-subject-count { owner: sender })))
      (user-index (get count user-count))
      (current-height burn-block-height)
    )
    (asserts! (> subject-length u0) err-invalid-subject)
    (asserts! (<= subject-length max-subject-length) err-subject-too-long)
    
    (map-set subjects
      { subject-id: subject-id }
      {
        original-subject: subject,
        current-subject: subject,
        prefix-depth: u0,
        entropy-score: initial-entropy,
        owner: sender,
        created-at: current-height,
        last-modified: current-height
      }
    )
    
    (map-set user-subjects { owner: sender, index: user-index } { subject-id: subject-id })
    (map-set user-subject-count { owner: sender } { count: (+ user-index u1) })
    
    (var-set total-subjects subject-id)
    (ok subject-id)
  )
)

(define-public (add-prefix-stack (subject-id uint) (iterations uint))
  (let
    (
      (subject-data (unwrap! (map-get? subjects { subject-id: subject-id }) err-not-found))
      (current-depth (get prefix-depth subject-data))
      (current-height burn-block-height)
    )
    (asserts! (is-eq tx-sender (get owner subject-data)) err-unauthorized)
    (asserts! (<= (+ current-depth iterations) max-prefix-depth) err-subject-too-long)
    
    (fold apply-single-prefix
      (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10)
      { subject-id: subject-id, iterations: iterations, current-iter: u0, height: current-height }
    )
    
    (ok true)
  )
)

(define-private (apply-single-prefix (iter uint) (state { subject-id: uint, iterations: uint, current-iter: uint, height: uint }))
  (let
    (
      (subject-id (get subject-id state))
      (iterations (get iterations state))
      (current-iter (get current-iter state))
      (current-height (get height state))
    )
    (if (< current-iter iterations)
      (let
        (
          (subject-data (unwrap-panic (map-get? subjects { subject-id: subject-id })))
          (current-subject (get current-subject subject-data))
          (current-depth (get prefix-depth subject-data))
          (prefix (get-random-prefix current-height (+ subject-id current-iter)))
          (operation-id (+ (var-get total-prefix-operations) u1))
        )
        (let
          (
            (new-depth (+ current-depth u1))
            (new-entropy (calculate-entropy current-subject))
          )
          (map-set subjects
            { subject-id: subject-id }
            (merge subject-data {
              prefix-depth: new-depth,
              entropy-score: new-entropy,
              last-modified: current-height
            })
          )
          
          (increment-prefix-stats prefix)
          (record-prefix-operation subject-id operation-id prefix new-depth new-entropy current-height)
          (var-set total-prefix-operations operation-id)
          
          { subject-id: subject-id, iterations: iterations, current-iter: (+ current-iter u1), height: current-height }
        )
      )
      state
    )
  )
)

(define-public (normalize-chaos (subject-id uint))
  (let
    (
      (subject-data (unwrap! (map-get? subjects { subject-id: subject-id }) err-not-found))
      (random-iterations (+ (mod burn-block-height u5) u3))
    )
    (asserts! (is-eq tx-sender (get owner subject-data)) err-unauthorized)
    (add-prefix-stack subject-id random-iterations)
  )
)

;; Read-Only Functions

(define-read-only (get-subject (subject-id uint))
  (ok (unwrap! (map-get? subjects { subject-id: subject-id }) err-not-found))
)

(define-read-only (get-prefix-history (subject-id uint) (operation-id uint))
  (ok (unwrap! (map-get? prefix-history { subject-id: subject-id, operation-id: operation-id }) err-not-found))
)

(define-read-only (get-user-subject (owner principal) (index uint))
  (ok (unwrap! (map-get? user-subjects { owner: owner, index: index }) err-not-found))
)

(define-read-only (get-user-subject-count (owner principal))
  (ok (default-to { count: u0 } (map-get? user-subject-count { owner: owner })))
)

(define-read-only (get-prefix-stats (prefix (string-ascii 10)))
  (ok (default-to { usage-count: u0 } (map-get? prefix-statistics { prefix-type: prefix })))
)

(define-read-only (calculate-stack-depth (subject-id uint))
  (let
    (
      (subject-data (unwrap! (map-get? subjects { subject-id: subject-id }) err-not-found))
    )
    (ok (get prefix-depth subject-data))
  )
)

(define-read-only (measure-entropy (subject-id uint))
  (let
    (
      (subject-data (unwrap! (map-get? subjects { subject-id: subject-id }) err-not-found))
    )
    (ok (get entropy-score subject-data))
  )
)

(define-read-only (get-total-subjects)
  (ok (var-get total-subjects))
)

(define-read-only (get-total-operations)
  (ok (var-get total-prefix-operations))
)

(define-read-only (predict-next-prefix (subject-id uint) (current-height uint))
  (ok (get-random-prefix current-height subject-id))
)

