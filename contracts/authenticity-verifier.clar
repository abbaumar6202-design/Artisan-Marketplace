;; title: authenticity-verifier
;; version: 1.0.0
;; summary: Authenticity and fair-labor verification for artisan orders.
;; description:
;;   Tracks artisan certifications and shipment history for marketplace orders.
;;   Provides a simple authenticity verdict that can be consumed off-chain.

;; ----------------------------------------
;; constants
;; ----------------------------------------

(define-constant ERR-ARTISAN-UNREGISTERED u200)
(define-constant ERR-ORDER-NOT-FOUND u201)
(define-constant ERR-ALREADY-SHIPPED u202)
(define-constant ERR-ALREADY-DELIVERED u203)
(define-constant ERR-UNAUTHORIZED u204)

;; ----------------------------------------
;; data maps
;; ----------------------------------------

;; Stores artisan-level certifications and optional metadata.
(define-map artisan-profiles
  principal
  {
    handmade-certified: bool,
    fair-labor-certified: bool,
    metadata-hash: (optional (buff 32))
  }
)

;; Tracks shipment events for an order.
(define-map shipment-records
  uint
  {
    artisan: principal,
    buyer: principal,
    shipped: bool,
    delivered: bool,
    handmade-certified-at-ship: bool,
    fair-labor-certified-at-ship: bool
  }
)

;; ----------------------------------------
;; public functions
;; ----------------------------------------

;; Register or update an artisan profile.
;; Only the artisan principal may modify their own profile.
(define-public (set-artisan-profile
    (artisan principal)
    (handmade-certified bool)
    (fair-labor-certified bool)
    (metadata-hash (optional (buff 32)))
  )
  (begin
    (if (not (is-eq tx-sender artisan))
        (err ERR-UNAUTHORIZED)
        (begin
          (map-set artisan-profiles artisan
            {
              handmade-certified: handmade-certified,
              fair-labor-certified: fair-labor-certified,
              metadata-hash: metadata-hash
            }
          )
          (ok true)
        )
    )
  )
)

;; Convenience function for artisans to register themselves.
(define-public (register-self
    (handmade-certified bool)
    (fair-labor-certified bool)
    (metadata-hash (optional (buff 32)))
  )
  (begin
    (map-set artisan-profiles tx-sender
      {
        handmade-certified: handmade-certified,
        fair-labor-certified: fair-labor-certified,
        metadata-hash: metadata-hash
      }
    )
    (ok true)
  )
)

;; Record that an order has been shipped by the calling artisan.
;; The current certification state is snapshotted into the shipment record.
(define-public (record-shipment
    (order-id uint)
    (buyer principal)
  )
  (match (map-get? artisan-profiles tx-sender)
    profile
      (match (map-get? shipment-records order-id)
        existing
          (let (
            (already-shipped (get shipped existing))
            (already-delivered (get delivered existing))
          )
            (if already-delivered
                (err ERR-ALREADY-DELIVERED)
                (if already-shipped
                    (err ERR-ALREADY-SHIPPED)
                    (begin
                      (map-set shipment-records
                        order-id
                        {
                          artisan: tx-sender,
                          buyer: buyer,
                          shipped: true,
                          delivered: false,
                          handmade-certified-at-ship: (get handmade-certified profile),
                          fair-labor-certified-at-ship: (get fair-labor-certified profile)
                        }
                      )
                      (ok true)
                    )
                )
            )
          )
        (begin
          (map-set shipment-records
            order-id
            {
              artisan: tx-sender,
              buyer: buyer,
              shipped: true,
              delivered: false,
              handmade-certified-at-ship: (get handmade-certified profile),
              fair-labor-certified-at-ship: (get fair-labor-certified profile)
            }
          )
          (ok true)
        )
      )
    (err ERR-ARTISAN-UNREGISTERED)
  )
)

;; Mark an order as delivered.
;; Only the artisan that recorded the shipment may confirm delivery.
(define-public (confirm-delivery (order-id uint))
  (match (map-get? shipment-records order-id)
    record
      (let (
        (artisan (get artisan record))
        (buyer (get buyer record))
        (shipped (get shipped record))
        (delivered (get delivered record))
        (handmade (get handmade-certified-at-ship record))
        (fair-labor (get fair-labor-certified-at-ship record))
      )
        (if (not (is-eq tx-sender artisan))
            (err ERR-UNAUTHORIZED)
            (if (not shipped)
                (err ERR-ORDER-NOT-FOUND)
                (if delivered
                    (err ERR-ALREADY-DELIVERED)
                    (begin
                      (map-set shipment-records
                        order-id
                        {
                          artisan: artisan,
                          buyer: buyer,
                          shipped: true,
                          delivered: true,
                          handmade-certified-at-ship: handmade,
                          fair-labor-certified-at-ship: fair-labor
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

;; ----------------------------------------
;; read only functions
;; ----------------------------------------

(define-read-only (get-artisan-profile (artisan principal))
  (map-get? artisan-profiles artisan)
)

(define-read-only (get-shipment (order-id uint))
  (map-get? shipment-records order-id)
)

;; Returns a compact authenticity verdict for an order.
;; The result can be used by off-chain services to decide whether
;; an order appears handmade, fair-labor compliant, and successfully delivered.
(define-read-only (check-authenticity (order-id uint))
  (match (map-get? shipment-records order-id)
    record
      (let (
        (artisan (get artisan record))
        (shipped (get shipped record))
        (delivered (get delivered record))
        (handmade (get handmade-certified-at-ship record))
        (fair-labor (get fair-labor-certified-at-ship record))
      )
        {
          exists: true,
          artisan: artisan,
          shipped: shipped,
          delivered: delivered,
          handmade-certified: handmade,
          fair-labor-certified: fair-labor,
          is-authentic: (and handmade fair-labor shipped delivered)
        }
      )
    {
      exists: false,
      artisan: tx-sender,
      shipped: false,
      delivered: false,
      handmade-certified: false,
      fair-labor-certified: false,
      is-authentic: false
    }
  )
)

;; Helper that returns true when an artisan has both handmade and
;; fair-labor certifications.
(define-read-only (has-strong-certification (artisan principal))
  (match (map-get? artisan-profiles artisan)
    profile
      (and
        (get handmade-certified profile)
        (get fair-labor-certified profile)
      )
    false
  )
)
