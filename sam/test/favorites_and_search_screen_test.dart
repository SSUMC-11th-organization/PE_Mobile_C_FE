// 내 즐겨찾기 화면 · 검색 화면 테스트
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:movielog/data/services/favorite_api_service.dart';
import 'package:movielog/screens/favorites_screen.dart';
import 'package:movielog/screens/movie_search_screen.dart';
import 'package:movielog/view_models/favorites_view_model.dart';
import 'package:movielog/view_models/paged_movies_view_model.dart';
import 'package:provider/provider.dart';

import 'helpers/fake_movielog.dart';
import 'helpers/fake_tmdb.dart';

void _usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('FavoritesScreen', () {
    late FakeFavoriteServer server;
    late FakeTmdbAdapter tmdb;

    setUp(() {
      server = FakeFavoriteServer();
      tmdb = FakeTmdbAdapter(
        responder: (options) =>
            (200, movieDetailJson(int.parse(options.path.split('/').last))),
      );
    });

    Future<void> pumpFavorites(WidgetTester tester) async {
      _usePhoneSize(tester);
      final auth = fakeAuthViewModel();
      final guard = sessionGuardFor(auth);
      await tester.runAsync(() => signIn(auth));
      final router = GoRouter(
        initialLocation: '/my',
        routes: [
          GoRoute(
            path: '/my',
            builder: (_, _) => const Scaffold(body: Text('마이페이지')),
            routes: [
              GoRoute(
                path: 'favorites',
                builder: (context, _) => ChangeNotifierProvider(
                  create: (_) => FavoritesViewModel(
                    favoriteApi: FavoriteApiService(fakeDio(server.adapter)),
                    tmdbApi: fakeTmdbService(tmdb),
                    sessionGuard: guard,
                    accountId: auth.member!.email,
                  ),
                  child: FavoritesScreen(
                    onOpenMovie: (movie) async {
                      await context.push('/movies/${movie.id}', extra: movie);
                    },
                  ),
                ),
              ),
            ],
          ),
          // 상세에서 즐겨찾기를 해제하고 돌아오는 상황
          GoRoute(
            path: '/movies/:movieId',
            builder: (context, state) => Scaffold(
              body: TextButton(
                onPressed: () {
                  server.favoriteIds.remove(
                    int.parse(state.pathParameters['movieId']!),
                  );
                  context.pop();
                },
                child: const Text('해제하고 뒤로'),
              ),
            ),
          ),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      router.push('/my/favorites');
      await tester.pumpAndSettle();
    }

    testWidgets('shows the empty message', (tester) async {
      await pumpFavorites(tester);

      expect(find.text('아직 즐겨찾기한 영화가 없습니다.'), findsOneWidget);
    });

    testWidgets('shows TMDB titles and a retry row for a failed movie', (
      tester,
    ) async {
      server.favoriteIds.addAll([13, 550]);
      tmdb.responder = (options) => options.path.endsWith('/13')
          ? (404, {'status_message': 'not found'})
          : (200, movieDetailJson(550));
      await pumpFavorites(tester);

      expect(find.text('영화 550'), findsOneWidget);
      expect(find.text('TMDB #13'), findsOneWidget);
      expect(find.text('영화 정보를 불러오지 못했습니다.'), findsOneWidget);
      expect(find.text('정보 재조회'), findsOneWidget);
    });

    testWidgets('a movie unfavorited in detail disappears after going back', (
      tester,
    ) async {
      server.favoriteIds.addAll([13, 550]);
      await pumpFavorites(tester);

      await tester.tap(find.text('영화 550'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('해제하고 뒤로'));
      await tester.pumpAndSettle();

      expect(find.text('영화 550'), findsNothing);
      expect(find.text('영화 13'), findsOneWidget);
    });
  });

  group('MovieSearchScreen', () {
    late FakeTmdbAdapter tmdb;
    late List<int> opened;

    setUp(() {
      opened = [];
      tmdb = FakeTmdbAdapter(
        responder: (options) => options.queryParameters['query'] == '없는영화'
            ? (200, discoverPageJson(const []))
            : (200, discoverPageJson([1, 2], totalPages: 1)),
      );
    });

    Future<void> pumpSearch(WidgetTester tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => PagedMoviesViewModel(tmdbApi: fakeTmdbService(tmdb)),
          child: MaterialApp(
            home: MovieSearchScreen(
              onOpenMovie: (movie) async => opened.add(movie.id),
            ),
          ),
        ),
      );
    }

    Future<void> submit(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
    }

    testWidgets('starts idle and does not send an empty query', (tester) async {
      await pumpSearch(tester);
      expect(find.text('검색어를 입력합니다.'), findsOneWidget);

      await submit(tester, '   ');

      expect(tmdb.requests, isEmpty);
      // 입력 칸 아래 오류 + 처음 상태 안내
      expect(find.text('검색어를 입력합니다.'), findsNWidgets(2));
    });

    testWidgets('submitting searches page 1 and opens a result', (
      tester,
    ) async {
      await pumpSearch(tester);

      await submit(tester, ' 별빛 ');

      final request = tmdb.requests.single;
      expect(request.path, '/search/movie');
      expect(request.queryParameters['query'], '별빛');
      expect(request.queryParameters['page'], 1);
      expect(find.text('더 이상 조회할 페이지가 없습니다.'), findsOneWidget);

      await tester.tap(find.text('영화 1'));
      expect(opened, [1]);
    });

    testWidgets('no results is different from the first screen', (
      tester,
    ) async {
      await pumpSearch(tester);

      await submit(tester, '없는영화');

      expect(find.text('검색 결과가 없습니다.'), findsOneWidget);
    });
  });
}
