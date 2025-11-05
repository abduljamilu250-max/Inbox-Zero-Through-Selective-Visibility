;; title: reply-later-forever-queue
;; version: 1.0.0
;; summary: Snoozes messages until they are someone else's problem
;; description: A decentralized queue system for managing deferred responses
;;              with automatic responsibility delegation over time.

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_MESSAGE_NOT_FOUND (err u201))
(define-constant ERR_ALREADY_SNOOZED (err u202))
(define-constant ERR_NOT_SNOOZED (err u203))
(define-constant ERR_INVALID_DURATION (err u204))
(define-constant ERR_MESSAGE_ALREADY_EXISTS (err u205))
(define-constant ERR_DELEGATION_FAILED (err u206))
(define-constant ERR_INVALID_PRIORITY (err u207))

;; Snooze duration constants (in blocks)
(define-constant SNOOZE_SHORT u144)      ;; ~1 day
(define-constant SNOOZE_MEDIUM u432)     ;; ~3 days
(define-constant SNOOZE_LONG u1008)      ;; ~1 week
(define-constant SNOOZE_FOREVER u10000)  ;; ~69 days

;; Priority levels
(define-constant PRIORITY_LOW u1)
(define-constant PRIORITY_MEDIUM u2)
(define-constant PRIORITY_HIGH u3)
(define-constant PRIORITY_URGENT u4)

;; Delegation threshold in blocks
(define-constant DELEGATION_THRESHOLD u2016) ;; ~2 weeks

;; Data Variables
(define-data-var total-snoozed-messages uint u0)
(define-data-var total-delegations uint u0)
(define-data-var queue-enabled bool true)

;; Data Maps
;; Main snoozed message queue
(define-map snoozed-messages
  { message-id: uint }
  {
    owner: principal,
    subject: (string-ascii 100),
    snoozed-at: uint,
    wake-up-at: uint,
    snooze-count: uint,
    priority: uint,
    delegated-to: (optional principal),
    is-active: bool
  }
)

;; User queue index
(define-map user-queue
  { user: principal, message-id: uint }
  { wake-up-at: uint }
)

;; Delegation tracking
(define-map delegations
  { message-id: uint, delegated-to: principal }
  { delegated-at: uint, accepted: bool }
)

;; User statistics
(define-map user-snooze-stats
  { user: principal }
  {
    total-snoozed: uint,
    active-snoozed: uint,
    delegated-away: uint,
    delegated-received: uint
  }
)

;; Public Functions

;; Snooze a message with custom duration
(define-public (snooze-message (message-id uint) (subject (string-ascii 100)) (duration uint) (priority uint))
  (let
    (
      (wake-up-block (+ stacks-block-height duration))
    )
    ;; Validations
    (asserts! (is-none (map-get? snoozed-messages { message-id: message-id })) ERR_MESSAGE_ALREADY_EXISTS)
    (asserts! (> duration u0) ERR_INVALID_DURATION)
    (asserts! (and (>= priority PRIORITY_LOW) (<= priority PRIORITY_URGENT)) ERR_INVALID_PRIORITY)
    
    ;; Create snoozed message record
    (map-set snoozed-messages
      { message-id: message-id }
      {
        owner: tx-sender,
        subject: subject,
        snoozed-at: stacks-block-height,
        wake-up-at: wake-up-block,
        snooze-count: u1,
        priority: priority,
        delegated-to: none,
        is-active: true
      }
    )
    
    ;; Update user queue index
    (map-set user-queue
      { user: tx-sender, message-id: message-id }
      { wake-up-at: wake-up-block }
    )
    
    ;; Update statistics
    (update-snooze-stats tx-sender true)
    (var-set total-snoozed-messages (+ (var-get total-snoozed-messages) u1))
    
    (ok message-id)
  )
)

;; Snooze with predefined duration
(define-public (quick-snooze (message-id uint) (subject (string-ascii 100)) (duration-type (string-ascii 10)))
  (let
    (
      (duration (get-predefined-duration duration-type))
    )
    (snooze-message message-id subject duration PRIORITY_MEDIUM)
  )
)

;; Re-snooze an existing message
(define-public (re-snooze (message-id uint) (additional-duration uint))
  (let
    (
      (message-data (unwrap! (map-get? snoozed-messages { message-id: message-id }) ERR_MESSAGE_NOT_FOUND))
    )
    ;; Only owner can re-snooze
    (asserts! (is-eq tx-sender (get owner message-data)) ERR_UNAUTHORIZED)
    (asserts! (get is-active message-data) ERR_NOT_SNOOZED)
    
    ;; Update wake-up time
    (map-set snoozed-messages
      { message-id: message-id }
      (merge message-data {
        wake-up-at: (+ (get wake-up-at message-data) additional-duration),
        snooze-count: (+ (get snooze-count message-data) u1)
      })
    )
    
    (ok true)
  )
)

;; Delegate message to another user
(define-public (delegate-message (message-id uint) (delegate-to principal))
  (let
    (
      (message-data (unwrap! (map-get? snoozed-messages { message-id: message-id }) ERR_MESSAGE_NOT_FOUND))
    )
    ;; Validations
    (asserts! (is-eq tx-sender (get owner message-data)) ERR_UNAUTHORIZED)
    (asserts! (get is-active message-data) ERR_NOT_SNOOZED)
    (asserts! (not (is-eq tx-sender delegate-to)) ERR_DELEGATION_FAILED)
    
    ;; Update message with delegation
    (map-set snoozed-messages
      { message-id: message-id }
      (merge message-data {
        delegated-to: (some delegate-to)
      })
    )
    
    ;; Record delegation
    (map-set delegations
      { message-id: message-id, delegated-to: delegate-to }
      { delegated-at: stacks-block-height, accepted: false }
    )
    
    ;; Update statistics
    (update-delegation-stats tx-sender delegate-to)
    (var-set total-delegations (+ (var-get total-delegations) u1))
    
    (ok true)
  )
)

;; Auto-delegate old messages
(define-public (auto-delegate-old-message (message-id uint) (delegate-to principal))
  (let
    (
      (message-data (unwrap! (map-get? snoozed-messages { message-id: message-id }) ERR_MESSAGE_NOT_FOUND))
      (message-age (- stacks-block-height (get snoozed-at message-data)))
    )
    ;; Check if message is old enough
    (asserts! (>= message-age DELEGATION_THRESHOLD) ERR_INVALID_DURATION)
    (delegate-message message-id delegate-to)
  )
)

;; Wake up a message (mark as no longer snoozed)
(define-public (wake-up-message (message-id uint))
  (let
    (
      (message-data (unwrap! (map-get? snoozed-messages { message-id: message-id }) ERR_MESSAGE_NOT_FOUND))
    )
    ;; Only owner can wake up
    (asserts! (is-eq tx-sender (get owner message-data)) ERR_UNAUTHORIZED)
    (asserts! (get is-active message-data) ERR_NOT_SNOOZED)
    
    ;; Mark as inactive
    (map-set snoozed-messages
      { message-id: message-id }
      (merge message-data { is-active: false })
    )
    
    ;; Update statistics
    (update-snooze-stats tx-sender false)
    
    (ok true)
  )
)

;; Toggle queue status (owner only)
(define-public (toggle-queue)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set queue-enabled (not (var-get queue-enabled)))
    (ok (var-get queue-enabled))
  )
)

;; Read-Only Functions

;; Get snoozed message details
(define-read-only (get-snoozed-message (message-id uint))
  (map-get? snoozed-messages { message-id: message-id })
)

;; Check if message should wake up
(define-read-only (should-wake-up (message-id uint))
  (match (map-get? snoozed-messages { message-id: message-id })
    message-data
      (ok (and
        (>= stacks-block-height (get wake-up-at message-data))
        (get is-active message-data)
      ))
    (err ERR_MESSAGE_NOT_FOUND)
  )
)

;; Get user snooze statistics
(define-read-only (get-user-snooze-stats (user principal))
  (default-to
    { total-snoozed: u0, active-snoozed: u0, delegated-away: u0, delegated-received: u0 }
    (map-get? user-snooze-stats { user: user })
  )
)

;; Get total queue statistics
(define-read-only (get-queue-stats)
  (ok {
    total-snoozed: (var-get total-snoozed-messages),
    total-delegations: (var-get total-delegations),
    queue-enabled: (var-get queue-enabled)
  })
)

;; Get delegation info
(define-read-only (get-delegation-info (message-id uint) (delegate-to principal))
  (map-get? delegations { message-id: message-id, delegated-to: delegate-to })
)

;; Check if user has message in queue
(define-read-only (has-message-in-queue (user principal) (message-id uint))
  (is-some (map-get? user-queue { user: user, message-id: message-id }))
)

;; Private Functions

;; Get predefined snooze duration
(define-private (get-predefined-duration (duration-type (string-ascii 10)))
  (if (is-eq duration-type "short")
    SNOOZE_SHORT
    (if (is-eq duration-type "medium")
      SNOOZE_MEDIUM
      (if (is-eq duration-type "long")
        SNOOZE_LONG
        SNOOZE_FOREVER
      )
    )
  )
)

;; Update snooze statistics
(define-private (update-snooze-stats (user principal) (is-snooz bool))
  (let
    (
      (current-stats (default-to
        { total-snoozed: u0, active-snoozed: u0, delegated-away: u0, delegated-received: u0 }
        (map-get? user-snooze-stats { user: user })
      ))
    )
    (map-set user-snooze-stats
      { user: user }
      {
        total-snoozed: (if is-snooz (+ (get total-snoozed current-stats) u1) (get total-snoozed current-stats)),
        active-snoozed: (if is-snooz
                          (+ (get active-snoozed current-stats) u1)
                          (- (get active-snoozed current-stats) u1)),
        delegated-away: (get delegated-away current-stats),
        delegated-received: (get delegated-received current-stats)
      }
    )
  )
)

;; Update delegation statistics
(define-private (update-delegation-stats (from-user principal) (to-user principal))
  (begin
    ;; Update sender stats
    (let
      (
        (from-stats (default-to
          { total-snoozed: u0, active-snoozed: u0, delegated-away: u0, delegated-received: u0 }
          (map-get? user-snooze-stats { user: from-user })
        ))
      )
      (map-set user-snooze-stats
        { user: from-user }
        (merge from-stats { delegated-away: (+ (get delegated-away from-stats) u1) })
      )
    )
    ;; Update receiver stats
    (let
      (
        (to-stats (default-to
          { total-snoozed: u0, active-snoozed: u0, delegated-away: u0, delegated-received: u0 }
          (map-get? user-snooze-stats { user: to-user })
        ))
      )
      (map-set user-snooze-stats
        { user: to-user }
        (merge to-stats { delegated-received: (+ (get delegated-received to-stats) u1) })
      )
    )
  )
)

