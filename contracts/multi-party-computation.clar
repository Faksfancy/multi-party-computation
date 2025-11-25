;; Secure Multi-Party Computation Coordinator
;; Private computation with distributed trust

(define-constant orchestrator tx-sender)
(define-constant err-orchestrator-only (err u700))
(define-constant err-inactive (err u701))
(define-constant err-active (err u702))
(define-constant err-computation-missing (err u703))
(define-constant err-stake-low (err u704))
(define-constant err-participant-missing (err u705))
(define-constant err-share-invalid (err u706))
(define-constant err-name-empty (err u707))
(define-constant err-stake-zero (err u708))
(define-constant err-quorum-invalid (err u709))
(define-constant err-ref-invalid (err u710))
(define-constant err-reveal-failed (err u711))
(define-constant err-coordinator-match (err u712))
(define-constant err-phase-ended (err u713))

(define-data-var system-active bool false)
(define-data-var computation-counter uint u0)
(define-data-var share-counter uint u0)
(define-data-var trace-counter uint u0)

(define-map computations
  { computation-id: uint }
  {
    computation-name: (string-ascii 50),
    stake-pool: uint,
    required-stake: uint,
    quorum-threshold: uint,
    participants: (list 200 principal),
    computation-coordinator: principal,
    phase-duration: uint,
    initiated-at: uint
  }
)

(define-map secret-shares
  { share-id: uint }
  {
    computation-id: uint,
    contributor: principal,
    share-value: uint,
    reveal-status: (string-ascii 20),
    contributed-at: uint
  }
)

(define-map execution-trace
  { trace-id: uint }
  {
    operation: (string-ascii 20),
    computation-id: (optional uint),
    share-id: (optional uint),
    agent: (optional principal),
    data: (optional uint)
  }
)

(define-private (trace-operation (operation (string-ascii 20)) (computation-id (optional uint)) (share-id (optional uint)) (agent (optional principal)) (data (optional uint)))
  (let ((trace-id (+ (var-get trace-counter) u1)))
    (var-set trace-counter trace-id)
    (map-set execution-trace { trace-id: trace-id } 
      { operation: operation, computation-id: computation-id, share-id: share-id, agent: agent, data: data })
    trace-id
  )
)

(define-public (activate-system)
  (begin
    (asserts! (is-eq tx-sender orchestrator) err-orchestrator-only)
    (asserts! (not (var-get system-active)) err-active)
    (var-set system-active true)
    (trace-operation "activated" none none none none)
    (ok true)
  )
)

(define-public (initialize-computation (computation-name (string-ascii 50)) (required-stake uint) (quorum-threshold uint) (computation-coordinator principal) (phase-duration uint))
  (begin
    (asserts! (var-get system-active) err-inactive)
    (asserts! (> (len computation-name) u0) err-name-empty)
    (asserts! (> required-stake u0) err-stake-zero)
    (asserts! (> quorum-threshold u0) err-quorum-invalid)
    (asserts! (not (is-eq computation-coordinator tx-sender)) err-coordinator-match)
    (asserts! (> phase-duration u0) err-phase-ended)
    (let ((computation-id (+ (var-get computation-counter) u1)))
      (map-set computations { computation-id: computation-id } 
        { computation-name: computation-name, stake-pool: u0, required-stake: required-stake, 
          quorum-threshold: quorum-threshold, participants: (list), computation-coordinator: computation-coordinator, 
          phase-duration: phase-duration, initiated-at: block-height })
      (var-set computation-counter computation-id)
      (trace-operation "initialized" (some computation-id) none (some computation-coordinator) none)
      (ok computation-id)
    )
  )
)

(define-public (commit-stake (computation-id uint))
  (begin
    (asserts! (var-get system-active) err-inactive)
    (asserts! (<= computation-id (var-get computation-counter)) err-computation-missing)
    (let ((computation (unwrap! (map-get? computations { computation-id: computation-id }) err-computation-missing)))
      (asserts! (is-eq (stx-transfer? (get required-stake computation) tx-sender (as-contract tx-sender)) (ok true)) err-stake-low)
      (trace-operation "staked" (some computation-id) none (some tx-sender) none)
      (ok true)
    )
  )
)

(define-public (register-participant (computation-id uint) (participant principal))
  (begin
    (asserts! (var-get system-active) err-inactive)
    (asserts! (<= computation-id (var-get computation-counter)) err-computation-missing)
    (let ((computation (unwrap! (map-get? computations { computation-id: computation-id }) err-computation-missing)))
      (asserts! (is-eq tx-sender (get computation-coordinator computation)) err-orchestrator-only)
      (asserts! (not (is-eq participant tx-sender)) err-coordinator-match)
      (map-set computations { computation-id: computation-id } 
        (merge computation { stake-pool: (+ (get stake-pool computation) (get required-stake computation)), 
                            participants: (unwrap! (as-max-len? (append (get participants computation) participant) u200) err-computation-missing) }))
      (trace-operation "registered" (some computation-id) none (some participant) none)
      (ok true)
    )
  )
)

(define-public (contribute-share (computation-id uint) (share-value uint))
  (begin
    (asserts! (var-get system-active) err-inactive)
    (asserts! (<= computation-id (var-get computation-counter)) err-computation-missing)
    (let ((computation (unwrap! (map-get? computations { computation-id: computation-id }) err-computation-missing)) 
          (share-id (+ (var-get share-counter) u1)))
      (asserts! (is-some (index-of (get participants computation) tx-sender)) err-participant-missing)
      (asserts! (<= block-height (+ (get initiated-at computation) (get phase-duration computation))) err-phase-ended)
      (map-set secret-shares { share-id: share-id } 
        { computation-id: computation-id, contributor: tx-sender, share-value: share-value, 
          reveal-status: "committed", contributed-at: block-height })
      (var-set share-counter share-id)
      (trace-operation "share-added" (some computation-id) (some share-id) (some tx-sender) (some share-value))
      (ok share-id)
    )
  )
)

(define-public (finalize-share (share-id uint) (approve bool))
  (begin
    (asserts! (var-get system-active) err-inactive)
    (asserts! (<= share-id (var-get share-counter)) err-share-invalid)
    (let ((share (unwrap! (map-get? secret-shares { share-id: share-id }) err-share-invalid)) 
          (computation (unwrap! (map-get? computations { computation-id: (get computation-id share) }) err-computation-missing)))
      (asserts! (is-eq tx-sender (get computation-coordinator computation)) err-orchestrator-only)
      (asserts! (<= block-height (+ (get contributed-at share) (get phase-duration computation))) err-phase-ended)
      (if approve
        (begin
          (asserts! (>= (get stake-pool computation) (get share-value share)) err-stake-low)
          (map-set computations { computation-id: (get computation-id share) } 
            (merge computation { stake-pool: (- (get stake-pool computation) (get share-value share)) }))
          (unwrap! (as-contract (stx-transfer? (get share-value share) tx-sender (get contributor share))) err-stake-low)
          (map-set secret-shares { share-id: share-id } (merge share { reveal-status: "revealed" }))
          (trace-operation "revealed" (some (get computation-id share)) (some share-id) (some (get contributor share)) (some (get share-value share)))
        )
        (begin
          (map-set secret-shares { share-id: share-id } (merge share { reveal-status: "rejected" }))
          (trace-operation "rejected" (some (get computation-id share)) (some share-id) (some (get contributor share)) none)
        )
      )
      (ok true)
    )
  )
)

(define-public (rotate-coordinator (computation-id uint) (new-coordinator principal))
  (begin
    (asserts! (var-get system-active) err-inactive)
    (asserts! (<= computation-id (var-get computation-counter)) err-computation-missing)
    (asserts! (not (is-eq new-coordinator tx-sender)) err-coordinator-match)
    (let ((computation (unwrap! (map-get? computations { computation-id: computation-id }) err-computation-missing)))
      (asserts! (is-eq tx-sender (get computation-coordinator computation)) err-orchestrator-only)
      (map-set computations { computation-id: computation-id } 
        (merge computation { computation-coordinator: new-coordinator }))
      (trace-operation "rotated" (some computation-id) none (some new-coordinator) none)
      (ok true)
    )
  )
)

(define-read-only (get-computation (computation-id uint))
  (ok (unwrap! (map-get? computations { computation-id: computation-id }) err-computation-missing))
)

(define-read-only (get-share (share-id uint))
  (ok (unwrap! (map-get? secret-shares { share-id: share-id }) err-share-invalid))
)

(define-read-only (get-trace (trace-id uint))
  (ok (unwrap! (map-get? execution-trace { trace-id: trace-id }) err-ref-invalid))
)

(define-read-only (total-traces)
  (ok (var-get trace-counter))
)