;; Parametric Claim Engine Contract
;; Auto-pays claims on excursions beyond SLA thresholds
;; Monitors cargo conditions and processes automated payouts

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_POLICY_NOT_FOUND (err u201))
(define-constant ERR_INSUFFICIENT_FUNDS (err u202))
(define-constant ERR_CLAIM_ALREADY_PROCESSED (err u203))
(define-constant ERR_POLICY_EXPIRED (err u204))
(define-constant ERR_INVALID_THRESHOLD (err u205))
(define-constant ERR_CLAIM_NOT_FOUND (err u206))
(define-constant ERR_POLICY_INACTIVE (err u207))
(define-constant ERR_MINIMUM_PREMIUM (err u208))

;; Minimum values
(define-constant MIN_COVERAGE_AMOUNT u1000000) ;; 1 STX minimum
(define-constant MIN_PREMIUM_RATE u50) ;; 0.5% minimum premium rate
(define-constant MAX_COVERAGE_AMOUNT u1000000000) ;; 1000 STX maximum
(define-constant SECONDS_PER_DAY u86400)

;; Data Variables
(define-data-var policy-counter uint u0)
(define-data-var claim-counter uint u0)
(define-data-var total-locked-funds uint u0)
(define-data-var contract-fee-rate uint u100) ;; 1% contract fee

;; Data Maps
(define-map insurance-policies
  uint ;; policy-id
  {
    policy-holder: principal,
    beneficiary: principal,
    coverage-amount: uint,
    premium-paid: uint,
    temperature-min: int,
    temperature-max: int,
    max-delivery-days: uint,
    geofence-radius: uint, ;; in meters
    created-at: uint,
    expires-at: uint,
    status: (string-ascii 20),
    active: bool
  }
)

(define-map policy-claims
  uint ;; claim-id
  {
    policy-id: uint,
    claim-type: (string-ascii 30),
    violation-details: (string-ascii 200),
    claim-amount: uint,
    evidence-hash: (string-ascii 64),
    filed-at: uint,
    processed-at: (optional uint),
    status: (string-ascii 20),
    auto-approved: bool
  }
)

(define-map policy-funds
  uint ;; policy-id
  {
    locked-amount: uint,
    available-amount: uint,
    claims-paid: uint,
    last-updated: uint
  }
)

(define-map sla-violations
  uint ;; violation-id
  {
    policy-id: uint,
    violation-type: (string-ascii 30),
    severity: uint, ;; 1-5 scale
    detected-at: uint,
    sensor-reading-id: uint,
    threshold-value: int,
    actual-value: int,
    processed: bool
  }
)

(define-map policy-payouts
  uint ;; payout-id
  {
    policy-id: uint,
    claim-id: uint,
    recipient: principal,
    amount: uint,
    payout-reason: (string-ascii 100),
    executed-at: uint,
    transaction-hash: (optional (buff 32))
  }
)

;; Private Functions
(define-private (calculate-premium (coverage-amount uint) (duration-days uint) (risk-factor uint))
  ;; Premium = (Coverage * Duration * Risk Factor) / 10000
  ;; Risk factor is in basis points (0.01% = 1)
  (let (
    (base-premium (* coverage-amount duration-days))
    (adjusted-premium (* base-premium risk-factor))
  )
    (/ adjusted-premium u10000)
  )
)

(define-private (calculate-claim-amount (policy-info (tuple (policy-holder principal) (beneficiary principal) (coverage-amount uint) (premium-paid uint) (temperature-min int) (temperature-max int) (max-delivery-days uint) (geofence-radius uint) (created-at uint) (expires-at uint) (status (string-ascii 20)) (active bool))) (violation-severity uint))
  ;; Calculate claim amount based on coverage and violation severity
  (let (
    (coverage (get coverage-amount policy-info))
    (severity-multiplier (if (is-eq violation-severity u5) u100 ;; 100% for critical
                        (if (is-eq violation-severity u4) u75  ;; 75% for high
                        (if (is-eq violation-severity u3) u50  ;; 50% for medium
                        (if (is-eq violation-severity u2) u25  ;; 25% for low
                        u10)))))                              ;; 10% for info
  )
    (/ (* coverage severity-multiplier) u100)
  )
)

(define-private (validate-sla-thresholds (temp-min int) (temp-max int) (delivery-days uint))
  (and 
    (< temp-min temp-max)
    (> delivery-days u0)
    (<= delivery-days u365) ;; Max 1 year delivery time
    (>= temp-min -1000) ;; -100C minimum
    (<= temp-max 1000)  ;; 100C maximum
  )
)

(define-private (process-automatic-payout (policy-id uint) (claim-id uint) (amount uint))
  (let (
    (policy-info (unwrap! (map-get? insurance-policies policy-id) ERR_POLICY_NOT_FOUND))
    (funds-info (unwrap! (map-get? policy-funds policy-id) ERR_INSUFFICIENT_FUNDS))
    (payout-id (+ (var-get claim-counter) u1000000)) ;; Offset for payouts
    (contract-fee (/ (* amount (var-get contract-fee-rate)) u10000))
    (net-payout (- amount contract-fee))
  )
    ;; Verify sufficient funds
    (asserts! (>= (get available-amount funds-info) amount) ERR_INSUFFICIENT_FUNDS)
    
    ;; Update funds
    (map-set policy-funds policy-id {
      locked-amount: (get locked-amount funds-info),
      available-amount: (- (get available-amount funds-info) amount),
      claims-paid: (+ (get claims-paid funds-info) amount),
      last-updated: stacks-block-height
    })
    
    ;; Record payout
    (map-set policy-payouts payout-id {
      policy-id: policy-id,
      claim-id: claim-id,
      recipient: (get beneficiary policy-info),
      amount: net-payout,
      payout-reason: "Automatic SLA violation payout",
      executed-at: stacks-block-height,
      transaction-hash: none
    })
    
    ;; Transfer funds (simplified - in real implementation would use STX transfer)
    ;; (stx-transfer? net-payout tx-sender (get beneficiary policy-info))
    
    (ok payout-id)
  )
)

;; Read-Only Functions
(define-read-only (get-policy (policy-id uint))
  (map-get? insurance-policies policy-id)
)

(define-read-only (get-claim (claim-id uint))
  (map-get? policy-claims claim-id)
)

(define-read-only (get-policy-funds (policy-id uint))
  (map-get? policy-funds policy-id)
)

(define-read-only (get-policy-count)
  (var-get policy-counter)
)

(define-read-only (get-claim-count)
  (var-get claim-counter)
)

(define-read-only (calculate-premium-quote (coverage-amount uint) (duration-days uint) (temp-min int) (temp-max int))
  ;; Calculate risk factor based on temperature range
  (let (
    (temp-range (- temp-max temp-min))
    (base-risk u200) ;; 2% base rate
    (risk-adjustment (if (> temp-range 500) u100 u0)) ;; +1% for wide temp range
    (total-risk (+ base-risk risk-adjustment))
  )
    (calculate-premium coverage-amount duration-days total-risk)
  )
)

;; Public Functions
(define-public (create-policy 
  (beneficiary principal)
  (coverage-amount uint)
  (temperature-min int)
  (temperature-max int)
  (max-delivery-days uint)
  (geofence-radius uint)
  (duration-days uint)
)
  (let (
    (policy-id (+ (var-get policy-counter) u1))
    (premium-required (calculate-premium-quote coverage-amount duration-days temperature-min temperature-max))
    (total-required (+ premium-required coverage-amount))
  )
    ;; Validate inputs
    (asserts! (>= coverage-amount MIN_COVERAGE_AMOUNT) ERR_MINIMUM_PREMIUM)
    (asserts! (<= coverage-amount MAX_COVERAGE_AMOUNT) ERR_INVALID_THRESHOLD)
    (asserts! (validate-sla-thresholds temperature-min temperature-max max-delivery-days) ERR_INVALID_THRESHOLD)
    (asserts! (> duration-days u0) ERR_INVALID_THRESHOLD)
    
    ;; Create policy
    (map-set insurance-policies policy-id {
      policy-holder: tx-sender,
      beneficiary: beneficiary,
      coverage-amount: coverage-amount,
      premium-paid: premium-required,
      temperature-min: temperature-min,
      temperature-max: temperature-max,
      max-delivery-days: max-delivery-days,
      geofence-radius: geofence-radius,
      created-at: stacks-block-height,
      expires-at: (+ stacks-block-height (* duration-days SECONDS_PER_DAY)),
      status: "ACTIVE",
      active: true
    })
    
    ;; Initialize policy funds
    (map-set policy-funds policy-id {
      locked-amount: coverage-amount,
      available-amount: coverage-amount,
      claims-paid: u0,
      last-updated: stacks-block-height
    })
    
    ;; Update counter and locked funds
    (var-set policy-counter policy-id)
    (var-set total-locked-funds (+ (var-get total-locked-funds) total-required))
    
    ;; In real implementation: collect premium and coverage funds
    ;; (stx-transfer? total-required tx-sender (as-contract tx-sender))
    
    (ok policy-id)
  )
)

(define-public (file-claim (policy-id uint) (claim-type (string-ascii 30)) (violation-details (string-ascii 200)) (evidence-hash (string-ascii 64)))
  (let (
    (claim-id (+ (var-get claim-counter) u1))
    (policy-info (unwrap! (map-get? insurance-policies policy-id) ERR_POLICY_NOT_FOUND))
  )
    ;; Validate policy and permissions
    (asserts! (get active policy-info) ERR_POLICY_INACTIVE)
    (asserts! (< stacks-block-height (get expires-at policy-info)) ERR_POLICY_EXPIRED)
    (asserts! (or (is-eq tx-sender (get policy-holder policy-info)) 
                  (is-eq tx-sender (get beneficiary policy-info))) ERR_UNAUTHORIZED)
    
    ;; Create claim
    (map-set policy-claims claim-id {
      policy-id: policy-id,
      claim-type: claim-type,
      violation-details: violation-details,
      claim-amount: u0, ;; Will be calculated during processing
      evidence-hash: evidence-hash,
      filed-at: stacks-block-height,
      processed-at: none,
      status: "PENDING",
      auto-approved: false
    })
    
    (var-set claim-counter claim-id)
    (ok claim-id)
  )
)

(define-public (process-sla-violation 
  (policy-id uint) 
  (violation-type (string-ascii 30))
  (severity uint)
  (sensor-reading-id uint)
  (threshold-value int)
  (actual-value int)
)
  (let (
    (violation-id (+ (var-get claim-counter) u2000000)) ;; Different offset
    (policy-info (unwrap! (map-get? insurance-policies policy-id) ERR_POLICY_NOT_FOUND))
    (claim-amount (calculate-claim-amount policy-info severity))
    (claim-id (+ (var-get claim-counter) u1))
  )
    ;; Validate policy is active
    (asserts! (get active policy-info) ERR_POLICY_INACTIVE)
    (asserts! (< stacks-block-height (get expires-at policy-info)) ERR_POLICY_EXPIRED)
    
    ;; Record violation
    (map-set sla-violations violation-id {
      policy-id: policy-id,
      violation-type: violation-type,
      severity: severity,
      detected-at: stacks-block-height,
      sensor-reading-id: sensor-reading-id,
      threshold-value: threshold-value,
      actual-value: actual-value,
      processed: false
    })
    
    ;; Auto-create and process claim for high severity violations
    (if (>= severity u4)
      (begin
        (map-set policy-claims claim-id {
          policy-id: policy-id,
          claim-type: violation-type,
          violation-details: "Automatic claim from SLA violation",
          claim-amount: claim-amount,
          evidence-hash: "AUTO-GENERATED",
          filed-at: stacks-block-height,
          processed-at: (some stacks-block-height),
          status: "APPROVED",
          auto-approved: true
        })
        (var-set claim-counter claim-id)
        (unwrap-panic (process-automatic-payout policy-id claim-id claim-amount))
        (map-set sla-violations violation-id (merge 
          (unwrap-panic (map-get? sla-violations violation-id))
          {processed: true}
        ))
      )
      true
    )
    
    (ok violation-id)
  )
)

(define-public (approve-claim (claim-id uint))
  (let (
    (claim-info (unwrap! (map-get? policy-claims claim-id) ERR_CLAIM_NOT_FOUND))
    (policy-info (unwrap! (map-get? insurance-policies (get policy-id claim-info)) ERR_POLICY_NOT_FOUND))
  )
    ;; Only policy holder can approve manual claims
    (asserts! (is-eq tx-sender (get policy-holder policy-info)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status claim-info) "PENDING") ERR_CLAIM_ALREADY_PROCESSED)
    
    ;; Calculate claim amount if not already set
    (let (
      (claim-amount (if (is-eq (get claim-amount claim-info) u0)
                      (get coverage-amount policy-info) ;; Default to full coverage
                      (get claim-amount claim-info)))
    )
      ;; Update claim status
      (map-set policy-claims claim-id (merge claim-info {
        claim-amount: claim-amount,
        processed-at: (some stacks-block-height),
        status: "APPROVED"
      }))
      
      ;; Process payout
      (unwrap! (process-automatic-payout (get policy-id claim-info) claim-id claim-amount) ERR_INSUFFICIENT_FUNDS)
      
      (ok true)
    )
  )
)

(define-public (cancel-policy (policy-id uint))
  (let (
    (policy-info (unwrap! (map-get? insurance-policies policy-id) ERR_POLICY_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get policy-holder policy-info)) ERR_UNAUTHORIZED)
    (asserts! (get active policy-info) ERR_POLICY_INACTIVE)
    
    ;; Deactivate policy
    (map-set insurance-policies policy-id (merge policy-info {
      active: false,
      status: "CANCELLED"
    }))
    
    ;; In real implementation: return unused premium
    (ok true)
  )
)

