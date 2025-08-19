;; Compliance Contract
;; Ensures regulatory compliance for critical applications

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u500))
(define-constant ERR-COMPLIANCE-NOT-FOUND (err u501))
(define-constant ERR-INVALID-INPUT (err u502))
(define-constant ERR-CERTIFICATION-EXPIRED (err u503))
(define-constant ERR-AUDIT-FAILED (err u504))

;; Data Variables
(define-data-var next-compliance-id uint u1)
(define-data-var next-audit-id uint u1)

;; Data Maps
(define-map compliance-frameworks
  { framework-id: uint }
  {
    name: (string-ascii 100),
    description: (string-ascii 300),
    requirements: (string-ascii 500),
    authority: (string-ascii 100),
    active: bool,
    created-at: uint
  }
)

(define-map job-compliance
  { job-id: uint }
  {
    framework-ids: (list 5 uint),
    compliance-status: (string-ascii 20),
    certified-by: (optional principal),
    certification-date: uint,
    expiry-date: uint,
    audit-trail: (string-ascii 300)
  }
)

(define-map compliance-audits
  { audit-id: uint }
  {
    job-id: uint,
    auditor: principal,
    framework-id: uint,
    audit-date: uint,
    result: (string-ascii 20),
    findings: (string-ascii 400),
    recommendations: (string-ascii 400),
    next-audit-due: uint
  }
)

(define-map authorized-auditors
  { auditor: principal }
  {
    name: (string-ascii 100),
    certifications: (string-ascii 200),
    authorized-frameworks: (list 10 uint),
    active: bool,
    authorized-at: uint
  }
)

(define-map compliance-violations
  { violation-id: uint }
  {
    job-id: uint,
    framework-id: uint,
    violation-type: (string-ascii 100),
    severity: uint,
    description: (string-ascii 300),
    reported-by: principal,
    reported-at: uint,
    resolved: bool
  }
)

;; Public Functions

;; Add compliance framework
(define-public (add-compliance-framework (name (string-ascii 100)) (description (string-ascii 300)) (requirements (string-ascii 500)) (authority (string-ascii 100)))
  (let ((framework-id (var-get next-compliance-id)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len authority) u0) ERR-INVALID-INPUT)

    (map-set compliance-frameworks
      { framework-id: framework-id }
      {
        name: name,
        description: description,
        requirements: requirements,
        authority: authority,
        active: true,
        created-at: block-height
      }
    )

    (var-set next-compliance-id (+ framework-id u1))
    (ok framework-id)
  )
)

;; Set job compliance requirements
(define-public (set-job-compliance (job-id uint) (framework-ids (list 5 uint)))
  (begin
    (asserts! (> (len framework-ids) u0) ERR-INVALID-INPUT)

    (map-set job-compliance
      { job-id: job-id }
      {
        framework-ids: framework-ids,
        compliance-status: "pending",
        certified-by: none,
        certification-date: u0,
        expiry-date: u0,
        audit-trail: "Compliance requirements set"
      }
    )

    (ok true)
  )
)

;; Authorize auditor
(define-public (authorize-auditor (auditor principal) (name (string-ascii 100)) (certifications (string-ascii 200)) (authorized-frameworks (list 10 uint)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len authorized-frameworks) u0) ERR-INVALID-INPUT)

    (map-set authorized-auditors
      { auditor: auditor }
      {
        name: name,
        certifications: certifications,
        authorized-frameworks: authorized-frameworks,
        active: true,
        authorized-at: block-height
      }
    )

    (ok true)
  )
)

;; Conduct compliance audit
(define-public (conduct-audit (job-id uint) (framework-id uint) (result (string-ascii 20)) (findings (string-ascii 400)) (recommendations (string-ascii 400)))
  (let ((audit-id (var-get next-audit-id))
        (auditor-info (unwrap! (map-get? authorized-auditors { auditor: tx-sender }) ERR-NOT-AUTHORIZED)))
    (asserts! (get active auditor-info) ERR-NOT-AUTHORIZED)
    (asserts! (> (len result) u0) ERR-INVALID-INPUT)

    (map-set compliance-audits
      { audit-id: audit-id }
      {
        job-id: job-id,
        auditor: tx-sender,
        framework-id: framework-id,
        audit-date: block-height,
        result: result,
        findings: findings,
        recommendations: recommendations,
        next-audit-due: (+ block-height u52560) ;; Approximately 1 year
      }
    )

    ;; Update job compliance status
    (let ((job-compliance-data (unwrap! (map-get? job-compliance { job-id: job-id }) ERR-COMPLIANCE-NOT-FOUND)))
      (if (is-eq result "passed")
        (map-set job-compliance
          { job-id: job-id }
          (merge job-compliance-data {
            compliance-status: "certified",
            certified-by: (some tx-sender),
            certification-date: block-height,
            expiry-date: (+ block-height u52560),
            audit-trail: "Audit passed - certified"
          })
        )
        (map-set job-compliance
          { job-id: job-id }
          (merge job-compliance-data {
            compliance-status: "failed",
            audit-trail: "Audit failed - requires remediation"
          })
        )
      )
    )

    (var-set next-audit-id (+ audit-id u1))
    (ok audit-id)
  )
)

;; Report compliance violation
(define-public (report-violation (job-id uint) (framework-id uint) (violation-type (string-ascii 100)) (severity uint) (description (string-ascii 300)))
  (let ((violation-id (var-get next-audit-id))) ;; Reusing counter for simplicity
    (asserts! (> (len violation-type) u0) ERR-INVALID-INPUT)
    (asserts! (and (>= severity u1) (<= severity u5)) ERR-INVALID-INPUT)
    (asserts! (> (len description) u0) ERR-INVALID-INPUT)

    (map-set compliance-violations
      { violation-id: violation-id }
      {
        job-id: job-id,
        framework-id: framework-id,
        violation-type: violation-type,
        severity: severity,
        description: description,
        reported-by: tx-sender,
        reported-at: block-height,
        resolved: false
      }
    )

    ;; Update job compliance status to non-compliant
    (let ((job-compliance-data (map-get? job-compliance { job-id: job-id })))
      (match job-compliance-data
        compliance-data
          (map-set job-compliance
            { job-id: job-id }
            (merge compliance-data {
              compliance-status: "violation",
              audit-trail: "Compliance violation reported"
            })
          )
        true
      )
    )

    (ok violation-id)
  )
)

;; Resolve compliance violation
(define-public (resolve-violation (violation-id uint))
  (let ((violation (unwrap! (map-get? compliance-violations { violation-id: violation-id }) ERR-COMPLIANCE-NOT-FOUND)))
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (is-some (map-get? authorized-auditors { auditor: tx-sender }))) ERR-NOT-AUTHORIZED)

    (map-set compliance-violations
      { violation-id: violation-id }
      (merge violation { resolved: true })
    )

    (ok true)
  )
)

;; Read-only Functions

;; Get compliance framework
(define-read-only (get-compliance-framework (framework-id uint))
  (map-get? compliance-frameworks { framework-id: framework-id })
)

;; Get job compliance status
(define-read-only (get-job-compliance (job-id uint))
  (map-get? job-compliance { job-id: job-id })
)

;; Get audit information
(define-read-only (get-audit (audit-id uint))
  (map-get? compliance-audits { audit-id: audit-id })
)

;; Get auditor information
(define-read-only (get-auditor (auditor principal))
  (map-get? authorized-auditors { auditor: auditor })
)

;; Get violation information
(define-read-only (get-violation (violation-id uint))
  (map-get? compliance-violations { violation-id: violation-id })
)

;; Check if job is compliant
(define-read-only (is-job-compliant (job-id uint))
  (let ((compliance-data (map-get? job-compliance { job-id: job-id })))
    (match compliance-data
      data (is-eq (get compliance-status data) "certified")
      false
    )
  )
)

;; Check if certification is valid
(define-read-only (is-certification-valid (job-id uint))
  (let ((compliance-data (map-get? job-compliance { job-id: job-id })))
    (match compliance-data
      data (and (is-eq (get compliance-status data) "certified")
                (> (get expiry-date data) block-height))
      false
    )
  )
)

;; Get next compliance ID
(define-read-only (get-next-compliance-id)
  (var-get next-compliance-id)
)

;; Get next audit ID
(define-read-only (get-next-audit-id)
  (var-get next-audit-id)
)
