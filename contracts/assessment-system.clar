;; title: assessment-system
;; version: 1.0.0
;; summary: Educational Technology Integration - Assessment and Analytics System
;; description: Smart contract for managing assessments, scoring, and educational analytics

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-ALREADY-EXISTS (err u201))
(define-constant ERR-NOT-FOUND (err u202))
(define-constant ERR-INVALID-INPUT (err u203))
(define-constant ERR-ASSESSMENT-CLOSED (err u204))
(define-constant ERR-ALREADY-SUBMITTED (err u205))
(define-constant ERR-TIME-EXPIRED (err u206))
(define-constant ERR-INVALID-SCORE (err u207))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-QUESTIONS-PER-ASSESSMENT u50)
(define-constant MAX-ANSWER-LENGTH u500)
(define-constant MAX-QUESTION-LENGTH u300)
(define-constant MIN-ASSESSMENT-DURATION u300) ;; 5 minutes minimum
(define-constant MAX-ASSESSMENT-DURATION u14400) ;; 4 hours maximum

;; Data variables
(define-data-var next-assessment-id uint u1)
(define-data-var next-question-id uint u1)
(define-data-var next-submission-id uint u1)
(define-data-var next-grade-id uint u1)
(define-data-var total-assessments uint u0)
(define-data-var total-submissions uint u0)

;; Assessment data structure
(define-map assessments
  { assessment-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 300),
    course-id: uint,
    instructor: principal,
    total-points: uint,
    duration-seconds: uint,
    start-time: uint,
    end-time: uint,
    is-active: bool,
    assessment-type: (string-ascii 30),
    attempts-allowed: uint,
    created-at: uint
  }
)

;; Question data structure
(define-map questions
  { question-id: uint }
  {
    assessment-id: uint,
    question-text: (string-ascii 300),
    question-type: (string-ascii 20),
    points: uint,
    correct-answer: (string-ascii 500),
    options: (list 4 (string-ascii 100)),
    order-index: uint
  }
)

;; Student submission data
(define-map submissions
  { submission-id: uint }
  {
    student: principal,
    assessment-id: uint,
    submitted-at: uint,
    time-taken: uint,
    status: (string-ascii 20),
    attempt-number: uint,
    total-score: uint,
    percentage-score: uint
  }
)

;; Student answers to questions
(define-map answers
  { submission-id: uint, question-id: uint }
  {
    answer-text: (string-ascii 500),
    points-earned: uint,
    is-correct: bool,
    feedback: (string-ascii 300)
  }
)

;; Grading data for manual assessments
(define-map grades
  { grade-id: uint }
  {
    submission-id: uint,
    question-id: uint,
    grader: principal,
    points-awarded: uint,
    feedback: (string-ascii 300),
    graded-at: uint
  }
)

;; Assessment analytics
(define-map assessment-analytics
  { assessment-id: uint }
  {
    total-submissions: uint,
    average-score: uint,
    highest-score: uint,
    lowest-score: uint,
    completion-rate: uint,
    average-time-taken: uint
  }
)

;; Student assessment tracking
(define-map student-assessments
  { student: principal, assessment-id: uint }
  {
    attempts-made: uint,
    best-score: uint,
    latest-submission-id: uint,
    first-attempt: uint,
    last-attempt: uint
  }
)

;; PUBLIC FUNCTIONS

;; Create a new assessment
(define-public (create-assessment
    (title (string-ascii 100))
    (description (string-ascii 300))
    (course-id uint)
    (total-points uint)
    (duration-seconds uint)
    (start-time uint)
    (end-time uint)
    (assessment-type (string-ascii 30))
    (attempts-allowed uint)
  )
  (let (
    (assessment-id (var-get next-assessment-id))
  )
    ;; Input validation
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (> total-points u0) ERR-INVALID-INPUT)
    (asserts! (and (>= duration-seconds MIN-ASSESSMENT-DURATION) (<= duration-seconds MAX-ASSESSMENT-DURATION)) ERR-INVALID-INPUT)
    (asserts! (< start-time end-time) ERR-INVALID-INPUT)
    (asserts! (> attempts-allowed u0) ERR-INVALID-INPUT)
    
    ;; Store assessment data
    (map-set assessments
      { assessment-id: assessment-id }
      {
        title: title,
        description: description,
        course-id: course-id,
        instructor: tx-sender,
        total-points: total-points,
        duration-seconds: duration-seconds,
        start-time: start-time,
        end-time: end-time,
        is-active: true,
        assessment-type: assessment-type,
        attempts-allowed: attempts-allowed,
        created-at: stacks-block-height
      }
    )
    
    ;; Initialize analytics
    (map-set assessment-analytics
      { assessment-id: assessment-id }
      {
        total-submissions: u0,
        average-score: u0,
        highest-score: u0,
        lowest-score: u0,
        completion-rate: u0,
        average-time-taken: u0
      }
    )
    
    ;; Update counters
    (var-set next-assessment-id (+ assessment-id u1))
    (var-set total-assessments (+ (var-get total-assessments) u1))
    
    (ok assessment-id)
  )
)

;; Add question to assessment
(define-public (add-question
    (assessment-id uint)
    (question-text (string-ascii 300))
    (question-type (string-ascii 20))
    (points uint)
    (correct-answer (string-ascii 500))
    (options (list 4 (string-ascii 100)))
    (order-index uint)
  )
  (let (
    (assessment (unwrap! (map-get? assessments { assessment-id: assessment-id }) ERR-NOT-FOUND))
    (question-id (var-get next-question-id))
  )
    ;; Authorization check - only instructor or contract owner
    (asserts! (or (is-eq tx-sender (get instructor assessment)) (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    
    ;; Input validation
    (asserts! (> (len question-text) u0) ERR-INVALID-INPUT)
    (asserts! (> points u0) ERR-INVALID-INPUT)
    
    ;; Store question data
    (map-set questions
      { question-id: question-id }
      {
        assessment-id: assessment-id,
        question-text: question-text,
        question-type: question-type,
        points: points,
        correct-answer: correct-answer,
        options: options,
        order-index: order-index
      }
    )
    
    ;; Update counter
    (var-set next-question-id (+ question-id u1))
    
    (ok question-id)
  )
)

;; Submit assessment answers
(define-public (submit-assessment
    (assessment-id uint)
    (question-answers (list 50 { question-id: uint, answer: (string-ascii 500) }))
    (time-taken uint)
  )
  (let (
    (assessment (unwrap! (map-get? assessments { assessment-id: assessment-id }) ERR-NOT-FOUND))
    (submission-id (var-get next-submission-id))
    (student-assessment-data (default-to 
      { attempts-made: u0, best-score: u0, latest-submission-id: u0, first-attempt: u0, last-attempt: u0 }
      (map-get? student-assessments { student: tx-sender, assessment-id: assessment-id })
    ))
  )
    ;; Check if assessment is active and within time window
    (asserts! (get is-active assessment) ERR-ASSESSMENT-CLOSED)
    (asserts! (and (>= stacks-block-height (get start-time assessment)) (<= stacks-block-height (get end-time assessment))) ERR-TIME-EXPIRED)
    
    ;; Check attempt limits
    (asserts! (< (get attempts-made student-assessment-data) (get attempts-allowed assessment)) ERR-ALREADY-SUBMITTED)
    
    ;; Validate time taken
    (asserts! (<= time-taken (get duration-seconds assessment)) ERR-TIME-EXPIRED)
    
    ;; Calculate score
    (let (
      (total-score (fold calculate-question-score question-answers u0))
      (percentage-score (/ (* total-score u100) (get total-points assessment)))
    )
      ;; Create submission record
      (map-set submissions
        { submission-id: submission-id }
        {
          student: tx-sender,
          assessment-id: assessment-id,
          submitted-at: stacks-block-height,
          time-taken: time-taken,
          status: "submitted",
          attempt-number: (+ (get attempts-made student-assessment-data) u1),
          total-score: total-score,
          percentage-score: percentage-score
        }
      )
      
      ;; Store individual answers
      (fold store-answer question-answers submission-id)
      
      ;; Update student assessment tracking
      (map-set student-assessments
        { student: tx-sender, assessment-id: assessment-id }
        {
          attempts-made: (+ (get attempts-made student-assessment-data) u1),
          best-score: (if (> total-score (get best-score student-assessment-data)) total-score (get best-score student-assessment-data)),
          latest-submission-id: submission-id,
          first-attempt: (if (is-eq (get attempts-made student-assessment-data) u0) stacks-block-height (get first-attempt student-assessment-data)),
          last-attempt: stacks-block-height
        }
      )
      
      ;; Update counters
      (var-set next-submission-id (+ submission-id u1))
      (var-set total-submissions (+ (var-get total-submissions) u1))
      
      (ok submission-id)
    )
  )
)

;; Grade manual assessment
(define-public (grade-submission
    (submission-id uint)
    (question-id uint)
    (points-awarded uint)
    (feedback (string-ascii 300))
  )
  (let (
    (submission (unwrap! (map-get? submissions { submission-id: submission-id }) ERR-NOT-FOUND))
    (assessment (unwrap! (map-get? assessments { assessment-id: (get assessment-id submission) }) ERR-NOT-FOUND))
    (grade-id (var-get next-grade-id))
  )
    ;; Authorization check - only instructor or contract owner
    (asserts! (or (is-eq tx-sender (get instructor assessment)) (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    
    ;; Validate points awarded
    (let (
      (question (unwrap! (map-get? questions { question-id: question-id }) ERR-NOT-FOUND))
    )
      (asserts! (<= points-awarded (get points question)) ERR-INVALID-SCORE)
    )
    
    ;; Store grade
    (map-set grades
      { grade-id: grade-id }
      {
        submission-id: submission-id,
        question-id: question-id,
        grader: tx-sender,
        points-awarded: points-awarded,
        feedback: feedback,
        graded-at: stacks-block-height
      }
    )
    
    ;; Update answer with grade
    (match (map-get? answers { submission-id: submission-id, question-id: question-id })
      answer (map-set answers
        { submission-id: submission-id, question-id: question-id }
        (merge answer {
          points-earned: points-awarded,
          is-correct: (> points-awarded u0),
          feedback: feedback
        })
      )
      false
    )
    
    ;; Update counter
    (var-set next-grade-id (+ grade-id u1))
    
    (ok grade-id)
  )
)

;; Toggle assessment status
(define-public (toggle-assessment-status (assessment-id uint))
  (let (
    (assessment (unwrap! (map-get? assessments { assessment-id: assessment-id }) ERR-NOT-FOUND))
  )
    ;; Authorization check - only instructor or contract owner
    (asserts! (or (is-eq tx-sender (get instructor assessment)) (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    
    ;; Toggle status
    (map-set assessments
      { assessment-id: assessment-id }
      (merge assessment { is-active: (not (get is-active assessment)) })
    )
    
    (ok (not (get is-active assessment)))
  )
)

;; PRIVATE FUNCTIONS

;; Calculate score for a single question
(define-private (calculate-question-score (question-answer { question-id: uint, answer: (string-ascii 500) }) (current-score uint))
  (match (map-get? questions { question-id: (get question-id question-answer) })
    question (if (is-eq (get answer question-answer) (get correct-answer question))
               (+ current-score (get points question))
               current-score
             )
    current-score
  )
)

;; Store individual answer
(define-private (store-answer (question-answer { question-id: uint, answer: (string-ascii 500) }) (submission-id uint))
  (let (
    (question (default-to { assessment-id: u0, question-text: "", question-type: "", points: u0, correct-answer: "", options: (list), order-index: u0 }
                          (map-get? questions { question-id: (get question-id question-answer) })))
    (is-correct (is-eq (get answer question-answer) (get correct-answer question)))
    (points-earned (if is-correct (get points question) u0))
  )
    (map-set answers
      { submission-id: submission-id, question-id: (get question-id question-answer) }
      {
        answer-text: (get answer question-answer),
        points-earned: points-earned,
        is-correct: is-correct,
        feedback: ""
      }
    )
    submission-id
  )
)

;; READ-ONLY FUNCTIONS

;; Get assessment information
(define-read-only (get-assessment (assessment-id uint))
  (map-get? assessments { assessment-id: assessment-id })
)

;; Get question information
(define-read-only (get-question (question-id uint))
  (map-get? questions { question-id: question-id })
)

;; Get submission information
(define-read-only (get-submission (submission-id uint))
  (map-get? submissions { submission-id: submission-id })
)

;; Get student assessment data
(define-read-only (get-student-assessment (student principal) (assessment-id uint))
  (map-get? student-assessments { student: student, assessment-id: assessment-id })
)

;; Get assessment analytics
(define-read-only (get-assessment-analytics (assessment-id uint))
  (map-get? assessment-analytics { assessment-id: assessment-id })
)

;; Get answer for specific question in submission
(define-read-only (get-answer (submission-id uint) (question-id uint))
  (map-get? answers { submission-id: submission-id, question-id: question-id })
)

;; Get total number of assessments
(define-read-only (get-total-assessments)
  (var-get total-assessments)
)

;; Get total number of submissions
(define-read-only (get-total-submissions)
  (var-get total-submissions)
)

