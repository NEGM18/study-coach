import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

class Flashcard {
  const new({required this.front, required this.back, required this.source});

  final String front;
  final String back;

  /// Chunk the card came from, shown as its source.
  final String source;
}

// DEMO MODE: the API has no flashcard endpoint yet. These SIMULATED cards are
// hand-written from the sample "Binary Search Trees" summary in demo_data.dart.
const List<Flashcard> _demoCards = <Flashcard>[
  Flashcard(
    front: 'يعني إيه binary search tree؟',
    back: 'كل key على الشمال أصغر من ال node، وكل key على اليمين أكبر منها.',
    source: 'ds_lec03_c001',
  ),
  Flashcard(
    front: 'ال search في BST بياخد وقت قد إيه؟',
    back: 'O(h) حيث h ارتفاع الشجرة: log n لو balanced، و n في أسوأ حالة.',
    source: 'ds_lec03_c002',
  ),
  Flashcard(
    front: 'إيه اللي يحصل لو دخلنا أرقام مترتبة؟',
    back: 'الشجرة بتبقى زي linked list وال search يبقى O(n).',
    source: 'ds_lec03_c003',
  ),
  Flashcard(
    front: 'إزاي بنعمل insert؟',
    back: 'بنمشي نفس طريق ال search لحد أول مكان فاضي ونحط ال node هناك.',
    source: 'ds_lec03_c004',
  ),
  Flashcard(
    front: 'إيه حالات ال delete؟',
    back: 'node من غير أولاد، أو ليها ابن واحد، أو ليها ابنين.',
    source: 'ds_lec03_c005',
  ),
  Flashcard(
    front: 'node ليها ابنين: بنستبدلها بإيه؟',
    back: 'بال inorder successor: أصغر قيمة في ال right subtree.',
    source: 'ds_lec03_c005',
  ),
  Flashcard(
    front: 'أنهي traversal بيطلع الأرقام مترتبة؟',
    back: 'ال inorder traversal بيطلعها تصاعدي.',
    source: 'ds_lec03_c006',
  ),
  Flashcard(
    front: 'level-order traversal بيستخدم أنهي structure؟',
    back: 'Queue.',
    source: 'ds_lec03_c006',
  ),
];

final FutureProviderFamily<List<Flashcard>, int> flashcardsProvider =
    FutureProvider.family<List<Flashcard>, int>(
      (ref, lectureId) async => _demoCards,
    );
