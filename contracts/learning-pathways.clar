;; title: learning-pathways
;; version: 1.0.0
;; summary: Educational Technology Integration - Personalized Learning Pathways
;; description: Smart contract for managing student enrollment, course creation, and progress tracking in educational systems

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ALREADY-EXISTS (err u101))
(define-constant ERR-NOT-FOUND (err u102))
(define-constant ERR-INVALID-INPUT (err u103))
(define-constant ERR-COURSE-FULL (err u104))
(define-constant ERR-NOT-ENROLLED (err u105))
(define-constant ERR-INVALID-PROGRESS (err u106))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-STUDENTS-PER-COURSE u500)
(define-constant MAX-OBJECTIVES-PER-COURSE u20)
(define-constant MIN-COURSE-DURATION u3600) ;; 1 hour minimum
(define-constant MAX-COURSE-DURATION u31536000) ;; 1 year maximum

;; Data variables
(define-data-var next-course-id uint u1)
(define-data-var next-enrollment-id uint u1)
(define-data-var next-achievement-id uint u1)
(define-data-var total-courses uint u0)
(define-data-var total-enrollments uint u0)

;; Course data structure
(define-map courses
  { course-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    instructor: principal,
    learning-objectives: (list 20 (string-ascii 100)),
    duration-seconds: uint,
    max-students: uint,
    current-students: uint,
    created-at: uint,
    is-active: bool,
    difficulty-level: uint,
    category: (string-ascii 50)
  }
)

;; Student enrollment data
(define-map enrollments
  { enrollment-id: uint }
  {
    student: principal,
    course-id: uint,
    enrolled-at: uint,
    progress-percentage: uint,
    last-activity: uint,
    status: (string-ascii 20),
    completion-date: (optional uint),
    final-score: (optional uint)
  }
)

;; Student-Course mapping for quick lookups
(define-map student-courses
  { student: principal, course-id: uint }
  { enrollment-id: uint }
)

;; Course instructors authorization
(define-map course-instructors
  { course-id: uint, instructor: principal }
  { authorized: bool }
)

;; Student achievements
(define-map achievements
  { achievement-id: uint }
  {
    student: principal,
    course-id: uint,
    achievement-type: (string-ascii 50),
    title: (string-ascii 100),
    description: (string-ascii 200),
    earned-at: uint,
    points: uint
  }
)

;; Student progress milestones
(define-map progress-milestones
  { student: principal, course-id: uint, milestone: uint }
  {
    reached-at: uint,
    performance-score: uint,
    feedback: (string-ascii 300)
  }
)

;; PUBLIC FUNCTIONS

;; Create a new course
(define-public (create-course 
    (title (string-ascii 100))
    (description (string-ascii 500))
    (learning-objectives (list 20 (string-ascii 100)))
    (duration-seconds uint)
    (max-students uint)
    (difficulty-level uint)
    (category (string-ascii 50))
  )
  (let (
    (course-id (var-get next-course-id))
  )
    ;; Input validation
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (and (>= duration-seconds MIN-COURSE-DURATION) (<= duration-seconds MAX-COURSE-DURATION)) ERR-INVALID-INPUT)
    (asserts! (and (> max-students u0) (<= max-students MAX-STUDENTS-PER-COURSE)) ERR-INVALID-INPUT)
    (asserts! (<= difficulty-level u5) ERR-INVALID-INPUT)
    (asserts! (<= (len learning-objectives) MAX-OBJECTIVES-PER-COURSE) ERR-INVALID-INPUT)
    
    ;; Store course data
    (map-set courses
      { course-id: course-id }
      {
        title: title,
        description: description,
        instructor: tx-sender,
        learning-objectives: learning-objectives,
        duration-seconds: duration-seconds,
        max-students: max-students,
        current-students: u0,
        created-at: stacks-block-height,
        is-active: true,
        difficulty-level: difficulty-level,
        category: category
      }
    )
    
    ;; Authorize instructor
    (map-set course-instructors
      { course-id: course-id, instructor: tx-sender }
      { authorized: true }
    )
    
    ;; Update counters
    (var-set next-course-id (+ course-id u1))
    (var-set total-courses (+ (var-get total-courses) u1))
    
    (ok course-id)
  )
)

;; Enroll student in a course
(define-public (enroll-student (course-id uint))
  (let (
    (course (unwrap! (map-get? courses { course-id: course-id }) ERR-NOT-FOUND))
    (enrollment-id (var-get next-enrollment-id))
  )
    ;; Check if course exists and is active
    (asserts! (get is-active course) ERR-NOT-FOUND)
    
    ;; Check if course is not full
    (asserts! (< (get current-students course) (get max-students course)) ERR-COURSE-FULL)
    
    ;; Check if student is not already enrolled
    (asserts! (is-none (map-get? student-courses { student: tx-sender, course-id: course-id })) ERR-ALREADY-EXISTS)
    
    ;; Create enrollment record
    (map-set enrollments
      { enrollment-id: enrollment-id }
      {
        student: tx-sender,
        course-id: course-id,
        enrolled-at: stacks-block-height,
        progress-percentage: u0,
        last-activity: stacks-block-height,
        status: "enrolled",
        completion-date: none,
        final-score: none
      }
    )
    
    ;; Create student-course mapping
    (map-set student-courses
      { student: tx-sender, course-id: course-id }
      { enrollment-id: enrollment-id }
    )
    
    ;; Update course student count
    (map-set courses
      { course-id: course-id }
      (merge course { current-students: (+ (get current-students course) u1) })
    )
    
    ;; Update counters
    (var-set next-enrollment-id (+ enrollment-id u1))
    (var-set total-enrollments (+ (var-get total-enrollments) u1))
    
    (ok enrollment-id)
  )
)

;; Update student progress
(define-public (update-progress 
    (student principal)
    (course-id uint)
    (progress-percentage uint)
    (performance-score uint)
    (feedback (string-ascii 300))
  )
  (let (
    (course (unwrap! (map-get? courses { course-id: course-id }) ERR-NOT-FOUND))
    (student-course-data (unwrap! (map-get? student-courses { student: student, course-id: course-id }) ERR-NOT-ENROLLED))
    (enrollment-id (get enrollment-id student-course-data))
    (enrollment (unwrap! (map-get? enrollments { enrollment-id: enrollment-id }) ERR-NOT-FOUND))
  )
    ;; Authorization check - only instructor or contract owner
    (asserts! (or (is-eq tx-sender (get instructor course)) (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    
    ;; Validate progress percentage
    (asserts! (<= progress-percentage u100) ERR-INVALID-PROGRESS)
    
    ;; Update enrollment progress
    (map-set enrollments
      { enrollment-id: enrollment-id }
      (merge enrollment {
        progress-percentage: progress-percentage,
        last-activity: stacks-block-height,
        status: (if (>= progress-percentage u100) "completed" "in-progress"),
        completion-date: (if (>= progress-percentage u100) (some stacks-block-height) none),
        final-score: (if (>= progress-percentage u100) (some performance-score) none)
      })
    )
    
    ;; Record milestone if significant progress
    (if (and (> progress-percentage u0) (is-eq (mod progress-percentage u25) u0))
      (map-set progress-milestones
        { student: student, course-id: course-id, milestone: progress-percentage }
        {
          reached-at: stacks-block-height,
          performance-score: performance-score,
          feedback: feedback
        }
      )
      true
    )
    
    (ok true)
  )
)

;; Award achievement to student
(define-public (award-achievement
    (student principal)
    (course-id uint)
    (achievement-type (string-ascii 50))
    (title (string-ascii 100))
    (description (string-ascii 200))
    (points uint)
  )
  (let (
    (course (unwrap! (map-get? courses { course-id: course-id }) ERR-NOT-FOUND))
    (achievement-id (var-get next-achievement-id))
  )
    ;; Authorization check - only instructor or contract owner
    (asserts! (or (is-eq tx-sender (get instructor course)) (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    
    ;; Check if student is enrolled
    (asserts! (is-some (map-get? student-courses { student: student, course-id: course-id })) ERR-NOT-ENROLLED)
    
    ;; Create achievement record
    (map-set achievements
      { achievement-id: achievement-id }
      {
        student: student,
        course-id: course-id,
        achievement-type: achievement-type,
        title: title,
        description: description,
        earned-at: stacks-block-height,
        points: points
      }
    )
    
    ;; Update counter
    (var-set next-achievement-id (+ achievement-id u1))
    
    (ok achievement-id)
  )
)

;; Toggle course active status
(define-public (toggle-course-status (course-id uint))
  (let (
    (course (unwrap! (map-get? courses { course-id: course-id }) ERR-NOT-FOUND))
  )
    ;; Authorization check - only instructor or contract owner
    (asserts! (or (is-eq tx-sender (get instructor course)) (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    
    ;; Toggle status
    (map-set courses
      { course-id: course-id }
      (merge course { is-active: (not (get is-active course)) })
    )
    
    (ok (not (get is-active course)))
  )
)

;; READ-ONLY FUNCTIONS

;; Get course information
(define-read-only (get-course (course-id uint))
  (map-get? courses { course-id: course-id })
)

;; Get student enrollment information
(define-read-only (get-enrollment (student principal) (course-id uint))
  (match (map-get? student-courses { student: student, course-id: course-id })
    student-course-data (map-get? enrollments { enrollment-id: (get enrollment-id student-course-data) })
    none
  )
)

;; Get student achievements for a course
(define-read-only (get-student-achievements (student principal) (course-id uint))
  (ok { achievements: "Achievements would be listed here in a production implementation" })
)

;; Get progress milestone
(define-read-only (get-progress-milestone (student principal) (course-id uint) (milestone uint))
  (map-get? progress-milestones { student: student, course-id: course-id, milestone: milestone })
)

;; Get total number of courses
(define-read-only (get-total-courses)
  (var-get total-courses)
)

;; Get total number of enrollments
(define-read-only (get-total-enrollments)
  (var-get total-enrollments)
)

;; Check if user is instructor for course
(define-read-only (is-course-instructor (course-id uint) (instructor principal))
  (default-to false (get authorized (map-get? course-instructors { course-id: course-id, instructor: instructor })))
)

