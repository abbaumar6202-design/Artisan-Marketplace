;; title: product-escrow
;; version: 1.0.0
;; summary: Escrow tracking for artisan marketplace orders.
;; description:
;;   Records buyer-funded orders, tracks shipping and delivery state,
;;   and computes a simple platform fee and artisan payout per order.
;;   This contract does not move STX; it only models the escrow state.

;; ----------------------------------------
;; constants
;; ----------------------------------------

(define-constant ERR-ORDER-ALREADY-EXISTS u100)
(define-constant ERR-ORDER-NOT-FOUND u101)
(define-constant ERR-NOT-BUYER u102)
(define-constant ERR-NOT-SELLER u103)
(define-constant ERR-INVALID-INPUT u104)
(define-constant ERR-INVALID-STATUS u105)
(define-constant ERR-ALREADY-SETTLED u106)

(define-constant ORDER-STATUS-CREATED u0)
(define-constant ORDER-STATUS-SHIPPED u1)
(define-constant ORDER-STATUS-DELIVERED u2)
(define-constant ORDER-STATUS-REFUNDED u3)

;; Platform fee is expressed in basis points (1/100 of a percent).
;; MAX-PLATFORM-FEE-BPS = 20% == 2000 basis points.
(define-constant MAX-PLATFORM-FEE-BPS u2000)
(define-constant ONE-HUNDRED-PERCENT-BPS u10000)

;; ----------------------------------------
;; data vars
;; ----------------------------------------

;; Accumulates all platform fees recorded on successful deliveries.
(define-data-var platform-fee-total uint u0)

;; ----------------------------------------
;; data maps
;; ----------------------------------------

;; Each order id identifies a single escrow between a buyer and seller.
;; The amount field is the total buyer payment in micro-STX or any
;; other off-chain accounting unit agreed by the marketplace.
(define-map escrows
  { order-id: uint }
  {
    buyer: principal,
    seller: principal,
    amount: uint,
    platform-fee-bps: uint,
    status: uint,
    platform-fee-amount: uint,
    net-amount: uint
  }
)

;; ----------------------------------------
;; private helpers
;; ----------------------------------------

(define-private (is-valid-fee-bps (fee-bps uint))
  (and
    (>= fee-bps u0)
    (<= fee-bps MAX-PLATFORM-FEE-BPS)
  )
)

(define-private (is-open-status (status uint))
  (or
    (is-eq status ORDER-STATUS-CREATED)
    (is-eq status ORDER-STATUS-SHIPPED)
  )
)

;; ----------------------------------------
;; public functions
;; ----------------------------------------

;; Creates a new escrow entry for an order.
;; - order-id: unique identifier for the marketplace order.
;; - seller: artisan principal that should receive the net payout.
;; - amount: total amount reserved for this order.
;; - platform-fee-bps: platform fee in basis points (1/100 of a percent).
(define-public (create-escrow
    (order-id uint)
    (seller principal)
    (amount uint)
    (platform-fee-bps uint)
  )
  (begin
    (if (or (is-eq amount u0) (not (is-valid-fee-bps platform-fee-bps)))
        (err ERR-INVALID-INPUT)
        (if (is-some (map-get? escrows { order-id: order-id }))
            (err ERR-ORDER-ALREADY-EXISTS)
            (begin
              (map-set escrows
                { order-id: order-id }
                {
                  buyer: tx-sender,
                  seller: seller,
                  amount: amount,
                  platform-fee-bps: platform-fee-bps,
                  status: ORDER-STATUS-CREATED,
                  platform-fee-amount: u0,
                  net-amount: u0
                }
              )
              (ok true)
            )
        )
    )
  )
)

;; Called by the seller to mark the order as shipped.
(define-public (mark-shipped (order-id uint))
  (match (map-get? escrows { order-id: order-id })
    escrow
      (let (
        (current-status (get status escrow))
        (buyer (get buyer escrow))
        (seller (get seller escrow))
        (amount (get amount escrow))
        (fee-bps (get platform-fee-bps escrow))
        (fee-amount (get platform-fee-amount escrow))
        (net-amount (get net-amount escrow))
      )
        (if (not (is-eq tx-sender seller))
            (err ERR-NOT-SELLER)
            (if (not (is-eq current-status ORDER-STATUS-CREATED))
                (err ERR-INVALID-STATUS)
                (begin
                  (map-set escrows
                    { order-id: order-id }
                    {
                      buyer: buyer,
                      seller: seller,
                      amount: amount,
                      platform-fee-bps: fee-bps,
                      status: ORDER-STATUS-SHIPPED,
                      platform-fee-amount: fee-amount,
                      net-amount: net-amount
                    }
                  )
                  (ok true)
                )
            )
        )
      )
    (err ERR-ORDER-NOT-FOUND)
  )
)

;; Called by the buyer to confirm delivery.
;; This computes and stores the platform fee and net payout.
(define-public (confirm-delivery (order-id uint))
  (match (map-get? escrows { order-id: order-id })
    escrow
      (let (
        (current-status (get status escrow))
        (buyer (get buyer escrow))
        (seller (get seller escrow))
        (amount (get amount escrow))
        (fee-bps (get platform-fee-bps escrow))
      )
        (if (not (is-eq tx-sender buyer))
            (err ERR-NOT-BUYER)
            (if (not (is-eq current-status ORDER-STATUS-SHIPPED))
                (err ERR-INVALID-STATUS)
                (let (
                  (fee (/ (* amount fee-bps) ONE-HUNDRED-PERCENT-BPS))
                  (net (- amount fee))
                )
                  (begin
                    (var-set platform-fee-total (+ (var-get platform-fee-total) fee))
                    (map-set escrows
                      { order-id: order-id }
                      {
                        buyer: buyer,
                        seller: seller,
                        amount: amount,
                        platform-fee-bps: fee-bps,
                        status: ORDER-STATUS-DELIVERED,
                        platform-fee-amount: fee,
                        net-amount: net
                      }
                    )
                    (ok true)
                  )
                )
            )
        )
      )
    (err ERR-ORDER-NOT-FOUND)
  )
)

;; Called by the buyer to request a refund before the order is settled.
(define-public (request-refund (order-id uint))
  (match (map-get? escrows { order-id: order-id })
    escrow
      (let (
        (current-status (get status escrow))
        (buyer (get buyer escrow))
        (seller (get seller escrow))
        (amount (get amount escrow))
        (fee-bps (get platform-fee-bps escrow))
        (fee-amount (get platform-fee-amount escrow))
        (net-amount (get net-amount escrow))
      )
        (if (not (is-eq tx-sender buyer))
            (err ERR-NOT-BUYER)
            (if (not (is-open-status current-status))
                (err ERR-ALREADY-SETTLED)
                (begin
                  (map-set escrows
                    { order-id: order-id }
                    {
                      buyer: buyer,
                      seller: seller,
                      amount: amount,
                      platform-fee-bps: fee-bps,
                      status: ORDER-STATUS-REFUNDED,
                      platform-fee-amount: fee-amount,
                      net-amount: net-amount
                    }
                  )
                  (ok true)
                )
            )
        )
      )
    (err ERR-ORDER-NOT-FOUND)
  )
)

;; ----------------------------------------
;; read only functions
;; ----------------------------------------

(define-read-only (get-escrow (order-id uint))
  (map-get? escrows { order-id: order-id })
)

(define-read-only (get-platform-fee-total)
  (var-get platform-fee-total)
)

;; Provides a human-readable label for a status code.
(define-read-only (get-status-label (status uint))
  (if (is-eq status ORDER-STATUS-CREATED)
      "created"
      (if (is-eq status ORDER-STATUS-SHIPPED)
          "shipped"
          (if (is-eq status ORDER-STATUS-DELIVERED)
              "delivered"
              (if (is-eq status ORDER-STATUS-REFUNDED)
                  "refunded"
                  "unknown"
              )
          )
      )
  )
)
