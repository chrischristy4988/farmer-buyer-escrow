;; Farmer-Buyer Escrow Platform
;; Secure payment escrow for agricultural produce transactions

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-insufficient-payment (err u104))
(define-constant err-deadline-passed (err u105))
(define-constant err-deadline-not-passed (err u106))
(define-constant err-already-accepted (err u107))
(define-constant err-cannot-cancel (err u108))
(define-constant err-invalid-resolution (err u109))
(define-constant err-inspection-period-active (err u110))
(define-constant err-invalid-fee (err u111))

;; Platform configuration
(define-constant platform-fee-percentage u2) ;; 2% fee
(define-constant inspection-period-blocks u144) ;; ~24 hours at 10 min/block
(define-constant max-fee-percentage u10) ;; Maximum 10% fee cap

;; Data Variables
(define-data-var escrow-nonce uint u0)
(define-data-var platform-operator principal contract-owner)
(define-data-var total-escrows-created uint u0)
(define-data-var total-escrows-completed uint u0)
(define-data-var total-volume-locked uint u0)
(define-data-var total-fees-collected uint u0)
(define-data-var current-fee-percentage uint platform-fee-percentage)

;; Escrow status types
(define-constant status-pending "pending")
(define-constant status-active "active")
(define-constant status-delivered "delivered")
(define-constant status-completed "completed")
(define-constant status-disputed "disputed")
(define-constant status-cancelled "cancelled")

;; Data Maps
(define-map escrows
  uint
  {
    buyer: principal,
    farmer: (optional principal),
    produce-type: (string-ascii 100),
    quantity: uint,
    price-per-unit: uint,
    total-amount: uint,
    delivery-deadline: uint,
    status: (string-ascii 20),
    created-at: uint,
    accepted-at: (optional uint),
    delivered-at: (optional uint),
    completed-at: (optional uint),
    dispute-raised-by: (optional principal),
    dispute-reason: (optional (string-ascii 500)),
    resolution-amount-buyer: uint,
    resolution-amount-farmer: uint
  }
)

(define-map user-escrow-ids
  principal
  (list 500 uint)
)

(define-map escrow-funds
  uint
  uint
)

;; Private Functions

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get current-fee-percentage)) u100)
)

(define-private (calculate-net-amount (amount uint))
  (let
    (
      (fee (calculate-platform-fee amount))
    )
    (- amount fee)
  )
)

(define-private (add-escrow-to-user (user principal) (escrow-id uint))
  (let
    (
      (current-list (default-to (list) (map-get? user-escrow-ids user)))
    )
    (map-set user-escrow-ids user (unwrap-panic (as-max-len? (append current-list escrow-id) u500)))
  )
)

(define-private (is-escrow-party (escrow-id uint) (user principal))
  (match (map-get? escrows escrow-id)
    escrow-data
      (or
        (is-eq (get buyer escrow-data) user)
        (match (get farmer escrow-data)
          farmer-principal (is-eq farmer-principal user)
          false
        )
      )
    false
  )
)

(define-private (transfer-funds-to-farmer (escrow-id uint) (farmer principal) (amount uint))
  (let
    (
      (fee (calculate-platform-fee amount))
      (net-amount (- amount fee))
    )
    (try! (as-contract (stx-transfer? net-amount tx-sender farmer)))
    (try! (as-contract (stx-transfer? fee tx-sender (var-get platform-operator))))
    (var-set total-fees-collected (+ (var-get total-fees-collected) fee))
    (ok true)
  )
)

(define-private (refund-buyer (escrow-id uint) (buyer principal) (amount uint))
  (begin
    (try! (as-contract (stx-transfer? amount tx-sender buyer)))
    (ok true)
  )
)

;; Public Functions

(define-public (create-escrow
    (produce-type (string-ascii 100))
    (quantity uint)
    (price-per-unit uint)
    (delivery-deadline uint)
  )
  (let
    (
      (escrow-id (var-get escrow-nonce))
      (total-amount (* quantity price-per-unit))
    )
    (asserts! (> total-amount u0) err-insufficient-payment)
    (asserts! (> delivery-deadline stacks-block-height) err-deadline-passed)
    
    (try! (stx-transfer? total-amount tx-sender (as-contract tx-sender)))
    
    (map-set escrows escrow-id
      {
        buyer: tx-sender,
        farmer: none,
        produce-type: produce-type,
        quantity: quantity,
        price-per-unit: price-per-unit,
        total-amount: total-amount,
        delivery-deadline: delivery-deadline,
        status: status-pending,
        created-at: stacks-block-height,
        accepted-at: none,
        delivered-at: none,
        completed-at: none,
        dispute-raised-by: none,
        dispute-reason: none,
        resolution-amount-buyer: u0,
        resolution-amount-farmer: u0
      }
    )
    
    (map-set escrow-funds escrow-id total-amount)
    (add-escrow-to-user tx-sender escrow-id)
    
    (var-set escrow-nonce (+ escrow-id u1))
    (var-set total-escrows-created (+ (var-get total-escrows-created) u1))
    (var-set total-volume-locked (+ (var-get total-volume-locked) total-amount))
    
    (ok escrow-id)
  )
)

(define-public (accept-escrow (escrow-id uint))
  (let
    (
      (escrow-data (unwrap! (map-get? escrows escrow-id) err-not-found))
    )
    (asserts! (is-eq (get status escrow-data) status-pending) err-invalid-status)
    (asserts! (is-none (get farmer escrow-data)) err-already-accepted)
    (asserts! (>= (get delivery-deadline escrow-data) stacks-block-height) err-deadline-passed)
    
    (map-set escrows escrow-id
      (merge escrow-data
        {
          farmer: (some tx-sender),
          status: status-active,
          accepted-at: (some stacks-block-height)
        }
      )
    )
    
    (add-escrow-to-user tx-sender escrow-id)
    (ok true)
  )
)

(define-public (mark-delivered (escrow-id uint))
  (let
    (
      (escrow-data (unwrap! (map-get? escrows escrow-id) err-not-found))
      (farmer (unwrap! (get farmer escrow-data) err-unauthorized))
    )
    (asserts! (is-eq tx-sender farmer) err-unauthorized)
    (asserts! (is-eq (get status escrow-data) status-active) err-invalid-status)
    
    (map-set escrows escrow-id
      (merge escrow-data
        {
          status: status-delivered,
          delivered-at: (some stacks-block-height)
        }
      )
    )
    
    (ok true)
  )
)

(define-public (confirm-receipt (escrow-id uint))
  (let
    (
      (escrow-data (unwrap! (map-get? escrows escrow-id) err-not-found))
      (farmer (unwrap! (get farmer escrow-data) err-not-found))
      (locked-amount (unwrap! (map-get? escrow-funds escrow-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get buyer escrow-data)) err-unauthorized)
    (asserts! (is-eq (get status escrow-data) status-delivered) err-invalid-status)
    
    (try! (transfer-funds-to-farmer escrow-id farmer locked-amount))
    
    (map-set escrows escrow-id
      (merge escrow-data
        {
          status: status-completed,
          completed-at: (some stacks-block-height)
        }
      )
    )
    
    (map-delete escrow-funds escrow-id)
    (var-set total-escrows-completed (+ (var-get total-escrows-completed) u1))
    
    (ok true)
  )
)

(define-public (auto-release-after-inspection (escrow-id uint))
  (let
    (
      (escrow-data (unwrap! (map-get? escrows escrow-id) err-not-found))
      (farmer (unwrap! (get farmer escrow-data) err-not-found))
      (delivered-at (unwrap! (get delivered-at escrow-data) err-invalid-status))
      (locked-amount (unwrap! (map-get? escrow-funds escrow-id) err-not-found))
    )
    (asserts! (is-eq (get status escrow-data) status-delivered) err-invalid-status)
    (asserts! (>= stacks-block-height (+ delivered-at inspection-period-blocks)) err-inspection-period-active)
    
    (try! (transfer-funds-to-farmer escrow-id farmer locked-amount))
    
    (map-set escrows escrow-id
      (merge escrow-data
        {
          status: status-completed,
          completed-at: (some stacks-block-height)
        }
      )
    )
    
    (map-delete escrow-funds escrow-id)
    (var-set total-escrows-completed (+ (var-get total-escrows-completed) u1))
    
    (ok true)
  )
)

(define-public (raise-dispute (escrow-id uint) (reason (string-ascii 500)))
  (let
    (
      (escrow-data (unwrap! (map-get? escrows escrow-id) err-not-found))
    )
    (asserts! (is-escrow-party escrow-id tx-sender) err-unauthorized)
    (asserts!
      (or
        (is-eq (get status escrow-data) status-active)
        (is-eq (get status escrow-data) status-delivered)
      )
      err-invalid-status
    )
    
    (map-set escrows escrow-id
      (merge escrow-data
        {
          status: status-disputed,
          dispute-raised-by: (some tx-sender),
          dispute-reason: (some reason)
        }
      )
    )
    
    (ok true)
  )
)

(define-public (resolve-dispute
    (escrow-id uint)
    (amount-to-buyer uint)
    (amount-to-farmer uint)
  )
  (let
    (
      (escrow-data (unwrap! (map-get? escrows escrow-id) err-not-found))
      (locked-amount (unwrap! (map-get? escrow-funds escrow-id) err-not-found))
      (farmer (unwrap! (get farmer escrow-data) err-not-found))
      (buyer (get buyer escrow-data))
    )
    (asserts! (is-eq tx-sender (var-get platform-operator)) err-owner-only)
    (asserts! (is-eq (get status escrow-data) status-disputed) err-invalid-status)
    (asserts! (is-eq (+ amount-to-buyer amount-to-farmer) locked-amount) err-invalid-resolution)
    
    (if (> amount-to-farmer u0)
      (try! (transfer-funds-to-farmer escrow-id farmer amount-to-farmer))
      true
    )
    
    (if (> amount-to-buyer u0)
      (try! (refund-buyer escrow-id buyer amount-to-buyer))
      true
    )
    
    (map-set escrows escrow-id
      (merge escrow-data
        {
          status: status-completed,
          completed-at: (some stacks-block-height),
          resolution-amount-buyer: amount-to-buyer,
          resolution-amount-farmer: amount-to-farmer
        }
      )
    )
    
    (map-delete escrow-funds escrow-id)
    (var-set total-escrows-completed (+ (var-get total-escrows-completed) u1))
    
    (ok true)
  )
)

(define-public (cancel-escrow (escrow-id uint))
  (let
    (
      (escrow-data (unwrap! (map-get? escrows escrow-id) err-not-found))
      (locked-amount (unwrap! (map-get? escrow-funds escrow-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get buyer escrow-data)) err-unauthorized)
    (asserts! (is-eq (get status escrow-data) status-pending) err-cannot-cancel)
    
    (try! (refund-buyer escrow-id (get buyer escrow-data) locked-amount))
    
    (map-set escrows escrow-id
      (merge escrow-data
        {
          status: status-cancelled,
          completed-at: (some stacks-block-height)
        }
      )
    )
    
    (map-delete escrow-funds escrow-id)
    (ok true)
  )
)

(define-public (update-platform-fee (new-fee-percentage uint))
  (begin
    (asserts! (is-eq tx-sender (var-get platform-operator)) err-owner-only)
    (asserts! (<= new-fee-percentage max-fee-percentage) err-invalid-fee)
    (var-set current-fee-percentage new-fee-percentage)
    (ok true)
  )
)

(define-public (update-platform-operator (new-operator principal))
  (begin
    (asserts! (is-eq tx-sender (var-get platform-operator)) err-owner-only)
    (var-set platform-operator new-operator)
    (ok true)
  )
)

;; Read-Only Functions

(define-read-only (get-escrow (escrow-id uint))
  (map-get? escrows escrow-id)
)

(define-read-only (get-escrow-funds (escrow-id uint))
  (map-get? escrow-funds escrow-id)
)

(define-read-only (get-user-escrows (user principal))
  (default-to (list) (map-get? user-escrow-ids user))
)

(define-read-only (get-platform-stats)
  {
    total-escrows-created: (var-get total-escrows-created),
    total-escrows-completed: (var-get total-escrows-completed),
    total-volume-locked: (var-get total-volume-locked),
    total-fees-collected: (var-get total-fees-collected),
    current-fee-percentage: (var-get current-fee-percentage),
    platform-operator: (var-get platform-operator)
  }
)

(define-read-only (get-platform-operator)
  (var-get platform-operator)
)

(define-read-only (get-current-fee-percentage)
  (var-get current-fee-percentage)
)

(define-read-only (calculate-fee-for-amount (amount uint))
  (calculate-platform-fee amount)
)

(define-read-only (get-inspection-deadline (escrow-id uint))
  (match (map-get? escrows escrow-id)
    escrow-data
      (match (get delivered-at escrow-data)
        delivered-block
          (ok (+ delivered-block inspection-period-blocks))
        err-not-found
      )
    err-not-found
  )
)

(define-read-only (is-inspection-period-over (escrow-id uint))
  (match (map-get? escrows escrow-id)
    escrow-data
      (match (get delivered-at escrow-data)
        delivered-block
          (ok (>= stacks-block-height (+ delivered-block inspection-period-blocks)))
        (ok false)
      )
    err-not-found
  )
)

(define-read-only (get-escrow-status (escrow-id uint))
  (match (map-get? escrows escrow-id)
    escrow-data (ok (get status escrow-data))
    err-not-found
  )
)

(define-read-only (can-cancel-escrow (escrow-id uint) (user principal))
  (match (map-get? escrows escrow-id)
    escrow-data
      (ok
        (and
          (is-eq user (get buyer escrow-data))
          (is-eq (get status escrow-data) status-pending)
        )
      )
    err-not-found
  )
)

(define-read-only (get-net-amount-after-fee (amount uint))
  (ok (calculate-net-amount amount))
)

;; title: escrow-platform
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

