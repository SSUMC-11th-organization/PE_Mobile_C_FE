// 영화 목록 화면(Discover + 장르 필터) 테스트
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:movielog/data/services/favorite_api_service.dart';
import 'package:movielog/data/models/movie.dart';
import 'package:movielog/data/services/tmdb_movie_service.dart';
import 'package:movielog/screens/movie_detail_loader.dart';
import 'package:movielog/screens/movie_detail_screen.dart';
import 'package:movielog/screens/movie_list_screen.dart';
import 'package:movielog/theme/app_theme.dart';
import 'package:movielog/view_models/auth_view_model.dart';
import 'package:movielog/view_models/session_ratings_store.dart';
import 'package:movielog/view_models/favorite_detail_view_model.dart';
import 'package:movielog/view_models/movie_list_view_model.dart';
import 'package:movielog/view_models/paged_movies_view_model.dart';
import 'package:movielog/widgets/movie_poster_card.dart';
import 'package:provider/provider.dart';

import 'helpers/fake_movielog.dart';
import 'helpers/fake_tmdb.dart';

// 장르 API는 액션·드라마, Discover는 장르마다 다른 영화 한 페이지를 돌려줌
(int, Map<String, dynamic>) _respond(RequestOptions options) {
  if (options.path == '/genre/movie/list') return (200, genreListJson());

  return switch (options.queryParameters['with_genres']) {
    28 => (200, discoverPageJson([1])),
    18 => (200, discoverPageJson(const [])),
    _ => (200, discoverPageJson([1, 2, 3])),
  };
}

// 실제 /movies Route와 같은 구성: 장르는 MovieListViewModel, 영화는 PagedMoviesViewModel
Widget _movieListProviders(TmdbMovieService service, Widget child) {
  return MultiProvider(
    providers: [
      Provider<TmdbMovieService>.value(value: service),
      ChangeNotifierProvider(
        create: (_) => MovieListViewModel(service)..loadGenres(),
      ),
      ChangeNotifierProvider(
        create: (_) => PagedMoviesViewModel(tmdbApi: service)..loadInitial(),
      ),
    ],
    child: child,
  );
}

List<RequestOptions> _discoverRequests(FakeTmdbAdapter adapter) => adapter
    .requests
    .where((request) => request.path == '/discover/movie')
    .toList();

void main() {
  late FakeTmdbAdapter adapter;

  setUp(() {
    adapter = FakeTmdbAdapter(responder: _respond);
  });

  Future<void> pumpMovieList(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: _movieListProviders(
          fakeTmdbService(adapter),
          const MovieListScreen(),
        ),
      ),
    );
  }

  ChoiceChip chip(WidgetTester tester, String label) =>
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label));

  testWidgets('builds genre chips from the genre API and shows movies', (
    tester,
  ) async {
    await pumpMovieList(tester);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();

    expect(find.widgetWithText(ChoiceChip, '전체'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, '액션'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, '드라마'), findsOneWidget);
    expect(chip(tester, '전체').selected, isTrue);
    expect(find.byType(MoviePosterCard), findsNWidgets(3));
  });

  testWidgets('"전체" does not send with_genres', (tester) async {
    await pumpMovieList(tester);
    await tester.pumpAndSettle();

    final request = _discoverRequests(adapter).single;
    expect(request.queryParameters.containsKey('with_genres'), isFalse);
    expect(request.queryParameters['page'], 1);
  });

  testWidgets('selecting a genre requests page 1 with with_genres', (
    tester,
  ) async {
    await pumpMovieList(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, '액션'));
    await tester.pumpAndSettle();

    final request = _discoverRequests(adapter).last;
    expect(request.queryParameters['with_genres'], 28);
    expect(request.queryParameters['page'], 1);
    expect(chip(tester, '액션').selected, isTrue);
    expect(find.byType(MoviePosterCard), findsOneWidget);
  });

  testWidgets('genre chips are disabled while Discover is loading', (
    tester,
  ) async {
    await pumpMovieList(tester);
    await tester.pumpAndSettle();

    adapter.gate = Completer<void>();
    await tester.tap(find.widgetWithText(ChoiceChip, '액션'));
    await tester.pump();

    expect(chip(tester, '드라마').onSelected, isNull);
    await tester.tap(find.widgetWithText(ChoiceChip, '드라마'));
    await tester.pump();

    adapter.gate!.complete();
    await tester.pumpAndSettle();

    // 로딩 중 누른 '드라마'는 무시되고 '액션' 요청만 나감
    expect(_discoverRequests(adapter), hasLength(2));
    expect(chip(tester, '액션').selected, isTrue);
    expect(chip(tester, '드라마').onSelected, isNotNull);
  });

  testWidgets('shows the empty message when a genre has no movies', (
    tester,
  ) async {
    await pumpMovieList(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, '드라마'));
    await tester.pumpAndSettle();

    expect(find.text('표시할 영화가 없습니다.'), findsOneWidget);
    expect(find.byType(MoviePosterCard), findsNothing);
  });

  testWidgets('shows the error and reloads on retry', (tester) async {
    adapter.responder = (_) => (500, const {});
    await pumpMovieList(tester);
    await tester.pumpAndSettle();

    expect(find.text('영화 목록을 불러오지 못했습니다.'), findsOneWidget);

    adapter.responder = _respond;
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();

    expect(find.byType(MoviePosterCard), findsNWidgets(3));
  });

  testWidgets('tapping a movie passes the TMDB id to the detail screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: '/movies',
      routes: [
        GoRoute(
          path: '/movies',
          builder: (context, state) => _movieListProviders(
            context.read<TmdbMovieService>(),
            const MovieListScreen(),
          ),
        ),
        GoRoute(
          path: '/movies/:movieId',
          builder: (context, state) {
            final id = int.parse(state.pathParameters['movieId']!);
            return ChangeNotifierProvider(
              create: (context) {
                final auth = context.read<AuthViewModel>();
                return FavoriteDetailViewModel(
                  movieId: id,
                  favoriteApi: FavoriteApiService(
                    fakeDio(FakeFavoriteServer().adapter),
                  ),
                  sessionGuard: sessionGuardFor(auth),
                  accountId: auth.member!.email,
                );
              },
              child: MovieDetailLoader(
                movieId: id,
                initialMovie: state.extra as Movie?,
              ),
            );
          },
        ),
      ],
    );
    // 평점 Dialog가 열리도록 로그인 상태를 미리 만들어 둠
    final auth = fakeAuthViewModel();
    await tester.runAsync(() => signIn(auth));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthViewModel>.value(value: auth),
          ChangeNotifierProvider(create: (_) => SessionRatingsStore(auth)),
          Provider(
            create: (_) =>
                fakeRatingService(FakeMovieLogAdapter((_) => (201, {}))),
          ),
          Provider<TmdbMovieService>(create: (_) => fakeTmdbService(adapter)),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('영화 2'));
    await tester.pumpAndSettle();

    final loader = tester.widget<MovieDetailLoader>(
      find.byType(MovieDetailLoader),
    );
    expect(loader.movieId, 2);
    expect(find.byType(MovieDetailScreen), findsOneWidget);
    expect(find.text('영화 2'), findsOneWidget);

    // 평점 Dialog까지 열리는지 확인
    await tester.tap(find.text('평점 남기기'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  group('더 보기', () {
    // page마다 20개, 2페이지 첫 영화는 1페이지와 중복, 총 3페이지
    (int, Map<String, dynamic>) paged(RequestOptions options) {
      if (options.path == '/genre/movie/list') return (200, genreListJson());
      final page = options.queryParameters['page'] as int;
      final start = page == 1 ? 1 : (page - 1) * 20;
      return (
        200,
        discoverPageJson(
          [for (var i = start; i < start + 20; i++) i],
          page: page,
          totalPages: 3,
        ),
      );
    }

    Future<void> scrollToFooter(WidgetTester tester, String label) async {
      await tester.scrollUntilVisible(
        find.text(label),
        400,
        scrollable: find.byType(Scrollable).last,
      );
    }

    testWidgets('loads the next page and skips duplicated movies', (
      tester,
    ) async {
      adapter.responder = paged;
      await pumpMovieList(tester);
      await tester.pumpAndSettle();

      await scrollToFooter(tester, '더 보기');
      await tester.tap(find.text('더 보기'));
      await tester.pumpAndSettle();

      final pages = _discoverRequests(adapter)
          .map((r) => r.queryParameters['page']);
      expect(pages, [1, 2]);
      final viewModel = Provider.of<PagedMoviesViewModel>(
        tester.element(find.byType(MovieListScreen)),
        listen: false,
      );
      // 1~20 + 21~39 (20번은 중복이라 빠짐)
      expect(viewModel.movies, hasLength(39));
      expect(viewModel.nextPage, 3);
    });

    testWidgets('a failed page keeps the list and retries the same page', (
      tester,
    ) async {
      adapter.responder = (options) =>
          options.queryParameters['page'] == 2 ? (500, {}) : paged(options);
      await pumpMovieList(tester);
      await tester.pumpAndSettle();

      await scrollToFooter(tester, '더 보기');
      await tester.tap(find.text('더 보기'));
      await tester.pumpAndSettle();
      expect(
        find.text('다음 페이지를 불러오지 못했습니다. 같은 페이지를 다시 요청합니다.'),
        findsOneWidget,
      );

      adapter.responder = paged;
      await tester.tap(find.text('다음 페이지 다시 시도'));
      await tester.pumpAndSettle();

      final pages = _discoverRequests(adapter)
          .map((r) => r.queryParameters['page']);
      expect(pages, [1, 2, 2]);
    });

    testWidgets('hides 더 보기 after the last page', (tester) async {
      adapter.responder = paged;
      await pumpMovieList(tester);
      await tester.pumpAndSettle();

      for (var i = 0; i < 2; i++) {
        await scrollToFooter(tester, '더 보기');
        await tester.tap(find.text('더 보기'));
        await tester.pumpAndSettle();
      }

      await scrollToFooter(tester, '더 이상 조회할 페이지가 없습니다.');
      expect(find.text('더 보기'), findsNothing);
      expect(_discoverRequests(adapter), hasLength(3));
    });
  });

  testWidgets('the search icon opens /movies/search', (tester) async {
    final router = GoRouter(
      initialLocation: '/movies',
      routes: [
        GoRoute(
          path: '/movies',
          builder: (context, state) => _movieListProviders(
            fakeTmdbService(adapter),
            const MovieListScreen(),
          ),
        ),
        GoRoute(
          path: '/movies/search',
          builder: (_, _) => const Scaffold(body: Text('검색 화면')),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('영화 검색'));
    await tester.pumpAndSettle();

    expect(find.text('검색 화면'), findsOneWidget);
  });
}
