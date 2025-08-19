
;; title: OracleVault
;; version: 1.0.0
;; summary: A DeFi lending smart contract utilizing advanced price oracles for accurate asset valuation and risk assessment
;; description: OracleVault enables users to deposit assets as collateral, borrow against them with oracle-based pricing, and earn interest on deposits.

;; traits
(define-trait oracle-trait
  (
    (get-price (uint) (response uint uint))
  )
)

;; token definitions
(define-fungible-token vault-token)

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_BALANCE (err u101))
(define-constant ERR_INSUFFICIENT_COLLATERAL (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_ORACLE_ERROR (err u104))
(define-constant ERR_POSITION_NOT_FOUND (err u105))
(define-constant ERR_LIQUIDATION_THRESHOLD_NOT_MET (err u106))
(define-constant ERR_INVALID_ORACLE (err u107))

;; Basis points for calculations (10000 = 100%)
(define-constant BASIS_POINTS u10000)
(define-constant LIQUIDATION_THRESHOLD u7500) ;; 75%
(define-constant INTEREST_RATE u500) ;; 5% annual
(define-constant SECONDS_PER_YEAR u31536000)

;; data vars
(define-data-var total-deposits uint u0)
(define-data-var total-borrows uint u0)
(define-data-var oracle-contract principal CONTRACT_OWNER)
(define-data-var interest-rate-per-second uint u15854895991) ;; 5% APR in basis points per second

;; data maps
(define-map user-deposits principal uint)
(define-map user-borrows principal uint)
(define-map user-collateral principal uint)
(define-map last-interaction-block principal uint)

;; Oracle price feeds for different assets
(define-map asset-prices uint uint) ;; asset-id -> price in USD (6 decimals)
(define-map asset-oracles uint principal) ;; asset-id -> oracle contract
(define-map supported-assets uint bool) ;; asset-id -> supported

;; Borrowing positions
(define-map borrow-positions 
  principal 
  {
    collateral-amount: uint,
    borrowed-amount: uint,
    last-update-block: uint,
    asset-id: uint
  }
)

;; public functions

;; Initialize the contract with supported assets
(define-public (initialize-asset (asset-id uint) (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set supported-assets asset-id true)
    (map-set asset-oracles asset-id oracle)
    (ok true)
  )
)

;; Update oracle price for an asset
(define-public (update-price (asset-id uint) (price uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (default-to false (map-get? supported-assets asset-id)) ERR_INVALID_ORACLE)
    (map-set asset-prices asset-id price)
    (ok true)
  )
)

;; Deposit STX as collateral
(define-public (deposit-collateral (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (let ((current-collateral (default-to u0 (map-get? user-collateral tx-sender))))
      (map-set user-collateral tx-sender (+ current-collateral amount))
      (var-set total-deposits (+ (var-get total-deposits) amount))
      (map-set last-interaction-block tx-sender block-height)
      (ok amount)
    )
  )
)

;; Withdraw collateral (only if no outstanding borrows or sufficient collateralization)
(define-public (withdraw-collateral (amount uint))
  (let (
    (current-collateral (default-to u0 (map-get? user-collateral tx-sender)))
    (current-borrow (default-to u0 (map-get? user-borrows tx-sender)))
    (remaining-collateral (- current-collateral amount))
  )
    (asserts! (>= current-collateral amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; If user has borrows, check collateralization ratio
    (if (> current-borrow u0)
      (let ((collateral-value (get-stx-value-usd remaining-collateral)))
        (asserts! (>= (* collateral-value BASIS_POINTS) 
                     (* current-borrow LIQUIDATION_THRESHOLD)) 
                 ERR_INSUFFICIENT_COLLATERAL)
      )
      true
    )
    
    (map-set user-collateral tx-sender remaining-collateral)
    (var-set total-deposits (- (var-get total-deposits) amount))
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (ok amount)
  )
)

;; Borrow against collateral
(define-public (borrow (amount uint) (asset-id uint))
  (let (
    (collateral-amount (default-to u0 (map-get? user-collateral tx-sender)))
    (current-borrow (default-to u0 (map-get? user-borrows tx-sender)))
    (collateral-value-usd (get-stx-value-usd collateral-amount))
    (new-borrow-amount (+ current-borrow amount))
  )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> collateral-amount u0) ERR_INSUFFICIENT_COLLATERAL)
    (asserts! (default-to false (map-get? supported-assets asset-id)) ERR_INVALID_ORACLE)
    
    ;; Check collateralization ratio (must maintain 75% LTV)
    (asserts! (>= (* collateral-value-usd BASIS_POINTS) 
                 (* new-borrow-amount LIQUIDATION_THRESHOLD)) 
             ERR_INSUFFICIENT_COLLATERAL)
    
    ;; Update user's borrow position
    (map-set user-borrows tx-sender new-borrow-amount)
    (map-set borrow-positions tx-sender {
      collateral-amount: collateral-amount,
      borrowed-amount: new-borrow-amount,
      last-update-block: block-height,
      asset-id: asset-id
    })
    (map-set last-interaction-block tx-sender block-height)
    (var-set total-borrows (+ (var-get total-borrows) amount))
    
    ;; Mint vault tokens to represent the borrowed amount
    (try! (ft-mint? vault-token amount tx-sender))
    (ok amount)
  )
)

;; Repay borrowed amount
(define-public (repay (amount uint))
  (let (
    (current-borrow (default-to u0 (map-get? user-borrows tx-sender)))
    (interest-owed (calculate-interest tx-sender))
    (total-owed (+ current-borrow interest-owed))
    (repay-amount (if (>= amount total-owed) total-owed amount))
  )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> current-borrow u0) ERR_POSITION_NOT_FOUND)
    
    ;; Burn vault tokens
    (try! (ft-burn? vault-token repay-amount tx-sender))
    
    ;; Update borrow amount
    (let ((new-borrow (if (>= repay-amount total-owed) u0 (- total-owed repay-amount))))
      (map-set user-borrows tx-sender new-borrow)
      (if (is-eq new-borrow u0)
        (map-delete borrow-positions tx-sender)
        (map-set borrow-positions tx-sender (merge 
          (unwrap-panic (map-get? borrow-positions tx-sender))
          { borrowed-amount: new-borrow, last-update-block: block-height }))
      )
      (map-set last-interaction-block tx-sender block-height)
      (var-set total-borrows (- (var-get total-borrows) 
                               (min repay-amount current-borrow)))
      (ok repay-amount)
    )
  )
)

;; Liquidate undercollateralized position
(define-public (liquidate (user principal))
  (let (
    (position (unwrap! (map-get? borrow-positions user) ERR_POSITION_NOT_FOUND))
    (collateral-value (get-stx-value-usd (get collateral-amount position)))
    (borrowed-with-interest (+ (get borrowed-amount position) (calculate-interest user)))
  )
    ;; Check if position is liquidatable (collateral < 75% of debt)
    (asserts! (< (* collateral-value BASIS_POINTS) 
                (* borrowed-with-interest LIQUIDATION_THRESHOLD)) 
             ERR_LIQUIDATION_THRESHOLD_NOT_MET)
    
    ;; Transfer collateral to liquidator (with liquidation bonus)
    (let ((liquidation-amount (get collateral-amount position)))
      (map-delete borrow-positions user)
      (map-set user-collateral user u0)
      (map-set user-borrows user u0)
      (try! (as-contract (stx-transfer? liquidation-amount tx-sender tx-sender)))
      (ok liquidation-amount)
    )
  )
)

;; read only functions

;; Get user's collateral balance
(define-read-only (get-user-collateral (user principal))
  (default-to u0 (map-get? user-collateral user))
)

;; Get user's borrow balance
(define-read-only (get-user-borrow (user principal))
  (default-to u0 (map-get? user-borrows user))
)

;; Get user's borrow position
(define-read-only (get-borrow-position (user principal))
  (map-get? borrow-positions user)
)

;; Get asset price from oracle
(define-read-only (get-asset-price (asset-id uint))
  (default-to u0 (map-get? asset-prices asset-id))
)

;; Check if asset is supported
(define-read-only (is-asset-supported (asset-id uint))
  (default-to false (map-get? supported-assets asset-id))
)

;; Calculate current interest owed for a user
(define-read-only (calculate-interest (user principal))
  (let (
    (last-block (default-to block-height (map-get? last-interaction-block user)))
    (current-borrow (default-to u0 (map-get? user-borrows user)))
    (blocks-elapsed (- block-height last-block))
    (seconds-elapsed (* blocks-elapsed u600)) ;; Assuming 10-minute blocks
  )
    (if (is-eq current-borrow u0)
      u0
      (/ (* current-borrow INTEREST_RATE seconds-elapsed) 
         (* BASIS_POINTS SECONDS_PER_YEAR))
    )
  )
)

;; Get collateralization ratio for a user (returns basis points)
(define-read-only (get-collateralization-ratio (user principal))
  (let (
    (collateral-amount (default-to u0 (map-get? user-collateral user)))
    (borrow-amount (default-to u0 (map-get? user-borrows user)))
    (interest-owed (calculate-interest user))
    (total-debt (+ borrow-amount interest-owed))
  )
    (if (is-eq total-debt u0)
      u0
      (let ((collateral-value-usd (get-stx-value-usd collateral-amount)))
        (/ (* collateral-value-usd BASIS_POINTS) total-debt)
      )
    )
  )
)

;; Get total contract statistics
(define-read-only (get-contract-stats)
  {
    total-deposits: (var-get total-deposits),
    total-borrows: (var-get total-borrows),
    utilization-rate: (if (is-eq (var-get total-deposits) u0) 
                         u0 
                         (/ (* (var-get total-borrows) BASIS_POINTS) 
                            (var-get total-deposits)))
  }
)

;; private functions

;; Convert STX amount to USD value (assuming STX price oracle)
(define-private (get-stx-value-usd (stx-amount uint))
  (let ((stx-price-usd (get-asset-price u1))) ;; Assuming asset-id 1 is STX
    (/ (* stx-amount stx-price-usd) u1000000) ;; Adjust for decimals
  )
)

;; Helper function to get minimum of two values
(define-private (min (a uint) (b uint))
  (if (<= a b) a b)
)
