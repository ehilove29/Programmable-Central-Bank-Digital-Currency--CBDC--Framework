;; Programmable Central Bank Digital Currency (CBDC) Framework
;; A comprehensive smart contract for digital currency with programmable features

;; ===========================================
;; CONSTANTS AND ERROR CODES
;; ===========================================

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_BALANCE (err u101))
(define-constant ERR_FROZEN_ACCOUNT (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_TRANSFER_LIMIT_EXCEEDED (err u104))
(define-constant ERR_INVALID_PARAMETERS (err u105))
(define-constant ERR_EXPIRED_CONDITION (err u106))
(define-constant ERR_CONDITIONS_NOT_MET (err u107))

;; Maximum values for safety
(define-constant MAX_SUPPLY u1000000000000000) ;; 1 billion with 6 decimals
(define-constant MAX_TRANSFER_AMOUNT u100000000) ;; 100 with 6 decimals

;; ===========================================
;; DATA VARIABLES
;; ===========================================

;; Central Bank Configuration
(define-data-var central-bank principal CONTRACT_OWNER)
(define-data-var total-supply uint u0)
(define-data-var currency-name (string-ascii 32) "Digital Currency")
(define-data-var currency-symbol (string-ascii 10) "DCUR")
(define-data-var decimals uint u6)

;; System Configuration
(define-data-var system-frozen bool false)
(define-data-var transaction-counter uint u0)
(define-data-var compliance-enabled bool true)

;; ===========================================
;; DATA MAPS
;; ===========================================

;; Account Management
(define-map balances principal uint)
(define-map account-status principal {
    frozen: bool,
    kyc-verified: bool,
    account-type: (string-ascii 20),
    created-at: uint
})

;; Transfer Limits and Controls
(define-map daily-transfer-limits principal uint)
(define-map daily-transfer-used principal { amount: uint, day: uint })
(define-map authorized-operators principal bool)

;; Programmable Features
(define-map conditional-transfers uint {
    sender: principal,
    recipient: principal,
    amount: uint,
    condition-type: (string-ascii 20),
    condition-value: uint,
    expires-at: uint,
    executed: bool
})

(define-map scheduled-transfers uint {
    sender: principal,
    recipient: principal,
    amount: uint,
    execute-at: uint,
    recurring: bool,
    interval: uint,
    executed: bool
})

;; Compliance and Monitoring
(define-map transaction-log uint {
    from: principal,
    to: principal,
    amount: uint,
    timestamp: uint,
    tx-type: (string-ascii 20)
})

(define-map blacklisted-addresses principal bool)
(define-map whitelisted-addresses principal bool)

;; Interest and Rewards
(define-map savings-accounts principal {
    balance: uint,
    rate: uint,
    last-update: uint
})

;; ===========================================
;; PRIVATE FUNCTIONS
;; ===========================================

;; Check if caller is central bank
(define-private (is-central-bank (caller principal))
    (is-eq caller (var-get central-bank))
)

;; Check if account is frozen
(define-private (is-account-frozen (account principal))
    (default-to false (get frozen (map-get? account-status account)))
)

;; Check if system is operational
(define-private (is-system-operational)
    (not (var-get system-frozen))
)

;; Get current day (simplified using transaction counter)
(define-private (get-current-day)
    (/ (var-get transaction-counter) u1000) ;; Simplified day calculation
)

;; Increment transaction counter
(define-private (increment-tx-counter)
    (var-set transaction-counter (+ (var-get transaction-counter) u1))
)

;; Log transaction
(define-private (log-transaction (from principal) (to principal) (amount uint) (tx-type (string-ascii 20)))
    (let ((counter (var-get transaction-counter)))
        (map-set transaction-log counter {
            from: from,
            to: to,
            amount: amount,
            timestamp: counter,
            tx-type: tx-type
        })
    )
)

;; Validate transfer amount
(define-private (is-valid-amount (amount uint))
    (and (> amount u0) (<= amount MAX_TRANSFER_AMOUNT))
)

;; Check daily transfer limit
(define-private (check-daily-limit (account principal) (amount uint))
    (let (
        (limit (default-to u0 (map-get? daily-transfer-limits account)))
        (current-day (get-current-day))
        (usage (map-get? daily-transfer-used account))
    )
        (if (is-eq limit u0)
            true
            (match usage
                current-usage (if (is-eq (get day current-usage) current-day)
                                (>= limit (+ (get amount current-usage) amount))
                                true)
                true
            )
        )
    )
)

;; Update daily transfer usage
(define-private (update-daily-usage (account principal) (amount uint))
    (let (
        (current-day (get-current-day))
        (usage (map-get? daily-transfer-used account))
    )
        (match usage
            current-usage (if (is-eq (get day current-usage) current-day)
                            (map-set daily-transfer-used account {
                                amount: (+ (get amount current-usage) amount),
                                day: current-day
                            })
                            (map-set daily-transfer-used account {
                                amount: amount,
                                day: current-day
                            }))
            (map-set daily-transfer-used account {
                amount: amount,
                day: current-day
            })
        )
    )
)

;; ===========================================
;; PUBLIC FUNCTIONS - BASIC CURRENCY OPERATIONS
;; ===========================================

;; Initialize account
(define-public (initialize-account (account principal) (account-type (string-ascii 20)))
    (if (is-central-bank tx-sender)
        (begin
            (map-set account-status account {
                frozen: false,
                kyc-verified: false,
                account-type: account-type,
                created-at: (var-get transaction-counter)
            })
            (map-set balances account u0)
            (ok true)
        )
        ERR_UNAUTHORIZED
    )
)

;; Mint new currency
(define-public (mint (recipient principal) (amount uint))
    (if (and (is-central-bank tx-sender) (is-system-operational))
        (if (is-valid-amount amount)
            (if (not (is-account-frozen recipient))
                (let (
                    (current-balance (default-to u0 (map-get? balances recipient)))
                    (new-total-supply (+ (var-get total-supply) amount))
                )
                    (if (<= new-total-supply MAX_SUPPLY)
                        (begin
                            (map-set balances recipient (+ current-balance amount))
                            (var-set total-supply new-total-supply)
                            (increment-tx-counter)
                            (log-transaction tx-sender recipient amount "mint")
                            (ok true)
                        )
                        ERR_INVALID_AMOUNT
                    )
                )
                ERR_FROZEN_ACCOUNT
            )
            ERR_INVALID_AMOUNT
        )
        ERR_UNAUTHORIZED
    )
)

;; Burn currency
(define-public (burn (amount uint))
    (let ((current-balance (default-to u0 (map-get? balances tx-sender))))
        (if (and (is-valid-amount amount) (>= current-balance amount))
            (if (not (is-account-frozen tx-sender))
                (begin
                    (map-set balances tx-sender (- current-balance amount))
                    (var-set total-supply (- (var-get total-supply) amount))
                    (increment-tx-counter)
                    (log-transaction tx-sender tx-sender amount "burn")
                    (ok true)
                )
                ERR_FROZEN_ACCOUNT
            )
            ERR_INSUFFICIENT_BALANCE
        )
    )
)

;; Standard transfer
(define-public (transfer (recipient principal) (amount uint))
    (if (is-system-operational)
        (if (is-valid-amount amount)
            (if (and (not (is-account-frozen tx-sender)) (not (is-account-frozen recipient)))
                (if (check-daily-limit tx-sender amount)
                    (let (
                        (sender-balance (default-to u0 (map-get? balances tx-sender)))
                        (recipient-balance (default-to u0 (map-get? balances recipient)))
                    )
                        (if (>= sender-balance amount)
                            (begin
                                (map-set balances tx-sender (- sender-balance amount))
                                (map-set balances recipient (+ recipient-balance amount))
                                (update-daily-usage tx-sender amount)
                                (increment-tx-counter)
                                (log-transaction tx-sender recipient amount "transfer")
                                (ok true)
                            )
                            ERR_INSUFFICIENT_BALANCE
                        )
                    )
                    ERR_TRANSFER_LIMIT_EXCEEDED
                )
                ERR_FROZEN_ACCOUNT
            )
            ERR_INVALID_AMOUNT
        )
        ERR_UNAUTHORIZED
    )
)

;; ===========================================
;; PROGRAMMABLE FEATURES
;; ===========================================

;; Create conditional transfer
(define-public (create-conditional-transfer 
    (recipient principal) 
    (amount uint) 
    (condition-type (string-ascii 20)) 
    (condition-value uint)
    (expires-in uint))
    (if (is-system-operational)
        (if (is-valid-amount amount)
            (let (
                (sender-balance (default-to u0 (map-get? balances tx-sender)))
                (transfer-id (var-get transaction-counter))
                (expires-at (+ (var-get transaction-counter) expires-in))
            )
                (if (>= sender-balance amount)
                    (if (and (not (is-account-frozen tx-sender)) (not (is-account-frozen recipient)))
                        (begin
                            ;; Lock the amount
                            (map-set balances tx-sender (- sender-balance amount))
                            ;; Create conditional transfer
                            (map-set conditional-transfers transfer-id {
                                sender: tx-sender,
                                recipient: recipient,
                                amount: amount,
                                condition-type: condition-type,
                                condition-value: condition-value,
                                expires-at: expires-at,
                                executed: false
                            })
                            (increment-tx-counter)
                            (log-transaction tx-sender recipient amount "conditional-create")
                            (ok transfer-id)
                        )
                        ERR_FROZEN_ACCOUNT
                    )
                    ERR_INSUFFICIENT_BALANCE
                )
            )
            ERR_INVALID_AMOUNT
        )
        ERR_UNAUTHORIZED
    )
)

;; Execute conditional transfer
(define-public (execute-conditional-transfer (transfer-id uint) (condition-proof uint))
    (match (map-get? conditional-transfers transfer-id)
        transfer-data (if (not (get executed transfer-data))
                        (if (< (var-get transaction-counter) (get expires-at transfer-data))
                            (if (is-eq condition-proof (get condition-value transfer-data))
                                (let ((recipient-balance (default-to u0 (map-get? balances (get recipient transfer-data)))))
                                    (map-set balances (get recipient transfer-data) 
                                            (+ recipient-balance (get amount transfer-data)))
                                    (map-set conditional-transfers transfer-id 
                                            (merge transfer-data { executed: true }))
                                    (increment-tx-counter)
                                    (log-transaction (get sender transfer-data) (get recipient transfer-data) 
                                                   (get amount transfer-data) "conditional-execute")
                                    (ok true)
                                )
                                ERR_CONDITIONS_NOT_MET
                            )
                            ERR_EXPIRED_CONDITION
                        )
                        ERR_INVALID_PARAMETERS
                    )
        ERR_INVALID_PARAMETERS
    )
)

;; Cancel expired conditional transfer
(define-public (cancel-conditional-transfer (transfer-id uint))
    (match (map-get? conditional-transfers transfer-id)
        transfer-data (if (and (not (get executed transfer-data))
                              (>= (var-get transaction-counter) (get expires-at transfer-data))
                              (is-eq tx-sender (get sender transfer-data)))
                        (let ((sender-balance (default-to u0 (map-get? balances (get sender transfer-data)))))
                            (map-set balances (get sender transfer-data) 
                                    (+ sender-balance (get amount transfer-data)))
                            (map-set conditional-transfers transfer-id 
                                    (merge transfer-data { executed: true }))
                            (increment-tx-counter)
                            (ok true)
                        )
                        ERR_UNAUTHORIZED
                    )
        ERR_INVALID_PARAMETERS
    )
)

;; Schedule future transfer
(define-public (schedule-transfer 
    (recipient principal) 
    (amount uint) 
    (execute-after uint)
    (recurring bool)
    (interval uint))
    (if (is-system-operational)
        (if (is-valid-amount amount)
            (let (
                (sender-balance (default-to u0 (map-get? balances tx-sender)))
                (transfer-id (var-get transaction-counter))
                (execute-at (+ (var-get transaction-counter) execute-after))
            )
                (if (>= sender-balance amount)
                    (if (and (not (is-account-frozen tx-sender)) (not (is-account-frozen recipient)))
                        (begin
                            ;; Lock the amount for scheduled transfer
                            (map-set balances tx-sender (- sender-balance amount))
                            ;; Create scheduled transfer
                            (map-set scheduled-transfers transfer-id {
                                sender: tx-sender,
                                recipient: recipient,
                                amount: amount,
                                execute-at: execute-at,
                                recurring: recurring,
                                interval: interval,
                                executed: false
                            })
                            (increment-tx-counter)
                            (log-transaction tx-sender recipient amount "schedule-create")
                            (ok transfer-id)
                        )
                        ERR_FROZEN_ACCOUNT
                    )
                    ERR_INSUFFICIENT_BALANCE
                )
            )
            ERR_INVALID_AMOUNT
        )
        ERR_UNAUTHORIZED
    )
)

;; Execute scheduled transfer
(define-public (execute-scheduled-transfer (transfer-id uint))
    (match (map-get? scheduled-transfers transfer-id)
        transfer-data (if (not (get executed transfer-data))
                        (if (>= (var-get transaction-counter) (get execute-at transfer-data))
                            (let ((recipient-balance (default-to u0 (map-get? balances (get recipient transfer-data)))))
                                (map-set balances (get recipient transfer-data) 
                                        (+ recipient-balance (get amount transfer-data)))
                                (if (get recurring transfer-data)
                                    (map-set scheduled-transfers transfer-id 
                                            (merge transfer-data { 
                                                execute-at: (+ (get execute-at transfer-data) (get interval transfer-data))
                                            }))
                                    (map-set scheduled-transfers transfer-id 
                                            (merge transfer-data { executed: true }))
                                )
                                (increment-tx-counter)
                                (log-transaction (get sender transfer-data) (get recipient transfer-data) 
                                               (get amount transfer-data) "schedule-execute")
                                (ok true)
                            )
                            ERR_INVALID_PARAMETERS
                        )
                        ERR_INVALID_PARAMETERS
                    )
        ERR_INVALID_PARAMETERS
    )
)

;; ===========================================
;; COMPLIANCE AND ADMINISTRATION
;; ===========================================

;; Freeze/Unfreeze account
(define-public (set-account-frozen (account principal) (frozen bool))
    (if (is-central-bank tx-sender)
        (match (map-get? account-status account)
            current-status (begin
                            (map-set account-status account (merge current-status { frozen: frozen }))
                            (increment-tx-counter)
                            (ok true)
                        )
            ERR_INVALID_PARAMETERS
        )
        ERR_UNAUTHORIZED
    )
)

;; Set KYC status
(define-public (set-kyc-verified (account principal) (verified bool))
    (if (is-central-bank tx-sender)
        (match (map-get? account-status account)
            current-status (begin
                            (map-set account-status account (merge current-status { kyc-verified: verified }))
                            (increment-tx-counter)
                            (ok true)
                        )
            ERR_INVALID_PARAMETERS
        )
        ERR_UNAUTHORIZED
    )
)

;; Set daily transfer limit
(define-public (set-daily-transfer-limit (account principal) (limit uint))
    (if (is-central-bank tx-sender)
        (begin
            (map-set daily-transfer-limits account limit)
            (increment-tx-counter)
            (ok true)
        )
        ERR_UNAUTHORIZED
    )
)

;; Emergency system freeze
(define-public (set-system-frozen (frozen bool))
    (if (is-central-bank tx-sender)
        (begin
            (var-set system-frozen frozen)
            (increment-tx-counter)
            (ok true)
        )
        ERR_UNAUTHORIZED
    )
)

;; ===========================================
;; READ-ONLY FUNCTIONS
;; ===========================================

;; Get balance
(define-read-only (get-balance (account principal))
    (default-to u0 (map-get? balances account))
)

;; Get account status
(define-read-only (get-account-status (account principal))
    (map-get? account-status account)
)

;; Get total supply
(define-read-only (get-total-supply)
    (var-get total-supply)
)

;; Get currency info
(define-read-only (get-currency-info)
    {
        name: (var-get currency-name),
        symbol: (var-get currency-symbol),
        decimals: (var-get decimals),
        total-supply: (var-get total-supply)
    }
)

;; Get conditional transfer details
(define-read-only (get-conditional-transfer (transfer-id uint))
    (map-get? conditional-transfers transfer-id)
)

;; Get scheduled transfer details
(define-read-only (get-scheduled-transfer (transfer-id uint))
    (map-get? scheduled-transfers transfer-id)
)

;; Get transaction log
(define-read-only (get-transaction-log (tx-id uint))
    (map-get? transaction-log tx-id)
)

;; Get current transaction counter (used as timestamp)
(define-read-only (get-current-timestamp)
    (var-get transaction-counter)
)

;; Check if account is operational
(define-read-only (is-account-operational (account principal))
    (and 
        (is-system-operational)
        (not (is-account-frozen account))
        (is-some (map-get? account-status account))
    )
)