// 즐겨찾기: Service · SessionGuard · 상세 ViewModel · 내 즐겨찾기 ViewModel 테스트
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movielog/core/session/session_guard.dart';
import 'package:movielog/data/services/favorite_api_service.dart';
import 'package:movielog/view_models/auth_view_model.dart';
import 'package:movielog/view_models/favorite_detail_view_model.dart';
import 'package:movielog/view_models/favorites_view_model.dart';
import 'package:movielog/view_models/load_phase.dart';

import 'helpers/fake_movielog.dart';
import 'helpers/fake_tmdb.dart';

Map<String, Object> _fail(String code) => {
  'isSuccess': false,
  'code': code,
  'message': '실패',
};

const _email = 'movie@example.com';

void main() {
  late AuthViewModel auth;
  late FakeFavoriteServer server;
  late FavoriteApiService service;
  late SessionGuard guard;

  setUp(() async {
    auth = fakeAuthViewModel();
    guard = sessionGuardFor(auth);
    await signIn(auth); // 로그인 + 내 정보 → guard.startSession(email)
    server = FakeFavoriteServer();
    service = FavoriteApiService(fakeDio(server.adapter));
  });

  List<RequestOptions> requestsOf(String method) =>
      server.adapter.requests.where((r) => r.method == method).toList();

  group('SessionGuard · AuthSessionBridge', () {
    test('starts a session only after the member is verified', () async {
      expect(guard.accountId, _email);
      final generation = guard.generation;
      expect(guard.isCurrent(generation, _email), isTrue);

      await auth.logout();

      expect(guard.accountId, isNull);
      expect(guard.isCurrent(generation, _email), isFalse);
    });

    test(
      'logging in again is a new session even for the same account',
      () async {
        final before = guard.generation;

        await auth.logout();
        await signIn(auth);

        expect(guard.accountId, _email);
        expect(guard.generation, greaterThan(before));
        expect(guard.isCurrent(before, _email), isFalse);
      },
    );
  });

  group('FavoriteApiService', () {
    test('uses v8 paths with movieId and no memberId', () async {
      await service.addFavorite(movieId: 550);
      final check = await service.checkFavorite(movieId: 550);
      final list = await service.fetchMyFavorites();
      await service.deleteFavorite(movieId: 550);

      expect(requestsOf('POST').single.path, '/v8/favorites');
      expect(requestsOf('POST').single.data, {'movieId': 550});
      expect(check.movieId, 550);
      expect(check.isFavorite, isTrue);
      expect(list.single.movieId, 550);
      expect(requestsOf('DELETE').single.path, '/v8/favorites/550');
    });
  });

  group('FavoriteDetailViewModel', () {
    late FavoriteDetailViewModel viewModel;

    setUp(
      () => viewModel = FavoriteDetailViewModel(
        movieId: 550,
        favoriteApi: service,
        sessionGuard: guard,
        accountId: _email,
      ),
    );

    test('load() reads isFavorite from GET /v8/favorites/{movieId}', () async {
      server.favoriteIds.add(550);

      final loading = viewModel.load();
      expect(viewModel.isLoading, isTrue);
      await loading;

      expect(viewModel.isLoading, isFalse);
      expect(viewModel.hasLoadedStatus, isTrue);
      expect(viewModel.isFavorite, isTrue);
    });

    test('toggle() is ignored until the status has loaded', () async {
      await viewModel.toggle();

      expect(server.adapter.requests, isEmpty);
    });

    test('toggle() changes the icon only after the server succeeds', () async {
      await viewModel.load();

      final saving = viewModel.toggle();
      expect(viewModel.isSaving, isTrue);
      expect(viewModel.isFavorite, isFalse); // optimistic update 없음
      await saving;
      expect(viewModel.isFavorite, isTrue);

      await viewModel.toggle();
      expect(viewModel.isFavorite, isFalse);
      expect(server.favoriteIds, isEmpty);
    });

    test('a second tap while saving is ignored', () async {
      await viewModel.load();
      server.adapter.gate = Completer<void>();

      final first = viewModel.toggle();
      await viewModel.toggle();
      server.adapter.gate!.complete();
      await first;

      expect(requestsOf('POST'), hasLength(1));
    });

    test('FAVORITE409_1 syncs with GET instead of posting again', () async {
      await viewModel.load();
      server.favoriteIds.add(550); // 다른 기기에서 이미 등록
      server.override = (options) =>
          options.method == 'POST' ? (409, _fail('FAVORITE409_1')) : null;

      await viewModel.toggle();

      expect(viewModel.isFavorite, isTrue);
      expect(viewModel.errorMessage, isNull);
      expect(requestsOf('POST'), hasLength(1));
    });

    test('FAVORITE404_1 on delete syncs with GET', () async {
      server.favoriteIds.add(550);
      await viewModel.load();
      server.favoriteIds.clear(); // 이미 해제됨
      server.override = (options) =>
          options.method == 'DELETE' ? (404, _fail('FAVORITE404_1')) : null;

      await viewModel.toggle();

      expect(viewModel.isFavorite, isFalse);
    });

    test('other failures keep the previous icon with a message', () async {
      await viewModel.load();
      server.override = (options) =>
          options.method == 'POST' ? (500, _fail('COMMON500')) : null;

      await viewModel.toggle();

      expect(viewModel.isFavorite, isFalse);
      expect(viewModel.errorMessage, '즐겨찾기 등록에 실패했습니다.');
      expect(viewModel.isSaving, isFalse);
    });

    test('a result that arrives after logout is not applied', () async {
      await viewModel.load();
      server.adapter.gate = Completer<void>();

      final saving = viewModel.toggle();
      await auth.logout();
      server.adapter.gate!.complete();
      await saving;

      expect(viewModel.isFavorite, isFalse);
    });
  });

  group('FavoritesViewModel', () {
    late FakeTmdbAdapter tmdb;
    late FavoritesViewModel viewModel;

    setUp(() {
      tmdb = FakeTmdbAdapter(
        responder: (options) =>
            (200, movieDetailJson(int.parse(options.path.split('/').last))),
      );
      viewModel = FavoritesViewModel(
        favoriteApi: service,
        tmdbApi: fakeTmdbService(tmdb),
        sessionGuard: guard,
        accountId: _email,
      );
    });

    test('joins favorites with TMDB movies by movieId', () async {
      server.favoriteIds.addAll([13, 550]);

      await viewModel.refresh();

      expect(viewModel.phase, LoadPhase.ready);
      expect(viewModel.items.map((i) => i.movie?.title), ['영화 13', '영화 550']);
    });

    test('an empty list becomes empty', () async {
      await viewModel.refresh();

      expect(viewModel.phase, LoadPhase.empty);
    });

    test('a failed list request becomes error', () async {
      server.override = (_) => (500, _fail('COMMON500'));

      await viewModel.refresh();

      expect(viewModel.phase, LoadPhase.error);
      expect(viewModel.errorMessage, '내 즐겨찾기 목록을 불러오지 못했습니다.');
    });

    test('a failed TMDB lookup only marks that item', () async {
      server.favoriteIds.addAll([13, 550]);
      tmdb.responder = (options) => options.path.endsWith('/13')
          ? (404, {'status_message': 'not found'})
          : (200, movieDetailJson(550));

      await viewModel.refresh();

      expect(viewModel.phase, LoadPhase.ready);
      expect(viewModel.items.first.hasMovie, isFalse);
      expect(viewModel.items.first.errorMessage, '영화 정보를 불러오지 못했습니다.');
      expect(viewModel.items.last.movie?.title, '영화 550');
    });

    test('a list that arrives after logout is not shown', () async {
      server.favoriteIds.add(13);
      server.adapter.gate = Completer<void>();

      final loading = viewModel.refresh();
      await auth.logout();
      server.adapter.gate!.complete();
      await loading;

      expect(viewModel.items, isEmpty);
    });

    test('another account cannot refresh with this ViewModel', () async {
      server.favoriteIds.add(13);
      await auth.logout();
      await signIn(auth); // 같은 이메일이어도 새 세션
      final other = FavoritesViewModel(
        favoriteApi: service,
        tmdbApi: fakeTmdbService(tmdb),
        sessionGuard: guard,
        accountId: 'other@example.com',
      );

      await other.refresh();

      expect(other.phase, LoadPhase.idle);
      expect(server.adapter.requests, isEmpty);
    });
  });

  group('만료 처리 (Required D)', () {
    late int expireCalls;
    late Future<void> Function() expire;

    setUp(() {
      expireCalls = 0;
      expire = () {
        expireCalls++;
        return auth.expireSession();
      };
    });

    FavoriteDetailViewModel detail() => FavoriteDetailViewModel(
      movieId: 550,
      favoriteApi: service,
      sessionGuard: guard,
      accountId: _email,
      onSessionExpired: expire,
    );

    for (final code in ['AUTH401_2', 'AUTH401_3', 'AUTH401_4']) {
      test('$code on toggle signs out once and keeps the icon', () async {
        final viewModel = detail();
        await viewModel.load();
        server.override = (_) => (401, _fail(code));

        await viewModel.toggle();

        expect(expireCalls, 1);
        expect(auth.status, AuthStatus.signedOut);
        expect(auth.sessionExpired, isTrue);
        expect(viewModel.isFavorite, isFalse);
        expect(viewModel.errorMessage, '로그인이 만료됐어요. 다시 로그인해 주세요.');
      });
    }

    test('an expired token on load signs out', () async {
      server.override = (_) => (401, _fail('AUTH401_3'));

      await detail().load();

      expect(expireCalls, 1);
      expect(auth.status, AuthStatus.signedOut);
    });

    test('an expired token on the favorites list signs out', () async {
      server.override = (_) => (401, _fail('AUTH401_2'));
      final viewModel = FavoritesViewModel(
        favoriteApi: service,
        tmdbApi: fakeTmdbService(FakeTmdbAdapter()),
        sessionGuard: guard,
        accountId: _email,
        onSessionExpired: expire,
      );

      await viewModel.refresh();

      expect(expireCalls, 1);
      expect(auth.status, AuthStatus.signedOut);
    });

    test(
      'two expired responses in the same session clean up only once',
      () async {
        server.override = (_) => (401, _fail('AUTH401_4'));
        server.adapter.gate = Completer<void>();
        final first = detail()..hasLoadedStatus = true;
        final second = detail()..hasLoadedStatus = true;

        final a = first.toggle();
        final b = second.toggle();
        server.adapter.gate!.complete();
        await Future.wait([a, b]);

        // 첫 정리로 세션이 무효화되어 두 번째 응답은 현재 세션이 아님
        expect(expireCalls, 1);
        expect(auth.status, AuthStatus.signedOut);
      },
    );

    test(
      '403, login failure (AUTH401_1) and network errors do not sign out',
      () async {
        final viewModel = detail();
        await viewModel.load();

        for (final response in [
          (403, _fail('COMMON403')),
          (401, _fail('AUTH401_1')),
          (500, _fail('COMMON500')),
        ]) {
          server.override = (_) => response;
          await viewModel.toggle();
        }

        expect(expireCalls, 0);
        expect(auth.status, AuthStatus.signedIn);
        expect(viewModel.errorMessage, '즐겨찾기 등록에 실패했습니다.');
      },
    );
  });
}
