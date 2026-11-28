import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';

void main() {
  group('OCR 收尾时的封面选择', () {
    test('用户明确「不要这张」时，不能再把整图塞回去', () {
      expect(
        resolveCoverAfterOcr(stored: 'whole.jpg', decided: true, current: null),
        isNull,
      );
    });

    test('用户在检查页选了别的图，用他选的', () {
      expect(
        resolveCoverAfterOcr(stored: 'whole.jpg', decided: true, current: 'pick.jpg'),
        'pick.jpg',
      );
    });

    test('用户没表过态、也没封面时，用整图兜底', () {
      expect(
        resolveCoverAfterOcr(stored: 'whole.jpg', decided: false, current: null),
        'whole.jpg',
      );
    });

    test('已有封面、用户没表态时保持原样', () {
      expect(
        resolveCoverAfterOcr(stored: 'whole.jpg', decided: false, current: 'old.jpg'),
        'old.jpg',
      );
    });

    test('整图没存下来也不会把封面清空', () {
      expect(
        resolveCoverAfterOcr(stored: null, decided: false, current: null),
        isNull,
      );
    });
  });
}
