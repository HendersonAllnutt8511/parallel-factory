;; Factory Auction Contract
;; Auction engine handling bids and settlements for factory

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-auction-ended (err u103))
(define-constant err-auction-active (err u104))
(define-constant err-invalid-bid (err u105))
(define-constant err-already-settled (err u106))
(define-constant err-not-winner (err u107))
(define-constant err-refund-failed (err u108))

;; Data Variables
(define-data-var auction-nonce uint u0)
(define-data-var min-bid-increment uint u100000)

;; Data Maps
(define-map auctions
  { auction-id: uint }
  {
    creator: principal,
    min-bid: uint,
    start-block: uint,
    end-block: uint,
    settled: bool,
    winner: (optional principal),
    winning-bid: uint
  }
)

(define-map bids
  { auction-id: uint, bidder: principal }
  {
    amount: uint,
    timestamp: uint,
    refunded: bool
  }
)

(define-map auction-bid-count
  { auction-id: uint }
  { count: uint }
)

(define-map auction-highest-bid
  { auction-id: uint }
  {
    bidder: principal,
    amount: uint
  }
)

(define-map bidder-auctions
  { bidder: principal, index: uint }
  { auction-id: uint }
)

(define-map bidder-auction-count
  { bidder: principal }
  { count: uint }
)

;; Read-only functions
(define-read-only (get-auction (auction-id uint))
  (map-get? auctions { auction-id: auction-id })
)

(define-read-only (get-bid (auction-id uint) (bidder principal))
  (map-get? bids { auction-id: auction-id, bidder: bidder })
)

(define-read-only (get-highest-bid (auction-id uint))
  (map-get? auction-highest-bid { auction-id: auction-id })
)

(define-read-only (get-bid-count (auction-id uint))
  (default-to u0
    (get count (map-get? auction-bid-count { auction-id: auction-id }))
  )
)

(define-read-only (is-auction-active (auction-id uint))
  (match (get-auction auction-id)
    auction-data
      (and
        (>= burn-block-height (get start-block auction-data))
        (< burn-block-height (get end-block auction-data))
        (not (get settled auction-data))
      )
    false
  )
)

(define-read-only (is-auction-ended (auction-id uint))
  (match (get-auction auction-id)
    auction-data
      (>= burn-block-height (get end-block auction-data))
    false
  )
)

(define-read-only (get-bidder-auction-count (bidder principal))
  (default-to u0
    (get count (map-get? bidder-auction-count { bidder: bidder }))
  )
)

(define-read-only (get-bidder-auction (bidder principal) (index uint))
  (map-get? bidder-auctions { bidder: bidder, index: index })
)

(define-read-only (get-min-bid-increment)
  (var-get min-bid-increment)
)

(define-read-only (get-current-nonce)
  (var-get auction-nonce)
)

;; Private functions
(define-private (increment-nonce)
  (let ((current (var-get auction-nonce)))
    (var-set auction-nonce (+ current u1))
    current
  )
)

;; Public functions
(define-public (create-auction (min-bid uint) (duration uint))
  (let
    (
      (auction-id (increment-nonce))
      (start-block burn-block-height)
      (end-block (+ burn-block-height duration))
    )
    (asserts! (> duration u0) err-invalid-bid)
    (asserts! (> min-bid u0) err-invalid-bid)
    
    (map-set auctions
      { auction-id: auction-id }
      {
        creator: tx-sender,
        min-bid: min-bid,
        start-block: start-block,
        end-block: end-block,
        settled: false,
        winner: none,
        winning-bid: u0
      }
    )
    
    (ok auction-id)
  )
)

(define-public (place-bid (auction-id uint) (bid-amount uint))
  (let
    (
      (auction-data (unwrap! (get-auction auction-id) err-not-found))
      (current-highest (get-highest-bid auction-id))
      (bidder-count (get-bidder-auction-count tx-sender))
      (bid-count (get-bid-count auction-id))
    )
    (asserts! (is-auction-active auction-id) err-auction-ended)
    (asserts! (>= bid-amount (get min-bid auction-data)) err-invalid-bid)
    
    ;; Check if bid is higher than current highest
    (match current-highest
      highest-data
        (asserts!
          (>= bid-amount (+ (get amount highest-data) (var-get min-bid-increment)))
          err-invalid-bid
        )
      true
    )
    
    ;; Transfer bid amount
    (try! (stx-transfer? bid-amount tx-sender (as-contract tx-sender)))
    
    ;; Record bid
    (map-set bids
      { auction-id: auction-id, bidder: tx-sender }
      {
        amount: bid-amount,
        timestamp: burn-block-height,
        refunded: false
      }
    )
    
    ;; Update highest bid
    (map-set auction-highest-bid
      { auction-id: auction-id }
      {
        bidder: tx-sender,
        amount: bid-amount
      }
    )
    
    ;; Update bid count
    (map-set auction-bid-count
      { auction-id: auction-id }
      { count: (+ bid-count u1) }
    )
    
    ;; Track bidder auctions
    (map-set bidder-auctions
      { bidder: tx-sender, index: bidder-count }
      { auction-id: auction-id }
    )
    
    (map-set bidder-auction-count
      { bidder: tx-sender }
      { count: (+ bidder-count u1) }
    )
    
    (ok true)
  )
)

(define-public (settle-auction (auction-id uint))
  (let
    (
      (auction-data (unwrap! (get-auction auction-id) err-not-found))
      (highest-bid-data (get-highest-bid auction-id))
    )
    (asserts! (is-auction-ended auction-id) err-auction-active)
    (asserts! (not (get settled auction-data)) err-already-settled)
    
    (match highest-bid-data
      winner-data
        (begin
          ;; Transfer winning bid to creator
          (try!
            (as-contract
              (stx-transfer?
                (get amount winner-data)
                tx-sender
                (get creator auction-data)
              )
            )
          )
          
          ;; Mark auction as settled with winner
          (map-set auctions
            { auction-id: auction-id }
            (merge auction-data
              {
                settled: true,
                winner: (some (get bidder winner-data)),
                winning-bid: (get amount winner-data)
              }
            )
          )
        )
      ;; No bids - just mark as settled
      (map-set auctions
        { auction-id: auction-id }
        (merge auction-data { settled: true })
      )
    )
    
    (ok true)
  )
)

(define-public (refund-bid (auction-id uint) (bidder principal))
  (let
    (
      (auction-data (unwrap! (get-auction auction-id) err-not-found))
      (bid-data (unwrap! (get-bid auction-id bidder) err-not-found))
      (highest-bid-data (get-highest-bid auction-id))
    )
    (asserts! (get settled auction-data) err-auction-active)
    (asserts! (not (get refunded bid-data)) err-already-settled)
    
    ;; Check if bidder is not the winner
    (match highest-bid-data
      winner-data
        (asserts! (not (is-eq bidder (get bidder winner-data))) err-not-winner)
      true
    )
    
    ;; Refund bid
    (try!
      (as-contract
        (stx-transfer? (get amount bid-data) tx-sender bidder)
      )
    )
    
    ;; Mark as refunded
    (map-set bids
      { auction-id: auction-id, bidder: bidder }
      (merge bid-data { refunded: true })
    )
    
    (ok true)
  )
)

(define-public (set-min-bid-increment (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> amount u0) err-invalid-bid)
    (var-set min-bid-increment amount)
    (ok true)
  )
)

;; title: factory-auction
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

