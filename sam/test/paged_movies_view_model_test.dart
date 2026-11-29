// PagedMoviesViewModel: 첫 page · 더 보기 · 마지막 page · generation 테스트
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movielog/view_models/load_phase.dart';
import 'package:movielog/view_models/paged_movies_view_model.dart';

import 'helpers/fake_tmdb.dart';

void main() {
  late FakeTmdbAdapter tmdb;
  late PagedMoviesViewModel viewModel;

  setUp(() {
    tmdb = FakeTmdbAdapter(body: discoverPageJson([1, 2]));
    viewModel = PagedMoviesViewModel(tmdbApi: fakeTmdbService(tmdb));
  });

  List<RequestOptions> requestsTo(String path) =>
      tmdb.requests.where((r) => r.path == path).toList();

  test('starts idle until loadInitial is called', () {
    expect(viewModel.phase, LoadPhase.idle);
  });

  test('a query uses Search, otherwise Discover with the genre', () async {
    await viewModel.loadInitial(query: '별빛');
    await viewModel.loadInitial(genreId: 18);
    await viewModel.loadInitial();

    expect(requestsTo('/search/movie').single.queryParameters['query'], '별빛');
    final discover = requestsTo('/discover/movie');
    expect(discover.first.queryParameters['with_genres'], 18);
    expect(discover.last.queryParameters.containsKey('with_genres'), isFalse);
  });

  test('an empty first page becomes empty', () async {
    tmdb.body = discoverPageJson(const []);

    await viewModel.loadInitial();

    expect(viewModel.phase, LoadPhase.empty);
  });

  test('never requests past page 500 even if total_pages is larger', () async {
    tmdb.responder = (options) {
      final page = options.queryParameters['page'] as int;
      return (200, discoverPageJson([page], page: page, totalPages: 9999));
    };
    await viewModel.loadInitial();

    for (var i = 0; i < 520 && viewModel.hasMore; i++) {
      await viewModel.loadNextPage();
    }
    await viewModel.loadNextPage();

    final pages = tmdb.requests.map((r) => r.queryParameters['page']).toList();
    expect(pages.last, 500);
    expect(pages, hasLength(500));
    expect(viewModel.hasMore, isFalse);
  });

  test('a response for the previous condition is dropped', () async {
    tmdb.gate = Completer<void>();
    tmdb.responder = (options) => options.queryParameters['with_genres'] == 18
        ? (200, discoverPageJson([7, 8]))
        : (200, discoverPageJson([1, 2, 3]));
    final oldLoad = viewModel.loadInitial();

    // 조건 변경 → generation +1, 새 첫 page
    final newLoad = viewModel.loadInitial(genreId: 18);
    tmdb.gate!.complete();
    await Future.wait([oldLoad, newLoad]);

    expect(viewModel.movies.map((m) => m.id), [7, 8]);
  });

  test(
    'a failed loadNextPage keeps the list and retries the same page',
    () async {
      tmdb.responder = (options) {
        final page = options.queryParameters['page'] as int;
        return (200, discoverPageJson([page * 10], page: page, totalPages: 3));
      };
      await viewModel.loadInitial();
      tmdb.responder = (_) => (500, {});

      await viewModel.loadNextPage();

      expect(viewModel.loadMoreError, isNotNull);
      expect(viewModel.movies.map((m) => m.id), [10]);
      expect(viewModel.nextPage, 2);
    },
  );

  test('a page whose number does not match the request is rejected', () async {
    // 1페이지를 요청했는데 2페이지 응답이 온 경우
    tmdb.body = discoverPageJson([1], page: 2);

    await viewModel.loadInitial();

    expect(viewModel.phase, LoadPhase.error);
    expect(viewModel.errorMessage, '영화 목록을 불러오지 못했습니다.');
  });
}
