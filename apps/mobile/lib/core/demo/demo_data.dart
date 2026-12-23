// DEMO MODE: temporary. See lib/core/demo/demo_mode.dart.
//
// SIMULATED sample content. Everything here is hand-written for the demo; none
// of it came from a real student, lecture recording, or model run. Shapes match
// the API responses in services/api/schemas.py (snake_case JSON).

typedef Json = Map<String, Object?>;

/// The course the sample lecture belongs to.
const int demoCourseId = 1;

/// The sample lecture with a full transcript, summary, and quiz.
const int demoLectureId = 101;

/// Fixed creation time so the sample data is the same on every run.
const String demoCreatedAt = '2026-12-01T09:00:00Z';

const List<Json> demoCourses = <Json>[
  <String, Object?>{
    'course_id': 1,
    'code': 'CS201',
    'name': 'Data Structures',
    'name_ar': 'هياكل البيانات',
    'description': 'Linear and non-linear structures, trees, hashing, graphs.',
  },
  <String, Object?>{
    'course_id': 2,
    'code': 'CS301',
    'name': 'Operating Systems',
    'name_ar': 'نظم التشغيل',
    'description': 'Processes, scheduling, memory, synchronization.',
  },
  <String, Object?>{
    'course_id': 3,
    'code': 'AI310',
    'name': 'AI & ML',
    'name_ar': 'الذكاء الاصطناعي وتعلم الآلة',
    'description': 'Search, supervised learning, evaluation.',
  },
  <String, Object?>{
    'course_id': 4,
    'code': 'CE330',
    'name': 'Embedded Systems',
    'name_ar': 'النظم المدمجة',
    'description': 'Microcontrollers, interrupts, timers, serial buses.',
  },
];

const Map<int, List<(int, String, String)>> _topicsByCourse = {
  1: [
    (11, 'Arrays and linked lists', 'Contiguous vs node-based storage.'),
    (12, 'Stacks and queues', 'LIFO and FIFO structures.'),
    (13, 'Binary search trees', 'Ordered trees, search, insert, delete.'),
    (14, 'Tree traversal', 'In-order, pre-order, post-order, level-order.'),
    (15, 'Hashing', 'Hash functions, collisions, load factor.'),
  ],
  2: [
    (21, 'Processes and threads', 'Process states, PCB, context switch.'),
    (22, 'CPU scheduling', 'FCFS, SJF, round robin, priority.'),
    (23, 'Memory management', 'Paging, segmentation, TLB.'),
    (24, 'Synchronization', 'Critical section, semaphores, deadlock.'),
  ],
  3: [
    (31, 'Search algorithms', 'BFS, DFS, A*.'),
    (32, 'Linear regression', 'Least squares and gradient descent.'),
    (33, 'Classification', 'Logistic regression, decision trees.'),
    (34, 'Model evaluation', 'Train/test split, precision, recall.'),
  ],
  4: [
    (41, 'Microcontroller basics', 'GPIO, registers, clock.'),
    (42, 'Interrupts', 'ISR, priorities, latency.'),
    (43, 'Timers and PWM', 'Prescalers, duty cycle.'),
    (44, 'Serial protocols', 'UART, SPI, I2C.'),
  ],
};

List<Json> demoTopics(int courseId) => <Json>[
  for (final (topicId, name, description)
      in _topicsByCourse[courseId] ?? const <(int, String, String)>[])
    <String, Object?>{
      'topic_id': topicId,
      'course_id': courseId,
      'name': name,
      'description': description,
    },
];

/// Seeded lectures. 101 is the full sample; the others show other statuses.
const List<Json> demoSeedLectures = <Json>[
  <String, Object?>{
    'lecture_id': demoLectureId,
    'course_id': 1,
    'title': 'Lecture 3: Binary Search Trees',
    'source_type': 'audio',
    'status': 'done',
    'created_at': demoCreatedAt,
  },
  <String, Object?>{
    'lecture_id': 102,
    'course_id': 1,
    'title': 'Lecture 4: Hash Tables',
    'source_type': 'slides',
    'status': 'processing',
    'created_at': '2026-12-08T09:00:00Z',
  },
  <String, Object?>{
    'lecture_id': 103,
    'course_id': 1,
    'title': 'Lecture 2: Stacks and Queues',
    'source_type': 'pdf',
    'status': 'failed',
    'created_at': '2026-11-24T09:00:00Z',
  },
  <String, Object?>{
    'lecture_id': 201,
    'course_id': 2,
    'title': 'Lecture 5: CPU Scheduling',
    'source_type': 'audio',
    'status': 'done',
    'created_at': '2026-12-03T11:00:00Z',
  },
];

/// Transcript segments, written in the style model B produces: Egyptian
/// Arabic with English terms kept in Latin script, lowercased, each tagged
/// with a syllabus topic the way model C does.
const List<Json> demoTranscript = <Json>[
  {
    'chunk_id': 'ds_lec03_c001',
    'topic_id': 13,
    'start_s': 0.0,
    'end_s': 7.4,
    'text': 'طيب يا جماعه النهارده هنتكلم عن ال binary search tree',
    'has_english': true,
  },
  {
    'chunk_id': 'ds_lec03_c002',
    'topic_id': 13,
    'start_s': 7.4,
    'end_s': 15.9,
    'text': 'الفكره ببساطه ان كل node ليها key وكل اللي على الشمال اصغر منه وكل اللي على اليمين اكبر منه',
    'has_english': true,
  },
  {
    'chunk_id': 'ds_lec03_c003',
    'topic_id': 13,
    'start_s': 15.9,
    'end_s': 23.2,
    'text': 'فلو عايز اعمل search عن رقم ببدا من ال root واقارن',
    'has_english': true,
  },
  {
    'chunk_id': 'ds_lec03_c004',
    'topic_id': 13,
    'start_s': 23.2,
    'end_s': 31.8,
    'text':
        'لو الرقم اصغر اروح left لو اكبر اروح right لحد ما الاقيه او اوصل null',
    'has_english': true,
  },
  {
    'chunk_id': 'ds_lec03_c005',
    'topic_id': 13,
    'start_s': 31.8,
    'end_s': 40.5,
    'text': 'وده معناه ان ال search بياخد o of h حيث h هو ارتفاع الشجره',
    'has_english': true,
  },
  {
    'chunk_id': 'ds_lec03_c006',
    'topic_id': 13,
    'start_s': 40.5,
    'end_s': 49.0,
    'text': 'لو الشجره balanced يبقى h حوالي log n لكن لو دخلت الارقام مترتبه الشجره هتبقى زي linked list',
    'has_english': true,
  },
  {
    'chunk_id': 'ds_lec03_c007',
    'topic_id': 13,
    'start_s': 49.0,
    'end_s': 57.3,
    'text': 'وساعتها ال worst case يبقى o of n وده سؤال بيجي في الامتحان كتير',
    'has_english': true,
  },
  {
    'chunk_id': 'ds_lec03_c008',
    'topic_id': 13,
    'start_s': 57.3,
    'end_s': 66.1,
    'text': 'ال insert نفس فكره ال search بالظبط بنمشي لحد ما نلاقي مكان فاضي ونحط ال node الجديده',
    'has_english': true,
  },
  {
    'chunk_id': 'ds_lec03_c009',
    'topic_id': 13,
    'start_s': 66.1,
    'end_s': 75.0,
    'text': 'اما ال delete فليه تلات حالات node من غير اولاد او ليها ابن واحد او ليها ابنين',
    'has_english': true,
  },
  {
    'chunk_id': 'ds_lec03_c010',
    'topic_id': 13,
    'start_s': 75.0,
    'end_s': 84.6,
    'text': 'في حاله الابنين بنستبدلها بال inorder successor يعني اصغر قيمه في ال right subtree',
    'has_english': true,
  },
  {
    'chunk_id': 'ds_lec03_c011',
    'topic_id': 14,
    'start_s': 84.6,
    'end_s': 92.0,
    'text':
        'وخلي بالكم ال inorder traversal لاي bst بيطلع الارقام مترتبه تصاعدي',
    'has_english': true,
  },
];

/// Flashcards in the shape of `GET /lectures/{id}/flashcards`, hand-written
/// from the sample "Binary Search Trees" transcript above.
const List<Json> demoFlashcards = <Json>[
  {
    'card_id': 1,
    'position': 1,
    'front': 'يعني إيه binary search tree؟',
    'back': 'كل key على الشمال أصغر من ال node، وكل key على اليمين أكبر منها.',
    'chunk_id': 'ds_lec03_c002',
    'start_s': 7.4,
  },
  {
    'card_id': 2,
    'position': 2,
    'front': 'ال search في BST بياخد وقت قد إيه؟',
    'back': 'O(h) حيث h ارتفاع الشجرة: log n لو balanced، و n في أسوأ حالة.',
    'chunk_id': 'ds_lec03_c005',
    'start_s': 31.8,
  },
  {
    'card_id': 3,
    'position': 3,
    'front': 'إيه اللي يحصل لو دخلنا أرقام مترتبة؟',
    'back': 'الشجرة بتبقى زي linked list وال search يبقى O(n).',
    'chunk_id': 'ds_lec03_c006',
    'start_s': 40.5,
  },
  {
    'card_id': 4,
    'position': 4,
    'front': 'إزاي بنعمل insert؟',
    'back': 'بنمشي نفس طريق ال search لحد أول مكان فاضي ونحط ال node هناك.',
    'chunk_id': 'ds_lec03_c008',
    'start_s': 57.3,
  },
  {
    'card_id': 5,
    'position': 5,
    'front': 'إيه حالات ال delete؟',
    'back': 'node من غير أولاد، أو ليها ابن واحد، أو ليها ابنين.',
    'chunk_id': 'ds_lec03_c009',
    'start_s': 66.1,
  },
  {
    'card_id': 6,
    'position': 6,
    'front': 'node ليها ابنين: بنستبدلها بإيه؟',
    'back': 'بال inorder successor: أصغر قيمة في ال right subtree.',
    'chunk_id': 'ds_lec03_c010',
    'start_s': 75.0,
  },
  {
    'card_id': 7,
    'position': 7,
    'front': 'أنهي traversal بيطلع الأرقام مترتبة؟',
    'back': 'ال inorder traversal بيطلعها تصاعدي.',
    'chunk_id': 'ds_lec03_c011',
    'start_s': 84.6,
  },
];

/// Grounded summary points; each cites the chunk it came from.
const List<Json> demoSummaryPoints = <Json>[
  {
    'chunk_id': 'ds_lec03_c002',
    'text': 'In a binary search tree, every key in the left subtree is smaller than the node and every key in the right subtree is larger.',
  },
  {
    'chunk_id': 'ds_lec03_c005',
    'text': 'Search starts at the root and moves left or right by comparison; it costs O(h), where h is the tree height.',
  },
  {
    'chunk_id': 'ds_lec03_c006',
    'text': 'A balanced tree has h ≈ log n; inserting sorted keys degrades the tree to a linked list with O(n) search.',
  },
  {
    'chunk_id': 'ds_lec03_c008',
    'text': 'Insert follows the search path and attaches the new node at the first empty child position.',
  },
  {
    'chunk_id': 'ds_lec03_c009',
    'text': 'Delete has three cases: leaf, one child, two children; the two-child case swaps in the in-order successor.',
  },
  {
    'chunk_id': 'ds_lec03_c011',
    'text': 'In-order traversal of any BST visits the keys in ascending order.',
  },
];

/// One sample quiz question. [correctIndex] never leaves the device: the
/// real API grades on the server and does not send answers.
class DemoQuestion {
  const new({
    required this.questionId,
    required this.topicId,
    required this.stem,
    required this.choices,
    required this.correctIndex,
    this.hint,
    this.explanation,
    this.sourceStartS,
  });

  final int questionId;
  final int topicId;
  final String stem;
  final List<String> choices;
  final int correctIndex;
  final String? hint;
  final String? explanation;

  /// Where in the sample recording ([demoTranscript]) the answer is said.
  final double? sourceStartS;

  /// What `GET /lectures/{id}/questions` sends: no key and no explanation.
  Json toJson() => <String, Object?>{
    'question_id': questionId,
    'topic_id': topicId,
    'stem': stem,
    'choices': choices,
    'hint': hint,
    'has_source': sourceStartS != null,
  };

  /// The part of `POST /quiz-attempts` sent after the answer.
  Json feedbackJson() {
    final start = sourceStartS;
    Json? source;
    if (start != null) {
      final segment = demoTranscript.firstWhere(
        (row) => row['start_s'] == start,
        orElse: () => demoTranscript.first,
      );
      source = <String, Object?>{
        'lecture_id': demoLectureId,
        'lecture_title': 'Lecture 3: Binary Search Trees',
        'text': segment['text'],
        'start_s': start,
        'end_s': segment['end_s'],
        'slide_no': null,
        'has_audio': true,
      };
    }
    return <String, Object?>{
      'correct_index': correctIndex,
      'explanation': explanation,
      'source': source,
    };
  }
}

const List<DemoQuestion> demoQuestions = <DemoQuestion>[
  DemoQuestion(
    questionId: 1001,
    topicId: 13,
    stem: 'What is the worst-case time to search a BST with n keys?',
    choices: <String>['O(1)', 'O(log n)', 'O(n)', 'O(n log n)'],
    correctIndex: 2,
    hint: 'Think about what the tree looks like when the keys come in order.',
    explanation:
        'Search takes time proportional to the height. Inserted in order, the '
        'tree becomes a linked list of height n, so the worst case is O(n).',
    sourceStartS: 49,
  ),
  DemoQuestion(
    questionId: 1002,
    topicId: 13,
    stem: 'لو دخلنا الأرقام 1، 2، 3، 4، 5 بالترتيب في BST فاضية، الشجرة هتبقى شكلها إيه؟',
    choices: <String>[
      'Balanced tree',
      'Linked list ناحية اليمين',
      'Linked list ناحية الشمال',
      'Complete tree',
    ],
    correctIndex: 1,
    hint: 'كل رقم جديد أكبر من اللي قبله، فهيروح فين؟',
    explanation:
        'كل رقم أكبر من اللي قبله فبيتحط على اليمين، فالشجرة بتبقى زي '
        'linked list ناحية اليمين.',
    sourceStartS: 40.5,
  ),
  DemoQuestion(
    questionId: 1003,
    topicId: 13,
    stem: 'When deleting a node with two children, which node usually replaces it?',
    choices: <String>[
      'Its parent',
      'The root',
      'Its in-order successor',
      'Any leaf',
    ],
    correctIndex: 2,
    hint: 'The professor lists three cases for delete; look at the last one.',
    explanation:
        'With two children, the node is replaced by its in-order successor, '
        'the smallest key in its right subtree, so the order stays correct.',
    sourceStartS: 75,
  ),
  DemoQuestion(
    questionId: 1004,
    topicId: 14,
    stem: 'Which traversal of a BST prints the keys in ascending order?',
    choices: <String>['Pre-order', 'In-order', 'Post-order', 'Level-order'],
    correctIndex: 1,
    hint: 'Left subtree, then the node, then the right subtree.',
    explanation:
        'In-order visits the left subtree, the node, then the right subtree, '
        'and in a BST that is smallest to largest.',
  ),
  DemoQuestion(
    questionId: 1005,
    topicId: 14,
    stem: 'Level-order traversal is usually implemented with which structure?',
    choices: <String>['Stack', 'Queue', 'Hash table', 'Heap'],
    correctIndex: 1,
  ),
];

/// Earlier simulated answers so a second course already has a readiness
/// score. Course 1 starts empty so the demo shows "No score yet" first.
const Map<int, List<bool>> demoSeedAnswers = <int, List<bool>>{
  21: <bool>[true, true, false, true],
  22: <bool>[true, false, false],
  23: <bool>[true, true, true, false, true],
};

/// SIMULATED notices (the rows `GET /notifications` returns), shown before
/// sign-in, for local sign-ins and in demo mode. [now] dates them.
List<Json> demoNotices(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final exam = today.add(const Duration(days: 12));
  String day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  return <Json>[
    <String, Object?>{
      'notification_id': 3,
      'kind': 'lecture_ready',
      'course_id': demoCourseId,
      'lecture_id': demoLectureId,
      'data': <String, Object?>{
        'lecture_title': 'Lecture 3: Binary Search Trees',
        'source_type': 'audio',
      },
      'created_at': now
          .subtract(const Duration(minutes: 20))
          .toUtc()
          .toIso8601String(),
      'read_at': null,
    },
    <String, Object?>{
      'notification_id': 2,
      'kind': 'plan_updated',
      'course_id': demoCourseId,
      'lecture_id': null,
      'data': <String, Object?>{
        'topic_id': 13,
        'topic_name': 'Binary search trees',
        'mastery': 0.4,
        'action': 'practice',
        'position': 1,
        'previous_position': 3,
      },
      'created_at': now
          .subtract(const Duration(hours: 3))
          .toUtc()
          .toIso8601String(),
      'read_at': null,
    },
    <String, Object?>{
      'notification_id': 1,
      'kind': 'exam_soon',
      'course_id': demoCourseId,
      'lecture_id': null,
      'data': <String, Object?>{'exam_on': day(exam), 'days_left': 12},
      'created_at': today.toUtc().toIso8601String(),
      'read_at': today.toUtc().toIso8601String(),
    },
  ];
}
