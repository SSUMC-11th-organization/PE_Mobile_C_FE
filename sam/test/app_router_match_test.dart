// 실제 AppRouter에서 경로가 어느 Route로 매칭되는지 확인
import 'package:flutter_test/flutter_test.dart';
import 'package:movielog/router/app_router.dart';

import 'helpers/fake_movielog.dart';

void main() {
  test('/movies/search matches the search route, not :movieId', () {
    final router = AppRouter.createRouter(fakeAuthViewModel());
    addTearDown(router.dispose);

    String lastPath(String location) {
      final matches = router.configuration.findMatch(Uri.parse(location));
      return matches.last.route.path;
    }

    expect(lastPath('/movies/search'), 'search');
    expect(lastPath('/movies/550'), '/movies/:movieId');
    expect(lastPath('/my/favorites'), 'favorites');
  });
}
