;; StratumLend - Multi-Layer Collateralized Lending Protocol
;; A sophisticated protocol for secured borrowing on Stacks blockchain

;; Constants
(define-constant PROTOCOL_ADMINISTRATOR tx-sender)
(define-constant ERR_UNAUTHORIZED_ACCESS (err u1001))
(define-constant ERR_COLLATERAL_INSUFFICIENT (err u1002))
(define-constant ERR_POSITION_NOT_FOUND (err u1003))
(define-constant ERR_POSITION_ALREADY_EXISTS (err u1004))
(define-constant ERR_LIQUIDITY_INSUFFICIENT (err u1005))
(define-constant ERR_LIQUIDATION_UNAVAILABLE (err u1006))
(define-constant ERR_INVALID_PARAMETER (err u1007))

;; Protocol parameters
(define-constant LIQUIDATION_THRESHOLD u150) ;; 150% collateralization ratio
(define-constant MINIMUM_COLLATERAL_RATIO u200) ;; 200% minimum collateralization
(define-constant LIQUIDATION_PENALTY u110) ;; 10% liquidation penalty
(define-constant ANNUAL_INTEREST_RATE u500) ;; 5% annual interest rate (basis points)

;; Data structures
(define-map lending-positions
    { account-holder: principal }
    {
        collateral-locked: uint,
        principal-borrowed: uint,
        rate-applied: uint,
        position-opened: uint,
        last-interaction: uint,
        position-active: bool
    }
)

(define-map account-ledger
    { account: principal }
    { holdings: uint }
)

;; Protocol metrics
(define-data-var aggregate-borrowed uint u0)
(define-data-var aggregate-collateral uint u0)
(define-data-var treasury-reserves uint u0)

;; Get lending position information
(define-read-only (get-lending-position (account-holder principal))
    (map-get? lending-positions { account-holder: account-holder })
)

;; Get account holdings
(define-read-only (get-account-balance (account principal))
    (default-to u0 (get holdings (map-get? account-ledger { account: account })))
)

;; Calculate collateralization ratio
(define-read-only (get-collateralization-ratio (account-holder principal))
    (match (get-lending-position account-holder)
        position-data 
        (if (> (get principal-borrowed position-data) u0)
            (ok (/ (* (get collateral-locked position-data) u100) (get principal-borrowed position-data)))
            (ok u0))
        (err ERR_POSITION_NOT_FOUND)
    )
)

;; Calculate accrued interest
(define-read-only (calculate-accrued-interest (account-holder principal))
    (match (get-lending-position account-holder)
        position-data
        (let (
            (blocks-elapsed (- block-height (get last-interaction position-data)))
            (principal-outstanding (get principal-borrowed position-data))
            (interest-accrued (/ (* (* principal-outstanding (get rate-applied position-data)) blocks-elapsed) u52560000)) ;; Approximate blocks per year
        )
        (ok interest-accrued))
        (err ERR_POSITION_NOT_FOUND)
    )
)

;; Deposit collateral and initialize position
(define-public (initialize-position (collateral-amount uint))
    (let (
        (existing-position (get-lending-position tx-sender))
        (maximum-borrowable (/ (* collateral-amount u100) MINIMUM_COLLATERAL_RATIO))
    )
    (asserts! (is-none existing-position) ERR_POSITION_ALREADY_EXISTS)
    (asserts! (> collateral-amount u0) ERR_INVALID_PARAMETER)
    
    ;; Transfer collateral to protocol
    (try! (stx-transfer? collateral-amount tx-sender (as-contract tx-sender)))
    
    ;; Initialize lending position
    (map-set lending-positions
        { account-holder: tx-sender }
        {
            collateral-locked: collateral-amount,
            principal-borrowed: u0,
            rate-applied: ANNUAL_INTEREST_RATE,
            position-opened: block-height,
            last-interaction: block-height,
            position-active: true
        }
    )
    
    ;; Update protocol metrics
    (var-set aggregate-collateral (+ (var-get aggregate-collateral) collateral-amount))
    
    (ok maximum-borrowable)
    )
)

;; Borrow against locked collateral
(define-public (execute-borrow (borrow-amount uint))
    (match (get-lending-position tx-sender)
        position-data
        (let (
            (updated-principal (+ (get principal-borrowed position-data) borrow-amount))
            (collateral-locked (get collateral-locked position-data))
            (resulting-ratio (/ (* collateral-locked u100) updated-principal))
        )
        (asserts! (>= resulting-ratio MINIMUM_COLLATERAL_RATIO) ERR_COLLATERAL_INSUFFICIENT)
        (asserts! (> borrow-amount u0) ERR_INVALID_PARAMETER)
        
        ;; Transfer borrowed funds to account holder
        (try! (as-contract (stx-transfer? borrow-amount tx-sender tx-sender)))
        
        ;; Update lending position
        (map-set lending-positions
            { account-holder: tx-sender }
            (merge position-data { principal-borrowed: updated-principal })
        )
        
        ;; Update protocol metrics
        (var-set aggregate-borrowed (+ (var-get aggregate-borrowed) borrow-amount))
        
        (ok updated-principal)
        )
        ERR_POSITION_NOT_FOUND
    )
)

;; Repay outstanding debt
(define-public (execute-repayment (repayment-amount uint))
    (match (get-lending-position tx-sender)
        position-data
        (let (
            (current-principal (get principal-borrowed position-data))
            (interest-outstanding (unwrap! (calculate-accrued-interest tx-sender) ERR_POSITION_NOT_FOUND))
            (total-obligation (+ current-principal interest-outstanding))
            (actual-payment (if (>= repayment-amount total-obligation) total-obligation repayment-amount))
            (remaining-principal (if (>= repayment-amount total-obligation) u0 (- current-principal actual-payment)))
        )
        (asserts! (> repayment-amount u0) ERR_INVALID_PARAMETER)
        
        ;; Transfer payment to protocol
        (try! (stx-transfer? actual-payment tx-sender (as-contract tx-sender)))
        
        ;; Update lending position
        (map-set lending-positions
            { account-holder: tx-sender }
            (merge position-data { 
                principal-borrowed: remaining-principal,
                last-interaction: block-height
            })
        )
        
        ;; Update protocol metrics
        (var-set aggregate-borrowed (- (var-get aggregate-borrowed) (- current-principal remaining-principal)))
        (var-set treasury-reserves (+ (var-get treasury-reserves) interest-outstanding))
        
        (ok remaining-principal)
        )
        ERR_POSITION_NOT_FOUND
    )
)

;; Withdraw unlocked collateral
(define-public (withdraw-collateral (withdrawal-amount uint))
    (match (get-lending-position tx-sender)
        position-data
        (let (
            (collateral-locked (get collateral-locked position-data))
            (principal-outstanding (get principal-borrowed position-data))
        )
        (asserts! (is-eq principal-outstanding u0) ERR_COLLATERAL_INSUFFICIENT)
        (asserts! (<= withdrawal-amount collateral-locked) ERR_COLLATERAL_INSUFFICIENT)
        
        ;; Transfer collateral to account holder
        (try! (as-contract (stx-transfer? withdrawal-amount tx-sender tx-sender)))
        
        ;; Update or close position
        (if (is-eq withdrawal-amount collateral-locked)
            ;; Close position entirely
            (map-delete lending-positions { account-holder: tx-sender })
            ;; Reduce collateral
            (map-set lending-positions
                { account-holder: tx-sender }
                (merge position-data { collateral-locked: (- collateral-locked withdrawal-amount) })
            )
        )
        
        ;; Update protocol metrics
        (var-set aggregate-collateral (- (var-get aggregate-collateral) withdrawal-amount))
        
        (ok (- collateral-locked withdrawal-amount))
        )
        ERR_POSITION_NOT_FOUND
    )
)

;; Liquidate undercollateralized position
(define-public (execute-liquidation (account-holder principal))
    (match (get-lending-position account-holder)
        position-data
        (let (
            (collateralization-ratio (unwrap! (get-collateralization-ratio account-holder) ERR_POSITION_NOT_FOUND))
            (collateral-locked (get collateral-locked position-data))
            (principal-outstanding (get principal-borrowed position-data))
            (liquidation-reward (/ (* principal-outstanding LIQUIDATION_PENALTY) u100))
        )
        (asserts! (< collateralization-ratio LIQUIDATION_THRESHOLD) ERR_LIQUIDATION_UNAVAILABLE)
        
        ;; Liquidator settles the debt
        (try! (stx-transfer? principal-outstanding tx-sender (as-contract tx-sender)))
        
        ;; Liquidator receives collateral with penalty bonus
        (try! (as-contract (stx-transfer? liquidation-reward tx-sender tx-sender)))
        
        ;; Close the lending position
        (map-delete lending-positions { account-holder: account-holder })
        
        ;; Update protocol metrics
        (var-set aggregate-borrowed (- (var-get aggregate-borrowed) principal-outstanding))
        (var-set aggregate-collateral (- (var-get aggregate-collateral) collateral-locked))
        
        (ok liquidation-reward)
        )
        ERR_POSITION_NOT_FOUND
    )
)

;; Protocol statistics
(define-read-only (get-protocol-metrics)
    {
        aggregate-borrowed: (var-get aggregate-borrowed),
        aggregate-collateral: (var-get aggregate-collateral),
        treasury-reserves: (var-get treasury-reserves),
        liquidation-threshold: LIQUIDATION_THRESHOLD,
        minimum-collateral-ratio: MINIMUM_COLLATERAL_RATIO,
        annual-interest-rate: ANNUAL_INTEREST_RATE
    }
)